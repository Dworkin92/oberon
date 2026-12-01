MODULE SysAdr;
IMPORT Out, SYSTEM;

(* SYSTEM.ADR / GET / PUT / VAL (Oberon-07 report §9.6) *)

TYPE Rec = RECORD a, b: INTEGER END;

VAR x, y: INTEGER;
    r: REAL;
    l: LONGINT;
    rec: Rec;
    arr: ARRAY 4 OF INTEGER;
    p: POINTER TO Rec;
    a: LONGINT;

BEGIN
  x := 42;
  a := SYSTEM.ADR(x);
  SYSTEM.PUT(a, 99);
  Out.Int(x, 0); Out.String(" ");
  SYSTEM.GET(a, y);
  Out.Int(y, 0); Out.Ln;                       (* 99 99 *)

  (* VAL: reinterpretation at cell level *)
  l := SYSTEM.VAL(LONGINT, x);
  Out.Long(l, 0); Out.String(" ");
  r := SYSTEM.VAL(REAL, 4609434218613702656);  (* bits de 1.5 *)
  Out.Real(r, 1); Out.Ln;                      (* 99 1.5 *)

  (* ADR sur record / tableau / heap *)
  rec.a := 7; rec.b := 8;
  a := SYSTEM.ADR(rec.a);
  SYSTEM.PUT(a, 70);
  Out.Int(rec.a, 0); Out.String(" "); Out.Int(rec.b, 0); Out.Ln;   (* 70 8 *)
  arr[2] := 5;
  a := SYSTEM.ADR(arr[2]);
  SYSTEM.PUT(a, 55);
  Out.Int(arr[2], 0); Out.Ln;                                      (* 55 *)
  NEW(p); p.a := 3; p.b := 4;
  a := SYSTEM.ADR(p.b);
  SYSTEM.PUT(a, 44);
  Out.Int(p.a, 0); Out.String(" "); Out.Int(p.b, 0); Out.Ln       (* 3 44 *)
END SysAdr.
