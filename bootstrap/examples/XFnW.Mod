MODULE XFnW;
IMPORT XFnF, Out;
BEGIN
  Out.Int(XFnF.Get().v, 0); Out.Ln;
  Out.Int(XFnF.GetP(5)^.v, 0); Out.Ln
END XFnW.
