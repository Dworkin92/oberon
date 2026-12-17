MODULE Dates;
(* Calendrier gregorien proleptique (algorithmes de H. Hinnant), base Unix
   1970-01-01 00:00:00 UTC. Conversions en LONGINT (valide au-dela de 2038).
   Les conversions pures sont en UTC ; l'heure locale s'obtient via
   localOffsetHours (ex. 1 pour l'heure d'hiver en France metropolitaine). *)

IMPORT SYSTEM;

TYPE
  Date* = RECORD
    year, month, day, hour, minute, second: INTEGER;
    dayOfWeek: INTEGER  (* 0 = dimanche .. 6 = samedi *)
  END;

VAR localOffsetHours*: INTEGER;  (* offset local vs UTC en heures ; 0 = UTC *)

CONST SecPerMin = 60; SecPerHour = 3600; SecPerDay = 86400;

PROCEDURE IsLeap*(y: INTEGER): BOOLEAN;
BEGIN RETURN (y MOD 4 = 0) & ((y MOD 100 # 0) OR (y MOD 400 = 0))
END IsLeap;

PROCEDURE DaysInMonth*(y, m: INTEGER): INTEGER;
BEGIN
  CASE m OF
    1, 3, 5, 7, 8, 10, 12: RETURN 31
  | 4, 6, 9, 11: RETURN 30
  | 2: IF IsLeap(y) THEN RETURN 29 ELSE RETURN 28 END
  ELSE RETURN 0
  END
END DaysInMonth;

(* nombre de jours depuis 1970-01-01 (negatif avant) *)
PROCEDURE DaysFromCivil*(y, m, d: INTEGER): LONGINT;
VAR yy, era, yoe, mp, doy, doe: LONGINT;
BEGIN
  yy := y; IF m <= 2 THEN yy := yy - 1 END;
  era := yy DIV 400;
  yoe := yy - era * 400;                                   (* [0, 399] *)
  IF m > 2 THEN mp := m - 3 ELSE mp := m + 9 END;
  doy := (153 * mp + 2) DIV 5 + d - 1;                      (* [0, 365] *)
  doe := yoe * 365 + yoe DIV 4 - yoe DIV 100 + doy;        (* [0, 146096] *)
  RETURN era * 146097 + doe - 719468
END DaysFromCivil;

PROCEDURE CivilFromDays*(z0: LONGINT; VAR y, m, d: INTEGER);
VAR z, era, doe, yoe, doy, mp: LONGINT;
BEGIN
  z := z0 + 719468;
  era := z DIV 146097;
  doe := z - era * 146097;                                  (* [0, 146096] *)
  yoe := (doe - doe DIV 1460 + doe DIV 36524 - doe DIV 146096) DIV 365;  (* [0, 399] *)
  doy := doe - (365 * yoe + yoe DIV 4 - yoe DIV 100);      (* [0, 365] *)
  mp := (5 * doy + 2) DIV 153;                             (* [0, 11] *)
  d := SYSTEM.L2I(doy - (153 * mp + 2) DIV 5 + 1);          (* [1, 31] *)
  IF mp < 10 THEN m := SYSTEM.L2I(mp + 3) ELSE m := SYSTEM.L2I(mp - 9) END;
  y := SYSTEM.L2I(yoe + era * 400);
  IF m <= 2 THEN y := y + 1 END
END CivilFromDays;

(* 0 = dimanche .. 6 = samedi ; 1970-01-01 etait un jeudi (4) *)
PROCEDURE DayOfWeekFromDays*(days: LONGINT): INTEGER;
BEGIN RETURN SYSTEM.L2I((days + 4) MOD 7)
END DayOfWeekFromDays;

(* decomposition UTC d'un temps Unix (secondes) *)
PROCEDURE FromUnix*(t: LONGINT; VAR d: Date);
VAR days, secs: LONGINT;
BEGIN
  days := t DIV SecPerDay;
  secs := t MOD SecPerDay;
  CivilFromDays(days, d.year, d.month, d.day);
  d.hour := SYSTEM.L2I(secs DIV SecPerHour);
  secs := secs MOD SecPerHour;
  d.minute := SYSTEM.L2I(secs DIV SecPerMin);
  d.second := SYSTEM.L2I(secs MOD SecPerMin);
  d.dayOfWeek := DayOfWeekFromDays(days)
END FromUnix;

PROCEDURE ToUnix*(VAR d: Date): LONGINT;
BEGIN
  RETURN DaysFromCivil(d.year, d.month, d.day) * SecPerDay
       + d.hour * SecPerHour + d.minute * SecPerMin + d.second
END ToUnix;

(* heure locale : UTC + localOffsetHours *)
PROCEDURE Local*(t: LONGINT; VAR d: Date);
BEGIN FromUnix(t + localOffsetHours * SecPerHour, d)
END Local;

PROCEDURE Now*(VAR d: Date);
BEGIN Local(SYSTEM.TIME(), d)
END Now;

PROCEDURE SetLocalOffset*(h: INTEGER);
BEGIN localOffsetHours := h
END SetLocalOffset;

PROCEDURE AddDays*(VAR d: Date; n: INTEGER);
VAR days: LONGINT;
BEGIN
  days := DaysFromCivil(d.year, d.month, d.day) + n;
  CivilFromDays(days, d.year, d.month, d.day);
  d.dayOfWeek := DayOfWeekFromDays(days)
END AddDays;

PROCEDURE DiffDays*(VAR a, b: Date): LONGINT;
BEGIN RETURN DaysFromCivil(a.year, a.month, a.day) - DaysFromCivil(b.year, b.month, b.day)
END DiffDays;

PROCEDURE Put2(VAR s: ARRAY OF CHAR; VAR i: INTEGER; v: INTEGER);
BEGIN
  s[i] := CHR(ORD('0') + v DIV 10); INC(i);
  s[i] := CHR(ORD('0') + v MOD 10); INC(i)
END Put2;

PROCEDURE Put4(VAR s: ARRAY OF CHAR; VAR i: INTEGER; v: INTEGER);
BEGIN Put2(s, i, v DIV 100); Put2(s, i, v MOD 100)
END Put4;

(* format "YYYY-MM-DD HH:MM:SS" *)
PROCEDURE ToString*(VAR d: Date; VAR s: ARRAY OF CHAR);
VAR i: INTEGER;
BEGIN
  i := 0;
  Put4(s, i, d.year); s[i] := '-'; INC(i);
  Put2(s, i, d.month); s[i] := '-'; INC(i);
  Put2(s, i, d.day); s[i] := ' '; INC(i);
  Put2(s, i, d.hour); s[i] := ':'; INC(i);
  Put2(s, i, d.minute); s[i] := ':'; INC(i);
  Put2(s, i, d.second);
  s[i] := 0X
END ToString;

PROCEDURE Digit(c: CHAR): INTEGER;
BEGIN
  IF (c >= '0') & (c <= '9') THEN RETURN ORD(c) - ORD('0') ELSE RETURN -1 END
END Digit;

PROCEDURE GetN(s: ARRAY OF CHAR; VAR i: INTEGER; n: INTEGER): INTEGER;
VAR v, k, dg: INTEGER;
BEGIN
  v := 0;
  FOR k := 0 TO n - 1 DO
    IF i < LEN(s) THEN dg := Digit(s[i]) ELSE dg := -1 END;
    INC(i);
    IF dg >= 0 THEN v := v * 10 + dg ELSE v := -1 END
  END;
  RETURN v
END GetN;

(* parse "YYYY-MM-DD" ou "YYYY-MM-DD HH:MM:SS" ; retourne FALSE si invalide *)
PROCEDURE Parse*(s: ARRAY OF CHAR; VAR d: Date): BOOLEAN;
VAR i, y, mo, dd, h, mi, se: INTEGER;
BEGIN
  i := 0;
  y := GetN(s, i, 4);
  IF (i >= LEN(s)) OR (s[i] # '-') THEN RETURN FALSE END; INC(i);
  mo := GetN(s, i, 2);
  IF (i >= LEN(s)) OR (s[i] # '-') THEN RETURN FALSE END; INC(i);
  dd := GetN(s, i, 2);
  h := 0; mi := 0; se := 0;
  IF i < LEN(s) THEN
    IF s[i] # 0X THEN
      IF s[i] # ' ' THEN RETURN FALSE END; INC(i);
      h := GetN(s, i, 2);
      IF (i >= LEN(s)) OR (s[i] # ':') THEN RETURN FALSE END; INC(i);
      mi := GetN(s, i, 2);
      IF (i >= LEN(s)) OR (s[i] # ':') THEN RETURN FALSE END; INC(i);
      se := GetN(s, i, 2)
    END
  END;
  IF (y < 0) OR (mo < 1) OR (mo > 12) OR (dd < 1) OR (dd > DaysInMonth(y, mo))
     OR (h < 0) OR (h > 23) OR (mi < 0) OR (mi > 59) OR (se < 0) OR (se > 59)
  THEN RETURN FALSE END;
  d.year := y; d.month := mo; d.day := dd;
  d.hour := h; d.minute := mi; d.second := se;
  d.dayOfWeek := DayOfWeekFromDays(DaysFromCivil(y, mo, dd));
  RETURN TRUE
END Parse;

PROCEDURE DayName*(dow: INTEGER; VAR s: ARRAY OF CHAR);
BEGIN
  CASE dow OF
    0: COPY("Sun", s)
  | 1: COPY("Mon", s)
  | 2: COPY("Tue", s)
  | 3: COPY("Wed", s)
  | 4: COPY("Thu", s)
  | 5: COPY("Fri", s)
  | 6: COPY("Sat", s)
  ELSE COPY("???", s)
  END
END DayName;

BEGIN localOffsetHours := 0
END Dates.
