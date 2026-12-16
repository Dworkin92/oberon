MODULE DListDemo;
(* 16/12: demo lib/DLists — liste doublement chainee d'entiers (ANY) *)
IMPORT Out, DLists, SYSTEM;
VAR l: DLists.DList; v: ANY; i: INTEGER;

PROCEDURE Show(VAR vv: ANY; k: INTEGER);
BEGIN
  Out.Int(SYSTEM.VAL(INTEGER, vv), 0); Out.String(" ")
END Show;

BEGIN
  l := DLists.New();
  FOR i := 1 TO 5 DO DLists.Append(l, i * 10) END;
  DLists.Prepend(l, -1);
  DLists.Append(l, 60);
  Out.String("fwd: "); DLists.ForEach(l, Show); Out.Ln;
  Out.String("rev: "); DLists.ForEachRev(l, Show); Out.Ln;
  Out.String("len="); Out.Int(DLists.Length(l), 0); Out.Ln;
  DLists.Get(l, -1, v);
  Out.String("last="); Out.Int(SYSTEM.VAL(INTEGER, v), 0); Out.Ln;
  DLists.Remove(l, 0);
  DLists.Remove(l, -1);
  Out.String("after rm: "); DLists.ForEach(l, Show); Out.Ln;
  DLists.Set(l, 1, 999);
  DLists.Get(l, 1, v);
  Out.String("set1="); Out.Int(SYSTEM.VAL(INTEGER, v), 0); Out.Ln
END DListDemo.
