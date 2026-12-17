/* rt.c - runtime partagé : chargement .obc, tas, mémoire taggée, pile, builtins.
   Compilé dans obvm (avec vm.c) et dans les exécutables natifs produits par ob2c. */
#include "rt.h"

int heapAlloc(VM *vm, int n);
void vmGC(VM *vm);

int *vmTagBase;
int vmTagBaseCap;
static int tagCounter;
/* GC (06/12): global type table — Type.gtype = index in gTypes; gTagType[rtTag] = record Type */
Type **gTypes;
int nGTypes, capGTypes;
Type **gTagType;
int capTagType;

/* ---- builtin Files module ---- */
#define FILE_TAG 0x40000000 /* reserved runtime tag for Files.FileDesc (load tags start at 1) */
static FILE *fileTab[256];  /* handle = index+1, 0 = invalid */

/* ---- SYSTEM module: program arguments ---- */
static int sysArgc = 0;
static char **sysArgv = NULL;
void vmSetArgs(int argc, char **argv) { sysArgc = argc; sysArgv = argv; }

/* read a char-array ref (or string literal) into a C string */
static void refToStr(VM *vm, Cell ref, char *buf, int max) {
  int n = 0;
  if (ref) { ref = HEAP_IDX(ref);
    int ndim = (int)-vm->heap[ref];
    int total = (int)vm->heap[ref + ndim + 1];
    int hdr = ndim + 3;
    for (int i = 0; i < total && n < max - 1; i++) {
      Cell c = vm->heap[ref + hdr + i];
      if (c == 0) break;
      buf[n++] = (char)c;
    }
  }
  buf[n] = 0;
}

/* read up to max bytes from a guest char/byte array ref into a C buffer; returns count */
static long refToBuf(VM *vm, Cell ref, char *buf, long max) {
  long n = 0;
  if (ref) { ref = HEAP_IDX(ref);
    int ndim = (int)-vm->heap[ref];
    int total = (int)vm->heap[ref + ndim + 1];
    int hdr = ndim + 3;
    long lim = total < max ? total : max;
    for (long i = 0; i < lim; i++) buf[n++] = (char)(vm->heap[ref + hdr + i] & 0xFF);
  }
  return n;
}

/* write n bytes from a C buffer into a guest char/byte array (VAR slot address) */
static void bufToRef(VM *vm, Cell slotAddr, const char *buf, long n) {
  Cell ref = HEAP_IDX(memRead(vm, slotAddr));
  if (!ref) vmRuntimeErrorC(vm, EX_NIL, "array is NIL");
  int ndim = (int)-vm->heap[ref];
  int total = (int)vm->heap[ref + ndim + 1];
  int hdr = ndim + 3;
  long lim = n < total ? n : total;
  for (long i = 0; i < lim; i++) vm->heap[ref + hdr + i] = (unsigned char)buf[i];
}

/* write a C string into a guest char array (via its VAR slot address), NUL-terminated, truncated */
static void strToArray(VM *vm, Cell slotAddr, const char *s) {
  Cell ref = HEAP_IDX(memRead(vm, slotAddr));
  if (!ref) vmRuntimeErrorC(vm, EX_NIL, "string array is NIL");
  int ndim = (int)-vm->heap[ref];
  int total = (int)vm->heap[ref + ndim + 1];
  int hdr = ndim + 3;
  int n = (int)strlen(s);
  if (n > total - 1) n = total - 1;
  for (int k = 0; k < n; k++) vm->heap[ref + hdr + k] = (unsigned char)s[k];
  vm->heap[ref + hdr + n] = 0;
}

static Cell fileAlloc(VM *vm, FILE *fp) {
  for (int i = 0; i < 256; i++)
    if (!fileTab[i]) {
      fileTab[i] = fp;
      int handle = i + 1;
      /* allocate the FileDesc heap object: [tag, payload=2, handle, eof] */
      int h = heapAlloc(vm, 4);
      vm->heap[h] = FILE_TAG;
      vm->heap[h + 1] = 2;
      vm->heap[h + 2] = handle;
      vm->heap[h + 3] = 0;
      return MK_HEAP_ADDR(h); /* the File value (tagged ref) */
    }
  fclose(fp);
  return 0;
}

static FILE *fileOf(VM *vm, Cell ref) {
  if (!ref) return NULL;
  ref = HEAP_IDX(ref);
  if (vm->heap[ref] != FILE_TAG) return NULL;
  int handle = (int)vm->heap[ref + 2];
  if (handle < 1 || handle > 256) return NULL;
  return fileTab[handle - 1];
}

void vmRuntimeError(VM *vm, const char *msg) { vmRuntimeErrorC(vm, EX_OTHER, msg); }

/* 16/12: a runtime error becomes a raisable exception (code) when a TRY
   handler is active; uncaught, it reports exactly like before. */
void vmRuntimeErrorC(VM *vm, int code, const char *msg) {
  snprintf(vm->lastErrMsg, sizeof vm->lastErrMsg, "%s", msg);
  rtRaise(vm, (Cell)(int32_t)code);
  /* unreachable: rtRaise always longjmps */
  vm->running = 0;
  vm->haltCode = 1;
  longjmp(obJmp, 2);
}

void rtInitHandlers(VM *vm) {
  vm->handlers = NULL;
  vm->htop = 0;
  vm->hcap = 0;
  vm->hasPending = 0;
  vm->pendingExc = 0;
  vm->raiseVal = 0;
  vm->lastErrMsg[0] = 0;
}

void rtPushH(VM *vm, int catchPc, int finPc, jmp_buf *jb) {
  if (vm->htop >= vm->hcap) {
    vm->hcap = vm->hcap * 2 + 16;
    vm->handlers = realloc(vm->handlers, (size_t)vm->hcap * sizeof(Handler));
  }
  Handler *h = &vm->handlers[vm->htop++];
  h->catchPc = catchPc;
  h->finPc = finPc;
  h->sp = vm->sp;
  h->fp = vm->fp;
  h->jb = jb;
}

void rtPopH(VM *vm) {
  if (vm->htop > 0) vm->htop--;
}

/* Unwind to the innermost TRY handler. Never returns normally:
   - no handler  -> report + longjmp(obJmp, 2) (classic fatal runtime error)
   - handler with jb (generated C) -> longjmp(*jb, 1) after saving state in vm
   - interpreter handler (jb == NULL) -> restore sp/fp/pc and longjmp(resumeJmp) */
void rtRaise(VM *vm, Cell exc) {
  if (vm->htop <= 0 || vm->fp <= 0) {
    Frame *f = &vm->frames[vm->fp - 1];
    VMMod *m = vm->mods[f->mod];
    if (vm->lastErrMsg[0])
      fprintf(stderr, "runtime error: %s (in %s.%s, pc=%d)\n",
              vm->lastErrMsg, m->lm->name, m->lm->procs[f->proc].name, f->pc);
    else
      fprintf(stderr, "uncaught exception: %lld (in %s.%s, pc=%d)\n",
              (long long)exc, m->lm->name, m->lm->procs[f->proc].name, f->pc);
    vm->running = 0;
    vm->haltCode = 1;
    longjmp(obJmp, 2);
  }
  /* copy the handler fields first: rtPushH below may realloc vm->handlers */
  Handler h = vm->handlers[vm->htop - 1];
  vm->htop--;
  vm->sp = h.sp;
  vm->fp = h.fp;
  if (h.jb) {
    vm->pendingExc = exc;
    vm->hasPending = 1;
    vm->raiseVal = (h.catchPc != 0) ? 1 : 2;
    longjmp(*h.jb, 1);
  }
  Frame *fr = &vm->frames[vm->fp - 1];
  if (h.catchPc != 0) {
    rtPushH(vm, 0, h.finPc, NULL);  /* protect the CATCH body with its FINALLY */
    push(vm, exc);
    fr->pc = h.catchPc;
  } else {
    vm->pendingExc = exc;
    vm->hasPending = 1;
    fr->pc = h.finPc;
  }
  longjmp(vm->resumeJmp, 1);
}

/* ---------- heap ---------- */
/* Free block layout: heap[h] = 0 (marker; arrays use negative, records positive),
   heap[h+1] = block size in cells, heap[h+2] = next free block (0 = end). */
