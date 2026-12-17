# Module `Dates` — dates et heures

`lib/Dates.Mod` (pur Oberon). Calendrier grégorien proleptique, base Unix
1970-01-01 00:00:00 UTC, calculs en `LONGINT` (valide bien au-delà de 2038).
Algorithmes de conversion jour ↔ civil de H. Hinnant.

## Type exporté

```oberon
TYPE
  Date* = RECORD
    year, month, day, hour, minute, second: INTEGER;
    dayOfWeek: INTEGER  (* 0 = dimanche .. 6 = samedi *)
  END;
```

## Variable exportée

| Variable | Rôle |
|---|---|
| `Dates.localOffsetHours: INTEGER` | offset local vs UTC en heures (0 = UTC, ex. 1 pour CET hiver, 2 pour CEST été). Modifiée via `SetLocalOffset`. |

## Procédures exportées

| Signature | Sémantique |
|---|---|
| `IsLeap(y: INTEGER): BOOLEAN` | année bissextile (règle grégorienne) |
| `DaysInMonth(y, m: INTEGER): INTEGER` | 28/29/30/31 (0 si mois invalide) |
| `DaysFromCivil(y, m, d: INTEGER): LONGINT` | jours depuis 1970-01-01 (négatif avant) |
| `CivilFromDays(z: LONGINT; VAR y, m, d: INTEGER)` | inverse de `DaysFromCivil` |
| `DayOfWeekFromDays(days: LONGINT): INTEGER` | 0=dimanche..6=samedi |
| `FromUnix(t: LONGINT; VAR d: Date)` | décompose un temps Unix (secondes, **UTC**) |
| `ToUnix(VAR d: Date): LONGINT` | temps Unix de la date (les champs heure sont pris en compte) |
| `Local(t: LONGINT; VAR d: Date)` | comme `FromUnix` mais avec `+ localOffsetHours` |
| `Now(VAR d: Date)` | date/heure courante locale (`SYSTEM.TIME()` + offset) |
| `SetLocalOffset(h: INTEGER)` | règle l'offset local (heures) |
| `AddDays(VAR d: Date; n: INTEGER)` | ajoute `n` jours (négatif = recule), met à jour `dayOfWeek` |
| `DiffDays(VAR a, b: Date): LONGINT` | `a - b` en jours |
| `ToString(VAR d: Date; VAR s: ARRAY OF CHAR)` | format `"YYYY-MM-DD HH:MM:SS"` (zéro-padding) |
| `Parse(s: ARRAY OF CHAR; VAR d: Date): BOOLEAN` | parse `"YYYY-MM-DD"` ou `"YYYY-MM-DD HH:MM:SS"` ; FALSE si invalide (ex. 30 février) |
| `DayName(dow: INTEGER; VAR s: ARRAY OF CHAR)` | nom court anglais (`"Sun"`..`"Sat"`) |

## Chausses-trappes

- Les paramètres record sont passés en `VAR` (les records en valeur ne sont pas
  supportés comme paramètres).
- `FromUnix`/`ToUnix` travaillent en **UTC** ; l'heure locale n'est que
  `localOffsetHours` (pas de base de fuseaux horaires, pas de DST automatique).
- `SYSTEM.TIME()` (nouveau builtin, 16/12) retourne le temps Unix en secondes
  (`LONGINT`) ; `SYSTEM.TICKS()` reste l'horloge process en millisecondes.

## Exemple

Voir `bootstrap/examples/DateDemo.Mod` (valeurs de référence vérifiées :
`0` → jeudi 1970-01-01, `951782400` → 2000-02-29, `2147483647` → 2038-01-19
03:14:07, aller-retour `ToUnix`, `AddDays`, `Parse`/`ToString`…).

```oberon
MODULE Demo;
IMPORT Dates, Out;
VAR d: Dates.Date; s: ARRAY 32 OF CHAR;
BEGIN
  Dates.Now(d);
  Dates.ToString(d, s);
  Out.String(s); Out.Ln
END Demo.
```

## Voir aussi

- [SYSTEM.md](SYSTEM.md) (`TIME`, `TICKS`)
- [Files.md](Files.md) (horodatage de fichiers via `Files.Length`/`Pos`…)
