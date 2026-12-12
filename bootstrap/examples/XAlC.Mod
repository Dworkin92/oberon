MODULE XAlC;
IMPORT XAlM, XAlB, Out;
VAR p: XAlM.P; q: XAlB.T; r: XAlB.R2;
BEGIN
  p := XAlM.NewP(7);
  q := p;
  r := q^;
  Out.Int(r.v, 0); Out.Ln;
  IF q IS XAlM.R THEN Out.String("IS OK") ELSE Out.String("IS BROKEN") END; Out.Ln
END XAlC.
