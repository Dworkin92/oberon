MODULE SetDemo;
(* 10/12: demo lib/BigSet — crible d'Eratosthene jusqu'a 10000 (1229 premiers) — 100000 marche aussi sur la VM C, instant,
   plus petites operations ensemblistes. Sortie deterministe. *)
IMPORT Out, BigSet;
TYPE BS = BigSet.BigSet;
CONST N = 10000;
VAR primes, a, b, u, d: BS; i, j, c: LONGINT;

PROCEDURE Show(e: LONGINT);
BEGIN Out.Long(e, 0); Out.String(" ") END Show;

BEGIN
  (* --- petites operations --- *)
  a := BigSet.New(); b := BigSet.New();
  BigSet.Incl(a, 1); BigSet.Incl(a, 2); BigSet.Incl(a, 100);
  BigSet.Incl(b, 2); BigSet.Incl(b, 3); BigSet.Incl(b, 200);
  u := BigSet.Union(a, b);
  Out.String("union card="); Out.Long(BigSet.Card(u), 0); Out.Ln;        (* 5 *)
  d := BigSet.Diff(a, b);
  Out.String("a-b: "); BigSet.ForEach(d, Show); Out.Ln;                  (* 1 100 *)
  Out.String("a<=u: "); IF BigSet.Subset(a, u) THEN Out.String("yes") ELSE Out.String("no") END; Out.Ln;
  Out.String("a=b: "); IF BigSet.Equal(a, b) THEN Out.String("yes") ELSE Out.String("no") END; Out.Ln;

  (* --- crible d'Eratosthene --- *)
  primes := BigSet.New();
  i := 2;
  WHILE i < N DO BigSet.Incl(primes, i); i := i + 1 END;
  i := 2;
  WHILE i * i < N DO
    IF BigSet.Member(primes, i) THEN
      j := 2 * i;
      WHILE j < N DO BigSet.Excl(primes, j); j := j + i END
    END;
    i := i + 1
  END;
  c := BigSet.Card(primes);
  Out.String("primes<"); Out.Int(N, 0); Out.String("="); Out.Long(c, 0); Out.Ln;  (* 1229 *)
  Out.String("9973 premier: "); IF BigSet.Member(primes, 9973) THEN Out.String("oui") ELSE Out.String("non") END; Out.Ln;
  Out.String("9990 premier: "); IF BigSet.Member(primes, 9990) THEN Out.String("oui") ELSE Out.String("non") END; Out.Ln;
  BigSet.Clear(primes);
  Out.String("apres Clear, vide: "); IF BigSet.Empty(primes) THEN Out.String("oui") ELSE Out.String("non") END; Out.Ln
END SetDemo.
