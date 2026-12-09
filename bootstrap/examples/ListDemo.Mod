MODULE ListDemo;
(* 09/12: demo lib/Lists — liste de cellules ANY (entiers + pointeur) *)
IMPORT Out, Lists, SYSTEM;
TYPE R = RECORD x: INTEGER END;
     P = POINTER TO R;
VAR l: Lists.List; v: ANY; p: P; i: INTEGER;

PROCEDURE Show(VAR v: ANY; i: INTEGER);
BEGIN
  Out.Int(i, 0); Out.String("="); Out.Int(SYSTEM.VAL(INTEGER, v), 0); Out.String(" ")
END Show;

BEGIN
  l := Lists.New();
  FOR i := 1 TO 5 DO Lists.Append(l, i * 10) END;
  Lists.Prepend(l, -1);
  Lists.ForEach(l, Show); Out.Ln;
  NEW(p); p.x := 99; Lists.Append(l, p);
  Lists.Get(l, 2, v); Out.Int(SYSTEM.VAL(INTEGER, v), 0); Out.Ln;
  Lists.Remove(l, 0);
  Out.Int(Lists.Length(l), 0); Out.Ln;
  Lists.Get(l, 5, v); p := SYSTEM.VAL(P, v); Out.Int(p.x, 0); Out.Ln;
  Lists.Clear(l);
  Out.Int(Lists.Length(l), 0); Out.Ln
END ListDemo.
