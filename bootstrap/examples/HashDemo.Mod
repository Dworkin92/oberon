MODULE HashDemo;
IMPORT Hash, Out;

VAR hex: ARRAY 41 OF CHAR;
BEGIN
  Out.String("fnv(abc)="); Out.Long(Hash.FNV1a64("abc"), 0); Out.Ln;
  Out.String("fnv()="); Out.Long(Hash.FNV1a64(""), 0); Out.Ln;
  Hash.SHA1Hex("abc", hex);
  Out.String("sha1(abc)="); Out.String(hex); Out.Ln;
  Hash.SHA1Hex("", hex);
  Out.String("sha1()="); Out.String(hex); Out.Ln;
  Hash.SHA1Hex("The quick brown fox jumps over the lazy dog", hex);
  Out.String("sha1(fox)="); Out.String(hex); Out.Ln
END HashDemo.
