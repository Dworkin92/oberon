#include "module.h"
#include <ctype.h>
#include <stdlib.h>
#ifdef _WIN32
#include <windows.h>
#else
#include <unistd.h>
#endif

/* ---------- install layout: OBERON_HOME / OBERON_PATH ----------
 *
 * Module search order (first match wins, so OBERON_PATH can override):
 *   1. dir of the current .Mod/.obc file (D)
 *   2. D/../lib, D/../../lib            (legacy project layout)
 *   3. OBERON_PATH entries, built as: "." (CWD) first, then the env var
 *      entries in order (separator ';' on Windows, ':' on POSIX),
 *      then $OBERON_HOME/lib appended if not already present.
 * OBERON_HOME defaults to the directory of the running executable with a
 * trailing /bin (or \bin) stripped.
 */

int obExePath(char *buf, int cap) {
#ifdef _WIN32
  return GetModuleFileNameA(NULL, buf, (DWORD)cap) > 0;
#else
  ssize_t n = readlink("/proc/self/exe", buf, (size_t)cap - 1);
  if (n <= 0) return 0;
  buf[n] = 0;
  return 1;
#endif
}

void obOberonHome(char *buf, int cap) {
  const char *h = getenv("OBERON_HOME");
  if (h && h[0]) { snprintf(buf, (size_t)cap, "%s", h); return; }
  char exe[600];
  if (obExePath(exe, sizeof exe)) {
    char *sep = strrchr(exe, '/');
    char *bs = strrchr(exe, '\\');
    if (bs && bs > sep) sep = bs;
    if (sep) *sep = 0; else snprintf(exe, sizeof exe, ".");
    size_t n = strlen(exe);
    if (n >= 4 && (exe[n-4] == '/' || exe[n-4] == '\\') &&
        tolower((unsigned char)exe[n-3]) == 'b' &&
        tolower((unsigned char)exe[n-2]) == 'i' &&
        tolower((unsigned char)exe[n-1]) == 'n')
      exe[n-4] = 0; /* strip trailing /bin */
    snprintf(buf, (size_t)cap, "%s", exe);
  } else {
    snprintf(buf, (size_t)cap, ".");
  }
}

int obSearchDirs(const char *fromDir, char dirs[][600], int maxDirs) {
  int n = 0;
#define ADDD(d) do { if (n < maxDirs) snprintf(dirs[n++], 600, "%s", (d)); } while (0)
  char b[600];
  ADDD(fromDir);
  snprintf(b, sizeof b, "%s/../lib", fromDir); ADDD(b);
  snprintf(b, sizeof b, "%s/../../lib", fromDir); ADDD(b);
  snprintf(b, sizeof b, "%s/../../selfhost", fromDir); ADDD(b);
  /* OBERON_PATH: "." (CWD) en tete */
  ADDD(".");
  char home[600], libdir[600];
  obOberonHome(home, sizeof home);
  snprintf(libdir, sizeof libdir, "%s/lib", home);
  int haveLib = 0;
  const char *pth = getenv("OBERON_PATH");
  if (pth && pth[0]) {
#ifdef _WIN32
    const char *sep = ";";   /* ':' existe dans les lettres de lecteur Windows */
#else
    const char *sep = ":";
#endif
    char tmp[2048];
    snprintf(tmp, sizeof tmp, "%s", pth);
    char *save = NULL;
    for (char *tok = strtok_r(tmp, sep, &save); tok; tok = strtok_r(NULL, sep, &save)) {
      if (!tok[0]) continue;      /* entree vide = CWD, deja ajoute via "." */
      ADDD(tok);
      if (strcmp(tok, libdir) == 0) haveLib = 1;
    }
  }
  if (!haveLib) ADDD(libdir);
#undef ADDD
  return n;
}

/* ---------- properties file (Java-style *.prop) ----------
 * obPropLong(key, dflt): read key=value from "oberon.props" in the CWD first,
 * then "$OBERON_HOME/oberon.props". Lines: key=value, '#' comments, blank lines
 * ignored, whitespace trimmed. Values accept K/M/G suffixes (x1024). */
