MODULE SDemo3;
IMPORT Out, Strings, Lists, SYSTEM;
VAR l: Lists.List; v: ANY; p: Strings.StrRef; i, j: INTEGER; buf: ARRAY 64 OF CHAR;
BEGIN
  l := Strings.Split("alpha,beta,gamma", ',');
  Out.String("n="); Out.Int(Lists.Length(l), 0); Out.Ln;
  i := 0;
  WHILE i < Lists.Length(l) DO
    Lists.Get(l, i, v); p := SYSTEM.VAL(Strings.StrRef, v);
    Out.String("part"); Out.Int(i, 0); Out.String("=[");
    j := 0;
    WHILE p^[j] # 0X DO Out.Char(p^[j]); INC(j) END;
    Out.String("] ");
    INC(i)
  END;
  Out.Ln;
  Strings.Join(l, '-', buf);
  Out.String("join="); Out.String(buf); Out.Ln;
  l := Strings.Split("a,,b,", ',');
  Out.String("n2="); Out.Int(Lists.Length(l), 0); Out.Ln;
  Strings.Join(l, '|', buf);
  Out.String("join2="); Out.String(buf); Out.Ln
END SDemo3.
