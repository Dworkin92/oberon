MODULE Hash;
(* Hash pur Oberon : FNV-1a 64 bits et SHA-1 (FIPS 180-4).
   Tout est calcule en LONGINT avec masque 32 bits explicite (les operations
   INTEGER 32 bits ne wrappent pas de facon fiable). *)

IMPORT SYSTEM;

CONST M32 = 4294967296;  (* 2^32, borne du masque *)

(* ---------- FNV-1a 64 ---------- *)

PROCEDURE FNV1a64*(s: ARRAY OF CHAR): LONGINT;
VAR h: LONGINT; i: INTEGER;
BEGIN
  h := -3750763034362895579;   (* 0xCBF29CE484222325 *)
  i := 0;
  WHILE s[i] # 0X DO
    h := SYSTEM.BXOR(h, ORD(s[i]));
    h := h * 1099511628211;     (* 0x100000001B3, wrap mod 2^64 *)
    INC(i)
  END;
  RETURN h
END FNV1a64;

(* ---------- SHA-1 ---------- *)

PROCEDURE RotL(x: LONGINT; n: INTEGER): LONGINT;
BEGIN
  x := SYSTEM.BAND(x, M32 - 1);   (* masque 32 bits d'abord : LSH logique 64 bits sinon garde les bits de signe *)
  RETURN SYSTEM.BAND(SYSTEM.BOR(SYSTEM.LSH(x, n), SYSTEM.LSH(x, n - 32)), M32 - 1)
END RotL;

PROCEDURE SHA1*(s: ARRAY OF CHAR; VAR digest: ARRAY 20 OF CHAR);
VAR
  h0, h1, h2, h3, h4: LONGINT;
  len, i, j, t: INTEGER;
  w: ARRAY 80 OF LONGINT;
  a, b, c, d, e, f, k, tmp: LONGINT;
  buf: POINTER TO ARRAY OF CHAR;
  blen: LONGINT; nblocks, rem: INTEGER;
BEGIN
  len := 0; WHILE s[len] # 0X DO INC(len) END;
  blen := len * 8;
  (* longueur avec padding : 0x80, zeros, puis longueur sur 8 octets *)
  rem := (len + 1) MOD 64;
  IF rem > 56 THEN nblocks := (len + 1 + (64 - rem) + 8) DIV 64
  ELSE nblocks := (len + 1 + (56 - rem) + 8) DIV 64 END;
  NEW(buf, nblocks * 64);
  FOR i := 0 TO len - 1 DO buf[i] := s[i] END;
  buf[len] := CHR(128);
  FOR i := len + 1 TO nblocks * 64 - 9 DO buf[i] := 0X END;
  FOR i := 0 TO 7 DO
    buf[nblocks * 64 - 1 - i] := CHR(SYSTEM.L2I(SYSTEM.BAND(SYSTEM.LSH(blen, -8 * i), 255)))
  END;
  h0 := 1732584193;   (* 0x67452301 *)
  h1 := -271733879;   (* 0xEFCDAB89 *)
  h2 := -1732584194;  (* 0x98BADCFE *)
  h3 := 271733878;    (* 0x10325476 *)
  h4 := -1009589776;  (* 0xC3D2E1F0 *)
  FOR j := 0 TO nblocks - 1 DO
    FOR t := 0 TO 15 DO
      i := j * 64 + t * 4;
      w[t] := SYSTEM.BAND(
        SYSTEM.BOR(SYSTEM.BOR(SYSTEM.LSH(ORD(buf[i]), 24), SYSTEM.LSH(ORD(buf[i+1]), 16)),
                   SYSTEM.BOR(SYSTEM.LSH(ORD(buf[i+2]), 8), ORD(buf[i+3]))), M32 - 1)
    END;
    FOR t := 16 TO 79 DO
      w[t] := RotL(SYSTEM.BXOR(SYSTEM.BXOR(SYSTEM.BXOR(w[t-3], w[t-8]), w[t-14]), w[t-16]), 1)
    END;
    a := h0; b := h1; c := h2; d := h3; e := h4;
    FOR t := 0 TO 79 DO
      IF t < 20 THEN f := SYSTEM.BOR(SYSTEM.BAND(b, c), SYSTEM.BAND(SYSTEM.BAND(SYSTEM.BNOT(b), M32 - 1), d)); k := 1518500249  (* 0x5A827999 *)
      ELSIF t < 40 THEN f := SYSTEM.BXOR(SYSTEM.BXOR(b, c), d); k := 1859775393                                                                 (* 0x6ED9EBA1 *)
      ELSIF t < 60 THEN f := SYSTEM.BOR(SYSTEM.BOR(SYSTEM.BAND(b, c), SYSTEM.BAND(b, d)), SYSTEM.BAND(c, d)); k := 2400959708                                   (* 0x8F1BBCDC *)
      ELSE f := SYSTEM.BXOR(SYSTEM.BXOR(b, c), d); k := 3395469782                                                                                             (* 0xCA62C1D6 *)
      END;
      tmp := SYSTEM.BAND(RotL(a, 5) + f + e + k + w[t], M32 - 1);
      e := d; d := c; c := RotL(b, 30); b := a; a := tmp
    END;
    h0 := SYSTEM.BAND(h0 + a, M32 - 1);
    h1 := SYSTEM.BAND(h1 + b, M32 - 1);
    h2 := SYSTEM.BAND(h2 + c, M32 - 1);
    h3 := SYSTEM.BAND(h3 + d, M32 - 1);
    h4 := SYSTEM.BAND(h4 + e, M32 - 1)
  END;
  FOR t := 0 TO 4 DO
    CASE t OF
      0: tmp := h0 | 1: tmp := h1 | 2: tmp := h2 | 3: tmp := h3 | 4: tmp := h4
    END;
    FOR i := 0 TO 3 DO
      digest[t * 4 + i] := CHR(SYSTEM.L2I(SYSTEM.BAND(SYSTEM.LSH(tmp, 8 * i - 24), 255)))
    END
  END;
  DISPOSE(buf)
END SHA1;

PROCEDURE HexDig(v: LONGINT): CHAR;
BEGIN
  IF v < 10 THEN RETURN CHR(ORD('0') + SYSTEM.L2I(v))
  ELSE RETURN CHR(ORD('A') + SYSTEM.L2I(v) - 10) END
END HexDig;

PROCEDURE SHA1Hex*(s: ARRAY OF CHAR; VAR hex: ARRAY OF CHAR);
VAR d: ARRAY 20 OF CHAR; i: INTEGER; v: LONGINT;
BEGIN
  SHA1(s, d);
  FOR i := 0 TO 19 DO
    v := ORD(d[i]);
    hex[i * 2] := HexDig(v DIV 16);
    hex[i * 2 + 1] := HexDig(v MOD 16)
  END;
  hex[40] := 0X
END SHA1Hex;

END Hash.
