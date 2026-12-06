/* ffi_glue.c - FFI generique (niveau 2) : appel de fonctions C dans des DLL
 * chargeables a l'execution, depuis Oberon, via le module SYSTEM (ids 80..89).
 *
 *   80 CALLC(fn: LONGINT; n: INTEGER; a0..a7: LONGINT): LONGINT
 *         appelle le pointeur de fonction C `fn` avec n (0..8) arguments
 *         64 bits (entiers/pointeurs -> registres RCX/RDX/R8/R9 puis pile,
 *         retour dans RAX).  Les flottants ne passent PAS (XMM) : pour une
 *         fonction C avec args/retour double, ecrire un wrapper C mince.
 *   81 LOADLIB(path: ARRAY OF CHAR): LONGINT   (LoadLibraryA, 0 si echec)
 *   82 SYMBOL(lib: LONGINT; name: ARRAY OF CHAR): LONGINT  (GetProcAddress)
 *   83 FREELIB(lib: LONGINT)                   (FreeLibrary)
 *   84 CSTR(s: ARRAY OF CHAR): LONGINT         (copie C NUL malloc'ee)
 *   85 STR(p: LONGINT; VAR buf: ARRAY OF CHAR) (copie la chaine C dans buf)
 *   86 MALLOC(size: LONGINT): LONGINT
 *   87 FREE(p: LONGINT)
 *   88 PEEK(p: LONGINT): LONGINT               (lit 8 octets a l'adresse p)
 *   89 POKE(p, v: LONGINT)                     (ecrit 8 octets)
 *
 * Un seul endroit (rt.c:callBuiltin, id >= 80) couvre obvm, le natif ob2c
 * et la VM.Mod (qui forward via ses wrappers CallBuiltin).
 */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#ifdef _WIN32
#include <windows.h>
#else
#include <dlfcn.h>   /* macOS/Linux: dlopen/dlsym/dlclose */
#endif
#include "rt.h"

/* dynamic loading, portable wrapper (Windows: LoadLibraryA/GetProcAddress/FreeLibrary ;
   POSIX: dlopen/dlsym/dlclose — .dylib on macOS, .so on Linux) */
static void *obLoadLib(const char *nm) {
#ifdef _WIN32
  return (void *)LoadLibraryA(nm);
#else
  return dlopen(nm, RTLD_NOW | RTLD_GLOBAL);
#endif
}
static void *obGetSym(void *lib, const char *nm) {
#ifdef _WIN32
  return (void *)GetProcAddress((HMODULE)lib, nm);
#else
  return dlsym(lib, nm);
#endif
}
static void obFreeLib(void *lib) {
  if (!lib) return;
#ifdef _WIN32
  FreeLibrary((HMODULE)lib);
#else
  dlclose(lib);
#endif
}

typedef int64_t (*F0)(void);
typedef int64_t (*F1)(int64_t);
typedef int64_t (*F2)(int64_t, int64_t);
typedef int64_t (*F3)(int64_t, int64_t, int64_t);
typedef int64_t (*F4)(int64_t, int64_t, int64_t, int64_t);
typedef int64_t (*F5)(int64_t, int64_t, int64_t, int64_t, int64_t);
typedef int64_t (*F6)(int64_t, int64_t, int64_t, int64_t, int64_t, int64_t);
typedef int64_t (*F7)(int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t);
typedef int64_t (*F8)(int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t);
typedef int64_t (*F9)(int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t);
typedef int64_t (*F10)(int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t);
typedef int64_t (*F11)(int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t);
typedef int64_t (*F12)(int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t);
typedef int64_t (*F13)(int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t);
typedef int64_t (*F14)(int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t);
typedef int64_t (*F15)(int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t);
typedef int64_t (*F16)(int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t);
typedef int64_t (*F17)(int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t);
typedef int64_t (*F18)(int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t);
typedef int64_t (*F19)(int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t);
typedef int64_t (*F20)(int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t);
typedef int64_t (*F21)(int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t);
typedef int64_t (*F22)(int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t);
typedef int64_t (*F23)(int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t);
typedef int64_t (*F24)(int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t);
typedef int64_t (*F25)(int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t);
typedef int64_t (*F26)(int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t);
typedef int64_t (*F27)(int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t);
typedef int64_t (*F28)(int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t);
typedef int64_t (*F29)(int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t);
typedef int64_t (*F30)(int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t);
typedef int64_t (*F31)(int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t);
typedef int64_t (*F32)(int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t);

