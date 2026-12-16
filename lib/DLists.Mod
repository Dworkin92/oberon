MODULE DLists;
(* 16/12: listes doublement chainees generiques — cellules ANY (64 bits), comme Lists.
   Lecture typee via SYSTEM.VAL(T, v). Les refs heap stockees dans un ANY sont tracees
   par le GC (TK_ANY). *)

TYPE Node = POINTER TO NodeDesc;
     NodeDesc = RECORD prev, next: Node; val: ANY END;
     DList* = POINTER TO DListDesc;
     DListDesc = RECORD head, tail: Node; n: INTEGER END;
     Proc* = PROCEDURE(VAR v: ANY; i: INTEGER);

PROCEDURE New*(): DList;
VAR l: DList;
BEGIN NEW(l); l.head := NIL; l.tail := NIL; l.n := 0; RETURN l
END New;

PROCEDURE Append*(l: DList; v: ANY);
VAR nd: Node;
BEGIN
  NEW(nd); nd.val := v; nd.next := NIL; nd.prev := l.tail;
  IF l.tail = NIL THEN l.head := nd ELSE l.tail.next := nd END;
  l.tail := nd; INC(l.n)
END Append;

PROCEDURE Prepend*(l: DList; v: ANY);
VAR nd: Node;
BEGIN
  NEW(nd); nd.val := v; nd.prev := NIL; nd.next := l.head;
  IF l.head = NIL THEN l.tail := nd ELSE l.head.prev := nd END;
  l.head := nd; INC(l.n)
END Prepend;

(* indexe depuis head (i >= 0) ou depuis tail (i < 0, -1 = dernier) ; parcours par l'extremite
   la plus proche *)
PROCEDURE NodeAt(l: DList; i: INTEGER): Node;
VAR nd: Node; k: INTEGER;
BEGIN
  IF i < 0 THEN i := l.n + i END;
  IF i < l.n DIV 2 THEN
    nd := l.head; k := 0;
    WHILE k < i DO nd := nd.next; INC(k) END
  ELSE
    nd := l.tail; k := l.n - 1;
    WHILE k > i DO nd := nd.prev; DEC(k) END
  END;
  RETURN nd
END NodeAt;

PROCEDURE Get*(l: DList; i: INTEGER; VAR v: ANY): BOOLEAN;
BEGIN
  IF (i < 0) & (i < -l.n) THEN RETURN FALSE END;
  IF (i >= 0) & (i >= l.n) THEN RETURN FALSE END;
  v := NodeAt(l, i).val; RETURN TRUE
END Get;

PROCEDURE Set*(l: DList; i: INTEGER; v: ANY): BOOLEAN;
VAR nd: Node;
BEGIN
  IF (i < 0) & (i < -l.n) THEN RETURN FALSE END;
  IF (i >= 0) & (i >= l.n) THEN RETURN FALSE END;
  nd := NodeAt(l, i); nd.val := v; RETURN TRUE
END Set;

PROCEDURE Remove*(l: DList; i: INTEGER): BOOLEAN;
VAR nd: Node;
BEGIN
  IF (i < 0) & (i < -l.n) THEN RETURN FALSE END;
  IF (i >= 0) & (i >= l.n) THEN RETURN FALSE END;
  nd := NodeAt(l, i);
  IF nd.prev = NIL THEN l.head := nd.next ELSE nd.prev.next := nd.next END;
  IF nd.next = NIL THEN l.tail := nd.prev ELSE nd.next.prev := nd.prev END;
  DISPOSE(nd); DEC(l.n); RETURN TRUE
END Remove;

PROCEDURE Length*(l: DList): INTEGER;
BEGIN RETURN l.n
END Length;

PROCEDURE ForEach*(l: DList; p: Proc);
VAR nd: Node; k: INTEGER; v: ANY;
BEGIN
  nd := l.head; k := 0;
  WHILE nd # NIL DO
    v := nd.val; p(v, k); INC(k); nd := nd.next
  END
END ForEach;

PROCEDURE ForEachRev*(l: DList; p: Proc);
VAR nd: Node; k: INTEGER; v: ANY;
BEGIN
  nd := l.tail; k := l.n - 1;
  WHILE nd # NIL DO
    v := nd.val; p(v, k); DEC(k); nd := nd.prev
  END
END ForEachRev;

PROCEDURE Clear*(l: DList);
VAR nd, nx: Node;
BEGIN
  nd := l.head;
  WHILE nd # NIL DO nx := nd.next; DISPOSE(nd); nd := nx END;
  l.head := NIL; l.tail := NIL; l.n := 0
END Clear;

END DLists.
