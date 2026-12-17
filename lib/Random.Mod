MODULE Random;
(* PRNG splitmix64 (Steele & Allen), pur Oberon, etat LONGINT 64 bits.
   Deterministe : Seed(s) fixe la sequence. Constantes en decimal signe
   (les litteraux hex >= 2^63 sont clampes par strtoll). *)

IMPORT SYSTEM;

VAR state, dummy: LONGINT;  (* state: etat interne ; dummy: absorbe le Next de Seed *)

PROCEDURE Next*(): LONGINT;
VAR z: LONGINT;
BEGIN
  state := state + (-7046029254386353131);   (* + 0x9E3779B97F4A7C15 mod 2^64 *)
  z := state;
  z := SYSTEM.BXOR(z, SYSTEM.LSH(z, -47));
  z := z * (-4658895280553007687);           (* 0xBF58476D1CE4E5B9 *)
  z := SYSTEM.BXOR(z, SYSTEM.LSH(z, -31));
  z := z * (-7723592293110705685);            (* 0x94D049BB133111EB *)
  z := SYSTEM.BXOR(z, SYSTEM.LSH(z, -32));
  RETURN z
END Next;

PROCEDURE Seed*(s: LONGINT);
BEGIN
  state := s;
  dummy := Next()   (* un tour pour melanger la graine, sans ecraser state *)
END Seed;

(* entier uniforme dans [lo, hi] (31 bits) *)
PROCEDURE Range*(lo, hi: INTEGER): INTEGER;
VAR x: LONGINT;
BEGIN
  IF hi < lo THEN RETURN lo END;
  x := SYSTEM.LSH(Next(), -33);   (* 31 bits non negatifs *)
  RETURN lo + SYSTEM.L2I(x MOD (hi - lo + 1))
END Range;

(* reel uniforme dans [0, 1) *)
PROCEDURE Real*(): REAL;
BEGIN
  RETURN SYSTEM.I2REAL(SYSTEM.L2I(SYSTEM.LSH(Next(), -33))) / 2147483648.0
END Real;

BEGIN Seed(SYSTEM.TIME())   (* graine par defaut : horloge *)
END Random.
