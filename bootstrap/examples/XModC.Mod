MODULE XModC;
IMPORT Out, XModA, XModB;
VAR p: XModA.P;
BEGIN
  p := XModA.NewP(42);
  XModB.Use(p);
  IF XModB.IsR(p) THEN Out.String("IS OK") ELSE Out.String("IS BROKEN") END; Out.Ln
END XModC.
