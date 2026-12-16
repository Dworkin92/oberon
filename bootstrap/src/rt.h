/* rt.h - runtime partagé par la VM (vm.c) et le code C généré (ob2c).
   Contient les structures de la machine (VM, Frame, VMMod), le loader,
   le tas, la mémoire taggée et les builtins (Out/In/Files/SYSTEM). */
#ifndef RT_H
#define RT_H

#include <math.h>
#include <time.h>
#include "ob.h"
#include "model.h"
#include "module.h"

typedef struct {
  LoadedModule *lm;
  int gid;
  int *map;        /* local module id (0=self,1..n=imports) -> global id */
  Cell *globals;   /* global segment */
  int *rtTag;      /* per type idx: runtime tag (records), else 0 */
  int *rtPtrTag;   /* per pointer type idx: runtime tag of pointee record */
  int *rtPtrSize;  /* per pointer type idx: payload cells of pointee record */
  int *strRefs;    /* string pool: heap refs */
} VMMod;

typedef struct {
  int mod, proc, pc, base, slink;
  int extra;  /* OP_CALLP closure: number of captured frames to pop on RET */
  int cref;   /* OP_CALLP closure: heap ref of the closure object (for write-back), else 0 */
} Frame;

/* 16/12: exception handler (TRY...CATCH...FINALLY). jb is used only by
   generated C code (ob2c): rtRaise longjmps to it. The interpreter (vm.c)
   pushes handlers with jb = NULL and rtRaise restores fp/pc and longjmps to
   vm->resumeJmp instead. */
typedef struct {
  int catchPc, finPc;   /* bytecode offsets in the owning proc; 0 = absent */
  int sp, fp;           /* saved value-stack pointer and frame pointer */
  jmp_buf *jb;          /* native (generated C) target, NULL in the interpreter */
} Handler;

typedef struct {
  VMMod **mods;
  int nmods, capmods;
  Cell *heap;
  size_t heapCap, heapUsed;
  int freeHead;    /* free-list of heap blocks: heap[h]=0 (marker), heap[h+1]=size, heap[h+2]=next; 0 = empty */
  Cell *stack;
  size_t stackCap;
  int sp;
  Frame *frames;
  int fp, frameCap;
  unsigned char *mark;   /* GC (06/12): per-cell mark flags, sized heapCap */
  int *blkSize;          /* GC (06/12): true size of the block starting at each index, sized heapCap */
  long gcNext;           /* GC (10/12): seuil de déclenchement — prochain GC auto quand heapUsed >= gcNext (= 2*vivant + 1024 après chaque GC) */
  int running;
  int haltCode;
  Handler *handlers;     /* 16/12: TRY handler stack */
  int htop, hcap;
  Cell pendingExc;       /* exception awaiting re-raise after FINALLY (OP_ENDFIN) */
  int hasPending;
  int raiseVal;           /* native mode: 1 = enter CATCH, 2 = run FINALLY then re-raise */
  jmp_buf resumeJmp;     /* interpreter: rtRaise longjmps here to resume the dispatch loop */
  char lastErrMsg[256];   /* message of the last runtime error (for uncaught report) */
} VM;

/* loader / driver */
VM *vmLoad(const char *mainObcPath);
VM *vmLoadMem(const unsigned char *data, size_t len, const char *dir); /* embedded main module (ob2c --embed) */
void vmSetArgs(int argc, char **argv);
void rtEnterBody(VM *vm);   /* initial frame: module 0, proc 0 (body) */
void vmGC(VM *vm);          /* GC: precise mark-sweep over tagged heap refs (06/12) */
extern Type **gTypes; extern int nGTypes, capGTypes;    /* global type table (Type.gtype) */
extern Type **gTagType; extern int capTagType;          /* record runtime tag -> Type */
void vmRun(VM *vm);          /* interpreter loop (vm.c) */
void vmFree(VM *vm);

/* runtime primitives used by the interpreter and by generated C code.
   push/pop/peek are static inline so generated C keeps the value stack in registers. */
static inline void push(VM *vm, Cell v) {
  if ((size_t)vm->sp >= vm->stackCap) {
    vm->stackCap *= 2;
    vm->stack = realloc(vm->stack, vm->stackCap * sizeof(Cell));
  }
  vm->stack[vm->sp++] = v;
}
static inline Cell pop(VM *vm) { return vm->stack[--vm->sp]; }
static inline Cell peek(VM *vm) { return vm->stack[vm->sp - 1]; }
Cell memRead(VM *vm, Cell a);
void memWrite(VM *vm, Cell a, Cell v);
int heapAlloc(VM *vm, int n);   /* first-fit on the free list, else bump */
void heapFree(VM *vm, int ref, int size);
int heapObjSize(Type *t);        /* cells occupied by an object of type t (array or record) */
Cell allocArrayObj(VM *vm, Type *t);
Cell rtNew(VM *vm, int lmod, int typeidx);          /* OP_NEW: record or array pointer */
Cell rtNewDyn(VM *vm, int lmod, int typeidx, Cell n); /* OP_NEW_DYN: NEW(p, n), pointer to open array, runtime length */
long obProcRun(const char *cmd);  /* proc_glue.c: run via shell, inherit stdio, return exit code */
long obProcIO(const char *cmd, const char *in, long inLen, char *out, long outCap, char *err, long errCap); /* + stdin/stdout/stderr via temp files */
/* net_glue.c: sockets as LONGINT handles (0 = invalid); builtin module Net, ids 104-114 */
long obNetListen(int port);
long obNetAccept(long ls);
long obNetConnect(const char *host, int port);
long obNetUDPBind(int port);
long obNetSend(long s, const char *buf, long len);
long obNetRecv(long s, char *buf, long max);
long obNetSendTo(long s, const char *buf, long len, const char *host, int port);
long obNetRecvFrom(long s, char *buf, long max, char *hostBuf, long hostCap, long *portOut);
void obNetClose(long s);
long obNetSetTimeout(long s, long ms);
long obNetGetPort(long s);
void rtDispose(VM *vm, Cell slotAddr, int lmod, int typeidx); /* OP_DISPOSE: free + NIL */
Cell rtProcVal(VM *vm, int lmod, int pidx, int steps); /* OP_PROCVAL: plain proc value or closure snapshot */
void rtCallP(VM *vm, Cell pv);                     /* OP_CALLP: indirect call through proc value */
Cell rtLeaveFrame(VM *vm);                          /* OP_RET: pop frame (+ captured frames), push result */
void idivmod(Cell a, Cell b, Cell *q, Cell *r);
void vmRuntimeError(VM *vm, const char *msg);
void vmRuntimeErrorC(VM *vm, int code, const char *msg); /* runtime error -> exception with code */
void rtPushH(VM *vm, int catchPc, int finPc, jmp_buf *jb); /* OP_TRY */
void rtPopH(VM *vm);                                          /* OP_POPH */
void rtRaise(VM *vm, Cell exc);                              /* OP_RAISE / OP_ENDFIN re-raise */
void rtInitHandlers(VM *vm);
void callBuiltin(VM *vm, int id, int base, int nparams);
int ffiBuiltin(VM *vm, int id, Cell *arg, int base); /* src/ffi_glue.c, ids 80..89 (FFI: CALLC/LOADLIB/SYMBOL/...) */
int builtinNparams(int id);
int builtinHasResult(int id);

/* tag -> base tag map for IS */
extern int *vmTagBase;
extern int vmTagBaseCap;

#endif
