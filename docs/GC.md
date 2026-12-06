# GC — garbage collector précis à refs taguées (design, 06/12/2026)

> État actuel : **pas de GC**. Tas = free-list first-fit + découpe (`rt.c:108`,
> `VM.freeHead`). `NEW` alloue, `DISPOSE` remet le bloc dans la free-list (et met le
> pointeur à NIL). Conséquences : tout `NEW` sans `DISPOSE` fuit, les cycles de
> pointeurs fuient irrémédiablement, et le tas ne fait que croître (×2, plancher
> `OBERON_HEAP`/`*.props`, plafond `MAXHEAP` = 64 M cellules).

## 1. Représentation actuelle (le nœud du problème)

Une cellule = `int64` banale. Une **référence de tas y est stockée comme un index brut**
(ex. `42` = objet en `heap[42]`) ; le tag `0x02` n'est ajouté qu'au moment de
l'adressage (`MK_HEAP_ADDR`, `OP_TO_ADDR` vm.c:176, `OP_ELEM_ADDR` vm.c:363).
`NIL = 0` (la cellule 0 du tas est réservée).

Conséquence : à l'exécution, on **ne peut pas distinguer** un pointeur d'un LONGINT
dans une cellule → un GC mark-sweep « naïf » devrait deviner (GC conservateur,
fuites par excès mais sûr) ou changer la représentation.

## 2. Option retenue : refs taguées partout (GC précis)

**Règle** : une cellule qui contient une référence de tas contient
toujours `MK_HEAP_ADDR(idx)` = `0x02<<56 | idx`. `NIL` reste `0`.
Le tag est *déjà* dans le haut de l'octet de poids fort, donc aucun bit de donnée
n'est perdu (les index de tas tiennent en 56 bits).

Le format `.obc` ne change **pas** (les tags sont une représentation runtime, pas
sérialisée) : bytecode stage-0, VM.Mod et OC.Mod restent compatibles au niveau
fichier ; seules les strates runtime changent, chacune de façon autonome.

### Points de contact (à passer en tagué / à détaguer)

| endroit | rôle |
|---|---|
| `OP_CONST_S` (vm.c:144) | pousse `strRefs[s]` → pousser la version taguée |
| `OP_NEW`, `OP_NEW_DYN`, `OP_ALLOC_ARRAY` | résultat = ref taguée |
| `OP_TO_ADDR` | actuellement *ajoute* le tag → devient identité (ou strip) |
| `OP_LOAD_AT` / `OP_STORE_AT` / `OP_ELEM_ADDR` | déréférencent → doivent stripper le tag avant d'indexer `heap[]` |
| `OP_LEN`, `OP_ISTYPE`, `OP_CHECKTYPE`, `OP_DISPOSE` | consomment une ref → strip |
| `rt.c` : `rtNew`, `allocArrayObj`, `rtNewDyn`, `rtDispose`, `heapObjSize`, builtins `Files/CAPTURE/Net/…` (`refToStr`, `refToBuf`, `strToArray`, `memRead/Write`) | strip en entrée, tag en sortie |
| `Frame.cref` (closures, `OP_CALLP`) | stocké comme cellule → tagué, et **racine** pour le GC |
| `ob2c.c` (C généré) | même ops en C linéaire → mêmes ajustements |
| `selfhost/VM.Mod` | idem en Oberon (heap, `MemRead/MemWrite`, handlers `H_OP_*`) |
| `selfhost/OC.Mod` | émet le bytecode (inchangé) ; mais ses propres structures runtime si GC en Oberon |
| `SYSTEM.ADR/GET/PUT/VAL` | `ADR` d'une variable heap retourne déjà une adresse taguée — cohérent ; `VAL(T,x)` inchangé |

Règle simple : **"tagué en cellule, brut dans `heap[]`"** — on strippe au moment
d'utiliser l'index, on tague au moment de stocker une ref dans une cellule.

## 3. Marquage précis : il faut typer les objets du tas

Pour tracer un objet, il faut savoir où sont ses champs pointeurs :

- **Record heap** : header `[rtTag, payload…]` — `rtTag` → descripteur de type
  (`LoadedModule.types[]`) → champs `Field{offset, type}` → on sait quels offsets
  sont des `TK_POINTER` (ou des records/tableaux inline contenant des pointeurs).
