MODULE BigSet;
(* 10/12: ensembles d'entiers de cardinalite quelconque (SET est limite a 31).
   Un BigSet est un objet tas : tableau de mots LONGINT de 64 bits (64 elements
   par mot), croissance automatique. Meme API que SET: Incl/Excl/Member, plus
   Union/Inter/Diff/Subset/Equal/Card/ForEach. *)

IMPORT SYSTEM;

TYPE BigSet* = POINTER TO BigSetDesc;
     BigSetDesc = RECORD words: POINTER TO ARRAY OF LONGINT; n: INTEGER END;  (* n = nb de mots *)
     IterProc* = PROCEDURE(e: LONGINT);

PROCEDURE New*(): BigSet;
VAR s: BigSet;
BEGIN NEW(s); s.words := NIL; s.n := 0; RETURN s
END New;

PROCEDURE Ensure(s: BigSet; w: INTEGER);  (* garantit s.n > w, mots initialises a 0 *)
VAR nw: POINTER TO ARRAY OF LONGINT; i: INTEGER;
BEGIN
  IF w >= s.n THEN
    NEW(nw, w + 1);
    i := 0;
    WHILE i < s.n DO nw^[i] := s.words^[i]; INC(i) END;
    WHILE i <= w DO nw^[i] := 0; INC(i) END;
    IF s.words # NIL THEN DISPOSE(s.words) END;
    s.words := nw; s.n := w + 1
  END
END Ensure;

PROCEDURE wordOf(s: BigSet; i: INTEGER): LONGINT;
BEGIN
  IF (s.words = NIL) OR (i >= s.n) THEN RETURN 0 END;
  RETURN s.words^[i]
END wordOf;

PROCEDURE Incl*(VAR s: BigSet; e: LONGINT);
VAR w, b: INTEGER;
BEGIN
  IF e < 0 THEN RETURN END;
  w := SYSTEM.L2I(e DIV 64); b := SYSTEM.L2I(e MOD 64);
  Ensure(s, w);
  s.words^[w] := SYSTEM.BOR(s.words^[w], SYSTEM.LSH(1, b))
END Incl;

PROCEDURE Excl*(VAR s: BigSet; e: LONGINT);
VAR w, b: INTEGER;
BEGIN
  IF e < 0 THEN RETURN END;
  w := SYSTEM.L2I(e DIV 64); b := SYSTEM.L2I(e MOD 64);
  IF (s.words # NIL) & (w < s.n) THEN
    s.words^[w] := SYSTEM.BAND(s.words^[w], SYSTEM.BNOT(SYSTEM.LSH(1, b)))
  END
END Excl;

PROCEDURE Member*(s: BigSet; e: LONGINT): BOOLEAN;
VAR w, b: INTEGER;
BEGIN
  IF e < 0 THEN RETURN FALSE END;
  w := SYSTEM.L2I(e DIV 64); b := SYSTEM.L2I(e MOD 64);
  IF (s.words = NIL) OR (w >= s.n) THEN RETURN FALSE END;
  RETURN SYSTEM.BIT(s.words^[w], b)
END Member;

PROCEDURE Empty*(s: BigSet): BOOLEAN;
VAR i: INTEGER; w: LONGINT;
BEGIN
  IF s.words = NIL THEN RETURN TRUE END;
  i := 0;
  WHILE i < s.n DO
    w := s.words^[i];
    IF w # 0 THEN RETURN FALSE END;
    INC(i)
  END;
  RETURN TRUE
END Empty;

PROCEDURE Card*(s: BigSet): LONGINT;
VAR i, j: INTEGER; w: LONGINT; c: LONGINT;
BEGIN
  c := 0;
  IF s.words # NIL THEN
    i := 0;
    WHILE i < s.n DO
      w := s.words^[i]; j := 0;
      WHILE j < 64 DO
        IF SYSTEM.BIT(w, j) THEN c := c + 1 END;
        j := j + 1
      END;
      i := i + 1
    END
  END;
  RETURN c
END Card;

(* dst := a op b ; retourne une NOUVELLE map (pas d'aliasing) *)
PROCEDURE Union*(a, b: BigSet): BigSet;
VAR r: BigSet; i, n: INTEGER;
BEGIN
  r := New();
  n := a.n; IF b.n > n THEN n := b.n END;
  IF n > 0 THEN
    Ensure(r, n - 1);
    i := 0;
    WHILE i < n DO r.words^[i] := SYSTEM.BOR(wordOf(a, i), wordOf(b, i)); i := i + 1 END
  END;
  RETURN r
END Union;

PROCEDURE Inter*(a, b: BigSet): BigSet;
VAR r: BigSet; i, n: INTEGER;
BEGIN
  r := New();
  n := a.n; IF b.n < n THEN n := b.n END;
  IF n > 0 THEN
    Ensure(r, n - 1);
    i := 0;
    WHILE i < n DO r.words^[i] := SYSTEM.BAND(wordOf(a, i), wordOf(b, i)); i := i + 1 END
  END;
  RETURN r
END Inter;

PROCEDURE Diff*(a, b: BigSet): BigSet;
VAR r: BigSet; i, n: INTEGER;
BEGIN
  r := New();
  n := a.n;
  IF n > 0 THEN
    Ensure(r, n - 1);
    i := 0;
    WHILE i < n DO r.words^[i] := SYSTEM.BAND(wordOf(a, i), SYSTEM.BNOT(wordOf(b, i))); i := i + 1 END
  END;
  RETURN r
END Diff;

PROCEDURE Subset*(a, b: BigSet): BOOLEAN;   (* a <= b *)
VAR i, n: INTEGER;
BEGIN
  n := a.n; IF b.n > n THEN n := b.n END;
  i := 0;
  WHILE i < n DO
    IF SYSTEM.BAND(wordOf(a, i), SYSTEM.BNOT(wordOf(b, i))) # 0 THEN RETURN FALSE END;
    i := i + 1
  END;
  RETURN TRUE
END Subset;

PROCEDURE Equal*(a, b: BigSet): BOOLEAN;
VAR i, n: INTEGER;
BEGIN
  n := a.n; IF b.n > n THEN n := b.n END;
  i := 0;
  WHILE i < n DO
    IF wordOf(a, i) # wordOf(b, i) THEN RETURN FALSE END;
    i := i + 1
  END;
  RETURN TRUE
END Equal;

PROCEDURE ForEach*(s: BigSet; p: IterProc);
VAR i, j: INTEGER; w: LONGINT; e: LONGINT;
BEGIN
  IF s.words = NIL THEN RETURN END;
  i := 0;
  WHILE i < s.n DO
    w := s.words^[i]; j := 0;
    WHILE j < 64 DO
      IF SYSTEM.BIT(w, j) THEN
        e := i * 64 + j; p(e)
      END;
      j := j + 1
    END;
    i := i + 1
  END
END ForEach;

PROCEDURE Clear*(VAR s: BigSet);
BEGIN
  IF s.words # NIL THEN DISPOSE(s.words) END;
  s.words := NIL; s.n := 0
END Clear;

END BigSet.
