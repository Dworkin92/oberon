# Organisation de la mémoire dans Oberon (notre implémentation)

Tout passe par des **cellules de 64 bits** (`Cell = int64_t`, `bootstrap/src/ob.h`).
Une **adresse** est une cellule dont l'octet de poids fort porte un tag (`ob.h:59-75`) :

| Tag | Région | 56 bits bas |
|---|---|---|
| `0x00` `TAG_STACK` | pile des valeurs | index dans `stack[]` |
| `0x01` `TAG_GLOBAL` | variable globale | `gid` (8 bits) + offset (48 bits) — gid **absolu** |
| `0x02` `TAG_HEAP` | objet du tas | index dans `heap[]` (`MK_HEAP_ADDR` / `HEAP_IDX`) |
| `0x03` `TAG_PROC` | valeur procédurale | `gid` (8 bits) + n° de proc (32 bits) |

`NIL = 0`. Une cellule peut aussi contenir une valeur simple (`INTEGER`/`LONGINT`/`REAL` en bits,
`CHAR`, `BOOLEAN`, ensemble 31 bits) — le tag distingue les adresses des valeurs, ce qui rend le
GC mark-sweep **précis** possible côté C.

## Les régions de la machine (`VM` dans `bootstrap/src/rt.h:30-46`)

```
┌────────────────────────────────────────────────────────────┐
│ code      bytecode .obc : 1 octet par cellule (opcode +   │
│           opérandes inline). En threaded code (VM.Mod), le │
│           slot opcode contient directement la valeur proc  │
│           du handler.                                     │
├────────────────────────────────────────────────────────────┤
│ globals   un segment continu par module chargé             │
│           (VMMod.globals[globalSize]) ; les variables      │
│           globales tableau = réf tas vers le segment       │
├────────────────────────────────────────────────────────────┤
│ strRefs   pool de chaînes : une réf tas par littéral,      │
│           allouée au chargement (racine du GC)           │
├────────────────────────────────────────────────────────────┤
│ stack     pile des valeurs (valeurs + adresses de pile)   │
│           capacité initiale 65536 cellules, configurable  │
│           (voir §5), croissance x2 à la demande            │
├────────────────────────────────────────────────────────────┤
│ frames    pile des appels : Frame = {mod, proc, pc, base,  │
│           slink, extra, cref} ; base = début des params/   │
│           locaux DANS stack[] ; slink = lien statique       │
│           (procédures imbriquées), extra/cref = closures     │
├────────────────────────────────────────────────────────────┤
│ heap      tas : free-list first-fit + découpe              │
│           (bloc libre = [0, taille, suivant]), sinon bump │
│           dans la capacité courante, x2 si plein.        │
│           cellule 0 réservée : réf 0 = NIL                │
└────────────────────────────────────────────────────────────┘
```

### En-têtes des objets du tas
- **tableau** : `[-ndim, dims..., total, gtype, données...]` (`gtype` = id global du type, pour le GC)
- **record** : `[tag, payload, champs...]` — `tag` = id runtime global mappé vers le `Type` (`gTagType`)
- **closure** : `[CLOSURE_TAG, gid, proc, nframes, (nlocals, cellules...) par frame capturée]`
- **FileDesc** : tag réservé `FILE_TAG` (handle OS en `LONGINT`)
- les champs record de type tableau occupent `n × ElemCells(T)` cellules **inline** dans le payload

## Appel de procédure
`OP_CALL` pousse une `Frame` (pc retour, `base = sp - nparams`, `slink` = frame de la déclaration
englobante) puis avance `sp` de `nlocals` : params et locaux vivent dans `stack[base..]`.
`OP_RET` restaure. L'adressage des variables globales est absolu (`TAG_GLOBAL(gid, off)`).
Les procédures imbriquées lisent les niveaux supérieurs via la chaîne des `slink` ; une valeur
procédurale capturant des frames (`OP_PROCVAL` avec steps) devient une **closure** (snapshot tas),
matérialisée à `OP_CALLP` et réécrite au `OP_RET`.

## Format du fichier `.obc` (« OBC7 », version 1)
nom du module, imports, taille des globales, types, procs (la proc 0 = corps du module est
toujours créée en premier), pool de chaînes, puis le code de chaque proc. Au chargement : segments
globaux alloués, chaînes copiées sur le tas, tableaux globaux alloués, corps des modules exécutés
(imports d'abord, module principal en dernier).

## GC (06/12, raffiné 10/12)
Mark-sweep **précis** côté C (`vmGC` dans `rt.c`) : racines = pile des valeurs, `frames[].cref`,
globales de chaque module, pools de chaînes ; traçage via `gTypes`/`gTagType` avec table latérale
`blkSize[]` (taille réelle des blocs). Le sweep **ne coalesce pas** (testé : cela désynchonise la
marche des blocs). Seuil `gcNext` = `2*vivant + 1024` sur les gros tas (≥ 64k cellules) pour ne pas
balayer O(tas) à chaque allocation ; petit tas : GC à chaque `findFree` manquant (tas au plus juste).
Côté VM.Mod (tas invité), GC **conservateur** (`VmGC`) : toute cellule ressemblant à une réf valide
est racine potentielle (`IsObjH` valide l'index candidat), GC à chaque `findFree` manquant (pas de
seuil : le conservateur sur-estime le vivant).

## Limites et réglages (§5)
| Ressource | Défaut | Réglage | Croissance |
|---|---|---|---|
| tas (heap) | 8192 cellules | `OBERON_HEAP` (K/M/G) > `<app>.props` `heap=` > `oberon.props` | x2 dynamique (C et VM.Mod), max 64M |
| pile des valeurs (stack) | 65536 cellules | `OBERON_STACK` > `<app>.props` `stack=` > `oberon.props` | x2 dynamique (`push` en C, `GrowStack` en VM.Mod), max 16M (VM.Mod) |
| frames | 1024 (C, x2) / 256 fixe (VM.Mod) | — | C : x2 ; VM.Mod : limite fixe |
| code / globals (VM.Mod) | 2M / 256k cellules (statiques) | — | — |

Précédence générale : **variable d'environnement > fichier `<app>.props` (à côté du `<app>.obc`)
> `oberon.props` (CWD puis `$OBERON_HOME`) > défaut codé en dur**.
Lecture côté Oberon : `SYSTEM.HEAPCAP()` (id 100), `SYSTEM.STACKCAP()` (id 116, 10/12),
`SYSTEM.GC()` (id 115, force un GC et retourne `heapUsed`). Diagnostic : `OBERON_NOGC=1`
désactive le déclenchement auto du GC (mesures seulement).

## Spécificités VM.Mod (VM écrite en Oberon, `selfhost/VM.Mod`)
La VM invité a son propre tas (`heap`/`blk`/`gcmark`/`gcw` = tableaux ouverts alloués avec
`NEW(..., heapCap)`, `heapCap` lu par `HeapFloor()`), sa propre pile (`stack: StackArr`,
`stackCap` lu par `StackFloor()`, croissance par `GrowStack` — 10/12), son propre pool de code
threadé. **Chausse-trappe** : jamais de grand tableau en *local* d'une procédure hot — chaque `Out.*`
du programme invité passait par `CallBuiltin` dont les tampons 8192 étaient des locaux, ce qui
allouait ~33k cellules sur le tas *hôte* par instruction et déclenchait un GC hôte complet
(corrigé 10/12 : tampons promus en globales).
