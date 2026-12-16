# Module `Stack` — pile LIFO générique

`lib/Stack.Mod`. Cellules `ANY`, sommet en tête de liste chaînée.

| Signature | Sémantique |
|---|---|
| `New*(): Stack` | pile vide |
| `Push(s, v)` | empile |
| `Pop(s, VAR v): BOOLEAN` | dépile (FALSE si vide) |
| `Peek(s, VAR v): BOOLEAN` | lit le sommet sans dépiler |
| `Length(s): INTEGER` / `Empty(s): BOOLEAN` / `Clear(s)` | taille / vide / vide la pile |

Exemple : `bootstrap/examples/StackDemo.Mod`.
