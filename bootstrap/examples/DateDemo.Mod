MODULE DateDemo;
IMPORT Dates, Out;

VAR d, e: Dates.Date; s: ARRAY 32 OF CHAR; t: LONGINT; ok: BOOLEAN;

PROCEDURE Show(t: LONGINT);
BEGIN
  Dates.FromUnix(t, d);
  Dates.ToString(d, s);
  Out.String(s); Out.String(" dow="); Out.Int(d.dayOfWeek, 0); Out.Ln
END Show;

BEGIN
  Show(0);           (* 1970-01-01 00:00:00, jeudi  *)
  Show(951782400);    (* 2000-02-29 00:00:00, mardi  *)
  Show(2147483647);  (* 2038-01-19 03:14:07, mardi  *)
  Show(-86400);      (* 1969-12-31 00:00:00, mercredi *)
  (* aller-retour ToUnix/FromUnix *)
  Dates.FromUnix(2147483647, d); t := Dates.ToUnix(d);
  Out.String("roundtrip="); Out.Long(t, 0); Out.Ln;
  (* AddDays : 2000-02-29 + 1 jour = 2000-03-01 *)
  Dates.FromUnix(951782400, d); Dates.AddDays(d, 1);
  Dates.ToString(d, s); Out.String("+1d="); Out.String(s); Out.Ln;
  (* DiffDays *)
  Dates.FromUnix(951782400, d); Dates.FromUnix(0, e);
  Out.String("diffdays="); Out.Long(Dates.DiffDays(d, e), 0); Out.Ln;
  (* annees bissextiles *)
  Out.String("leap 1900="); IF Dates.IsLeap(1900) THEN Out.String("T") ELSE Out.String("F") END;
  Out.String(" 2000="); IF Dates.IsLeap(2000) THEN Out.String("T") ELSE Out.String("F") END;
  Out.String(" 2024="); IF Dates.IsLeap(2024) THEN Out.String("T") ELSE Out.String("F") END; Out.Ln;
  Out.String("feb2024="); Out.Int(Dates.DaysInMonth(2024, 2), 0);
  Out.String(" feb2023="); Out.Int(Dates.DaysInMonth(2023, 2), 0); Out.Ln;
  (* Parse + ToString + jour de la semaine *)
  ok := Dates.Parse("2026-12-16 17:05:09", d);
  Dates.ToString(d, s);
  Out.String("parse ok="); IF ok THEN Out.String("T") ELSE Out.String("F") END;
  Out.String(" -> "); Out.String(s); Out.String(" dow="); Out.Int(d.dayOfWeek, 0);
  Dates.DayName(d.dayOfWeek, s); Out.String(" "); Out.String(s); Out.Ln;
  ok := Dates.Parse("2026-02-30 10:00:00", d);
  Out.String("bad date ok="); IF ok THEN Out.String("T") ELSE Out.String("F") END; Out.Ln;
  (* heure locale : offset +1h sur t=0 *)
  Dates.SetLocalOffset(1); Dates.Local(0, d);
  Dates.ToString(d, s); Out.String("local+1="); Out.String(s); Out.Ln;
  Dates.SetLocalOffset(0)
END DateDemo.
