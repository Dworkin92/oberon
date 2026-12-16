MODULE Queue;
(* 16/12: file FIFO generique (cellules ANY), entree par tail, sortie par head. *)

TYPE Node = POINTER TO NodeDesc;
     NodeDesc = RECORD next: Node; val: ANY END;
     Queue* = POINTER TO QueueDesc;
     QueueDesc = RECORD head, tail: Node; n: INTEGER END;

PROCEDURE New*(): Queue;
VAR q: Queue;
BEGIN NEW(q); q.head := NIL; q.tail := NIL; q.n := 0; RETURN q
END New;

PROCEDURE Enqueue*(q: Queue; v: ANY);
VAR nd: Node;
BEGIN
  NEW(nd); nd.val := v; nd.next := NIL;
  IF q.tail = NIL THEN q.head := nd ELSE q.tail.next := nd END;
  q.tail := nd; INC(q.n)
END Enqueue;

PROCEDURE Dequeue*(q: Queue; VAR v: ANY): BOOLEAN;
VAR nd: Node;
BEGIN
  IF q.head = NIL THEN RETURN FALSE END;
  nd := q.head; q.head := nd.next;
  IF q.head = NIL THEN q.tail := NIL END;
  v := nd.val; DISPOSE(nd); DEC(q.n); RETURN TRUE
END Dequeue;

PROCEDURE Peek*(q: Queue; VAR v: ANY): BOOLEAN;
BEGIN
  IF q.head = NIL THEN RETURN FALSE END;
  v := q.head.val; RETURN TRUE
END Peek;

PROCEDURE Length*(q: Queue): INTEGER;
BEGIN RETURN q.n
END Length;

PROCEDURE Empty*(q: Queue): BOOLEAN;
BEGIN RETURN q.n = 0
END Empty;

PROCEDURE Clear*(q: Queue);
VAR nd, nx: Node;
BEGIN
  nd := q.head;
  WHILE nd # NIL DO nx := nd.next; DISPOSE(nd); nd := nx END;
  q.head := NIL; q.tail := NIL; q.n := 0
END Clear;

END Queue.