static int findFree(VM *vm, int n, int *outSize) {
  int prev = 0, cur = vm->freeHead;
  while (cur) {
    int size = (int)vm->heap[cur + 1];
    if (size >= n) {
      int next = (int)vm->heap[cur + 2];
      int taken = n;
      if (size - n >= 4) { /* split: remainder stays free where the block was */
        int rem = cur + n;
        vm->heap[rem] = 0; vm->heap[rem + 1] = size - n; vm->heap[rem + 2] = next;
        vm->blkSize[rem] = size - n;
        if (prev) vm->heap[prev + 2] = rem; else vm->freeHead = rem;
      } else { /* take the whole block (small remainder = internal fragmentation) */
        taken = size;
        if (prev) vm->heap[prev + 2] = next; else vm->freeHead = next;
      }
      for (int i = 0; i < n; i++) vm->heap[cur + i] = 0;
      if (outSize) *outSize = taken;   /* GC: true block size, header stays n-based */
      return cur;
    }
    prev = cur;
    cur = (int)vm->heap[cur + 2];
  }
  return 0;
}

int heapAlloc(VM *vm, int n) {
  int taken = 0;
  int h = findFree(vm, n, &taken);
  /* GC (06/12): collect before growing; OBERON_NOGC=1 diagnostic.
     10/12: sur un GROS tas (>= 64k cellules), on ne collecte que si heapUsed >= gcNext
     (seuil posé par le dernier GC à 2*vivant+1024) — sinon chaque findFree manquant
     coûterait un balayage O(tas) (OC.Mod compilé par OC : 5000 GC x 4M cellules = 60 s).
     Petit tas (< 64k) : comportement d'avant, GC à chaque findFree manquant (coûteux
     seulement si le tas est petit, et garde heapUsed au plus juste, ex. GcStress=91). */
  if (!h && !getenv("OBERON_NOGC") && ((long)vm->heapUsed < 65536 || (long)vm->heapUsed >= vm->gcNext)) { vmGC(vm); h = findFree(vm, n, &taken); }
  if (!h) {
    if (vm->heapUsed + (size_t)n > vm->heapCap) {
      size_t oldCap = vm->heapCap;
      vm->heapCap = (vm->heapUsed + n) * 2 + 1024;
      vm->heap = realloc(vm->heap, vm->heapCap * sizeof(Cell));
      vm->mark = realloc(vm->mark, vm->heapCap);
      memset(vm->mark + oldCap, 0, vm->heapCap - oldCap);
      vm->blkSize = realloc(vm->blkSize, vm->heapCap * sizeof(int));
      memset(vm->blkSize + oldCap, 0, (vm->heapCap - oldCap) * sizeof(int));
    }
    h = (int)vm->heapUsed;
    for (int i = 0; i < n; i++) vm->heap[vm->heapUsed + i] = 0;
    vm->heapUsed += n;
    taken = n;
  }
  vm->blkSize[h] = taken;
  return h;
}

void heapFree(VM *vm, int ref, int size) {
  if (ref <= 0 || size < 3) vmRuntimeError(vm, "bad free");
  if (vm->heap[ref] == 0) vmRuntimeError(vm, "double DISPOSE");
  vm->blkSize[ref] = size;
  vm->heap[ref] = 0;
  vm->heap[ref + 1] = size;
  vm->heap[ref + 2] = vm->freeHead;
  vm->freeHead = ref;
}

/* ---------- GC: precise mark-sweep over tagged heap refs (06/12) ----------
   Refs in cells are always TAG_HEAP-tagged (stage A), so roots are exact.
   Roots: value stack, frame closure refs (cref), per-module globals, string pools.
   Objects: arrays carry their global type id (gtype) in the header; records carry
   a globally-unique runtime tag mapped to their Type via gTagType. */
static void gcPush(int **wl, int *n, int *cap, int v) {
  if (*n >= *cap) { *cap = *cap * 2 + 1024; *wl = realloc(*wl, *cap * sizeof(int)); }
  (*wl)[(*n)++] = v;
}
static void gcMarkObj(VM *vm, int idx, int **wl, int *nwl, int *cap) {
  if (idx <= 0 || (size_t)idx >= vm->heapUsed || vm->mark[idx]) return;
  vm->mark[idx] = 1;
  gcPush(wl, nwl, cap, idx);
}
static void gcTraceType(VM *vm, Type *t, long base, int **wl, int *nwl, int *cap) {
  if (!t) return;
  if (t->kind == TK_POINTER || t->kind == TK_ANY) {
    Cell c = vm->heap[base];
    if (c && IS_HEAP_REF(c)) gcMarkObj(vm, HEAP_IDX(c), wl, nwl, cap);
  } else if (t->kind == TK_RECORD) {
    if (t->base) gcTraceType(vm, t->base, base, wl, nwl, cap);
    for (Field *f = t->fields; f; f = f->next)
      gcTraceType(vm, f->type, base + f->offset, wl, nwl, cap);
  } else if (t->kind == TK_ARRAY) {
    int ec = typeElemCells(t->elem);
    for (int i = 0; i < t->total; i++)
      gcTraceType(vm, t->elem, base + (long)i * ec, wl, nwl, cap);
  }
}
static long gcObjSize(VM *vm, long idx) {
  Cell h0 = vm->heap[idx];
  if (h0 == 0) return (long)vm->heap[idx + 1];                 /* free block */
  if (h0 == CLOSURE_TAG) {
    int n = (int)vm->heap[idx + 3]; long sz = 4, off = 4;
    for (int i = 0; i < n; i++) { int nl = (int)vm->heap[off]; sz += 1 + nl; off += 1 + nl; }
    return sz;
  }
  if (h0 < 0) { int nd = (int)-h0; return nd + 3 + (long)vm->heap[idx + nd + 1]; } /* array */
  return 2 + (long)vm->heap[idx + 1];                             /* record / FileDesc */
}
void vmGC(VM *vm) {
  if (!vm->mark) vm->mark = calloc(vm->heapCap, 1);
  else memset(vm->mark, 0, vm->heapUsed);
  int *wl = NULL, nwl = 0, cap = 0;
  for (int i = 0; i < vm->sp; i++) {                 /* value stack */
    Cell c = vm->stack[i];
    if (c && IS_HEAP_REF(c)) gcMarkObj(vm, HEAP_IDX(c), &wl, &nwl, &cap);
  }
  if (vm->hasPending && vm->pendingExc && IS_HEAP_REF(vm->pendingExc))  /* 16/12: exception awaiting re-raise */
    gcMarkObj(vm, HEAP_IDX(vm->pendingExc), &wl, &nwl, &cap);
  for (int i = 0; i < vm->fp; i++)                   /* closure refs (raw) */
    if (vm->frames[i].cref) gcMarkObj(vm, vm->frames[i].cref, &wl, &nwl, &cap);
  for (int m = 0; m < vm->nmods; m++) {              /* globals + string pools */
    VMMod *mm = vm->mods[m];
    if (!mm->lm) continue;
    if (mm->globals)                                 /* module still being loaded: globals/strRefs may be NULL */
      for (int i = 0; i < mm->lm->globalSize; i++) {
        Cell c = mm->globals[i];
        if (c && IS_HEAP_REF(c)) gcMarkObj(vm, HEAP_IDX(c), &wl, &nwl, &cap);
      }
    if (mm->strRefs)
      for (int i = 0; i < mm->lm->nstrings; i++)
        gcMarkObj(vm, mm->strRefs[i], &wl, &nwl, &cap);
  }
  while (nwl > 0) {                                  /* trace */
    int o = wl[--nwl];
    Cell h0 = vm->heap[o];
    if (h0 == CLOSURE_TAG) {
      long sz = vm->blkSize[o];
      for (long k = o + 4; k < o + sz; k++) {
        Cell c = vm->heap[k];
        if (c && IS_HEAP_REF(c)) gcMarkObj(vm, HEAP_IDX(c), &wl, &nwl, &cap);
      }
    } else if (h0 < 0) {                             /* array: header has gtype */
      int nd = (int)-h0;
      long total = vm->heap[o + nd + 1];
      int gt = (int)vm->heap[o + nd + 2];
      if (gt >= 0 && gt < nGTypes && gTypes[gt]) {
        Type *t = gTypes[gt];
        if (t->kind == TK_ARRAY && t->elem) {
          int ec = typeElemCells(t->elem);
          long base = o + nd + 3;
          for (long e = 0; e * ec < total; e++)
            gcTraceType(vm, t->elem, base + e * ec, &wl, &nwl, &cap);
        }
      }
    } else if (h0 > 0 && h0 != (Cell)FILE_TAG) {     /* record */
      int tag = (int)h0;
      if (tag > 0 && tag < capTagType && gTagType[tag])
        gcTraceType(vm, gTagType[tag], o + 2, &wl, &nwl, &cap);
    }
  }
  free(wl);
  vm->freeHead = 0;
  long i = 1, live = 0;                               /* 10/12: comptage du vivant pour gcNext (PAS de coalescing — il désynchonise la marche des blocs) */
  while (i < (long)vm->heapUsed) {
    long sz = vm->blkSize[i];                        /* true block size (headers are n-based) */
    if (sz <= 0 || i + sz > (long)vm->heapUsed) sz = gcObjSize(vm, i); /* fallback */
    if (!vm->mark[i]) {
      vm->heap[i] = 0; vm->heap[i + 1] = sz; vm->heap[i + 2] = vm->freeHead;
      vm->freeHead = (int)i;
    } else {
      live += sz;
    }
    vm->mark[i] = 0;
    i += sz;
  }
  vm->gcNext = 2 * live + 1024;   /* 10/12: prochain GC auto quand le tas aura ~doublé depuis le vivant */
}

