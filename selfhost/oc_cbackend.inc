(* ================= C backend (port of bootstrap/src/ob2c.c) =================
   In C mode (-c), OC still builds the bytecode (it is the IR), writes the .obc
   as usual, then unrolls the bytecode to straight-line C (one function per proc,
   goto for jumps, procTab for calls) — same output shape as ob2c. *)

CONST MAXCM = 128; CMAXIMP = 32; CODEBUF = 131072;

TYPE CodeRef = POINTER TO ARRAY CODEBUF OF CHAR;
     IntArr  = POINTER TO ARRAY CODEBUF OF INTEGER;
     CMod = RECORD
       name: StrRef; path: ARRAY 600 OF CHAR;
       nimp: INTEGER; imp: ARRAY CMAXIMP OF StrRef;
       nprocs: INTEGER
     END;

VAR cMods: ARRAY MAXCM OF CMod; nCMod: INTEGER;
    cOut: Files.File; cBuf: CodeRef; cIsT: IntArr;
    cMode, cEmbed: BOOLEAN; obcPath: ARRAY 600 OF CHAR;

PROCEDURE CS(s: ARRAY OF CHAR); (* write one line of C *)
BEGIN Files.Write(cOut, s, StrLenA(s)); Files.WriteByte(cOut, 10)
END CS;

PROCEDURE CI(v: LONGINT); (* write decimal integer *)
VAR b: ARRAY 24 OF CHAR; i, j, k: INTEGER; neg: BOOLEAN;
BEGIN
  neg := v < 0; IF neg THEN v := -v END;
  i := 0;
  REPEAT b[i] := CHR(ORD('0') + SYSTEM.L2I(v MOD 10)); v := v DIV 10; INC(i) UNTIL v = 0;
  IF neg THEN b[i] := '-'; INC(i) END;
  k := 0;
  WHILE k < i DO j := i - 1 - k; Files.WriteByte(cOut, ORD(b[j])); INC(k) END
END CI;

PROCEDURE CH(v: LONGINT); (* write 16 uppercase hex digits *)
VAR i, j, d: INTEGER; p: LONGINT;
BEGIN
  i := 15;
  WHILE i >= 0 DO
    p := 1; j := 0; WHILE j < i DO p := p * 16; INC(j) END;
    d := SYSTEM.L2I((v DIV p) MOD 16);
    IF d < 10 THEN Files.WriteByte(cOut, 48 + d) ELSE Files.WriteByte(cOut, 55 + d) END;
    DEC(i)
  END
END CH;

PROCEDURE Hex2(b: INTEGER);
VAR d: INTEGER;
BEGIN
  d := b DIV 16; IF d < 10 THEN Files.WriteByte(cOut, 48 + d) ELSE Files.WriteByte(cOut, 55 + d) END;
  d := b MOD 16; IF d < 10 THEN Files.WriteByte(cOut, 48 + d) ELSE Files.WriteByte(cOut, 55 + d) END
END Hex2;

PROCEDURE Rd32(VAR pc: INTEGER): LONGINT;
VAR v: LONGINT; i: INTEGER;
BEGIN
  v := 0; i := 0;
  WHILE i < 4 DO
    v := v + SYSTEM.LSH(SYSTEM.BAND(ORD(cBuf[pc]), 255), 8 * i); INC(pc); INC(i)
  END;
  RETURN v
END Rd32;

PROCEDURE Rd64(VAR pc: INTEGER): LONGINT;
VAR v: LONGINT; i: INTEGER;
BEGIN
  v := 0; i := 0;
  WHILE i < 8 DO
    v := v + SYSTEM.LSH(SYSTEM.BAND(ORD(cBuf[pc]), 255), 8 * i); INC(pc); INC(i)
  END;
  RETURN v
END Rd64;

PROCEDURE OpLen(op: INTEGER): INTEGER;
BEGIN
  IF (op = OP_CONST_I) OR (op = OP_CONST_S) OR (op = OP_LOAD_LOCAL) OR (op = OP_STORE_LOCAL) OR
     (op = OP_ADDR_LOCAL) OR (op = OP_LEN) OR (op = OP_COPY) OR (op = OP_JMP) OR (op = OP_JZ) OR
     (op = OP_JNZ) THEN RETURN 4 END;
  IF (op = OP_CONST_R) OR (op = OP_CONST_L) THEN RETURN 8 END;
  IF (op = OP_LOAD_GLOBAL) OR (op = OP_STORE_GLOBAL) OR (op = OP_ADDR_GLOBAL) OR (op = OP_NEW) OR
     (op = OP_ALLOC_ARRAY) OR (op = OP_ISTYPE) OR (op = OP_CHECKTYPE) OR (op = OP_DISPOSE) THEN
    RETURN 5
  END;
  IF (op = OP_CALL) OR (op = OP_PROCVAL) THEN RETURN 12 END;
  RETURN 0
END OpLen;

