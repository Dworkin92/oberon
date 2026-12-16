MODULE JsonDemo;
(* 16/12: demo lib/Json — parse + acces + reserialise *)
IMPORT Out, Json, SYSTEM;
VAR v, name, tags, t0: Json.Value; buf: ARRAY 256 OF CHAR;
BEGIN
  v := Json.Parse("{ ""name"": ""Oberon"", ""version"": 7, ""stable"": true, ""tags"": [""vm"", ""compiler"", ""selfhost""], ""pi"": 3.5, ""nothing"": null }");
  IF v = NIL THEN Out.String("parse error"); Out.Ln; HALT(1) END;
  Out.String("kind="); Out.Int(Json.Kind(v), 0); Out.Ln;
  name := Json.Get(v, "name");
  Out.String("name="); Out.String(name.s^); Out.Ln;
  Out.String("version="); Out.Real(Json.Get(v, "version").r, 0); Out.Ln;
  Out.String("stable=");
  IF Json.Get(v, "stable").b THEN Out.String("true") ELSE Out.String("false") END;
  Out.Ln;
  tags := Json.Get(v, "tags");
  Out.String("tags="); Out.Int(Json.Count(tags), 0); Out.String(" first=");
  t0 := Json.Index(tags, 0);
  Out.String(t0.s^); Out.Ln;
  Out.String("missing=");
  IF Json.Get(v, "nope") = NIL THEN Out.String("nil") ELSE Out.String("?") END;
  Out.Ln;
  Json.Stringify(v, buf);
  Out.String("out="); Out.String(buf); Out.Ln;
  IF Json.Parse("{bad json") = NIL THEN Out.String("bad=nil") ELSE Out.String("bad=?") END;
  Out.Ln
END JsonDemo.
