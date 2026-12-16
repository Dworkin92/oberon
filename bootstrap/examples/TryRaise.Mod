MODULE TryRaise;
(* 16/12: RAISE avec code + CATCH — division protegee *)
IMPORT Out, SYSTEM, Exceptions;
PROCEDURE Div*(a, b: INTEGER): INTEGER;
BEGIN
  IF b = 0 THEN RAISE Exceptions.DivZero END;
  RETURN a DIV b
END Div;
BEGIN
  TRY
    Out.Int(Div(10, 2), 0); Out.Ln;
    Out.Int(Div(10, 0), 0); Out.Ln;
    Out.String("jamais"); Out.Ln
  CATCH e DO
    Out.String("catch code="); Out.Int(SYSTEM.VAL(INTEGER, e), 0); Out.Ln
  END;
  Out.String("suite"); Out.Ln
END TryRaise.
