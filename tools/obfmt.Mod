MODULE obfmt;
(* 16/12: obfmt <Module.Mod> — formate le source sur stdout :
   indentation 2 espaces, sauts de ligne structuraux, commentaires conserves.
   Usage shell : obfmt M.Mod > M.fmt.Mod *)

IMPORT Out, OCS, SYSTEM;

VAR inPath: ARRAY 256 OF CHAR;
    lbuf: ARRAY 8192 OF CHAR; llen: INTEGER;
    curInd: INTEGER;    (* indentation courante *)
    lineStart: BOOLEAN; (* lbuf ne contient que l'indentation *)
    started: BOOLEAN;   (* au moins un token emis *)
    prevSym: INTEGER;
    pd: INTEGER;        (* profondeur ( [ *)
    inCase: BOOLEAN;
    stk: ARRAY 64 OF INTEGER; sp: INTEGER;   (* niveaux des blocs ouverts *)

PROCEDURE AppCh(c: CHAR);
BEGIN
  IF llen < LEN(lbuf, 0) - 1 THEN lbuf[llen] := c; INC(llen); lbuf[llen] := 0X END
END AppCh;

PROCEDURE AppStr(s: ARRAY OF CHAR);
VAR i: INTEGER;
BEGIN
  i := 0;
  WHILE (s[i] # 0X) & (llen < LEN(lbuf, 0) - 1) DO lbuf[llen] := s[i]; INC(llen); INC(i) END;
  lbuf[llen] := 0X
END AppStr;

PROCEDURE Flush;
BEGIN
  Out.String(lbuf); Out.Char(CHR(10));
  llen := 0; lbuf[0] := 0X; lineStart := TRUE
END Flush;

PROCEDURE Blank;
BEGIN
  IF started THEN Flush END   (* ligne vide entre declarations *)
END Blank;

PROCEDURE NL(n: INTEGER);
VAR i: INTEGER;
BEGIN
  IF ~lineStart THEN Flush END;
  curInd := n; llen := 0; lbuf[0] := 0X;
  i := 0;
  WHILE i < n * 2 DO AppCh(' '); INC(i) END;
  lineStart := TRUE
END NL;

(* commentaires en attente : chacun sur sa propre ligne *)
PROCEDURE EmitComments;
VAR i: INTEGER;
BEGIN
  IF OCS.ComLen > 0 THEN
    i := 0;
    WHILE (i < OCS.ComLen) & (OCS.Com[i] # 0X) DO
      NL(curInd);
      WHILE (i < OCS.ComLen) & (OCS.Com[i] # 0X) DO AppCh(OCS.Com[i]); INC(i) END;
      lineStart := FALSE; started := TRUE;
      WHILE (i < OCS.ComLen) & (OCS.Com[i] = 0X) DO INC(i) END
    END;
    OCS.ComLen := 0; OCS.Com[0] := 0X
  END
END EmitComments;

PROCEDURE EmitTok;
VAR s: INTEGER;
BEGIN
  s := OCS.sym;
  IF ~lineStart THEN
    IF (s # OCS.S_COMMA) & (s # OCS.S_SEMI) & (s # OCS.S_COLON) &
       (s # OCS.S_RPAREN) & (s # OCS.S_RBRACK) &
       (s # OCS.S_DOT) & (s # OCS.S_DOTDOT) & (s # OCS.S_CARET) &
       ~((s = OCS.S_STAR) & (prevSym = OCS.S_IDENT)) &
       ~((s = OCS.S_LPAREN) & ((prevSym = OCS.S_IDENT) OR (prevSym = OCS.S_STAR))) &
       ~((s = OCS.S_LBRACK) & ((prevSym = OCS.S_IDENT) OR (prevSym = OCS.S_RBRACK) OR (prevSym = OCS.S_RPAREN))) &
       (prevSym # OCS.S_LPAREN) & (prevSym # OCS.S_LBRACK) & (prevSym # OCS.S_DOT) THEN
      AppCh(' ')
    END
  END;
  AppStr(OCS.raw);
  prevSym := s; lineStart := FALSE; started := TRUE
END EmitTok;

PROCEDURE Push;
BEGIN
  IF sp < 64 THEN stk[sp] := curInd; INC(sp) END
END Push;

VAR s: INTEGER;

BEGIN
  IF SYSTEM.ARGC < 1 THEN
    Out.String("usage: obfmt <Module.Mod>  (sortie sur stdout)"); Out.Ln; HALT(2)
  END;
  SYSTEM.ARGV(0, inPath);
  OCS.Open(inPath);
  OCS.KeepCom := TRUE;
  curInd := 0; lineStart := TRUE; started := FALSE;
  prevSym := 0; pd := 0; inCase := FALSE; sp := 0;
  llen := 0; lbuf[0] := 0X;
  WHILE OCS.sym # OCS.S_EOF DO
    EmitComments;
    s := OCS.sym;
    (* sauts de ligne avant *)
    IF s = OCS.S_MODULE THEN
      IF started THEN Blank END; NL(0)
    ELSIF (curInd = 0) & (pd = 0) &
          ((s = OCS.S_IMPORT) OR (s = OCS.S_CONST) OR (s = OCS.S_TYPE) OR
           (s = OCS.S_VAR) OR (s = OCS.S_PROCEDURE)) THEN
      Blank; NL(0)
    ELSIF s = OCS.S_BEGIN THEN
      NL(curInd)
    ELSIF s = OCS.S_CASE THEN
      NL(curInd)
    ELSIF s = OCS.S_END THEN
      IF sp > 0 THEN DEC(sp); curInd := stk[sp] END; NL(curInd)
    ELSIF (s = OCS.S_ELSE) OR (s = OCS.S_ELSIF) THEN
      IF sp > 0 THEN curInd := stk[sp-1] END; NL(curInd)
    ELSIF s = OCS.S_UNTIL THEN
      IF sp > 0 THEN DEC(sp); curInd := stk[sp] END; NL(curInd)
    ELSE
    END;
    EmitTok;
    (* sauts de ligne apres / gestion des blocs *)
    CASE s OF
      OCS.S_BEGIN, OCS.S_RECORD: Push; INC(curInd); NL(curInd)
    | OCS.S_CASE: Push; inCase := TRUE
    | OCS.S_IF, OCS.S_WHILE, OCS.S_FOR: Push
    | OCS.S_REPEAT: Push; INC(curInd); NL(curInd)
    | OCS.S_THEN, OCS.S_DO: INC(curInd); NL(curInd)
    | OCS.S_OF: IF inCase THEN inCase := FALSE; INC(curInd); NL(curInd) END
    | OCS.S_SEMI: IF pd = 0 THEN NL(curInd) END
    | OCS.S_LPAREN, OCS.S_LBRACK: INC(pd)
    | OCS.S_RPAREN, OCS.S_RBRACK: IF pd > 0 THEN DEC(pd) END
    ELSE
    END;
    OCS.Next
  END;
  IF ~lineStart THEN Flush END
END obfmt.