int heapObjSize(Type *t) {
  if (!t) return 0;
  if (t->kind == TK_ARRAY) return t->ndim + 3 + t->total * typeElemCells(t->elem);
  if (t->kind == TK_RECORD) return 2 + t->payload;
  return 0;
}

Cell allocArrayObj(VM *vm, Type *t) {
  int hdr = t->ndim + 3;
  int cells = t->total * typeElemCells(t->elem); /* header 'total' = cell count (bounds check) */
  int h = heapAlloc(vm, hdr + cells);
  vm->heap[h] = -t->ndim;
  for (int i = 0; i < t->ndim; i++) vm->heap[h + 1 + i] = t->dims[i];
  vm->heap[h + t->ndim + 1] = cells;
  vm->heap[h + t->ndim + 2] = t->gtype;   /* GC: global type id in the array header */
  return MK_HEAP_ADDR(h);
}

/* OP_NEW: allocate for a pointer type (record or fixed array pointee) */
Cell rtNew(VM *vm, int lmod, int typeidx) {
  VMMod *cur = vm->mods[vm->frames[vm->fp - 1].mod];
  VMMod *tm = vm->mods[cur->map[lmod]];
  Type *pt = tm->lm->types[typeidx];
  if (pt->kind != TK_POINTER || !pt->to) vmRuntimeError(vm, "NEW on non-pointer type");
  Type *to = pt->to;
  if (to->kind == TK_RECORD) {
    int tag = tm->rtPtrTag[typeidx];
    int size = tm->rtPtrSize[typeidx];
    if (tag == 0) vmRuntimeError(vm, "NEW on non-record pointer");
    int h = heapAlloc(vm, 2 + size);
    vm->heap[h] = tag;
    vm->heap[h + 1] = size;
    return MK_HEAP_ADDR(h);
  }
  if (to->kind == TK_ARRAY) {
    if (to->isOpen) vmRuntimeError(vm, "NEW on open array pointer");
    return allocArrayObj(vm, to);
  }
  vmRuntimeError(vm, "NEW on unsupported pointee");
  return 0;
}

/* OP_NEW_DYN: NEW(p, n) — allocate an open array of runtime length n (ext) */
Cell rtNewDyn(VM *vm, int lmod, int typeidx, Cell n) {
  VMMod *cur = vm->mods[vm->frames[vm->fp - 1].mod];
  VMMod *tm = vm->mods[cur->map[lmod]];
  Type *pt = tm->lm->types[typeidx];
  if (pt->kind != TK_POINTER || !pt->to || pt->to->kind != TK_ARRAY || !pt->to->isOpen)
    vmRuntimeError(vm, "NEW(p,n) requires a pointer to open array");
  if (n < 0) vmRuntimeError(vm, "negative array length");
  int cells = (int)n * typeElemCells(pt->to->elem);
  int h = heapAlloc(vm, 4 + cells); /* ndim=1: header [-1, n, cells, gtype] */
  vm->heap[h] = -1;
  vm->heap[h + 1] = n;
  vm->heap[h + 2] = cells;
  vm->heap[h + 3] = pt->to->gtype;
  return MK_HEAP_ADDR(h);
}

/* OP_DISPOSE: free the object referenced by the pointer in slot `slotAddr`, set NIL */
void rtDispose(VM *vm, Cell slotAddr, int lmod, int typeidx) {
  VMMod *cur = vm->mods[vm->frames[vm->fp - 1].mod];
  VMMod *tm = vm->mods[cur->map[lmod]];
  Type *pt = tm->lm->types[typeidx];
  Cell ref = memRead(vm, slotAddr);
  if (ref != 0) {
    ref = HEAP_IDX(ref);
    int size = 0;
    if (pt->kind == TK_POINTER && pt->to) {
      Type *to = pt->to;
      if (to->kind == TK_ARRAY && to->isOpen) {
        /* open array: real size is in the object header, not the type */
        int nd = -(int)vm->heap[(int)ref];
        size = nd + 3 + (int)vm->heap[(int)ref + nd + 1];
      } else {
        size = heapObjSize(to);
      }
    }
    if (size <= 0) vmRuntimeError(vm, "DISPOSE on unsupported pointee");
    heapFree(vm, (int)ref, size);
    memWrite(vm, slotAddr, 0);
  }
}

/* ---- procedural values / closures ---- */

/* OP_PROCVAL: steps == 0 -> plain tagged value MK_PROC(gid, pidx) (module-level proc).
   steps > 0 -> closure: snapshot the static-link chain from the defining frame
   (walked `steps` slinks up from the current frame) down to the root frame into
   a heap object, and push its raw ref. */
Cell rtProcVal(VM *vm, int lmod, int pidx, int steps) {
  VMMod *cur = vm->mods[vm->frames[vm->fp - 1].mod];
  int g = cur->map[lmod];
  if (steps == -1) return MK_PROC(g, pidx); /* 0xFFFFFFFF sentinel: module-level proc */
  int fi = vm->fp - 1;
  int st = steps;
  while (st-- > 0) {
    fi = vm->frames[fi].slink;
    if (fi < 0) vmRuntimeError(vm, "bad static link (closure)");
  }
  int n = 0;
  for (int j = fi; j >= 0; j = vm->frames[j].slink) n++;
  int total = 4;
  for (int j = fi; j >= 0; j = vm->frames[j].slink) {
    Frame *f = &vm->frames[j];
    total += 1 + vm->mods[f->mod]->lm->procs[f->proc].nlocals;
  }
  int ref = heapAlloc(vm, total);
  Cell *h = &vm->heap[ref];
  h[0] = CLOSURE_TAG; h[1] = g; h[2] = pidx; h[3] = n;
  int off = 4;
  for (int j = fi; j >= 0; j = vm->frames[j].slink) {
    Frame *f = &vm->frames[j];
    int nl = vm->mods[f->mod]->lm->procs[f->proc].nlocals;
    h[off++] = nl;
    for (int k = 0; k < nl; k++) h[off++] = vm->stack[f->base + k];
  }
  return MK_HEAP_ADDR(ref);
}

/* OP_CALLP: indirect call through a procedure value.
   Plain value (TAG_PROC): slink = caller frame (module-level proc).
   Closure (raw heap ref, CLOSURE_TAG): materialize the captured frames on the
   stack (root first), then push the callee frame on top with extra/cref set. */