long obParseSize(const char *s) { /* number with optional K/M/G suffix */
  while (*s == ' ' || *s == '\t') s++;
  char *end = NULL;
  long v = strtol(s, &end, 10);
  if (end && end != s) {
    while (*end == ' ' || *end == '\t') end++;
    if (*end == 'K' || *end == 'k') v *= 1024L;
    else if (*end == 'M' || *end == 'm') v *= 1024L * 1024L;
    else if (*end == 'G' || *end == 'g') v *= 1024L * 1024L * 1024L;
  }
  return v;
}

/* read key=value from ONE properties file; *found set if the key was present */
long obPropFileLong(const char *path, const char *key, long dflt, int *found) {
  if (found) *found = 0;
  FILE *f = fopen(path, "r");
  if (!f) return dflt;
  char line[512];
  size_t klen = strlen(key);
  long val = dflt;
  while (fgets(line, sizeof line, f)) {
    char *s = line;
    while (*s == ' ' || *s == '\t') s++;
    if (*s == '#' || *s == '!' || *s == '\n' || *s == '\r' || *s == 0) continue;
    if (strncmp(s, key, klen) != 0 || (s[klen] != '=' && s[klen] != ':')) continue;
    s += klen + 1;
    char *e = s + strlen(s);
    while (e > s && (e[-1] == '\n' || e[-1] == '\r' || e[-1] == ' ' || e[-1] == '\t')) *--e = 0;
    val = obParseSize(s);
    if (found) *found = 1;
    break;
  }
  fclose(f);
  return val;
}

long obPropLong(const char *key, long dflt) {
  char path[700], home[600];
  const char *cands[2];
  cands[0] = "oberon.props";
  obOberonHome(home, sizeof home);
  snprintf(path, sizeof path, "%s/oberon.props", home);
  cands[1] = path;
  for (int c = 0; c < 2; c++) {
    int found = 0;
    long val = obPropFileLong(cands[c], key, dflt, &found);
    if (found) return val;
  }
  return dflt;
}

/* obPropLongApp(key, dflt, appPath): global oberon.props (CWD, then $OBERON_HOME)
 * gives the defaults, then the per-application file appPath (e.g. "OC.props" next to
 * "OC.obc") overrides per key. appPath == NULL -> global only. */
long obPropLongApp(const char *key, long dflt, const char *appPath) {
  long v = obPropLong(key, dflt);
  if (appPath && appPath[0]) {
    int found = 0;
    long a = obPropFileLong(appPath, key, dflt, &found);
    if (found) v = a;
  }
  return v;
}

/* build the per-application properties path:
 * obcPath != NULL -> "<dir>/<name>.props" next to the .obc (e.g. OC.obc -> OC.props)
 * obcPath == NULL -> "<exedir>/<exebase>.props" next to the running exe (embedded mode) */
void obAppPropsPath(char *buf, int cap, const char *obcPath) {
  char src[600];
  if (obcPath && obcPath[0]) snprintf(src, sizeof src, "%s", obcPath);
  else if (!obExePath(src, sizeof src)) { buf[0] = 0; return; }
  char *sep = strrchr(src, '/');
  char *bs = strrchr(src, '\\');
  if (bs && bs > sep) sep = bs;
  const char *base = sep ? sep + 1 : src;
  char dir[600], nm[300];
  if (sep) {
    size_t n = (size_t)(sep - src);
    if (n >= sizeof dir) n = sizeof dir - 1;
    memcpy(dir, src, n); dir[n] = 0;
  } else snprintf(dir, sizeof dir, ".");
  snprintf(nm, sizeof nm, "%s", base);
  char *dot = strrchr(nm, '.');
  if (dot) *dot = 0;
  snprintf(buf, (size_t)cap, "%s/%s.props", dir, nm);
}

/* ---------- write ---------- */

void wU8(FILE *f, int v) { fputc(v & 0xFF, f); }
void wU32(FILE *f, uint32_t v) {
  fputc(v & 0xFF, f); fputc((v >> 8) & 0xFF, f);
  fputc((v >> 16) & 0xFF, f); fputc((v >> 24) & 0xFF, f);
}
void wU64(FILE *f, uint64_t v) {
  for (int i = 0; i < 8; i++) fputc((int)(v >> (8 * i)) & 0xFF, f);
}
void wStr(FILE *f, const char *s) {
  int n = (int)strlen(s);
  wU32(f, (uint32_t)n);
  fwrite(s, 1, n, f);
}

