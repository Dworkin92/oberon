MODULE obdoc;
(* 16/12: obdoc <Module.Mod> — genere sur stdout le markdown de l'API exportee
   (constantes, types, variables, procedures marquees '*').
   Parcourt les tokens via OCS (lexer autonome en Oberon). *)

IMPORT Out, OCS, SYSTEM, Strings;

VAR path: ARRAY 256 OF CHAR;
    modName: ARRAY 64 OF CHAR;
    depth: INTEGER;        (* profondeur BEGIN/RECORD/CASE *)
    procState: INTEGER;    (* >0 : dans les declarations d'une procedure (avant son BEGIN) *)
    section: INTEGER;      (* 0 ou S_CONST/S_TYPE/S_VAR : section en cours de lecture *)
    decl: ARRAY 8192 OF CHAR; dlen: INTEGER;
    prevSym: INTEGER;
    nConst, nType, nVar, nProc: INTEGER;
    secC, secT, secV, secP: BOOLEAN;

PROCEDURE AppCh(VAR b: ARRAY OF CHAR; VAR k: INTEGER; c: CHAR);
BEGIN
  IF k < LEN(b, 0) - 1 THEN b[k] := c; INC(k); b[k] := 0X END
END AppCh;

PROCEDURE AppStr(VAR b: ARRAY OF CHAR; VAR k: INTEGER; s: ARRAY OF CHAR);
VAR i: INTEGER;
BEGIN
  i := 0;
  WHILE (s[i] # 0X) & (k < LEN(b, 0) - 1) DO b[k] := s[i]; INC(k); INC(i) END;
  b[k] := 0X
END AppStr;

(* texte du token courant *)
PROCEDURE TokText(VAR b: ARRAY OF CHAR; VAR k: INTEGER);
VAR sn: ARRAY 32 OF CHAR; tmp: ARRAY 32 OF CHAR;
BEGIN
  CASE OCS.sym OF
    OCS.S_IDENT: AppStr(b, k, OCS.name)
  | OCS.S_STRING: AppCh(b, k, '"'); AppStr(b, k, OCS.sval); AppCh(b, k, '"')
  | OCS.S_INT: Strings.IntToStr(SYSTEM.VAL(INTEGER, OCS.ival), tmp); AppStr(b, k, tmp)
  | OCS.S_REAL: AppStr(b, k, "<real>")
  | OCS.S_CHAR: AppCh(b, k, 27X); AppCh(b, k, CHR(OCS.cval)); AppCh(b, k, 27X)
  ELSE
      OCS.SymName(OCS.sym, sn);
      AppStr(b, k, sn)
  END
END TokText;

(* ajoute le token courant a decl avec les regles d'espacement (style formate) *)
PROCEDURE AppTok;
BEGIN
  IF dlen > 0 THEN
    IF (OCS.sym # OCS.S_COMMA) & (OCS.sym # OCS.S_SEMI) & (OCS.sym # OCS.S_COLON) &
       (OCS.sym # OCS.S_RPAREN) & (OCS.sym # OCS.S_RBRACK) &
       (OCS.sym # OCS.S_DOT) & (OCS.sym # OCS.S_DOTDOT) & (OCS.sym # OCS.S_CARET) &
       ~((OCS.sym = OCS.S_STAR) & (prevSym = OCS.S_IDENT)) &
       ~((OCS.sym = OCS.S_LPAREN) & ((prevSym = OCS.S_IDENT) OR (prevSym = OCS.S_STAR))) &
       (prevSym # OCS.S_LPAREN) & (prevSym # OCS.S_LBRACK) & (prevSym # OCS.S_DOT) THEN
      AppCh(decl, dlen, ' ')
    END
  END;
  TokText(decl, dlen);
  prevSym := OCS.sym
END AppTok;

(* consomme jusqu'au S_SEMI de profondeur 0 (parens/crochets/record) en capturant dans decl *)
PROCEDURE CaptureDecl;
VAR pd, rd: INTEGER;
BEGIN
  dlen := 0; decl[0] := 0X; prevSym := 0;
  pd := 0; rd := 0;
  WHILE OCS.sym # OCS.S_EOF DO
    IF (OCS.sym = OCS.S_SEMI) & (pd <= 0) & (rd <= 0) THEN OCS.Next; RETURN END;
    AppTok;
    CASE OCS.sym OF
      OCS.S_LPAREN, OCS.S_LBRACK: INC(pd)
    | OCS.S_RPAREN, OCS.S_RBRACK: DEC(pd)
    | OCS.S_RECORD: INC(rd)
    | OCS.S_END: IF rd > 0 THEN DEC(rd) END
    ELSE
    END;
    OCS.Next
  END
END CaptureDecl;

(* la declaration capturee est-elle exportee ? cherche '*' apres le nom
   (1er mot si c'est un mot-cle de section, 2e mot sinon) *)
PROCEDURE IsExported(): BOOLEAN;
VAR i, w1: INTEGER; tmp: ARRAY 16 OF CHAR;
BEGIN
  i := 0;
  WHILE (decl[i] = ' ') DO INC(i) END;
  w1 := i;
  WHILE (decl[i] # 0X) & (decl[i] # ' ') & (decl[i] # '*') DO INC(i) END;
  (* tmp = premier mot *)
  Strings.Sub(decl, w1, i - w1, tmp);
  IF Strings.Equal(tmp, "CONST") OR Strings.Equal(tmp, "TYPE") OR
     Strings.Equal(tmp, "VAR") OR Strings.Equal(tmp, "PROCEDURE") THEN
    WHILE (decl[i] = ' ') DO INC(i) END;
    WHILE (decl[i] # 0X) & (decl[i] # ' ') & (decl[i] # '*') DO INC(i) END
  END;
  WHILE (decl[i] = ' ') DO INC(i) END;
  RETURN decl[i] = '*'
END IsExported;

PROCEDURE Emit(VAR done: BOOLEAN; VAR count: INTEGER; title: ARRAY OF CHAR);
BEGIN
  IF ~done THEN
    Out.String("## "); Out.String(title); Out.Ln; Out.Ln;
    done := TRUE
  END;
  INC(count);
  Out.String("- `"); Out.String(decl); Out.String("`"); Out.Ln
END Emit;

VAR kw: INTEGER;

BEGIN
  IF SYSTEM.ARGC < 1 THEN
    Out.String("usage: obdoc <Module.Mod>"); Out.Ln; HALT(2)
  END;
  SYSTEM.ARGV(0, path);
  OCS.Open(path);
  depth := 0; procState := 0; section := 0;
  secC := FALSE; secT := FALSE; secV := FALSE; secP := FALSE;
  nConst := 0; nType := 0; nVar := 0; nProc := 0;
  modName[0] := 0X;
  WHILE OCS.sym # OCS.S_EOF DO
    IF (depth = 0) & (procState = 0) THEN
      IF OCS.sym = OCS.S_MODULE THEN
        OCS.Next;
        dlen := 0; AppStr(modName, dlen, OCS.name);
        Out.String("# Module `"); Out.String(modName); Out.String("`"); Out.Ln; Out.Ln
      ELSIF (OCS.sym = OCS.S_CONST) OR (OCS.sym = OCS.S_TYPE) OR (OCS.sym = OCS.S_VAR) THEN
        section := OCS.sym;
        kw := OCS.sym;
        CaptureDecl;
        IF IsExported() THEN
          IF kw = OCS.S_CONST THEN Emit(secC, nConst, "Constantes exportees")
          ELSIF kw = OCS.S_TYPE THEN Emit(secT, nType, "Types exportes")
          ELSE Emit(secV, nVar, "Variables exportees")
          END
        END
      ELSIF OCS.sym = OCS.S_PROCEDURE THEN
        section := 0;
        CaptureDecl;
        IF IsExported() THEN Emit(secP, nProc, "Procedures exportees") END;
        procState := 1
      ELSIF (section # 0) & (OCS.sym = OCS.S_IDENT) THEN
        kw := section;
        CaptureDecl;
        IF IsExported() THEN
          IF kw = OCS.S_CONST THEN Emit(secC, nConst, "Constantes exportees")
          ELSIF kw = OCS.S_TYPE THEN Emit(secT, nType, "Types exportes")
          ELSE Emit(secV, nVar, "Variables exportees")
          END
        END
      ELSIF OCS.sym = OCS.S_BEGIN THEN
        section := 0; INC(depth)
      ELSE
        OCS.Next
      END
    ELSE
      CASE OCS.sym OF
        OCS.S_BEGIN: IF procState > 0 THEN DEC(procState) END; INC(depth)
      | OCS.S_RECORD, OCS.S_CASE: INC(depth)
      | OCS.S_END: IF depth > 0 THEN DEC(depth) END
      | OCS.S_PROCEDURE: IF depth = 0 THEN INC(procState) END
      ELSE
      END;
      OCS.Next
    END
  END;
  IF (nConst + nType + nVar + nProc) = 0 THEN
    Out.String("(aucune declaration exportee)"); Out.Ln
  END
END obdoc.
