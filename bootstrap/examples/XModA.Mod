MODULE XModA;
IMPORT Out;
TYPE P = POINTER TO R;
     R = RECORD next: P; v: INTEGER END;
PROCEDURE NewP*(v: INTEGER): P;
VAR p: P;
BEGIN NEW(p); p.v := v; p.next := NIL; RETURN p END NewP;
PROCEDURE Show*(p: P);
BEGIN IF p # NIL THEN Out.Int(p.v, 0); Out.String("->"); Show(p.next) ELSE Out.String("nil") END END Show;
END XModA.
