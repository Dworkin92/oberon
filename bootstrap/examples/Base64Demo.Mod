MODULE Base64Demo;
IMPORT Base64, Out;

VAR enc: ARRAY 64 OF CHAR; dec: ARRAY 64 OF CHAR; bin: ARRAY 8 OF CHAR; n: INTEGER;

BEGIN
  Base64.Encode("Hello, Oberon!", 14, enc);
  Out.String("enc1="); Out.String(enc); Out.Ln;
  n := Base64.Decode(enc, dec);
  Out.String("dec1="); Out.String(dec); Out.String(" n="); Out.Int(n, 0); Out.Ln;
  Base64.Encode("Hi", 2, enc);
  Out.String("enc2="); Out.String(enc); Out.Ln;
  Base64.Encode("A", 1, enc);
  Out.String("enc3="); Out.String(enc); Out.Ln;
  (* octets binaires 00 FF 10 -> AP8Q *)
  bin[0] := 0X; bin[1] := CHR(255); bin[2] := CHR(16);
  Base64.Encode(bin, 3, enc);
  Out.String("enc4="); Out.String(enc); Out.Ln;
  n := Base64.Decode(enc, dec);
  Out.String("dec4 n="); Out.Int(n, 0);
  Out.String(" b0="); Out.Int(ORD(dec[0]), 0);
  Out.String(" b1="); Out.Int(ORD(dec[1]), 0);
  Out.String(" b2="); Out.Int(ORD(dec[2]), 0); Out.Ln;
  n := Base64.Decode("!!!", dec);
  Out.String("bad n="); Out.Int(n, 0); Out.Ln
END Base64Demo.