void rtCallP(VM *vm, Cell pv) {
  if (pv == 0) vmRuntimeErrorC(vm, EX_NIL, "call of NIL procedure");
  int g, procIdx, slinkFi, extra = 0, cref = 0, total = 0;
  if (ADDR_TAG(pv) == TAG_PROC) {
    g = PROC_GID(pv); procIdx = PROC_IDX(pv);
  } else {
    int ref = (int)(pv & 0x00FFFFFFFFFFFFFFLL);
    if (ref <= 0 || (size_t)ref >= vm->heapUsed || vm->heap[ref] != CLOSURE_TAG)
      vmRuntimeError(vm, "call of non-procedure value");
    cref = ref;
    g = (int)vm->heap[ref + 1]; procIdx = (int)vm->heap[ref + 2];
  }
  VMMod *callee = vm->mods[g];
  LProc *cp = &callee->lm->procs[procIdx];
  int base = vm->sp - cp->nparams;
  if (cref) {
    int n = (int)vm->heap[cref + 3];
    int capBase = base + cp->nlocals;
    int *nl = malloc(sizeof(int) * (n ? n : 1));
    int *objoff = malloc(sizeof(int) * (n ? n : 1));
    int off = 4;
    for (int i = 0; i < n; i++) {
      nl[i] = (int)vm->heap[cref + off];
      objoff[i] = off;
      off += 1 + nl[i];
      total += nl[i];
    }
    if ((size_t)(capBase + total + 1) > vm->stackCap) {
      while (vm->stackCap < (size_t)(capBase + total + 1)) vm->stackCap *= 2;
      vm->stack = realloc(vm->stack, vm->stackCap * sizeof(Cell));
    }
    int bi = capBase;
    for (int i = n - 1; i >= 0; i--) {
      for (int k = 0; k < nl[i]; k++) vm->stack[bi + k] = vm->heap[cref + objoff[i] + 1 + k];
      bi += nl[i];
    }
    int prev = -1;
    for (int i = n - 1; i >= 0; i--) {
      if (vm->fp >= vm->frameCap) {
        vm->frameCap *= 2;
        vm->frames = realloc(vm->frames, vm->frameCap * sizeof(Frame));
      }
      int b = capBase;
      for (int j = i + 1; j < n; j++) b += nl[j];
      Frame *nf = &vm->frames[vm->fp++];
      nf->mod = 0; nf->proc = 0; nf->pc = 0; nf->base = b; nf->slink = prev;
      nf->extra = 0; nf->cref = 0;
      prev = vm->fp - 1;
    }
    free(nl); free(objoff);
    slinkFi = prev;
    extra = n;
  } else {
    slinkFi = vm->fp - 1;
  }
  if (vm->fp >= vm->frameCap) {
    vm->frameCap *= 2;
    vm->frames = realloc(vm->frames, vm->frameCap * sizeof(Frame));
  }
  Frame *nf = &vm->frames[vm->fp++];
  nf->mod = g; nf->proc = procIdx; nf->pc = 0; nf->base = base; nf->slink = slinkFi;
  nf->extra = extra; nf->cref = cref;
  vm->sp = base + cp->nlocals + total;
}

/* OP_RET: pop the current frame (plus captured closure frames if any), write the
   captured cells back into the closure object, restore sp and push the result. */
Cell rtLeaveFrame(VM *vm) {
  Frame *old = &vm->frames[vm->fp - 1];
  LProc *oldp = &vm->mods[old->mod]->lm->procs[old->proc];
  Cell rv = oldp->hasResult ? pop(vm) : 0;
  vm->sp = old->base;
  int ex = old->extra;
  if (old->cref) {
    Cell *h = &vm->heap[old->cref];
    int n = (int)h[3];
    int off = 4;
    int F = vm->fp - 1 - ex; /* first captured frame index */
    for (int i = 0; i < n; i++) {
      /* object frame i (youngest first) was pushed at frame index F + (n-1-i) */
      Frame *cf = &vm->frames[F + (n - 1 - i)];
      int nl = (int)h[off];
      for (int k = 0; k < nl; k++) h[off + 1 + k] = vm->stack[cf->base + k];
      off += 1 + nl;
    }
  }
  vm->fp -= 1 + ex;
  /* 16/12: drop TRY handlers that belonged to the leaving frame(s) */
  while (vm->htop > 0 && vm->handlers[vm->htop - 1].fp > vm->fp) vm->htop--;
  if (vm->fp <= 0) { vm->fp = 0; vm->running = 0; return rv; }
  if (oldp->hasResult) push(vm, rv);
  return rv;
}

/* ---------- memory access (tagged addresses) ---------- */
Cell memRead(VM *vm, Cell a) {
  switch (ADDR_TAG(a)) {
    case TAG_STACK:
      return vm->stack[a & 0x00FFFFFFFFFFFFFFLL];
    case TAG_HEAP:
      return vm->heap[a & 0x00FFFFFFFFFFFFFFLL];
    case TAG_GLOBAL: {
      int g = (int)((a >> 48) & 0xFF);   /* absolute module gid (resolved at ADDR_GLOBAL) */
      int off = (int)(a & 0xFFFFFFFFFFFFLL);
      return vm->mods[g]->globals[off];
    }
  }
  vmRuntimeError(vm, "bad address");
  return 0;
}

void memWrite(VM *vm, Cell a, Cell v) {
  switch (ADDR_TAG(a)) {
    case TAG_STACK:
      vm->stack[a & 0x00FFFFFFFFFFFFFFLL] = v;
      return;
    case TAG_HEAP:
      vm->heap[a & 0x00FFFFFFFFFFFFFFLL] = v;
      return;
    case TAG_GLOBAL: {
      int g = (int)((a >> 48) & 0xFF);   /* absolute module gid (resolved at ADDR_GLOBAL) */
      int off = (int)(a & 0xFFFFFFFFFFFFLL);
      vm->mods[g]->globals[off] = v;
      return;
    }
  }
  vmRuntimeError(vm, "bad address");
}

/* ---------- loading ---------- */
static VMMod *loadMod(VM *vm, const char *name, const char *dir, int *tagCounter);

static VMMod *findMod(VM *vm, const char *name) {
  for (int i = 0; i < vm->nmods; i++)
    if (!strcmp(vm->mods[i]->lm->name, name)) return vm->mods[i];
  return NULL;
}

