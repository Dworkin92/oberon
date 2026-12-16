MODULE Stack;
(* 16/12: pile LIFO generique (cellules ANY), sommet = tete de liste chainee. *)

TYPE Node = POINTER TO NodeDesc;
     NodeDesc = RECORD next: Node; val: ANY END;
     Stack* = POINTER TO StackDesc;
     StackDesc = RECORD top: Node; n: INTEGER END;

PROCEDURE New*(): Stack;
VAR s: Stack;
BEGIN NEW(s); s.top := NIL; s.n := 0; RETURN s
END New;

PROCEDURE Push*(s: Stack; v: ANY);
VAR nd: Node;
BEGIN
  NEW(nd); nd.val := v; nd.next := s.top; s.top := nd; INC(s.n)
END Push;

PROCEDURE Pop*(s: Stack; VAR v: ANY): BOOLEAN;
VAR nd: Node;
BEGIN
  IF s.top = NIL THEN RETURN FALSE END;
  nd := s.top; s.top := nd.next; v := nd.val; DISPOSE(nd); DEC(s.n); RETURN TRUE
END Pop;

PROCEDURE Peek*(s: Stack; VAR v: ANY): BOOLEAN;
BEGIN
  IF s.top = NIL THEN RETURN FALSE END;
  v := s.top.val; RETURN TRUE
END Peek;

PROCEDURE Length*(s: Stack): INTEGER;
BEGIN RETURN s.n
END Length;

PROCEDURE Empty*(s: Stack): BOOLEAN;
BEGIN RETURN s.n = 0
END Empty;

PROCEDURE Clear*(s: Stack);
VAR nd, nx: Node;
BEGIN
  nd := s.top;
  WHILE nd # NIL DO nx := nd.next; DISPOSE(nd); nd := nx END;
  s.top := NIL; s.n := 0
END Clear;

END Stack.
