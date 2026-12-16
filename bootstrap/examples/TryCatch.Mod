MODULE TryCatch;
(* 16/12: TRY/CATCH/FINALLY — erreur runtime rattrapee, FINALLY sans CATCH,
   CATCH+FINALLY, re-raise imbrique *)
IMPORT Out, SYSTEM, Exceptions;
VAR a: ARRAY 10 OF INTEGER; i: INTEGER;
PROCEDURE Boom*;
BEGIN RAISE 7 END Boom;
BEGIN
  i := 0;
  TRY
    WHILE TRUE DO a[i] := i; INC(i) END
  CATCH e DO
    Out.String("index code="); Out.Int(SYSTEM.VAL(INTEGER, e), 0);
    Out.String(" i="); Out.Int(i, 0); Out.Ln
  END;
  TRY
    TRY
      Boom();
      Out.String("jamais"); Out.Ln
    FINALLY
      Out.String("finally interne"); Out.Ln
    END
  CATCH e DO
    Out.String("externe code="); Out.Int(SYSTEM.VAL(INTEGER, e), 0); Out.Ln
  END;
  TRY
    Out.String("corps"); Out.Ln
  CATCH e DO
    Out.String("catch?"); Out.Ln
  FINALLY
    Out.String("finally externe"); Out.Ln
  END;
  TRY
    TRY RAISE 1
    CATCH e DO
      Out.String("interne "); Out.Int(SYSTEM.VAL(INTEGER, e), 0); Out.String(" -> raise 2"); Out.Ln;
      RAISE 2
    END
  CATCH e DO
    Out.String("dehors code="); Out.Int(SYSTEM.VAL(INTEGER, e), 0); Out.Ln
  END;
  Out.String("fin"); Out.Ln
END TryCatch.