/* register an already-parsed module (main module may come from memory) */
static VMMod *loadModMem(VM *vm, LoadedModule *lm, const char *dir, int *tc) {
  VMMod *existing = findMod(vm, lm->name);
  if (existing) return existing;
  if (vm->nmods >= 256) {
    fprintf(stderr, "too many modules (max 256: gid is stored in one address byte)\n");
    exit(1);
  }
  VMMod *m = calloc(1, sizeof(VMMod));
  m->lm = lm;
  m->gid = vm->nmods;
  if (vm->nmods >= vm->capmods) {
    vm->capmods = vm->capmods * 2 + 8;
    vm->mods = realloc(vm->mods, vm->capmods * sizeof(VMMod *));
  }
  vm->mods[vm->nmods++] = m;
  /* imports first (recursive) */
  m->map = calloc(lm->nimports + 1, sizeof(int));
  m->map[0] = m->gid;
  for (int i = 0; i < lm->nimports; i++) {
    VMMod *im = loadMod(vm, lm->imports[i], dir, tc);
    m->map[i + 1] = im->gid;
  }
  /* runtime tags for records */
  m->rtTag = calloc(lm->ntypes ? lm->ntypes : 1, sizeof(int));
  m->rtPtrTag = calloc(lm->ntypes ? lm->ntypes : 1, sizeof(int));
  m->rtPtrSize = calloc(lm->ntypes ? lm->ntypes : 1, sizeof(int));
  for (int i = 0; i < lm->ntypes; i++) {
    Type *t = lm->types[i];
    /* 12/12: types canoniques (partagés entre modules) : gtype/tag assignés UNE fois */
    if (t->gtype < 0) {
      t->gtype = nGTypes;                     /* global type id for GC (array headers) */
      if (nGTypes >= capGTypes) {
        int oldCap = capGTypes;
        capGTypes = capGTypes * 2 + 256;
        gTypes = realloc(gTypes, capGTypes * sizeof(Type *));
        memset(gTypes + oldCap, 0, (capGTypes - oldCap) * sizeof(Type *));
      }
      gTypes[nGTypes++] = t;
    }
    if (t->kind == TK_RECORD) {
      if (t->rtTag) {
        m->rtTag[i] = t->rtTag;               /* 12/12: même tag que dans le module d'origine */
      } else {
        (*tc)++;
        t->rtTag = *tc;
        m->rtTag[i] = *tc;
        if (*tc >= vmTagBaseCap) {
          int oldCap = vmTagBaseCap;
          vmTagBaseCap = vmTagBaseCap * 2 + 256;
          vmTagBase = realloc(vmTagBase, vmTagBaseCap * sizeof(int));
          memset(vmTagBase + oldCap, 0, (vmTagBaseCap - oldCap) * sizeof(int));
        }
        vmTagBase[*tc] = 0;
        if (*tc >= capTagType) {
          int oldCap = capTagType;
          capTagType = capTagType * 2 + 256;
          gTagType = realloc(gTagType, capTagType * sizeof(Type *));
          memset(gTagType + oldCap, 0, (capTagType - oldCap) * sizeof(Type *));
        }
        gTagType[*tc] = t;                    /* record tag -> Type for GC tracing */
      }
    }
  }
  /* base tags + pointer info */
  for (int i = 0; i < lm->ntypes; i++) {
    Type *t = lm->types[i];
    if (t->kind == TK_RECORD && t->base) {
      for (int j = 0; j < lm->ntypes; j++)
        if (lm->types[j] == t->base) { vmTagBase[m->rtTag[i]] = m->rtTag[j]; break; }
    }
    if (t->kind == TK_POINTER && t->to->kind == TK_RECORD) {
      for (int j = 0; j < lm->ntypes; j++)
        if (lm->types[j] == t->to) {
          m->rtPtrTag[i] = m->rtTag[j];
          m->rtPtrSize[i] = t->to->payload;
          break;
        }
    }
  }
  /* globals segment + array initialization */
  m->globals = calloc(lm->globalSize ? lm->globalSize : 1, sizeof(Cell));
  for (Obj *o = lm->exportedVars; o; o = o->next) {
    if (o->type->kind == TK_ARRAY) {
      m->globals[o->offset] = allocArrayObj(vm, o->type);
    }
  }
  /* string pool */
  m->strRefs = calloc(lm->nstrings ? lm->nstrings : 1, sizeof(int));
  for (int i = 0; i < lm->nstrings; i++) {
    int len = (int)strlen(lm->strings[i]);
    Type *st = mkArrayType(typeChar, 1, (int[]){len + 1});
    int h = HEAP_IDX(allocArrayObj(vm, st)); /* strRefs stays raw; CONST_S tags at push */
    int hdr = 1 + 3;
    for (int j = 0; j <= len; j++) vm->heap[h + hdr + j] = (unsigned char)lm->strings[i][j];
    m->strRefs[i] = h;
  }
  return m;
}

static VMMod *loadMod(VM *vm, const char *name, const char *dir, int *tc) {
  VMMod *existing = findMod(vm, name);
  if (existing) return existing;
  char path[600];
  if (!findModuleFile(name, dir, 0, path, sizeof path)) {
    fprintf(stderr, "cannot load module '%s' (searched from '%s')\n", name, dir);
    exit(1);
  }
  LoadedModule *lm = loadModuleFile(path);
  if (!lm) {
    fprintf(stderr, "cannot load module '%s' (%s)\n", name, path);
    exit(1);
  }
  return loadModMem(vm, lm, dir, tc);
}

/* per-application properties file (e.g. OC.props next to OC.obc, or <exe>.props
   next to an embedded exe), set by vmLoad/vmLoadMem before vmInit */
static char gAppProps[700];

static VM *vmInit(void) {
  initBasicTypes();
  VM *vm = calloc(1, sizeof(VM));
  /* initial heap (floor only — the heap grows dynamically x2 beyond it):
     default 8192 cells (64 KB); configurable via key "heap" in the global
     oberon.props (CWD, then $OBERON_HOME/oberon.props), overridden per-key by the
     application file (X.props next to X.obc), and by the OBERON_HEAP env var
     (cells, K/M/G suffixes ok) which wins over everything */
  long heap0 = obPropLongApp("heap", 8192, gAppProps[0] ? gAppProps : NULL);
  const char *e = getenv("OBERON_HEAP");
  if (e && e[0]) heap0 = obParseSize(e);
  if (heap0 < 1024) heap0 = 1024;
  vm->heapCap = heap0;
  /* 10/12: initial value stack size, same sources as the heap: OBERON_STACK env
     (cells, K/M/G ok) > <app>.props key "stack" > oberon.props > 65536.
     The stack still grows x2 on demand (push), this is only the initial capacity. */
  long stack0 = obPropLongApp("stack", 65536, gAppProps[0] ? gAppProps : NULL);
  e = getenv("OBERON_STACK");
  if (e && e[0]) stack0 = obParseSize(e);
  if (stack0 < 4096) stack0 = 4096;
  if (stack0 > 67108864L) stack0 = 67108864L;
  vm->heap = calloc(vm->heapCap, sizeof(Cell));
  vm->mark = calloc(vm->heapCap, 1);
  vm->blkSize = calloc(vm->heapCap, sizeof(int));
  vm->heapUsed = 1; /* cell 0 reserved: ref 0 == NIL */
  vm->freeHead = 0;
  vm->gcNext = 0;   /* 10/12: premier findFree manquant déclenche un GC, qui arme gcNext */
  vm->stackCap = stack0;
  vm->stack = calloc(vm->stackCap, sizeof(Cell));
  rtInitHandlers(vm);
  vm->frameCap = 1024;
  vm->frames = calloc(vm->frameCap, sizeof(Frame));
  vmTagBaseCap = 256;
  vmTagBase = calloc(vmTagBaseCap, sizeof(int));
  tagCounter = 0;
  return vm;
}

VM *vmLoad(const char *mainObcPath) {
  obAppPropsPath(gAppProps, sizeof gAppProps, mainObcPath); /* <dir>/<name>.props */
  VM *vm = vmInit();
  /* dir of main file */
  char dir[600];
  strcpy(dir, ".");
  const char *slash = strrchr(mainObcPath, '/');
  const char *bslash = strrchr(mainObcPath, '\\');
  const char *sep = slash > bslash ? slash : bslash;
  if (sep) {
    size_t n = sep - mainObcPath;
    if (n >= sizeof dir) n = sizeof dir - 1;
    memcpy(dir, mainObcPath, n);
    dir[n] = 0;
  }
  /* module name from file base name */
  const char *base = sep ? sep + 1 : mainObcPath;
  char name[64];
  strncpy(name, base, 63);
  char *dot = strrchr(name, '.');
  if (dot) *dot = 0;
  loadMod(vm, name, dir, &tagCounter);
  vm->running = 1;
  vm->haltCode = 0;
  return vm;
}

/* load the main module from an embedded .obc byte array (ob2c --embed);
   imports still resolve from the search path starting at `dir` */
VM *vmLoadMem(const unsigned char *data, size_t len, const char *dir) {
  obAppPropsPath(gAppProps, sizeof gAppProps, NULL); /* embedded: <exedir>/<exebase>.props */
  VM *vm = vmInit();
  LoadedModule *lm = loadModuleMem(data, len);
  if (!lm) {
    fprintf(stderr, "cannot load embedded module (bad .obc data)\n");
    exit(1);
  }
  loadModMem(vm, lm, dir ? dir : ".", &tagCounter);
  vm->running = 1;
  vm->haltCode = 0;
  return vm;
}

