MODULE XConst;
IMPORT KC, Out;
CONST Lim = KC.Max + 2;
VAR x: INTEGER; b: BOOLEAN;
BEGIN
  x := 10;
  CASE x OF
    1: Out.String("one")
  | KC.Max: Out.String("ten")
  | Lim: Out.String("lim")
  ELSE Out.String("other")
  END;
  Out.Ln;
  b := KC.Flag;
  IF b THEN Out.String("flag"); Out.Ln END
END XConst.
