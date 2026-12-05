MODULE NetDemo;
(* Demo of the builtin module Net (TCP/UDP sockets) + lib/Xdr (XDR codec).
   Everything runs on the loopback interface (127.0.0.1) with ephemeral
   ports, so the output is deterministic. *)
IMPORT Out, SYSTEM, Net, Xdr;

VAR s, ls, c, a, n: LONGINT;
    buf, msg: ARRAY 512 OF CHAR;
    host: ARRAY 64 OF CHAR;
    pos, i, v, rport, glen: INTEGER;
    lv: LONGINT; r: REAL;

BEGIN
  (* --- UDP loopback: send an XDR-encoded record to ourselves --- *)
  s := Net.UDPBind(0);
  pos := 0;
  Xdr.PutInt(buf, pos, 42);
  Xdr.PutLong(buf, pos, 123456789012345);
  Xdr.PutReal(buf, pos, 3.5);
  Xdr.PutString(buf, pos, "bonjour");
  n := Net.SendTo(s, buf, pos, "127.0.0.1", SYSTEM.L2I(Net.GetPort(s)));
  Out.String("udp sent "); Out.Long(n, 0); Out.String(" bytes"); Out.Ln;
  n := Net.RecvFrom(s, msg, LEN(msg, 0), host, rport);
  Out.String("udp recv "); Out.Long(n, 0); Out.String(" bytes from "); Out.String(host); Out.Ln;
  pos := 0;
  v := Xdr.GetInt(msg, pos);
  lv := Xdr.GetLong(msg, pos);
  r := Xdr.GetReal(msg, pos);
  glen := Xdr.GetString(msg, pos, buf);
  Out.String("xdr: i="); Out.Int(v, 0);
  Out.String(" l="); Out.Long(lv, 0);
  Out.String(" r="); Out.Real(r, 10);
  Out.String(" s="); Out.String(buf); Out.String(" (len="); Out.Int(glen, 0); Out.String(")"); Out.Ln;
  Net.Close(s);

  (* --- TCP loopback: listen, connect to ourselves, exchange a message --- *)
  ls := Net.TCPListen(0);
  c := Net.TCPConnect("127.0.0.1", SYSTEM.L2I(Net.GetPort(ls)));
  a := Net.TCPAccept(ls);
  pos := 0;
  Xdr.PutString(buf, pos, "hello tcp");
  Xdr.PutInt(buf, pos, -7);
  n := Net.Send(c, buf, pos);
  Out.String("tcp sent "); Out.Long(n, 0); Out.String(" bytes"); Out.Ln;
  n := Net.Recv(a, msg, LEN(msg, 0));
  pos := 0;
  glen := Xdr.GetString(msg, pos, buf);
  v := Xdr.GetInt(msg, pos);
  Out.String("tcp recv "); Out.Long(n, 0); Out.String(" bytes: s="); Out.String(buf);
  Out.String(" (len="); Out.Int(glen, 0); Out.String(") i="); Out.Int(v, 0); Out.Ln;
  Net.Close(c); Net.Close(a); Net.Close(ls)
END NetDemo.
