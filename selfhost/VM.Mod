MODULE VM;
(* VM.Mod — the Oberon-07 virtual machine written in Oberon itself
   (étape 4 of docs/AUTOHEBERGEMENT.md).

   It loads a .obc file (given as program argument 0) and interprets it:
     stage-0 VM:      bootstrap/obvm.exe VM.obc <prog.obc> [args...]
     native (étape 5): bootstrap/ob2c.exe VM.obc -o VM.c && gcc -O2 -Ibootstrap/src VM.c \
                       bootstrap/src/rt.c bootstrap/src/ob.c bootstrap/src/model.c bootstrap/src/module.c -lm

   The opcode numbers below are generated from bootstrap/src/ob.h and the
   builtin ids from bootstrap/src/parser.c — keep them in sync. *)

IMPORT Out, In, Files, SYSTEM, Net;

CONST
  (* --- opcodes (generated from bootstrap/src/ob.h) --- *)
  OP_NOP = 0; OP_CONST_I = 1; OP_CONST_R = 2; OP_CONST_S = 3;
  OP_LOAD_LOCAL = 4; OP_STORE_LOCAL = 5; OP_ADDR_LOCAL = 6;
  OP_LOAD_GLOBAL = 7; OP_STORE_GLOBAL = 8; OP_ADDR_GLOBAL = 9;
  OP_LOAD_AT = 10; OP_STORE_AT = 11; OP_TO_ADDR = 12;
  OP_IADD = 13; OP_ISUB = 14; OP_IMUL = 15; OP_IDIV = 16; OP_IMOD = 17;
  OP_INEG = 18; OP_IABS = 19; OP_IODD = 20;
  OP_FADD = 21; OP_FSUB = 22; OP_FMUL = 23; OP_FDIV = 24; OP_FNEG = 25; OP_FABS = 26; OP_FFLOOR = 27;
  OP_I2F = 28; OP_F2I = 29;
  OP_ILT = 30; OP_ILE = 31; OP_IGT = 32; OP_IGE = 33; OP_IEQ = 34; OP_INE = 35;
  OP_FLT = 36; OP_FLE = 37; OP_FGT = 38; OP_FGE = 39; OP_FEQ = 40; OP_FNE = 41;
  OP_EQ = 42; OP_NE = 43; OP_AND = 44; OP_OR = 45; OP_NOT = 46;
  OP_SET_UNION = 47; OP_SET_DIFF = 48; OP_SET_INTER = 49; OP_SET_MEMBER = 50;
  OP_JMP = 51; OP_JZ = 52; OP_JNZ = 53; OP_CALL = 54; OP_RET = 55;
  OP_NEW = 56; OP_ALLOC_ARRAY = 57; OP_LEN = 58; OP_ISTYPE = 59; OP_CHECKTYPE = 60;
  OP_ELEM_ADDR = 61; OP_COPY = 62; OP_COPY_STR = 63;
  OP_DUP = 64; OP_DROP = 65; OP_SWAP = 66; OP_SHL = 67; OP_SHR = 68; OP_AADD = 69;
  OP_CONST_L = 70;
  OP_LADD = 71; OP_LSUB = 72; OP_LMUL = 73; OP_LDIV = 74; OP_LMOD = 75;
  OP_LNEG = 76; OP_LABS = 77; OP_LODD = 78;
  OP_LLT = 79; OP_LLE = 80; OP_LGT = 81; OP_LGE = 82; OP_LEQ = 83; OP_LNE = 84; OP_L2I = 85;
  OP_JUMPTABLE = 86;
  OP_DISPOSE = 87;
  OP_PROCVAL = 88; OP_CALLP = 89;
  OP_IMIN = 90; OP_IMAX = 91; OP_LMIN = 92; OP_LMAX = 93; OP_FMIN = 94; OP_FMAX = 95;
  OP_NEW_DYN = 96;  (* NEW(p, n): u8 mod, u32 typeidx; pop n — pointer to open array *)
  OP_TRY = 97; OP_POPH = 98; OP_RAISE = 99; OP_ENDFIN = 100;  (* 16/12: exceptions *)
  OP_COUNT = 101;

  (* fused (load-time peephole) handler ids: internal to threaded code, never in .obc;
     a fused sequence occupies exactly the byte length of the original sequence,
     so jump targets keep their offsets. Layout: [handler][original bytes i+1..] *)
  (* 16/12: +4 car OP_TRY..OP_ENDFIN occupent 97..100 *)
  F_LL_BIN = 101; F_LC_BIN = 102; F_STK_L_BIN = 103; F_LL_BIN_ST = 104;
  F_INC_L = 105; F_MOV_LL = 106; F_GG_BIN = 107; F_GC_BIN = 108;
  F_STK_G_BIN = 109; F_GG_BIN_GST = 110; F_INC_G = 111; F_MOV_GG = 112;
  (* 10/12: nouvelles fusions (profilage OBERON_PROFILE=1) *)
  F_ELEM_LD = 113; F_ELEM_C_ST = 114; F_ELEM_L_ST = 115;   (* ELEM_ADDR+LOAD_AT / +CONST_I+STORE_AT / +LOAD_LOCAL+STORE_AT *)
  F_LD_TOA_CADD = 116;                                      (* LOAD_AT+TO_ADDR+CONST_I+AADD : adresse champ via pointeur *)
  F_TOA_ADD = 117; F_TOA_ADD_LD = 118;                      (* TO_ADDR+AADD / +LOAD_AT *)
  F_AG_C_ST = 119; F_AG_NEW_ST = 120;                       (* ADDR_GLOBAL+CONST_I+STORE_AT / +NEW+STORE_AT *)
  F_CI_BIN = 121; F_SWAP_CBIN = 122;                         (* CONST_I+binop / SWAP+binop commutatif *)
  F_PTRF_G_ST = 123; F_PTRF_C_ST = 124;                     (* LD+TOA+CONST+AADD + (LOAD_GLOBAL|CONST_I) + STORE_AT : champ := valeur *)
  MAXHAND = 128;

  TAG_PROC = 3;                       (* top byte of a procedure-value cell *)
  SHIFT56 = 72057594037927936;        (* 2^56 *)
  SHIFT48 = 281474976710656;          (* 2^48 *)

  (* --- builtin proc ids (bootstrap/src/parser.c), module id 255 --- *)
  B_OUT_INT = 0; B_OUT_REAL = 1; B_OUT_CHAR = 2; B_OUT_STRING = 3; B_OUT_LN = 4;
  B_IN_INT = 5; B_IN_REAL = 6; B_IN_CHAR = 7; B_IN_LINE = 8; B_HALT = 9;
  B_OUT_LONG = 10; B_OUT_BYTE = 11; B_IN_BYTE = 12;
  B_FILES_OPEN = 20; B_FILES_CREATE = 21; B_FILES_CLOSE = 22; B_FILES_READBYTE = 23;
  B_FILES_WRITEBYTE = 24; B_FILES_READ = 25; B_FILES_WRITE = 26; B_FILES_EOF = 27;
  B_FILES_LENGTH = 28; B_FILES_POS = 29; B_FILES_SET = 30; B_FILES_DELETE = 31; B_FILES_EXISTS = 32;
  B_SYS_BAND = 40; B_SYS_BOR = 41; B_SYS_BXOR = 42; B_SYS_BNOT = 43;
  B_SYS_LSH = 44; B_SYS_ROT = 45; B_SYS_BIT = 46; B_SYS_ARGC = 47; B_SYS_ARGV = 48;
  B_SYS_TICKS = 49; B_SYS_EXIT = 50; B_SYS_L2I = 51; B_SYS_REALBITS = 52; B_SYS_BITSREAL = 53; B_SYS_I2REAL = 54;
  (* FFI generique (src/ffi_glue.c) ; 60..70 reserves (ancien builtin SQLite) *)
  B_FFI_CALLC = 80; B_FFI_LOADLIB = 81; B_FFI_SYMBOL = 82; B_FFI_FREELIB = 83;
  B_FFI_CSTR = 84; B_FFI_STR = 85; B_FFI_MALLOC = 86; B_FFI_FREE = 87; B_FFI_PEEK = 88; B_FFI_POKE = 89;
  B_FFI_GETENV = 90; B_FFI_EXEPATH = 91;
  B_BYTECHK = 92; B_PACK = 93; B_UNPK = 94;  (* Oberon-07 BYTE check, PACK/UNPK *)
  B_FFI_CALLCA = 95;  (* CALLCA(fn, n, argsPtr) *)
  B_SYS_ADR = 96; B_SYS_GET = 97; B_SYS_PUT = 98; B_SYS_VAL = 99;  (* ADR/GET/PUT/VAL, report §9.6 *)
  B_SYS_HEAPCAP = 100;  (* capacity of the guest heap in cells *)
  B_PROC_RUN = 101; B_PROC_CAPTURE = 102; B_PROC_PIPE = 103;  (* subprocesses (proc_glue.c) *)
  B_SYS_GC = 115;  (* SYSTEM.GC(): collecte le tas invité (VmGC, 06/12), retourne heapUsed *)
  B_SYS_STACKCAP = 116;  (* 10/12: capacité de la pile des valeurs invité, en cellules *)
  B_SYS_TIME = 117;  (* 16/12: SYSTEM.TIME(): LONGINT — temps Unix (secondes UTC) *)
  B_NET_LISTEN = 104; B_NET_ACCEPT = 105; B_NET_CONNECT = 106; B_NET_UDPBIND = 107;
  B_NET_SEND = 108; B_NET_RECV = 109; B_NET_SENDTO = 110; B_NET_RECVFROM = 111;
  B_NET_CLOSE = 112; B_NET_TIMEOUT = 113; B_NET_GETPORT = 114;  (* module Net (net_glue.c) *)

  (* --- type kinds (bootstrap/src/model.h) --- *)
  TK_ARRAY = 7; TK_RECORD = 8; TK_POINTER = 9; TK_LONGINT = 10; TK_PROC = 11; TK_BYTE = 12; TK_ANY = 13;  (* 09/12 *)

  FILE_TAG = 1073741824;  (* 0x40000000: reserved runtime tag for Files.FileDesc *)
  CLOSURE_TAG = 1073741825; (* 0x40000001: heap tag of closure objects *)
  MASK32 = 4294967295;    (* 0xFFFFFFFF *)
  MASK48 = 281474976710655;   (* 0xFFFFFFFFFFFF *)
  MASK56 = 72057594037927935; (* 0x00FFFFFFFFFFFFFF *)
  SIGN32 = 2147483648;

  MAXMOD = 32; MAXPROC = 256; MAXTYPE = 256; MAXSTR = 1024; MAXDIM = 8; MAXGLOB = 256;  (* 01/12: limites montées pour pouvoir charger OC.obc (120 procs, 146 types, 558 strings) *)
  HEAPDEF = 8192; MAXHEAP = 67108864;  (* 02/12: tas invité extensible — floor HEAPDEF (8192, comme la VM C),
     lu dans OBERON_HEAP / <invite>.props / oberon.props, puis croissance x2 jusqu'à MAXHEAP (64M cellules) *)
  STACKDEF = 65536; MAXSTACK = 16777216;  (* 10/12: pile des valeurs invité extensible — floor STACKDEF (65536, comme la VM C),
     lu dans OBERON_STACK / <invite>.props / oberon.props, puis croissance x2 jusqu'à MAXSTACK (16M cellules) *)
  CODESIZE = 2097152; BUFSIZE = 1048576; GLOBSIZE = 262144; FRAMES = 256;

TYPE HeapArr = POINTER TO ARRAY OF LONGINT;  (* 02/12: open array — NEW(heap, n) à longueur runtime *)
     StackArr = POINTER TO ARRAY OF LONGINT; (* 10/12: pile des valeurs extensible, idem *)
     IntArr = POINTER TO ARRAY OF INTEGER;   (* 10/12: profilage — opid[] parallèle à code[] *)

VAR
  (* ---- guest memory ---- *)
  heap: HeapArr; heapCap: LONGINT; heapUsed: INTEGER; freeHead: INTEGER;
  blk: HeapArr; gcmark: HeapArr; gcw: HeapArr; gcwN: INTEGER; gcTaken: INTEGER;  (* 06/12: GC invité — vraie taille des blocs, marques, worklist *)
  gcNext: INTEGER;  (* 10/12: réservé (seuil GC invité non utilisé — voir HeapAlloc) *)
  stack: StackArr; stackCap: LONGINT; sp: INTEGER;  (* 10/12: pile dynamique (NEW(stack, stackCap) au démarrage, GrowStack si besoin) *)
  fmod, fproc, fpc, fbase, fslink: ARRAY FRAMES OF INTEGER;
  fextra, fcref: ARRAY FRAMES OF INTEGER;  (* closure support: extra frames to pop / closure object ref *)
  scratch: ARRAY 256 OF INTEGER;           (* scratch for closure materialization *)
  fp: INTEGER; running: BOOLEAN; haltCode: INTEGER;
  code: ARRAY CODESIZE OF LONGINT; codeUsed: INTEGER;   (* guest bytecode pool, one byte per cell *)
  globals: ARRAY GLOBSIZE OF LONGINT; globalsUsed: INTEGER;
  (* ---- per-module tables ---- *)
  nmods: INTEGER;
  modName: ARRAY MAXMOD, 64 OF CHAR;
  obcVer: INTEGER;   (* 12/12: version du .obc en cours (1 ou 2) *)
  tname2: ARRAY 256 OF CHAR;   (* 12/12: defMod lu dans les .obc v2 *)
  tq: ARRAY 65536 OF CHAR; tqN: INTEGER;   (* pool de qnames "defMod.name" pour l'alias de tags *)
  tqG, tqK: ARRAY 2048 OF INTEGER; tqE: INTEGER;  (* entrées du pool: gid, typeidx *)
  tqOf: ARRAY MAXMOD, MAXTYPE OF INTEGER;  (* offset du qname de chaque type, 0 = aucun *)
  map: ARRAY MAXMOD, MAXMOD OF INTEGER;                  (* map[g][localMod] -> gid *)
  gbase, gsize: ARRAY MAXMOD OF INTEGER;
  ntypes: ARRAY MAXMOD OF INTEGER;
  tkind, tbase, tto, tpayload, tndim, ttotal: ARRAY MAXMOD, MAXTYPE OF INTEGER;
  telem: ARRAY MAXMOD, MAXTYPE OF INTEGER;  (* array elem type idx *)
  tdims: ARRAY MAXMOD, MAXTYPE, MAXDIM OF INTEGER;
  rtTag, rtPtrTag, rtPtrSize: ARRAY MAXMOD, MAXTYPE OF INTEGER;
  (* ---- per-proc tables ---- *)
  pnparams, pnlocals, phasResult, pcofs, pclen: ARRAY MAXMOD, MAXPROC OF INTEGER;
  strRefs: ARRAY MAXMOD, MAXSTR OF INTEGER;
  nstr: ARRAY MAXMOD OF INTEGER;  (* 10/12: nb réel de chaînes par module (évite de scanner MAXSTR racines à chaque GC) *)
  vmTagBase: ARRAY 1024 OF INTEGER; tagCounter: INTEGER;
  fileTab: ARRAY 256 OF Files.File;                      (* guest Files: handle = index+1 *)
  hostArgc: INTEGER;
  (* ---- .obc reading ---- *)
  fbuf: ARRAY BUFSIZE OF LONGINT; flen, fcur: INTEGER;
  (* ---- scratch ---- *)
  path, dir, name, msgbuf, dir2: ARRAY 256 OF CHAR; tname: ARRAY 256 OF CHAR;
  ob, eb, ib, nb: ARRAY 8192 OF CHAR;  (* 10/12: tampons subprocess/Net en GLOBAL — en locaux de CallBuiltin, ils coûtaient 4x8196 cellules hôte à chaque appel builtin invité, ce qui déclenchait un balayage GC hôte complet (tas ~6M cellules) à chaque Out.* *)
  hb, nm: ARRAY 256 OF CHAR;           (* 10/12: idem — tampons de CallBuiltin promus en globales *)
  (* OBERON_PATH search dirs, flat: 80 entries x 256 chars *)
  dirs: ARRAY 20480 OF CHAR; pth, tok, libd, home, ex: ARRAY 256 OF CHAR;
  pp: ARRAY 700 OF CHAR; envb: ARRAY 1024 OF CHAR;  (* 02/12: buffers props/env *)
  gOff, gTidx, gExp: ARRAY MAXGLOB OF INTEGER; gNg: INTEGER;
  impNames: ARRAY MAXMOD, 256 OF CHAR; impCount: INTEGER;  (* deferred imports (fbuf is shared) *)

(* ---------- errors ---------- *)
TYPE Handler = PROCEDURE();
VAR handlers: ARRAY MAXHAND OF Handler;
VAR htop: INTEGER; hCatch, hFin, hSp, hFp: ARRAY 256 OF INTEGER;  (* 16/12: pile de handlers TRY *)
VAR pendingExc: LONGINT; hasPending: BOOLEAN;                   (* re-raise en attente apres FINALLY *)
VAR raised: BOOLEAN; raiseSp: INTEGER;                           (* 16/12: RtRaise a restaure l'etat guest *)
VAR tgt: ARRAY CODESIZE OF BOOLEAN;   (* jump-target map of the proc being translated *)
VAR fuseId, fuseLen, cs: INTEGER;
VAR profOn: BOOLEAN; opid: IntArr; profCount: ARRAY MAXHAND OF LONGINT;  (* 10/12: profilage par opcode (OBERON_PROFILE=1) *)
VAR op, pc, cur, cofs, oldfp, slot, fi, ld, off, lmod, pidx, steps, base: INTEGER;
    g, st, n, i, tag, hres, ok, to, ref: INTEGER;
    e, cr, jb, cf, nl, capBase, bi, bas, prev, k, j, total: INTEGER;
    u, a, b, rv, t, tg: LONGINT; x, y: REAL;

(* operand byte length per opcode (for threaded-code translation at load) *)
PROCEDURE OpLen(op: INTEGER): INTEGER;
BEGIN
  CASE op OF
    OP_CONST_I, OP_CONST_S, OP_LOAD_LOCAL, OP_STORE_LOCAL, OP_ADDR_LOCAL, OP_LEN, OP_COPY,
    OP_JMP, OP_JZ, OP_JNZ: RETURN 4
  | OP_CONST_R, OP_CONST_L: RETURN 8
  | OP_LOAD_GLOBAL, OP_STORE_GLOBAL, OP_ADDR_GLOBAL, OP_NEW, OP_NEW_DYN, OP_ALLOC_ARRAY,
    OP_ISTYPE, OP_CHECKTYPE, OP_DISPOSE: RETURN 5
  | OP_CALL, OP_PROCVAL: RETURN 12
  | OP_TRY: RETURN 8   (* 16/12: u32 catchPc, u32 finPc *)
  ELSE RETURN 0
  END
END OpLen;

PROCEDURE Fatal;
BEGIN Out.String("vm: "); Out.String(msgbuf); Out.Ln; SYSTEM.EXIT(1)
END;

(* ---------- guest stack ---------- *)
PROCEDURE GrowStack(need: LONGINT);  (* 10/12: agrandit la pile des valeurs (x2 comme GrowHeap) *)
VAR ns: StackArr; i, oldCap: INTEGER; ncap: LONGINT;
BEGIN
  ncap := need * 2 + 1024;
  IF ncap > MAXSTACK THEN ncap := MAXSTACK END;
  IF need > ncap THEN msgbuf := "stack overflow (MAXSTACK)"; Fatal END;
  NEW(ns, ncap);
  oldCap := SYSTEM.L2I(stackCap);          (* copie bornée à l'ancienne longueur (les entrées de frame peuvent avoir dépassé) *)
  i := 0;
  WHILE i < sp DO
    IF i < oldCap THEN ns[i] := stack[i] END;
    INC(i)
  END;
  IF stack # NIL THEN DISPOSE(stack) END;
  stack := ns; stackCap := ncap
END GrowStack;

PROCEDURE Push(v: LONGINT);
BEGIN
  IF sp >= stackCap THEN GrowStack(sp + 1024) END;   (* 10/12: croissance dynamique, plus de limite fixe *)
  stack[sp] := v; INC(sp)
END;

PROCEDURE Pop(): LONGINT;
BEGIN DEC(sp); RETURN stack[sp] END;

(* ---------- 16/12: exceptions (TRY/CATCH/FINALLY/RAISE) ---------- *)
PROCEDURE RtRaise(exc: LONGINT);
VAR cp, fn: INTEGER;
BEGIN
  raised := TRUE;
  IF htop <= 0 THEN
    (* non rattrapee : comportement fatal classique *)
    IF msgbuf[0] # 0X THEN Out.String("runtime error: "); Out.String(msgbuf)
    ELSE Out.String("uncaught exception: "); Out.Long(exc, 0) END;
    Out.Ln; running := FALSE; haltCode := 1; raiseSp := sp; RETURN
  END;
  DEC(htop);
  sp := hSp[htop]; fp := hFp[htop]; cp := hCatch[htop]; fn := hFin[htop];
  IF cp # 0 THEN
    (* protege le corps CATCH avec son FINALLY *)
    IF htop < 255 THEN hCatch[htop] := 0; hFin[htop] := fn; hSp[htop] := sp; hFp[htop] := fp; INC(htop) END;
    Push(exc);
    pc := cp; fpc[fp-1] := cp
  ELSE
    pendingExc := exc; hasPending := TRUE;
    pc := fn; fpc[fp-1] := fn
  END;
  raiseSp := sp
END RtRaise;

PROCEDURE RtError(code: INTEGER; m: ARRAY OF CHAR);  (* erreur runtime -> exception avec code *)
VAR k: INTEGER;
BEGIN
  k := 0; WHILE (m[k] # 0X) & (k < 255) DO msgbuf[k] := m[k]; INC(k) END;
  msgbuf[k] := 0X;
  RtRaise(code)
END RtError;

(* sign-extend / wrap a LONGINT to a 32-bit integer value (as a LONGINT cell) *)
PROCEDURE ToI32(x: LONGINT): LONGINT;
VAR r: LONGINT;
BEGIN r := SYSTEM.BAND(x, MASK32); IF r >= SIGN32 THEN r := r - MASK32 - 1 END; RETURN r
END;

(* ---------- properties (same files & precedence as the C VM) ---------- *)
(* append literal lit at dst[i..] and NUL-terminate *)
PROCEDURE CopyStr255(lit: ARRAY OF CHAR; VAR dst: ARRAY OF CHAR; VAR i: INTEGER);
VAR k: INTEGER;
BEGIN
  k := 0; WHILE lit[k] # 0X DO dst[i] := lit[k]; INC(i); INC(k) END;
  dst[i] := 0X
END CopyStr255;

(* ParseSize(s, i): number at s[i] with optional K/M/G suffix; advances i *)
PROCEDURE ParseSize(VAR s: ARRAY OF CHAR; VAR i: INTEGER): LONGINT;
VAR v: LONGINT;
BEGIN
  v := 0;
  WHILE (s[i] = CHR(32)) OR (s[i] = CHR(9)) DO INC(i) END;
  WHILE (s[i] >= CHR(48)) & (s[i] <= CHR(57)) DO v := v * 10 + ORD(s[i]) - 48; INC(i) END;
  IF (s[i] = CHR(75)) OR (s[i] = CHR(107)) THEN v := v * 1024
  ELSIF (s[i] = CHR(77)) OR (s[i] = CHR(109)) THEN v := v * 1048576
  ELSIF (s[i] = CHR(71)) OR (s[i] = CHR(103)) THEN v := v * 1073741824
  END;
  RETURN v
END ParseSize;

(* PropLong(path, key): value of key=value in one props file, -1 if file/key absent *)
PROCEDURE PropLong(path, key: ARRAY OF CHAR): LONGINT;
VAR f: Files.File; c, i, k, j, klen: INTEGER; line: ARRAY 512 OF CHAR; v: LONGINT; done, ok: BOOLEAN;
BEGIN
  f := Files.Open(path);
  IF f = NIL THEN RETURN -1 END;
  klen := 0; WHILE key[klen] # 0X DO INC(klen) END;
  v := -1; done := FALSE;
  WHILE ~done DO
    i := 0;
    c := Files.ReadByte(f);
    WHILE (c >= 0) & (c # 10) & (c # 13) DO
      IF i < 511 THEN line[i] := CHR(c); INC(i) END;
      c := Files.ReadByte(f)
    END;
    line[i] := 0X;
    k := 0;
    WHILE (line[k] = CHR(32)) OR (line[k] = CHR(9)) DO INC(k) END;
    IF (line[k] # CHR(35)) & (line[k] # CHR(33)) & (line[k] # 0X) & (k + klen < 511) THEN
      j := 0; ok := TRUE;
      WHILE (j < klen) & ok DO IF line[k+j] # key[j] THEN ok := FALSE END; INC(j) END;
      IF ok & ((line[k+klen] = CHR(61)) OR (line[k+klen] = CHR(58))) THEN
        k := k + klen + 1;
        v := ParseSize(line, k);
        done := TRUE
      END
    END;
    IF c < 0 THEN done := TRUE END
  END;
  Files.Close(f);
  RETURN v
END PropLong;

(* heap floor, same precedence as the C VM (rt.c):
   OBERON_HEAP env > <guest>.props next to the guest .obc > oberon.props (CWD, then
   $OBERON_HOME) > HEAPDEF; clamped to [1024, MAXHEAP] *)
PROCEDURE HeapFloor(): LONGINT;
VAR v, a: LONGINT; i, k: INTEGER;
BEGIN
  v := PropLong("oberon.props", "heap");
  IF v < 0 THEN
    IF SYSTEM.GETENV("OBERON_HOME", envb) THEN
      i := 0; WHILE envb[i] # 0X DO pp[i] := envb[i]; INC(i) END;
      pp[i] := CHR(47); INC(i);
      CopyStr255("oberon.props", pp, i);
      v := PropLong(pp, "heap")
    END
  END;
  IF v < 0 THEN v := HEAPDEF END;
  (* per-application file next to the guest: dir + "/" + name + ".props" *)
  i := 0; WHILE dir[i] # 0X DO pp[i] := dir[i]; INC(i) END;
  pp[i] := CHR(47); INC(i);
  k := 0; WHILE name[k] # 0X DO pp[i] := name[k]; INC(i); INC(k) END;
  CopyStr255(".props", pp, i);
  a := PropLong(pp, "heap");
  IF a >= 0 THEN v := a END;
  (* env wins over everything *)
  IF SYSTEM.GETENV("OBERON_HEAP", envb) THEN k := 0; v := ParseSize(envb, k) END;
  IF v < 1024 THEN v := 1024 END;
  IF v > MAXHEAP THEN v := MAXHEAP END;
  RETURN v
END HeapFloor;

(* StackFloor(): 10/12 — idem HeapFloor pour la pile des valeurs : OBERON_STACK env >
   <invite>.props key "stack" > oberon.props (CWD, $OBERON_HOME) > STACKDEF (65536);
   clamped to [4096, MAXSTACK] *)
PROCEDURE StackFloor(): LONGINT;
VAR v, a: LONGINT; i, k: INTEGER;
BEGIN
  v := PropLong("oberon.props", "stack");
  IF v < 0 THEN
    IF SYSTEM.GETENV("OBERON_HOME", envb) THEN
      i := 0; WHILE envb[i] # 0X DO pp[i] := envb[i]; INC(i) END;
      pp[i] := CHR(47); INC(i);
      CopyStr255("oberon.props", pp, i);
      v := PropLong(pp, "stack")
    END
  END;
  IF v < 0 THEN v := STACKDEF END;
  i := 0; WHILE dir[i] # 0X DO pp[i] := dir[i]; INC(i) END;
  pp[i] := CHR(47); INC(i);
  k := 0; WHILE name[k] # 0X DO pp[i] := name[k]; INC(i); INC(k) END;
  CopyStr255(".props", pp, i);
  a := PropLong(pp, "stack");
  IF a >= 0 THEN v := a END;
  IF SYSTEM.GETENV("OBERON_STACK", envb) THEN k := 0; v := ParseSize(envb, k) END;
  IF v < 4096 THEN v := 4096 END;
  IF v > MAXSTACK THEN v := MAXSTACK END;
  RETURN v
END StackFloor;

(* grow the guest heap (same x2 growth as the C VM), up to MAXHEAP cells *)
PROCEDURE GrowHeap(need: LONGINT);
VAR nh, nb, nm, nw: HeapArr; i: INTEGER; ncap: LONGINT;
BEGIN
  ncap := need * 2 + 1024;
  IF ncap > MAXHEAP THEN ncap := MAXHEAP END;
  IF need > ncap THEN msgbuf := "heap overflow (MAXHEAP)"; Fatal END;
  NEW(nh, ncap); NEW(nb, ncap); NEW(nm, ncap); NEW(nw, ncap);
  i := 0; WHILE i < heapUsed DO nh[i] := heap[i]; INC(i) END;
  i := 0; WHILE i < heapUsed DO nb[i] := blk[i]; INC(i) END;
  IF heap # NIL THEN DISPOSE(heap) END;
  IF blk # NIL THEN DISPOSE(blk) END;
  heap := nh; blk := nb; gcmark := nm; gcw := nw; heapCap := ncap
END GrowHeap;

(* ---------- guest heap ---------- *)
(* ---------- GC invité (06/12, phase 2) ----------
   Mark-sweep conservateur sur le tas invité : les refs y sont brutes (convention
   VM.Mod), donc toute cellule dont la valeur pointe vers un en-tête d'objet valide
   est une racine potentielle. Sûr (ne libère jamais un vivant), retenu par excès.
   blk[] = vraie taille de chaque bloc (findFree peut prendre un bloc entier avec un
   reste < 4 : le header objet reste en n, d'où la table latérale, même leçon que la
   phase 1 en C). Racines : stack, fcref, globals, strRefs, scratch. *)
PROCEDURE IsObjH(x: INTEGER): BOOLEAN;   (* 10/12: prend l'INDEX candidat, valide le header (évite de prendre une cellule de données pour un header de tableau à ndim énorme) *)
VAR h0: LONGINT; nd: INTEGER;
BEGIN
  IF (x < 1) OR (x >= heapUsed) THEN RETURN FALSE END;
  h0 := heap[x];
  IF h0 < 0 THEN
    nd := SYSTEM.L2I(-h0);
    RETURN (nd >= 1) & (nd <= 8) & (x + nd + 3 < heapUsed)          (* array: ndim plausible, header dans le tas *)
  END;
  IF (h0 = CLOSURE_TAG) OR (h0 = FILE_TAG) THEN RETURN TRUE END;
  RETURN (h0 > 0) & (h0 <= tagCounter)                             (* record tag *)
END IsObjH;

PROCEDURE GcObjSize(o: INTEGER): INTEGER;  (* fallback si blk[o] = 0 *)
VAR h0: LONGINT; nd, n, sz, off: INTEGER;
BEGIN
  h0 := heap[o];
  IF h0 = 0 THEN RETURN SYSTEM.L2I(heap[o+1]) END;
  IF h0 = CLOSURE_TAG THEN
    n := SYSTEM.L2I(heap[o+3]); sz := 4; off := 4;
    WHILE n > 0 DO nd := SYSTEM.L2I(heap[off]); sz := sz + 1 + nd; off := off + 1 + nd; DEC(n) END;
    RETURN sz
  END;
  IF h0 < 0 THEN nd := SYSTEM.L2I(-h0); RETURN nd + 3 + SYSTEM.L2I(heap[o+nd+1]) END;
  RETURN 2 + SYSTEM.L2I(heap[o+1])
END GcObjSize;

PROCEDURE GcMark1(v: LONGINT);
VAR x: INTEGER;
BEGIN
  IF v <= 0 THEN RETURN END;
  IF SYSTEM.LSH(v, -56) = 2 THEN v := SYSTEM.L2I(SYSTEM.BAND(v, MASK56)) END;  (* tagged heap addr on the stack *)
  x := SYSTEM.L2I(v);
  IF (x >= 1) & (x < heapUsed) & (gcmark[x] = 0) & IsObjH(x) THEN
    gcmark[x] := 1; gcw[gcwN] := x; INC(gcwN)
  END
END GcMark1;

PROCEDURE VmGC();
VAR i, k, m, n, o: INTEGER;
BEGIN
  IF gcmark = NIL THEN RETURN END;
  i := 0; WHILE i < heapUsed DO gcmark[i] := 0; INC(i) END;
  gcwN := 0;
  i := 0; WHILE i < sp DO GcMark1(stack[i]); INC(i) END;                    (* value stack *)
  IF hasPending THEN GcMark1(pendingExc) END;                                  (* 16/12: exception en attente *)
  i := 0; WHILE i < fp DO GcMark1(fcref[i]); INC(i) END;                     (* closure refs *)
  i := 0; WHILE i < globalsUsed DO GcMark1(globals[i]); INC(i) END;           (* guest globals *)
  i := 0; WHILE i < 256 DO GcMark1(scratch[i]); INC(i) END;                  (* closure scratch *)
  FOR m := 0 TO nmods-1 DO
    FOR k := 0 TO nstr[m]-1 DO
      IF strRefs[m, k] # 0 THEN GcMark1(strRefs[m, k]) END
    END
  END;
  WHILE gcwN > 0 DO                                                          (* trace *)
    DEC(gcwN); o := SYSTEM.L2I(gcw[gcwN]);
    n := SYSTEM.L2I(blk[o]); IF n <= 0 THEN n := GcObjSize(o) END;
    k := o + 1;
    WHILE k < o + n DO GcMark1(heap[k]); INC(k) END
  END;
  freeHead := 0;                                                             (* sweep *)
  i := 1;
  WHILE i < heapUsed DO
    n := SYSTEM.L2I(blk[i]); IF (n <= 0) OR (i + n > heapUsed) THEN n := GcObjSize(i) END;
    IF gcmark[i] = 0 THEN
      heap[i] := 0; heap[i+1] := n; heap[i+2] := freeHead; freeHead := i
    END;
    gcmark[i] := 0;
    i := i + n
  END
END VmGC;

(* first-fit on the free list, else bump. Free block: heap[h]=0, heap[h+1]=size, heap[h+2]=next *)
PROCEDURE FindFree(n: INTEGER): INTEGER;
VAR h, i, prev, cur, size, next, rem: INTEGER;
BEGIN
  prev := 0; cur := freeHead;
  WHILE cur # 0 DO
    size := SYSTEM.L2I(heap[cur+1]);
    IF size >= n THEN
      next := SYSTEM.L2I(heap[cur+2]);
      IF size - n >= 4 THEN (* split: remainder stays free where the block was *)
        rem := cur + n;
        heap[rem] := 0; heap[rem+1] := size - n; heap[rem+2] := next; blk[rem] := size - n;
        IF prev = 0 THEN freeHead := rem ELSE heap[prev+2] := rem END;
        gcTaken := n
      ELSE
        IF prev = 0 THEN freeHead := next ELSE heap[prev+2] := next END;
        gcTaken := size   (* whole block: internal fragmentation, blk records the true size *)
      END;
      h := cur; blk[h] := gcTaken;
      FOR i := 0 TO n-1 DO heap[h+i] := 0 END;
      RETURN h
    END;
    prev := cur; cur := SYSTEM.L2I(heap[cur+2])
  END;
  RETURN 0
END FindFree;

PROCEDURE HeapAlloc(n: INTEGER): INTEGER;
VAR h, i: INTEGER;
BEGIN
  h := FindFree(n);
  (* GC (06/12): collect before growing. 10/12: on garde le GC à chaque findFree manquant
     côté invité — un seuil gcNext (comme en C) fait exploser le tas ici car le GC invité
     conservateur sur-estime le vivant : heapUsed dépasserait 64k, le GC serait sauté,
     le tas gonflerait jusqu'à MAXHEAP et chaque balayage coûterait O(64M) interprété.
     Le seuil gcNext existe côté C (rt.c) où le GC est précis. *)
  IF h = 0 THEN VmGC(); h := FindFree(n) END;
  IF h = 0 THEN
    IF heapUsed + n > heapCap THEN GrowHeap(heapUsed + n) END;
    h := heapUsed; heapUsed := heapUsed + n; blk[h] := n;
    FOR i := 0 TO n-1 DO heap[h+i] := 0 END;
    RETURN h
  END;
  RETURN h
END;

PROCEDURE HeapFree(ref, size: INTEGER);
BEGIN
  IF (ref <= 0) OR (size < 3) THEN msgbuf := "bad free"; Fatal END;
  IF heap[ref] = 0 THEN msgbuf := "double DISPOSE"; Fatal END;
  blk[ref] := size;
  heap[ref] := 0; heap[ref+1] := size; heap[ref+2] := freeHead; freeHead := ref
END;

(* cells per array element: record elements are stored inline (payload), others 1 cell *)
PROCEDURE ElemCells(gid, t: INTEGER): INTEGER;
BEGIN
  IF (telem[gid, t] >= 0) & (tkind[gid, telem[gid, t]] = TK_RECORD) THEN
    RETURN tpayload[gid, telem[gid, t]]
  END;
  RETURN 1
END ElemCells;

PROCEDURE ObjSize(gid, t: INTEGER): INTEGER;
BEGIN
  IF tkind[gid, t] = TK_ARRAY THEN RETURN tndim[gid, t] + 3 + ttotal[gid, t] * ElemCells(gid, t) END;
  IF tkind[gid, t] = TK_RECORD THEN RETURN 2 + tpayload[gid, t] END;
  RETURN 0
END;

PROCEDURE AllocArray(gid, t: INTEGER): INTEGER;
VAR h, nd, tot, i: INTEGER;
BEGIN
  nd := tndim[gid, t]; tot := ttotal[gid, t] * ElemCells(gid, t); (* header total = cell count *)
  h := HeapAlloc(nd + 3 + tot);
  heap[h] := -nd;
  FOR i := 0 TO nd-1 DO heap[h+1+i] := tdims[gid, t, i] END;
  heap[h+nd+1] := tot; heap[h+nd+2] := 0;  (* gtype placeholder, guest GC = phase 2 *)
  RETURN h
END;

PROCEDURE AllocString(VAR s: ARRAY 256 OF CHAR): INTEGER;
VAR h, i, len: INTEGER;
BEGIN
  len := 0; WHILE s[len] # 0X DO INC(len) END;
  h := HeapAlloc(4 + len + 1);
  heap[h] := -1; heap[h+1] := len+1; heap[h+2] := len+1; heap[h+3] := 0;  (* +3 = gtype cell, layout stage B *)
  FOR i := 0 TO len-1 DO heap[h+4+i] := ORD(s[i]) END;
  heap[h+4+len] := 0;
  RETURN h
END;

(* ---------- tagged memory ---------- *)
PROCEDURE MemRead(a: LONGINT): LONGINT;
VAR tag, lmod, off, g, z: LONGINT;
BEGIN
  tag := SYSTEM.LSH(a, -56);
  IF tag = 0 THEN RETURN stack[SYSTEM.L2I(SYSTEM.BAND(a, MASK56))]
  ELSIF tag = 1 THEN
    g := SYSTEM.BAND(SYSTEM.LSH(a, -48), 255); (* absolute gid, resolved at ADDR_GLOBAL *)
    off := SYSTEM.BAND(a, MASK48);
    RETURN globals[gbase[SYSTEM.L2I(g)] + SYSTEM.L2I(off)]
  ELSIF tag = 2 THEN RETURN heap[SYSTEM.L2I(SYSTEM.BAND(a, MASK56))]
  ELSE msgbuf := "bad address"; Fatal; z := 0; RETURN z
  END
END;

PROCEDURE MemWrite(a: LONGINT; v: LONGINT);
VAR tag, lmod, off, g, z: LONGINT;
BEGIN
  tag := SYSTEM.LSH(a, -56);
  IF tag = 0 THEN stack[SYSTEM.L2I(SYSTEM.BAND(a, MASK56))] := v
  ELSIF tag = 1 THEN
    g := SYSTEM.BAND(SYSTEM.LSH(a, -48), 255); (* absolute gid, resolved at ADDR_GLOBAL *)
    off := SYSTEM.BAND(a, MASK48);
    globals[gbase[SYSTEM.L2I(g)] + SYSTEM.L2I(off)] := v
  ELSIF tag = 2 THEN heap[SYSTEM.L2I(SYSTEM.BAND(a, MASK56))] := v
  ELSE msgbuf := "bad address"; Fatal
  END
END;

(* ---------- guest Files ---------- *)
PROCEDURE RefToStr(ref: LONGINT; VAR buf: ARRAY OF CHAR);
VAR ndim, total, i, n, r: INTEGER;
BEGIN
  n := 0;
  IF ref # 0 THEN
    r := SYSTEM.L2I(ref);
    ndim := -SYSTEM.L2I(heap[r]); total := SYSTEM.L2I(heap[r+ndim+1]);
    i := 0;
    WHILE (i < total) & (i < LEN(buf, 0) - 1) & (heap[r+ndim+3+i] # 0) DO
      buf[i] := CHR(SYSTEM.L2I(heap[r+ndim+3+i])); INC(i)
    END;
    n := i
  END;
  buf[n] := 0X
END;

(* copy a host string into a guest char array (VAR slot address), NUL-terminated, truncated *)
PROCEDURE CopyToGuest(VAR s: ARRAY OF CHAR; addr: LONGINT);
VAR ref, ndim, total, hdr, n, i: INTEGER;
BEGIN
  ref := SYSTEM.L2I(MemRead(addr));
  ndim := -SYSTEM.L2I(heap[ref]); total := SYSTEM.L2I(heap[ref+ndim+1]); hdr := ndim+3;
  n := 0; WHILE s[n] # 0X DO INC(n) END;
  IF n > total - 1 THEN n := total - 1 END;
  FOR i := 0 TO n-1 DO heap[ref+hdr+i] := ORD(s[i]) END;
  heap[ref+hdr+n] := 0
END CopyToGuest;

(* copy n cells of a guest char array (heap ref) into a host buffer, clamped *)
PROCEDURE RefToBuf(ref: LONGINT; VAR buf: ARRAY OF CHAR; n: INTEGER);
VAR ndim, total, hdr, i, r: INTEGER;
BEGIN
  r := SYSTEM.L2I(ref);
  ndim := -SYSTEM.L2I(heap[r]); total := SYSTEM.L2I(heap[r+ndim+1]); hdr := ndim+3;
  IF n > total THEN n := total END;
  IF n > LEN(buf, 0) THEN n := LEN(buf, 0) END;
  FOR i := 0 TO n-1 DO buf[i] := CHR(SYSTEM.L2I(SYSTEM.BAND(heap[r+hdr+i], 255))) END
END RefToBuf;

(* copy n bytes of a host buffer into a guest char array (VAR slot address), clamped *)
PROCEDURE BufToGuest(VAR buf: ARRAY OF CHAR; addr: LONGINT; n: INTEGER);
VAR ref, ndim, total, hdr, i: INTEGER;
BEGIN
  ref := SYSTEM.L2I(MemRead(addr));
  ndim := -SYSTEM.L2I(heap[ref]); total := SYSTEM.L2I(heap[ref+ndim+1]); hdr := ndim+3;
  IF n > total THEN n := total END;
  FOR i := 0 TO n-1 DO heap[ref+hdr+i] := ORD(buf[i]) END
END BufToGuest;

PROCEDURE FB32(o: INTEGER): LONGINT;
BEGIN RETURN fbuf[o] + fbuf[o+1]*256 + fbuf[o+2]*65536 + fbuf[o+3]*16777216 END;

(* integer binary opcodes that may take part in a fused handler *)
PROCEDURE IsIntBin(o: INTEGER): BOOLEAN;
BEGIN RETURN (o = OP_IADD) OR (o = OP_ISUB) OR (o = OP_IMUL) OR (o = OP_IDIV) OR (o = OP_IMOD)
  OR (o = OP_ILT) OR (o = OP_ILE) OR (o = OP_IGT) OR (o = OP_IGE) OR (o = OP_IEQ) OR (o = OP_INE)
END IsIntBin;

(* no jump target strictly inside (i, i+len) — target at i itself is fine *)
PROCEDURE NoTgt(i, len: INTEGER): BOOLEAN;
VAR j: INTEGER;
BEGIN j := i+1; WHILE j < i+len DO IF tgt[j] THEN RETURN FALSE END; INC(j) END; RETURN TRUE END;

(* pre-pass: mark jump targets (byte offsets inside the proc) in tgt[0..clen) *)
PROCEDURE ScanTargets(c, clen: INTEGER);
VAR q, o2, n2, t2, j2: INTEGER; v2: LONGINT;
BEGIN
  FOR j2 := 0 TO clen-1 DO tgt[j2] := FALSE END;
  q := 0;
  WHILE q < clen DO
    o2 := SYSTEM.L2I(fbuf[c+q]);
    IF (o2 = OP_JMP) OR (o2 = OP_JZ) OR (o2 = OP_JNZ) THEN
      t2 := SYSTEM.L2I(FB32(c+q+1));
      IF (t2 >= 0) & (t2 < clen) THEN tgt[t2] := TRUE END;
      INC(q, 5)
    ELSIF o2 = OP_JUMPTABLE THEN
      n2 := SYSTEM.L2I(FB32(c+q+1));
      t2 := SYSTEM.L2I(FB32(c+q+9));
      IF (t2 >= 0) & (t2 < clen) THEN tgt[t2] := TRUE END;
      FOR j2 := 0 TO n2-1 DO
        t2 := SYSTEM.L2I(FB32(c+q+13+4*j2));
        IF (t2 >= 0) & (t2 < clen) THEN tgt[t2] := TRUE END
      END;
      q := q + 13 + 4*n2
    ELSIF o2 = OP_TRY THEN
      t2 := SYSTEM.L2I(FB32(c+q+1));
      IF (t2 >= 0) & (t2 < clen) THEN tgt[t2] := TRUE END;
      t2 := SYSTEM.L2I(FB32(c+q+5));
      IF (t2 >= 0) & (t2 < clen) THEN tgt[t2] := TRUE END;
      q := q + 9
    ELSE
      q := q + 1 + OpLen(o2)
    END
  END
END ScanTargets;

(* peephole: if a fused pattern starts at byte i of proc at cs, set fuseId/fuseLen *)
PROCEDURE TryFuse(c, clen, i: INTEGER);
VAR o2, o3: INTEGER; u1: LONGINT; m1: INTEGER; o1: LONGINT;
BEGIN
  fuseId := -1;
  IF (i < 0) OR (i >= clen) THEN RETURN END;
  IF SYSTEM.L2I(fbuf[c+i]) = OP_LOAD_LOCAL THEN
    IF i + 6 > clen THEN RETURN END;
    u1 := FB32(c+i+1); o2 := SYSTEM.L2I(fbuf[c+i+5]);
    IF o2 = OP_LOAD_LOCAL THEN
      IF i + 11 > clen THEN RETURN END;
      o3 := SYSTEM.L2I(fbuf[c+i+10]);
      IF IsIntBin(o3) THEN
        IF (i + 16 <= clen) & (SYSTEM.L2I(fbuf[c+i+11]) = OP_STORE_LOCAL) & NoTgt(i, 16) THEN
          fuseId := F_LL_BIN_ST; fuseLen := 16; RETURN END;
        IF NoTgt(i, 11) THEN fuseId := F_LL_BIN; fuseLen := 11 END
      END
    ELSIF o2 = OP_CONST_I THEN
      IF i + 11 > clen THEN RETURN END;
      o3 := SYSTEM.L2I(fbuf[c+i+10]);
      IF o3 = OP_IADD THEN
        IF (i + 16 <= clen) & (SYSTEM.L2I(fbuf[c+i+11]) = OP_STORE_LOCAL) & (FB32(c+i+12) = u1) & NoTgt(i, 16) THEN
          fuseId := F_INC_L; fuseLen := 16; RETURN END
      END;
      IF IsIntBin(o3) & NoTgt(i, 11) THEN fuseId := F_LC_BIN; fuseLen := 11 END
    ELSIF o2 = OP_STORE_LOCAL THEN
      IF (i + 10 <= clen) & NoTgt(i, 10) THEN fuseId := F_MOV_LL; fuseLen := 10 END
    ELSIF IsIntBin(o2) THEN
      IF (i + 6 <= clen) & NoTgt(i, 6) THEN fuseId := F_STK_L_BIN; fuseLen := 6 END
    END
  ELSIF SYSTEM.L2I(fbuf[c+i]) = OP_LOAD_GLOBAL THEN
    IF i + 7 > clen THEN RETURN END;
    m1 := SYSTEM.L2I(fbuf[c+i+1]); o1 := FB32(c+i+2); o2 := SYSTEM.L2I(fbuf[c+i+6]);
    IF o2 = OP_LOAD_GLOBAL THEN
      IF i + 13 > clen THEN RETURN END;
      o3 := SYSTEM.L2I(fbuf[c+i+12]);
      IF IsIntBin(o3) THEN
        IF (i + 19 <= clen) & (SYSTEM.L2I(fbuf[c+i+13]) = OP_STORE_GLOBAL) & NoTgt(i, 19) THEN
          fuseId := F_GG_BIN_GST; fuseLen := 19; RETURN END;
        IF NoTgt(i, 13) THEN fuseId := F_GG_BIN; fuseLen := 13 END
      END
    ELSIF o2 = OP_CONST_I THEN
      IF i + 12 > clen THEN RETURN END;
      o3 := SYSTEM.L2I(fbuf[c+i+11]);
      IF o3 = OP_IADD THEN
        IF (i + 18 <= clen) & (SYSTEM.L2I(fbuf[c+i+12]) = OP_STORE_GLOBAL) &
           (SYSTEM.L2I(fbuf[c+i+13]) = m1) & (FB32(c+i+14) = o1) & NoTgt(i, 18) THEN
          fuseId := F_INC_G; fuseLen := 18; RETURN END
      END;
      IF IsIntBin(o3) & NoTgt(i, 12) THEN fuseId := F_GC_BIN; fuseLen := 12 END
    ELSIF o2 = OP_STORE_GLOBAL THEN
      IF (i + 12 <= clen) & NoTgt(i, 12) THEN fuseId := F_MOV_GG; fuseLen := 12 END
    ELSIF IsIntBin(o2) THEN
      IF (i + 7 <= clen) & NoTgt(i, 7) THEN fuseId := F_STK_G_BIN; fuseLen := 7 END
    END
  ELSIF SYSTEM.L2I(fbuf[c+i]) = OP_LOAD_AT THEN   (* 10/12: champ via pointeur — mega-fusions d'abord *)
    IF (i + 8 <= clen) & (SYSTEM.L2I(fbuf[c+i+1]) = OP_TO_ADDR) &
       (SYSTEM.L2I(fbuf[c+i+2]) = OP_CONST_I) & (SYSTEM.L2I(fbuf[c+i+7]) = OP_AADD) THEN
      IF (i + 15 <= clen) & (SYSTEM.L2I(fbuf[c+i+8]) = OP_LOAD_GLOBAL) &
         (SYSTEM.L2I(fbuf[c+i+14]) = OP_STORE_AT) & NoTgt(i, 15) THEN
        fuseId := F_PTRF_G_ST; fuseLen := 15; RETURN
      END;
      IF (i + 14 <= clen) & (SYSTEM.L2I(fbuf[c+i+8]) = OP_CONST_I) &
         (SYSTEM.L2I(fbuf[c+i+13]) = OP_STORE_AT) & NoTgt(i, 14) THEN
        fuseId := F_PTRF_C_ST; fuseLen := 14; RETURN
      END;
      IF NoTgt(i, 8) THEN fuseId := F_LD_TOA_CADD; fuseLen := 8 END
    END
  ELSIF SYSTEM.L2I(fbuf[c+i]) = OP_ELEM_ADDR THEN   (* 10/12: accès tableau *)
    IF i + 2 <= clen THEN
      o2 := SYSTEM.L2I(fbuf[c+i+1]);
      IF o2 = OP_LOAD_AT THEN
        IF NoTgt(i, 2) THEN fuseId := F_ELEM_LD; fuseLen := 2 END
      ELSIF o2 = OP_CONST_I THEN
        IF (i + 7 <= clen) & (SYSTEM.L2I(fbuf[c+i+6]) = OP_STORE_AT) & NoTgt(i, 7) THEN
          fuseId := F_ELEM_C_ST; fuseLen := 7
        END
      ELSIF o2 = OP_LOAD_LOCAL THEN
        IF (i + 7 <= clen) & (SYSTEM.L2I(fbuf[c+i+6]) = OP_STORE_AT) & NoTgt(i, 7) THEN
          fuseId := F_ELEM_L_ST; fuseLen := 7
        END
      END
    END
  ELSIF SYSTEM.L2I(fbuf[c+i]) = OP_TO_ADDR THEN    (* 10/12: TO_ADDR+AADD(+LOAD_AT) — champs via pointeur *)
    IF (i + 2 <= clen) & (SYSTEM.L2I(fbuf[c+i+1]) = OP_AADD) THEN
      IF (i + 3 <= clen) & (SYSTEM.L2I(fbuf[c+i+2]) = OP_LOAD_AT) & NoTgt(i, 3) THEN
        fuseId := F_TOA_ADD_LD; fuseLen := 3
      ELSIF NoTgt(i, 2) THEN
        fuseId := F_TOA_ADD; fuseLen := 2
      END
    END
  ELSIF SYSTEM.L2I(fbuf[c+i]) = OP_ADDR_GLOBAL THEN  (* 10/12: stores dans une globale *)
    IF (i + 12 <= clen) & (SYSTEM.L2I(fbuf[c+i+6]) = OP_CONST_I) &
       (SYSTEM.L2I(fbuf[c+i+11]) = OP_STORE_AT) & NoTgt(i, 12) THEN
      fuseId := F_AG_C_ST; fuseLen := 12
    ELSIF (i + 13 <= clen) & (SYSTEM.L2I(fbuf[c+i+6]) = OP_NEW) &
       (SYSTEM.L2I(fbuf[c+i+12]) = OP_STORE_AT) & NoTgt(i, 13) THEN
      fuseId := F_AG_NEW_ST; fuseLen := 13
    END
  ELSIF SYSTEM.L2I(fbuf[c+i]) = OP_CONST_I THEN     (* 10/12: CONST_I+binop *)
    IF i + 6 <= clen THEN
      o2 := SYSTEM.L2I(fbuf[c+i+5]);
      IF IsIntBin(o2) & NoTgt(i, 6) THEN fuseId := F_CI_BIN; fuseLen := 6 END
    END
  ELSIF SYSTEM.L2I(fbuf[c+i]) = OP_SWAP THEN      (* 10/12: SWAP+binop commutatif *)
    IF i + 2 <= clen THEN
      o2 := SYSTEM.L2I(fbuf[c+i+1]);
      IF ((o2 = OP_IADD) OR (o2 = OP_IMUL) OR (o2 = OP_IEQ) OR (o2 = OP_INE)) & NoTgt(i, 2) THEN
        fuseId := F_SWAP_CBIN; fuseLen := 2
      END
    END
  END
END TryFuse;


PROCEDURE FileAlloc(hf: Files.File): INTEGER;
VAR i, h: INTEGER;
BEGIN
  FOR i := 0 TO 255 DO
    IF fileTab[i] = NIL THEN
      fileTab[i] := hf;
      h := HeapAlloc(4);
      heap[h] := FILE_TAG; heap[h+1] := 2; heap[h+2] := i+1; heap[h+3] := 0;
      RETURN h
    END
  END;
  Files.Close(hf);
  RETURN 0
END;

(* guest File ref -> handle (index+1), 0 = invalid *)
PROCEDURE FileHandle(ref: LONGINT): INTEGER;
VAR r: INTEGER;
BEGIN
  IF ref = 0 THEN RETURN 0 END;
  r := SYSTEM.L2I(ref);
  IF heap[r] # FILE_TAG THEN RETURN 0 END;
  RETURN SYSTEM.L2I(heap[r+2])
END;

(* ---------- .obc reading (whole file in fbuf, cursor fcur) ---------- *)
PROCEDURE RU8(): INTEGER;
VAR b: INTEGER;
BEGIN b := SYSTEM.L2I(fbuf[fcur]); INC(fcur); RETURN b END;

PROCEDURE RU32(): LONGINT;
VAR v: LONGINT;
BEGIN
  v := RU8(); v := v + RU8()*256; v := v + RU8()*65536; v := v + RU8()*16777216; RETURN v
END;

PROCEDURE RU64(): LONGINT;
VAR v: LONGINT;
BEGIN
  v := RU8(); v := v + RU8()*256; v := v + RU8()*65536; v := v + RU8()*16777216;
  v := v + RU8()*4294967296; v := v + RU8()*1099511627776;
  v := v + RU8()*281474976710656; v := v + RU8()*72057594037927936; RETURN v
END;

PROCEDURE RStr(VAR buf: ARRAY 256 OF CHAR);
VAR n, i: INTEGER;
BEGIN
  n := SYSTEM.L2I(RU32());
  IF n > LEN(buf, 0) - 1 THEN n := LEN(buf, 0) - 1 END;
  FOR i := 0 TO n-1 DO buf[i] := CHR(RU8()) END;
  buf[n] := 0X
END;

PROCEDURE ReadFile(VAR p: ARRAY 256 OF CHAR);
VAR f: Files.File; b: INTEGER;
BEGIN
  f := Files.Open(p);
  IF f = NIL THEN Out.String("vm: cannot open "); Out.String(p); Out.Ln; SYSTEM.EXIT(1) END;
  flen := 0;
  b := Files.ReadByte(f);
  WHILE b >= 0 DO
    IF flen >= BUFSIZE THEN msgbuf := "file too large"; Fatal END;
    fbuf[flen] := b; INC(flen);
    b := Files.ReadByte(f)
  END;
  Files.Close(f);
  fcur := 0
END;

(* path := d + "/" + nm + ".obc" *)
PROCEDURE MkPath(VAR d, nm: ARRAY 256 OF CHAR);
VAR i, j: INTEGER;
BEGIN
  i := 0; WHILE d[i] # 0X DO path[i] := d[i]; INC(i) END;
  path[i] := CHR(47); INC(i);
  j := 0; WHILE nm[j] # 0X DO path[i] := nm[j]; INC(i); INC(j) END;
  path[i] := CHR(46); INC(i); path[i] := 'o'; INC(i); path[i] := 'b'; INC(i); path[i] := 'c'; INC(i); path[i] := 0X
END;

(* out := d + rel *)
PROCEDURE CatDir(VAR d, out: ARRAY 256 OF CHAR; rel: ARRAY OF CHAR);
VAR i, j: INTEGER;
BEGIN
  i := 0; WHILE d[i] # 0X DO out[i] := d[i]; INC(i) END;
  j := 0; WHILE rel[j] # 0X DO out[i] := rel[j]; INC(i); INC(j) END;
  out[i] := 0X
END;

PROCEDURE TryDir(VAR d, nm: ARRAY 256 OF CHAR): BOOLEAN;
BEGIN
  MkPath(d, nm);
  IF Files.Exists(path) THEN ReadFile(path); RETURN TRUE END;
  RETURN FALSE
END;

(* ---------- install layout: OBERON_HOME / OBERON_PATH (mirror of module.c) ----------
   NB: on n'utilise PAS de tableau-de-tableaux ni de parametre VAR tableau local
   (l'adressage d'element de tableau comme VAR array n'est pas fiable) :
   les repertoires sont mis a plat dans le global `dirs` (80 x 256 chars). *)

PROCEDURE PutDir(base: INTEGER; VAR src: ARRAY 256 OF CHAR);  (* dirs[base..] := src *)
VAR i: INTEGER;
BEGIN i := 0; WHILE (src[i] # 0X) & (i < 255) DO dirs[base+i] := src[i]; INC(i) END; dirs[base+i] := 0X
END;

PROCEDURE StrEq(VAR a, b: ARRAY 256 OF CHAR): BOOLEAN;
VAR i: INTEGER;
BEGIN i := 0; WHILE (a[i] # 0X) & (a[i] = b[i]) DO INC(i) END; RETURN (a[i] = 0X) & (b[i] = 0X) END;

PROCEDURE EndsWithBin(VAR s: ARRAY 256 OF CHAR): BOOLEAN;  (* finit par /bin ou \bin, toute casse *)
VAR n: INTEGER;
BEGIN
  n := 0; WHILE s[n] # 0X DO INC(n) END;
  IF n < 4 THEN RETURN FALSE END;
  IF (s[n-4] # CHR(47)) & (s[n-4] # CHR(92)) THEN RETURN FALSE END;
  RETURN (CAP(s[n-3]) = 'B') & (CAP(s[n-2]) = 'I') & (CAP(s[n-1]) = 'N')
END;

(* home := OBERON_HOME, ou chemin de l'exe sans le /bin final *)
PROCEDURE OberonHome;
VAR n, i, k: INTEGER;
BEGIN
  IF SYSTEM.GETENV("OBERON_HOME", home) THEN RETURN END;
  n := SYSTEM.EXEPATH(ex);
  i := n; WHILE (i > 0) & (ex[i-1] # CHR(47)) & (ex[i-1] # CHR(92)) DO DEC(i) END;
  IF i = 0 THEN home[0] := CHR(46); home[1] := 0X       (* pas de sep -> "." *)
  ELSE
    DEC(i);   (* 12/12: ne PAS inclure le séparateur final (sinon EndsWithBin échoue) *)
    k := 0; WHILE k < i DO home[k] := ex[k]; INC(k) END; home[k] := 0X;
    IF EndsWithBin(home) THEN home[k-4] := 0X END        (* strip /bin *)
  END
END;

(* essaie nm dans: d, d/../lib, d/../../lib, puis OBERON_PATH
   ("." d'abord, entrees env dans l'ordre, $OBERON_HOME/lib en fin si absent) *)
PROCEDURE TryDirs(VAR d, nm: ARRAY 256 OF CHAR): BOOLEAN;
VAR nd, i, j, k, n: INTEGER; sep: CHAR; haveLib: BOOLEAN;
BEGIN
  nd := 0;
  PutDir(0, d); INC(nd);
  CatDir(d, dir2, "/../lib"); PutDir(nd*256, dir2); INC(nd);
  CatDir(d, dir2, "/../../lib"); PutDir(nd*256, dir2); INC(nd);
  CatDir(d, dir2, "/../../selfhost"); PutDir(nd*256, dir2); INC(nd);
  dirs[nd*256] := CHR(46); dirs[nd*256+1] := 0X; INC(nd);   (* "." = CWD en tete de OBERON_PATH *)
  OberonHome;
  CatDir(home, libd, "/lib");
  haveLib := FALSE;
  IF SYSTEM.GETENV("OBERON_PATH", pth) THEN
    n := SYSTEM.EXEPATH(ex);
    sep := CHR(58); i := 0;                            (* ':' par defaut (POSIX) *)
    WHILE ex[i] # 0X DO IF ex[i] = CHR(92) THEN sep := CHR(59) END; INC(i) END;  (* '\' -> Windows -> ';' *)
    i := 0; j := 0;
    WHILE pth[i] # 0X DO
      IF pth[i] = sep THEN
        tok[j] := 0X;
        IF (j > 0) & (nd < 80) THEN
          PutDir(nd*256, tok); INC(nd);
          IF StrEq(tok, libd) THEN haveLib := TRUE END
        END;
        j := 0
      ELSIF j < 255 THEN tok[j] := pth[i]; INC(j) END;
      INC(i)
    END;
    tok[j] := 0X;
    IF (j > 0) & (nd < 80) THEN
      PutDir(nd*256, tok); INC(nd);
      IF StrEq(tok, libd) THEN haveLib := TRUE END
    END
  END;
  IF ~haveLib THEN PutDir(nd*256, libd); INC(nd) END;
  i := 0;
  WHILE i < nd DO
    k := 0; WHILE dirs[i*256+k] # 0X DO dir2[k] := dirs[i*256+k]; INC(k) END; dir2[k] := 0X;
    IF TryDir(dir2, nm) THEN RETURN TRUE END;
    INC(i)
  END;
  RETURN FALSE
END;

(* ---------- module loading ---------- *)
PROCEDURE FindMod(VAR nm: ARRAY 256 OF CHAR): INTEGER;
VAR g, i: INTEGER;
BEGIN
  g := 0;
  WHILE g < nmods DO
    i := 0;
    WHILE (i < 63) & (modName[g, i] = nm[i]) & (nm[i] # 0X) DO INC(i) END;
    IF modName[g, i] = nm[i] THEN RETURN g END;
    INC(g)
  END;
  RETURN -1
END;

(* 12/12: compare le qname stocké à l'offset a dans tq avec celui du type (g,k) *)
PROCEDURE StrEqAt(a, g, k: INTEGER): BOOLEAN;
VAR b, i: INTEGER;
BEGIN
  b := tqOf[g, k]; i := 0;
  WHILE (tq[a+i] = tq[b+i]) & (tq[a+i] # 0X) DO INC(i) END;
  RETURN tq[a+i] = tq[b+i]
END StrEqAt;

PROCEDURE LoadMod(VAR nm: ARRAY 256 OF CHAR; VAR d: ARRAY 256 OF CHAR): INTEGER;
VAR gid, i, j, k, n, nt, np, ns, nc, b, npar, nloc, clen, pstart, pid: INTEGER; v: LONGINT; found, dot: BOOLEAN;
BEGIN
  gid := FindMod(nm);
  IF gid >= 0 THEN RETURN gid END;
  IF nmods >= MAXMOD THEN msgbuf := "too many modules"; Fatal END;
  gid := nmods; INC(nmods);
  i := 0; WHILE (i < 63) & (nm[i] # 0X) DO modName[gid, i] := nm[i]; INC(i) END; modName[gid, i] := 0X;
  (* search path: d, d/../lib, d/../../lib, puis OBERON_PATH ("." + env + $OBERON_HOME/lib) *)
  IF ~TryDirs(d, nm) THEN
    Out.String("vm: cannot open "); Out.String(nm); Out.Ln; SYSTEM.EXIT(1)
  END;
  (* magic "OBC7" + version 1 ou 2 (12/12: v2 = defMod par type) *)
  IF (RU8() # 79) OR (RU8() # 66) OR (RU8() # 67) OR (RU8() # 55) THEN
    msgbuf := "bad .obc file"; Fatal
  END;
  obcVer := SYSTEM.L2I(RU32());
  IF (obcVer # 1) & (obcVer # 2) THEN msgbuf := "bad .obc version"; Fatal END;
  RStr(tname); (* module name *)
  n := SYSTEM.L2I(RU32()); (* nimports *)
  IF n >= MAXMOD THEN msgbuf := "too many imports"; Fatal END;
  map[gid, 0] := gid;
  (* collect import names now; load them AFTER this module is fully parsed,
     because the recursive LoadMod reuses the shared file buffer fbuf *)
  impCount := n;
  FOR i := 0 TO n-1 DO
    RStr(tname);
    j := 0; WHILE (j < 255) & (tname[j] # 0X) DO impNames[i, j] := tname[j]; INC(j) END;
    impNames[i, j] := 0X
  END;
  (* globals section: remember; array allocation after types are known *)
  gsize[gid] := SYSTEM.L2I(RU32());
  IF globalsUsed + gsize[gid] > GLOBSIZE THEN msgbuf := "globals overflow"; Fatal END;
  gbase[gid] := globalsUsed; globalsUsed := globalsUsed + gsize[gid];
  gNg := SYSTEM.L2I(RU32());
  IF gNg > MAXGLOB THEN msgbuf := "too many globals"; Fatal END;
  FOR i := 0 TO gNg-1 DO
    RStr(tname); gOff[i] := SYSTEM.L2I(RU32()); gTidx[i] := SYSTEM.L2I(RU32()); gExp[i] := RU8()
  END;
  (* types *)
  nt := SYSTEM.L2I(RU32());
  IF nt > MAXTYPE THEN msgbuf := "too many types"; Fatal END;
  ntypes[gid] := nt;
  FOR k := 0 TO nt-1 DO
    j := RU8(); RStr(tname); (* kind, name *)
    (* 12/12: defMod (v2) ; v1 -> nom du module courant — ordre d'écriture: kind, name, defMod, exported *)
    IF obcVer = 2 THEN RStr(tname2)
    ELSE
      i := 0; WHILE (i < 63) & (modName[gid, i] # 0X) DO tname2[i] := modName[gid, i]; INC(i) END; tname2[i] := 0X
    END;
    RU8(); (* exported *)
    tqOf[gid, k] := 0;
    tkind[gid, k] := j; tbase[gid, k] := -1; tto[gid, k] := -1; telem[gid, k] := -1;
    tpayload[gid, k] := 0; tndim[gid, k] := 0; ttotal[gid, k] := 1;
    IF j = TK_ARRAY THEN
      n := SYSTEM.L2I(RU32());
      IF n < 0 THEN (* 0xFFFFFFFF sentinel: open array param "ARRAY OF T", no dims *)
        n := 1; tndim[gid, k] := 1; tdims[gid, k, 0] := 1073741823; ttotal[gid, k] := 1073741823
      ELSE
        IF n > MAXDIM THEN msgbuf := "too many array dims"; Fatal END;
        tndim[gid, k] := n;
        v := 1;
        FOR i := 0 TO n-1 DO tdims[gid, k, i] := SYSTEM.L2I(RU32()); v := v * tdims[gid, k, i] END;
        ttotal[gid, k] := SYSTEM.L2I(v)
      END;
      telem[gid, k] := SYSTEM.L2I(RU32()) (* elem type *)
    ELSIF j = TK_RECORD THEN
      tpayload[gid, k] := SYSTEM.L2I(RU32());
      b := SYSTEM.L2I(RU32());
      IF b >= 0 THEN tbase[gid, k] := b END; (* 0xFFFFFFFF -> -1 *)
      n := SYSTEM.L2I(RU32()); (* nfields *)
      FOR i := 0 TO n-1 DO RStr(tname); RU32(); RU32() END
    ELSIF j = TK_POINTER THEN
      tto[gid, k] := SYSTEM.L2I(RU32())
    ELSIF j = TK_PROC THEN
      (* procedural type: skip payload (nparams, per-param type+var flag, result type) *)
      n := SYSTEM.L2I(RU32());
      FOR i := 0 TO n-1 DO RU32(); RU8() END;
      RU32()
    END;
    (* 12/12: enregistrer le qname "defMod.name" des types composites nommés (alias de tags plus bas) *)
    IF (tname[0] # 0X) & ((j = TK_ARRAY) OR (j = TK_RECORD) OR (j = TK_POINTER) OR (j = TK_PROC)) THEN
      IF tqN + 160 < 65536 THEN
        tqOf[gid, k] := tqN;
        (* 12/12: defMod contenant '.' = clé canonique explicite (alias "TYPE n = M.T") : copié tel quel *)
        dot := FALSE; i := 0;
        WHILE (i < 63) & (tname2[i] # 0X) DO
          IF tname2[i] = CHR(46) THEN dot := TRUE END;
          tq[tqN] := tname2[i]; INC(tqN); INC(i)
        END;
        IF ~dot THEN
          tq[tqN] := CHR(46); INC(tqN);
          i := 0; WHILE (i < 95) & (tname[i] # 0X) DO tq[tqN] := tname[i]; INC(tqN); INC(i) END
        END;
        tq[tqN] := 0X; INC(tqN)
      END
    END
  END;
  (* runtime tags for records — 12/12: alias par qname (même type record = même tag cross-module) *)
  FOR k := 0 TO nt-1 DO
    IF tkind[gid, k] = TK_RECORD THEN
      found := FALSE;
      IF tqOf[gid, k] > 0 THEN
        i := 0;
        WHILE (i < tqE) & ~found DO
          IF StrEqAt(tqOf[gid, k], tqG[i], tqK[i]) THEN
            rtTag[gid, k] := rtTag[tqG[i], tqK[i]];   (* alias vers le tag d'origine *)
            found := TRUE
          ELSE INC(i)
          END
        END
      END;
      IF ~found THEN   (* pas d'alias : nouveau tag, on enregistre le qname *)
        INC(tagCounter);
        IF tagCounter >= 1024 THEN msgbuf := "too many record types"; Fatal END;
        rtTag[gid, k] := tagCounter; vmTagBase[tagCounter] := 0;
        IF (tqOf[gid, k] > 0) & (tqE < 2048) THEN tqG[tqE] := gid; tqK[tqE] := k; INC(tqE) END
      END
    END
  END;
  FOR k := 0 TO nt-1 DO
    (* NB: & is NOT short-circuiting in Oberon -> nested IFs to guard indexes *)
    IF tkind[gid, k] = TK_RECORD THEN
      IF tbase[gid, k] >= 0 THEN
        vmTagBase[rtTag[gid, k]] := rtTag[gid, tbase[gid, k]]
      END
    END;
    IF tkind[gid, k] = TK_POINTER THEN
      IF tto[gid, k] >= 0 THEN
        IF tkind[gid, tto[gid, k]] = TK_RECORD THEN
          rtPtrTag[gid, k] := rtTag[gid, tto[gid, k]];
          rtPtrSize[gid, k] := tpayload[gid, tto[gid, k]]
        END
      END
    END
  END;
  (* allocate array globals *)
  FOR i := 0 TO gNg-1 DO
    IF tkind[gid, gTidx[i]] = TK_ARRAY THEN globals[gbase[gid] + gOff[i]] := AllocArray(gid, gTidx[i]) END
  END;
  (* procs *)
  np := SYSTEM.L2I(RU32());
  IF np > MAXPROC THEN msgbuf := "too many procs"; Fatal END;
  FOR k := 0 TO np-1 DO
    RStr(tname); RU8(); RU8(); (* name, exported, isBody *)
    npar := SYSTEM.L2I(RU32());
    FOR i := 0 TO npar-1 DO RStr(tname); RU32(); RU8() END;
    nloc := SYSTEM.L2I(RU32());
    phasResult[gid, k] := RU8(); RU32(); (* result type *)
    clen := SYSTEM.L2I(RU32());
    pnparams[gid, k] := npar; pnlocals[gid, k] := nloc;
    IF codeUsed + clen > CODESIZE THEN msgbuf := "code overflow"; Fatal END;
    pcofs[gid, k] := codeUsed; pclen[gid, k] := clen;
    (* translate bytecode to threaded code: opcode slot -> handler proc value, operands verbatim.
       Peephole fusion: a recognized sequence is replaced by ONE fused handler slot followed by
       the original bytes (i+1..i+len-1) verbatim — total cells = original length, so jump
       targets (byte offsets) stay valid. Fused handlers read operands at the original offsets. *)
    cs := fcur;
    ScanTargets(cs, clen);
    i := 0;
    WHILE i < clen DO
      op := SYSTEM.L2I(fbuf[cs+i]);
      IF (op < 0) OR (op >= OP_COUNT) THEN msgbuf := "bad opcode"; Fatal END;
      pstart := codeUsed;   (* 10/12: profilage *)
      TryFuse(cs, clen, i);
      IF fuseId >= 0 THEN
        code[codeUsed] := PROCC(handlers[fuseId]); INC(codeUsed);
        FOR j := 1 TO fuseLen-1 DO code[codeUsed] := fbuf[cs+i+j]; INC(codeUsed) END;
        i := i + fuseLen
      ELSE
        code[codeUsed] := PROCC(handlers[op]); INC(codeUsed);
        IF op = OP_JUMPTABLE THEN
          n := SYSTEM.L2I(FB32(cs+i+1));
          (* keep n verbatim as 4 byte-cells (threaded layout = 1 byte per cell) *)
          code[codeUsed] := n MOD 256; INC(codeUsed);
          code[codeUsed] := (n DIV 256) MOD 256; INC(codeUsed);
          code[codeUsed] := (n DIV 65536) MOD 256; INC(codeUsed);
          code[codeUsed] := (n DIV 16777216) MOD 256; INC(codeUsed);
          FOR j := 0 TO (n+2)*4-1 DO code[codeUsed] := fbuf[cs+i+5+j]; INC(codeUsed) END;
          i := i + 13 + 4*n
        ELSE
          FOR j := 0 TO OpLen(op)-1 DO code[codeUsed] := fbuf[cs+i+1+j]; INC(codeUsed) END;
          i := i + 1 + OpLen(op)
        END
      END;
      IF profOn THEN   (* 10/12: opid[] = id handler (fusion ou opcode) pour chaque cellule écrite *)
        IF fuseId >= 0 THEN pid := fuseId ELSE pid := op END;
        j := pstart;
        WHILE j < codeUsed DO opid[j] := pid; INC(j) END
      END
    END;
    fcur := cs + clen

  END;
  (* string pool *)
  ns := SYSTEM.L2I(RU32());
  IF ns > MAXSTR THEN msgbuf := "too many strings"; Fatal END;
  nstr[gid] := ns;   (* 10/12 *)
  FOR k := 0 TO ns-1 DO RStr(tname); strRefs[gid, k] := AllocString(tname) END;
  (* consts section (appended after strings; absent in old .obc) — skip it:
     const values were folded at compile time by the host compiler *)
  IF fcur < flen THEN
    nc := SYSTEM.L2I(RU32());
    FOR k := 0 TO nc-1 DO RStr(tname); RU32(); v := RU32(); v := v + RU32()*4294967296; RU8() END
  END;
  (* now load the imports (recursion reuses fbuf, safe: this module is fully parsed) *)
  FOR i := 0 TO impCount-1 DO
    j := 0; WHILE impNames[i, j] # 0X DO tname[j] := impNames[i, j]; INC(j) END;
    tname[j] := 0X;
    map[gid, i+1] := LoadMod(tname, d)
  END;
  RETURN gid
END;

(* ---------- builtin tables (mirror bootstrap/src/rt.c) ---------- *)
PROCEDURE BuiltinNparams(id: INTEGER): INTEGER;
BEGIN
  CASE id OF
    0, 1, 10: RETURN 2
  | 2, 3, 5, 6, 7, 8, 9, 11, 12, 20, 21, 22, 23, 27, 28, 29, 31, 32: RETURN 1
  | 24, 30: RETURN 2
  | 25, 26: RETURN 3
  | 40, 41, 42, 44, 45, 46, 48: RETURN 2
  | 43, 50, 51, 52, 53, 54: RETURN 1
  | 80: RETURN 10                      (* FFI CALLC(fn, n, a0..a7) *)
  | 81, 83, 84, 86, 87, 88, 91: RETURN 1  (* LOADLIB/FREELIB/CSTR/MALLOC/FREE/PEEK/EXEPATH *)
  | 82, 85, 89, 90: RETURN 2           (* SYMBOL/STR/POKE/GETENV *)
  | 92: RETURN 1                        (* BYTECHK *)
  | 93, 94: RETURN 2                    (* PACK, UNPK *)
  | 95: RETURN 3                        (* CALLCA(fn, n, argsPtr) *)
  | 96: RETURN 1                        (* ADR *)
  | 97, 98, 99: RETURN 2                (* GET, PUT, VAL *)
  | 101: RETURN 1                       (* RUN(cmd) *)
  | 102: RETURN 3                       (* CAPTURE(cmd, VAR out, VAR err) *)
  | 103: RETURN 4                       (* PIPE(cmd, in, VAR out, VAR err) *)
  | 104, 105, 107, 112, 114: RETURN 1   (* Net: listen/accept/udpbind/close/getport *)
  | 106, 113: RETURN 2                  (* Net: connect(host,port), settimeout(s,ms) *)
  | 108, 109: RETURN 3                  (* Net: send/recv(s, VAR buf, len) *)
  | 110, 111: RETURN 5                  (* Net: sendto/recvfrom *)
  ELSE RETURN 0 (* 4, 47, 49 *)
  END
END;

PROCEDURE BuiltinHasResult(id: INTEGER): INTEGER;
BEGIN
  CASE id OF
    20, 21, 23, 25, 27, 28, 29, 31, 32,
    40, 41, 42, 43, 44, 45, 46, 47, 49, 51, 52, 53, 54,
    80, 81, 82, 84, 86, 88, 90, 91, 92, 95, 96, 99, 100, 101, 102, 103, 116, 117: RETURN 1  (* + HEAPCAP/STACKCAP/TIME, RUN/CAPTURE/PIPE *)
  | 104, 105, 106, 107, 108, 109, 110, 111, 113, 114: RETURN 1              (* Net with result *)
  | 115: RETURN 1                                                       (* SYSTEM.GC: has result (nparams 0 = ELSE) *)
  ELSE RETURN 0
  END
END;

(* ---------- guest builtins (module 255), implemented via the host's Out/In/Files/SYSTEM ---------- *)
PROCEDURE CallBuiltin(id, base, nparams: INTEGER);
VAR ref, ndim, total, hdr, i, n, len, h, c, e: INTEGER;
    hf: Files.File; hx: INTEGER; hr: REAL; hc: CHAR;
    rport: INTEGER;                  (* Net.RecvFrom port out *)
    v, bits: LONGINT;
BEGIN
  CASE id OF
    0: Out.Int(SYSTEM.L2I(stack[base]), SYSTEM.L2I(stack[base+1]))          (* Out.Int *)
  | 1: Out.Real(SYSTEM.BITSREAL(stack[base]), SYSTEM.L2I(stack[base+1]))     (* Out.Real *)
  | 2: Out.Char(CHR(SYSTEM.L2I(stack[base])))                                 (* Out.Char *)
  | 3: ref := SYSTEM.L2I(stack[base]);                                         (* Out.String *)
     IF ref # 0 THEN
       ndim := -SYSTEM.L2I(heap[ref]); total := SYSTEM.L2I(heap[ref+ndim+1]);
       i := 0;
       WHILE i < total DO
         IF heap[ref+ndim+3+i] = 0 THEN i := total
         ELSE Out.Char(CHR(SYSTEM.L2I(heap[ref+ndim+3+i]))); INC(i) END
       END
     END
  | 4: Out.Ln                                                                  (* Out.Ln *)
  | 5: In.Int(hx); MemWrite(stack[base], hx)                                   (* In.Int *)
  | 6: In.Real(hr); MemWrite(stack[base], SYSTEM.REALBITS(hr))                 (* In.Real *)
  | 7: In.Char(hc); MemWrite(stack[base], ORD(hc))                             (* In.Char *)
  | 8: In.Line(hb);                                                            (* In.Line *)
     ref := SYSTEM.L2I(MemRead(stack[base]));
     ndim := -SYSTEM.L2I(heap[ref]); total := SYSTEM.L2I(heap[ref+ndim+1]); hdr := ndim+3;
     n := 0; WHILE hb[n] # 0X DO INC(n) END;
     IF n > total - 1 THEN n := total - 1 END;
     FOR i := 0 TO n-1 DO heap[ref+hdr+i] := ORD(hb[i]) END;
     heap[ref+hdr+n] := 0
  | 9: haltCode := SYSTEM.L2I(stack[base]); running := FALSE                   (* HALT *)
  | 10: Out.Long(stack[base], SYSTEM.L2I(stack[base+1]))                       (* Out.Long *)
  | 11: Out.Byte(SYSTEM.L2I(stack[base]))                                      (* Out.Byte *)
  | 12: In.Byte(hx); MemWrite(stack[base], hx)                                  (* In.Byte, -1 at EOF *)
  | 20: RefToStr(stack[base], nm); hf := Files.Open(nm);                       (* Files.Open *)
      IF hf = NIL THEN stack[base] := 0 ELSE stack[base] := FileAlloc(hf) END
  | 21: RefToStr(stack[base], nm); hf := Files.Create(nm);                     (* Files.Create *)
      IF hf = NIL THEN stack[base] := 0 ELSE stack[base] := FileAlloc(hf) END
  | 22: h := FileHandle(stack[base]);                                           (* Files.Close *)
      IF h # 0 THEN Files.Close(fileTab[h-1]); fileTab[h-1] := NIL END
  | 23: h := FileHandle(stack[base]); ref := SYSTEM.L2I(stack[base]);          (* Files.ReadByte *)
      IF h = 0 THEN c := -1 ELSE c := Files.ReadByte(fileTab[h-1]) END;
      IF c < 0 THEN heap[ref+3] := 1 END;
      stack[base] := c
  | 24: h := FileHandle(stack[base]);                                           (* Files.WriteByte *)
      IF h # 0 THEN Files.WriteByte(fileTab[h-1], SYSTEM.L2I(stack[base+1])) END
  | 25: h := FileHandle(stack[base]); ref := SYSTEM.L2I(stack[base+1]);        (* Files.Read *)
      len := SYSTEM.L2I(stack[base+2]); n := 0;
      IF (h # 0) & (ref # 0) THEN
        ndim := -SYSTEM.L2I(heap[ref]); total := SYSTEM.L2I(heap[ref+ndim+1]); hdr := ndim+3;
        IF len > total THEN len := total END;
        i := 0;
        WHILE i < len DO
          c := Files.ReadByte(fileTab[h-1]);
          IF c < 0 THEN heap[ref+3] := 1; i := len ELSE heap[ref+hdr+i] := c; INC(i); INC(n) END
        END
      END;
      stack[base] := n
  | 26: h := FileHandle(stack[base]); ref := SYSTEM.L2I(stack[base+1]);        (* Files.Write *)
      len := SYSTEM.L2I(stack[base+2]);
      IF (h # 0) & (ref # 0) THEN
        ndim := -SYSTEM.L2I(heap[ref]); total := SYSTEM.L2I(heap[ref+ndim+1]); hdr := ndim+3;
        IF len > total THEN len := total END;
        FOR i := 0 TO len-1 DO
          Files.WriteByte(fileTab[h-1], SYSTEM.L2I(SYSTEM.BAND(heap[ref+hdr+i], 255)))
        END
      END
  | 27: h := FileHandle(stack[base]);                                           (* Files.Eof *)
      IF h = 0 THEN stack[base] := 1
      ELSE
        IF (heap[SYSTEM.L2I(stack[base])+3] # 0) OR Files.Eof(fileTab[h-1])
        THEN stack[base] := 1 ELSE stack[base] := 0 END
      END
  | 28: h := FileHandle(stack[base]);                                           (* Files.Length *)
      IF h = 0 THEN stack[base] := 0 ELSE stack[base] := Files.Length(fileTab[h-1]) END
  | 29: h := FileHandle(stack[base]);                                           (* Files.Pos *)
      IF h = 0 THEN stack[base] := 0 ELSE stack[base] := Files.Pos(fileTab[h-1]) END
  | 30: h := FileHandle(stack[base]);                                           (* Files.Set *)
      IF h # 0 THEN Files.Set(fileTab[h-1], stack[base+1]) END
  | 31: RefToStr(stack[base], nm);                                              (* Files.Delete *)
      IF Files.Delete(nm) THEN stack[base] := 1 ELSE stack[base] := 0 END
  | 32: RefToStr(stack[base], nm);                                              (* Files.Exists *)
      IF Files.Exists(nm) THEN stack[base] := 1 ELSE stack[base] := 0 END
  | 40: stack[base] := SYSTEM.BAND(stack[base], stack[base+1])                 (* SYSTEM.BAND *)
  | 41: stack[base] := SYSTEM.BOR(stack[base], stack[base+1])                  (* SYSTEM.BOR *)
  | 42: stack[base] := SYSTEM.BXOR(stack[base], stack[base+1])                 (* SYSTEM.BXOR *)
  | 43: stack[base] := SYSTEM.BNOT(stack[base])                                 (* SYSTEM.BNOT *)
  | 44: stack[base] := SYSTEM.LSH(stack[base], stack[base+1])                  (* SYSTEM.LSH *)
  | 45: stack[base] := SYSTEM.ROT(stack[base], stack[base+1])                  (* SYSTEM.ROT *)
  | 46: IF SYSTEM.BIT(stack[base], stack[base+1])                               (* SYSTEM.BIT *)
      THEN stack[base] := 1 ELSE stack[base] := 0 END
  | 47: stack[base] := hostArgc - 1                                             (* SYSTEM.ARGC *)
  | 48: i := SYSTEM.L2I(stack[base]);                                           (* SYSTEM.ARGV *)
      IF (i >= 0) & (i < hostArgc - 1) THEN SYSTEM.ARGV(i+1, hb) ELSE hb[0] := 0X END;
      ref := SYSTEM.L2I(MemRead(stack[base+1]));
      ndim := -SYSTEM.L2I(heap[ref]); total := SYSTEM.L2I(heap[ref+ndim+1]); hdr := ndim+3;
      n := 0; WHILE hb[n] # 0X DO INC(n) END;
      IF n > total - 1 THEN n := total - 1 END;
      FOR i := 0 TO n-1 DO heap[ref+hdr+i] := ORD(hb[i]) END;
      heap[ref+hdr+n] := 0
  | 49: stack[base] := SYSTEM.TICKS()                                          (* SYSTEM.TICKS *)
  | 50: haltCode := SYSTEM.L2I(stack[base]); running := FALSE                  (* SYSTEM.EXIT *)
  | 51: stack[base] := SYSTEM.L2I(stack[base])                                  (* SYSTEM.L2I *)
  | 52: stack[base] := SYSTEM.REALBITS(SYSTEM.BITSREAL(stack[base]))            (* SYSTEM.REALBITS *)
  | 53: stack[base] := SYSTEM.REALBITS(SYSTEM.BITSREAL(stack[base]))            (* SYSTEM.BITSREAL *)
  | 54: stack[base] := SYSTEM.REALBITS(SYSTEM.I2REAL(SYSTEM.L2I(stack[base])))  (* SYSTEM.I2REAL *)
  | 96: (* SYSTEM.ADR: identity — the tagged address is already the argument *)
  | 97: MemWrite(stack[base+1], MemRead(stack[base]))                         (* SYSTEM.GET *)
  | 98: MemWrite(stack[base], stack[base+1])                                  (* SYSTEM.PUT *)
  | 100: stack[base] := heapCap                                              (* SYSTEM.HEAPCAP: guest heap capacity (grows x2) *)
  | 116: stack[base] := stackCap                                             (* 10/12: SYSTEM.STACKCAP: guest value-stack capacity (grows x2) *)
  | 117: stack[base] := SYSTEM.TIME()                                         (* 16/12: SYSTEM.TIME: Unix time (UTC seconds) *)
  | 115: VmGC(); stack[base] := heapUsed                                     (* SYSTEM.GC (06/12): collecte le tas invité, retourne heapUsed *)
  | 101: RefToStr(stack[base], nm); stack[base] := SYSTEM.RUN(nm)            (* RUN(cmd): exit code *)
  | 102: RefToStr(stack[base], nm);                                           (* CAPTURE(cmd, VAR out, VAR err) *)
      stack[base] := SYSTEM.CAPTURE(nm, ob, eb);
      CopyToGuest(ob, stack[base+1]); CopyToGuest(eb, stack[base+2])
  | 103: RefToStr(stack[base], nm); RefToStr(stack[base+1], ib);             (* PIPE(cmd, in, VAR out, VAR err) *)
      stack[base] := SYSTEM.PIPE(nm, ib, ob, eb);
      CopyToGuest(ob, stack[base+2]); CopyToGuest(eb, stack[base+3])
  | 104: stack[base] := Net.TCPListen(SYSTEM.L2I(stack[base]))               (* Net.TCPListen(port) *)
  | 105: stack[base] := Net.TCPAccept(stack[base])                           (* Net.TCPAccept(ls) *)
  | 106: RefToStr(stack[base], nm);                                           (* Net.TCPConnect(host, port) *)
      stack[base] := Net.TCPConnect(nm, SYSTEM.L2I(stack[base+1]))
  | 107: stack[base] := Net.UDPBind(SYSTEM.L2I(stack[base]))                 (* Net.UDPBind(port) *)
  | 108: n := SYSTEM.L2I(stack[base+2]); IF n > 8192 THEN n := 8192 END;      (* Net.Send(s, VAR buf, len) *)
      RefToBuf(MemRead(stack[base+1]), nb, n);
      stack[base] := Net.Send(stack[base], nb, n)
  | 109: n := SYSTEM.L2I(stack[base+2]); IF n > 8192 THEN n := 8192 END;      (* Net.Recv(s, VAR buf, max) *)
      stack[base] := Net.Recv(stack[base], nb, n);
      IF stack[base] > 0 THEN BufToGuest(nb, stack[base+1], SYSTEM.L2I(stack[base])) END
  | 110: n := SYSTEM.L2I(stack[base+2]); IF n > 8192 THEN n := 8192 END;      (* Net.SendTo(s, VAR buf, len, host, port) *)
      RefToStr(stack[base+3], nm);
      RefToBuf(MemRead(stack[base+1]), nb, n);
      stack[base] := Net.SendTo(stack[base], nb, n, nm, SYSTEM.L2I(stack[base+4]))
  | 111: n := SYSTEM.L2I(stack[base+2]); IF n > 8192 THEN n := 8192 END;      (* Net.RecvFrom(s, VAR buf, max, VAR host, VAR port) *)
      stack[base] := Net.RecvFrom(stack[base], nb, n, hb, rport);
      IF stack[base] > 0 THEN BufToGuest(nb, stack[base+1], SYSTEM.L2I(stack[base])) END;
      CopyToGuest(hb, stack[base+3]);
      MemWrite(stack[base+4], rport)
  | 112: Net.Close(stack[base])                                              (* Net.Close(s) *)
  | 113: stack[base] := Net.SetTimeout(stack[base], SYSTEM.L2I(stack[base+1])) (* Net.SetTimeout(s, ms) *)
  | 114: stack[base] := Net.GetPort(stack[base])                             (* Net.GetPort(s) *)
  | 95: stack[base] := SYSTEM.CALLCA(stack[base], SYSTEM.L2I(stack[base+1]), stack[base+2])  (* FFI CALLCA *)
  | 92: (* BYTECHK(v): range 0..255, value passes through *)
      v := stack[base];
      IF (v < 0) OR (v > 255) THEN RtError(1, "BYTE value out of range 0..255"); RETURN END;
      stack[base] := v
  | 93: (* PACK(VAR x: REAL; n: INTEGER): x := x * 2^n (arithmetic, exact) *)
      hr := SYSTEM.BITSREAL(MemRead(stack[base]));
      n := SYSTEM.L2I(stack[base+1]);
      IF n >= 0 THEN FOR i := 1 TO n DO hr := hr * 2.0 END
      ELSE FOR i := 1 TO -n DO hr := hr / 2.0 END
      END;
      MemWrite(stack[base], SYSTEM.REALBITS(hr))
  | 94: (* UNPK(VAR x: REAL; VAR n: INTEGER): n := exponent, x normalized to [1,2) *)
      hr := SYSTEM.BITSREAL(MemRead(stack[base]));
      hx := 0; IF hr < 0.0 THEN hx := 1; hr := -hr END;
      e := 0;
      IF hr # 0.0 THEN
        WHILE hr >= 2.0 DO hr := hr / 2.0; INC(e) END;
        WHILE hr < 1.0 DO hr := hr * 2.0; DEC(e) END;
        IF hx = 1 THEN hr := -hr END
      END;
      MemWrite(stack[base], SYSTEM.REALBITS(hr));
      MemWrite(stack[base+1], e)
  | 80: stack[base] := SYSTEM.CALLC(stack[base], SYSTEM.L2I(stack[base+1]),  (* FFI CALLC *)
        stack[base+2], stack[base+3], stack[base+4], stack[base+5],
        stack[base+6], stack[base+7], stack[base+8], stack[base+9])
  | 81: RefToStr(stack[base], nm); stack[base] := SYSTEM.LOADLIB(nm)          (* FFI LOADLIB *)
  | 82: RefToStr(stack[base+1], nm); stack[base] := SYSTEM.SYMBOL(stack[base], nm) (* FFI SYMBOL *)
  | 83: SYSTEM.FREELIB(stack[base])                                           (* FFI FREELIB *)
  | 84: RefToStr(stack[base], nm); stack[base] := SYSTEM.CSTR(nm)             (* FFI CSTR *)
  | 85: SYSTEM.STR(stack[base], hb);                                          (* FFI STR *)
      ref := SYSTEM.L2I(MemRead(stack[base+1]));
      ndim := -SYSTEM.L2I(heap[ref]); total := SYSTEM.L2I(heap[ref+ndim+1]); hdr := ndim+3;
      n := 0; WHILE hb[n] # 0X DO INC(n) END;
      IF n > total - 1 THEN n := total - 1 END;
      FOR i := 0 TO n-1 DO heap[ref+hdr+i] := ORD(hb[i]) END;
      heap[ref+hdr+n] := 0
  | 86: stack[base] := SYSTEM.MALLOC(stack[base])                             (* FFI MALLOC *)
  | 87: SYSTEM.FREE(stack[base])                                              (* FFI FREE *)
  | 88: stack[base] := SYSTEM.PEEK(stack[base])                               (* FFI PEEK *)
  | 89: SYSTEM.POKE(stack[base], stack[base+1])                               (* FFI POKE *)
  | 90: RefToStr(stack[base], nm);                                            (* FFI GETENV *)
      IF SYSTEM.GETENV(nm, hb) THEN stack[base] := 1 ELSE stack[base] := 0 END;
      ref := SYSTEM.L2I(MemRead(stack[base+1]));
      ndim := -SYSTEM.L2I(heap[ref]); total := SYSTEM.L2I(heap[ref+ndim+1]); hdr := ndim+3;
      n := 0; WHILE hb[n] # 0X DO INC(n) END;
      IF n > total - 1 THEN n := total - 1 END;
      FOR i := 0 TO n-1 DO heap[ref+hdr+i] := ORD(hb[i]) END;
      heap[ref+hdr+n] := 0
  | 91: n := SYSTEM.EXEPATH(hb);                                               (* FFI EXEPATH *)
      ref := SYSTEM.L2I(MemRead(stack[base]));
      ndim := -SYSTEM.L2I(heap[ref]); total := SYSTEM.L2I(heap[ref+ndim+1]); hdr := ndim+3;
      IF n > total - 1 THEN n := total - 1 END;
      FOR i := 0 TO n-1 DO heap[ref+hdr+i] := ORD(hb[i]) END;
      heap[ref+hdr+n] := 0;
      stack[base] := n
  ELSE msgbuf := "unknown builtin"; Fatal
  END
END;

(* ---------- code pool readers ---------- *)
PROCEDURE RD32(o: INTEGER): LONGINT;
BEGIN RETURN code[o] + code[o+1]*256 + code[o+2]*65536 + code[o+3]*16777216 END;

PROCEDURE RD64(o: INTEGER): LONGINT;
VAR v: LONGINT;
BEGIN
  v := code[o] + code[o+1]*256 + code[o+2]*65536 + code[o+3]*16777216;
  v := v + code[o+4]*4294967296 + code[o+5]*1099511627776 + code[o+6]*281474976710656 + code[o+7]*72057594037927936;
  RETURN v
END;

(* ---------- the interpreter ---------- *)


(* ---------- threaded-code handlers (generated from the former CASE branches) ---------- *)
PROCEDURE H_OP_LOAD_LOCAL();
BEGIN
 u := RD32(cofs+pc); pc := pc+4;
        ld := SYSTEM.L2I(SYSTEM.LSH(u, -16)); off := SYSTEM.L2I(SYSTEM.BAND(u, 65535));
        fi := fp-1; WHILE ld > 0 DO fi := fslink[fi]; DEC(ld) END;
        IF fi < 0 THEN msgbuf := "bad static link"; Fatal END;
        slot := fbase[fi] + off; Push(stack[slot])
END H_OP_LOAD_LOCAL;

PROCEDURE H_OP_CONST_I();
BEGIN
 u := RD32(cofs+pc); pc := pc+4; Push(ToI32(u))
END H_OP_CONST_I;

PROCEDURE H_OP_IADD();
BEGIN
 b := Pop(); a := Pop(); Push(ToI32(a + b))
END H_OP_IADD;

PROCEDURE H_OP_JZ();
BEGIN
 u := RD32(cofs+pc); pc := pc+4; IF Pop() = 0 THEN pc := SYSTEM.L2I(u) END
END H_OP_JZ;

PROCEDURE H_OP_CALL();
BEGIN

        lmod := SYSTEM.L2I(code[cofs+pc]); pidx := SYSTEM.L2I(RD32(cofs+pc+4)); steps := SYSTEM.L2I(RD32(cofs+pc+8));
        pc := pc+12;
        IF lmod = 255 THEN
          n := BuiltinNparams(pidx); base := sp - n;
          CallBuiltin(pidx, base, n);
          IF base + BuiltinHasResult(pidx) >= SYSTEM.L2I(stackCap) THEN GrowStack(base + BuiltinHasResult(pidx) + 1024) END;  (* 10/12 *)
          sp := base + BuiltinHasResult(pidx)
        ELSE
          g := map[cur, lmod];
          base := sp - pnparams[g, pidx];
          fi := fp-1; st := steps;
          WHILE (st > 0) & (fi >= 0) DO fi := fslink[fi]; DEC(st) END;
          IF fp >= FRAMES THEN msgbuf := "frame overflow"; Fatal END;
          fpc[fp-1] := pc;
          fmod[fp] := g; fproc[fp] := pidx; fpc[fp] := 0; fbase[fp] := base; fslink[fp] := fi;
          fextra[fp] := 0; fcref[fp] := 0; INC(fp);
          IF base + pnlocals[g, pidx] >= SYSTEM.L2I(stackCap) THEN GrowStack(base + pnlocals[g, pidx] + 1024) END;  (* 10/12 *)
          sp := base + pnlocals[g, pidx];
          pc := 0
        END
END H_OP_CALL;

PROCEDURE H_OP_STORE_LOCAL();
BEGIN
 u := RD32(cofs+pc); pc := pc+4;
        ld := SYSTEM.L2I(SYSTEM.LSH(u, -16)); off := SYSTEM.L2I(SYSTEM.BAND(u, 65535));
        fi := fp-1; WHILE ld > 0 DO fi := fslink[fi]; DEC(ld) END;
        slot := fbase[fi] + off; stack[slot] := Pop()
END H_OP_STORE_LOCAL;

PROCEDURE H_OP_INE();
BEGIN
 b := Pop(); a := Pop(); IF a # b THEN Push(1) ELSE Push(0) END
END H_OP_INE;

PROCEDURE H_OP_ADDR_LOCAL();
BEGIN
 u := RD32(cofs+pc); pc := pc+4;
        ld := SYSTEM.L2I(SYSTEM.LSH(u, -16)); off := SYSTEM.L2I(SYSTEM.BAND(u, 65535));
        fi := fp-1; WHILE ld > 0 DO fi := fslink[fi]; DEC(ld) END;
        slot := fbase[fi] + off; Push(slot)
END H_OP_ADDR_LOCAL;

PROCEDURE H_OP_ILT();
BEGIN
 b := Pop(); a := Pop(); IF a < b THEN Push(1) ELSE Push(0) END
END H_OP_ILT;

PROCEDURE H_OP_JMP();
BEGIN
 pc := SYSTEM.L2I(RD32(cofs+pc))
END H_OP_JMP;

PROCEDURE H_OP_ELEM_ADDR();
BEGIN
 b := Pop(); a := Pop();
        IF a = 0 THEN RtError(2, "nil pointer dereference"); RETURN END;
        tg := heap[SYSTEM.L2I(a)];
        IF tg >= 0 THEN msgbuf := "indexing non-array"; Fatal END;
        n := SYSTEM.L2I(-tg); t := heap[SYSTEM.L2I(a) + n + 1];
        IF (b < 0) OR (b >= t) THEN RtError(1, "index out of range"); RETURN END;
        Push(SYSTEM.LSH(2, 56) + a + n + 3 + b)
END H_OP_ELEM_ADDR;

PROCEDURE H_OP_IEQ();
BEGIN
 b := Pop(); a := Pop(); IF a = b THEN Push(1) ELSE Push(0) END
END H_OP_IEQ;

PROCEDURE H_OP_AADD();
BEGIN
 b := Pop(); a := Pop(); Push(a + b)
END H_OP_AADD;

PROCEDURE H_OP_LOAD_AT();
BEGIN
 a := Pop(); Push(MemRead(a))
END H_OP_LOAD_AT;

PROCEDURE H_OP_STORE_AT();
BEGIN
 b := Pop(); a := Pop(); MemWrite(a, b)
END H_OP_STORE_AT;

PROCEDURE H_OP_LOAD_GLOBAL();
BEGIN
 lmod := SYSTEM.L2I(code[cofs+pc]); u := RD32(cofs+pc+1); pc := pc+5;
        g := map[cur, lmod]; Push(globals[gbase[g] + SYSTEM.L2I(u)])
END H_OP_LOAD_GLOBAL;

PROCEDURE H_OP_ISUB();
BEGIN
 b := Pop(); a := Pop(); Push(ToI32(a - b))
END H_OP_ISUB;

PROCEDURE H_OP_IMUL();
BEGIN
 b := Pop(); a := Pop(); Push(ToI32(a * b))
END H_OP_IMUL;

PROCEDURE H_OP_STORE_GLOBAL();
BEGIN
 lmod := SYSTEM.L2I(code[cofs+pc]); u := RD32(cofs+pc+1); pc := pc+5;
        g := map[cur, lmod]; globals[gbase[g] + SYSTEM.L2I(u)] := Pop()
END H_OP_STORE_GLOBAL;

PROCEDURE H_OP_ADDR_GLOBAL();
BEGIN
 lmod := SYSTEM.L2I(code[cofs+pc]); u := RD32(cofs+pc+1); pc := pc+5;
        Push(SYSTEM.LSH(1, 56) + SYSTEM.LSH(map[cur, lmod], 48) + u)
END H_OP_ADDR_GLOBAL;

PROCEDURE H_OP_CONST_R();
BEGIN
 u := RD64(cofs+pc); pc := pc+8; Push(u)
END H_OP_CONST_R;

PROCEDURE H_OP_CONST_S();
BEGIN
 u := RD32(cofs+pc); pc := pc+4; Push(strRefs[cur, SYSTEM.L2I(u)])
END H_OP_CONST_S;

PROCEDURE H_OP_CONST_L();
BEGIN
 u := RD64(cofs+pc); pc := pc+8; Push(u)
END H_OP_CONST_L;

PROCEDURE H_OP_TO_ADDR();
BEGIN
 a := Pop(); Push(SYSTEM.LSH(2, 56) + a)
END H_OP_TO_ADDR;

PROCEDURE H_OP_RET();
BEGIN
 hres := phasResult[fmod[fp-1], fproc[fp-1]];
        IF hres = 1 THEN rv := Pop() ELSE rv := 0 END;
        sp := fbase[fp-1]; e := fextra[fp-1]; cr := fcref[fp-1];
        IF cr # 0 THEN  (* closure: write captured frames back into the closure object *)
          n := SYSTEM.L2I(heap[cr+3]); off := 4; jb := fp-1-e;
          FOR i := 0 TO n-1 DO
            cf := jb + (n-1-i); nl := SYSTEM.L2I(heap[cr+off]);
            FOR k := 0 TO nl-1 DO heap[cr+off+1+k] := stack[fbase[cf]+k] END;
            off := off + 1 + nl
          END
        END;
        fp := fp - 1 - e;
        WHILE (htop > 0) & (hFp[htop-1] > fp) DO DEC(htop) END;  (* 16/12: drop TRY handlers of the leaving frame *)
        IF fp = 0 THEN running := FALSE
        ELSE IF hres = 1 THEN Push(rv) END
        END
END H_OP_RET;

PROCEDURE H_OP_NEW();
BEGIN
 lmod := SYSTEM.L2I(code[cofs+pc]); u := RD32(cofs+pc+1); pc := pc+5;
        g := map[cur, lmod];
        IF tkind[g, SYSTEM.L2I(u)] # TK_POINTER THEN msgbuf := "NEW on non-pointer type"; Fatal END;
        to := tto[g, SYSTEM.L2I(u)];
        IF to < 0 THEN msgbuf := "NEW on non-pointer type"; Fatal END;
        IF tkind[g, to] = TK_RECORD THEN
          tag := rtPtrTag[g, SYSTEM.L2I(u)]; n := rtPtrSize[g, SYSTEM.L2I(u)];
          IF tag = 0 THEN msgbuf := "NEW on non-record pointer"; Fatal END;
          slot := HeapAlloc(2 + n); heap[slot] := tag; heap[slot+1] := n; Push(slot)
        ELSIF tkind[g, to] = TK_ARRAY THEN
          IF ttotal[g, to] = 1073741823 THEN msgbuf := "NEW on open array pointer"; Fatal END;
          Push(AllocArray(g, to))
        ELSE msgbuf := "NEW on unsupported pointee"; Fatal END
END H_OP_NEW;

PROCEDURE H_OP_NEW_DYN();
BEGIN
 lmod := SYSTEM.L2I(code[cofs+pc]); u := RD32(cofs+pc+1); pc := pc+5;
        g := map[cur, lmod];
        IF tkind[g, SYSTEM.L2I(u)] # TK_POINTER THEN msgbuf := "NEW(p,n) on non-pointer type"; Fatal END;
        to := tto[g, SYSTEM.L2I(u)];
        IF (to < 0) OR (tkind[g, to] # TK_ARRAY) OR (ttotal[g, to] # 1073741823) THEN
          msgbuf := "NEW(p,n) requires a pointer to open array"; Fatal
        END;
        n := SYSTEM.L2I(Pop());
        IF n < 0 THEN msgbuf := "negative array length"; Fatal END;
        total := n * ElemCells(g, to);   (* header total = cell count *)
        slot := HeapAlloc(4 + total);     (* ndim=1: header [-1, n, cells] *)
        heap[slot] := -1; heap[slot+1] := n; heap[slot+2] := total; heap[slot+3] := 0;
        Push(slot)
END H_OP_NEW_DYN;

PROCEDURE H_OP_DISPOSE();
BEGIN
 lmod := SYSTEM.L2I(code[cofs+pc]); u := RD32(cofs+pc+1); pc := pc+5;
        g := map[cur, lmod]; a := Pop(); ref := SYSTEM.L2I(MemRead(a));
        IF ref # 0 THEN
          IF (tkind[g, SYSTEM.L2I(u)] = TK_POINTER) & (tto[g, SYSTEM.L2I(u)] >= 0) THEN
            to := tto[g, SYSTEM.L2I(u)];
            IF (tkind[g, to] = TK_ARRAY) & (ttotal[g, to] = 1073741823) THEN
              i := -SYSTEM.L2I(heap[ref]);          (* open array: ndim from object header *)
              n := i + 3 + SYSTEM.L2I(heap[ref+i+1])
            ELSE
              n := ObjSize(g, to)
            END;
            IF n <= 0 THEN msgbuf := "DISPOSE on unsupported pointee"; Fatal END;
            HeapFree(ref, n); MemWrite(a, 0)
          ELSE msgbuf := "DISPOSE on non-pointer type"; Fatal END
        END
END H_OP_DISPOSE;

PROCEDURE H_OP_PROCVAL();
BEGIN
 lmod := SYSTEM.L2I(RD32(cofs+pc)); pidx := SYSTEM.L2I(RD32(cofs+pc+4));
        steps := SYSTEM.L2I(RD32(cofs+pc+8)); pc := pc+12;
        g := map[cur, lmod];
        IF steps < 0 THEN  (* 0xFFFFFFFF sentinel: module-level proc -> plain value *)
          Push(TAG_PROC * SHIFT56 + g * SHIFT48 + pidx)
        ELSE  (* closure: snapshot the static-link chain from the defining frame down to root *)
          fi := fp-1; st := steps;
          WHILE st > 0 DO fi := fslink[fi]; DEC(st) END;
          IF fi < 0 THEN msgbuf := "bad static link (closure)"; Fatal END;
          n := 0; jb := fi; WHILE jb >= 0 DO INC(n); jb := fslink[jb] END;
          total := 4; jb := fi;
          WHILE jb >= 0 DO total := total + 1 + pnlocals[fmod[jb], fproc[jb]]; jb := fslink[jb] END;
          ref := HeapAlloc(total);
          heap[ref] := CLOSURE_TAG; heap[ref+1] := g; heap[ref+2] := pidx; heap[ref+3] := n;
          off := 4; jb := fi;
          WHILE jb >= 0 DO
            nl := pnlocals[fmod[jb], fproc[jb]];
            heap[ref+off] := nl; INC(off);
            FOR k := 0 TO nl-1 DO heap[ref+off] := stack[fbase[jb]+k]; INC(off) END;
            jb := fslink[jb]
          END;
          Push(ref)
        END
END H_OP_PROCVAL;

PROCEDURE H_OP_CALLP();
BEGIN

        u := Pop();
        IF u = 0 THEN RtError(2, "call of NIL procedure"); RETURN END;
        IF SYSTEM.L2I(SYSTEM.LSH(u, -56)) = TAG_PROC THEN
          g := SYSTEM.L2I(SYSTEM.BAND(SYSTEM.LSH(u, -48), 255));
          pidx := SYSTEM.L2I(SYSTEM.BAND(u, MASK32));
          fpc[fp-1] := pc;
          base := sp - pnparams[g, pidx];
          fi := fp-1;
          IF fp >= FRAMES THEN msgbuf := "frame overflow"; Fatal END;
          fmod[fp] := g; fproc[fp] := pidx; fpc[fp] := 0; fbase[fp] := base; fslink[fp] := fi;
          fextra[fp] := 0; fcref[fp] := 0; INC(fp);
          IF base + pnlocals[g, pidx] >= SYSTEM.L2I(stackCap) THEN GrowStack(base + pnlocals[g, pidx] + 1024) END;  (* 10/12 *)
          sp := base + pnlocals[g, pidx];
          pc := 0
        ELSE  (* closure: materialize captured frames, then push the callee frame *)
          ref := SYSTEM.L2I(SYSTEM.BAND(u, MASK56));
          IF (ref <= 0) OR (heap[ref] # CLOSURE_TAG) THEN msgbuf := "call of non-procedure value"; Fatal END;
          g := SYSTEM.L2I(heap[ref+1]); pidx := SYSTEM.L2I(heap[ref+2]); n := SYSTEM.L2I(heap[ref+3]);
          fpc[fp-1] := pc;
          base := sp - pnparams[g, pidx];
          capBase := base + pnlocals[g, pidx];
          off := 4; total := 0;
          FOR i := 0 TO n-1 DO scratch[i] := off; nl := SYSTEM.L2I(heap[ref+off]); off := off + 1 + nl; total := total + nl END;
          IF capBase + total >= stackCap THEN GrowStack(capBase + total + 1024) END;   (* 10/12: croissance dynamique *)
          bi := capBase;
          i := n-1;
          WHILE i >= 0 DO
            nl := SYSTEM.L2I(heap[ref+scratch[i]]);
            FOR k := 0 TO nl-1 DO stack[bi+k] := heap[ref+scratch[i]+1+k] END;
            bi := bi + nl; DEC(i)
          END;
          prev := -1;
          i := n-1;
          WHILE i >= 0 DO
            IF fp >= FRAMES THEN msgbuf := "frame overflow"; Fatal END;
            bas := capBase;
            FOR j := i+1 TO n-1 DO bas := bas + SYSTEM.L2I(heap[ref+scratch[j]]) END;
            fmod[fp] := 0; fproc[fp] := 0; fpc[fp] := 0; fbase[fp] := bas; fslink[fp] := prev;
            fextra[fp] := 0; fcref[fp] := 0;
            prev := fp; INC(fp); DEC(i)
          END;
          IF fp >= FRAMES THEN msgbuf := "frame overflow"; Fatal END;
          fmod[fp] := g; fproc[fp] := pidx; fpc[fp] := 0; fbase[fp] := base; fslink[fp] := prev;
          fextra[fp] := n; fcref[fp] := ref; INC(fp);
          sp := capBase + total;
          pc := 0
        END
END H_OP_CALLP;

PROCEDURE H_OP_ALLOC_ARRAY();
BEGIN
 lmod := SYSTEM.L2I(code[cofs+pc]); u := RD32(cofs+pc+1); pc := pc+5;
        g := map[cur, lmod]; Push(AllocArray(g, SYSTEM.L2I(u)))
END H_OP_ALLOC_ARRAY;

PROCEDURE H_OP_LEN();
BEGIN
 u := RD32(cofs+pc); pc := pc+4; a := Pop();
        IF a = 0 THEN RtError(2, "LEN of nil"); RETURN END;
        tg := heap[SYSTEM.L2I(a)];
        IF tg >= 0 THEN msgbuf := "LEN of non-array"; Fatal END;
        n := SYSTEM.L2I(-tg);
        IF (SYSTEM.L2I(u) < 0) OR (SYSTEM.L2I(u) >= n) THEN msgbuf := "bad LEN dimension"; Fatal END;
        Push(heap[SYSTEM.L2I(a) + 1 + SYSTEM.L2I(u)])
END H_OP_LEN;

PROCEDURE H_OP_ISTYPE_B();
BEGIN
 lmod := SYSTEM.L2I(code[cofs+pc]); u := RD32(cofs+pc+1); pc := pc+5;
        g := map[cur, lmod]; tag := rtTag[g, SYSTEM.L2I(u)];
        a := Pop(); ok := 0;
        IF a # 0 THEN
          t := heap[SYSTEM.L2I(a)];
          WHILE (t > 0) & (ok = 0) DO
            IF t = tag THEN ok := 1 ELSE t := vmTagBase[SYSTEM.L2I(t)] END
          END
        END;
        IF op = OP_CHECKTYPE THEN
          IF ok = 0 THEN RtError(7, "type guard failed"); RETURN END;
          Push(a)
        ELSE Push(ok)
        END
END H_OP_ISTYPE_B;
PROCEDURE H_OP_ISTYPE();
BEGIN op := OP_ISTYPE; H_OP_ISTYPE_B() END H_OP_ISTYPE;
PROCEDURE H_OP_CHECKTYPE();
BEGIN op := OP_CHECKTYPE; H_OP_ISTYPE_B() END H_OP_CHECKTYPE;

PROCEDURE H_OP_COPY();
BEGIN
 u := RD32(cofs+pc); pc := pc+4; b := Pop(); a := Pop();
        FOR i := 0 TO SYSTEM.L2I(u)-1 DO MemWrite(a + i, MemRead(b + i)) END
END H_OP_COPY;

PROCEDURE H_OP_COPY_STR();
BEGIN
 a := Pop(); b := Pop(); (* a = dstRef, b = srcRef *)
        IF (b = 0) OR (a = 0) THEN RtError(2, "COPY with nil array"); RETURN END;
        i := SYSTEM.L2I(-heap[SYSTEM.L2I(b)]); n := SYSTEM.L2I(-heap[SYSTEM.L2I(a)]);
        ld := SYSTEM.L2I(heap[SYSTEM.L2I(b) + i + 1]); off := SYSTEM.L2I(heap[SYSTEM.L2I(a) + n + 1]);
        IF ld < off THEN off := ld END;
        FOR i := 0 TO off-1 DO heap[SYSTEM.L2I(a) + n + 3 + i] := heap[SYSTEM.L2I(b) + SYSTEM.L2I(-heap[SYSTEM.L2I(b)]) + 3 + i] END
END H_OP_COPY_STR;

PROCEDURE H_OP_DUP();
BEGIN
 Push(stack[sp-1])
END H_OP_DUP;

PROCEDURE H_OP_DROP();
BEGIN
 u := Pop()
END H_OP_DROP;

PROCEDURE H_OP_SWAP();
BEGIN
 b := Pop(); a := Pop(); Push(b); Push(a)
END H_OP_SWAP;

PROCEDURE H_OP_SHL();
BEGIN
 b := Pop(); a := Pop(); Push(ToI32(SYSTEM.LSH(SYSTEM.BAND(a, MASK32), SYSTEM.BAND(b, 31))))
END H_OP_SHL;

PROCEDURE H_OP_SHR();
BEGIN
 b := Pop(); a := Pop(); Push(ToI32(SYSTEM.LSH(SYSTEM.BAND(a, MASK32), -SYSTEM.BAND(b, 31))))
END H_OP_SHR;

PROCEDURE H_OP_IDIV();
BEGIN
 b := Pop(); a := Pop();
        IF b = 0 THEN RtError(3, "division by zero"); RETURN END; Push(a DIV b)
END H_OP_IDIV;

PROCEDURE H_OP_IMOD();
BEGIN
 b := Pop(); a := Pop();
        IF b = 0 THEN RtError(3, "division by zero"); RETURN END; Push(a MOD b)
END H_OP_IMOD;

PROCEDURE H_OP_ILE();
BEGIN
 b := Pop(); a := Pop(); IF a <= b THEN Push(1) ELSE Push(0) END
END H_OP_ILE;

PROCEDURE H_OP_IGT();
BEGIN
 b := Pop(); a := Pop(); IF a > b THEN Push(1) ELSE Push(0) END
END H_OP_IGT;

PROCEDURE H_OP_IGE();
BEGIN
 b := Pop(); a := Pop(); IF a >= b THEN Push(1) ELSE Push(0) END
END H_OP_IGE;

PROCEDURE H_OP_JNZ();
BEGIN
 u := RD32(cofs+pc); pc := pc+4; IF Pop() # 0 THEN pc := SYSTEM.L2I(u) END
END H_OP_JNZ;

PROCEDURE H_OP_INEG();
BEGIN
 a := Pop(); Push(ToI32(-a))
END H_OP_INEG;

PROCEDURE H_OP_IABS();
BEGIN
 a := Pop(); IF a < 0 THEN Push(ToI32(-a)) ELSE Push(a) END
END H_OP_IABS;

PROCEDURE H_OP_IODD();
BEGIN
 a := Pop(); Push(SYSTEM.BAND(a, 1))
END H_OP_IODD;

PROCEDURE H_OP_FADD();
BEGIN
 b := Pop(); a := Pop(); Push(SYSTEM.REALBITS(SYSTEM.BITSREAL(a) + SYSTEM.BITSREAL(b)))
END H_OP_FADD;

PROCEDURE H_OP_FSUB();
BEGIN
 b := Pop(); a := Pop(); Push(SYSTEM.REALBITS(SYSTEM.BITSREAL(a) - SYSTEM.BITSREAL(b)))
END H_OP_FSUB;

PROCEDURE H_OP_FMUL();
BEGIN
 b := Pop(); a := Pop(); Push(SYSTEM.REALBITS(SYSTEM.BITSREAL(a) * SYSTEM.BITSREAL(b)))
END H_OP_FMUL;

PROCEDURE H_OP_FDIV();
BEGIN
 b := Pop(); a := Pop(); Push(SYSTEM.REALBITS(SYSTEM.BITSREAL(a) / SYSTEM.BITSREAL(b)))
END H_OP_FDIV;

PROCEDURE H_OP_FNEG();
BEGIN
 a := Pop(); Push(SYSTEM.REALBITS(-SYSTEM.BITSREAL(a)))
END H_OP_FNEG;

PROCEDURE H_OP_FABS();
BEGIN
 a := Pop(); x := SYSTEM.BITSREAL(a); IF x < 0.0 THEN Push(SYSTEM.REALBITS(-x)) ELSE Push(a) END
END H_OP_FABS;

PROCEDURE H_OP_FFLOOR();
BEGIN
 a := Pop(); Push(FLOOR(SYSTEM.BITSREAL(a)))
END H_OP_FFLOOR;

PROCEDURE H_OP_I2F();
BEGIN
 a := Pop(); Push(SYSTEM.REALBITS(SYSTEM.I2REAL(SYSTEM.L2I(a))))
END H_OP_I2F;

PROCEDURE H_OP_F2I();
BEGIN
 a := Pop(); Push(ENTIER(SYSTEM.BITSREAL(a)))
END H_OP_F2I;

PROCEDURE H_OP_FLT();
BEGIN
 b := Pop(); a := Pop(); x := SYSTEM.BITSREAL(a); y := SYSTEM.BITSREAL(b); IF x < y THEN Push(1) ELSE Push(0) END
END H_OP_FLT;

PROCEDURE H_OP_FLE();
BEGIN
 b := Pop(); a := Pop(); x := SYSTEM.BITSREAL(a); y := SYSTEM.BITSREAL(b); IF x <= y THEN Push(1) ELSE Push(0) END
END H_OP_FLE;

PROCEDURE H_OP_FGT();
BEGIN
 b := Pop(); a := Pop(); x := SYSTEM.BITSREAL(a); y := SYSTEM.BITSREAL(b); IF x > y THEN Push(1) ELSE Push(0) END
END H_OP_FGT;

PROCEDURE H_OP_FGE();
BEGIN
 b := Pop(); a := Pop(); x := SYSTEM.BITSREAL(a); y := SYSTEM.BITSREAL(b); IF x >= y THEN Push(1) ELSE Push(0) END
END H_OP_FGE;

PROCEDURE H_OP_FEQ();
BEGIN
 b := Pop(); a := Pop(); x := SYSTEM.BITSREAL(a); y := SYSTEM.BITSREAL(b); IF x = y THEN Push(1) ELSE Push(0) END
END H_OP_FEQ;

PROCEDURE H_OP_FNE();
BEGIN
 b := Pop(); a := Pop(); x := SYSTEM.BITSREAL(a); y := SYSTEM.BITSREAL(b); IF x # y THEN Push(1) ELSE Push(0) END
END H_OP_FNE;

PROCEDURE H_OP_EQ();
BEGIN
 b := Pop(); a := Pop(); IF a = b THEN Push(1) ELSE Push(0) END
END H_OP_EQ;

PROCEDURE H_OP_NE();
BEGIN
 b := Pop(); a := Pop(); IF a # b THEN Push(1) ELSE Push(0) END
END H_OP_NE;

PROCEDURE H_OP_AND();
BEGIN
 b := Pop(); a := Pop(); IF (a # 0) & (b # 0) THEN Push(1) ELSE Push(0) END
END H_OP_AND;

PROCEDURE H_OP_OR();
BEGIN
 b := Pop(); a := Pop(); IF (a # 0) OR (b # 0) THEN Push(1) ELSE Push(0) END
END H_OP_OR;

PROCEDURE H_OP_NOT();
BEGIN
 a := Pop(); IF a = 0 THEN Push(1) ELSE Push(0) END
END H_OP_NOT;

PROCEDURE H_OP_SET_UNION();
BEGIN
 b := Pop(); a := Pop(); Push(SYSTEM.BAND(SYSTEM.BOR(a, b), MASK32))
END H_OP_SET_UNION;

PROCEDURE H_OP_SET_DIFF();
BEGIN
 b := Pop(); a := Pop(); Push(SYSTEM.BAND(SYSTEM.BAND(a, SYSTEM.BNOT(b)), MASK32))
END H_OP_SET_DIFF;

PROCEDURE H_OP_SET_INTER();
BEGIN
 b := Pop(); a := Pop(); Push(SYSTEM.BAND(SYSTEM.BAND(a, b), MASK32))
END H_OP_SET_INTER;

PROCEDURE H_OP_SET_MEMBER();
BEGIN
 a := Pop(); b := Pop();
        IF (b < 0) OR (b > 31) THEN RtError(1, "set element out of range"); RETURN END;
        Push(SYSTEM.BAND(SYSTEM.LSH(a, -b), 1))
END H_OP_SET_MEMBER;

PROCEDURE H_OP_LADD();
BEGIN
 b := Pop(); a := Pop(); Push(a + b)
END H_OP_LADD;

PROCEDURE H_OP_LSUB();
BEGIN
 b := Pop(); a := Pop(); Push(a - b)
END H_OP_LSUB;

PROCEDURE H_OP_LMUL();
BEGIN
 b := Pop(); a := Pop(); Push(a * b)
END H_OP_LMUL;

PROCEDURE H_OP_LDIV();
BEGIN
 b := Pop(); a := Pop();
        IF b = 0 THEN RtError(3, "division by zero"); RETURN END; Push(a DIV b)
END H_OP_LDIV;

PROCEDURE H_OP_LMOD();
BEGIN
 b := Pop(); a := Pop();
        IF b = 0 THEN RtError(3, "division by zero"); RETURN END; Push(a MOD b)
END H_OP_LMOD;

PROCEDURE H_OP_LNEG();
BEGIN
 a := Pop(); Push(-a)
END H_OP_LNEG;

PROCEDURE H_OP_LABS();
BEGIN
 a := Pop(); IF a < 0 THEN Push(-a) ELSE Push(a) END
END H_OP_LABS;

PROCEDURE H_OP_LODD();
BEGIN
 a := Pop(); Push(SYSTEM.BAND(a, 1))
END H_OP_LODD;

PROCEDURE H_OP_LLT();
BEGIN
 b := Pop(); a := Pop(); IF a < b THEN Push(1) ELSE Push(0) END
END H_OP_LLT;

PROCEDURE H_OP_LLE();
BEGIN
 b := Pop(); a := Pop(); IF a <= b THEN Push(1) ELSE Push(0) END
END H_OP_LLE;

PROCEDURE H_OP_LGT();
BEGIN
 b := Pop(); a := Pop(); IF a > b THEN Push(1) ELSE Push(0) END
END H_OP_LGT;

PROCEDURE H_OP_LGE();
BEGIN
 b := Pop(); a := Pop(); IF a >= b THEN Push(1) ELSE Push(0) END
END H_OP_LGE;

PROCEDURE H_OP_LEQ();
BEGIN
 b := Pop(); a := Pop(); IF a = b THEN Push(1) ELSE Push(0) END
END H_OP_LEQ;

PROCEDURE H_OP_LNE();
BEGIN
 b := Pop(); a := Pop(); IF a # b THEN Push(1) ELSE Push(0) END
END H_OP_LNE;

PROCEDURE H_OP_L2I();
BEGIN
 a := Pop(); Push(ToI32(a))
END H_OP_L2I;

PROCEDURE H_OP_JUMPTABLE();
BEGIN
 u := RD32(cofs+pc); a := RD32(cofs+pc+4); b := RD32(cofs+pc+8); pc := pc+12;
        rv := Pop(); i := SYSTEM.L2I(rv - a);
        IF (i >= 0) & (i < SYSTEM.L2I(u)) THEN pc := SYSTEM.L2I(RD32(cofs + pc + 4*i))
        ELSE pc := SYSTEM.L2I(b) END
END H_OP_JUMPTABLE;

PROCEDURE H_OP_NOP();
BEGIN
 (* nothing *)
END H_OP_NOP;

PROCEDURE H_OP_IMIN();
BEGIN b := Pop(); a := Pop(); IF a < b THEN Push(a) ELSE Push(b) END
END H_OP_IMIN;
PROCEDURE H_OP_IMAX();
BEGIN b := Pop(); a := Pop(); IF a > b THEN Push(a) ELSE Push(b) END
END H_OP_IMAX;
PROCEDURE H_OP_LMIN();
BEGIN b := Pop(); a := Pop(); IF a < b THEN Push(a) ELSE Push(b) END
END H_OP_LMIN;
PROCEDURE H_OP_LMAX();
BEGIN b := Pop(); a := Pop(); IF a > b THEN Push(a) ELSE Push(b) END
END H_OP_LMAX;
PROCEDURE H_OP_FMIN();
BEGIN b := Pop(); a := Pop(); x := SYSTEM.BITSREAL(a); y := SYSTEM.BITSREAL(b);
  IF x < y THEN Push(SYSTEM.REALBITS(x)) ELSE Push(SYSTEM.REALBITS(y)) END
END H_OP_FMIN;
PROCEDURE H_OP_FMAX();
BEGIN b := Pop(); a := Pop(); x := SYSTEM.BITSREAL(a); y := SYSTEM.BITSREAL(b);
  IF x > y THEN Push(SYSTEM.REALBITS(x)) ELSE Push(SYSTEM.REALBITS(y)) END
END H_OP_FMAX;

(* ---------- fused (peephole) handlers ----------
   Layout in threaded code: [handler][original bytes i+1..i+len-1]; at handler entry pc points
   at the cell right after the handler = original byte i+1, so original byte i+k is read at
   cofs+pc+(k-1). Operand offsets below follow that rule. *)

PROCEDURE LocalSlot(u: LONGINT): INTEGER;
BEGIN
  ld := SYSTEM.L2I(SYSTEM.LSH(u, -16)); off := SYSTEM.L2I(SYSTEM.BAND(u, 65535));
  fi := fp-1; WHILE ld > 0 DO fi := fslink[fi]; DEC(ld) END;
  IF fi < 0 THEN msgbuf := "bad static link"; Fatal END;
  RETURN fbase[fi] + off
END LocalSlot;

PROCEDURE GSlot(m: INTEGER; o: LONGINT): INTEGER;
BEGIN g := map[cur, m]; RETURN gbase[g] + SYSTEM.L2I(o) END GSlot;

(* integer binary op with exactly the semantics of the plain H_OP_* handlers *)
PROCEDURE IntBin(bop: INTEGER; a, b: LONGINT): LONGINT;
BEGIN
  CASE bop OF
    OP_IADD: RETURN ToI32(a + b)
  | OP_ISUB: RETURN ToI32(a - b)
  | OP_IMUL: RETURN ToI32(a * b)
  | OP_IDIV: IF b = 0 THEN RtError(3, "division by zero"); RETURN 0 END; RETURN a DIV b
  | OP_IMOD: IF b = 0 THEN RtError(3, "division by zero"); RETURN 0 END; RETURN a MOD b
  | OP_ILT: IF a < b THEN RETURN 1 ELSE RETURN 0 END
  | OP_ILE: IF a <= b THEN RETURN 1 ELSE RETURN 0 END
  | OP_IGT: IF a > b THEN RETURN 1 ELSE RETURN 0 END
  | OP_IGE: IF a >= b THEN RETURN 1 ELSE RETURN 0 END
  | OP_IEQ: IF a = b THEN RETURN 1 ELSE RETURN 0 END
  | OP_INE: IF a # b THEN RETURN 1 ELSE RETURN 0 END
  ELSE msgbuf := "bad fused binop"; Fatal; RETURN 0
  END
END IntBin;

PROCEDURE H_F_LL_BIN();  (* LLOAD u1; LLOAD u2; BINOP — len 11 *)
BEGIN
  u := RD32(cofs+pc); a := RD32(cofs+pc+5); op := SYSTEM.L2I(code[cofs+pc+9]); pc := pc+10;
  rv := stack[LocalSlot(u)]; b := stack[LocalSlot(a)]; Push(IntBin(op, rv, b))
END H_F_LL_BIN;

PROCEDURE H_F_LC_BIN();  (* LLOAD u; CONST_I c; BINOP — len 11 *)
BEGIN
  u := RD32(cofs+pc); a := RD32(cofs+pc+5); op := SYSTEM.L2I(code[cofs+pc+9]); pc := pc+10;
  rv := stack[LocalSlot(u)]; Push(IntBin(op, rv, ToI32(a)))
END H_F_LC_BIN;

PROCEDURE H_F_STK_L_BIN();  (* ...; LLOAD u; BINOP — len 6 *)
BEGIN
  u := RD32(cofs+pc); op := SYSTEM.L2I(code[cofs+pc+4]); pc := pc+5;
  b := stack[LocalSlot(u)]; a := Pop(); Push(IntBin(op, a, b))
END H_F_STK_L_BIN;

PROCEDURE H_F_LL_BIN_ST();  (* LLOAD u1; LLOAD u2; BINOP; STORE_LOCAL u3 — len 16 *)
BEGIN
  u := RD32(cofs+pc); a := RD32(cofs+pc+5); op := SYSTEM.L2I(code[cofs+pc+9]); b := RD32(cofs+pc+11); pc := pc+15;
  rv := stack[LocalSlot(u)]; t := stack[LocalSlot(a)]; stack[LocalSlot(b)] := IntBin(op, rv, t)
END H_F_LL_BIN_ST;

PROCEDURE H_F_INC_L();  (* LLOAD u; CONST_I c; IADD; STORE_LOCAL u — len 16 *)
BEGIN
  u := RD32(cofs+pc); a := RD32(cofs+pc+5); pc := pc+15;
  slot := LocalSlot(u); stack[slot] := ToI32(stack[slot] + ToI32(a))
END H_F_INC_L;

PROCEDURE H_F_MOV_LL();  (* LLOAD u1; STORE_LOCAL u2 — len 10 *)
BEGIN
  u := RD32(cofs+pc); a := RD32(cofs+pc+5); pc := pc+9;
  stack[LocalSlot(a)] := stack[LocalSlot(u)]
END H_F_MOV_LL;

PROCEDURE H_F_GG_BIN();  (* GLOAD m1,o1; GLOAD m2,o2; BINOP — len 13 *)
VAR m1, m2: INTEGER; o1, o2: LONGINT;
BEGIN
  m1 := SYSTEM.L2I(code[cofs+pc]); o1 := RD32(cofs+pc+1);
  m2 := SYSTEM.L2I(code[cofs+pc+6]); o2 := RD32(cofs+pc+7);
  op := SYSTEM.L2I(code[cofs+pc+11]); pc := pc+12;
  rv := globals[GSlot(m1, o1)]; b := globals[GSlot(m2, o2)]; Push(IntBin(op, rv, b))
END H_F_GG_BIN;

PROCEDURE H_F_GC_BIN();  (* GLOAD m,o; CONST_I c; BINOP — len 12 *)
VAR m: INTEGER; o, c: LONGINT;
BEGIN
  m := SYSTEM.L2I(code[cofs+pc]); o := RD32(cofs+pc+1); c := RD32(cofs+pc+6);
  op := SYSTEM.L2I(code[cofs+pc+10]); pc := pc+11;
  rv := globals[GSlot(m, o)]; Push(IntBin(op, rv, ToI32(c)))
END H_F_GC_BIN;

PROCEDURE H_F_STK_G_BIN();  (* ...; GLOAD m,o; BINOP — len 7 *)
VAR m: INTEGER; o: LONGINT;
BEGIN
  m := SYSTEM.L2I(code[cofs+pc]); o := RD32(cofs+pc+1); op := SYSTEM.L2I(code[cofs+pc+5]); pc := pc+6;
  b := globals[GSlot(m, o)]; a := Pop(); Push(IntBin(op, a, b))
END H_F_STK_G_BIN;

PROCEDURE H_F_GG_BIN_GST();  (* GLOAD; GLOAD; BINOP; STORE_GLOBAL — len 19 *)
VAR m1, m2, m3: INTEGER; o1, o2, o3: LONGINT;
BEGIN
  m1 := SYSTEM.L2I(code[cofs+pc]); o1 := RD32(cofs+pc+1);
  m2 := SYSTEM.L2I(code[cofs+pc+6]); o2 := RD32(cofs+pc+7);
  op := SYSTEM.L2I(code[cofs+pc+11]);
  m3 := SYSTEM.L2I(code[cofs+pc+13]); o3 := RD32(cofs+pc+14); pc := pc+18;
  rv := globals[GSlot(m1, o1)]; b := globals[GSlot(m2, o2)]; globals[GSlot(m3, o3)] := IntBin(op, rv, b)
END H_F_GG_BIN_GST;

PROCEDURE H_F_INC_G();  (* GLOAD m,o; CONST_I c; IADD; STORE_GLOBAL m,o — len 18 *)
VAR m: INTEGER; o, c: LONGINT;
BEGIN
  m := SYSTEM.L2I(code[cofs+pc]); o := RD32(cofs+pc+1); c := RD32(cofs+pc+6); pc := pc+17;
  slot := GSlot(m, o); globals[slot] := ToI32(globals[slot] + ToI32(c))
END H_F_INC_G;

PROCEDURE H_F_MOV_GG();  (* GLOAD m1,o1; STORE_GLOBAL m2,o2 — len 12 *)
VAR m1, m2: INTEGER; o1, o2: LONGINT;
BEGIN
  m1 := SYSTEM.L2I(code[cofs+pc]); o1 := RD32(cofs+pc+1);
  m2 := SYSTEM.L2I(code[cofs+pc+6]); o2 := RD32(cofs+pc+7); pc := pc+11;
  globals[GSlot(m2, o2)] := globals[GSlot(m1, o1)]
END H_F_MOV_GG;



(* ---------- 10/12: handlers des nouvelles fusions (profilage) ----------
   Convention: à l'entrée du handler, cofs+pc pointe sur le 1er octet ORIGINAL
   (l'opcode de tête a été remplacé par le slot handler) ; le handler avance
   pc de fuseLen-1. *)

PROCEDURE H_F_ELEM_LD();  (* ELEM_ADDR; LOAD_AT — len 2 *)
BEGIN
  pc := pc+1;
  b := Pop(); a := Pop();
  IF a = 0 THEN RtError(2, "nil pointer dereference"); RETURN END;
  tg := heap[SYSTEM.L2I(a)];
  IF tg >= 0 THEN msgbuf := "indexing non-array"; Fatal END;
  n := SYSTEM.L2I(-tg); t := heap[SYSTEM.L2I(a) + n + 1];
  IF (b < 0) OR (b >= t) THEN RtError(1, "index out of range"); RETURN END;
  Push(MemRead(SYSTEM.LSH(2, 56) + a + n + 3 + b))
END H_F_ELEM_LD;

PROCEDURE H_F_ELEM_C_ST();  (* ELEM_ADDR; CONST_I c; STORE_AT — len 7 *)
BEGIN
  u := RD32(cofs+pc+1); pc := pc+6;
  b := Pop(); a := Pop();
  IF a = 0 THEN RtError(2, "nil pointer dereference"); RETURN END;
  tg := heap[SYSTEM.L2I(a)];
  IF tg >= 0 THEN msgbuf := "indexing non-array"; Fatal END;
  n := SYSTEM.L2I(-tg); t := heap[SYSTEM.L2I(a) + n + 1];
  IF (b < 0) OR (b >= t) THEN RtError(1, "index out of range"); RETURN END;
  MemWrite(SYSTEM.LSH(2, 56) + a + n + 3 + b, ToI32(u))
END H_F_ELEM_C_ST;

PROCEDURE H_F_ELEM_L_ST();  (* ELEM_ADDR; LOAD_LOCAL u; STORE_AT — len 7 *)
BEGIN
  u := RD32(cofs+pc+1); pc := pc+6;
  rv := stack[LocalSlot(u)];
  b := Pop(); a := Pop();
  IF a = 0 THEN RtError(2, "nil pointer dereference"); RETURN END;
  tg := heap[SYSTEM.L2I(a)];
  IF tg >= 0 THEN msgbuf := "indexing non-array"; Fatal END;
  n := SYSTEM.L2I(-tg); t := heap[SYSTEM.L2I(a) + n + 1];
  IF (b < 0) OR (b >= t) THEN RtError(1, "index out of range"); RETURN END;
  MemWrite(SYSTEM.LSH(2, 56) + a + n + 3 + b, rv)
END H_F_ELEM_L_ST;

PROCEDURE H_F_LD_TOA_CADD();  (* LOAD_AT; TO_ADDR; CONST_I c; AADD — len 8 : push adresse taguée du champ *)
BEGIN
  u := RD32(cofs+pc+2); pc := pc+7;
  a := MemRead(Pop());   (* LOAD_AT pas encore exécuté : dépiler l'adr taguée, lire la réf raw *)
  Push(SYSTEM.LSH(2, 56) + a + ToI32(u))
END H_F_LD_TOA_CADD;

PROCEDURE H_F_PTRF_G_ST();  (* LOAD_AT; TO_ADDR; CONST_I c; AADD; LOAD_GLOBAL m,o; STORE_AT — len 15 *)
VAR m: INTEGER; o: LONGINT;
BEGIN
  u := RD32(cofs+pc+2); m := SYSTEM.L2I(code[cofs+pc+8]); o := RD32(cofs+pc+9); pc := pc+14;
  a := MemRead(Pop());
  MemWrite(SYSTEM.LSH(2, 56) + a + ToI32(u), globals[GSlot(m, o)])
END H_F_PTRF_G_ST;

PROCEDURE H_F_PTRF_C_ST();  (* LOAD_AT; TO_ADDR; CONST_I c; AADD; CONST_I v; STORE_AT — len 14 *)
VAR v2: LONGINT;
BEGIN
  u := RD32(cofs+pc+2); v2 := RD32(cofs+pc+8); pc := pc+13;
  a := MemRead(Pop());
  MemWrite(SYSTEM.LSH(2, 56) + a + ToI32(u), ToI32(v2))
END H_F_PTRF_C_ST;

PROCEDURE H_F_TOA_ADD();  (* TO_ADDR; AADD — len 2 *)
BEGIN
  pc := pc+1;
  b := Pop(); a := Pop();
  Push(SYSTEM.LSH(2, 56) + a + b)
END H_F_TOA_ADD;

PROCEDURE H_F_TOA_ADD_LD();  (* TO_ADDR; AADD; LOAD_AT — len 3 *)
BEGIN
  pc := pc+2;
  b := Pop(); a := Pop();
  Push(MemRead(SYSTEM.LSH(2, 56) + a + b))
END H_F_TOA_ADD_LD;

PROCEDURE H_F_AG_C_ST();  (* ADDR_GLOBAL m,o; CONST_I c; STORE_AT — len 12 *)
VAR m: INTEGER; o: LONGINT;
BEGIN
  m := SYSTEM.L2I(code[cofs+pc]); o := RD32(cofs+pc+1); u := RD32(cofs+pc+6); pc := pc+11;
  MemWrite(SYSTEM.LSH(1, 56) + SYSTEM.LSH(map[cur, m], 48) + o, ToI32(u))
END H_F_AG_C_ST;

PROCEDURE H_F_AG_NEW_ST();  (* ADDR_GLOBAL m,o; NEW lmod,tidx; STORE_AT — len 13 *)
VAR m, lm, ti: INTEGER; o: LONGINT;
BEGIN
  m := SYSTEM.L2I(code[cofs+pc]); o := RD32(cofs+pc+1);
  lm := SYSTEM.L2I(code[cofs+pc+6]); ti := SYSTEM.L2I(RD32(cofs+pc+7)); pc := pc+12;
  g := map[cur, lm];
  IF tkind[g, ti] # TK_POINTER THEN msgbuf := "NEW on non-pointer type"; Fatal END;
  to := tto[g, ti];
  IF tkind[g, to] = TK_RECORD THEN
    tag := rtPtrTag[g, ti]; n := rtPtrSize[g, ti];
    IF tag = 0 THEN msgbuf := "NEW on non-record pointer"; Fatal END;
    slot := HeapAlloc(2 + n); heap[slot] := tag; heap[slot+1] := n;
    MemWrite(SYSTEM.LSH(1, 56) + SYSTEM.LSH(map[cur, m], 48) + o, slot)
  ELSIF tkind[g, to] = TK_ARRAY THEN
    IF ttotal[g, to] = 1073741823 THEN msgbuf := "NEW on open array pointer"; Fatal END;
    MemWrite(SYSTEM.LSH(1, 56) + SYSTEM.LSH(map[cur, m], 48) + o, AllocArray(g, to))
  ELSE msgbuf := "NEW on unsupported pointee"; Fatal
  END
END H_F_AG_NEW_ST;

PROCEDURE H_F_CI_BIN();  (* CONST_I c; binop — len 6 *)
BEGIN
  u := RD32(cofs+pc); op := SYSTEM.L2I(code[cofs+pc+4]); pc := pc+5;
  b := ToI32(u); a := Pop();
  Push(IntBin(op, a, b))
END H_F_CI_BIN;

PROCEDURE H_F_SWAP_CBIN();  (* SWAP; binop commutatif — len 2 *)
BEGIN
  op := SYSTEM.L2I(code[cofs+pc]); pc := pc+1;
  b := Pop(); a := Pop();
  Push(IntBin(op, a, b))
END H_F_SWAP_CBIN;

(* ---------- 16/12: exceptions (TRY/CATCH/FINALLY/RAISE) ---------- *)
PROCEDURE H_OP_TRY();
BEGIN
  hCatch[htop] := SYSTEM.L2I(RD32(cofs+pc));
  hFin[htop] := SYSTEM.L2I(RD32(cofs+pc+4));
  hSp[htop] := sp; hFp[htop] := fp; INC(htop); INC(pc, 8)
END H_OP_TRY;

PROCEDURE H_OP_POPH();
BEGIN
  IF htop > 0 THEN DEC(htop) END
END H_OP_POPH;

PROCEDURE H_OP_RAISE();
BEGIN
  RtRaise(Pop())
END H_OP_RAISE;

PROCEDURE H_OP_ENDFIN();
VAR pe: LONGINT;
BEGIN
  IF hasPending THEN pe := pendingExc; hasPending := FALSE; RtRaise(pe) END
END H_OP_ENDFIN;

PROCEDURE InitHandlers();
BEGIN
  handlers[OP_TRY] := H_OP_TRY;
  handlers[OP_POPH] := H_OP_POPH;
  handlers[OP_RAISE] := H_OP_RAISE;
  handlers[OP_ENDFIN] := H_OP_ENDFIN;
  handlers[OP_LOAD_LOCAL] := H_OP_LOAD_LOCAL;
  handlers[OP_CONST_I] := H_OP_CONST_I;
  handlers[OP_IADD] := H_OP_IADD;
  handlers[OP_JZ] := H_OP_JZ;
  handlers[OP_CALL] := H_OP_CALL;
  handlers[OP_STORE_LOCAL] := H_OP_STORE_LOCAL;
  handlers[OP_INE] := H_OP_INE;
  handlers[OP_ADDR_LOCAL] := H_OP_ADDR_LOCAL;
  handlers[OP_ILT] := H_OP_ILT;
  handlers[OP_JMP] := H_OP_JMP;
  handlers[OP_ELEM_ADDR] := H_OP_ELEM_ADDR;
  handlers[OP_IEQ] := H_OP_IEQ;
  handlers[OP_AADD] := H_OP_AADD;
  handlers[OP_LOAD_AT] := H_OP_LOAD_AT;
  handlers[OP_STORE_AT] := H_OP_STORE_AT;
  handlers[OP_LOAD_GLOBAL] := H_OP_LOAD_GLOBAL;
  handlers[OP_ISUB] := H_OP_ISUB;
  handlers[OP_IMUL] := H_OP_IMUL;
  handlers[OP_STORE_GLOBAL] := H_OP_STORE_GLOBAL;
  handlers[OP_ADDR_GLOBAL] := H_OP_ADDR_GLOBAL;
  handlers[OP_CONST_R] := H_OP_CONST_R;
  handlers[OP_CONST_S] := H_OP_CONST_S;
  handlers[OP_CONST_L] := H_OP_CONST_L;
  handlers[OP_TO_ADDR] := H_OP_TO_ADDR;
  handlers[OP_RET] := H_OP_RET;
  handlers[OP_NEW] := H_OP_NEW;
  handlers[OP_NEW_DYN] := H_OP_NEW_DYN;
  handlers[OP_DISPOSE] := H_OP_DISPOSE;
  handlers[OP_PROCVAL] := H_OP_PROCVAL;
  handlers[OP_CALLP] := H_OP_CALLP;
  handlers[OP_ALLOC_ARRAY] := H_OP_ALLOC_ARRAY;
  handlers[OP_LEN] := H_OP_LEN;
  handlers[OP_ISTYPE] := H_OP_ISTYPE;
  handlers[OP_CHECKTYPE] := H_OP_CHECKTYPE;
  handlers[OP_COPY] := H_OP_COPY;
  handlers[OP_COPY_STR] := H_OP_COPY_STR;
  handlers[OP_DUP] := H_OP_DUP;
  handlers[OP_DROP] := H_OP_DROP;
  handlers[OP_SWAP] := H_OP_SWAP;
  handlers[OP_SHL] := H_OP_SHL;
  handlers[OP_SHR] := H_OP_SHR;
  handlers[OP_IDIV] := H_OP_IDIV;
  handlers[OP_IMOD] := H_OP_IMOD;
  handlers[OP_ILE] := H_OP_ILE;
  handlers[OP_IGT] := H_OP_IGT;
  handlers[OP_IGE] := H_OP_IGE;
  handlers[OP_JNZ] := H_OP_JNZ;
  handlers[OP_INEG] := H_OP_INEG;
  handlers[OP_IABS] := H_OP_IABS;
  handlers[OP_IODD] := H_OP_IODD;
  handlers[OP_FADD] := H_OP_FADD;
  handlers[OP_FSUB] := H_OP_FSUB;
  handlers[OP_FMUL] := H_OP_FMUL;
  handlers[OP_FDIV] := H_OP_FDIV;
  handlers[OP_FNEG] := H_OP_FNEG;
  handlers[OP_FABS] := H_OP_FABS;
  handlers[OP_FFLOOR] := H_OP_FFLOOR;
  handlers[OP_I2F] := H_OP_I2F;
  handlers[OP_F2I] := H_OP_F2I;
  handlers[OP_FLT] := H_OP_FLT;
  handlers[OP_FLE] := H_OP_FLE;
  handlers[OP_FGT] := H_OP_FGT;
  handlers[OP_FGE] := H_OP_FGE;
  handlers[OP_FEQ] := H_OP_FEQ;
  handlers[OP_FNE] := H_OP_FNE;
  handlers[OP_EQ] := H_OP_EQ;
  handlers[OP_NE] := H_OP_NE;
  handlers[OP_AND] := H_OP_AND;
  handlers[OP_OR] := H_OP_OR;
  handlers[OP_NOT] := H_OP_NOT;
  handlers[OP_SET_UNION] := H_OP_SET_UNION;
  handlers[OP_SET_DIFF] := H_OP_SET_DIFF;
  handlers[OP_SET_INTER] := H_OP_SET_INTER;
  handlers[OP_SET_MEMBER] := H_OP_SET_MEMBER;
  handlers[OP_LADD] := H_OP_LADD;
  handlers[OP_LSUB] := H_OP_LSUB;
  handlers[OP_LMUL] := H_OP_LMUL;
  handlers[OP_LDIV] := H_OP_LDIV;
  handlers[OP_LMOD] := H_OP_LMOD;
  handlers[OP_LNEG] := H_OP_LNEG;
  handlers[OP_LABS] := H_OP_LABS;
  handlers[OP_LODD] := H_OP_LODD;
  handlers[OP_LLT] := H_OP_LLT;
  handlers[OP_LLE] := H_OP_LLE;
  handlers[OP_LGT] := H_OP_LGT;
  handlers[OP_LGE] := H_OP_LGE;
  handlers[OP_LEQ] := H_OP_LEQ;
  handlers[OP_LNE] := H_OP_LNE;
  handlers[OP_L2I] := H_OP_L2I;
  handlers[OP_JUMPTABLE] := H_OP_JUMPTABLE;
  handlers[OP_NOP] := H_OP_NOP;
  handlers[OP_IMIN] := H_OP_IMIN;
  handlers[OP_IMAX] := H_OP_IMAX;
  handlers[OP_LMIN] := H_OP_LMIN;
  handlers[OP_LMAX] := H_OP_LMAX;
  handlers[OP_FMIN] := H_OP_FMIN;
  handlers[OP_FMAX] := H_OP_FMAX;
  handlers[F_LL_BIN] := H_F_LL_BIN;
  handlers[F_LC_BIN] := H_F_LC_BIN;
  handlers[F_STK_L_BIN] := H_F_STK_L_BIN;
  handlers[F_LL_BIN_ST] := H_F_LL_BIN_ST;
  handlers[F_INC_L] := H_F_INC_L;
  handlers[F_MOV_LL] := H_F_MOV_LL;
  handlers[F_GG_BIN] := H_F_GG_BIN;
  handlers[F_GC_BIN] := H_F_GC_BIN;
  handlers[F_STK_G_BIN] := H_F_STK_G_BIN;
  handlers[F_GG_BIN_GST] := H_F_GG_BIN_GST;
  handlers[F_INC_G] := H_F_INC_G;
  handlers[F_MOV_GG] := H_F_MOV_GG;
  (* 10/12: nouvelles fusions *)
  handlers[F_ELEM_LD] := H_F_ELEM_LD;
  handlers[F_ELEM_C_ST] := H_F_ELEM_C_ST;
  handlers[F_ELEM_L_ST] := H_F_ELEM_L_ST;
  handlers[F_LD_TOA_CADD] := H_F_LD_TOA_CADD;
  handlers[F_PTRF_G_ST] := H_F_PTRF_G_ST;
  handlers[F_PTRF_C_ST] := H_F_PTRF_C_ST;
  handlers[F_TOA_ADD] := H_F_TOA_ADD;
  handlers[F_TOA_ADD_LD] := H_F_TOA_ADD_LD;
  handlers[F_AG_C_ST] := H_F_AG_C_ST;
  handlers[F_AG_NEW_ST] := H_F_AG_NEW_ST;
  handlers[F_CI_BIN] := H_F_CI_BIN;
  handlers[F_SWAP_CBIN] := H_F_SWAP_CBIN;
END InitHandlers;

(* ---------- the interpreter: threaded-code dispatch ----------
   Each guest instruction slot holds a handler procedure value (TAG_PROC cell);
   the loop fetches it and calls it indirectly: no opcode decode, no linear CASE. *)
PROCEDURE Run();
VAR h: Handler; oldfp, m: INTEGER;
BEGIN
  (* semantique Oberon : le body (proc 0) de CHAQUE module charge tourne au
     demarrage, dependances d'abord.  On empile une frame par module, le module
     principal (0) en bas : la pile depile d'abord les imports, le main en
     dernier ; quand il rend, fp = 0 et la VM s'arrete. *)
  fp := 0; sp := 0;
  FOR m := 0 TO nmods-1 DO
    fmod[fp] := m; fproc[fp] := 0; fpc[fp] := 0; fbase[fp] := sp; fslink[fp] := -1;
    fextra[fp] := 0; fcref[fp] := 0;
    IF sp + pnlocals[m, 0] >= SYSTEM.L2I(stackCap) THEN GrowStack(sp + pnlocals[m, 0] + 1024) END;  (* 10/12 *)
    INC(fp); sp := sp + pnlocals[m, 0]
  END;
  running := TRUE; oldfp := -1;
  WHILE running & (fp > 0) DO
    (* reload cur/cofs/pc from the frame only when the frame changed (call/ret) —
       CALL/CALLP save the return pc in fpc themselves; plain handlers leave the
       global pc current, so no per-instruction write-back is needed *)
    IF fp # oldfp THEN
      cur := fmod[fp-1]; cofs := pcofs[cur, fproc[fp-1]]; pc := fpc[fp-1]
    END;
    oldfp := fp;
    IF profOn THEN profCount[opid[cofs + pc]] := profCount[opid[cofs + pc]] + 1 END;   (* 10/12: profilage *)
    h := PROCV(code[cofs + pc]); INC(pc);
    h();
    IF raised THEN raised := FALSE; sp := raiseSp; oldfp := -1 END  (* 16/12: exception — etat deja restaure par RtRaise *)
  END
END;


(* ---------- main ---------- *)


(* ---------- 10/12: profilage par opcode (OBERON_PROFILE=1) ---------- *)
PROCEDURE OpName(op: INTEGER);
BEGIN
  CASE op OF
    0: Out.String("NOP") | 1: Out.String("CONST_I") | 2: Out.String("CONST_R") | 3: Out.String("CONST_S")
  | 4: Out.String("LOAD_LOCAL") | 5: Out.String("STORE_LOCAL") | 6: Out.String("ADDR_LOCAL")
  | 7: Out.String("LOAD_GLOBAL") | 8: Out.String("STORE_GLOBAL") | 9: Out.String("ADDR_GLOBAL")
  | 10: Out.String("LOAD_AT") | 11: Out.String("STORE_AT") | 12: Out.String("TO_ADDR")
  | 13: Out.String("IADD") | 14: Out.String("ISUB") | 15: Out.String("IMUL") | 16: Out.String("IDIV") | 17: Out.String("IMOD")
  | 18: Out.String("INEG") | 19: Out.String("IABS") | 20: Out.String("IODD")
  | 21: Out.String("FADD") | 22: Out.String("FSUB") | 23: Out.String("FMUL") | 24: Out.String("FDIV")
  | 25: Out.String("FNEG") | 26: Out.String("FABS") | 27: Out.String("FFLOOR")
  | 28: Out.String("I2F") | 29: Out.String("F2I")
  | 30: Out.String("ILT") | 31: Out.String("ILE") | 32: Out.String("IGT") | 33: Out.String("IGE")
  | 34: Out.String("IEQ") | 35: Out.String("INE")
  | 36: Out.String("FLT") | 37: Out.String("FLE") | 38: Out.String("FGT") | 39: Out.String("FGE")
  | 40: Out.String("FEQ") | 41: Out.String("FNE")
  | 42: Out.String("EQ") | 43: Out.String("NE") | 44: Out.String("AND") | 45: Out.String("OR") | 46: Out.String("NOT")
  | 47: Out.String("SET_UNION") | 48: Out.String("SET_DIFF") | 49: Out.String("SET_INTER") | 50: Out.String("SET_MEMBER")
  | 51: Out.String("JMP") | 52: Out.String("JZ") | 53: Out.String("JNZ") | 54: Out.String("CALL") | 55: Out.String("RET")
  | 56: Out.String("NEW") | 57: Out.String("ALLOC_ARRAY") | 58: Out.String("LEN") | 59: Out.String("ISTYPE") | 60: Out.String("CHECKTYPE")
  | 61: Out.String("ELEM_ADDR") | 62: Out.String("COPY") | 63: Out.String("COPY_STR")
  | 64: Out.String("DUP") | 65: Out.String("DROP") | 66: Out.String("SWAP") | 67: Out.String("SHL") | 68: Out.String("SHR") | 69: Out.String("AADD")
  | 70: Out.String("CONST_L")
  | 71: Out.String("LADD") | 72: Out.String("LSUB") | 73: Out.String("LMUL") | 74: Out.String("LDIV") | 75: Out.String("LMOD")
  | 76: Out.String("LNEG") | 77: Out.String("LABS") | 78: Out.String("LODD")
  | 79: Out.String("LLT") | 80: Out.String("LLE") | 81: Out.String("LGT") | 82: Out.String("LGE") | 83: Out.String("LEQ") | 84: Out.String("LNE") | 85: Out.String("L2I")
  | 86: Out.String("JUMPTABLE") | 87: Out.String("DISPOSE") | 88: Out.String("PROCVAL") | 89: Out.String("CALLP")
  | 90: Out.String("IMIN") | 91: Out.String("IMAX") | 92: Out.String("LMIN") | 93: Out.String("LMAX") | 94: Out.String("FMIN") | 95: Out.String("FMAX")
  | 96: Out.String("NEW_DYN")
  | 97: Out.String("TRY") | 98: Out.String("POPH") | 99: Out.String("RAISE") | 100: Out.String("ENDFIN")
  | 101: Out.String("FUSE LL+BIN+ST") | 102: Out.String("FUSE LL+BIN") | 103: Out.String("FUSE STK+L+BIN") | 104: Out.String("FUSE LL+BIN+ST")
  | 105: Out.String("FUSE INC_L") | 106: Out.String("FUSE MOV_LL") | 107: Out.String("FUSE GG+BIN") | 108: Out.String("FUSE GC+BIN")
  | 109: Out.String("FUSE STK+G+BIN") | 110: Out.String("FUSE GG+BIN+GST") | 111: Out.String("FUSE INC_G") | 112: Out.String("FUSE MOV_GG")
  | 113: Out.String("FUSE ELEM+LOAD") | 114: Out.String("FUSE ELEM+C+ST") | 115: Out.String("FUSE ELEM+L+ST")
  | 116: Out.String("FUSE LD+TOA+C+ADD") | 117: Out.String("FUSE TOA+ADD") | 118: Out.String("FUSE TOA+ADD+LD")
  | 119: Out.String("FUSE AG+C+ST") | 120: Out.String("FUSE AG+NEW+ST")
  | 121: Out.String("FUSE C+BIN") | 122: Out.String("FUSE SWAP+CBIN")
  | 123: Out.String("FUSE PTRF+G+ST") | 124: Out.String("FUSE PTRF+C+ST")
  ELSE Out.String("?")
  END
END OpName;

PROCEDURE DumpProfile();
VAR i, k, m: INTEGER; mv: LONGINT; done: BOOLEAN;
BEGIN
  Out.String("== PROFILE top handlers (OBERON_PROFILE=1) =="); Out.Ln;
  k := 0; done := FALSE;
  WHILE (k < 30) & ~done DO
    m := -1; mv := -1;
    i := 0; WHILE i < MAXHAND DO IF profCount[i] > mv THEN mv := profCount[i]; m := i END; INC(i) END;
    IF m < 0 THEN done := TRUE
    ELSE
      Out.String("op "); Out.Int(m, 3); Out.String(" count "); Out.Long(mv, 12); Out.String("  "); OpName(m); Out.Ln;
      profCount[m] := -1; INC(k)
    END
  END
END DumpProfile;

PROCEDURE Main();
VAR i, j, lastSep: INTEGER;
BEGIN
  hostArgc := SYSTEM.ARGC;
  IF hostArgc < 1 THEN Out.String("usage: vm <file.obc> [args...]"); Out.Ln; SYSTEM.EXIT(2) END;
  SYSTEM.ARGV(0, path);
  (* split dir / basename-without-extension *)
  i := 0; lastSep := -1;
  WHILE path[i] # 0X DO
    IF (path[i] = CHR(47)) OR (path[i] = CHR(92)) THEN lastSep := i END; (* '/' or '\' *)
    INC(i)
  END;
  IF lastSep >= 0 THEN
    FOR j := 0 TO lastSep-1 DO dir[j] := path[j] END;
    dir[lastSep] := 0X
  ELSE
    dir[0] := CHR(46); dir[1] := 0X (* "." *)
  END;
  i := lastSep + 1; j := 0;
  WHILE (path[i] # 0X) & (path[i] # CHR(46)) DO name[j] := path[i]; INC(i); INC(j) END;
  name[j] := 0X;
  nmods := 0; heapUsed := 0; freeHead := 0; codeUsed := 0; globalsUsed := 0; tagCounter := 0; gcNext := 0; tqN := 1; tqE := 0;
  fp := 0; sp := 0; running := FALSE; haltCode := 0;
  InitHandlers();
  heap := NIL; heapCap := HeapFloor();   (* 02/12: tas extensible, floor from props/env *)
  NEW(heap, heapCap); NEW(blk, heapCap); NEW(gcmark, heapCap); NEW(gcw, heapCap);
  heapUsed := 1; heap[0] := 0;           (* cell 0 reserved: ref 0 = NIL *)
  stack := NIL; stackCap := StackFloor();  (* 10/12: pile des valeurs extensible, floor from props/env *)
  NEW(stack, stackCap);
  profOn := SYSTEM.GETENV("OBERON_PROFILE", envb);   (* 10/12: profilage par opcode *)
  IF profOn THEN
    NEW(opid, CODESIZE);
    i := 0; WHILE i < MAXHAND DO profCount[i] := 0; INC(i) END
  ELSE
    opid := NIL
  END;
  LoadMod(name, dir);

  Run();
  IF profOn THEN DumpProfile END;
  SYSTEM.EXIT(haltCode)
END;

BEGIN Main()
END VM.
