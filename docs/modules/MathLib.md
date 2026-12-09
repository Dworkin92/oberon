# Module `MathLib` — arithmétique (exemple d'import/export)

`lib/MathLib.Mod`. Petit module d'exemple montrant la déclaration `IMPORT MathLib` +
l'export `*`.

## Procédures exportées

| Signature | Sémantique |
|---|---|
| `MathLib.Square(x: INTEGER): INTEGER` | `x * x` |
| `MathLib.GCD(a, b: INTEGER): INTEGER` | PGCD (algorithme d'Euclide) |
| `MathLib.SumTo(n: INTEGER): INTEGER` | 1 + 2 + … + n |
| `MathLib.SumArr(a: ARRAY OF INTEGER): INTEGER` | somme des éléments |

## Exemple

```oberon
MODULE UseMath;
IMPORT Out, MathLib;
BEGIN
  Out.Int(MathLib.Square(7), 0); Out.Ln;      (* 49 *)
  Out.Int(MathLib.GCD(48, 36), 0); Out.Ln     (* 12 *)
END UseMath.
```

Exemple complet : `bootstrap/examples/UseMath.Mod`.
