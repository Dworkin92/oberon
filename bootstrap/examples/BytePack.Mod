MODULE BytePack;
IMPORT Out;
VAR b: BYTE; i: INTEGER; r: REAL; n: INTEGER;
BEGIN
  b := 65; Out.Int(b, 0); Out.String(" "); Out.Char(CHR(b)); Out.Ln;
  i := 300; b := i MOD 256; (* no trap: MOD gives 0..255 *) Out.Int(b, 0); Out.Ln;
  r := 3.0; n := 4; PACK(r, n); Out.Real(r, 10); Out.Ln;   (* 3.0 * 2^4 = 48.0 *)
  UNPK(r, n); Out.Real(r, 10); Out.String(" x 2^"); Out.Int(n, 0); Out.Ln; (* 1.5 x 2^5 *)
  b := 255; Out.Int(b, 0); Out.Ln
END BytePack.
