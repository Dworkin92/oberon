# Module `In` — entrée standard

Builtin. Lit stdin (binaire pour `In.Byte`). Les procédures de lecture bloquent
tant qu'il n'y a pas de donnée (stdin bufferisé ligne par ligne en mode texte).

## Procédures exportées

| Signature | Sémantique |
|---|---|
| `In.Int(VAR x: INTEGER)` | lit un entier |
| `In.Real(VAR x: REAL)` | lit un réel |
| `In.Char(VAR c: CHAR)` | lit un caractère |
| `In.Line(VAR s: ARRAY OF CHAR)` | lit une ligne entière (sans le LF, 0X final) |
| `In.Byte(VAR b: INTEGER)` | lit un octet brut ; `b = -1` à la fin de l'entrée (ext) |

## Exemple

```oberon
MODULE Echo;
IMPORT In, Out;
VAR c: INTEGER;
BEGIN
  WHILE In.Byte(c) # -1 DO Out.Byte(c) END   (* copie stdin -> stdout, octet par octet *)
END Echo.
```

Exemples complets : `bootstrap/examples/Echo.Mod` (écho d'octets),
`bootstrap/examples/Bytes.Mod` (I/O binaire). Voir aussi [Out.md](Out.md), [Files.md](Files.md).
