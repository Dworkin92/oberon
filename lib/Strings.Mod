MODULE Strings;
IMPORT Lists, SYSTEM;
(* String helpers on 0X-terminated char arrays (open array params).
   Convention: every string is an ARRAY OF CHAR terminated by 0X. *)

PROCEDURE Len*(s: ARRAY OF CHAR): INTEGER;
VAR n: INTEGER;
BEGIN
  n := 0;
  WHILE (n < LEN(s, 0)) & (s[n] # 0X) DO INC(n) END;
  RETURN n
END Len;

PROCEDURE Equal*(a, b: ARRAY OF CHAR): BOOLEAN;
VAR i: INTEGER;
BEGIN
  i := 0;
  WHILE (a[i] # 0X) & (a[i] = b[i]) DO INC(i) END;
  RETURN a[i] = b[i]
END Equal;

(* lexicographic: -1 / 0 / 1 *)
PROCEDURE Compare*(a, b: ARRAY OF CHAR): INTEGER;
VAR i: INTEGER;
BEGIN
  i := 0;
  WHILE (a[i] # 0X) & (a[i] = b[i]) DO INC(i) END;
  IF a[i] = b[i] THEN RETURN 0 END;
  IF ORD(a[i]) < ORD(b[i]) THEN RETURN -1 END;
  RETURN 1
END Compare;

(* append src at the end of dst, truncated to dst's capacity *)
PROCEDURE Append*(VAR dst: ARRAY OF CHAR; src: ARRAY OF CHAR);
VAR i, j, cap: INTEGER;
BEGIN
  cap := LEN(dst, 0);
  i := Len(dst);
  j := 0;
  WHILE (j < LEN(src, 0)) & (src[j] # 0X) & (i < cap - 1) DO
    dst[i] := src[j]; INC(i); INC(j)
  END;
  dst[i] := 0X
END Append;

(* insert src at pos in dst, truncated to dst's capacity *)
PROCEDURE Insert*(VAR dst: ARRAY OF CHAR; pos: INTEGER; src: ARRAY OF CHAR);
VAR i, j, n, cap, slen: INTEGER;
BEGIN
  cap := LEN(dst, 0); n := Len(dst); slen := Len(src);
  IF pos < 0 THEN pos := 0 END;
  IF pos > n THEN pos := n END;
  i := n; (* shift tail right by slen *)
  WHILE i > pos DO
    DEC(i);
    j := i + slen;
    IF j <= cap - 1 THEN dst[j] := dst[i] END
  END;
  j := 0; (* copy src *)
  WHILE (j < slen) & (pos + j <= cap - 1) DO dst[pos + j] := src[j]; INC(j) END;
  i := n + slen; (* new length, capped *)
  IF i > cap - 1 THEN i := cap - 1 END;
  dst[i] := 0X
END Insert;

PROCEDURE IntToStr*(x: INTEGER; VAR dst: ARRAY OF CHAR);
VAR i, n: INTEGER; neg: BOOLEAN; tmp: ARRAY 16 OF CHAR;
BEGIN
  n := 0; neg := x < 0;
  IF neg THEN x := -x END;
  IF x = 0 THEN tmp[0] := '0'; n := 1
  ELSE
    WHILE x > 0 DO tmp[n] := CHR(x MOD 10 + ORD('0')); INC(n); x := x DIV 10 END
  END;
  IF neg THEN tmp[n] := '-'; INC(n) END;
  i := 0; (* reverse into dst *)
  WHILE (n > 0) & (i < LEN(dst, 0) - 1) DO
    DEC(n); dst[i] := tmp[n]; INC(i)
  END;
  dst[i] := 0X
END IntToStr;

(* parse a decimal integer; returns FALSE on bad input *)
PROCEDURE StrToInt*(s: ARRAY OF CHAR; VAR x: INTEGER): BOOLEAN;
VAR i, v: INTEGER; neg: BOOLEAN;
BEGIN
  i := 0; v := 0; neg := FALSE;
  IF (i < LEN(s, 0)) & (s[i] = '-') THEN neg := TRUE; INC(i) END;
  IF (i < LEN(s, 0)) & (s[i] # 0X) THEN
    WHILE (i < LEN(s, 0)) & (s[i] # 0X) DO
      IF (s[i] >= '0') & (s[i] <= '9') THEN
        v := v * 10 + (ORD(s[i]) - ORD('0')); INC(i)
      ELSE RETURN FALSE END
    END;
    IF neg THEN v := -v END;
    x := v; RETURN TRUE
  END;
  RETURN FALSE
END StrToInt;


(* first occurrence of pat in s; -1 if absent; empty pat -> 0 *)
PROCEDURE Pos*(pat, s: ARRAY OF CHAR): INTEGER;
VAR i, j, np, ns: INTEGER; found: BOOLEAN;
BEGIN
  np := Len(pat); ns := Len(s);
  IF np = 0 THEN RETURN 0 END;
  i := 0;
  WHILE i + np <= ns DO
    j := 0; found := TRUE;
    WHILE (j < np) & found DO
      IF s[i + j] # pat[j] THEN found := FALSE END;
      INC(j)
    END;
    IF found THEN RETURN i END;
    INC(i)
  END;
  RETURN -1
END Pos;

PROCEDURE Contains*(pat, s: ARRAY OF CHAR): BOOLEAN;
BEGIN
  RETURN Pos(pat, s) >= 0
END Contains;

(* extract len chars of s starting at from into dst (clamped, 0X-terminated) *)
PROCEDURE Sub*(s: ARRAY OF CHAR; from, len: INTEGER; VAR dst: ARRAY OF CHAR);
VAR i, n, cap: INTEGER;
BEGIN
  n := Len(s); cap := LEN(dst, 0);
  IF from < 0 THEN from := 0 END;
  IF from > n THEN from := n END;
  IF len < 0 THEN len := 0 END;
  i := 0;
  WHILE (i < len) & (from + i < n) & (i < cap - 1) DO
    dst[i] := s[from + i]; INC(i)
  END;
  dst[i] := 0X
END Sub;

PROCEDURE IsSpace(c: CHAR): BOOLEAN;
BEGIN
  RETURN (c = ' ') OR (c = 9X) OR (c = 0DX) OR (c = 0AX)
END IsSpace;

PROCEDURE LTrim*(VAR s: ARRAY OF CHAR);
VAR i, j: INTEGER;
BEGIN
  i := 0;
  WHILE (i < LEN(s, 0)) & (s[i] # 0X) & IsSpace(s[i]) DO INC(i) END;
  j := 0;
  WHILE (i < LEN(s, 0)) & (s[i] # 0X) DO s[j] := s[i]; INC(i); INC(j) END;
  s[j] := 0X
END LTrim;

PROCEDURE RTrim*(VAR s: ARRAY OF CHAR);
VAR n: INTEGER;
BEGIN
  n := Len(s);
  WHILE (n > 0) & IsSpace(s[n - 1]) DO DEC(n) END;
  IF n < LEN(s, 0) THEN s[n] := 0X END
END RTrim;

PROCEDURE Trim*(VAR s: ARRAY OF CHAR);
BEGIN
  LTrim(s); RTrim(s)
END Trim;

PROCEDURE UpCh(c: CHAR): CHAR;
BEGIN
  IF (c >= 'a') & (c <= 'z') THEN RETURN CHR(ORD(c) - 32) END;
  RETURN c
END UpCh;

PROCEDURE LoCh(c: CHAR): CHAR;
BEGIN
  IF (c >= 'A') & (c <= 'Z') THEN RETURN CHR(ORD(c) + 32) END;
  RETURN c
END LoCh;

PROCEDURE Upper*(VAR s: ARRAY OF CHAR);
VAR i, n: INTEGER;
BEGIN
  n := Len(s); i := 0;
  WHILE i < n DO s[i] := UpCh(s[i]); INC(i) END
END Upper;

PROCEDURE Lower*(VAR s: ARRAY OF CHAR);
VAR i, n: INTEGER;
BEGIN
  n := Len(s); i := 0;
  WHILE i < n DO s[i] := LoCh(s[i]); INC(i) END
END Lower;

PROCEDURE EqualNoCase*(a, b: ARRAY OF CHAR): BOOLEAN;
VAR i: INTEGER;
BEGIN
  i := 0;
  WHILE (UpCh(a[i]) = UpCh(b[i])) & (a[i] # 0X) DO INC(i) END;
  RETURN UpCh(a[i]) = UpCh(b[i])
END EqualNoCase;

(* replace the range [from, from+len) of s by repl (clamped to dst capacity) *)
PROCEDURE Replace*(VAR s: ARRAY OF CHAR; from, len: INTEGER; repl: ARRAY OF CHAR);
VAR i, j, n, cap, rl, delta: INTEGER;
BEGIN
  cap := LEN(s, 0); n := Len(s); rl := Len(repl);
  IF from < 0 THEN from := 0 END;
  IF from > n THEN from := n END;
  IF len < 0 THEN len := 0 END;
  IF from + len > n THEN len := n - from END;
  delta := rl - len;
  IF delta > 0 THEN (* shift tail right, dropping what overflows *)
    i := n;
    WHILE i >= from + len DO
      j := i + delta;
      IF j <= cap - 1 THEN s[j] := s[i] END;
      DEC(i)
    END
  ELSIF delta < 0 THEN (* shift tail left, terminator included *)
    i := from + len;
    WHILE i <= n DO s[i + delta] := s[i]; INC(i) END
  END;
  j := 0;
  WHILE (j < rl) & (from + j <= cap - 1) DO s[from + j] := repl[j]; INC(j) END;
  n := n + delta;
  IF n > cap - 1 THEN n := cap - 1 END;
  IF n < 0 THEN n := 0 END;
  s[n] := 0X
END Replace;

(* delete the range [from, from+len) of s *)
PROCEDURE Delete*(VAR s: ARRAY OF CHAR; from, len: INTEGER);
BEGIN
  Replace(s, from, len, "")
END Delete;

(* parse a REAL: [-]digits[.digits][(e|E)[-]digits]; FALSE on bad input *)
PROCEDURE StrToReal*(s: ARRAY OF CHAR; VAR x: REAL): BOOLEAN;
VAR i, n, e: INTEGER; neg, eneg, any, edig: BOOLEAN; v, p: REAL;
BEGIN
  i := 0; n := Len(s); v := 0.0; any := FALSE; neg := FALSE;
  IF (i < n) & ((s[i] = '-') OR (s[i] = '+')) THEN neg := s[i] = '-'; INC(i) END;
  WHILE (i < n) & (s[i] >= '0') & (s[i] <= '9') DO
    v := v * 10.0 + (ORD(s[i]) - ORD('0')); any := TRUE; INC(i)
  END;
  IF (i < n) & (s[i] = '.') THEN
    INC(i); p := 0.1;
    WHILE (i < n) & (s[i] >= '0') & (s[i] <= '9') DO
      v := v + (ORD(s[i]) - ORD('0')) * p; p := p / 10.0; any := TRUE; INC(i)
    END
  END;
  IF ~any THEN RETURN FALSE END;
  IF (i < n) & ((s[i] = 'e') OR (s[i] = 'E')) THEN
    INC(i); eneg := FALSE; edig := FALSE; e := 0;
    IF (i < n) & ((s[i] = '-') OR (s[i] = '+')) THEN eneg := s[i] = '-'; INC(i) END;
    WHILE (i < n) & (s[i] >= '0') & (s[i] <= '9') DO
      e := e * 10 + (ORD(s[i]) - ORD('0')); edig := TRUE; INC(i)
    END;
    IF ~edig THEN RETURN FALSE END;
    IF e > 400 THEN e := 400 END;
    WHILE e > 0 DO
      IF eneg THEN v := v / 10.0 ELSE v := v * 10.0 END;
      DEC(e)
    END
  END;
  IF i < n THEN RETURN FALSE END;
  IF neg THEN v := -v END;
  x := v; RETURN TRUE
END StrToReal;

PROCEDURE CharToStr*(c: CHAR; VAR dst: ARRAY OF CHAR);
BEGIN
  IF LEN(dst, 0) >= 1 THEN dst[0] := c END;
  IF LEN(dst, 0) >= 2 THEN dst[1] := 0X END
END CharToStr;


TYPE StrRef* = POINTER TO ARRAY OF CHAR;   (* élément de liste renvoyé par Split *)

(* split s on sep: returns a Lists.List of StrRef (heap copies of the parts) *)
PROCEDURE Split*(s: ARRAY OF CHAR; sep: CHAR): Lists.List;
VAR l: Lists.List; i, j, n, start: INTEGER; p: StrRef;
BEGIN
  l := Lists.New();
  n := Len(s); i := 0; start := 0;
  WHILE i <= n DO
    IF (i = n) OR (s[i] = sep) THEN
      NEW(p, i - start + 1);
      j := 0;
      WHILE j < i - start DO p^[j] := s[start + j]; INC(j) END;
      p^[j] := 0X;
      Lists.Append(l, p);
      start := i + 1
    END;
    INC(i)
  END;
  RETURN l
END Split;

(* join the StrRef parts of a list with sep between them, into dst (clamped) *)
PROCEDURE Join*(parts: Lists.List; sep: CHAR; VAR dst: ARRAY OF CHAR);
VAR i, n, k, j, cap: INTEGER; v: ANY; p: StrRef;
BEGIN
  cap := LEN(dst, 0); n := Lists.Length(parts); i := 0; k := 0;
  WHILE i < n DO
    IF Lists.Get(parts, i, v) THEN
      p := SYSTEM.VAL(StrRef, v);
      j := 0;
      WHILE (p^[j] # 0X) & (k < cap - 1) DO dst[k] := p^[j]; INC(k); INC(j) END
    END;
    IF (i < n - 1) & (k < cap - 1) THEN dst[k] := sep; INC(k) END;
    INC(i)
  END;
  dst[k] := 0X
END Join;

END Strings.
