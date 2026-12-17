MODULE IniDemo;
IMPORT Files, Ini, Out;

VAR f: Files.File; v: ARRAY 64 OF CHAR; x: INTEGER; b: BOOLEAN; k: ARRAY 64 OF CHAR; i: INTEGER;

BEGIN
  (* cree un fichier de test *)
  f := Files.Create("tests/out/inidemo.props");
  Files.Write(f, "# commentaire", 12); Files.WriteByte(f, 10);
  Files.Write(f, "; autre commentaire", 18); Files.WriteByte(f, 10);
  Files.Write(f, "name = Oberon", 14); Files.WriteByte(f, 10);
  Files.Write(f, "version = 7", 11); Files.WriteByte(f, 10);
  Files.Write(f, "[server]", 8); Files.WriteByte(f, 10);
  Files.Write(f, "host = localhost", 16); Files.WriteByte(f, 10);
  Files.Write(f, "port=8080", 9); Files.WriteByte(f, 10);
  Files.Write(f, "debug = true", 12); Files.WriteByte(f, 10);
  Files.Close(f);

  IF Ini.Load("tests/out/inidemo.props") THEN
    Out.String("loaded count="); Out.Int(Ini.Count(), 0); Out.Ln;
    IF Ini.Get("name", v) THEN Out.String("name="); Out.String(v); Out.Ln END;
    IF Ini.GetInt("version", x) THEN Out.String("version="); Out.Int(x, 0); Out.Ln END;
    IF Ini.Get("server.host", v) THEN Out.String("host="); Out.String(v); Out.Ln END;
    IF Ini.GetInt("server.port", x) THEN Out.String("port="); Out.Int(x, 0); Out.Ln END;
    IF Ini.GetBool("server.debug", b) THEN
      Out.String("debug="); IF b THEN Out.String("T") ELSE Out.String("F") END; Out.Ln
    END;
    IF Ini.Get("missing", v) THEN Out.String("missing=T") ELSE Out.String("missing=F") END; Out.Ln;
    Out.String("keys:");
    FOR i := 0 TO Ini.Count() - 1 DO
      IF Ini.Key(i, k) THEN Out.String(" "); Out.String(k) END
    END;
    Out.Ln;
    IF Ini.Load("tests/out/nexiste.pas") THEN Out.String("bad=T") ELSE Out.String("bad=F") END; Out.Ln
  ELSE Out.String("load failed"); Out.Ln END
END IniDemo.
