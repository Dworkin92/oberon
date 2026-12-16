MODULE StackDemo;
(* 16/12: demo lib/Stack — pile LIFO d'entiers (ANY) *)
IMPORT Out, Stack, SYSTEM;
VAR s: Stack.Stack; v: ANY; i: INTEGER;
BEGIN
  s := Stack.New();
  FOR i := 1 TO 5 DO Stack.Push(s, i * 10) END;
  Out.String("len="); Out.Int(Stack.Length(s), 0); Out.Ln;
  Stack.Peek(s, v);
  Out.String("peek="); Out.Int(SYSTEM.VAL(INTEGER, v), 0); Out.Ln;
  WHILE Stack.Pop(s, v) DO
    Out.Int(SYSTEM.VAL(INTEGER, v), 0); Out.String(" ")
  END;
  Out.Ln;
  Out.String("empty=");
  IF Stack.Empty(s) THEN Out.String("1") ELSE Out.String("0") END;
  Out.Ln
END StackDemo.
