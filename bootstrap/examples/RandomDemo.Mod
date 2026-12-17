MODULE RandomDemo;
IMPORT Random, Out;

VAR i: INTEGER;
BEGIN
  Random.Seed(42);
  Out.String("Next0="); Out.Long(Random.Next(), 0); Out.Ln;
  Out.String("Next1="); Out.Long(Random.Next(), 0); Out.Ln;
  Out.String("Next2="); Out.Long(Random.Next(), 0); Out.Ln;
  FOR i := 0 TO 4 DO
    Out.String("Range(1,6)="); Out.Int(Random.Range(1, 6), 0); Out.Ln
  END;
  Out.String("Real="); Out.Real(Random.Real(), 12); Out.Ln;
  Out.String("Real="); Out.Real(Random.Real(), 12); Out.Ln
END RandomDemo.
