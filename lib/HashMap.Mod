MODULE HashMap;
IMPORT SYSTEM;
(* 09/12: table de hachage cle/valeur generique. Cles et valeurs sont des
   cellules ANY (64 bits). Le hash et l'egalite sont fournis par l'utilisateur
   (types proceduraux) ; DefaultHash/DefaultEq hachent la valeur brute de la
   cellule (identite pour les pointeurs/strings), StrHash hache le contenu
   d'une chaine. Rehash automatique x2 quand count >= n. *)

TYPE HashProc* = PROCEDURE(VAR k: ANY): LONGINT;
     EqProc* = PROCEDURE(VAR a, b: ANY): BOOLEAN;
     Entry = POINTER TO EntryDesc;
     EntryDesc = RECORD key, val: ANY; next: Entry END;
     Map* = POINTER TO MapDesc;
     MapDesc = RECORD
       buckets: POINTER TO ARRAY OF Entry;  (* open array, NEW(p, n) *)
       n, count: INTEGER;
       hash: HashProc; eq: EqProc
     END;
     IterProc* = PROCEDURE(VAR k, v: ANY);
     StrChars = ARRAY 256 OF CHAR;
     StrPtr = POINTER TO ARRAY 256 OF CHAR;

(* hash de la valeur brute de la cellule (identite) *)
PROCEDURE DefaultHash*(VAR k: ANY): LONGINT;
BEGIN
  RETURN SYSTEM.VAL(LONGINT, k) * 2654435761 MOD 1073741789
END DefaultHash;

PROCEDURE DefaultEq*(VAR a, b: ANY): BOOLEAN;
BEGIN
  RETURN a = b
END DefaultEq;

(* hash du contenu d'une chaine (k = ref vers ARRAY OF CHAR) *)
PROCEDURE StrHash*(VAR k: ANY): LONGINT;
VAR sp: StrPtr; h: LONGINT; i: INTEGER;
BEGIN
  sp := SYSTEM.VAL(StrPtr, k);
  IF sp = NIL THEN RETURN 0 END;
  h := 0; i := 0;
  WHILE (i < 256) & (sp^[i] # 0X) DO
    h := (h * 31 + ORD(sp^[i])) MOD 1073741789; INC(i)
  END;
  RETURN h
END StrHash;

PROCEDURE StrEq*(VAR a, b: ANY): BOOLEAN;
VAR x, y: StrPtr; i: INTEGER;
BEGIN
  x := SYSTEM.VAL(StrPtr, a); y := SYSTEM.VAL(StrPtr, b);
  IF (x = NIL) OR (y = NIL) THEN RETURN x = y END;
  i := 0;
  WHILE (i < 256) & (x^[i] = y^[i]) & (x^[i] # 0X) DO INC(i) END;
  RETURN (i >= 256) OR (x^[i] = y^[i])
END StrEq;

PROCEDURE New*(n: INTEGER; hash: HashProc; eq: EqProc): Map;
VAR m: Map;
BEGIN
  IF n < 8 THEN n := 8 END;
  NEW(m); NEW(m.buckets, n);
  m.n := n; m.count := 0; m.hash := hash; m.eq := eq;
  RETURN m
END New;

PROCEDURE Rehash(m: Map);
VAR old: POINTER TO ARRAY OF Entry; on: INTEGER; h: HashProc;
     e, nx: Entry; b: INTEGER; i: INTEGER;
BEGIN
  old := m.buckets; on := m.n;
  m.n := on * 2; NEW(m.buckets, m.n);
  i := 0; WHILE i < on DO m.buckets^[i] := NIL; INC(i) END;
  i := 0;
  WHILE i < on DO
    e := old^[i];
    WHILE e # NIL DO
      nx := e.next;
      h := m.hash; b := SYSTEM.L2I(h(e.key)) MOD m.n;
      IF b < 0 THEN b := b + m.n END;
      e.next := m.buckets^[b]; m.buckets^[b] := e;
      e := nx
    END;
    INC(i)
  END;
  DISPOSE(old)
END Rehash;

PROCEDURE Put*(m: Map; k, v: ANY);
VAR b: INTEGER; e: Entry; h: HashProc; eq: EqProc;
BEGIN
  h := m.hash; eq := m.eq; b := SYSTEM.L2I(h(k)) MOD m.n;
  IF b < 0 THEN b := b + m.n END;
  e := m.buckets^[b];
  WHILE e # NIL DO
    IF eq(e.key, k) THEN e.val := v; RETURN END;
    e := e.next
  END;
  NEW(e); e.key := k; e.val := v;
  e.next := m.buckets^[b]; m.buckets^[b] := e;
  INC(m.count);
  IF m.count >= m.n THEN Rehash(m) END
END Put;

PROCEDURE Get*(m: Map; VAR k: ANY; VAR v: ANY): BOOLEAN;
VAR b: INTEGER; e: Entry; h: HashProc; eq: EqProc;
BEGIN
  h := m.hash; eq := m.eq; b := SYSTEM.L2I(h(k)) MOD m.n;
  IF b < 0 THEN b := b + m.n END;
  e := m.buckets^[b];
  WHILE e # NIL DO
    IF eq(e.key, k) THEN v := e.val; RETURN TRUE END;
    e := e.next
  END;
  RETURN FALSE
END Get;

PROCEDURE Delete*(m: Map; VAR k: ANY): BOOLEAN;
VAR b: INTEGER; e, prev: Entry; h: HashProc; eq: EqProc;
BEGIN
  h := m.hash; eq := m.eq; b := SYSTEM.L2I(h(k)) MOD m.n;
  IF b < 0 THEN b := b + m.n END;
  e := m.buckets^[b]; prev := NIL;
  WHILE e # NIL DO
    IF eq(e.key, k) THEN
      IF prev = NIL THEN m.buckets^[b] := e.next ELSE prev.next := e.next END;
      DISPOSE(e); DEC(m.count); RETURN TRUE
    END;
    prev := e; e := e.next
  END;
  RETURN FALSE
END Delete;

PROCEDURE Count*(m: Map): INTEGER;
BEGIN RETURN m.count
END Count;

PROCEDURE ForEach*(m: Map; p: IterProc);
VAR i: INTEGER; e: Entry; k, v: ANY;
BEGIN
  i := 0;
  WHILE i < m.n DO
    e := m.buckets^[i];
    WHILE e # NIL DO
      k := e.key; v := e.val; p(k, v); e := e.next
    END;
    INC(i)
  END
END ForEach;

END HashMap.