/* ---------- builtins ---------- */
void callBuiltin(VM *vm, int id, int base, int nparams) {
  Cell *arg = &vm->stack[base];
  if (id >= 80) { if (ffiBuiltin(vm, id, arg, base)) return; }
  if (id >= 60 && id <= 70)
    vmRuntimeError(vm, "builtin SQLite 60-70 removed: use lib/Sqlite.Mod over SYSTEM FFI (CALLC/LOADLIB/SYMBOL)");
  switch (id) {
    case 0: /* Out.Int(x, w) */
      printf("%*d", (int)(int32_t)arg[1], (int)(int32_t)arg[0]);
      break;
    case 1: /* Out.Real(x, w) */
      printf("%*g", (int)(int32_t)arg[1], cellToDouble(arg[0]));
      break;
    case 2: /* Out.Char(c) */
      putchar((int)(int32_t)arg[0]);
      break;
    case 3: { /* Out.String(s) */
      Cell ref = HEAP_IDX(arg[0]);
      if (ref == 0) break;
      int ndim = (int)-vm->heap[ref];
      int total = (int)vm->heap[ref + ndim + 1];
      int hdr = ndim + 3;
      for (int i = 0; i < total; i++) {
        Cell c = vm->heap[ref + hdr + i];
        if (c == 0) break;
        putchar((int)c);
      }
      break;
    }
    case 4: /* Out.Ln */
      putchar('\n');
      break;
    case 5: { /* In.Int(VAR x) */
      int v = 0;
      if (scanf("%d", &v) != 1) v = 0;
      memWrite(vm, arg[0], v);
      break;
    }
    case 6: { /* In.Real(VAR x) */
      double d = 0;
      if (scanf("%lf", &d) != 1) d = 0;
      memWrite(vm, arg[0], cellFromDouble(d));
      break;
    }
    case 7: { /* In.Char(VAR c) */
      int c;
      do { c = getchar(); } while (c == ' ' || c == '\t' || c == '\n' || c == '\r');
      if (c == EOF) c = 0;
      memWrite(vm, arg[0], c);
      break;
    }
    case 8: { /* In.Line(VAR s) : s is array of char; arg is slot addr */
      Cell slotAddr = arg[0];
      Cell ref = HEAP_IDX(memRead(vm, slotAddr));
      int ndim = (int)-vm->heap[ref];
      int total = (int)vm->heap[ref + ndim + 1];
      int hdr = ndim + 3;
      char buf[4096];
      int c;
      do { c = getchar(); } while (c == ' ' || c == '\t' || c == '\n' || c == '\r');
      if (c == EOF) buf[0] = 0;
      else { ungetc(c, stdin); if (!fgets(buf, sizeof buf, stdin)) buf[0] = 0; }
      int n = (int)strlen(buf);
      while (n > 0 && (buf[n - 1] == '\n' || buf[n - 1] == '\r')) buf[--n] = 0;
      if (n > total - 1) n = total - 1;
      for (int i = 0; i < n; i++) vm->heap[ref + hdr + i] = (unsigned char)buf[i];
      vm->heap[ref + hdr + n] = 0;
      break;
    }
    case 9: /* HALT(n) */
      vm->haltCode = (int)(int32_t)arg[0];
      vm->running = 0;
      break;
    case 10: /* Out.Long(x, w) */
      printf("%*lld", (int)(int32_t)arg[1], (long long)(int64_t)arg[0]);
      break;
    case 11: /* Out.Byte(b) : raw byte to stdout */
      fputc((int)((int32_t)arg[0] & 0xFF), stdout);
      break;
    case 12: { /* In.Byte(VAR b) : raw byte from stdin, -1 at EOF */
      int c = getchar();
      memWrite(vm, arg[0], c == EOF ? -1 : c);
      break;
    }
    case 20: { /* Files.Open(name): File or NIL */
      char nm[1024];
      refToStr(vm, arg[0], nm, sizeof nm);
      FILE *fp = fopen(nm, "rb");
      vm->stack[base] = fp ? fileAlloc(vm, fp) : 0;
      break;
    }
    case 21: { /* Files.Create(name): File or NIL */
      char nm[1024];
      refToStr(vm, arg[0], nm, sizeof nm);
      FILE *fp = fopen(nm, "wb");
      vm->stack[base] = fp ? fileAlloc(vm, fp) : 0;
      break;
    }
    case 22: { /* Files.Close(f) */
      FILE *fp = fileOf(vm, arg[0]);
      if (fp) {
        int handle = (int)vm->heap[HEAP_IDX(arg[0]) + 2];
        fclose(fp);
        fileTab[handle - 1] = NULL;
      }
      break;
    }
    case 23: { /* Files.ReadByte(f): INTEGER, -1 at EOF */
      FILE *fp = fileOf(vm, arg[0]);
      int c = fp ? fgetc(fp) : EOF;
      if (c == EOF) vm->heap[HEAP_IDX(arg[0]) + 3] = 1;
      vm->stack[base] = c == EOF ? -1 : c;
      break;
    }
    case 24: /* Files.WriteByte(f, b) */
      if (fileOf(vm, arg[0])) fputc((int)(int32_t)arg[1] & 0xFF, fileOf(vm, arg[0]));
      break;
    case 25: { /* Files.Read(f, buf, len): INTEGER count — one char per heap cell */
      FILE *fp = fileOf(vm, arg[0]);
      Cell ref = HEAP_IDX(arg[1]);
      int len = (int)(int32_t)arg[2];
      int n = 0;
      if (fp && ref) {
        int ndim = (int)-vm->heap[ref];
        int total = (int)vm->heap[ref + ndim + 1];
        int hdr = ndim + 3;
        if (len > total) len = total;
        for (int i = 0; i < len; i++) {
          int c = fgetc(fp);
          if (c == EOF) { vm->heap[HEAP_IDX(arg[0]) + 3] = 1; break; }
          vm->heap[ref + hdr + i] = c;
          n++;
        }
      }
      vm->stack[base] = n;
      break;
    }
    case 26: { /* Files.Write(f, buf, len) — one char per heap cell */
      FILE *fp = fileOf(vm, arg[0]);
      Cell ref = HEAP_IDX(arg[1]);
      int len = (int)(int32_t)arg[2];
      if (fp && ref) {
        int ndim = (int)-vm->heap[ref];
        int total = (int)vm->heap[ref + ndim + 1];
        int hdr = ndim + 3;
        if (len > total) len = total;
        for (int i = 0; i < len; i++)
          fputc((int)(vm->heap[ref + hdr + i] & 0xFF), fp);
      }
      break;
    }
    case 27: { /* Files.Eof(f): BOOLEAN */
      FILE *fp = fileOf(vm, arg[0]);
      int e = fp ? (vm->heap[HEAP_IDX(arg[0]) + 3] || feof(fp)) : 1;
      vm->stack[base] = e;
      break;
    }
    case 28: { /* Files.Length(f): LONGINT */
      FILE *fp = fileOf(vm, arg[0]);
      long len = 0;
      if (fp) {
        long cur = ftell(fp);
        fseek(fp, 0, SEEK_END);
        len = ftell(fp);
        fseek(fp, cur, SEEK_SET);
      }
      vm->stack[base] = len;
      break;
    }
    case 29: { /* Files.Pos(f): LONGINT */
      FILE *fp = fileOf(vm, arg[0]);
      vm->stack[base] = fp ? ftell(fp) : 0;
      break;
    }
    case 30: { /* Files.Set(f, pos) */
      FILE *fp = fileOf(vm, arg[0]);
      if (fp) fseek(fp, (long)(int64_t)arg[1], SEEK_SET);
      break;
    }
    case 31: { /* Files.Delete(name): BOOLEAN */
      char nm[1024];
      refToStr(vm, arg[0], nm, sizeof nm);
      vm->stack[base] = remove(nm) == 0;
      break;
    }
    case 32: { /* Files.Exists(name): BOOLEAN */
      char nm[1024];
      refToStr(vm, arg[0], nm, sizeof nm);
      FILE *fp = fopen(nm, "rb");
      if (fp) fclose(fp);
      vm->stack[base] = fp != NULL;
      break;
    }
    case 40: /* SYSTEM.BAND(a, b): LONGINT */
      vm->stack[base] = (Cell)((int64_t)arg[0] & (int64_t)arg[1]);
      break;
    case 41: /* SYSTEM.BOR(a, b): LONGINT */
      vm->stack[base] = (Cell)((int64_t)arg[0] | (int64_t)arg[1]);
      break;
    case 42: /* SYSTEM.BXOR(a, b): LONGINT */
      vm->stack[base] = (Cell)((int64_t)arg[0] ^ (int64_t)arg[1]);
      break;
    case 43: /* SYSTEM.BNOT(a): LONGINT */
      vm->stack[base] = (Cell)(~(int64_t)arg[0]);
      break;
    case 44: { /* SYSTEM.LSH(x, n): shift left if n>=0, logical right if n<0 */
      uint64_t u = (uint64_t)(int64_t)arg[0];
      int n = (int)(int32_t)arg[1];
      uint64_t r = (n >= 0) ? (u << (n & 63)) : (u >> ((-n) & 63));
      vm->stack[base] = (Cell)(int64_t)r;
      break;
    }
    case 45: { /* SYSTEM.ROT(x, n): rotate left by n mod 64 (negative n -> right) */
      uint64_t u = (uint64_t)(int64_t)arg[0];
      int n = (int)(int32_t)arg[1] & 63;
      uint64_t r = (u << n) | (u >> ((64 - n) & 63));
      vm->stack[base] = (Cell)(int64_t)r;
      break;
    }
    case 46: { /* SYSTEM.BIT(x, n): BOOLEAN */
      int n = (int)(int32_t)arg[1] & 63;
      vm->stack[base] = ((int64_t)arg[0] >> n) & 1;
      break;
    }
    case 47: /* SYSTEM.ARGC: INTEGER (program args, after the .obc path) */
      vm->stack[base] = sysArgc;
      break;
    case 48: { /* SYSTEM.ARGV(i, VAR s): copy program arg i into char array s */
      Cell slotAddr = arg[1];
      Cell ref = HEAP_IDX(memRead(vm, slotAddr));
      if (!ref) vmRuntimeError(vm, "ARGV: NIL array");
      int ndim = (int)-vm->heap[ref];
      int total = (int)vm->heap[ref + ndim + 1];
      int hdr = ndim + 3;
      int i = (int)(int32_t)arg[0];
      const char *s = (sysArgv && i >= 0 && i < sysArgc) ? sysArgv[i] : "";
      int n = (int)strlen(s);
      if (n > total - 1) n = total - 1;
      for (int k = 0; k < n; k++) vm->heap[ref + hdr + k] = (unsigned char)s[k];
      vm->heap[ref + hdr + n] = 0;
      break;
    }
    case 49: /* SYSTEM.TICKS: LONGINT, milliseconds */
      vm->stack[base] = (Cell)(int64_t)((int64_t)clock() * 1000 / CLOCKS_PER_SEC);
      break;
    case 50: /* SYSTEM.EXIT(code) */
      vm->haltCode = (int)(int32_t)arg[0];
      vm->running = 0;
      break;
    case 51: /* SYSTEM.L2I(x: LONGINT): INTEGER — truncate to 32 bits */
      vm->stack[base] = (Cell)(int32_t)(int64_t)arg[0];
      break;
    case 52: /* SYSTEM.REALBITS(x: REAL): LONGINT — a REAL cell already holds the double bits */
      vm->stack[base] = arg[0];
      break;
    case 53: /* SYSTEM.BITSREAL(b: LONGINT): REAL — identity at cell level */
      vm->stack[base] = arg[0];
      break;
    case 54: /* SYSTEM.I2REAL(x: INTEGER): REAL */
      vm->stack[base] = cellFromDouble((double)(int32_t)arg[0]);
      break;
    case 92: { /* BYTECHK(v): BYTE range check 0..255, value passes through (Oberon-07) */
      Cell v = arg[0];
      if ((int64_t)v < 0 || (int64_t)v > 255)
        vmRuntimeErrorC(vm, EX_INDEX, "BYTE value out of range 0..255");
      vm->stack[base] = v;
      break;
    }
    case 93: { /* PACK(VAR x: REAL; n: INTEGER) : x := x * 2^n (Oberon-07) */
      Cell a = arg[0]; /* address of x */
      double x = cellToDouble(memRead(vm, a));
      int n = (int)(int32_t)arg[1];
      memWrite(vm, a, cellFromDouble(ldexp(x, n)));
      break;
    }
    case 94: { /* UNPK(VAR x: REAL; VAR n: INTEGER) : n := exponent, x normalized to [1,2) */
      Cell ax = arg[0], an = arg[1];
      double x = cellToDouble(memRead(vm, ax));
      if (x == 0.0) { memWrite(vm, ax, cellFromDouble(0.0)); memWrite(vm, an, 0); }
      else {
        int e;
        double m = frexp(x, &e); /* x = m * 2^e, 0.5 <= |m| < 1 */
        memWrite(vm, ax, cellFromDouble(m * 2.0)); /* normalize to 1 <= |x| < 2 */
        memWrite(vm, an, (Cell)(e - 1)); /* x_orig = x_new * 2^n */
      }
      break;
    }
    case 96: /* SYSTEM.ADR(VAR x): LONGINT — the VAR arg is already the tagged address */
      vm->stack[base] = arg[0];
      break;
    case 97: /* SYSTEM.GET(a, VAR v): v := mem[a] */
      memWrite(vm, arg[1], memRead(vm, arg[0]));
      break;
    case 98: /* SYSTEM.PUT(a, v): mem[a] := v */
      memWrite(vm, arg[0], arg[1]);
      break;
    case 99: /* SYSTEM.VAL(T, x): cell-level identity (parser emits no call; defensive) */
      vm->stack[base] = arg[1];
      break;
    case 100: /* SYSTEM.HEAPCAP(): capacity of the VM heap in cells (floor from props/env; grows x2) */
      vm->stack[base] = (Cell)vm->heapCap;
      break;
    case 117: /* SYSTEM.TIME(): LONGINT — Unix time, UTC seconds since 1970-01-01 (16/12) */
      vm->stack[base] = (Cell)(int64_t)time(NULL);
      break;
    case 116: /* SYSTEM.STACKCAP(): capacity of the value stack in cells (10/12, floor from OBERON_STACK/props; grows x2) */
      vm->stack[base] = (Cell)vm->stackCap;
      break;
    case 115: /* SYSTEM.GC(): force mark-sweep, return heapUsed */
      vmGC(vm);
      vm->stack[base] = (Cell)vm->heapUsed;
      break;
    case 101: { /* SYSTEM.RUN(cmd): LONGINT — run via shell, inherit stdio, return exit code */
      char cmd[1024];
      refToStr(vm, arg[0], cmd, sizeof cmd);
      vm->stack[base] = (Cell)obProcRun(cmd);
      break;
    }
    case 102: { /* SYSTEM.CAPTURE(cmd, VAR out, VAR err): LONGINT — capture stdout/stderr */
      char cmd[1024];
      refToStr(vm, arg[0], cmd, sizeof cmd);
      Cell outRef = HEAP_IDX(memRead(vm, arg[1]));
      Cell errRef = HEAP_IDX(memRead(vm, arg[2]));
      int outCap = outRef ? (int)vm->heap[outRef + (-(int)vm->heap[outRef]) + 1] : 0;
      int errCap = errRef ? (int)vm->heap[errRef + (-(int)vm->heap[errRef]) + 1] : 0;
      char *ob = (char *)malloc(outCap > 0 ? outCap : 1);
      char *eb = (char *)malloc(errCap > 0 ? errCap : 1);
      long rc = obProcIO(cmd, NULL, 0, ob, outCap, eb, errCap);
      strToArray(vm, arg[1], ob);
      strToArray(vm, arg[2], eb);
      free(ob); free(eb);
      vm->stack[base] = (Cell)rc;
      break;
    }
    case 104: vm->stack[base] = (Cell)obNetListen((int)(int32_t)arg[0]); break;            /* Net.TCPListen(port) */
    case 105: vm->stack[base] = (Cell)obNetAccept(arg[0]); break;                            /* Net.TCPAccept(ls) */
    case 106: { char host[256]; refToStr(vm, arg[0], host, sizeof host);                     /* Net.TCPConnect(host, port) */
                vm->stack[base] = (Cell)obNetConnect(host, (int)(int32_t)arg[1]); break; }
    case 107: vm->stack[base] = (Cell)obNetUDPBind((int)(int32_t)arg[0]); break;              /* Net.UDPBind(port) */
    case 108: { /* Net.Send(s, VAR buf, len) */
      long len = arg[2];
      char *cb = (char *)malloc(len > 0 ? len : 1);
      refToBuf(vm, memRead(vm, arg[1]), cb, len);
      vm->stack[base] = (Cell)obNetSend(arg[0], cb, len);
      free(cb); break;
    }
    case 109: { /* Net.Recv(s, VAR buf, max) -> n (0 closed, -1 err) */
      long max = arg[2];
      char *cb = (char *)malloc(max > 0 ? max : 1);
      long n = obNetRecv(arg[0], cb, max);
      if (n > 0) bufToRef(vm, arg[1], cb, n);
      vm->stack[base] = (Cell)n;
      free(cb); break;
    }
    case 110: { /* Net.SendTo(s, VAR buf, len, host, port) */
      long len = arg[2];
      char host[256];
      refToStr(vm, arg[3], host, sizeof host);
      char *cb = (char *)malloc(len > 0 ? len : 1);
      refToBuf(vm, memRead(vm, arg[1]), cb, len);
      vm->stack[base] = (Cell)obNetSendTo(arg[0], cb, len, host, (int)(int32_t)arg[4]);
      free(cb); break;
    }
    case 111: { /* Net.RecvFrom(s, VAR buf, max, VAR host, VAR port) -> n */
      long max = arg[2];
      char host[64]; long port = 0;
      char *cb = (char *)malloc(max > 0 ? max : 1);
      long n = obNetRecvFrom(arg[0], cb, max, host, sizeof host, &port);
      if (n > 0) bufToRef(vm, arg[1], cb, n);
      strToArray(vm, arg[3], host);
      memWrite(vm, arg[4], (Cell)port);
      vm->stack[base] = (Cell)n;
      free(cb); break;
    }
    case 112: obNetClose(arg[0]); break;                                                     /* Net.Close(s) */
    case 113: vm->stack[base] = (Cell)obNetSetTimeout(arg[0], arg[1]); break;                 /* Net.SetTimeout(s, ms) */
    case 114: vm->stack[base] = (Cell)obNetGetPort(arg[0]); break;                            /* Net.GetPort(s) */
    case 103: { /* SYSTEM.PIPE(cmd, in, VAR out, VAR err): LONGINT — + feed stdin from in */
      char cmd[1024], in[65536];
      refToStr(vm, arg[0], cmd, sizeof cmd);
      refToStr(vm, arg[1], in, sizeof in);
      Cell outRef = HEAP_IDX(memRead(vm, arg[2]));
      Cell errRef = HEAP_IDX(memRead(vm, arg[3]));
      int outCap = outRef ? (int)vm->heap[outRef + (-(int)vm->heap[outRef]) + 1] : 0;
      int errCap = errRef ? (int)vm->heap[errRef + (-(int)vm->heap[errRef]) + 1] : 0;
      char *ob = (char *)malloc(outCap > 0 ? outCap : 1);
      char *eb = (char *)malloc(errCap > 0 ? errCap : 1);
      long rc = obProcIO(cmd, in, (long)strlen(in), ob, outCap, eb, errCap);
      strToArray(vm, arg[2], ob);
      strToArray(vm, arg[3], eb);
      free(ob); free(eb);
      vm->stack[base] = (Cell)rc;
      break;
    }
    default:
      vmRuntimeError(vm, "unknown builtin");
  }
  (void)nparams;
}

