# REPRISE — point d'entrée après compactage / nouvelle session

> **Règle d'or** : mettre ce fichier à jour à chaque fin de session (état, tests, prochaine étape).
> Tout l'état du projet vit dans le dépôt ; une nouvelle session repart d'ici.

## État actuel (16/12/2026 soir 4 — vérifié) : **641/641 Windows** (run_tests.sh complet, 0 FAIL) ; **57 exemples** dans TESTS_LIST (liste du README générée depuis TESTS_LIST). **16/12 soir 4 : `lib/` complétée — `Random.Mod` (splitmix64), `Base64.Mod`, `Hash.Mod` (FNV-1a64+SHA-1), `Ini.Mod`** + `Dates.Mod`/`SYSTEM.TIME()=117` (soir 3) — docs `docs/modules/{Dates,Random,Base64,Hash,Ini}.md`, exemples DateDemo/RandomDemo/Base64Demo/HashDemo/IniDemo, obc==OC byte-identique. VM.exe/OC.exe natifs régénérés après ajout du builtin 117 (sinon « vm: unknown builtin » en phase VME). Précédent : 591/591 (16/12 soir 2, exceptions TRY/CATCH/FINALLY/RAISE). **12/12 (fix cross-module, validé 463/463) : format `.obc` passe en version 2** — chaque type sérialise désormais `defMod` (module définissant le type) entre le nom et le flag exported ; canonicalisation des types composites nommés par nom qualifié `defMod.nom` au chargement (map globale C `gCanon[]` dans module.c ; pool qnames `tq[]/tqOf[]` dans VM.Mod) → même record cross-module = même `Type*` C / même tag runtime VM.Mod (`rtTag` dédupliqué dans rt.c, alias par qname dans VM.Mod) → `IS`/extension/affectation cross-module OK (exemple `XModA/XModB/XModC`). Le loader accepte v1 et v2 (v1 → defMod = nom du module). **Chausse-trappe d'ordre** : écriture/lecture = `u8 kind, str nom, str defMod, u8 exported` (module.c writeType, OC.Mod WriteType, VM.Mod LoadMod — ne PAS lire exported avant defMod). **Chausse-trappe** : types remplacés par un canonique (`replaced[]` C / skip dans la boucle de résolution VM.Mod) ne doivent PAS être re-résolus. `Type.defMod[64]` + `Type.rtTag` nouveaux champs (model.h). **12/12 : doc `docs/VM.md`** (moteurs, jeu d'instructions complet, format .obc, builtins, threaded code + fusions, profilage). Dernier état 10/12 : superinstructions VM.Mod (F_* 112-123, Queens -25% dispatchs, GcStress -48%), profilage `OBERON_PROFILE=1`, `docs/MEMOIRE.md`. **10/12 : `lib/BigSet.Mod`** (ensembles > 31 éléments) + `examples/SetDemo.Mod` (crible N=10000 → 1229 premiers) + `docs/modules/BigSet.md`. **VM.Mod : correctifs GC invité** (`IsObjH` valide l'index, racines `nstr[m]`) et **tampons 8192 de `CallBuiltin` promus en globales** (SetDemo VM.Mod : >5 min → **5 s**) ; **jamais de grand tableau en local d'une proc hot**. **10/12 : pile des valeurs configurable et extensible des deux côtés** : `OBERON_STACK` env + clé `stack=` (props global + `<app>.props`, défaut 65536, min 4096) — C : initial seulement, `push` realloc x2 (`rt.h`); VM.Mod : `stack: StackArr` allouée via `StackFloor()`, `GrowStack` à chaque `Push`/entrée de frame (max 16M) ; builtin **`SYSTEM.STACKCAP()` = 116** (C rt.c + parser.c + VM.Mod + OC.Mod) ; tests `StackProp.Mod` + phases `props-stack-*` ; `examples/DeepRec.Mod` (record inline 513 cellules/frame × 200 → pile > 65536, vérifie GrowStack sur toutes les phases). **Perf GC hôte (10/12 soir)** : seuil `gcNext = 2*vivant+1024` sur gros tas ≥ 64k cellules dans `rt.c` — OC.Mod compilé par OC sur obvm : **58 s → 2-3 s**, .obc byte-identique, GcStress C = 91 inchangé. **Doc mémoire : `docs/MEMOIRE.md`** (cellules 64 bits taguées, régions, en-têtes, GC, réglages). Précédent : 411/411 (docs/GC.md §9). Build/ à la racine (make / build.cmd), OC+VM, FFI portable, SYSTEM.ADR/GET/PUT/VAL (96–99), sous-processus (101–103), **module builtin `Net` TCP/UDP (104–114, `src/net_glue.c`) + `lib/Xdr.Mod` (XDR pur Oberon)**

