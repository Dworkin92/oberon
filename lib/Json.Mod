MODULE Json;
(* 16/12: JSON minimal en pur Oberon — parseur recursif descendant + serialiseur.
   Valeur = Value* (pointeur). Chaines = Strings.StrRef (copies heap). Nombres = REAL.
   Tableaux = Lists.List de Value ; objets = keys (StrRef) + vals (Value) en Lists.List. *)

IMPORT Lists, Strings, SYSTEM;

CONST JNULL = 0; JBOOL = 1; JNUM = 2; JSTR = 3; JARR = 4; JOBJ = 5;

TYPE Value* = POINTER TO VDesc;
     VDesc = RECORD
       kind: INTEGER;
       b: BOOLEAN;         (* JBOOL *)
       r: REAL;            (* JNUM *)
       s: Strings.StrRef;  (* JSTR *)
       arr: Lists.List;    (* JARR: elements Value *)
       keys: Lists.List;   (* JOBJ: cles StrRef *)
       vals: Lists.List    (* JOBJ: valeurs Value *)
     END;

VAR src: ARRAY 4096 OF CHAR; slen, pos: INTEGER; err: BOOLEAN;
VAR obuf: ARRAY 8192 OF CHAR; opos: INTEGER;

PROCEDURE ParseValue(): Value; FORWARD;
PROCEDURE WriteValue(v: Value); FORWARD;

PROCEDURE SkipWs;
BEGIN
  WHILE (pos < slen) & ((src[pos] = ' ') OR (src[pos] = 9X) OR (src[pos] = 0DX) OR (src[pos] = 0AX)) DO INC(pos) END
END SkipWs;

PROCEDURE Peek(): CHAR;
BEGIN
  IF pos < slen THEN RETURN src[pos] END;
  RETURN 0X
END Peek;

PROCEDURE Expect(c: CHAR): BOOLEAN;
BEGIN
  IF Peek() = c THEN INC(pos); RETURN TRUE END;
  err := TRUE; RETURN FALSE
END Expect;