/* ---------- floored division ---------- */
void idivmod(Cell a, Cell b, Cell *q, Cell *r) {
  if (b == 0) { *q = 0; *r = 0; return; } /* caller checks */
  Cell qq = a / b, rr = a % b;
  if (rr != 0 && ((rr < 0) != (b < 0))) { qq -= 1; rr += b; }
  *q = qq; *r = rr;
}


int builtinHasResult(int id) {
  switch (id) {
    case 20: case 21: case 23: case 25: case 27:
    case 28: case 29: case 31: case 32:
    case 40: case 41: case 42: case 43: case 44: case 45: case 46:
    case 47: case 49:
    case 51: case 52: case 53: case 54:
    case 80: case 81: case 82: case 84: case 86: case 88: case 90: case 91: /* FFI w/ result */
    case 92: /* BYTECHK: 1 param, 1 result (value passes through, range-checked) */
    case 95: /* CALLCA */
    case 96: /* SYSTEM.ADR */
    case 99: /* SYSTEM.VAL (defensive) */
    case 100: /* SYSTEM.HEAPCAP */
    case 116: /* SYSTEM.STACKCAP (10/12) */
    case 117: /* SYSTEM.TIME (16/12) */
    case 101: case 102: case 103: /* RUN / CAPTURE / PIPE */
    case 115: /* SYSTEM.GC */
    case 104: case 105: case 106: case 107: case 108: case 109: /* Net with result */
    case 110: case 111: case 113: case 114:
      return 1;
  }
  return 0;
}

