MODULE ProcRun;
IMPORT Out, SYSTEM;
VAR out, err: ARRAY 256 OF CHAR; in: ARRAY 64 OF CHAR;
    rc: LONGINT; i: INTEGER;
BEGIN
  rc := SYSTEM.RUN("cmd /c exit 3");
  Out.String("rc="); Out.Long(rc, 0); Out.Ln;
  rc := SYSTEM.CAPTURE("cmd /c echo hello", out, err);
  i := 0; WHILE (out[i] # 0X) & (out[i] # CHR(10)) & (out[i] # CHR(13)) DO INC(i) END; out[i] := 0X;
  Out.String("cap="); Out.Long(rc, 0); Out.String(" ["); Out.String(out); Out.String("]"); Out.Ln;
  rc := SYSTEM.CAPTURE("cmd /c echo oops 1>&2", out, err);
  i := 0; WHILE (err[i] # 0X) & (err[i] # CHR(10)) & (err[i] # CHR(13)) DO INC(i) END; err[i] := 0X;
  Out.String("err=["); Out.String(err); Out.String("]"); Out.Ln;
  in[0] := CHR(98); in[1] := CHR(10); in[2] := CHR(97); in[3] := CHR(10); in[4] := 0X;
  rc := SYSTEM.PIPE("cmd /c sort", in, out, err);
  i := 0; WHILE out[i] # 0X DO
    IF (out[i] = CHR(13)) OR (out[i] = CHR(10)) THEN out[i] := CHR(32) END; INC(i)
  END;
  Out.String("pipe="); Out.Long(rc, 0); Out.String(" ["); Out.String(out); Out.String("]"); Out.Ln
END ProcRun.
