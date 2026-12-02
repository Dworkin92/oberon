MODULE HeapGrow;
IMPORT Out, SYSTEM;
TYPE OA = ARRAY OF LONGINT;
     P = POINTER TO OA;
VAR p: P;
BEGIN
  Out.String("cap0="); Out.Long(SYSTEM.HEAPCAP(), 0); Out.Ln;
  NEW(p, 200000);
  p^[199999] := 42;
  Out.String("cap1="); Out.Long(SYSTEM.HEAPCAP(), 0); Out.Ln;
  Out.Long(p^[199999], 0); Out.Ln
END HeapGrow.