static void writeType(Module *m, FILE *f, TypeDef *td) {
  Type *t = td->t;
  wU8(f, t->kind);
  wStr(f, t->name);
  wStr(f, t->defMod);   /* 12/12: format v2 — module définissant le type (canonicalisation cross-module) */
  wU8(f, td->exported);
  switch (t->kind) {
    case TK_ARRAY:
      if (t->isOpen) wU32(f, 0xFFFFFFFFu); /* sentinel: open array param, no dims stored */
      else {
        wU32(f, t->ndim);
        for (int i = 0; i < t->ndim; i++) wU32(f, t->dims[i]);
      }
      wU32(f, typeIndex(m, t->elem));
      break;
    case TK_RECORD: {
      wU32(f, t->payload);
      wU32(f, t->base ? (uint32_t)typeIndex(m, t->base) : 0xFFFFFFFFu);
      int nf = 0;
      for (Field *fl = t->fields; fl; fl = fl->next) nf++;
      wU32(f, nf);
      for (Field *fl = t->fields; fl; fl = fl->next) {
        wStr(f, fl->name);
        wU32(f, typeIndex(m, fl->type));
        wU32(f, fl->offset);
      }
      break;
    }
    case TK_POINTER:
      wU32(f, typeIndex(m, t->to));
      break;
    case TK_PROC: {
      wU32(f, (uint32_t)t->nparams);
      for (Obj *pa = t->params; pa; pa = pa->nextParam) {
        wU32(f, typeIndex(m, pa->type));
        wU8(f, pa->isVarParam);
      }
      wU32(f, t->result ? (uint32_t)typeIndex(m, t->result) : 0xFFFFFFFFu);
      break;
    }
    default:
      break;
  }
}

void registerTypeDeep(Module *m, Type *t) {
  if (!t || t->visited == gTypeStamp) return;
  t->visited = gTypeStamp;
  typeIndex(m, t);
  switch (t->kind) {
    case TK_ARRAY: registerTypeDeep(m, t->elem); break;
    case TK_RECORD:
      registerTypeDeep(m, t->base);
      for (Field *fl = t->fields; fl; fl = fl->next) registerTypeDeep(m, fl->type);
      break;
    case TK_POINTER: registerTypeDeep(m, t->to); break;
    case TK_PROC:
      for (Obj *pa = t->params; pa; pa = pa->nextParam) registerTypeDeep(m, pa->type);
      registerTypeDeep(m, t->result);
      break;
    default: break;
  }
}

void writeModule(Module *m, FILE *f) {
  /* register every reachable type first so the count is correct;
     fresh stamp so types shared with a previously compiled module
     (basic types, imported types) are re-registered for THIS module */
  gTypeStamp++;
  for (Obj *o = m->globals; o; o = o->nextGlobal) registerTypeDeep(m, o->type);
  for (Obj *o = m->consts; o; o = o->nextConst) registerTypeDeep(m, o->type); /* 12/12: types des constantes AVANT le count (sinon tidx hors section) */
  for (int i = 0; i < m->nprocs; i++) {
    Proc *p = &m->procs[i];
    for (int j = 0; j < p->nparams; j++) registerTypeDeep(m, p->params[j]->type);
    registerTypeDeep(m, p->result);
  }
  fwrite("OBC7", 1, 4, f);
  wU32(f, 2); /* version 2 (12/12): defMod sérialisé par type ; le loader accepte aussi v1 */
  wStr(f, m->name);
  wU32(f, m->nimports);
  for (int i = 0; i < m->nimports; i++) wStr(f, m->imports[i]);
  wU32(f, m->globalSize);
  int ng = 0;
  for (Obj *o = m->globals; o; o = o->nextGlobal) ng++;
  wU32(f, ng);
  for (Obj *o = m->globals; o; o = o->nextGlobal) {
    wStr(f, o->name);
    wU32(f, o->offset);
    wU32(f, typeIndex(m, o->type));
    wU8(f, o->exported);
  }
  { int i = 0; while (i < m->ntypes) { registerTypeDeep(m, m->types[i].t); i++; } } /* 09/12: register deps of declared-but-unused types BEFORE the count */
  wU32(f, m->ntypes);
  for (int i = 0; i < m->ntypes; i++) writeType(m, f, &m->types[i]);
  wU32(f, m->nprocs);
  for (int i = 0; i < m->nprocs; i++) {
    Proc *p = &m->procs[i];
    wStr(f, p->name);
    wU8(f, p->exported);
    wU8(f, p->isBody);
    wU32(f, p->nparams);
    for (int j = 0; j < p->nparams; j++) {
      Obj *pa = p->params[j];
      wStr(f, pa->name);
      wU32(f, typeIndex(m, pa->type));
      wU8(f, pa->isVarParam);
    }
    wU32(f, p->nlocals);
    wU8(f, p->hasResult);
    wU32(f, p->hasResult ? typeIndex(m, p->result) : 0xFFFFFFFFu);
    wU32(f, p->code.len);
    fwrite(p->code.b, 1, p->code.len, f);
  }
  wU32(f, m->nstrings);
  for (int i = 0; i < m->nstrings; i++) wStr(f, m->strings[i]);
  /* consts section (appended at the end; old readers stop after strings) */
  int nc = 0;
  for (Obj *o = m->consts; o; o = o->nextConst) nc++;
  wU32(f, (uint32_t)nc);
  for (Obj *o = m->consts; o; o = o->nextConst) {
    wStr(f, o->name);
    wU32(f, (uint32_t)typeIndex(m, o->type));
    wU64(f, (uint64_t)o->cval);
    wU8(f, o->exported);
  }
}