- **Tableau** : header actuel `[-ndim, dims…, total, data…]` — **pas de type**.
  → **Ajouter le `typeIdx` dans le header** des tableaux : `[-ndim, dims…, total, typeIdx, data…]`
  (décalage de `hdr` de +1 ; `typeElemCells`/`ElemCells` déjà connus).
  Le type élément dit si les éléments sont des pointeurs/records à suivre.
- **Closure** : `CLOSURE_TAG` + frames capturées → cellules à scanner comme des
  cellules banales (elles peuvent contenir des refs taguées).

Les descripteurs de types sont **déjà chargés** (`LoadedModule.types`, sérialisés
dans le `.obc`, relus par `vmLoadMem` et par VM.Mod) : le tracé précis est donc
possible sans info externe. VM.Mod peut même implémenter son GC en Oberon pur
(pour son tas invité), puisqu'il a les types.

## 4. Algorithme : mark-sweep, racines explicites

Racines (`vm` + modules) :
- `stack[0 .. sp)` — pile d'évaluation + locales des frames actives ;
- `frames[0 .. fp)` — `slink`, et `cref` (closure) ;
- `globals` de chaque `VMMod` (`mods[m]->globals[0 .. globalSize)`) ;
- `strRefs` de chaque `VMMod` (pool de chaînes) ;
- (les registres C de `vmRun` sont soit des `Cell` temporaires — à pousser sur
  la pile ou à rendre racines explicites, soit des adresses taguées manipulées
  via `memRead/memWrite` qui déréférencent — à auditer).

Marquage : pour chaque racine, si `ADDR_TAG(c) == TAG_HEAP` → marquer l'objet
(bitset de marquage sur `heapCap`, ou octet `mark` dans un tableau parallèle) et
tracer récursivement selon le type (record : champs pointeurs ; tableau : éléments
selon `typeIdx` ; closure : cellules des frames). Itératif (worklist) pour éviter
la récursion C profonde.

Balayage : parcours linéaire du tas via `heapObjSize` (qui lit les headers) ;
blocs non marqués → chaînés dans la free-list ; marqués → `mark` remis à 0.

**Déclenchement** : à l'allocation, si la free-list ne peut pas satisfaire la
taille demandée → GC → réessayer → si toujours insuffisant, croissance ×2 du tas
(comme aujourd'hui) en dernier recours. Le GC reste donc **sûr** (jamais de
libération prématurée) et la croissance reste le filet de sécurité.

## 5. Phasage proposé

