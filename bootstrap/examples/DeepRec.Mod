MODULE DeepRec;
IMPORT Out;
(* 10/12: récursion peu profonde (200 < FRAMES=256) mais chaque frame a un record
   avec tableau inline (513 cellules de pile/frame) -> la pile depasse 65536 cellules
   et doit grandir (GrowStack côté VM.Mod, realloc x2 côté VM C). Somme 2*(0..200)=40200. *)
TYPE BigRec = RECORD buf: ARRAY 512 OF LONGINT; x: LONGINT END;
VAR n: LONGINT;
PROCEDURE R(k: LONGINT);
VAR r: BigRec;
BEGIN
  r.buf[0] := k; r.x := r.buf[0] * 2;
  IF k > 0 THEN R(k - 1) END;
  n := n + r.x
END R;
BEGIN
  n := 0; R(200);
  Out.Long(n, 0); Out.Ln
END DeepRec.