PROCEDURE SkipType(f: Files.File);
VAR k, nd, nf, np, j: INTEGER;
BEGIN
  k := R8(f); dummyR := RStr(f); R8(f); (* kind, name, exported *)
  IF k = TK_ARRAY THEN
    nd := SYSTEM.L2I(RU32(f));
    IF nd >= 0 THEN j := 0; WHILE j < nd DO RU32(f); INC(j) END END;
    RU32(f) (* elem *)
  ELSIF k = TK_RECORD THEN
    RU32(f); RU32(f); (* payload, base *)
    nf := SYSTEM.L2I(RU32(f)); j := 0;
    WHILE j < nf DO dummyR := RStr(f); RU32(f); RU32(f); INC(j) END
  ELSIF k = TK_POINTER THEN
    RU32(f)
  ELSIF k = TK_PROC THEN
    np := SYSTEM.L2I(RU32(f)); j := 0;
    WHILE j < np DO RU32(f); R8(f); INC(j) END;
    RU32(f) (* result *)
  END
END SkipType;

(* skip globalSize/globals/types; returns nprocs *)
PROCEDURE SkipGlobalsTypes(f: Files.File): INTEGER;
VAR ng, nt, i: INTEGER;
BEGIN
  RU32(f); (* globalSize *)
  ng := SYSTEM.L2I(RU32(f)); i := 0;
  WHILE i < ng DO dummyR := RStr(f); RU32(f); RU32(f); R8(f); INC(i) END;
  nt := SYSTEM.L2I(RU32(f)); i := 0;
  WHILE i < nt DO SkipType(f); INC(i) END;
  RETURN SYSTEM.L2I(RU32(f))
END SkipGlobalsTypes;

PROCEDURE ScanCHeader(path: ARRAY OF CHAR; VAR cm: CMod);
VAR f: Files.File; magic: ARRAY 4 OF CHAR; ni, i: INTEGER;
BEGIN
  f := Files.Open(path);
  IF f = NIL THEN ErrN("cannot open", path) END;
  Files.Read(f, magic, 4);
  IF ~NameEqS(magic, "OBC7") THEN ErrN("bad .obc magic", path) END;
  RU32(f); (* version *)
  dummyR := RStr(f); (* module name *)
  ni := SYSTEM.L2I(RU32(f));
  IF ni > CMAXIMP THEN Err("too many imports") END;
  cm.nimp := ni;
  i := 0;
  WHILE i < ni DO
    dummyR := RStr(f);
    NEW(cm.imp[i]); CopyStr(dummyR^, cm.imp[i]^);
    INC(i)
  END;
  cm.nprocs := SkipGlobalsTypes(f);
  CopyStr(path, cm.path);
  Files.Close(f)
END ScanCHeader;

PROCEDURE WalkC(nm: ARRAY OF CHAR);
VAR path: ARRAY 600 OF CHAR; i, idx: INTEGER; ok: BOOLEAN;
BEGIN
  i := 0;
  WHILE i < nCMod DO
    IF NameEqS(cMods[i].name^, nm) THEN RETURN END;
    INC(i)
  END;
  ok := FindObc(nm, path);
  IF ~ok THEN ErrN("OC(C): cannot find module", nm) END;
  IF nCMod >= MAXCM THEN Err("too many modules for C backend") END;
  idx := nCMod; INC(nCMod);
  ScanCHeader(path, cMods[idx]);
  NEW(dummyR); CopyStr(nm, dummyR^); cMods[idx].name := dummyR;
  i := 0;
  WHILE i < cMods[idx].nimp DO WalkC(cMods[idx].imp[i]^); INC(i) END
END WalkC;

PROCEDURE EmitEmbed(mainObc: ARRAY OF CHAR);
VAR f: Files.File; len, i, k, j, n: INTEGER;
BEGIN
  f := Files.Open(mainObc);
  IF f = NIL THEN ErrN("cannot open", mainObc) END;
  len := SYSTEM.L2I(Files.Length(f));
  CS("/* embedded main module .obc (ob2c-style --embed) */");
  CS("static const unsigned char obc_embed[] = {");
  i := 0;
  WHILE i < len DO
    k := 4096; IF len - i < 4096 THEN k := len - i END;
    Files.Read(f, scratch, k);
    j := 0;
    WHILE j < k DO
      n := i + j;
      IF n MOD 16 = 0 THEN Files.WriteByte(cOut, 10); Files.WriteByte(cOut, 32); Files.WriteByte(cOut, 32) END;
      Files.Write(cOut, "0x", 2);
      Hex2(ORD(scratch[j]));
      Files.WriteByte(cOut, ORD(','));
      IF (n MOD 16 = 15) OR (n = len - 1) THEN Files.WriteByte(cOut, 10) ELSE Files.WriteByte(cOut, 32) END;
      INC(j)
    END;
    i := i + k
  END;
  CS("};");
  Files.Close(f)
END EmitEmbed;
