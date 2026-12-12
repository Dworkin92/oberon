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
