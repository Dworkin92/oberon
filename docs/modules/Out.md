# Module `Out` — sortie standard

Builtin (pas de .obc à charger). Écrit sur stdout (mode binaire pour `Out.Byte`).

## Procédures exportées

| Signature | Sémantique |
|---|---|
| `Out.Int(x: INTEGER; w: INTEGER)` | entier, largeur mini `w` (espaces à gauche) |
| `Out.Long(x: LONGINT; w: INTEGER)` | idem, 64 bits (ext) |
| `Out.Real(x: REAL; w: INTEGER)` | réel en notation fixe |
| `Out.Char(c: CHAR)` | un caractère |
| `Out.String(s: ARRAY OF CHAR)` | chaîne (jusqu'au 0X) |
| `Out.Byte(b: INTEGER)` | un octet brut 0..255 (ext) |
| `Out.Ln` | retour à la ligne (appel aussi accepté sans parenthèses : `Out.Ln`) |

## Exemple

```oberon
MODULE Hello;
IMPORT Out;
BEGIN
  Out.String("Hello, World!"); Out.Ln;
  Out.Int(42, 5); Out.String(" "); Out.Long(1234567890123, 0); Out.Ln
END Hello.
```

Exemple complet : `bootstrap/examples/Hello.Mod`. Voir aussi [In.md](In.md).
