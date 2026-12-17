# Module `Strings` — chaînes de caractères

`lib/Strings.Mod`. Toutes les chaînes sont des `ARRAY OF CHAR` terminées par 0X.

## Procédures exportées

| Signature | Sémantique |
|---|---|
| `Strings.Len(s: ARRAY OF CHAR): INTEGER` | longueur sans le 0X |
| `Strings.Equal(a, b: ARRAY OF CHAR): BOOLEAN` | égalité de contenu |
| `Strings.Compare(a, b: ARRAY OF CHAR): INTEGER` | <0, 0, >0 (ordre lexicographique) |
| `Strings.Append(VAR dst: ARRAY OF CHAR; src: ARRAY OF CHAR)` | concatène (tronque si besoin, 0X final garanti) |
| `Strings.Insert(VAR dst: ARRAY OF CHAR; pos: INTEGER; src: ARRAY OF CHAR)` | insère à `pos` |
| `Strings.IntToStr(x: INTEGER; VAR dst: ARRAY OF CHAR)` | conversion entier → chaîne |
| `Strings.StrToInt(s: ARRAY OF CHAR; VAR x: INTEGER): BOOLEAN` | conversion chaîne → entier, FALSE si invalide |
| `Strings.StrToReal(s: ARRAY OF CHAR; VAR x: REAL): BOOLEAN` | conversion REAL (`-12.5e1` accepté), FALSE si invalide |
| `Strings.Pos(pat, s: ARRAY OF CHAR): INTEGER` | index **0-based** de la 1ère occurrence de `pat` dans `s`, -1 si absent (pat vide → 0) |
| `Strings.Contains(pat, s: ARRAY OF CHAR): BOOLEAN` | `Pos(pat, s) >= 0` |
| `Strings.Sub(s: ARRAY OF CHAR; from, len: INTEGER; VAR dst: ARRAY OF CHAR)` | extrait `len` caractères de `s` depuis `from` (borné, 0X final) |
| `Strings.LTrim` / `RTrim` / `Trim(VAR s: ARRAY OF CHAR)` | supprime les espaces (espace, tab, CR, LF) à gauche / droite / les deux |
| `Strings.Upper` / `Lower(VAR s: ARRAY OF CHAR)` | conversion de casse ASCII de toute la chaîne |
| `Strings.EqualNoCase(a, b: ARRAY OF CHAR): BOOLEAN` | égalité de contenu insensible à la casse |
| `Strings.Replace(VAR s: ARRAY OF CHAR; from, len: INTEGER; repl: ARRAY OF CHAR)` | remplace la plage `[from, from+len)` par `repl` |
| `Strings.Delete(VAR s: ARRAY OF CHAR; from, len: INTEGER)` | supprime la plage `[from, from+len)` |
| `Strings.CharToStr(c: CHAR; VAR dst: ARRAY OF CHAR)` | `dst` = chaîne d'un seul caractère |
| `Strings.Split(s: ARRAY OF CHAR; sep: CHAR): Lists.List` | découpe `s` sur `sep` → liste de `Strings.StrRef` (copies heap, `POINTER TO ARRAY OF CHAR` stockées en `ANY`) ; parties vides conservées |
| `Strings.Join(parts: Lists.List; sep: CHAR; VAR dst: ARRAY OF CHAR)` | joint les `StrRef` de la liste avec `sep` entre elles, dans `dst` (tronqué proprement) |

`Split`/`Join` s'appuient sur `lib/Lists.Mod` (`ANY`). Lire une part : `Lists.Get(l, i, v); p := SYSTEM.VAL(Strings.StrRef, v);` puis `p^[j]` caractère par caractère (piège : `p^` n'est pas passable directement en argument).

## Chausses-trappes

- `dst` doit être assez grand : les écritures sont tronquées proprement (0X final), jamais de dépassement.
- `StrToInt` accepte un signe `-` en tête.

## Exemple

```oberon
MODULE StringsDemo;
IMPORT Out, Strings;
VAR s: ARRAY 64 OF CHAR; n: INTEGER;
BEGIN
  Strings.Append(s, "Hello");       (* s := "Hello" si vide *)
  Strings.Append(s, ", World");
  Out.String(s); Out.Ln;            (* Hello, World *)
  Out.Int(Strings.Len(s), 0); Out.Ln;
  IF Strings.StrToInt("-42", n) THEN Out.Int(n, 0); Out.Ln END  (* -42 *)
END StringsDemo.
```

Exemple complet : `bootstrap/examples/StringsDemo.Mod`.

## Exemple (P0+P1)

`bootstrap/examples/SDemo2.Mod` : `Trim`, `Pos`, `Contains`, `Sub`, `Upper`/`Lower`,
`EqualNoCase`, `Replace`, `Delete`, `StrToReal`, `CharToStr` — validé sur les 8 phases.
`bootstrap/examples/SDemo3.Mod` : `Split`/`Join` (via `Lists`) — validé sur les 8 phases.
