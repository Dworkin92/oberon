MODULE NewN;
IMPORT Out;
TYPE OA = ARRAY OF INTEGER;
     P = POINTER TO OA;
VAR p: P;
    i, n: INTEGER;
BEGIN
  n := 10;
  NEW(p, n);
  Out.String("LEN="); Out.Int(LEN(p^), 0); Out.Ln;      (* LEN=10 *)
  FOR i := 0 TO n-1 DO p^[i] := i * i END;
  Out.Int(p^[3], 0); Out.String(" "); Out.Int(p^[9], 0); Out.Ln;  (* 9 81 *)
  NEW(p, 4);
  Out.String("LEN2="); Out.Int(LEN(p^), 0); Out.Ln;      (* LEN2=4 — old freed by re-NEW? no: overwritten *)
  DISPOSE(p);
  IF p = NIL THEN Out.String("NIL ok") ELSE Out.String("BAD") END;
  Out.Ln
END NewN.
