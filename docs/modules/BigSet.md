# Module `BigSet` — ensembles d'entiers de taille quelconque

`lib/BigSet.Mod`. Lève la limite du `SET` Oberon-07 (31 éléments max, un mot 32
bits) : un `BigSet` est un objet tas, tableau de mots `LONGINT` de 64 bits
(64 éléments par mot), à croissance automatique. Les éléments sont des `LONGINT >= 0`.

## Types exportés

```oberon
TYPE BigSet* = POINTER TO BigSetDesc;   (* opaque: words + n *)
     IterProc* = PROCEDURE(e: LONGINT);
```

## Procédures exportées

| Signature | Sémantique |
|---|---|
| `BigSet.New(): BigSet` | ensemble vide |
| `BigSet.Incl(VAR s: BigSet; e: LONGINT)` | ajoute `e` (croissance auto) |
| `BigSet.Excl(VAR s: BigSet; e: LONGINT)` | retire `e` |
| `BigSet.Member(s: BigSet; e: LONGINT): BOOLEAN` | test d'appartenance |
| `BigSet.Empty(s: BigSet): BOOLEAN` | ensemble vide ? |
| `BigSet.Card(s: BigSet): LONGINT` | cardinalité (popcount) |
| `BigSet.Union(a, b: BigSet): BigSet` | `a + b` (nouveau set) |
| `BigSet.Inter(a, b: BigSet): BigSet` | `a * b` |
| `BigSet.Diff(a, b: BigSet): BigSet` | `a - b` |
| `BigSet.Subset(a, b: BigSet): BOOLEAN` | `a <= b` |
| `BigSet.Equal(a, b: BigSet): BOOLEAN` | `a = b` |
| `BigSet.ForEach(s: BigSet; p: IterProc)` | itère les éléments en ordre croissant |
| `BigSet.Clear(VAR s: BigSet)` | vide (libère le tableau) |

## Chausses-trappes

- `Union`/`Inter`/`Diff` **retournent un nouvel ensemble** (pas d'aliasing possible).
- Éléments négatifs ignorés (`Incl`/`Excl`) ou `FALSE` (`Member`).
- Le tableau de mots est tracé par le GC via le record `BigSetDesc` ✓ — un `BigSet` rooté garde ses données.

## Exemple — crible d'Ératosthène (jusqu'à 10 000, 1229 premiers)

```oberon
MODULE SetDemo;
IMPORT Out, BigSet;
TYPE BS = BigSet.BigSet;
CONST N = 10000;
VAR primes: BS; i, j: LONGINT;
BEGIN
  primes := BigSet.New();
  i := 2;
  WHILE i < N DO BigSet.Incl(primes, i); i := i + 1 END;
  i := 2;
  WHILE i * i < N DO
    IF BigSet.Member(primes, i) THEN
      j := 2 * i;
      WHILE j < N DO BigSet.Excl(primes, j); j := j + i END
    END;
    i := i + 1
  END;
  Out.String("primes<"); Out.Int(N, 0); Out.String("=");
  Out.Long(BigSet.Card(primes), 0); Out.Ln  (* 1229 *)
END SetDemo.
```

Exemple complet testé : `bootstrap/examples/SetDemo.Mod` (petites opérations
union/diff/sous-ensemble + crible N=10000 → 1229 premiers, `9973` premier,
`9990` non, `Clear` → vide ; testé sur toutes les phases de `run_tests.sh`).
N = 100000 (9592 premiers) fonctionne aussi, instantané sur la VM C.
