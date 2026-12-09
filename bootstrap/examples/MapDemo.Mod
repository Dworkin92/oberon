MODULE MapDemo;
(* 09/12: demo lib/HashMap eee clees string (hash contenu) et clees INTEGER (hash identitee) *)
IMPORT Out, HashMap, SYSTEM;
VAR m: HashMap.Map; v, k: ANY; total: INTEGER;

PROCEDURE Sum(VAR k, v: ANY);
VAR t: INTEGER;
BEGIN t := SYSTEM.VAL(INTEGER, v); total := total + t END Sum;

BEGIN
  m := HashMap.New(8, HashMap.StrHash, HashMap.StrEq);
  HashMap.Put(m, "un", 1);
  HashMap.Put(m, "deux", 2);
  HashMap.Put(m, "trois", 3);
  HashMap.Put(m, "un", 11);            (* ecrase *)
  k := "deux";
  IF HashMap.Get(m, k, v) THEN Out.Int(SYSTEM.VAL(INTEGER, v), 0) ELSE Out.String("?") END;
  Out.Ln;
  k := "quatre";
  IF HashMap.Get(m, k, v) THEN Out.String("found") ELSE Out.String("absent") END;
  Out.Ln;
  k := "un";
  HashMap.Delete(m, k);
  Out.Int(HashMap.Count(m), 0); Out.Ln;
  total := 0;
  HashMap.ForEach(m, Sum);
  Out.Int(total, 0); Out.Ln;          (* 2 + 3 = 5 *)
  (* clees entieeres, hash par deefaut *)
  m := HashMap.New(4, HashMap.DefaultHash, HashMap.DefaultEq);
  HashMap.Put(m, 10, 100);
  HashMap.Put(m, 20, 200);
  HashMap.Put(m, 30, 300);
  HashMap.Put(m, 40, 400);
  HashMap.Put(m, 50, 500);             (* force un rehash *)
  k := 40;
  IF HashMap.Get(m, k, v) THEN Out.Int(SYSTEM.VAL(INTEGER, v), 0) ELSE Out.String("?") END;
  Out.Ln;
  Out.Int(HashMap.Count(m), 0); Out.Ln
END MapDemo.
