MODULE XInc;
IMPORT Out;
VAR i, step: INTEGER;
BEGIN
  i := 10; step := 5;
  INC(i, step); Out.Int(i, 0); Out.Ln;
  DEC(i, step); Out.Int(i, 0); Out.Ln;
  INC(i, 2+3); Out.Int(i, 0); Out.Ln;
  INC(i); Out.Int(i, 0); Out.Ln;
  DEC(i); Out.Int(i, 0); Out.Ln
END XInc.