/* ---------- read (memory cursor: enables embedding the .obc in the binary) ---------- */

int rU8(Rd *r) {
  if (r->pos >= r->len) obError(obLine, "truncated .obc");
  return r->p[r->pos++];
}
uint64_t rU64(Rd *r) {
  uint64_t v = 0;
  for (int i = 0; i < 8; i++) v |= (uint64_t)rU8(r) << (8 * i);
  return v;
}
uint32_t rU32(Rd *r) {
  uint32_t v = 0;
  for (int i = 0; i < 4; i++) v |= (uint32_t)rU8(r) << (8 * i);
  return v;
}
char *rStr(Rd *r) {
  uint32_t n = rU32(r);
  char *s = malloc(n + 1);
  if (n) {
    if (r->pos + n > r->len) obError(obLine, "truncated .obc string");
    memcpy(s, r->p + r->pos, n);
    r->pos += n;
  }
  s[n] = 0;
  return s;
}

/* resolve a raw type index stored as (Type*)(uintptr_t)idx */
static Type *resolveIdx(uintptr_t raw, Type **types, int nt) {
  if (raw == 0xFFFFFFFFu) return NULL;
  if (raw < (uintptr_t)nt) return types[raw];
  return typeNil;
}

/* find name.obc (runtime) or name.obc/name.Mod (compile, allowMod=1) in the
   search dirs built by obSearchDirs; first match wins */
int findModuleFile(const char *name, const char *dir, int allowMod, char *out, int outsz) {
  static char dirs[80][600];
  int n = obSearchDirs(dir, dirs, 80);
  for (int i = 0; i < n; i++) {
    char p[700];
    snprintf(p, sizeof p, "%s/%s.obc", dirs[i], name);
    FILE *f = fopen(p, "rb");
    if (f) { fclose(f); snprintf(out, (size_t)outsz, "%s", p); return 1; }
    if (allowMod) {
      snprintf(p, sizeof p, "%s/%s.Mod", dirs[i], name);
      f = fopen(p, "rb");
      if (f) { fclose(f); snprintf(out, (size_t)outsz, "%s", p); return 1; }
    }
  }
  return 0;
}

/* 12/12: canonicalisation des types nommés par "defMod.name" — un type record/pointeur
   embarqué dans plusieurs .obc (via les imports) est chargé UNE SEULE fois : même pointeur
   Type partout, donc typeEquals (nominal sur les records) marche cross-module. */
typedef struct { char q[160]; Type *t; } CanonEnt;
static CanonEnt gCanon[4096];
static int gCanonN = 0;
static Type *canonLookup(const char *q) {
  for (int i = 0; i < gCanonN; i++) if (!strcmp(gCanon[i].q, q)) return gCanon[i].t;
  return NULL;
}
static void canonRegister(const char *q, Type *t) {
  if (gCanonN < 4096) { strncpy(gCanon[gCanonN].q, q, 159); gCanon[gCanonN].q[159] = 0; gCanon[gCanonN].t = t; gCanonN++; }
}

