# Module `Lists` — listes chaînées génériques

`lib/Lists.Mod` (précompilé dans `build/lib`). Les éléments sont des cellules
**`ANY`** (64 bits) : on y met n'importe quelle valeur ; lecture typée par
`SYSTEM.VAL(T, v)`. Les refs heap dans un `ANY` sont tracées par le GC.

## Types exportés

```oberon
TYPE List* = POINTER TO ListDesc;          (* opaque: head, tail, n *)
     Proc* = PROCEDURE(VAR v: ANY; i: INTEGER);
```

## Procédures exportées

| Signature | Sémantique |
|---|---|
| `Lists.New(): List` | liste vide |
| `Lists.Append(l: List; v: ANY)` | ajoute en queue |
| `Lists.Prepend(l: List; v: ANY)` | ajoute en tête |
| `Lists.Get(l: List; i: INTEGER; VAR v: ANY): BOOLEAN` | élément i (0-based), FALSE si hors plage |
| `Lists.Set(l: List; i: INTEGER; v: ANY): BOOLEAN` | remplace l'élément i |
| `Lists.Remove(l: List; i: INTEGER): BOOLEAN` | supprime l'élément i (DISPOSE du nœud) |
| `Lists.Length(l: List): INTEGER` | nombre d'éléments |
| `Lists.ForEach(l: List; p: Proc)` | appelle `p(v, i)` pour chaque élément |
| `Lists.Clear(l: List)` | vide la liste (libère tous les nœuds) |

## Chausses-trappes

- `Get`/`Set`/`Remove` sont en O(n) (liste chaînée).
- Un élément `ANY` contenant un pointeur doit rester atteignable : le GC le trace via le nœud (champ `ANY` = TK_ANY tracé comme pointeur).

## Exemple

```oberon
MODULE ListDemo;
IMPORT Out, Lists, SYSTEM;
VAR l: Lists.List; v: ANY; i: INTEGER;

PROCEDURE Show(VAR v: ANY; i: INTEGER);
BEGIN Out.Int(i, 0); Out.String("="); Out.Int(SYSTEM.VAL(INTEGER, v), 0); Out.String(" ") END Show;

BEGIN
  l := Lists.New();
  FOR i := 1 TO 5 DO Lists.Append(l, i * 10) END;
  Lists.ForEach(l, Show); Out.Ln;          (* 0=10 1=20 2=30 3=40 4=50 *)
  Lists.Get(l, 2, v);
  Out.Int(SYSTEM.VAL(INTEGER, v), 0); Out.Ln (* 30 *)
END ListDemo.
```

Exemple complet : `bootstrap/examples/ListDemo.Mod` (testé sur les 8 phases).
Voir aussi [HashMap.md](HashMap.md).
