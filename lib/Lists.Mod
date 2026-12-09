MODULE Lists;
(* 09/12: listes chainees generiques. Les elements sont des cellules ANY
   (64 bits) : on y met n'importe quelle valeur (INTEGER, LONGINT, string,
   pointeur, valeur procedurale...) ; lecture typee via SYSTEM.VAL(T, v).
   Les refs heap stockees dans un ANY sont tracees par le GC (TK_ANY). *)

TYPE Node = POINTER TO NodeDesc;
     NodeDesc = RECORD next: Node; val: ANY END;
     List* = POINTER TO ListDesc;
     ListDesc = RECORD head, tail: Node; n: INTEGER END;
     Proc* = PROCEDURE(VAR v: ANY; i: INTEGER);

PROCEDURE New*(): List;
VAR l: List;
BEGIN NEW(l); l.head := NIL; l.tail := NIL; l.n := 0; RETURN l
END New;

PROCEDURE Append*(l: List; v: ANY);
VAR nd: Node;
BEGIN
  NEW(nd); nd.val := v; nd.next := NIL;
  IF l.tail = NIL THEN l.head := nd ELSE l.tail.next := nd END;
  l.tail := nd; INC(l.n)
END Append;

PROCEDURE Prepend*(l: List; v: ANY);
VAR nd: Node;
BEGIN
  NEW(nd); nd.val := v; nd.next := l.head; l.head := nd;
  IF l.tail = NIL THEN l.tail := nd END;
  INC(l.n)
END Prepend;

PROCEDURE Get*(l: List; i: INTEGER; VAR v: ANY): BOOLEAN;
VAR nd: Node; k: INTEGER;
BEGIN
  IF (i < 0) OR (i >= l.n) THEN RETURN FALSE END;
  nd := l.head; k := 0;
  WHILE k < i DO nd := nd.next; INC(k) END;
  v := nd.val; RETURN TRUE
END Get;

PROCEDURE Set*(l: List; i: INTEGER; v: ANY): BOOLEAN;
VAR nd: Node; k: INTEGER;
BEGIN
  IF (i < 0) OR (i >= l.n) THEN RETURN FALSE END;
  nd := l.head; k := 0;
  WHILE k < i DO nd := nd.next; INC(k) END;
  nd.val := v; RETURN TRUE
END Set;

PROCEDURE Remove*(l: List; i: INTEGER): BOOLEAN;
VAR nd, prev: Node; k: INTEGER;
BEGIN
  IF (i < 0) OR (i >= l.n) THEN RETURN FALSE END;
  nd := l.head; prev := NIL; k := 0;
  WHILE k < i DO prev := nd; nd := nd.next; INC(k) END;
  IF prev = NIL THEN l.head := nd.next ELSE prev.next := nd.next END;
  IF l.tail = nd THEN l.tail := prev END;
  DISPOSE(nd); DEC(l.n); RETURN TRUE
END Remove;

PROCEDURE Length*(l: List): INTEGER;
BEGIN RETURN l.n
END Length;

PROCEDURE ForEach*(l: List; p: Proc);
VAR nd: Node; k: INTEGER; v: ANY;
BEGIN
  nd := l.head; k := 0;
  WHILE nd # NIL DO
    v := nd.val; p(v, k); INC(k); nd := nd.next
  END
END ForEach;

PROCEDURE Clear*(l: List);
VAR nd, nx: Node;
BEGIN
  nd := l.head;
  WHILE nd # NIL DO nx := nd.next; DISPOSE(nd); nd := nx END;
  l.head := NIL; l.tail := NIL; l.n := 0
END Clear;

END Lists.
