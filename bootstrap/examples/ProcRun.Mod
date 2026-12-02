MODULE ProcRun;
IMPORT Out, SYSTEM;
(* sous-processus: SYSTEM.RUN / CAPTURE / PIPE — portable Windows (cmd /c) / POSIX (sh -c) *)
VAR out, err: ARRAY 256 OF CHAR;
    in, cmd: ARRAY 512 OF CHAR;
    osb: ARRAY 64 OF CHAR;
    rc: LONGINT; i, j: INTEGER;

PROCEDURE MkCmd(c: ARRAY OF CHAR; VAR dst: ARRAY OF CHAR);
VAR i, j: INTEGER; osb: ARRAY 64 OF CHAR; pre: ARRAY 16 OF CHAR; win: BOOLEAN;
BEGIN
  win := SYSTEM.GETENV("OS", osb) & (osb[0] = CHR(87));  (* "Windows_NT" *)
  j := 0;
  IF win THEN pre := "cmd /c " ELSE pre := "sh -c " END;
  i := 0; WHILE pre[i] # 0X DO dst[j] := pre[i]; INC(i); INC(j) END;
  IF ~win THEN dst[j] := CHR(34); INC(j) END;   (* opening quote for sh -c "..." *)
  i := 0; WHILE c[i] # 0X DO dst[j] := c[i]; INC(i); INC(j) END;
  IF ~win THEN dst[j] := CHR(34); INC(j) END;   (* closing quote *)
  dst[j] := 0X
END MkCmd;

PROCEDURE StripNL(VAR s: ARRAY OF CHAR);
VAR i: INTEGER;
BEGIN
  i := 0; WHILE s[i] # 0X DO
    IF (s[i] = CHR(13)) OR (s[i] = CHR(10)) THEN s[i] := CHR(32) END; INC(i)
  END;
  (* trim trailing spaces *)
  i := 0; WHILE s[i] # 0X DO INC(i) END;
  WHILE (i > 0) & (s[i-1] = CHR(32)) DO DEC(i) END;
  s[i] := 0X
END StripNL;

BEGIN
  MkCmd("exit 3", cmd);
  rc := SYSTEM.RUN(cmd);
  Out.String("rc="); Out.Long(rc, 0); Out.Ln;                          (* rc=3 *)
  MkCmd("echo hello", cmd);
  rc := SYSTEM.CAPTURE(cmd, out, err);
  StripNL(out);
  Out.String("cap="); Out.Long(rc, 0); Out.String(" ["); Out.String(out); Out.String("]"); Out.Ln;  (* cap=0 [hello] *)
  MkCmd("echo oops 1>&2", cmd);
  rc := SYSTEM.CAPTURE(cmd, out, err);
  StripNL(err);
  Out.String("err=["); Out.String(err); Out.String("]"); Out.Ln;       (* err=[oops] *)
  in[0] := CHR(98); in[1] := CHR(10); in[2] := CHR(97); in[3] := CHR(10); in[4] := 0X;  (* "b\na\n" *)
  MkCmd("sort", cmd);
  rc := SYSTEM.PIPE(cmd, in, out, err);
  StripNL(out);
  Out.String("pipe="); Out.Long(rc, 0); Out.String(" ["); Out.String(out); Out.String("]"); Out.Ln  (* pipe=0 [a b] *)
END ProcRun.
