MODULE GcStress;
(* GC stress (06/12): allocate unrooted cyclic garbage in a loop; the precise
   mark-sweep (SYSTEM.GC, triggered automatically at allocation) must keep the
   heap bounded AND must not free rooted objects. Deterministic output. *)
IMPORT Out, SYSTEM;

TYPE P = POINTER TO R;
     R = RECORD x: INTEGER; other: P END;   (* 2-cell payload; a.other <-> b.other = cycle *)

VAR keep, a, b: P; i: INTEGER; h: LONGINT;

BEGIN
  NEW(keep); keep.x := 777; keep.other := NIL;   (* rooted: must survive every GC *)
  FOR i := 1 TO 200000 DO
    NEW(a); NEW(b);
    a.x := i; a.other := b; b.x := -i; b.other := a;   (* unrooted cycle -> garbage *)
    IF i MOD 25000 = 0 THEN
      h := SYSTEM.GC();
      Out.String("i="); Out.Int(i, 0); Out.String(" heapUsed="); Out.Long(h, 0); Out.Ln
    END
  END;
  IF keep.x = 777 THEN Out.String("keep OK") ELSE Out.String("keep BROKEN") END;
  Out.Ln;
  h := SYSTEM.GC();
  Out.String("final heapUsed="); Out.Long(h, 0); Out.Ln
END GcStress.