Chaîne complète **compilateur Oberon-07 → bytecode `.obc` → VM maison**, stage-0 en C,
plus VM réécrite en Oberon **en threaded code**, et **auto-hébergement atteint** :
`selfhost/OCS.Mod` (lexer en Oberon) + **`selfhost/OC.Mod` (le compilateur complet en Oberon,
~2900 lignes, 103 procs)** émet des `.obc` **octet-identiques** au stage-0 C sur les 31 exemples,
**et OC.Mod se compile lui-même : OC.obc → OC2.obc → OC3.obc, point fixe byte-identique** 🎉
(`obvm OC.obc OC.Mod -o OC2.obc`, `cmp OC.obc OC2.obc`).
**Tests : 217/217** (29/11) = 31 exemples × 6 phases (obvm C, natif ob2c+gcc,
natif ob2c `--embed` autonome, **natif OC `-c` (PASS-OCC)**, VM.Mod sur obvm,
VM.Mod natif) + phases **PASS-OC** (cmp du .obc produit par OC.Mod vs stage-0).
Dont `SqlDemo.Mod` (SQLite via **FFI pur Oberon** : `lib/Sqlite.Mod` au-dessus de
`SYSTEM.CALLC/LOADLIB/SYMBOL` ids 80–89, glue C `src/ffi_glue.c`, DLL `sqlite3.dll` chargée à
l'exécution). Sémantique : le corps de chaque module chargé tourne au démarrage (dépendances
d'abord) — `rtEnterBody` chaîné, idem ob2c généré et VM.Mod. Groupe A du TODO terminé ✅,
**groupe B (OC.Mod → bytecode) terminé ✅** : types procéduraux + closures + threaded code
+ records en ligne / `VAR` record / `ARRAY OF RECORD` + conformité Oberon-07 (`WHILE...ELSIF`,
CASE de type, `CAP`, **`FORWARD`** ajouté 28/11 — `S_FORWARD`=65 append-only) —
(`OP_PROCVAL`=88 / `OP_CALLP`=89, `CLOSURE_TAG`, handlers `H_OP_*`, `telem`/`ElemCells` dans VM.Mod).
Toolchain : gcc/clang winlibs **16.2.0** (`/c/Local/Tools/mingw64-16.2.0`), préféré dans
Makefile racine (Linux/MSYS2) / build.cmd (Windows) ; tests dans bootstrap/tests/.
**`ob2c --embed`** (28/11 soir) : embarque le `.obc` principal dans le C généré
(`obc_embed[]` + `vmLoadMem`) → l'exe natif tourne **sans fichier .obc** (imports via
OBERON_PATH / $OBERON_HOME/lib) ; phase `PASS-EMBED` dans run_tests.sh. Le parseur `.obc`
a été refactorisé sur curseur mémoire (`Rd` + `loadModuleMem` dans module.c). Chausses-trappes : le
peek de la section consts ne consomme PAS d'octet (pas de `pos++`) ; dans `OBERON_PATH`
les chemins doivent être au format **Windows** (`C:/...`) pour les exes natifs — MSYS ne
traduit pas les variables d'env arbitraires (run_tests.sh calcule `WINROOT`).
**Tas** (01/12) : runtime C = **8192 cellules initial par défaut** (64 Ko), plancher
configurable : `OBERON_HEAP` (env, cellules, suffixes K/M/G) > **fichier par appli
`X.props` à côté de `X.obc`** (01/12 ; embarqué : `<exe>.props` à côté de l'exe) >
`oberon.props` global (clé `heap=`, CWD puis `$OBERON_HOME`) — puis **croissance
dynamique ×2** au-delà (illimité en pratique). Helpers : `obPropFileLong`/`obPropLongApp`/
`obAppPropsPath` (module.c), `gAppProps` dans rt.c ; observable via builtin
**`SYSTEM.HEAPCAP()` = id 100** (append-only ; VM.Mod retourne son `heapCap` courant).
**VM.Mod = tas extensible (02/12)** : `heap: POINTER TO ARRAY OF LONGINT`, `NEW(heap, floor)`
au démarrage, croissance ×2+1024 (`GrowHeap`) jusqu'à `MAXHEAP`=64M cellules. Floor lu dans
VM.Mod lui-même (Oberon pur, `PropLong`/`HeapFloor`) avec la même précédence que la C :
`OBERON_HEAP` > `<invité>.props` > `oberon.props` (CWD, `$OBERON_HOME`) > 8192, clamp
[1024, MAXHEAP]. Conséquence : `VM OC.obc` marche avec `OC.props` (`heap=64M`) à côté
de OC.obc. Chaque NEW remet le bloc à
zéro (coût en écritures sur les très gros blocs réutilisés). Test props dans
run_tests.sh (4 cas : app file / env / défaut / natif) + `HeapGrow.Mod` (croissance).

```
oberon/
  README.md  journal.md  TODO.md          docs de haut niveau
  docs/REPRISE.md (ce fichier)  LANGAGE.md (référence du dialecte)  AUTOHEBERGEMENT.md (vision)
  docs/FFI.md (accès librairies C depuis Oberon : SYSTEM 80–95, exemples, portabilité)
  docs/INSTALL.md (pré-requis, make/build.cmd, install OBERON_HOME/OBERON_PATH, commandes build/bin/*, oberon.props)
  Makefile        build racine (Linux/MSYS2) ; build.cmd = idem Windows (cmd.exe)
  build/          OBERON_HOME local produit par make/build.cmd : bin/ (obc obvm obdis ob2c OC VM),
                  lib/ (liboberon.dll/.so + modules lib/ et selfhost/ précompilés + [sqlite3.dll]), include/*.h, gen/ obj/
  lib/            bibliothèque : MathLib.Mod, Strings.Mod, Sqlite.Mod, Xdr.Mod (+ .obc recompilés par les tests)
  bootstrap/      stage-0 100 % C, sources seules : src/ (obc obvm obdis ob2c, runtime rt.[ch] + ffi_glue.c + proc_glue.c + net_glue.c),
                  examples/ (34 .Mod), tests/run_tests.sh + oc_c_sweep.sh + expected/
  selfhost/       VM.Mod, OC.Mod, OCS.Mod (recompilés par make/build.cmd et run_tests.sh)
```

## Commandes essentielles (toutes depuis `bootstrap/`)

```sh
# depuis la RACINE du projet :
make                                # Linux/MSYS2 (Makefile racine) ; sous Windows pur : build.cmd
                                    # -> build/bin/{obc,obvm,obdis,ob2c,OC,VM} + build/lib + build/include
                                    # build/lib/liboberon.dll : penser à ajouter build/lib au PATH (Windows)
cd bootstrap
./tests/run_tests.sh                # 411/411 Windows attendu (09/12) ; « passed: 411  failed: 0 » (lent : arrière-plan)
../build/bin/obc examples/Hello.Mod        # compile (.obc à côté du .Mod ; imports compilés aussi)
../build/bin/obvm examples/Hello.obc       # exécute sur la VM C
../build/bin/obdis examples/Hello.obc      # désassemble
../build/bin/obvm ../selfhost/VM.obc examples/Hello.obc   # VM.Mod (Oberon) sur obvm
../build/bin/VM examples/Hello.obc      # VM.Mod compilée natif embarqué (build auto)
../build/bin/OC examples/Hello.Mod -o /tmp/H.obc         # compilateur Oberon natif embarqué (point fixe)
# natif : ../build/bin/ob2c examples/Hello.obc -o /tmp/H.c && gcc -O2 -I../build/include -o /tmp/h /tmp/H.c \
#          -L../build/lib -loberon -lm && /tmp/h examples/Hello.obc     (runtime = liboberon)
# natif autonome (--embed : le .obc est embarqué dans le C, plus besoin du fichier) :
#   ../build/bin/ob2c examples/Hello.obc --embed -o /tmp/H.c && gcc -O2 -I../build/include -o /tmp/h /tmp/H.c \
#     -L../build/lib -loberon -lm && /tmp/h   # sans .obc !
```

Recherche des imports (dans obc, obvm, ob2c **et** VM.Mod) — premier trouvé gagne :
`D` (dir du fichier), `D/../lib`, `D/../../lib`, puis `OBERON_PATH` = `.` (CWD) en tête +
les entrées de la variable d'environnement (séparateur `;` Windows / `:` POSIX) +
`$OBERON_HOME/lib` en fin si absent. `OBERON_HOME` sinon = dir de l'exe sans le `/bin` final
(`SYSTEM.EXEPATH`/`SYSTEM.GETENV`, builtins 90–91). `build/` = notre OBERON_HOME local
(`build/bin` + `build/lib`) ; installation finale visée : seulement `$OBERON_HOME/bin` + `$OBERON_HOME/lib`.

## Invariants à ne PAS régresser

- **Opcodes append-only** dans `bootstrap/src/ob.h` (derniers = `OP_PROCVAL` 88, `OP_CALLP` 89 ; `OP_DISPOSE` 87 ; `OP_JUMPTABLE` 86). **Chausse-trappe** : `OP_PROCVAL` = **trois opérandes u32** (12 octets : lmod, proc, steps), pas u8+u32.
- **Open arrays nommés + NEW(p,n) (ext, 02/12)** : `TYPE A = ARRAY OF T` accepté (parser.c + OC.Mod, `allowOpenArray` dans parseTypeDecl) ; `POINTER TO ARRAY OF T` / `POINTER TO A` OK comme base de pointeur. **Interdit** : `VAR x: A` et champ record open array (erreur explicite). Sérialisation isOpen = sentinelle 0xFFFFFFFF (module.c). **`NEW(p, n)`** : opcode append-only **`OP_NEW_DYN` = 96** (`OP_COUNT` = 97), encodage type-op 5 octets (u8 mod, u32 typeidx), `n` popé de la pile, header objet `[-1, n, n*elemCells]` ; implémenté dans rt.c (`rtNewDyn`, rtDispose lit l'en-tête pour open array), vm.c, obdis, ob2c, parser.c, VM.Mod (`H_OP_NEW_DYN`), OC.Mod (dont émetteur C). Test `examples/NewN.Mod` → 356/356.
- **VM.Mod (selfhost) — limites et tas (01/12)** : `MAXPROC=256; MAXTYPE=256; MAXSTR=1024` (par module) pour pouvoir charger OC.obc (120 procs/146 types/558 strings) ; **tas invité = tableau statique `HEAPSIZE`=1M cellules** (le tas géant NEW(heap) 64M testé le 01/12 a été retiré — à l'étude 02/12 : tas extensible à la demande via arg/env/oberon.props, voir TODO.md). Conso réelle OC.obc : ~21,5M cellules (Bench2), ~38,5M (auto-compilation) → OC.obc ne tient PAS dans le tas VM.Mod de 1M (heap overflow) : la colonne « VM OC.obc » du bench n'est donc pas disponible tant que le tas n'est pas extensible. **Ne PAS allouer le tas via SYSTEM.MALLOC** : un pointeur Oberon est une réf de tas taguée, pas une adresse C (segfault). Bench 4 colonnes sur Bench2 (avec tas 64M temporaire) : obc 80 ms / OC 233 ms / obvm OC.obc 466 ms / VM OC.obc 12,9 s (.obc identique).
- Valeur procédurale simple = cellule taguée `TAG_PROC=0x03` : [tag][gid 8 bits][proc 32 bits] (`MK_PROC`/`PROC_GID`/`PROC_IDX`). **Closure** = ref heap nue vers objet `CLOSURE_TAG=0x40000001` : `[tag][gid][proc][nframes][par frame: nlocals, cellules...]` ; matérialisée à `OP_CALLP`, réécrite au `OP_RET` (Frame.extra/cref ; helpers `rtProcVal`/`rtCallP`/`rtLeaveFrame` dans rt.c partagés obvm/ob2c ; idem VM.Mod avec fextra/fcref).
- `OP_PROCVAL` steps = `0xFFFFFFFF` → valeur simple ; sinon snapshot de `steps` slinks. **Chausse-trappe lexer** : `lexSave`/`lexRestore` = pushback de **tokens** (hist/pb dans lexer.c), PAS de fseek (pas fiable en mode texte Windows).
- Threaded code VM.Mod : slot opcode = valeur proc handler (`PROCC(handlers[op])`), opérandes = 1 octet/cellule (**y compris `n` de JUMPTABLE : 4 cellules**). Casts prédéfinis `PROCV`/`PROCC` (identité). Dispatch : `h := PROCV(code[cofs+pc]); INC(pc); h();`.
- **VM.Mod — fusions peephole (10/12)** : `TryFuse` remplace une séquence reconnue par UN slot handler (ids F_* 100–123, MAXHAND=128) suivi des octets originaux — les cibles de saut restent valides. **Dans un handler fusionné, `cofs+pc` pointe sur le 1er octet original et le handler avance `pc` de fuseLen-1 ; il doit inclure l'effet de TOUTE la séquence** (ex. F_LD_TOA_CADD fait `a := MemRead(Pop())` — ne pas re-tagger une adresse déjà taguée). **Profilage** : `OBERON_PROFILE=1` → `opid[]` parallèle, compteurs dans `Run`, dump top-30 (`DumpProfile`/`OpName`) en fin de run. Gains mesurés : Queens -25% de dispatchs, GcStress -48%.
- **VM.Mod — GC invité (10/12, ne pas régresser)** : `IsObjH(x)` prend l'**index** et valide le header (`h0<0 → 1<=nd<=8 && x+nd+3<heapUsed`) — ne JAMAIS passer `heap[x]` (cellule de données négative = faux header) ; `HeapAlloc` ne GC que si `freeHead # 0 & heapUsed >= gcNext` (`gcNext := heapUsed + heapUsed DIV 2 + 1024` après GC) ; racines strRefs jusqu'à `nstr[m]`. **Jamais de grand tableau en local d'une proc hot** : `CallBuiltin` avait `ob,eb,ib,nb: ARRAY 8192 OF CHAR` en locaux → ~33k cellules hôte allouées/libérées à chaque builtin invité → vmGC hôte complet (tas ~6M) par instruction (tampons promus en globales 10/12).
- Kinds de types : `TK_LONGINT`=10, **`TK_PROC`=11**, `TK_BYTE`=12 (les trois côtés C, OC.Mod et VM.Mod doivent d'accord).
- **Format .obc v2 (12/12)** : `defMod` sérialisé par type (ordre : kind, nom, defMod, exported) ; canonicalisation cross-module par `defMod.nom` (C : `gCanon[]` + `replaced[]` dans module.c ; VM.Mod : pool `tq[]` + `tqOf[gid,k]`, `tqN` initialisé à **1** pour que 0 = « pas de qname » ; alias de tags records par qname, `tqE<2048`). Loader v1 accepté. **Alias `TYPE n = M.T` (12/12 soir)** : copie superficielle du Type cible avec `defMod` = clé canonique de la cible ("M.T", contient un '.') — règle : defMod avec '.' = clé telle quelle, sinon "defMod.name" (`typeKey` C / `CanonKey` OC.Mod / qname VM.Mod). Records nommés : égalité par clé canonique (nominal préservé). **Chausse-trappe** : la liste des membres d'un module importé mémorise les noms d'origine (`tnames[]` C / `tNames[]` OC.Mod), sinon un alias canonicalisé s'exporterait sous le nom de sa cible. Ne JAMAIS faire `strcpy(t->name, n)` sur le Type rendu par parseQualType (ça renomme la cible en place). Exemples `XModA/B/C`, `XAlM/B/C`.
- Records : variables record **en ligne** OK (`VAR pt: Point`, payload cellules inline) ; `hdr` designator = 2 (record heap via pointeur) / 0 (inline/élément) ; `ARRAY OF Record` : header `total` = **cellules** (`total × payload`), index × `ElemCells` avant `OP_ELEM_ADDR`. Params record valeur refusés (VAR uniquement).
- **Taille inline des champs record** : un champ `ARRAY n OF T` occupe `n × ElemCells(T)` cellules
  dans le payload (fonction `typeInlineCells` dans model.c, utilisée par `completeRecord`) —
  ne PAS confondre avec `typeSizeCells` (taille de **slot** de variable : un tableau = 1 réf).
  Bug 28/11 : `Token = RECORD … name: ARRAY 64 OF CHAR; sval: ARRAY 4096 OF CHAR …` avait
  payload=8 → débordement du tas. Corrigé côté C ; VM.Mod lit `payload` depuis le .obc (OK).
- **Indexation d'un tableau en ligne** (champ record ou élément record) : l'adresse est déjà
  le payload → le parser émet `OP_AADD` (payload + index), PAS `OP_ELEM_ADDR` (qui attend une
  réf heap nue) — flag `addrIsPayload` dans `parseDesignator` (parser.c). Bug 28/11 (crash
  `OCS.RecordTok` sur `t.name[i]`).
- Cellules 64 bits ; adresses taggées (octet haut : 0x00 pile / 0x01 global / 0x02 tas / 0x03 proc).
- **Builtins append-only** : derniers ids = 92 BYTECHK, 93 PACK, 94 UNPK, 95 CALLCA, **96 ADR, 97 GET, 98 PUT, 99 VAL** (01/12, §9.6), **100 HEAPCAP** (01/12), **101 RUN, 102 CAPTURE, 103 PIPE** (02/12, sous-processus, `proc_glue.c`), **104–114 = module `Net`** (05/12 : TCPListen/TCPAccept/TCPConnect/UDPBind/Send/Recv/SendTo/RecvFrom/Close/SetTimeout/GetPort, `net_glue.c`, sockets BSD = LONGINT, Winsock `-lws2_32` sous Windows). **Chausse-trappe** : `Net.SendTo` prend `port` **par valeur** (z5 = {0,1,0,0,0}) ; `RecvFrom` prend `VAR host, VAR port` (z5r = {0,1,0,1,1}). VM.Mod forward via `IMPORT Net` + buffers internes 8192 (`RefToBuf`/`BufToGuest`); OC.Mod déclare le module builtin `Net` (byte-identique). Tests loopback déterministes (port 0 éphémère + GetPort) : `examples/NetDemo.Mod` + `lib/Xdr.Mod`. **Chausse-trappe** : une proc de module builtin (mod=255) s'identifie par **`mod == 255 && procIndex == id`** — `mkBuiltinProc` renseigne `procIndex`, PAS `builtinId` (réservé aux prédéfinis `modId == -1`). `VAL` = cas spécial parser (aucun code émis). ADR/GET/PUT passent par `memRead`/`memWrite` (rt.c) sur adresses taguées ; marker `Type.anyType` (« ANY » accepte tout). Sous-processus : VM.Mod forward vers le host (buffers internes 8192 → `in`/`out`/`err` tronqués à 8191 sous VM.Mod). `proc_glue.c` est dans les objets de build.cmd ET Makefile.
- **Adresse globale = gid absolu** résolu à la création (pas l'index d'import local) — sinon les `VAR`
  cross-module lisent le mauvais module. Idem dans `VM.Mod`. Max 256 modules.
- Tas : **free-list first-fit + découpe** (bloc libre = `[0, taille, suivant]`) dans `rt.c` et `VM.Mod` ;
  `OP_DISPOSE` met NIL dans le slot (double DISPOSE = no-op). **GC hôte (10/12)** : seuil `gcNext`
  (gros tas >= 64k cellules : GC auto seulement si `heapUsed >= gcNext`, posé à `2*vivant+1024` par
  le dernier GC — sinon 5000 GC × 4M cellules lors de la compilation de OC.Mod par OC = 58 s ;
  avec le seuil : 2-3 s, .obc identique). Petit tas (< 64k) : GC à chaque findFree manquant,
  heapUsed au plus juste (GcStress=91). **PAS de coalescing au sweep** (testé 10/12 : il désynchonise
  la marche des blocs — blkSize vs heap[h+1]). Côté VM.Mod (GC invité conservateur) : PAS de seuil
  (le conservateur sur-estime le vivant → explosion du tas invité) — GC à chaque findFree manquant,
  `IsObjH` valide l'index candidat.
- `Type.visited` = **stamp `gTypeStamp`** incrémenté par `writeModule` (pas un simple flag booléen).
- Procédure corps = `procs[0]` ; les pointeurs `Proc*` deviennent invalides après `addProc` (realloc) → utiliser des **indices**.
- Constantes `TK_LONGINT`/`TK_OP` identiques des deux côtés C et VM.Mod (TK_ARRAY=7, RECORD=8, POINTER=9).
- Mots-clés **sensibles à la casse** en majuscules (`In` ≠ `IN`) ; `HALT` est un ident prédéfini.

## Dialecte supporté (extensions maison marquées « ext » dans `docs/LANGAGE.md`)

LONGINT 64 bits, procédures-fonctions avec `RETURN expr`, littéraux `'c'`, appels sans `()`,
`FLOOR`, `Out.Byte`/`In.Byte`, module `Files` (I/O binaire fichiers), **open arrays**
(`VAR a: ARRAY OF T`, `LEN(a,0)` = taille réelle), **`NEW`/`DISPOSE` sur POINTER TO ARRAY OF T**,
**conversion implicite INTEGER→REAL** (`7/2 = 3.5`), **`WITH p: T DO … END`** (multi-gardes),
**types procéduraux + closures** (`TYPE P = PROCEDURE(...)[: T]`, `VAR f: P`, `f := Proc`,
`f(args)`, `f = NIL`, `RETURN Proc`, proc imbriquée = closure avec état capturé persistant),
module `SYSTEM`
(BAND/BOR/BXOR/BNOT/LSH/ROT/BIT/ARGC/ARGV/TICKS/EXIT, casts L2I/REALBITS/BITSREAL/I2REAL,
FFI CALLC/CALLCA/LOADLIB/SYMBOL/… ids 80–95, **ADR/GET/PUT/VAL** §9.6 ids 96–99 — VAL = cast
cellule sans code émis, ADR/GET/PUT = accès mémoire brut sur adresses taguées, voir docs/FFI.md §3.6),
**sous-processus `RUN/CAPTURE/PIPE`** ids 101–103 (`proc_glue.c`, portable Win/POSIX),
**module `Net` TCP/UDP** ids 104–114 + **XDR pur Oberon `lib/Xdr.Mod`** (05/12),
superinstruction `OP_JUMPTABLE` pour les `CASE` denses.

## Prochaine étape — ✅ **groupe C terminé le 29/11 : OC.Mod émet du C, point fixe natif atteint**

`obvm OC.obc X.Mod -c [-e|--embed] -o X.c` → `gcc -O2 -I../build/include X.c -L../build/lib -loberon -lm -lws2_32` (depuis `bootstrap/` ; tout le runtime, y compris ffi_glue.c, est dans `liboberon`).
**Point fixe C vérifié** : `obvm OC.obc OC.Mod -c -o OC.c` → gcc → `oc2.exe` → `oc2.exe OC.obc OC.Mod -c -o OC.c` → `cmp` identique ; oc2 recompile Primes byte-identique. Phase `PASS-OCC` dans run_tests.sh (31 exemples). `--embed` OC fonctionne (exe autonome sans .obc).
Reste optionnel : superinstructions côté VM.Mod. ✅ **01/12 : `SYSTEM.ADR/GET/PUT/VAL` faits** (builtins 96–98 + cas spécial parser VAL, marker `Type.anyType`, test `SysAdr.Mod`, docs FFI.md §3.6). ✅ **05/12 : module builtin `Net` TCP/UDP (ids 104–114, `net_glue.c`) + `lib/Xdr.Mod` (XDR RFC 4506 pur Oberon) + `examples/NetDemo.Mod` (loopback déterministe) — 389/389 sous Windows (06/12, GC précis), WSL2 en cours de validation**. Prochaine grosse étape : GUI dans le dépôt séparé `oberon-gui` (SDL2 + Nuklear, `lib/Gui.Mod` pur Oberon via FFI) ; puis protocoles wire SGBDR purs Oberon sur `Net` (`lib/Pg.Mod`, `lib/MariaDB.Mod`, voir TODO.md).

Chausses-trappes OC.Mod (ne pas régresser) : **jamais de champ tableau inline de record (t.name) passé
en param open array** — les `name` sont des `StrRef = POINTER TO ARRAY … OF CHAR` ; `&`/`OR`
**non court-circuitants** (ne jamais indexer avec un indice possiblement hors limites dans une
chaîne `&`) ; `INC/DEC` = variable INTEGER, 2e arg = expression quelconque (rapport §10.2) ; labels de CASE = constantes
**locales** (pas `OCS.S_*`) ; code émis par blocs chaînés par proc (`CodeBlock`, 4096 octets),
`Patch32` octet par octet ; `OCS.Open` lit déjà le 1er token ; `HALT` = ident (pas mot-clé :
retiré du KwLookup d'OCS pour coller au lexer C) ; littéraux REAL : parseur correctement
arrondi (mantisse exacte + une seule échelle 10^k) pour coller à `strtod`.
Bugs corrigés le 28/11 (ne pas régresser) : `nc` non déclaré dans `LoadMod` (VM.Mod) ;
`RefToStr` (VM.Mod) : sur `NUL` faire `i := total` → `buf[256]` hors limites ; champ record
tableau = `typeInlineCells` (voir invariants) ; indexation tableau inline = `AADD` pas
`ELEM_ADDR` ; FORWARD : à la déclaration réelle, remettre `nparams`/`nlocals`/`code` à zéro.

Rappel conformité (rapport Oberon-07 officiel, rev. 3.5.2016) : **pas de LOOP/EXIT/WITH** —
remplacés par `WHILE...ELSIF` (boucle gardée de Dijkstra) et le CASE de type ; `WITH` gardé
comme extension chez nous.

Détails : `TODO.md` (cases à cocher) · `journal.md` (faits, datés) · `docs/AUTOHEBERGEMENT.md` (vision) · `docs/VM.md` (la VM) · `docs/MEMOIRE.md` (la mémoire).

## 16/12 (soir 2) — exceptions `TRY/CATCH/FINALLY` + `RAISE` (ext) dans les 3 strates

Mots-clés `TRY CATCH FINALLY RAISE` (S_*=66..69) ; opcodes `OP_TRY=97 (catchPc,finPc), OP_POPH=98,
OP_RAISE=99, OP_ENDFIN=100` ; codes `EX_*` (ob.h) miroirs dans `lib/Exceptions.Mod`.
Runtime C : pile `Handler{catchPc,finPc,sp,fp,jb}` + `rtRaise` (longjmp `resumeJmp` interpréteur /
`*jb` C généré — un `setjmp` par site TRY dans ob2c/OC -c) ; erreurs runtime → `vmRuntimeErrorC`
(code) ; **`vmRun(VM * volatile vm)` obligatoire** (longjmp) ; GC : `pendingExc` racine ;
rtLeaveFrame dépile les handlers du frame. **parser.c/OC.Mod** : layout
`OP_TRY Lc Lf; corps; POPH; JMP Lf; Lc: STORE_LOCAL e; catch; POPH; Lf: fin; ENDFIN`, byte-identique
vérifié ; piège : variable CATCH dans le corps du module = **local de frame**, pas global
(flag `forceLocal` sur Obj). **VM.Mod** : `RtRaise` retourne normalement → flag `raised` +
`raiseSp` restauré dans la boucle principale, `RETURN` après chaque `RtError` dans les handlers ;
F_* fusions décalés à 101..127. Exemples `TryRaise`/`TryCatch` dans TESTS_LIST (toutes phases).

## 16/12 — outils en Oberon pur (`tools/`) : obdoc + obfmt

`tools/obdoc.Mod` (`obdoc <M.Mod>` → markdown de l'API exportée sur stdout) et
`tools/obfmt.Mod` (`obfmt <M.Mod>` → source formaté sur stdout ; **idempotent**, recompile en
**bytecode identique**). Byte-identiques obc↔OC, buildés natifs dans `build/bin/` (ob2c
`--embed` + gcc, cibles `obdoc`/`obfmt` dans build.cmd + Makefile). **OCS.Mod** a gagné
`KeepCom*/Com*/ComLen*` (commentaires conservés) et `raw*` (texte brut du token) — ajouts
**obligatoirement en fin de module** (index de procs/globales fixes pour OC.obc) ; piège
SkipComment : un seul `Adv` (l'étoile du `(*` est déjà consommée par ReadByte dans NextReal).

## Rappels de session (Vibe Desktop)

Pas de `/compact` manuel en Desktop : le compactage est **automatique** au seuil
`auto_compact_threshold` (config `~/.vibe/config.toml`) ; une nouvelle session remet le
contexte à zéro — d'où ce fichier. Pour alléger le contexte : ne pas relire les gros fichiers
en entier, déléguer les recherches larges à des sous-agents, réponses courtes.

## Chausse-trappe 12/12 (bug 4)

- **Constantes qualifiées `K.C`** : `constFactor` (parser.c / OC.Mod `ConstFactor`) doit gérer
  le 1er ident = module (lookup du membre const) — utilisé par CONST, labels CASE, dimensions.
- **`writeModule` : pré-pass `registerTypeDeep` sur `m->consts` AVANT `wU32(ntypes)`** — sinon les
  `tidx` de la section consts pointent hors de la section types (type garbage au chargement).
  Exemples `KC` + `XConst`.

## Chausse-trappe 12/12 (bug 5)

- **Sélecteurs sur résultat d'appel `f(x).champ` / `f(x)^`** : la boucle de sélecteurs vit dans
  `parseSelectors(t, st, hdr, mode)` (extrait de `parseDesignator` — parser.c et OC.Mod
  `ParseSelectors`) ; la branche `CL_PROC` de `parseFactor`/`ParseFactor` y enchaîne si
  `.`/`^`/`[` suit l'appel. Record en retour = adresse payload sur la pile (st=1, hdr=0).
  Contexte expression seulement (`f(x).champ := v` en statement non supporté). Ex. `XFnF`/`XFnW`.
