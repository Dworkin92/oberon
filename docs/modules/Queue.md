# Module `Queue` — file FIFO générique

`lib/Queue.Mod`. Cellules `ANY`, entrée par la queue, sortie par la tête.

| Signature | Sémantique |
|---|---|
| `New*(): Queue` | file vide |
| `Enqueue(q, v)` | enfile |
| `Dequeue(q, VAR v): BOOLEAN` | défile (FALSE si vide) |
| `Peek(q, VAR v): BOOLEAN` | lit la tête sans défiler |
| `Length(q): INTEGER` / `Empty(q): BOOLEAN` / `Clear(q)` | taille / vide / vide la file |

Exemple : `bootstrap/examples/QueueDemo.Mod`.
