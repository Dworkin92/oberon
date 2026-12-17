# Module `Random` — générateur pseudo-aléatoire

`lib/Random.Mod` (pur Oberon). **splitmix64** (Steele & Allen), état `LONGINT` 64 bits,
déterministe : `Seed(s)` fixe toute la séquence (utile pour les tests reproductibles).

## Procédures exportées

| Signature | Sémantique |
|---|---|
| `Seed(s: LONGINT)` | fixe la graine (un tour de chauffe interne mélange `s`) |
| `Next(): LONGINT` | prochain entier 64 bits |
| `Range(lo, hi: INTEGER): INTEGER` | entier uniforme dans `[lo, hi]` (31 bits, `lo` si `hi < lo`) |
| `Real(): REAL` | réel uniforme dans `[0, 1)` |

## Notes

- Au chargement, le module s'initialise avec `SYSTEM.TIME()` (graine horloge) ;
  appelez `Seed(...)` pour une séquence reproductible.
- Les constantes splitmix64 sont en **décimal signé** : les littéraux hex ≥ 2^63 sont
  clampés par `strtoll` côté lexer.
- Vérifié contre une implémentation Python de référence (`examples/RandomDemo.Mod`,
  `Seed(42)` → `5864683652738197768, 5759809023142143725, 1646464030987699098`).

## Exemple

```oberon
IMPORT Random, Out;
BEGIN
  Random.Seed(42);
  Out.Int(Random.Range(1, 6), 0); Out.Ln   (* dé truqué *)
END.
```

## Voir aussi

- [Dates.md](Dates.md) (`SYSTEM.TIME` pour la graine par défaut)
