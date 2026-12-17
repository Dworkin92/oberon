MODULE Base64;
(* Encodage/decodage Base64 (RFC 4648), pur Oberon.
   Les donnees sont des ARRAY OF CHAR dont chaque caractere vaut un octet (0..255). *)

VAR ALPHA: ARRAY 65 OF CHAR;  (* alphabet, initialise dans le body (pas de const chaine) *)

PROCEDURE EncLen*(len: INTEGER): INTEGER;
BEGIN RETURN 4 * ((len + 2) DIV 3)
END EncLen;

PROCEDURE Encode*(data: ARRAY OF CHAR; len: INTEGER; VAR out: ARRAY OF CHAR);
VAR i, o, n, b0, b1, b2: INTEGER;
BEGIN
  i := 0; o := 0; n := len;
  WHILE n >= 3 DO
    b0 := ORD(data[i]); b1 := ORD(data[i+1]); b2 := ORD(data[i+2]);
    out[o] := ALPHA[b0 DIV 4]; INC(o);
    out[o] := ALPHA[((b0 MOD 4) * 16) + b1 DIV 16]; INC(o);
    out[o] := ALPHA[((b1 MOD 16) * 4) + b2 DIV 64]; INC(o);
    out[o] := ALPHA[b2 MOD 64]; INC(o);
    INC(i, 3); DEC(n, 3)
  END;
  IF n = 1 THEN
    b0 := ORD(data[i]);
    out[o] := ALPHA[b0 DIV 4]; INC(o);
    out[o] := ALPHA[(b0 MOD 4) * 16]; INC(o);
    out[o] := '='; INC(o);
    out[o] := '='; INC(o)
  ELSIF n = 2 THEN
    b0 := ORD(data[i]); b1 := ORD(data[i+1]);
    out[o] := ALPHA[b0 DIV 4]; INC(o);
    out[o] := ALPHA[((b0 MOD 4) * 16) + b1 DIV 16]; INC(o);
    out[o] := ALPHA[(b1 MOD 16) * 4]; INC(o);
    out[o] := '='; INC(o)
  END;
  out[o] := 0X
END Encode;

PROCEDURE ValOf(c: CHAR): INTEGER;
VAR i: INTEGER;
BEGIN
  i := 0;
  WHILE ALPHA[i] # 0X DO
    IF ALPHA[i] = c THEN RETURN i END;
    INC(i)
  END;
  RETURN -1
END ValOf;

(* retourne le nombre d'octets produits, -1 si entree invalide *)
PROCEDURE Decode*(src: ARRAY OF CHAR; VAR out: ARRAY OF CHAR): INTEGER;
VAR i, o, k, pad: INTEGER; v: ARRAY 4 OF INTEGER; c: CHAR;
BEGIN
  i := 0; o := 0;
  WHILE src[i] # 0X DO
    k := 0; pad := 0;
    WHILE k < 4 DO
      IF i >= LEN(src) THEN RETURN -1 END;
      c := src[i]; INC(i);
      IF c = '=' THEN
        IF k < 2 THEN RETURN -1 END;
        v[k] := 0; INC(k); INC(pad)
      ELSE
        v[k] := ValOf(c);
        IF v[k] < 0 THEN RETURN -1 END;
        INC(k)
      END
    END;
    IF pad > 0 THEN
      IF i < LEN(src) THEN
        IF src[i] # 0X THEN RETURN -1 END   (* '=' uniquement en fin de dernier groupe *)
      END
    END;
    out[o] := CHR((v[0] * 4) + (v[1] DIV 16)); INC(o);
    IF pad < 2 THEN out[o] := CHR(((v[1] MOD 16) * 16) + (v[2] DIV 4)); INC(o) END;
    IF pad < 1 THEN out[o] := CHR(((v[2] MOD 4) * 64) + v[3]); INC(o) END
  END;
  out[o] := 0X;
  RETURN o
END Decode;

BEGIN COPY("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/", ALPHA)
END Base64.