PROCEDURE MatchKw(kw: ARRAY OF CHAR): BOOLEAN;
VAR i: INTEGER;
BEGIN
  i := 0;
  WHILE (kw[i] # 0X) & (pos + i < slen) & (src[pos + i] = kw[i]) DO INC(i) END;
  IF kw[i] = 0X THEN pos := pos + i; RETURN TRUE END;
  RETURN FALSE
END MatchKw;

PROCEDURE HexVal(c: CHAR): INTEGER;
BEGIN
  IF (c >= '0') & (c <= '9') THEN RETURN ORD(c) - 48 END;
  IF (c >= 'a') & (c <= 'f') THEN RETURN ORD(c) - 87 END;
  IF (c >= 'A') & (c <= 'F') THEN RETURN ORD(c) - 55 END;
  err := TRUE; RETURN 0
END HexVal;

(* lit une chaine JSON entre guillemets -> copie heap (StrRef) ; NIL si erreur *)
PROCEDURE ParseString(): Strings.StrRef;
VAR p: Strings.StrRef; n, i, hv: INTEGER; c: CHAR; buf: ARRAY 1024 OF CHAR;
BEGIN
  IF ~Expect(22X) THEN RETURN NIL END;
  n := 0;
  WHILE (pos < slen) & (src[pos] # 22X) & ~err DO
    c := src[pos]; INC(pos);
    IF c = 5CX THEN (* backslash *)
      IF pos >= slen THEN err := TRUE
      ELSE
        c := src[pos]; INC(pos);
        CASE c OF
          22X: c := 22X
        | 5CX: c := 5CX
        | 2FX: c := 2FX
        | 'b': c := 8X
        | 'f': c := 12X
        | 'n': c := 0AX
        | 'r': c := 0DX
        | 't': c := 9X
        | 'u':
            IF (pos + 3 < slen) THEN
              hv := HexVal(src[pos]) * 4096 + HexVal(src[pos+1]) * 256 + HexVal(src[pos+2]) * 16 + HexVal(src[pos+3]);
              pos := pos + 4;
              IF hv < 256 THEN c := CHR(hv) ELSE c := '?' END
            ELSE err := TRUE; c := 0X END
        ELSE err := TRUE; c := 0X
        END
      END
    END;
    IF ~err & (n < 1023) THEN buf[n] := c; INC(n) END
  END;
  IF ~Expect(22X) THEN RETURN NIL END;
  NEW(p, n + 1);
  i := 0; WHILE i < n DO p^[i] := buf[i]; INC(i) END;
  p^[n] := 0X;
  RETURN p
END ParseString;

PROCEDURE ParseNumber(): REAL;
VAR st, i: INTEGER; buf: ARRAY 64 OF CHAR; ok: BOOLEAN; r: REAL;
BEGIN
  st := pos;
  IF Peek() = '-' THEN INC(pos) END;
  WHILE (pos < slen) & (((src[pos] >= '0') & (src[pos] <= '9')) OR (src[pos] = '.') OR
        (src[pos] = 'e') OR (src[pos] = 'E') OR (src[pos] = '+') OR (src[pos] = '-')) DO INC(pos) END;
  IF pos = st THEN err := TRUE; RETURN 0.0 END;
  i := 0;
  WHILE (st < pos) & (i < 63) DO buf[i] := src[st]; INC(st); INC(i) END;
  buf[i] := 0X;
  ok := Strings.StrToReal(buf, r);
  IF ~ok THEN err := TRUE; r := 0.0 END;
  RETURN r
END ParseNumber;

PROCEDURE ParseValue(): Value;
VAR v, val: Value; key: Strings.StrRef; c: CHAR;
BEGIN
  SkipWs;
  IF err THEN RETURN NIL END;
  c := Peek();
  IF c = 22X THEN
    NEW(v); v.kind := JSTR; v.s := ParseString(); RETURN v
  ELSIF c = '{' THEN
    INC(pos);
    NEW(v); v.kind := JOBJ; v.keys := Lists.New(); v.vals := Lists.New();
    SkipWs;
    IF Peek() = '}' THEN INC(pos); RETURN v END;
    WHILE ~err DO
      SkipWs;
      key := ParseString();
      IF key = NIL THEN RETURN NIL END;
      SkipWs;
      IF ~Expect(':') THEN RETURN NIL END;
      val := ParseValue();
      IF val = NIL THEN RETURN NIL END;
      Lists.Append(v.keys, key);
      Lists.Append(v.vals, val);
      SkipWs;
      IF Peek() = ',' THEN INC(pos)
      ELSIF Peek() = '}' THEN INC(pos); RETURN v
      ELSE err := TRUE; RETURN NIL
      END
    END;
    RETURN NIL
  ELSIF c = '[' THEN
    INC(pos);
    NEW(v); v.kind := JARR; v.arr := Lists.New();
    SkipWs;
    IF Peek() = ']' THEN INC(pos); RETURN v END;
    WHILE ~err DO
      val := ParseValue();
      IF val = NIL THEN RETURN NIL END;
      Lists.Append(v.arr, val);
      SkipWs;
      IF Peek() = ',' THEN INC(pos)
      ELSIF Peek() = ']' THEN INC(pos); RETURN v
      ELSE err := TRUE; RETURN NIL
      END
    END;
    RETURN NIL
  ELSIF (c = '-') OR ((c >= '0') & (c <= '9')) THEN
    NEW(v); v.kind := JNUM; v.r := ParseNumber(); RETURN v
  ELSIF MatchKw("true") THEN
    NEW(v); v.kind := JBOOL; v.b := TRUE; RETURN v
  ELSIF MatchKw("false") THEN
    NEW(v); v.kind := JBOOL; v.b := FALSE; RETURN v
  ELSIF MatchKw("null") THEN
    NEW(v); v.kind := JNULL; RETURN v
  ELSE
    err := TRUE; RETURN NIL
  END
END ParseValue;

(* parse un document JSON complet ; NIL si invalide *)
PROCEDURE Parse*(text: ARRAY OF CHAR): Value;
VAR v: Value; i: INTEGER;
BEGIN
  i := 0;
  WHILE (i < 4095) & (text[i] # 0X) DO src[i] := text[i]; INC(i) END;
  src[i] := 0X;
  slen := i; pos := 0; err := FALSE;
  v := ParseValue();
  SkipWs;
  IF err OR (pos # slen) THEN RETURN NIL END;
  RETURN v
END Parse;

PROCEDURE Kind*(v: Value): INTEGER;
BEGIN
  IF v = NIL THEN RETURN -1 END;
  RETURN v.kind
END Kind;

(* acces objet: cle -> valeur (NIL si absent) *)
PROCEDURE Get*(v: Value; key: ARRAY OF CHAR): Value;
VAR i: INTEGER; kv: ANY; kp: Strings.StrRef;
BEGIN
  IF (v = NIL) OR (v.kind # JOBJ) THEN RETURN NIL END;
  i := 0;
  WHILE i < Lists.Length(v.keys) DO
    Lists.Get(v.keys, i, kv);
    kp := SYSTEM.VAL(Strings.StrRef, kv);
    IF Strings.Equal(kp^, key) THEN
      Lists.Get(v.vals, i, kv);
      RETURN SYSTEM.VAL(Value, kv)
    END;
    INC(i)
  END;
  RETURN NIL
END Get;

(* acces tableau: index -> valeur (NIL si hors bornes) *)
PROCEDURE Index*(v: Value; i: INTEGER): Value;
VAR vv: ANY;
BEGIN
  IF (v = NIL) OR (v.kind # JARR) THEN RETURN NIL END;
  IF Lists.Get(v.arr, i, vv) THEN RETURN SYSTEM.VAL(Value, vv) END;
  RETURN NIL
END Index;

PROCEDURE Count*(v: Value): INTEGER;
BEGIN
  IF v = NIL THEN RETURN 0 END;
  IF v.kind = JARR THEN RETURN Lists.Length(v.arr) END;
  IF v.kind = JOBJ THEN RETURN Lists.Length(v.vals) END;
  RETURN 0
END Count;

(* ---------- serialiseur ---------- *)

PROCEDURE AppCh(c: CHAR);
BEGIN
  IF opos < 8191 THEN obuf[opos] := c; INC(opos) END
END AppCh;

PROCEDURE AppStr(s: ARRAY OF CHAR);
VAR i: INTEGER;
BEGIN
  i := 0;
  WHILE (s[i] # 0X) & (opos < 8191) DO obuf[opos] := s[i]; INC(opos); INC(i) END
END AppStr;

PROCEDURE AppEsc(p: Strings.StrRef);
VAR i: INTEGER; c: CHAR;
BEGIN
  AppCh(22X);
  IF p # NIL THEN
    i := 0;
    WHILE p^[i] # 0X DO
      c := p^[i];
      CASE c OF
        22X: AppCh(5CX); AppCh(22X)
      | 5CX: AppCh(5CX); AppCh(5CX)
      | 0AX: AppCh(5CX); AppCh('n')
      | 0DX: AppCh(5CX); AppCh('r')
      | 9X: AppCh(5CX); AppCh('t')
      ELSE AppCh(c)
      END;
      INC(i)
    END
  END;
  AppCh(22X)
END AppEsc;

PROCEDURE AppReal(x: REAL);
VAR neg: BOOLEAN; ip, d, i: INTEGER; fr: REAL; tmp: ARRAY 24 OF CHAR;
BEGIN
  neg := x < 0.0;
  IF neg THEN x := -x END;
  ip := ENTIER(x);
  fr := x - ip;
  IF neg THEN AppCh('-') END;
  Strings.IntToStr(ip, tmp);
  AppStr(tmp);
  IF fr > 0.0 THEN
    AppCh('.');
    i := 0;
    WHILE (i < 6) & (fr > 0.0) DO
      fr := fr * 10.0;
      d := ENTIER(fr);
      AppCh(CHR(d + 48));
      fr := fr - d;
      INC(i)
    END
  END
END AppReal;

PROCEDURE WriteValue(v: Value);
VAR i: INTEGER; kv, vv: ANY; kp: Strings.StrRef;
BEGIN
  IF v = NIL THEN AppStr("null"); RETURN END;
  CASE v.kind OF
    JNULL: AppStr("null")
  | JBOOL: IF v.b THEN AppStr("true") ELSE AppStr("false") END
  | JNUM: AppReal(v.r)
  | JSTR: AppEsc(v.s)
  | JARR:
      AppCh('[');
      i := 0;
      WHILE i < Lists.Length(v.arr) DO
        IF i > 0 THEN AppCh(',') END;
        Lists.Get(v.arr, i, vv);
        WriteValue(SYSTEM.VAL(Value, vv));
        INC(i)
      END;
      AppCh(']')
  | JOBJ:
      AppCh('{');
      i := 0;
      WHILE i < Lists.Length(v.keys) DO
        IF i > 0 THEN AppCh(',') END;
        Lists.Get(v.keys, i, kv);
        kp := SYSTEM.VAL(Strings.StrRef, kv);
        AppEsc(kp);
        AppCh(':');
        Lists.Get(v.vals, i, vv);
        WriteValue(SYSTEM.VAL(Value, vv));
        INC(i)
      END;
      AppCh('}')
  END
END WriteValue;

PROCEDURE Stringify*(v: Value; VAR dst: ARRAY OF CHAR);
VAR i, cap: INTEGER;
BEGIN
  opos := 0;
  WriteValue(v);
  obuf[opos] := 0X;
  cap := LEN(dst, 0);
  i := 0;
  WHILE (i < opos) & (i < cap - 1) DO dst[i] := obuf[i]; INC(i) END;
  dst[i] := 0X
END Stringify;

END Json.
