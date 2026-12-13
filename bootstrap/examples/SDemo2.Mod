MODULE SDemo2;
IMPORT Out, Strings;
VAR s, t: ARRAY 64 OF CHAR; r: REAL; ok: BOOLEAN;
BEGIN
  s := "  Hello World  ";
  Strings.Trim(s);
  Out.String("trim=["); Out.String(s); Out.String("]"); Out.Ln;
  Out.String("pos="); Out.Int(Strings.Pos("World", s), 0); Out.Ln;
  Out.String("pos-miss="); Out.Int(Strings.Pos("xyz", s), 0); Out.Ln;
  IF Strings.Contains("llo", s) THEN Out.String("contains=1") ELSE Out.String("contains=0") END; Out.Ln;
  Strings.Sub(s, 6, 5, t);
  Out.String("sub=["); Out.String(t); Out.String("]"); Out.Ln;
  s := "Oberon";
  Strings.Upper(s);
  Out.String("up="); Out.String(s); Out.Ln;
  Strings.Lower(s);
  Out.String("lo="); Out.String(s); Out.Ln;
  IF Strings.EqualNoCase("OBERON", s) THEN Out.String("nocase=1") ELSE Out.String("nocase=0") END; Out.Ln;
  s := "abcdef";
  Strings.Replace(s, 2, 2, "XY");
  Out.String("repl="); Out.String(s); Out.Ln;
  Strings.Delete(s, 1, 3);
  Out.String("del="); Out.String(s); Out.Ln;
  ok := Strings.StrToReal("-12.5e1", r);
  Out.String("s2r="); Out.Real(r, 0);
  IF ok THEN Out.String(" ok=1") ELSE Out.String(" ok=0") END; Out.Ln;
  Strings.CharToStr('Z', t);
  Out.String("c2s="); Out.String(t); Out.Ln
END SDemo2.