LoadedModule *loadModuleMem(const unsigned char *data, size_t len) {
  Rd r = { data, len, 0 };
  if (len < 8 || memcmp(data, "OBC7", 4) != 0) return NULL;
  r.pos = 4;
  uint32_t ver = rU32(&r);
  if (ver != 1 && ver != 2) return NULL;   /* 12/12: v2 = defMod par type ; v1 accepté (defMod = nom du module) */
  LoadedModule *lm = calloc(1, sizeof(LoadedModule));
  char *s = rStr(&r); strncpy(lm->name, s, 63); free(s);
  int ni = (int)rU32(&r);
  lm->imports = malloc(sizeof(char *) * (ni ? ni : 1));
  lm->nimports = ni;
  for (int i = 0; i < lm->nimports; i++) lm->imports[i] = rStr(&r);
  lm->globalSize = (int)rU32(&r);
  int ng = (int)rU32(&r);
  for (int i = 0; i < ng; i++) {
    Obj *o = calloc(1, sizeof(Obj));
    s = rStr(&r); strncpy(o->name, s, 63); free(s);
    o->offset = (int)rU32(&r);
    uint32_t tidx = rU32(&r);
    o->exported = rU8(&r);
    o->cls = CL_VAR;
    o->type = (Type *)(uintptr_t)(tidx + 1); /* resolve after types are read */
    o->next = lm->exportedVars;
    lm->exportedVars = o;
  }
  int nt = (int)rU32(&r);
  lm->ntypes = nt;
  lm->types = calloc(nt ? nt : 1, sizeof(Type *));
  char *replaced = calloc(nt ? nt : 1, 1);   /* 12/12: entrées remplacées par un type canonique (déjà résolu) */
  char (*tnames)[64] = calloc(nt ? nt : 1, sizeof *tnames); /* 12/12: nom d'origine lu dans le .obc (l'alias peut être remplacé par le Type canonique, dont le name est celui de la cible) */
  for (int i = 0; i < nt; i++) {
    int k = rU8(&r);
    char *tn = rStr(&r);
    strncpy(tnames[i], tn, 63);
    char *dm = (ver == 2) ? rStr(&r) : NULL;   /* 12/12: defMod (v2) ; v1 -> nom du module courant */
    rU8(&r); /* exported flag */
    Type *t;
    switch (k) {
      case TK_INT: t = typeInt; break;
      case TK_REAL: t = typeReal; break;
      case TK_BOOL: t = typeBool; break;
      case TK_CHAR: t = typeChar; break;
      case TK_SET: t = typeSet; break;
      case TK_NIL: t = typeNil; break;
      case TK_LONGINT: t = typeLongint; break;
      case TK_BYTE: t = typeByte; break;
      default: t = newType(k); break;
    }
    strncpy(t->name, tn, 63); t->name[63] = 0;
    strncpy(t->defMod, dm ? dm : lm->name, (int)sizeof(t->defMod) - 1); t->defMod[sizeof(t->defMod) - 1] = 0;
    if (dm) free(dm);
    lm->types[i] = t;
    switch (k) {
      case TK_ARRAY: {
        int nd = (int)rU32(&r);
        if (nd < 0) { /* 0xFFFFFFFF sentinel: open array (formal param ARRAY OF T) */
          t->isOpen = 1; t->ndim = 1; t->dims[0] = 0x3FFFFFFF; t->total = 0x3FFFFFFF;
        } else {
          t->ndim = nd; t->total = 1;
          for (int d = 0; d < nd; d++) { t->dims[d] = (int)rU32(&r); t->total *= t->dims[d]; }
        }
        t->elem = (Type *)(uintptr_t)rU32(&r);
        break;
      }
      case TK_RECORD: {
        t->payload = (int)rU32(&r);
        uint32_t b = rU32(&r);
        t->base = (Type *)(uintptr_t)b; /* resolve below */
        int nf = (int)rU32(&r);
        Field **tail = &t->fields;
        for (int j = 0; j < nf; j++) {
          Field *fl = calloc(1, sizeof(Field));
          char *fn = rStr(&r); strncpy(fl->name, fn, 63); free(fn);
          fl->type = (Type *)(uintptr_t)rU32(&r);
          fl->offset = (int)rU32(&r);
          *tail = fl; tail = &fl->next;
          t->nfields++;
        }
        break;
      }
      case TK_POINTER:
        t->to = (Type *)(uintptr_t)rU32(&r);
        break;
      case TK_PROC: {
        int np = (int)rU32(&r);
        t->nparams = np;
        Obj **tail = &t->params;
        for (int j = 0; j < np; j++) {
          Obj *pa = calloc(1, sizeof(Obj));
          uint32_t tidx = rU32(&r);
          pa->isVarParam = rU8(&r);
          pa->cls = CL_VAR;
          pa->type = (Type *)(uintptr_t)(tidx + 1); /* resolve below */
          *tail = pa; tail = &pa->nextParam;
        }
        uint32_t ridx = rU32(&r);
        t->result = (Type *)(uintptr_t)(ridx != 0xFFFFFFFFu ? ridx + 1 : 0); /* resolve below */
        break;
      }
      default: break;
    }
    /* 12/12: canonicalisation par clé canonique (defMod.name ; defMod avec '.' = alias, clé directe) */
    if (tn[0] && (k == TK_ARRAY || k == TK_RECORD || k == TK_POINTER || k == TK_PROC)) {
      char q[160];
      typeKey(t, q, sizeof q);
      Type *canon = canonLookup(q);
      if (canon && canon->kind == k) {
        lm->types[i] = canon;   /* même pointeur que le module d'origine -> typeEquals OK cross-module */
        replaced[i] = 1;
      } else {
        canonRegister(q, t);
      }
    }
    free(tn);
  }
  /* fix cross references */
  for (int i = 0; i < nt; i++) {
    if (replaced[i]) continue;   /* 12/12: type canonique déjà résolu — ne PAS re-résoudre ses pointeurs */
    Type *t = lm->types[i];
    if (t->kind == TK_ARRAY) t->elem = resolveIdx((uintptr_t)t->elem, lm->types, nt);
    else if (t->kind == TK_POINTER) t->to = resolveIdx((uintptr_t)t->to, lm->types, nt);
    else if (t->kind == TK_RECORD) {
      t->base = resolveIdx((uintptr_t)t->base, lm->types, nt);
      for (Field *fl = t->fields; fl; fl = fl->next)
        fl->type = resolveIdx((uintptr_t)fl->type, lm->types, nt);
    }
    else if (t->kind == TK_PROC) {
      for (Obj *pa = t->params; pa; pa = pa->nextParam)
        pa->type = resolveIdx((uintptr_t)pa->type - 1, lm->types, nt);
      t->result = t->result ? resolveIdx((uintptr_t)t->result - 1, lm->types, nt) : NULL;
    }
  }
  free(replaced);
  for (Obj *o = lm->exportedVars; o; o = o->next)
    o->type = resolveIdx((uintptr_t)o->type - 1, lm->types, nt);

  int np = (int)rU32(&r);
  lm->nprocs = np;
  lm->procs = calloc(np ? np : 1, sizeof(LProc));
  for (int i = 0; i < np; i++) {
    LProc *p = &lm->procs[i];
    s = rStr(&r); strncpy(p->name, s, 63); free(s);
    p->exported = rU8(&r);
    p->isBody = rU8(&r);
    int npar = (int)rU32(&r);
    p->nparams = npar;
    p->params = calloc(npar ? npar : 1, sizeof(Obj *));
    for (int j = 0; j < npar; j++) {
      Obj *pa = calloc(1, sizeof(Obj));
      s = rStr(&r); strncpy(pa->name, s, 63); free(s);
      uint32_t tidx = rU32(&r);
      pa->isVarParam = rU8(&r);
      pa->cls = CL_VAR;
      pa->type = (Type *)(uintptr_t)(tidx + 1);
      p->params[j] = pa;
    }
    p->nlocals = (int)rU32(&r);
    p->hasResult = rU8(&r);
    uint32_t ridx = rU32(&r);
    p->codelen = (int)rU32(&r);
    p->code = malloc(p->codelen ? p->codelen : 1);
    if (p->codelen) {
      if (r.pos + (size_t)p->codelen > r.len) obError(obLine, "truncated code in .obc");
      memcpy(p->code, r.p + r.pos, (size_t)p->codelen);
      r.pos += (size_t)p->codelen;
    }
    for (int j = 0; j < npar; j++)
      p->params[j]->type = resolveIdx((uintptr_t)p->params[j]->type - 1, lm->types, nt);
    p->result = (ridx != 0xFFFFFFFFu) ? resolveIdx(ridx, lm->types, nt) : NULL;
  }
  int ns = (int)rU32(&r);
  lm->nstrings = ns;
  lm->strings = calloc(ns ? ns : 1, sizeof(char *));
  for (int i = 0; i < ns; i++) lm->strings[i] = rStr(&r);
  /* consts section (optional, appended after strings; absent in old .obc) */
  int cbyte = (r.pos < r.len) ? r.p[r.pos] : -1; /* peek, do not consume */
  if (cbyte != -1) {
    int nc = (int)rU32(&r);
    for (int i = 0; i < nc; i++) {
      Obj *o = calloc(1, sizeof(Obj));
      s = rStr(&r); strncpy(o->name, s, 63); free(s);
      uint32_t tidx = rU32(&r);
      o->cval = (Cell)rU64(&r);
      o->exported = rU8(&r);
      o->cls = CL_CONST;
      o->type = (Type *)(uintptr_t)(tidx + 1); /* resolve after types are read */
      o->nextConst = lm->consts;
      lm->consts = o;
    }
    /* types are already read at this point (consts come after strings) */
    for (Obj *o = lm->consts; o; o = o->nextConst)
      o->type = resolveIdx((uintptr_t)o->type - 1, lm->types, lm->ntypes);
  }

  /* build members list of exported items for import resolution */
  Obj **tail = &lm->members;
  for (int i = 0; i < np; i++) {
    if (!lm->procs[i].exported) continue;
    Obj *o = newObj(lm->procs[i].name, CL_PROC);
    o->procIndex = i;
    o->nparams = lm->procs[i].nparams;
    o->type = lm->procs[i].result;
    Obj **pt = &o->params;
    for (int j = 0; j < lm->procs[i].nparams; j++) {
      Obj *src = lm->procs[i].params[j];
      Obj *cp = newObj(src->name, CL_VAR);
      cp->type = src->type;
      cp->isVarParam = src->isVarParam;
      *pt = cp; pt = &cp->nextParam;
    }
    *tail = o; tail = &o->next;
  }
  for (int i = 0; i < nt; i++) {
    Type *t = lm->types[i];
    if (t->kind == TK_INT || t->kind == TK_REAL || t->kind == TK_BOOL ||
        t->kind == TK_CHAR || t->kind == TK_SET || t->kind == TK_NIL ||
        t->kind == TK_UNDEF) continue;
    if (!tnames[i][0]) continue;   /* 12/12: nom d'origine (tnames), pas t->name — un alias canonicalisé pointerait sinon vers le nom de la cible */
    Obj *o = newObj(tnames[i], CL_TYPE);
    o->type = t;
    *tail = o; tail = &o->next;
  }
  for (Obj *o = lm->exportedVars; o; o = o->next) {
    if (!o->exported) continue;
    Obj *cp = newObj(o->name, CL_VAR);
    cp->type = o->type;
    cp->offset = o->offset;
    cp->level = 0;
    *tail = cp; tail = &cp->next;
  }
  for (Obj *o = lm->consts; o; o = o->nextConst) {
    if (!o->exported) continue;
    Obj *cp = newObj(o->name, CL_CONST);
    cp->type = o->type;
    cp->cval = o->cval;
    *tail = cp; tail = &cp->next;
  }
  free(tnames);   /* 12/12 */
  return lm;
}

/* file-based wrapper: read the whole file, then parse from memory */
LoadedModule *loadModuleFile(const char *path) {
  FILE *f = fopen(path, "rb");
  if (!f) return NULL;
  fseek(f, 0, SEEK_END);
  long n = ftell(f);
  fseek(f, 0, SEEK_SET);
  if (n < 0) { fclose(f); return NULL; }
  unsigned char *buf = malloc((size_t)n ? (size_t)n : 1);
  if (n && fread(buf, 1, (size_t)n, f) != (size_t)n) { free(buf); fclose(f); return NULL; }
  fclose(f);
  LoadedModule *lm = loadModuleMem(buf, (size_t)n);
  free(buf);
  return lm;
}

Obj *moduleObjFromLoaded(LoadedModule *lm, int modId, int exportedOnly) {
  (void)exportedOnly;
  Obj *m = newObj(lm->name, CL_MODULE);
  m->modId = modId;
  m->members = lm->members;
  m->builtin = 0;
  return m;
}
