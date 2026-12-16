MODULE QueueDemo;
(* 16/12: demo lib/Queue — file FIFO d'entiers (ANY) *)
IMPORT Out, Queue, SYSTEM;
VAR q: Queue.Queue; v: ANY; i: INTEGER;
BEGIN
  q := Queue.New();
  FOR i := 1 TO 4 DO Queue.Enqueue(q, i * 100) END;
  Out.String("len="); Out.Int(Queue.Length(q), 0); Out.Ln;
  Queue.Peek(q, v);
  Out.String("peek="); Out.Int(SYSTEM.VAL(INTEGER, v), 0); Out.Ln;
  WHILE Queue.Dequeue(q, v) DO
    Out.Int(SYSTEM.VAL(INTEGER, v), 0); Out.String(" ")
  END;
  Out.Ln;
  Out.String("empty=");
  IF Queue.Empty(q) THEN Out.String("1") ELSE Out.String("0") END;
  Out.Ln
END QueueDemo.
