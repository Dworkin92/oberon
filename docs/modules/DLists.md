# Module `DLists` — listes doublement chaînées génériques

`lib/DLists.Mod`. Cellules `ANY` (64 bits) comme `Lists`, chaînage avant/arrière.

## Types exportés

`DList* = POINTER TO DListDesc` (head, tail, n) ; `Proc* = PROCEDURE(VAR v: ANY; i: INTEGER)`.

## Procédures

| Signature | Sémantique |
|---|---|
| `New*(): DList` | liste vide |
| `Append(l, v)` / `Prepend(l, v)` | ajout en queue / en tête |
| `Get(l, i, VAR v): BOOLEAN` | élément d'index `i` (**négatif = depuis la fin**, -1 = dernier) ; parcours par l'extrémité la plus proche |
| `Set(l, i, v): BOOLEAN` | remplace l'élément `i` |
| `Remove(l, i): BOOLEAN` | supprime l'élément `i` (maillon recousu, DISPOSE) |
| `Length(l): INTEGER` | nombre d'éléments |
| `ForEach(l, p)` / `ForEachRev(l, p)` | parcours avant / arrière |
| `Clear(l)` | vide la liste |

Lecture typée : `DLists.Get(l, i, v); x := SYSTEM.VAL(INTEGER, v)`.
Exemple : `bootstrap/examples/DListDemo.Mod`.
