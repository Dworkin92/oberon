# Module `Exceptions` — codes d'exceptions

`lib/Exceptions.Mod`. Constantes exportées, miroirs des codes C (`EX_*` dans `bootstrap/src/ob.h`).

| Constante | Valeur | Levée automatiquement par |
|---|---|---|
| `Other*` | 0 | erreur runtime non catégorisée |
| `Index*` | 1 | index de tableau hors limites, élément d'ensemble hors limites, BYTE hors 0..255 |
| `Nil*` | 2 | déréférencement de NIL, appel de procédure NIL, LEN/COPY sur NIL |
| `DivZero*` | 3 | division ou modulo par zéro |
| `Case*` | 4 | (réservé) |
| `IO*` | 5 | (réservé) erreur fichier |
| `Assert*` | 6 | (réservé) |
| `Type*` | 7 | type guard failed (`WITH`/CASE de type) |
| `User*` | 100 | libre — `RAISE` explicite (codes >= 100 conseillés) |

## Utilisation

```oberon
IMPORT Exceptions, SYSTEM, Out;
TRY
  ...
CATCH e DO
  Out.Int(SYSTEM.VAL(INTEGER, e), 0)   (* le code *)
END
```

`RAISE expr` accepte n'importe quelle valeur sur une cellule (code `INTEGER`, message chaîne,
pointeur…) ; `RAISE` seul dans un `CATCH` relance l'exception courante.

Exemples : `bootstrap/examples/TryRaise.Mod`, `bootstrap/examples/TryCatch.Mod`.
