MODULE MinMax;
IMPORT Out;

(* MIN/MAX predefined (ext) + short-circuit & / OR (ext) *)

VAR calls: INTEGER;

PROCEDURE SideEffect(x: INTEGER): BOOLEAN;
BEGIN INC(calls); RETURN x > 0
END SideEffect;

VAR i, j: INTEGER; r, s: REAL; l, m: LONGINT;
BEGIN
  i := 3; j := 7;
  Out.Int(MIN(i, j), 0); Out.String(" "); Out.Int(MAX(i, j), 0); Out.Ln;
  l := 1000000000000; m := -5;
  Out.Long(MIN(l, m), 0); Out.String(" "); Out.Long(MAX(l, m), 0); Out.Ln;
  r := 2.5; s := -1.5;
  Out.Real(MIN(r, s), 0); Out.String(" "); Out.Real(MAX(r, s), 0); Out.Ln;
  (* short-circuit: SideEffect must NOT run when short-circuited *)
  calls := 0;
  IF FALSE & SideEffect(1) THEN Out.String("bad") END;
  Out.Int(calls, 0); Out.String(" ");
  IF TRUE OR SideEffect(1) THEN Out.String("ok") END;
  Out.String(" "); Out.Int(calls, 0); Out.Ln;
  (* non-short-circuited path still evaluates both *)
  calls := 0;
  IF TRUE & SideEffect(1) THEN Out.String("both") END;
  Out.String(" "); Out.Int(calls, 0); Out.Ln
END MinMax.