/* appel C a n args 64 bits ; le compilateur genere l'appel ABI Windows x64
 * correct (registres + pile + alignement) via les prototypes fixes ci-dessus */
static Cell callC(VM *vm, Cell fn, int n, Cell *a) {
  if (n < 0 || n > 32) vmRuntimeError(vm, "CALLC: n must be 0..32");
  switch (n) {
    case 0: return ((F0)(intptr_t)fn)();
    case 1: return ((F1)(intptr_t)fn)(a[0]);
    case 2: return ((F2)(intptr_t)fn)(a[0], a[1]);
    case 3: return ((F3)(intptr_t)fn)(a[0], a[1], a[2]);
    case 4: return ((F4)(intptr_t)fn)(a[0], a[1], a[2], a[3]);
    case 5: return ((F5)(intptr_t)fn)(a[0], a[1], a[2], a[3], a[4]);
    case 6: return ((F6)(intptr_t)fn)(a[0], a[1], a[2], a[3], a[4], a[5]);
    case 7: return ((F7)(intptr_t)fn)(a[0], a[1], a[2], a[3], a[4], a[5], a[6]);
    case 8: return ((F8)(intptr_t)fn)(a[0], a[1], a[2], a[3], a[4], a[5], a[6], a[7]);
    case 9: return ((F9)(intptr_t)fn)(a[0], a[1], a[2], a[3], a[4], a[5], a[6], a[7], a[8]);
    case 10: return ((F10)(intptr_t)fn)(a[0], a[1], a[2], a[3], a[4], a[5], a[6], a[7], a[8], a[9]);
    case 11: return ((F11)(intptr_t)fn)(a[0], a[1], a[2], a[3], a[4], a[5], a[6], a[7], a[8], a[9], a[10]);
    case 12: return ((F12)(intptr_t)fn)(a[0], a[1], a[2], a[3], a[4], a[5], a[6], a[7], a[8], a[9], a[10], a[11]);
    case 13: return ((F13)(intptr_t)fn)(a[0], a[1], a[2], a[3], a[4], a[5], a[6], a[7], a[8], a[9], a[10], a[11], a[12]);
    case 14: return ((F14)(intptr_t)fn)(a[0], a[1], a[2], a[3], a[4], a[5], a[6], a[7], a[8], a[9], a[10], a[11], a[12], a[13]);
    case 15: return ((F15)(intptr_t)fn)(a[0], a[1], a[2], a[3], a[4], a[5], a[6], a[7], a[8], a[9], a[10], a[11], a[12], a[13], a[14]);
    case 16: return ((F16)(intptr_t)fn)(a[0], a[1], a[2], a[3], a[4], a[5], a[6], a[7], a[8], a[9], a[10], a[11], a[12], a[13], a[14], a[15]);
    case 17: return ((F17)(intptr_t)fn)(a[0], a[1], a[2], a[3], a[4], a[5], a[6], a[7], a[8], a[9], a[10], a[11], a[12], a[13], a[14], a[15], a[16]);
    case 18: return ((F18)(intptr_t)fn)(a[0], a[1], a[2], a[3], a[4], a[5], a[6], a[7], a[8], a[9], a[10], a[11], a[12], a[13], a[14], a[15], a[16], a[17]);
    case 19: return ((F19)(intptr_t)fn)(a[0], a[1], a[2], a[3], a[4], a[5], a[6], a[7], a[8], a[9], a[10], a[11], a[12], a[13], a[14], a[15], a[16], a[17], a[18]);
    case 20: return ((F20)(intptr_t)fn)(a[0], a[1], a[2], a[3], a[4], a[5], a[6], a[7], a[8], a[9], a[10], a[11], a[12], a[13], a[14], a[15], a[16], a[17], a[18], a[19]);
    case 21: return ((F21)(intptr_t)fn)(a[0], a[1], a[2], a[3], a[4], a[5], a[6], a[7], a[8], a[9], a[10], a[11], a[12], a[13], a[14], a[15], a[16], a[17], a[18], a[19], a[20]);
    case 22: return ((F22)(intptr_t)fn)(a[0], a[1], a[2], a[3], a[4], a[5], a[6], a[7], a[8], a[9], a[10], a[11], a[12], a[13], a[14], a[15], a[16], a[17], a[18], a[19], a[20], a[21]);
    case 23: return ((F23)(intptr_t)fn)(a[0], a[1], a[2], a[3], a[4], a[5], a[6], a[7], a[8], a[9], a[10], a[11], a[12], a[13], a[14], a[15], a[16], a[17], a[18], a[19], a[20], a[21], a[22]);
    case 24: return ((F24)(intptr_t)fn)(a[0], a[1], a[2], a[3], a[4], a[5], a[6], a[7], a[8], a[9], a[10], a[11], a[12], a[13], a[14], a[15], a[16], a[17], a[18], a[19], a[20], a[21], a[22], a[23]);
    case 25: return ((F25)(intptr_t)fn)(a[0], a[1], a[2], a[3], a[4], a[5], a[6], a[7], a[8], a[9], a[10], a[11], a[12], a[13], a[14], a[15], a[16], a[17], a[18], a[19], a[20], a[21], a[22], a[23], a[24]);
    case 26: return ((F26)(intptr_t)fn)(a[0], a[1], a[2], a[3], a[4], a[5], a[6], a[7], a[8], a[9], a[10], a[11], a[12], a[13], a[14], a[15], a[16], a[17], a[18], a[19], a[20], a[21], a[22], a[23], a[24], a[25]);
    case 27: return ((F27)(intptr_t)fn)(a[0], a[1], a[2], a[3], a[4], a[5], a[6], a[7], a[8], a[9], a[10], a[11], a[12], a[13], a[14], a[15], a[16], a[17], a[18], a[19], a[20], a[21], a[22], a[23], a[24], a[25], a[26]);
    case 28: return ((F28)(intptr_t)fn)(a[0], a[1], a[2], a[3], a[4], a[5], a[6], a[7], a[8], a[9], a[10], a[11], a[12], a[13], a[14], a[15], a[16], a[17], a[18], a[19], a[20], a[21], a[22], a[23], a[24], a[25], a[26], a[27]);
    case 29: return ((F29)(intptr_t)fn)(a[0], a[1], a[2], a[3], a[4], a[5], a[6], a[7], a[8], a[9], a[10], a[11], a[12], a[13], a[14], a[15], a[16], a[17], a[18], a[19], a[20], a[21], a[22], a[23], a[24], a[25], a[26], a[27], a[28]);
    case 30: return ((F30)(intptr_t)fn)(a[0], a[1], a[2], a[3], a[4], a[5], a[6], a[7], a[8], a[9], a[10], a[11], a[12], a[13], a[14], a[15], a[16], a[17], a[18], a[19], a[20], a[21], a[22], a[23], a[24], a[25], a[26], a[27], a[28], a[29]);
    case 31: return ((F31)(intptr_t)fn)(a[0], a[1], a[2], a[3], a[4], a[5], a[6], a[7], a[8], a[9], a[10], a[11], a[12], a[13], a[14], a[15], a[16], a[17], a[18], a[19], a[20], a[21], a[22], a[23], a[24], a[25], a[26], a[27], a[28], a[29], a[30]);
    case 32: return ((F32)(intptr_t)fn)(a[0], a[1], a[2], a[3], a[4], a[5], a[6], a[7], a[8], a[9], a[10], a[11], a[12], a[13], a[14], a[15], a[16], a[17], a[18], a[19], a[20], a[21], a[22], a[23], a[24], a[25], a[26], a[27], a[28], a[29], a[30], a[31]);
  }
}

