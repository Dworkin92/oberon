# Module `Sqlite` — accès SQLite3 via FFI

`lib/Sqlite.Mod`. Charge `sqlite3.dll` (Windows, à côté de l'exe ou chemin absolu)
ou `libsqlite3.so` (Linux) via `SYSTEM.LOADLIB`. Handles passées en `LONGINT`.

## Constantes

`SQLITE_OK = 0`, `SQLITE_ROW = 100`, `SQLITE_DONE = 101` (et autres codes dans le source).

## Procédures exportées

| Signature | Sémantique |
|---|---|
| `Sqlite.Open(path: ARRAY OF CHAR; VAR db: LONGINT): INTEGER` | ouvre/crée la base, code retour SQLITE_* |
| `Sqlite.Close(VAR db: LONGINT)` | ferme |
| `Sqlite.Exec(db: LONGINT; sql: ARRAY OF CHAR): INTEGER` | exécute un SQL sans résultat |
| `Sqlite.Prepare(db: LONGINT; sql: ARRAY OF CHAR; VAR st: LONGINT): INTEGER` | compile un SELECT |
| `Sqlite.Step(st: LONGINT): INTEGER` | avance : `SQLITE_ROW` (100) ou `SQLITE_DONE` (101) |
| `Sqlite.ColumnInt(st: LONGINT; i: INTEGER): LONGINT` | valeur de la colonne i (ligne courante) |
| `Sqlite.ColumnText(st: LONGINT; i: INTEGER; VAR buf: ARRAY OF CHAR)` | idem, texte |
| `Sqlite.ColumnCount(st: LONGINT): INTEGER` | nb de colonnes du résultat |
| `Sqlite.Finalize(st: LONGINT)` | libère le statement |
| `Sqlite.Errmsg(db: LONGINT; VAR buf: ARRAY OF CHAR)` | dernier message d'erreur |

## Exemple

```oberon
MODULE SqlDemo;
IMPORT Out, Sqlite, SYSTEM;
VAR db, st: LONGINT; rc: INTEGER; buf: ARRAY 128 OF CHAR;
BEGIN
  rc := Sqlite.Open("test.db", db);
  rc := Sqlite.Exec(db, "CREATE TABLE IF NOT EXISTS t(n INTEGER); INSERT INTO t VALUES (42)");
  rc := Sqlite.Prepare(db, "SELECT n FROM t", st);
  WHILE Sqlite.Step(st) = 100 DO
    Out.Long(Sqlite.ColumnInt(st, 0), 0); Out.Ln     (* 42 *)
  END;
  Sqlite.Finalize(st);
  Sqlite.Close(db)
END SqlDemo.
```

Exemple complet : `bootstrap/examples/SqlDemo.Mod` (testé sous Windows et WSL2).
Voir [SYSTEM.md](SYSTEM.md) / [FFI.md](../FFI.md) pour le mécanisme FFI sous-jacent.
