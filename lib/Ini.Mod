MODULE Ini;
(* Lecteur de fichiers de proprietes / .ini, pur Oberon (via Files).
   Format : lignes "cle = valeur", commentaires "#" ou ";", sections "[nom]"
   (les cles d'une section sont prefixees "nom.cle"). Espaces autour de = rognés. *)

IMPORT Files, Strings;

CONST MAXENT = 512; MAXLINE = 512; MAXKEY = 128;

VAR keys, vals: POINTER TO ARRAY OF Strings.StrRef;
    n: INTEGER;

PROCEDURE Trim(VAR s: ARRAY OF CHAR);
VAR i, j, len: INTEGER;
BEGIN
  len := Strings.Len(s);
  i := 0; WHILE (i < len) & ((s[i] = ' ') OR (s[i] = 9X) OR (s[i] = 0DX)) DO INC(i) END;
  j := len - 1; WHILE (j > i) & ((s[j] = ' ') OR (s[j] = 9X) OR (s[j] = 0DX)) DO DEC(j) END;
  IF j >= i THEN
    FOR len := i TO j DO s[len - i] := s[len] END;
    s[j - i + 1] := 0X
  ELSE s[0] := 0X END
END Trim;

PROCEDURE Store(key, val: ARRAY OF CHAR);
VAR k, v: Strings.StrRef;
BEGIN
  IF n >= MAXENT THEN RETURN END;
  NEW(k, Strings.Len(key) + 1); COPY(key, k^);
  NEW(v, Strings.Len(val) + 1); COPY(val, v^);
  keys[n] := k; vals[n] := v; INC(n)
END Store;

PROCEDURE Load*(path: ARRAY OF CHAR): BOOLEAN;
VAR f: Files.File; b, li, i, j, eq: INTEGER;
    line, section, key: ARRAY MAXLINE OF CHAR;
BEGIN
  f := Files.Open(path);
  IF f = NIL THEN RETURN FALSE END;
  NEW(keys, MAXENT); NEW(vals, MAXENT);
  n := 0; section[0] := 0X;
  REPEAT
    li := 0;
    REPEAT
      b := Files.ReadByte(f);
      IF b >= 0 THEN
        IF (b # 10) & (b # 13) THEN
          IF li < MAXLINE - 1 THEN line[li] := CHR(b); INC(li) END
        END
      END
    UNTIL (b < 0) OR (b = 10);
    line[li] := 0X;
    Trim(line);
    IF (line[0] # 0X) & (line[0] # '#') & (line[0] # ';') THEN
      IF (line[0] = '[') & (line[Strings.Len(line) - 1] = ']') THEN
        i := 0;
        WHILE (line[i + 1] # ']') & (i + 1 < Strings.Len(line) - 1) DO
          section[i] := line[i + 1]; INC(i)
        END;
        section[i] := 0X
      ELSE
        eq := Strings.Pos("=", line);   (* index 0-based de '=' *)
        IF eq > 0 THEN
          key[0] := 0X;
          IF section[0] # 0X THEN
            Strings.Append(key, section); Strings.Append(key, ".")
          END;
          j := Strings.Len(key); i := 0;
          WHILE (i < eq) & (j < MAXKEY - 1) DO
            key[j] := line[i]; INC(i); INC(j)
          END;
          key[j] := 0X;
          Trim(key);
          i := eq + 1; WHILE line[i] # 0X DO line[i - eq - 1] := line[i]; INC(i) END; line[i - eq - 1] := 0X;
          Trim(line);
          Store(key, line)
        END
      END
    END
  UNTIL b < 0;
  Files.Close(f);
  RETURN TRUE
END Load;

PROCEDURE Count*(): INTEGER;
BEGIN RETURN n
END Count;

PROCEDURE Get*(key: ARRAY OF CHAR; VAR val: ARRAY OF CHAR): BOOLEAN;
VAR i: INTEGER;
BEGIN
  FOR i := 0 TO n - 1 DO
    IF Strings.Equal(keys[i]^, key) THEN
      COPY(vals[i]^, val);
      RETURN TRUE
    END
  END;
  RETURN FALSE
END Get;

PROCEDURE GetInt*(key: ARRAY OF CHAR; VAR x: INTEGER): BOOLEAN;
VAR v: ARRAY 64 OF CHAR;
BEGIN
  IF Get(key, v) THEN RETURN Strings.StrToInt(v, x) END;
  RETURN FALSE
END GetInt;

PROCEDURE GetBool*(key: ARRAY OF CHAR; VAR b: BOOLEAN): BOOLEAN;
VAR v: ARRAY 64 OF CHAR;
BEGIN
  IF Get(key, v) THEN
    Strings.Upper(v);
    IF Strings.Equal(v, "1") OR Strings.Equal(v, "TRUE") OR Strings.Equal(v, "YES") OR Strings.Equal(v, "ON") THEN b := TRUE; RETURN TRUE END;
    IF Strings.Equal(v, "0") OR Strings.Equal(v, "FALSE") OR Strings.Equal(v, "NO") OR Strings.Equal(v, "OFF") THEN b := FALSE; RETURN TRUE END
  END;
  RETURN FALSE
END GetBool;

(* cle i (0-based) dans dst ; FALSE si hors limites *)
PROCEDURE Key*(i: INTEGER; VAR dst: ARRAY OF CHAR): BOOLEAN;
BEGIN
  IF (i >= 0) & (i < n) THEN COPY(keys[i]^, dst); RETURN TRUE END;
  RETURN FALSE
END Key;

END Ini.