/* CALLCA(fn, n, argsPtr): n args lus dans un tableau int64 pointé par argsPtr
   (ex. SYSTEM.MALLOC(8*n) rempli par POKE) — portable, aucune limite de prototypes */
static Cell callCA(VM *vm, Cell fn, int n, Cell argsPtr) {
  if (!argsPtr && n > 0) vmRuntimeError(vm, "CALLCA: args pointer is NIL");
  return callC(vm, fn, n, (Cell *)(intptr_t)argsPtr);
}

/* cell-array (1 char/cellule) -> C string */
static void refToCStr(VM *vm, Cell ref, char *buf, int max) {
  int n = 0;
  if (ref) {
    ref = HEAP_IDX(ref);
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

/* C string -> cell-array ; slotAddr = adresse du slot de la variable tableau */
static void cStrToRef(VM *vm, Cell slotAddr, const char *s) {
  Cell ref = HEAP_IDX(memRead(vm, slotAddr));
  if (!ref) return;
  int ndim = (int)-vm->heap[ref];
  int total = (int)vm->heap[ref + ndim + 1];
  int hdr = ndim + 3;
  int n = s ? (int)strlen(s) : 0;
  if (n > total - 1) n = total - 1;
  for (int i = 0; i < n; i++) vm->heap[ref + hdr + i] = (unsigned char)s[i];
  vm->heap[ref + hdr + n] = 0;
}

int ffiBuiltin(VM *vm, int id, Cell *arg, int base) {
  char nm[1024];
  switch (id) {
    case 80: /* CALLC(fn, n, a0..a7): LONGINT */
      vm->stack[base] = callC(vm, arg[0], (int)(int32_t)arg[1], &arg[2]);
      return 1;
    case 81: /* LOADLIB(path): LONGINT */
      refToCStr(vm, arg[0], nm, sizeof nm);
      vm->stack[base] = (Cell)(intptr_t)obLoadLib(nm);
      return 1;
    case 82: /* SYMBOL(lib, name): LONGINT */
      refToCStr(vm, arg[1], nm, sizeof nm);
      vm->stack[base] = (Cell)(intptr_t)obGetSym((void *)(intptr_t)arg[0], nm);
      return 1;
    case 83: /* FREELIB(lib) */
      obFreeLib((void *)(intptr_t)arg[0]);
      return 1;
    case 84: { /* CSTR(s): LONGINT — copie C malloc'ee */
      char *p;
      refToCStr(vm, arg[0], nm, sizeof nm);
      p = (char *)malloc(strlen(nm) + 1);
      if (p) strcpy(p, nm);
      vm->stack[base] = (Cell)(intptr_t)p;
      return 1;
    }
    case 85: /* STR(p, VAR buf) */
      cStrToRef(vm, arg[1], (const char *)(intptr_t)arg[0]);
      return 1;
    case 86: /* MALLOC(size): LONGINT */
      vm->stack[base] = (Cell)(intptr_t)malloc((size_t)arg[0]);
      return 1;
    case 87: /* FREE(p) */
      free((void *)(intptr_t)arg[0]);
      return 1;
    case 88: /* PEEK(p): LONGINT */
      vm->stack[base] = arg[0] ? *(Cell *)(intptr_t)arg[0] : 0;
      return 1;
    case 89: /* POKE(p, v) */
      if (arg[0]) *(Cell *)(intptr_t)arg[0] = arg[1];
      return 1;
    case 90: { /* GETENV(name, VAR buf): BOOLEAN */
      char nm2[256];
      const char *v;
      refToCStr(vm, arg[0], nm2, sizeof nm2);
      v = getenv(nm2);
      if (v) { cStrToRef(vm, arg[1], v); vm->stack[base] = 1; }
      else vm->stack[base] = 0;
      return 1;
    }
    case 91: { /* EXEPATH(VAR buf): INTEGER (longueur) — chemin de l'exécutable courant */
      char ex[600];
      int ok = obExePath(ex, sizeof ex);
      cStrToRef(vm, arg[0], ok ? ex : "");
      vm->stack[base] = ok ? (Cell)strlen(ex) : 0;
      return 1;
    }
    case 95: /* CALLCA(fn, n, argsPtr): LONGINT — n args dans le tableau int64 pointé */
      vm->stack[base] = callCA(vm, arg[0], (int)(int32_t)arg[1], arg[2]);
      return 1;
  }
  return 0;
}