int builtinNparams(int id) {
  switch (id) {
    case 0: case 1: return 2;   /* Out.Int, Out.Real */
    case 2: case 3: return 1;   /* Out.Char, Out.String */
    case 4: return 0;           /* Out.Ln */
    case 5: case 6: case 7: case 8: return 1; /* In.* */
    case 9: return 1;           /* HALT */
    case 10: return 2;          /* Out.Long */
    case 11: return 1;          /* Out.Byte */
    case 12: return 1;          /* In.Byte */
    case 20: case 21: return 1; /* Files.Open/Create */
    case 22: case 23: case 27: case 28: case 29: return 1;
    case 24: case 30: return 2; /* WriteByte, Set */
    case 25: case 26: return 3; /* Read, Write */
    case 31: case 32: return 1; /* Delete, Exists */
    case 40: case 41: case 42: case 44: case 45: case 46: case 48: return 2; /* SYSTEM */
    case 43: case 50: case 51: case 52: case 53: case 54: return 1; /* BNOT, EXIT, casts */
    case 80: return 10;                                   /* CALLC(fn, n, a0..a7) */
    case 81: case 83: case 84: case 86: case 87: case 88: case 91: return 1; /* FFI 1 param */
    case 82: case 85: case 89: case 90: return 2;         /* SYMBOL/STR/POKE/GETENV */
    case 92: return 1;            /* BYTECHK(v) */
    case 93: case 94: return 2;   /* PACK(x, n), UNPK(x, n) */
    case 95: return 3;            /* CALLCA(fn, n, argsPtr) */
    case 96: return 1;            /* SYSTEM.ADR(VAR x) */
    case 97: case 98: return 2;   /* SYSTEM.GET(a, VAR v), PUT(a, v) */
    case 99: return 2;            /* SYSTEM.VAL(T, x) */
    case 101: return 1;           /* SYSTEM.RUN(cmd) */
    case 102: return 3;           /* SYSTEM.CAPTURE(cmd, VAR out, VAR err) */
    case 103: return 4;           /* SYSTEM.PIPE(cmd, in, VAR out, VAR err) */
    case 104: case 105: case 107: case 112: case 114: return 1;  /* Net: listen/accept/udpbind/close/getport */
    case 106: case 113: return 2;                                  /* connect(host,port), settimeout(s,ms) */
    case 108: case 109: return 3;                                  /* send/recv(s, buf, len) */
    case 110: case 111: return 5;                                  /* sendto/recvfrom */
    /* 47 (ARGC), 49 (TICKS): 0 params -> default */
  }
  return 0;
}

/* ---------- driver ---------- */
void rtEnterBody(VM *vm) {
  /* Oberon semantics: EVERY module body (proc 0) runs at startup, dependencies
     first.  We push one frame per module, main module (0) at the bottom, so the
     interpreter pops them in order: last loaded (deepest import) runs first,
     main body runs last; when it RETs, fp == 0 and the VM stops. */
  vm->fp = 0;
  vm->sp = 0;
  for (int m = 0; m < vm->nmods; m++) {
    VMMod *mm = vm->mods[m];
    int nl = mm->lm->procs[0].nlocals;
    if ((size_t)(vm->sp + nl + 1) > vm->stackCap) {
      while (vm->stackCap < (size_t)(vm->sp + nl + 1)) vm->stackCap *= 2;
      vm->stack = realloc(vm->stack, vm->stackCap * sizeof(Cell));
    }
    if (vm->fp >= vm->frameCap) {
      vm->frameCap *= 2;
      vm->frames = realloc(vm->frames, vm->frameCap * sizeof(Frame));
    }
    Frame *f = &vm->frames[vm->fp++];
    f->mod = m; f->proc = 0; f->pc = 0; f->base = vm->sp; f->slink = -1;
    f->extra = 0; f->cref = 0;
    vm->sp += nl;
  }
}
