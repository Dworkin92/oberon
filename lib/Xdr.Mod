MODULE Xdr;
(* XDR (RFC 4506) codec, pure Oberon: big-endian, 4-byte aligned.
   All routines work on a caller buffer with an explicit position,
   so they can encode/decode network messages and binary records alike.

   PutInt/GetInt       32-bit signed int, 4 bytes BE
   PutLong/GetLong     64-bit signed int, 8 bytes BE
   PutReal/GetReal     IEEE-754 double, 8 bytes BE (via SYSTEM.REALBITS/BITSREAL)
   PutBytes/GetBytes   opaque bytes: u32 length + data + zero pad to 4
   PutString/GetString same as bytes over a 0X-terminated char array
   Pad                 number of zero pad bytes to reach a 4-byte boundary *)

IMPORT SYSTEM;

PROCEDURE Pad*(n: INTEGER): INTEGER;
BEGIN RETURN (4 - (n MOD 4)) MOD 4 END Pad;

PROCEDURE PutInt*(VAR buf: ARRAY OF CHAR; VAR pos: INTEGER; v: INTEGER);
VAR x: LONGINT;
BEGIN
  x := v;
  buf[pos] := CHR(SYSTEM.L2I(SYSTEM.BAND(SYSTEM.LSH(x, -24), 255))); INC(pos);
  buf[pos] := CHR(SYSTEM.L2I(SYSTEM.BAND(SYSTEM.LSH(x, -16), 255))); INC(pos);
  buf[pos] := CHR(SYSTEM.L2I(SYSTEM.BAND(SYSTEM.LSH(x, -8), 255))); INC(pos);
  buf[pos] := CHR(SYSTEM.L2I(SYSTEM.BAND(x, 255))); INC(pos)
END PutInt;

PROCEDURE GetInt*(VAR buf: ARRAY OF CHAR; VAR pos: INTEGER): INTEGER;
VAR x: LONGINT;
BEGIN
  x := ORD(buf[pos]);
  x := x*256 + ORD(buf[pos+1]);
  x := x*256 + ORD(buf[pos+2]);
  x := x*256 + ORD(buf[pos+3]);
  pos := pos + 4;
  IF x >= 2147483648 THEN x := x - 4294967296 END;
  RETURN SYSTEM.L2I(x)
END GetInt;

PROCEDURE PutLong*(VAR buf: ARRAY OF CHAR; VAR pos: INTEGER; v: LONGINT);
VAR i: INTEGER;
BEGIN
  i := 7;
  WHILE i >= 0 DO
    buf[pos] := CHR(SYSTEM.L2I(SYSTEM.BAND(SYSTEM.LSH(v, -8*i), 255))); INC(pos); DEC(i)
  END
END PutLong;

PROCEDURE GetLong*(VAR buf: ARRAY OF CHAR; VAR pos: INTEGER): LONGINT;
VAR x: LONGINT; i: INTEGER;
BEGIN
  x := 0;
  FOR i := 0 TO 7 DO x := x*256 + ORD(buf[pos]); INC(pos) END;
  RETURN x
END GetLong;

PROCEDURE PutReal*(VAR buf: ARRAY OF CHAR; VAR pos: INTEGER; r: REAL);
BEGIN PutLong(buf, pos, SYSTEM.REALBITS(r)) END PutReal;

PROCEDURE GetReal*(VAR buf: ARRAY OF CHAR; VAR pos: INTEGER): REAL;
BEGIN RETURN SYSTEM.BITSREAL(GetLong(buf, pos)) END GetReal;

(* opaque bytes: u32 length + data + zero padding to a 4-byte boundary *)
PROCEDURE PutBytes*(VAR buf: ARRAY OF CHAR; VAR pos: INTEGER; VAR b: ARRAY OF CHAR; n: INTEGER);
VAR i, p: INTEGER;
BEGIN
  PutInt(buf, pos, n);
  IF n > LEN(b, 0) THEN n := LEN(b, 0) END;
  FOR i := 0 TO n-1 DO buf[pos] := b[i]; INC(pos) END;
  p := Pad(n);
  FOR i := 0 TO p-1 DO buf[pos] := 0X; INC(pos) END
END PutBytes;

PROCEDURE GetBytes*(VAR buf: ARRAY OF CHAR; VAR pos: INTEGER; VAR b: ARRAY OF CHAR): INTEGER;
VAR n, m, i, p: INTEGER;
BEGIN
  n := GetInt(buf, pos);        (* original length on the wire *)
  m := n;
  IF m > LEN(b, 0) THEN m := LEN(b, 0) END;
  FOR i := 0 TO m-1 DO b[i] := buf[pos]; INC(pos) END;
  p := Pad(n);                  (* skip the zero padding *)
  FOR i := 0 TO p-1 DO INC(pos) END;
  RETURN n
END GetBytes;

PROCEDURE StrLen*(VAR s: ARRAY OF CHAR): INTEGER;
VAR n: INTEGER;
BEGIN
  n := 0;
  WHILE (n < LEN(s, 0)) & (s[n] # 0X) DO INC(n) END;
  RETURN n
END StrLen;

PROCEDURE PutString*(VAR buf: ARRAY OF CHAR; VAR pos: INTEGER; s: ARRAY OF CHAR);
BEGIN PutBytes(buf, pos, s, StrLen(s)) END PutString;

(* reads a length-prefixed string into s (0X-terminated, truncated); returns its length *)
PROCEDURE GetString*(VAR buf: ARRAY OF CHAR; VAR pos: INTEGER; VAR s: ARRAY OF CHAR): INTEGER;
VAR n, i, p, m: INTEGER;
BEGIN
  n := GetInt(buf, pos);
  m := n;
  IF m > LEN(s, 0) - 1 THEN m := LEN(s, 0) - 1 END;
  FOR i := 0 TO m-1 DO s[i] := buf[pos]; INC(pos) END;
  s[m] := 0X;
  p := Pad(n);
  FOR i := 0 TO p-1 DO INC(pos) END;
  RETURN n
END GetString;

END Xdr.
