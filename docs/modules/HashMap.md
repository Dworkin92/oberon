# Module `HashMap` — table de hachage clé/valeur générique

`lib/HashMap.Mod`. Clés et valeurs sont des cellules **`ANY`**. Le hash et
l'égalité sont fournis par l'utilisateur (types procéduraux) ; des implémentations
par défaut sont fournies pour les entiers/pointeurs (identité) et les chaînes
(contenu). Chaînage dans un tableau de buckets, rehash ×2 quand `count >= n`.

## Types exportés

```oberon
TYPE HashProc* = PROCEDURE(VAR k: ANY): LONGINT;
     EqProc*   = PROCEDURE(VAR a, b: ANY): BOOLEAN;
     Map*      = POINTER TO MapDesc;        (* opaque *)
     IterProc* = PROCEDURE(VAR k, v: ANY);
```

## Procédures exportées

| Signature | Sémantique |
|---|---|
| `HashMap.New(n: INTEGER; hash: HashProc; eq: EqProc): Map` | nouvelle map (n min 8) |
| `HashMap.Put(m: Map; k, v: ANY)` | insère ou écrase |
| `HashMap.Get(m: Map; VAR k: ANY; VAR v: ANY): BOOLEAN` | cherche ; `v` renseignée si TRUE |
| `HashMap.Delete(m: Map; VAR k: ANY): BOOLEAN` | supprime |
| `HashMap.Count(m: Map): INTEGER` | nombre de entrées |
| `HashMap.ForEach(m: Map; p: IterProc)` | itère (ordre = buckets, déterministe) |
| `HashMap.DefaultHash(VAR k: ANY): LONGINT` | hash de la cellule (identité) |
| `HashMap.DefaultEq(VAR a, b: ANY): BOOLEAN` | `a = b` |
| `HashMap.StrHash(VAR k: ANY): LONGINT` | hash du **contenu** d'une chaîne |
| `HashMap.StrEq(VAR a, b: ANY): BOOLEAN` | égalité de chaînes |

## Chausses-trappes

- **Clé chaîne** : passer `StrHash`/`StrEq`, pas les défauts (sinon identité de pointeur, deux chaînes égales ne matcheront pas).
- Ne pas appeler une proc via un champ record (`m.hash(k)` non supporté) : copier dans une variable locale d'abord.
- Le hash doit être **positif mod n** : les helpers gèrent le signe ; un hash custom doit retourner une valeur telle que `h MOD n` soit gérable (le module ajoute `n` si négatif).
- Les clés/valeurs `ANY` contenant des pointeurs sont tracées par le GC via les entrées.

## Exemple

```oberon
MODULE MapDemo;
IMPORT Out, HashMap, SYSTEM;
VAR m: HashMap.Map; v, k: ANY;
BEGIN
  m := HashMap.New(8, HashMap.StrHash, HashMap.StrEq);
  HashMap.Put(m, "un", 1);
  HashMap.Put(m, "deux", 2);
  k := "deux";
  IF HashMap.Get(m, k, v) THEN Out.Int(SYSTEM.VAL(INTEGER, v), 0) END;  (* 2 *)
  Out.Ln
END MapDemo.
```

Exemple complet : `bootstrap/examples/MapDemo.Mod` (clés string + clés entières,
suppression, ForEach). Voir aussi [Lists.md](Lists.md).