1. **Phase 0 (optionnel, rapide)** : GC conservateur sans changement de
   représentation — scan des racines, toute cellule dont la valeur brute est un
   index de tas valide est considérée comme un pointeur. Sûr, mais fuit par excès
   (un LONGINT voisin d'une adresse heap est retenu). Utile comme filet immédiat.
2. **Phase 1** : refs taguées partout dans la strate C (`vm.c`, `rt.c`, `ob2c.c`),
   header de tableau + `typeIdx`, mark-sweep précis. Tests de stress avec cycles.
3. **Phase 2** : idem dans `VM.Mod` (son propre tas invité, GC en Oberon pur).
4. **Phase 3** : OC.Mod inchangé côté bytecode ; son tas natif (C) bénéficie de la phase 1.

## 6. Tests

- `examples/GcStress.Mod` : boucle qui alloue des records chaînés cycliques
  (A→B→A) sans DISPOSE, en consommant > heap initial → le programme doit tourner
  indéfiniment sans dépasser un plafond raisonnable (observable via
  `SYSTEM.HEAPCAP` / compteur d'allocs) ;
- test de non-régression : tous les `tests/expected/` existants doivent produire
  la sortie identique sur les 8 phases (la représentation change, pas la sémantique) ;
- test ciblé : `DISPOSE` + GC mixte (blocs libérés manuellement puis GC) ;
- `IS`/type guards et closures après GC (les tags runtime doivent survivre).

## 7. Risques / points d'attention

- **Oubli d'un strip** = indexage `heap[0x02…]` → crash immédiat (détectable vite).
- **Oubli d'un tag** = une ref non marquée → libération prématurée (le bug grave).
  → audit systématique + test GcStress qui plante si une racine est oubliée.
- `SYSTEM.GET/PUT/ADR` sur mémoire brute : cohérent tant qu'on traite les adresses
  taguées ; documenter que `PUT` sur une cellule peut introduire une « fausse » ref
  (non traçable) — acceptable, `ADR/GET/PUT` est explicitement bas niveau.
- Coût : un strip/tag = 1–2 instructions C par accès tas ; mesurable sur `Bench`.
- VM.Mod : le GC en Oberon pur coûtera cher en temps de cycle — acceptable
  (VM.Mod est l'oracle, pas le chemin rapide).

## 8. Décision

Option « refs taguées partout + mark-sweep précis » retenue le 06/12 (conforme à
l'esprit Wirth : sémantique identique, gestion mémoire automatique). La phase 0
conservatrice reste une option de filet si la phase 1 s'avérait trop coûteuse.

## 9. Réalisation 06/12 — étapes A/B/C faites, bugs trouvés et corrigés

- **A (fait, commit 577d2f4)** : refs taguées partout en C.
- **B (fait)** : header tableau `[-ndim, dims…, cells, gtype, data…]` + `Type.gtype`,
  `gTypes[]`/`gTagType[]` dans rt.c (tags record globalement uniques via `tagCounter`).
- **C (fait)** : `vmGC()` mark-sweep dans rt.c, déclenché dans `heapAlloc`
  (findFree → vmGC → findFree → grow×2), `SYSTEM.GC` = builtin 115 (retourne
  heapUsed), `examples/GcStress.Mod` + test `run_gctest`.

Bugs corrigés pendant la mise au point (ne pas régresser) :

1. **`fileAlloc` retournait `int`** → tronquait le tag 0x02 de `MK_HEAP_ADDR`,
   le FileDesc de `OCS.f` était stocké détagué dans une globale → racine invisible
   → GC le libérait → parse de OC.Mod cassait (`expected identifier`). Même classe
   que le bug `allocArrayObj int` déjà corrigé. Règle : toute fonction qui retourne
   une ref heap retourne `Cell`.
2. **`findFree` prend parfois le bloc entier** (reste < 4 cellules) mais l'en-tête
   de l'objet garde une taille basée sur `n` → le balayage contigu du sweep se
   désalignait (BAD sweep / blocs fantômes). Corrigé par une table latérale
   **`vm->blkSize[]`** : taille réelle du bloc posée par `heapAlloc`/`heapFree`,
   utilisée par le sweep (les headers objets restent basés sur `n`).
3. **Trace tableaux : `gt > 0` excluait `gtype == 0`** (premier type enregistré)
   → tableaux de ce type non tracés. Corrigé en `gt >= 0 && gt < nGTypes`.
4. realloc de `gTypes`/`gTagType`/`vmTagBase` : nouvelles cases désormais zeroées.

Résultat : `obvm OC.obc <ex>.Mod` compile à l'identique (byte-cmp OK), GcStress
stable (heapUsed=91 sur 200k allocs cycliques), suite complète verte.

## 10. Phase 2 faite le 06/12 — GC invité dans VM.Mod (391/391)

`VmGC()` en Oberon pur dans `selfhost/VM.Mod`, déclenché dans le `HeapAlloc` invité
(findFree → VmGC → findFree → grow×2) et via `SYSTEM.GC` (builtin 115) :

- **Conservateur** (les refs du tas invité sont brutes, convention VM.Mod) : racine =
  toute cellule (stack, `fcref`, `globals`, `strRefs`, `scratch`) dont la valeur
  pointe vers un en-tête d'objet valide (`h0<0` array, `CLOSURE_TAG`, `FILE_TAG`,
  ou tag record `1..tagCounter`) ; la trace scanne de même toutes les cellules des
  objets marqués. Sûr, retenu par excès (d'où 235 vs 91 côté C).
- **`blk[]`** : table latérale des vraies tailles de blocs (même leçon que la phase 1 :
  `FindFree` prend parfois le bloc entier avec un reste < 4 cellules). Le sweep
  s'appuie sur `blk[]`, jamais sur les headers objets (restés en n).
- `GrowHeap` réalloue aussi `blk` (copié), `gcmark`, `gcw` (worklist).
- Tests : `PASS-GCVM` (VM.Mod sur obvm) et `PASS-GCVN` (VM.exe natif) dans
  run_tests.sh, attendu `tests/expected/GcStress.vm.txt` (heapUsed=235 stable,
  `keep OK`) ; le C précis reste à 91 (`PASS-GC`). Suite : **391/391**.
