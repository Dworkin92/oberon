# Journal de création d'un compilateur Oberon

## 23/11/2026

- création de la v1 du compilateur, d'une VM et d'un désassemnleur
- le langage est un sous-ensemble d'Oberon, plus grand que la version 0 de Wirth selon Mirage
- 12 tests OK

## 24/11/2026

- création des LONGINT, et Bytes
- ajout du module Files et des fonctions adéquate pour lire et écrire dans des fichiers
- ids 40–50 dans bootstrap/src/vm.c:callBuiltin : BAND/BOR/BXOR/BNOT (ET/OU/XOR/complément 64 bits), LSH (gauche si n≥0, droit logique sinon), ROT (rotation mod 64), BIT (test de bit → BOOLEAN), ARGC, ARGV(i, VAR s), TICKS (ms via clock()), EXIT(code)
- computed goto
- ajout d'un backend oberon -> C.
- 16 tests OK


# reste à faire 

- Back-end C minimal dans le compilateur Oberon (juste de quoi faire tourner Hello) pour valider le runtime C ;
- VM en Oberon (VM.Mod), d'abord exécutée par obvm C, puis transpilée ;
- Compilateur en Oberon avec back-end C, et le test ultime : il se compile lui-même (oc.obc → oc2.c → oc2.exe), avec bootstrap/tests/expected/ comme banc de régression.

À votre rythme — le livrable actuel (obc/obvm/obdis + 12 tests qui passent) est une base saine pour tout ça. Bonne exploration !
## 24/11/2026 (suite)

- réorganisation : tout le stage-0 C part dans `bootstrap/` (src, build.sh, Makefile, examples, tests, binaires) ; la racine accueille `docs/` et bientôt `selfhost/`
- module `SYSTEM` : casts ajoutés (ids 51–54) : `L2I` (LONGINT→INTEGER), `REALBITS`, `BITSREAL`, `I2REAL` — nécessaires pour écrire la VM en Oberon (les cellules guest sont des LONGINT)
- étape 3 : `ob2c` — transpiler `.obc` → C déroulé (une fonction C par proc, `goto`, `procTab`), runtime extrait dans `bootstrap/src/rt.[ch]` partagé obvm/code généré. Bench : 587 ms natif vs 2133–2344 ms obvm (×4). Suite de tests double : PASS + PASS-C (32/32)
- étape 4 : `selfhost/VM.Mod` — la VM écrite en Oberon (~700 lignes) : loader .obc, tas, pile, frames, mémoire taggée, builtins guest réimplémentés en Oberon. 3e phase de tests PASS-VM : 51/51 (17 exemples × VM / C natif / VM.Mod)
- deux vrais bugs du stage-0 découverts et corrigés grâce à VM.Mod :
  - `CASE` multi-labels (`0, 1:`) ne matchait jamais (mauvais patch des JZ) → codegen refait en JNZ-vers-corps ; régression `examples/CaseLabels.Mod` (expected Control.txt mise à jour)
  - les constantes `LONGINT` étaient émises en `CONST_I` tronqué (`CONST M = 4294967295` → -1) → émission `CONST_L` quand le type est LONGINT
- perfs : Queens 74 ms en obvm direct, ~2 s via VM.Mod sur obvm (~27×, normal en interprété-dans-interprété avec CASE linéaire)
- étape 5 : VM.Mod transpilé en C natif (ob2c + gcc) -> 4e phase de tests PASS-VMN, 68/68 au total (17 exemples x 4 moteurs : obvm, C natif, VM.Mod sur obvm, VM.Mod natif)
- superinstruction OP_JUMPTABLE (86) : CASE dense (>=8 labels) -> table de saut O(1) ; ob2c émet un switch C (jump table gcc). Bugs attrapés au passage : corps ELSE qui tombait dans le dispatch, cible default non marquée dans ob2c. CaseLabels.Mod couvre les deux chemins (chaîne + table). 68/68. Queens via VM.Mod : natif 523 ms (vs 805 avant), sur obvm 1183 ms (vs 1986), obvm direct 87 ms.

## 25/11/2026

- open arrays (ARRAY OF T en paramètre formel) : flag isOpen sur Type, "ARRAY OF T" parsé seulement dans les FPSection, LEN(a,0) = taille réelle, littéral chaîne accepté pour ARRAY OF CHAR valeur, VAR open = par référence, sérialisation .obc via sentinelle ndim=0xFFFFFFFF (VM.Mod mis à jour). Tests : OpenArr.Mod + MathLib.SumArr inter-modules. 72/72 (18 ex x 4 moteurs).
- répertoire `lib/` à la racine (nomenclature type "Lib" de Python) : `MathLib.Mod` déplacé depuis bootstrap/examples, nouveau `lib/Strings.Mod` (Len/Equal/Compare/Append/Insert/IntToStr/StrToInt sur chaînes 0X), démo `examples/StringsDemo.Mod`. Chemin de recherche des imports, dans obc ET obvm ET ob2c ET VM.Mod : `D/M.obc`, `D/M.Mod`, `D/../lib/…`, `D/../../lib/…` (couvre bootstrap/examples et selfhost vers la racine). Helper C partagé `findModuleFile()` dans module.c ; `run_tests.sh` nettoie `../lib/*.obc` et enregistre StringsDemo. 76/76 (19 ex × 4 moteurs).
- deux vrais bugs attrapés par StringsDemo :
  - `Type.visited` (garde de récursion de registerTypeDeep) fuirait entre compilations de modules dans le même process obc (compilation imbriquée d'import) → les types de base (CHAR…) n'étaient pas ré-enregistrés dans le .obc du module importateur, `elem=3` pointait hors table, "truncated .obc string". Corrigé par un stamp `gTypeStamp` incrémenté à chaque writeModule.
  - `ADDR_GLOBAL` étiquetait l'adresse avec l'index d'import LOCAL du module créateur, mais `memRead` résolvait via `cur->map` du module EN COURS d'exécution → une adresse globale passée en VAR à un autre module lisait les globales du mauvais module ("LEN of nil" dans Strings.Append). L'adresse stocke maintenant le gid absolu (résolu à la création) ; idem dans VM.Mod (OP_ADDR_GLOBAL, MemRead, MemWrite) ; garde 256 modules (gid sur 1 octet).
  - bug de Strings.Insert : terminateur posé à pos+slen au lieu de n+slen → tronquait la fin ("Oberon!" au lieu de "Oberon!-07").
- item crucial n°2 : NEW(p) sur POINTER TO ARRAY OF T + DISPOSE avec free-list.
  - nouvel opcode OP_DISPOSE = 87 (append-only ; u8 mod + u32 typeidx du type pointeur). Sémantique : pop slot addr, libère l'objet (taille calculée depuis le type pointé), stocke NIL dans le slot (double DISPOSE = no-op).
  - tas avec free-list first-fit + découpe (bloc libre : heap[h]=0, heap[h+1]=taille, heap[h+2]=suivant) dans rt.c (heapAlloc/heapFree/heapObjSize/rtNew/rtDispose) et dans VM.Mod (HeapAlloc/HeapFree/ObjSize). OP_NEW dispatch selon le kind du pointee : record (tag+payload, comme avant) ou array (allocArrayObj, qui réutilise la free-list). Garde "double DISPOSE" si heap[ref]=0.
  - ob2c émet des appels aux fonctions rt (rtNew/rtDispose) au lieu du code inline.
  - parser : POINTER TO ARRAY n OF T (et POINTER TO type-tableau nommé) accepté dans parseType ; NEW accepte record ou tableau fixe (open array refusé) ; nouveau prédéfini DISPOSE (param VAR anyPointer) ; indexation implicite p[i] (deref implicite), LEN(p,0), et p accepted comme argument value/VAR là où ARRAY OF T ouvert est attendu (typeAssignable + parseCallArgs).
  - test DynArr.Mod (NEW/LEN/Sum via VAR open/NIL après DISPOSE/réutilisation/double DISPOSE/type nommé) enregistré dans run_tests.sh → 80/80 (20 ex × 4 moteurs). Stress : 200k NEW/DISPOSE passent dans le tas borné à 1M cellules de VM.Mod → la free-list recycle bien.
- item crucial n°3 : conversion implicite INTEGER -> REAL (ext). typeAssignable accepte INT->REAL ; le parser émet OP_I2F aux points de conversion : opérandes mixtes de + - * (via SWAP/I2F/SWAP pour convertir celui sous le sommet), / (division réelle : 7/2 = 3.5, les deux opérandes INT convertis), comparaisons mixtes (FEQ/FLT/...), assignation scalaire, arguments valeur (y compris builtins Out.Real(5,0)), RETURN d'une fonction REAL. DIV/MOD restent strictement entiers ; LONGINT non converti implicitement en REAL. Test RealConv.Mod (r:=3, 7/2, 1+2.5, 2.5*4, -3+0.5, Half(7), Show(5), 2<2.5, 2=2.0, 3.5>=3) → 84/84 (21 ex × 4 moteurs). Aucun changement VM (OP_I2F existait déjà).
- WITH p: T DO … END (ext) : nouveau case S_WITH dans parseStatement. Pour chaque garde : check statique (variable POINTER TO Record, type de garde = pointé ou extension), check runtime OP_CHECKTYPE à l'entrée (échoue « type guard failed »), puis shadowing : un Obj fantôme de même stockage (level/offset/isVarParam) mais de type POINTER TO T est empilé dans la portée courante pour la durée du corps, dépilé après le END (pile withShadows). Multi-gardes `WITH a: T, b: U DO` supportées. Aucun changement VM (OP_CHECKTYPE existait). Test WithDemo.Mod (Circle/Rect sur Shape, param de proc, multi-gardes, type restauré après le WITH) + test négatif (garde fausse → runtime error) → 88/88 (22 ex × 4 moteurs).
- doc de reprise `docs/REPRISE.md` créée (point d'entrée compact après compactage/nouvelle session : état 88/88 vérifié, commandes, arborescence, invariants à ne pas régresser, prochaine étape) ; pointeurs ajoutés dans README.md et TODO.md. Règle : la mettre à jour à chaque fin de session.

## 26/11/2026

- **types procéduraux / variables procédurales** (groupe A, premier item) — portés dans les 4 moteurs, test `ProcVar.Mod` → **92/92** (23 ex × 4).
  - modèle : nouveau kind `TK_PROC` (=11, après TK_LONGINT=10 — chausse-trappe : VM.Mod avait d'abord mis 10) avec liste de paramètres (Obj chain) + `result` ; égalité **structurelle** (VAR-ness + types + résultat) ; `NIL` assignable à une var procédurale.
  - sérialisation `.obc` : `writeType`/`registerTypeDeep`/loader C gèrent TK_PROC (nparams, par param typeidx+var, result) ; loader de VM.Mod saute le payload (kind 11) sinon désync « too many procs ».
  - parser : `PROCEDURE [Formals] [: T]` dans `parseType` ; `f := ProcIdent` (ou `M.Proc`) via `tryEmitProcValue` (lexSave/lexRestore, contrôle de signature, refus des procédures imbriquées — pas encore de closures) ; appel indirect `f(args)` en statement et en expression (args d'abord, valeur proc au sommet) ; argument procédural dans `parseArgsList` ; comparaison `f = NIL` / `f = g` autorisée.
  - nouveaux opcodes append-only : `OP_PROCVAL` = 88 (u32 lmod, u32 procIdx — **deux u32**, pas u8+u32 : bug attrapé en instrumentant VM.Mod, pidx lu décalé de 24 bits) et `OP_CALLP` = 89 (pop valeur proc, appel indirect, args en dessous). Valeur proc = cellule taguée `TAG_PROC=0x03` : [tag 8 bits][gid 8 bits][proc 32 bits] (`MK_PROC`/`PROC_GID`/`PROC_IDX` dans ob.h).
  - VM C (`vm.c`) : les deux opcodes inline (lien statique = frame appelant, suffisant pour les procs de niveau module) ; `ob2c` émet le même code inline + `procTab[g][pidx](vm)` ; `obdis` : noms + opérandes A_PROC2.
  - VM.Mod : constantes 88/89 + branches CASE (décodage via LSH/BAND, `TAG_PROC*2^56 + gid*2^48 + pidx`), loader TK_PROC.
  - erreurs propres : signature incompatible → erreur de compilation « procedure 'One' does not match type 'BinOp' » ; appel de NIL → « runtime error: call of NIL procedure ».
  - procs de niveau module uniquement (slink = frame appelant) ; closures = item suivant, et c'est la porte ouverte vers le **threaded code** dans VM.Mod.
- **closures** (26/11, même jour) — test `Closure.Mod` → **96/96** (24 ex × 4 moteurs).
  - `OP_PROCVAL` passe à **3 opérandes u32** (lmod, procIdx, steps) : `steps = 0xFFFFFFFF` (L2I → -1) = proc de niveau module → valeur taguée 0x03 ; sinon snapshot de la chaîne de `steps` slinks depuis la frame courante jusqu'à la racine dans un objet heap `CLOSURE_TAG = 0x40000001` : `[tag][gid][procIdx][nframes][par frame: nlocals, cellules...]`.
  - `OP_CALLP` : valeur 0x03 → appel direct (slink = frame appelant) ; ref heap `CLOSURE_TAG` → matérialise les frames capturées sur la pile (racine d'abord), pousse la frame du callee avec `extra = n` (frames capturées à dépiler) et `cref` (objet closure).
  - `OP_RET` (`rtLeaveFrame` dans rt.c, partagé obvm et code ob2c) : dépile `1 + extra` frames et **réécrit** les cellules capturées dans l'objet closure → état persistant (compteur : 100, 200, 307 ✓).
  - `Frame` gagne `extra`/`cref` (rt.h) ; `rtEnterBody`, `OP_CALL` et `OP_CALLP` les initialisent à 0.
  - parser : `tryEmitProcValue` accepte toute proc (steps = curLevel - level, sentinel si level 0) ; garde-fou : ident suivi de `(` = appel, pas valeur ; fonction 0-param sans `(` = appel implicite, pas valeur. `RETURN ProcIdent` supporté quand le type de résultat est procédural.
  - **bug lexer attraqué** : `lexSave`/`lexRestore` restauraient `ch` mais pas la position du `FILE*` → le lookahead consommé entre save et restore était perdu (`MakeAdder(5)` devenait `MakeAdder()`). Corrigé avec `ftell`/`fseek` dans `LexState.fpos`.
  - VM.Mod : `fextra`/`fcref`, `scratch`, branches OP_PROCVAL (snapshot via HeapAlloc) / OP_CALLP (matérialisation) / OP_RET (réécriture), init frame 0.
  - ob2c : `OP_PROCVAL` → `rtProcVal(...)`, `OP_CALLP` → `rtCallP` + `procTab[tf->mod][tf->proc](vm)`, `OP_RET` → `rtLeaveFrame(vm); return;`, `OP_CALL` pose extra/cref = 0 ; obdis : OP_PROCVAL = A_CALL (3 u32).

## 27/11/2026

- **threaded code dans VM.Mod** (dernier item du groupe A) — la boucle `Run` ne décode plus d'opcode : chaque slot d'instruction du code guest contient directement une **valeur procédurale** (handler), et le dispatch fait `h := PROCV(code[cofs+pc]); INC(pc); h()`. **96/96** (24 ex × 4 moteurs).
  - prédéfinis de cast ajoutés au compilateur (identité, zéro code émis) : `PROCV(LONGINT): PROCEDURE()` et `PROCC(PROCEDURE()): LONGINT` (type `typeProc0` dans model.c) — nécessaires pour lire/écrire les valeurs proc dans un `ARRAY OF LONGINT`.
  - VM.Mod : les ~90 branches du `CASE` de `Run` extraites en procédures module-level `H_OP_*` (générées par script), table `handlers: ARRAY OP_COUNT OF Handler` remplie par `InitHandlers()` ; variables de `Run` promues en globales ; `OpLen(op)` pour la traduction ; au chargement, chaque proc est traduit : slot opcode → `PROCC(handlers[op])`, opérandes copiés octet par octet (layout identique, les offsets de saut restent valides). **Chausse-trappe** : JUMPTABLE — `n` doit être recopié en 4 cellules-octet, pas 1 (bug attrapé par dump : « call of NIL procedure »).
  - **bug lexer réécrit** : `lexSave/lexRestore` avec `ftell`/`fseek` ne marche pas fiable en mode texte Windows (le lookahead était rejoué en double) → remplacé par un **pushback de tokens** (historique `hist[]` + pile `pb[]` dans nextSym ; restore = rejoue les tokens consommés depuis le save, seulement si même fichier — le cas import switch de `src` n'en a pas besoin).
  - perfs Queens : VM.Mod natif (ob2c+gcc) **569 → 433 ms (×1,3)** ; VM.Mod sur obvm ~inchangé (1080 ms, le coût host domine). Le threaded code ouvre la voie aux superinstructions (fusion d'instructions au chargement).
- **petits items restants** (27/11, groupe A) — `VAR` record params + variables record en ligne + `ARRAY OF RECORD` ; test `RecVar.Mod` → **100/100** (25 ex × 4 moteurs).
  - `VAR pt: Point` accepté : le record occupe `payload` cellules en ligne (frame/segment global) ; `typeSizeCells` = payload pour les records.
  - parseDesignator : traque un `hdr` (2 = record heap via pointeur `p^`/`p.f`, 0 = record en ligne/élément de tableau) ; accès champ = `addr + hdr + offset` ; valeur record (M_VAL) = son adresse ; `gDesigHdr` exposé pour l'assignation (`rhs + hdr`, `COPY payload`).
  - `VAR` record param : l'argument effectif passe en **M_ADDR** (payload addr, hdr appliqué) — `pt`, `p^`, `a[i]` marchent tous.
  - `ARRAY OF Record` : **bug trouvé** — la taille heap était `ndim+2+total` (éléments), ignorant le payload → débordement sur l'objet heap suivant (écrasait la string `","`). Corrigé : `typeElemCells` (payload si record), header `total` = nombre de **cellules**, index multiplié par `elemCells` avant `OP_ELEM_ADDR`, `COPY` de tableau × elemCells, `heapObjSize`/`allocArrayObj` idem. VM.Mod : `telem` stocké au chargement, `ElemCells`, `ObjSize`/`AllocArray` idem.
  - params record **valeur** : refusés explicitement (utiliser `VAR`).
  - `SYSTEM.VAL/ADR/GET/PUT` : pas implémentés, pas de besoin réel constaté (PROCV/PROCC couvrent les casts).
- **Conformité rapport Oberon-07** (27/11 soir) — vérifié contre l'EBNF officiel (`Oberon07.Report.pdf` rev. 3.5.2016, `people.inf.ethz.ch/wirth`) : `statement = [assignment | ProcedureCall | IfStatement | CaseStatement | WhileStatement | RepeatStatement | ForStatement]` — **LOOP/EXIT et WITH n'existent pas en Oberon-07** (ce sont des mots d'Oberon-2 ; WITH est remplacé par le CASE de type, LOOP par le WHILE...ELSIF « forme de Dijkstra »). Implémenté dans le stage-0, **aucun opcode nouveau** (donc VM.Mod/ob2c inchangés) → **112/112** (28 ex × 4 moteurs) :
  - `WHILE c1 DO S1 {ELSIF c2 DO S2} END` : boucle gardée — chaque itération exécute la première garde vraie puis reboucle sur c1 ; sortie quand toutes fausses. Codegen : `L: c1; JZ next; S1; JMP L; next: c2; JZ ...`. Test `WhileElsif.Mod` (trace vérifiée à la main : 15 / 100).
  - `CASE p OF T1, T2: S1 | T3: S2 ELSE S3 END` (CASE de type, sélecteur POINTER TO RECORD) : étiquettes = types ; runtime `ISTYPE` (qui marche déjà sur la chaîne d'extension via `vmTagBase`) + `CHECKTYPE` sur le slot sélecteur ; **narrowing statique** : si le sélecteur est une variable simple (détecté par peek `lexSave`/`readFirstIdent`/`lexRestore`, vrai si suivi de `OF`), son type est temporairement celui de l'étiquette dans la branche (comme OPP de Wirth) → `sh.r` compile dans `CASE sh OF Circle:`. Test `TypeCase.Mod` (Shape/Circle/Rect : `circle r=3`, `rect 4x5`, `shape`).
  - `CAP(c)` prédéfini (seul prédéfini du rapport qui manquait) : expansion inline en opcodes existants (`STORE/LOAD_LOCAL temp`, `IGE/ILE/AND`, `JZ`, `ISUB 32`). Test `CapDemo.Mod` (`OBERON`, `AZ7`).
  - `WITH` reste une **extension** documentée (hors rapport mais gardé, testé par `WithDemo.Mod`).
- **Module builtin `SQLite`** (27/11, FFI niveau 1) — amalgamation officielle **vendue** dans `bootstrap/ext/sqlite/` (sqlite3.c/h 3.54.1, téléchargée via curl depuis sqlite.org, sans TCL), compilée une fois en `ext/sqlite/sqlite3.o` (mis en cache) et **linkée statiquement** dans `obvm.exe` et dans les binaires natifs ob2c — on n'utilise PAS `C:\Windows\System32\winsqlite3.dll` (les exécutables restent autonomes). `C:\Local\Tools\sqlite3` (DLL + .def) reste une alternative dynamique si besoin.
  - glue dans `src/sqlite_glue.c` (`sqliteBuiltin`, ids 60–70), hook dans `rt.c:callBuiltin` (`id >= 60`) + `builtinHasResult`/`builtinNparams` ; un seul endroit couvre obvm, natif ob2c et VM.Mod-hôte.
  - API Oberon : `DB`/`Stmt` = LONGINT (handles `sqlite3*`/`sqlite3_stmt*`), `Open/Close/Exec/Prepare/Step/ColumnInt/ColumnText/ColumnDouble/ColumnCount/Finalize/Errmsg` ; parser : module `SQLite` enregistré dans `makeBuiltinModules` + `installImport`.
  - marshalling : chaînes Oberon (1 CHAR/cellule) → `char*` NUL via buffer C temporaire ; écriture inverse pour `ColumnText`/`Errmsg` (tronquées à `LEN(buf)-1`, terminées par 0X). **Aucun callback C→Oberon** (pas de réentrance de la VM) : `Exec` sans callback + boucle prepare/step.
  - `REAL` = bits du double dans la cellule (`cellFromDouble`/`cellToDouble`) → `ColumnDouble` direct.
  - VM.Mod : wrappers dans `CallBuiltin` (branches 60–70) qui forwardent vers les builtins host, + constantes + `BuiltinNparams`/`BuiltinHasResult` mises à jour (bug attrapé : sans elles, `base := sp - 0` → segfault).
  - test `examples/SqlDemo.Mod` (base `:memory:`, create/insert/select/erreur) sur les **4 moteurs** → 116/116. Build : `build.sh`/`Makefile`/`run_tests.sh` mis à jour (native : `gcc ... src/sqlite_glue.c ext/sqlite/sqlite3.o`).
- **FFI générique + DLL loadables** (27/11, remplace l'intégration SQLite statique de l'après-midi) — `src/ffi_glue.c`, builtins SYSTEM ids 80–89, hook `rt.c:callBuiltin` (id >= 80) : `CALLC(fn,n,a0..a7)` (appel C via prototypes fixes F0..F8 → ABI Windows x64 géré par gcc, retour RAX, max 8 args entiers/pointeurs, flottants exclus), `LOADLIB`/`SYMBOL`/`FREELIB` (LoadLibraryA/GetProcAddress — **DLL chargées à l'exécution**, plus de link statique), `CSTR`/`STR`, `MALLOC`/`FREE`/`PEEK`/`POKE`. Wrappers VM.Mod (CallBuiltin 80–89 + tables). L'amalgamation vendue (bootstrap/ext) et sqlite_glue.c sont supprimés ; ids 60–70 réservés (erreur runtime explicite si vieux .obc).
- **`lib/Sqlite.Mod` : binding SQLite 100 % Oberon** au-dessus du FFI (LOADLIB "sqlite3.dll", repli `C:\Local\Tools\sqlite3\sqlite3.dll`, 10 SYMBOL, CALLC/CSTR/MALLOC/PEEK) — `examples/SqlDemo.Mod` identique sur les 4 moteurs → 116/116.
- **bug sémantique trouvé et corrigé** : les bodies (proc 0) des modules IMPORTÉS ne tournaient jamais (seul le module 0) → `pOpen = 0` → segfault. Corrigé : `rtEnterBody` (rt.c) empile une frame par module (main en bas, dépendances d'abord), `ob2c.c` génère `while (running && fp>0) procTab[fr->mod][fr->proc](vm)`, idem dans `VM.Mod` (Run). Les exemples existants n'avaient pas de body d'import → aucun changement pour eux.
- note perf : aucun impact runtime (code FFI inerte si non appelé) ; binaires un peu plus gros (ffi_glue ~Ko), aucun link de grosse lib.
- **28/11 — layout installé OBERON_HOME / OBERON_PATH** (proposé par jml, validé) :
  - `module.c` : `obExePath` (GetModuleFileNameA / readlink /proc/self/exe), `obOberonHome` (env OBERON_HOME, sinon dir de l'exe sans /bin final), `obSearchDirs` (D, D/../lib, D/../../lib, puis OBERON_PATH = "." en tête + entrées env (sep ';' Windows / ':' POSIX) + $OBERON_HOME/lib en fin si absent), `findModuleFile(name, dir, allowMod, ...)` premier trouvé gagne (surcharge). Utilisé par obc (allowMod=1 : .obc puis .Mod compilé à la volée), obvm et ob2c (allowMod=0).
  - builtins SYSTEM 90 GETENV / 91 EXEPATH (ffi_glue.c) ; VM.Mod réimplémente la même recherche en Oberon (TryDirs/OberonHome, tableau plat `dirs` 80x256 — pas de tableau-de-tableaux, voir bug ci-dessous).
  - `build.sh`/`Makefile` : binaires dans `build/bin/`, lib copiée+précompilée dans `build/lib/`, sqlite3.dll copiée à côté des exes (LOADLIB la trouve) ; run_tests.sh utilise build/bin et exporte OBERON_HOME=build.
  - vérifié à la main : run depuis /tmp sans env (dérivation OBERON_HOME=build, Sqlite trouvé dans build/lib) ; OBERON_PATH=A;B vs B;A → le premier gagne (surcharge ✅).
- **bugs trouvés en passant** :
  - `gTypeStamp` initialisé à 1 (0 faisait échouer le garde `visited` à la parse : types composites des variables LOCALES non enregistrés → .obc corrompu, « truncated .obc string » ; fix : findTypeRef fallback appelle registerTypeDeep en profondeur).
  - adressage d'un élément de tableau comme param VAR array pas fiable → VM.Mod n'utilise plus de ARRAY OF ARRAY local (tableau plat + helpers). Note : indexation `a[i][j]` non supportée (seulement `a[i, j]`).
- **28/11 (soir) — OCS.Mod : le scanner en Oberon (début de l'auto-hébergement)** :
  - `selfhost/OCS.Mod` (~430 lignes, 26 procs) : port fidèle de `lexer.c` — constantes `S_*` exportées (valeurs = enum lexer.h), `Token`/`LexState`, pushback 1 char + hist[8]/pb[8] de Token, commentaires imbriqués, nombres (hex `H`/`X`, réel, `..`), identifiants + chaîne de IF pour les mots-clés (pas de `=` sur chaînes), `ReadString`/`ReadCharLit`, vars exportées `sym/line/ival/rval/cval/name/sval/slen`. `RecordTok`/`ApplyTok` en boucles manuelles (ne PAS passer un champ tableau inline de record en param open array).
  - `examples/LexDump.Mod` : dump des tokens du fichier en argv[0] ; test ajouté aux 4 phases de run_tests.sh → **120/120** (30 exemples × 4 moteurs).
  - **3 bugs attrapés et corrigés** (ne pas régresser, voir REPRISE.md) :
    1. `LoadMod` (VM.Mod) utilisait `nc` non déclaré (section consts ajoutée la veille) → VM.Mod ne recompilait plus.
    2. `RefToStr` (VM.Mod) : `IF … (heap[…]=0) THEN i := total` → `n = total` → `buf[n]` hors limites. Remplacé par `WHILE (i<total)&(i<LEN(buf,0)-1)&(heap[…]#0)`.
    3. **payload des records avec champs tableau** : `completeRecord` utilisait `typeSizeCells` (slot : array = 1 réf) → `Token` avait payload=8 au lieu de 4166 → `hist: ARRAY 8 OF Token` alloué trop petit → écrasement de l'en-tête du tas. Fix : nouvelle fonction `typeInlineCells` (array = `total × ElemCells(elem)`) utilisée pour les offsets de champs. La VM C avait survécu par chance (ordre d'allocation), VM.Mod crashait.
    4. **indexation tableau inline** (champ record / élément record) : `parseDesignator` émet désormais `OP_AADD` (payload + index) au lieu de `OP_ELEM_ADDR` (qui exige une réf heap nue) — flag `addrIsPayload`. Crash `OCS.RecordTok` sur `t.name[i]` sinon.
  - vérifié : LexDump sur VM.Mod (Oberon) = sortie identique à obvm C (31 lignes sur Hello.Mod).
- **28/11 (nuit) — OC.Mod : LE COMPILATEUR EN OBERON, auto-hébergement atteint 🎉** :
  - `selfhost/OC.Mod` (~2900 lignes, 103 procs) : port complet du parser single-pass C sur OCS.Mod — modèle (Type/Obj/Proc/Field, noms en `StrRef = POINTER TO ARRAY OF CHAR`), table de symboles par scopes, expressions avec folding des constantes, tous les statements (IF/ELSIF/WHILE-ELSIF/REPEAT/FOR/CASE value+type/WITH/RETURN), modules builtin Out/In/Files/SYSTEM (ids copiés), **imports réels** (LoadObc = port de loadModuleFile : types+membres, impCache, FindObc avec le chemin de recherche OBERON_HOME/OBERON_PATH), **FORWARD**, **writer .obc byte-identique** (blocs de code chaînés par proc, 4096 octets, PatchByte/Patch32).
  - vérifié : les **31 exemples** compilés par OC.Mod produisent un .obc **octet-identique** au stage-0 C (`/tmp/octest.sh` : 32/32) ; les .obc produits par OC tournent correctement sur les 4 moteurs.
  - **point fixe d'auto-compilation** : `obvm OC.obc OC.Mod -o selfhost/OC2.obc` (OC2 dans selfhost/ pour que `D/../../selfhost` trouve OCS.obc) puis OC2→OC3.obc ; `cmp OC.obc OC3.obc` **identique** ; OC2 recompile Primes à l'identique.
  - `tests/run_tests.sh` : phase **PASS-OC** (cmp .obc OC vs stage-0) pour chaque exemple → **151/151** (31 ex × 4 moteurs + 31 PASS-OC).
  - chausses-trappes OC.Mod documentés dans REPRISE.md (pas de champ tableau inline de record en param open array, `&` non court-circuitant, INC/DEC = INTEGER, pas expr (12/12 corrigé) = consts locales, OCS.Open lit déjà le 1er token, HALT = ident pas mot-clé).
  - `examples/Fwd.Mod` ajouté (FORWARD, 31e exemple, expected auto-enregistré).
  - bugs corrigés dans la foulée : `OCS.ParseReal` arrondi correctement (mantisse exacte + une seule échelle 10^k, colle à strtod) ; lexer C : `S_FORWARD`=65 append-only, `Obj.forward`, parser FORWARD (reset nparams/nlocals/code à la déclaration réelle).
- **28/11 (soir tard) — `ob2c --embed` : exécutables natifs 100 % autonomes** :
  - le C généré par `ob2c` chargeait encore le `.obc` au démarrage (métadonnées : types, globales, chaînes, imports) — l'exe natif n'était pas autonome.
  - fix : `module.c` refactorisé — parseur `.obc` sur **curseur mémoire** (`Rd`, `rU8/rU32/rU64/rStr(Rd*)`) + `loadModuleMem(data,len)` ; `loadModuleFile` = wrapper qui lit le fichier en mémoire. `rt.c` : `vmInit()` + `loadModMem()` extraits, nouveau **`vmLoadMem(data,len,dir)`** (module principal en mémoire, imports toujours via le chemin de recherche).
  - `ob2c -e|--embed` : embarque le `.obc` principal en `static const unsigned char obc_embed[]`, `main` généré appelle `vmLoadMem(obc_embed, sizeof obc_embed, ".")` et `vmSetArgs(argc-1, argv+1)` → **l'exe tourne sans le .obc** ; imports via `OBERON_PATH`/`$OBERON_HOME/lib`.
  - vérifié à la main : Hello embarqué tourne depuis un répertoire sans le .obc ; UseMath embarqué trouve MathLib via OBERON_HOME/lib. Bug attrapé : le peek de la section consts (`cbyte`) consommait un octet de trop (`r.pos++` en trop vs l'ancien `ungetc`) → « truncated .obc » ; corrigé.
  - `tests/run_tests.sh` : nouvelle phase **PASS-EMBED** (ob2c --embed + gcc + run depuis un répertoire scratch SANS le .obc, OBERON_PATH=examples;selfhost;lib) pour chaque exemple.
- **28/11 (nuit) — tas élargi pour les gros programmes** :
  - `rt.c:vmInit` : tas initial 4096 → **1M cellules (8 Mo) par défaut**, plancher réglable via **`OBERON_HEAP`** (en cellules, min 4096) ; le tas continue de croître dynamiquement (realloc ×2) au-delà.
  - `selfhost/VM.Mod` : `HEAPSIZE` 1M → **4M cellules (32 Mo)** (tas fixe, alloué comme tableau global).
  - vérifié : `Heavy.Mod` (NEW d'un tableau de 3M LONGINT = 24 Mo + stress 200k NEW/DISPOSE) OK sur obvm ; `HeavyVM.Mod` (3M cellules — impossible avant sous VM.Mod) OK via VM.Mod. Note perf : chaque NEW remet à zéro le bloc (600G écritures sur le stress 200k×3M → ~5 min) — sémantique conservée.
- **29/11 — tas : défaut modeste + configuration (env / fichier prop)** (correction demandée par jml : un gros tas en dur ralentit le démarrage de la VM) :
  - `rt.c:vmInit` : tas initial **8192 cellules (64 Ko) par défaut** (avant : 4096, puis 1M) ; croissance dynamique ×2 toujours en place au-delà.
  - configuration du plancher, par priorité : **`OBERON_HEAP`** (env, cellules, suffixes K/M/G) > **`oberon.prop`** (clé `heap=...`, format Java properties : `key=value`, `#` commentaires ; cherché dans le CWD puis `$OBERON_HOME/oberon.prop`) > défaut 8192. Min 1024.
  - `module.c` : nouveau `obPropLong(key, dflt)` + `obParseSize()` (suffixes K/M/G).
  - `selfhost/VM.Mod` : `HEAPSIZE` ramené à **1M cellules (8 Mo)** (tableau fixe, compile-time ; 4M était trop lourd à chaque démarrage). Pour un tas VM.Mod dynamique il faudrait `NEW(p, n)` — candidat futur.
  - vérifié : défaut 8192 + croissance (Small 100k ok) ; `oberon.prop` heap=300000 dans CWD ok ; prop dans $OBERON_HOME ok ; `OBERON_HEAP=2M` ok et prioritaire sur le prop.
- **29/11 — GROUPE C TERMINÉ : backend C dans OC.Mod, auto-compilation NATIVE atteinte 🎉🎉** :
  - OC.Mod a maintenant un **émetteur C** (port fidèle de ob2c.c, ~600 lignes Oberon) : `obvm OC.obc X.Mod -c -o X.c` (option `--embed` pour embarquer le .obc → exe autonome). Le bytecode reste l'IR : OC parse → écrit le .obc → le déplie en C (une fonction par proc, goto, procTab, main vmLoad/vmLoadMem).
  - sweep `tests/oc_c_sweep.sh` : **31/31 PASS-OCC** (OC -c → gcc → run == attendu, tous exemples dont imports/closures/SQLite).
  - **POINT FIXE C** : `obvm OC.obc OC.Mod -c -o OC.c` (4,4 Mo, 119 procs) → gcc → `oc2.exe` (compilateur natif 100 % Oberon) → `oc2.exe OC.obc OC.Mod -c -o OC.c` → `cmp` **identique** ; oc2 recompile Primes byte-identique au stage-0.
  - `run_tests.sh` : nouvelle phase **PASS-OCC** par exemple.
  - bugs lexer corrigés (ne pas régresser) : l'échappement `""` dans les chaînes avait un double `adv()` qui sautait un caractère — aucun code existant ne l'utilisait, révélé par les chaînes C émises : fix dans `lexer.c` (1 adv) et `OCS.Mod` (1 Adv). Chausses-trappes OC.Mod : `NEW` sur champ de record indexé ne pose pas la valeur (utiliser une variable temporaire) ; `LEN` sur champ tableau d'un param VAR record voit nil (utiliser un tableau global de StrRef, `cPaths`) ; `INC(j,k)` corrigé 12/12 (n = expression quelconque, cf. rapport §10.2) ; `i` d'index doit être INTEGER (pas LONGINT) ; chaînes = guillemets `"` avec `""` comme échappement (pas de `\n`, pas de `'` comme délimiteur).
- **29/11 (soir) — conformité report : BYTE, PACK, UNPK implémentés** :
  - `BYTE` (type prédeclared 0..255, compatible INTEGER dans les deux sens, §6.1 du report) : nouveau `TK_BYTE` (append-only), `typeByte`, règles dans `typeAssignable`, normalisation BYTE→INTEGER dans les expressions, et **contrôle de domaine 0..255** à l'assignation/param/RETURN via builtin `B_BYTECHK`=92 (1 param, 1 résultat, la valeur reste sur la pile). Trap vérifié : `b := 300` → runtime error.
  - `PACK(VAR x: REAL; n: INTEGER)` / `UNPK(VAR x: REAL; VAR n: INTEGER)` (§10.2) : builtins `B_PACK`=93 / `B_UNPK`=94. C : `ldexp`/`frexp` (UNPK : x = m*2^e → x:=2m, n:=e-1, donc 48 → 1.5 x 2^5 ✓). VM.Mod : version arithmétique (boucles ×2/÷2, exacte en double) — le bit-surgery sur LONGINT signé était piégeux.
  - Porté partout : model/parser/rt/module/obdis (stage-0), VM.Mod (consts, tables, CallBuiltin), OC.Mod (consts, TypeAssignable, InstallPredefined, PredefinedStatement, EmitByteCheck, LoadObc) — OC émet du .obc byte-identique sur le nouvel exemple `BytePack.Mod`.
  - `BytePack.Mod` ajouté aux 6 phases de run_tests.sh + oc_c_sweep.sh.
  - note : PACK/UNPK du report concernent les REAL (mantisse/exposant), PAS l'alignement des champs de record — Oberon-07 ne prévoit aucun packing de record (les champs sont en cellules) ; pour du binaire portable, écrire champ par champ avec Files (déjà en place).
- **29/11 (soir tard) — FFI : limite des 8 args levée, 100 % portable** :
  - `ffi_glue.c` : prototypes C générés `F0..F32` (l'ABI — registres+pile — est géré par le compilateur C, donc portable x64-Windows / x64-macOS SysV / ARM64 sans aucun asm) + nouveau builtin **`CALLCA(fn, n, argsPtr)`** (id 95) : `n` (0..32) args lus dans un tableau int64 pointé (MALLOC + POKE). `CALLC(fn, n, a0..a7)` inchangé (compat, max 8).
  - Porté dans VM.Mod (const, tables, CallBuiltin → SYSTEM.CALLCA) et OC.Mod (const + module SYSTEM).
  - test `tests/out/ffi/FfiArgs.Mod` + `ffitest.dll` (gcc -shared, `sum20` à 20 args) : `CALLC` 8 args → 12345678, `CALLCA` 20 args → 210, identique sur obvm / VM.Mod / OC-obc ; OC byte-identique. (DLL chargée par chemin absolu — LoadLibraryA n'a pas trouvé le chemin relatif.)
  - Portabilité : le chargement dynamique (LoadLibraryA/GetProcAddress) reste Windows-only dans ffi_glue.c — pour macOS/Linux il faudra un #ifdef (dlopen/dlsym, .dylib/.so) ; le reste (bytecode, VM, OC) est déjà portable. Note Mac x64 = ABI SysV (RDI/RSI/…) ≠ Windows (RCX/RDX/…) : géré gratuitement par les prototypes C.
- **29/11 (nuit) — réorganisation en librairie partagée `liboberon.dll`** :
  - `build.sh`/`Makefile` : les 8 modules helpers C (`ob lexer model module parser rt vm ffi_glue`) sont compilés une seule fois en `.o` puis linkés en **`build/lib/liboberon.dll`** (`-shared -Wl,--out-implib,liboberon.dll.a -Wl,--export-all-symbols` ; auto-import MinGW pour les globales data cross-TU). Les 4 outils ne compilent plus que leur `main` et linkent `-Lbuild/lib -loberon` (65–80 Ko au lieu de ~1 Mo statique).
  - **`build/include/`** : tous les `src/*.h` copiés — le C généré par ob2c/OC (`#include "rt.h"`) se compile désormais par `-I$OBERON_HOME/include -L$OBERON_HOME/lib -loberon -lm`, sans les sources.
  - Au run, Windows trouve la DLL via le **PATH** : `build/lib` y est ajouté (build.sh, run_tests.sh, oc_c_sweep.sh l'exportent ; `setx PATH "%PATH%;%OBERON_HOME%\lib"` pour l'installation finale — documenté dans docs/INSTALL.md).
  - run_tests.sh + oc_c_sweep.sh : les 5 sites gcc natifs passent à `$INC $RTLIB` (`-Ibuild/include -Lbuild/lib -loberon`), `FFI_O` supprimé.
  - Vérifié : build propre, smoke test obc/obvm/ob2c+gcc natif OK, **tests 224/224**.
  - docs : INSTALL.md (layout bin/lib/include, PATH, commandes gcc), REPRISE.md, README mis à jour.
- **29/11 (nuit) — sqlite3.dll déplacée dans OBERON_HOME/lib** :
  - build.sh/Makefile copient désormais `C:\Local\Tools\sqlite3\sqlite3.dll` dans `build/lib/` (et plus dans `build/bin/`) : comme `lib/` est obligatoirement sur le PATH (pour liboberon.dll), `LoadLibraryA("sqlite3.dll")` la trouve là aussi — plus de DLL externe dans `bin/`.
  - Vérifié : SqlDemo tourne avec la DLL uniquement dans build/lib (trouvée via PATH), tests **224/224** (SqlDemo PASS dans les 6 phases).
  - docs INSTALL.md / README mises à jour.
- **29/11 (soir) — VM.Mod : fusion de peephole au chargement + boucle de dispatch allégée** :
  - 12 superinstructions **locales au threaded code** (ids 100–111, jamais écrits dans le .obc) : `F_LL_BIN`, `F_LC_BIN`, `F_STK_L_BIN`, `F_LL_BIN_ST`, `F_INC_L`, `F_MOV_LL`, `F_GG_BIN`, `F_GC_BIN`, `F_STK_G_BIN`, `F_GG_BIN_GST`, `F_INC_G`, `F_MOV_GG`. Principe : une séquence reconnue est remplacée par UN slot handler suivi des octets originaux (i+1..len-1) — **longueur totale identique**, donc les cibles de saut (offsets d'octets) restent valides, aucun remap. Pre-pass `ScanTargets` (JMP/JZ/JNZ/JUMPTABLE) + garde `NoTgt` : on ne fusionne jamais à travers une cible de saut. Handlers fusionnés lisent les opérandes aux offsets originaux (orig i+k → cofs+pc+(k-1)) ; `IntBin` reproduit exactement la sémantique des H_OP_* (ToI32 pour IADD/ISUB/IMUL, check division par zéro, comparaisons 0/1).
  - Boucle `Run` : on ne resynchronise cur/cofs/pc depuis la frame que quand fp a changé (call/ret) — CALL/CALLP sauvent eux-mêmes fpc[fp-1] := pc ; plus d'écriture `fpc[fp-1] := pc` à chaque instruction.
  - Mesures `Bench` (20M itérations) VM.Mod **natif** : 141124 ms → 118146 (fusion) → **93078 ms** (×1,52) ; obvm C = 2642 ms. Sorties identiques (acc=571428651428562, Queens 92). Suite complète : **225/225**.
  - Chausses-trappes : INC(x, expr) exige une constante dans notre dialecte ; offsets des handlers fusionnés = offsets originaux - 1 (pc pointe après le slot handler).
- **29/11 (soir) — recommandation d'usage documentée** (docs/INSTALL.md §0, lien depuis le README) : binaire performant livré = `ob2c`/`OC -c` (+ `--embed`) + gcc (~0,4–0,6 s sur Bench vs 2,6 s obvm vs 93 s VM.Mod natif) ; dev/test rapide = `obc`+`obvm` ; oracle sémantique = phases PASS-VM/PASS-VMN ; évolution du langage = `selfhost/OC.Mod` (source de vérité, parser C du stage-0 figé).
- **29/11 (soir) — réorganisation : build/ à la racine du projet** :
  - `bootstrap/build.sh` et `bootstrap/Makefile` supprimés. Nouveau `Makefile` racine (Linux/MSYS2, détection OS via uname, rpath `$ORIGIN`-absolu vers build/lib sous Linux) + `build.cmd` (Windows cmd.exe, gcc winlibs 16.2.0 auto-détecté). Les deux produisent `build/{bin,lib,include,gen,obj}` à la racine = notre OBERON_HOME local.
  - `build/bin/` : **obc obvm obdis ob2c** (bootstrap C, linkés `-loberon`) + **obcc** (OC.Mod compilé par lui-même : `obc OCS.Mod; obc OC.Mod; obvm OC.obc OC.Mod -c --embed -o build/gen/obcc.c; gcc`, OCS.obc copié dans build/lib pour le runtime) + **obcvm** (`obc VM.Mod; ob2c VM.obc --embed -o build/gen/obcvm.c; gcc`). obcc produit un .obc byte-identique au stage-0 (vérifié), obcvm exécute les exemples en natif embarqué.
  - run_tests.sh / oc_c_sweep.sh : chemins migrés vers `$PROOT/build/...`, suffixe d'exe détecté (`uname`), nouvelles phases **PASS-OBCC** (cmp .obc) et **PASS-OBCVM** (run + diff) quand les binaires existent → **322/322**.
  - `.gitignore` : `/build/` à la racine. Docs README/INSTALL/REPRISE à jour.
- **29/11 (soir) — build/lib auto-suffisant** : `make`/`build.cmd` copient désormais `selfhost/*.Mod` + `selfhost/*.obc` (OC, OCS, VM) dans `build/lib/` → un `$OBERON_HOME/lib` installé permet `obvm $OBERON_HOME/lib/OC.obc …` sans le répertoire selfhost (vérifié : .obc identique, VM.obc fait tourner Queens).
- **29/11 (nuit) — points TODO 7, 2, 5 faits** :
  - **Point 5 (langage)** : `MIN`/`MAX` prédéfinis (polymorphes INT/LONGINT/REAL, nouveaux opcodes append-only OP_IMIN..OP_FMAX = 90..95 dans ob.h, vm.c, obdis, ob2c, VM.Mod, OC.Mod) + `&`/`OR` **court-circuitants** (ext, sémantique Wirth-2 : JZ/JNZ + branche constante) dans parser.c et OC.Mod. Test `examples/MinMax.Mod` (vérifie que l'opérande court-circuité n'est pas évalué). 332/332.
  - **Point 2 (portabilité)** : `ffi_glue.c` — wrappers `obLoadLib`/`obGetSym`/`obFreeLib` avec `#ifdef _WIN32` (LoadLibraryA/GetProcAddress/FreeLibrary) sinon `dlopen(RTLD_NOW|RTLD_GLOBAL)`/`dlsym`/`dlclose` via `dlfcn.h`. Branche POSIX non testable ici (headers MinGW verrouillés Win32) — à valider sur Linux/macOS.
  - **Point 7 (docs)** : TODO.md (332/332, cases cochées), REPRISE.md (état 29/11 soir), LANGAGE.md (MIN/MAX, court-circuit, LOADLIB portable), FFI.md (portage marqué fait).
- **29/11 (nuit) — build.cmd step 7 réparé** : `copy /Y selfhost\*.Mod selfhost\*.obc %LIB%\` était invalide en cmd (deux wildcards source → « syntaxe incorrecte », masqué par >nul) ; remplacé par deux `copy` séparés. OCS.Mod est bien inclus (wildcard *.Mod/*.obc). Makefile : `cp selfhost/*.Mod selfhost/*.obc $(LIB)/` était déjà correct. build/lib contient désormais OC/OCS/VM .Mod+.obc.

## 01/12/2026

- **`SYSTEM.ADR` / `GET` / `PUT` / `VAL` implémentés** (rapport Oberon-07 §9.6), dans les **trois strates** (stage-0 C, `VM.Mod`, `OC.Mod`) :
  - builtins append-only **96 = ADR, 97 = GET, 98 = PUT** (OP_CALL mod=255) ; `VAL(T, x)` = **cas spécial du parser** (1er arg = type) : aucun code émis, identité cellule, type de retour = T.
  - `rt.c` : `memRead`/`memWrite` sur adresses taguées (0x00 pile / 0x01 global / 0x02 heap) — ADR = passthrough de l'adresse passée en VAR, GET = `memWrite(arg1, memRead(arg0))`, PUT = `memWrite(arg0, arg1)` ; `builtinNparams`/`builtinHasResult` mises à jour (96→1/result, 97/98→2, 99→2/result).
  - parser C + OC.Mod : membres SYSTEM déclarés avec un **nouveau marker `Type.anyType`** (« ANY » accepte n'importe quel type, règle en tête de `typeAssignable`/VAR-arg check) ; bug trouvé : les procs builtin sont identifiées par `mod == 255 && procIndex == id`, **pas** `o->modId`/`o->builtinId` (mkBuiltinProc renseigne `procIndex`).
  - VM.Mod : consts 96–99, `BuiltinNparams`/`BuiltinHasResult`, `CallBuiltin` (96 = identité, 97/98 via `MemRead`/`MemWrite`).
  - test `examples/SysAdr.Mod` (ADR/PUT/GET sur global, `VAL(LONGINT,x)`, `VAL(REAL, bits de 1.5)`, ADR champ record, ADR `arr[2]`, ADR `p^.b` via NEW) → sortie `99 99 / 99 1.5 / 70 8 / 55 / 3 44` identique sur **obvm C, natif ob2c+gcc, VM.Mod sur obvm**, et **OC.Mod émet un .obc octet-identique** au stage-0. Ajouté à `run_tests.sh` → **340/340 attendu** (32 ex × 8 phases + PASS-OC).
  - docs : LANGAGE.md (API SYSTEM + sémantique VAL), FFI.md (§2 API, §3.6 out-params via ADR), TODO.md (case cochée).

- **01/12 (soir) — limites VM.Mod montées + tas invité géant** : `MAXPROC` 64→256, `MAXTYPE` 96→256, `MAXSTR` 256→1024 (`selfhost/VM.Mod:83`) ; le tas invité n'est plus un tableau statique de 1M cellules mais un **gros objet tas `NEW(heap)` de `MAXHEAP`=64M cellules max** (`HeapArr = POINTER TO ARRAY MAXHEAP OF LONGINT`), ce qui permet à VM.Mod de charger/exécuter **OC.obc** (qui sinon échouait « too many types » puis « heap overflow » ; conso réelle mesurée : 21,5M cellules pour compiler Bench2 200 procs, 38,5M pour s'auto-compiler). Tests : **342/342**.
- **Bench compilateurs (4 colonnes, .obc octet-identique vérifié par cmp)** sur `Bench2.Mod` (54 Ko, 200 procs) : `obc.exe` C ≈ **80 ms** ; `obcc.exe` (OC.Mod→C→gcc natif) ≈ **233 ms** (×3) ; `obvm OC.obc` (OC.Mod sur VM C) ≈ **466 ms** (×6) ; `obcvm OC.obc` (OC.Mod sur VM.Mod natif) ≈ **12,9 s** (×160). Sur OC.Mod lui-même : 90 ms / 450 ms / 1,35 s / ~49 s. Conclusion : la chaîne 100 % Oberon (compilateur sur VM Oberon) fonctionne et produit le même bytecode, mais coûte ~2 niveaux d'interprétation — le chemin performant reste obc (C) ou obcc (natif).

- **01/12 (soir, 2) — revert du tas géant de VM.Mod** : le tas invité revient à un **tableau statique de HEAPSIZE=1M cellules** (état initial). Le tas `NEW(heap)` de 64M cellules (testé pour faire tourner OC.obc sur VM.Mod : bench colonne 4 = 12,9 s sur Bench2, .obc identique) est retiré — trop gourmand en commit mémoire. Les limites `MAXPROC/MAXTYPE/MAXSTR` = 256/256/1024 sont **conservées** (elles ne coûtent que quelques dizaines de Ko). À l'étude le 02/12 : tas VM.Mod extensible à la demande (arg / env / oberon.prop) — voir TODO.md.

- **01/12 (soir, 3) — fichier de propriétés PAR APPLICATION + SYSTEM.HEAPCAP** :
  - `module.c` : `obPropFileLong` (un fichier), `obPropLongApp` (global puis override par fichier app), `obAppPropsPath` (`<dir>/<name>.props` à côté du .obc ; embarqué : `<exedir>/<exebase>.props` via `obExePath`).
  - `rt.c` : `gAppProps` renseigné par `vmLoad` (depuis le chemin du .obc) / `vmLoadMem` (depuis l'exe) avant `vmInit` ; plancher du tas = `obPropLongApp("heap", 8192, gAppProps)`, puis `OBERON_HEAP` écrase tout. **Précédence : OBERON_HEAP > X.props > oberon.prop (CWD puis $OBERON_HOME) > 8192** — vérifié à la main (8192 / 262144 / 65536 / 131072).
  - builtin append-only **`SYSTEM.HEAPCAP(): LONGINT` = id 100** dans les 3 strates (parser.c, rt.c, VM.Mod `HEAPSIZE`, OC.Mod) — rend le tas observable.
  - test `examples/HeapProp.Mod` + 4 cas dans run_tests.sh (props app, env, défaut, natif ob2c+gcc).
  - Note : le tas de **VM.Mod** reste `HEAPSIZE` compile-time (1M) — l'extension à la demande via props/env reste à l'étude (02/12, TODO.md).

- **01/12 (soir, 4) — cohérence des extensions de fichiers de propriétés** : renommage
  `oberon.prop` → **`oberon.props`** (module.c/h, rt.c, README, INSTALL, REPRISE, TODO).
  Désormais cohérent : global = **`oberon.props`**, par application = **`<app>.props`**
  (à côté du `<app>.obc`, ou `<exe>.props` à côté de l'exe embarqué). L'ancien nom
  `oberon.prop` n'est plus lu. Précédence inchangée : `OBERON_HEAP` > `<app>.props` >
  `oberon.props` (CWD puis `$OBERON_HOME`) > défaut 8192. Vérifié : global 262144,
  app 65536 gagne, ancien `.prop` ignoré.

## 02/12/2026

- **Étape 1 du tas VM.Mod extensible — `ARRAY OF T` autorisé dans les déclarations de type (ext)**,
  dans parser.c (stage-0) et OC.Mod (parité byte-identique vérifiée, point fixe OK) :
  - `TYPE A = ARRAY OF T;` accepté (parseTypeDecl positionne `allowOpenArray`) ; `POINTER TO ARRAY OF T`
    et `POINTER TO A` (A open) acceptés comme base de pointeur.
  - Rejets conservés : `VAR x: A` (open array) et champ record open array → erreur explicite
    (« open array type only allowed as formal parameter or pointer base (NEW(p,n)) »).
  - Sérialisation .obc déjà OK (sentinelle 0xFFFFFFFF pour isOpen, module.c).
  - Test manuel `OpenArr.Mod` (TYPE OA = ARRAY OF INTEGER; P = POINTER TO OA) compile+run OK ;
  - NEW(p, n) = étape 2 (pas encore fait : NEW(p) sur pointeur open toujours refusé).

- **02/12 (soir) — étape 2 : `NEW(p, n)` (longueur runtime pour pointeur vers open array)**,
  nouvel opcode append-only **`OP_NEW_DYN` = 96** (`OP_COUNT` = 97), encodage type-op (u8 mod, u32 typeidx, 5 octets), `n` popé de la pile :
  - rt.c `rtNewDyn` (header `[-1, n, n*elemCells]`), rtDispose lit la taille dans l'en-tête objet pour les open arrays ; vm.c dispatch + case ; obdis (nom NEW_DYN, A_TYPEOP) ; ob2c (classe + émission C `rtNewDyn`) ; parser.c PD_NEW accepte `, expr` si pointee open array (sinon NEW(p) inchangé, message d'erreur clair).
  - VM.Mod : const, OpLen, `H_OP_NEW_DYN`, `handlers[OP_NEW_DYN]`, H_OP_DISPOSE lit l'en-tête pour open array. OC.Mod : const, OpLen, PD_NEW, émetteur C backend.
  - Test `examples/NewN.Mod` (NEW(p,10), LEN, index, NEW(p,4), DISPOSE) → `LEN=10 / 9 81 / LEN2=4 / NIL ok` identique sur obvm, natif ob2c+gcc, VM.Mod sur obvm ; OC.Mod parité byte-identique + point fixe OK. Ajouté à run_tests.sh → attendu 354/354.

- **02/12 (soir, 2) — tas invité de VM.Mod extensible (étapes 3+4 de l'étude)** : `heap` devient
  `HeapArr = POINTER TO ARRAY OF LONGINT` alloué par **`NEW(heap, floor)`** au démarrage, avec
  croissance **×2+1024** (`GrowHeap`, copie + DISPOSE) jusqu'à `MAXHEAP`=64M cellules — exactement
  la même formule que la VM C. Le floor est lu **en Oberon pur dans VM.Mod** (`PropLong`/`ParseSize`/
  `HeapFloor` via Files+GETENV) avec la **même précédence que la C** : `OBERON_HEAP` >
  `<invité>.props` (à côté du .obc invité) > `oberon.props` (CWD puis `$OBERON_HOME`) > 8192,
  clamp [1024, MAXHEAP], suffixes K/M/G. `SYSTEM.HEAPCAP` (VM.Mod) retourne `heapCap`.
  Vérifié identique à la C : props 65536 / env 131072 / global 262144 / défaut 8192 /
  croissance 8192→401068 (HeapGrow, NEW(p,200000)) — sur obvm **et** obcvm natif.
  **Cas final débloqué** : `obcvm tests/out/OC.obc Bench2.Mod` avec `OC.props` (`heap=64M`) à côté
  de OC.obc → compile en 14,3 s, .obc octet-identique au stage-0. Tests : HeapGrow ajouté
  (8 phases) → attendu 364/364.

- **02/12 (soir, 3) — sous-processus : `SYSTEM.RUN` / `CAPTURE` / `PIPE` (builtins 101–103)** :
  - nouveau glue C `bootstrap/src/proc_glue.c` (`obProcRun` = system()+exit code ; `obProcIO` =
    CreateProcessA avec **fichiers temp** pour stdin/stdout/stderr — handles marqués
    `HANDLE_FLAG_INHERIT` (bug trouvé : sans ça le fils voit des handles invalides) ; branche
    POSIX fork/dup2/execl("sh","-c")). Ajouté aux objets de build.cmd + Makefile.
  - parser.c : membres SYSTEM RUN(1)/CAPTURE(3)/PIPE(4) → LONGINT ; rt.c : cas 101–103
    (`strToArray` pour écrire retour dans les tableaux VAR), tables nparams/hasResult.
  - VM.Mod : consts, tables, `CallBuiltin` forward vers le host (`CopyToGuest`, buffers 8192 ;
    `RefToStr` passé en `VAR buf: ARRAY OF CHAR`). OC.Mod : consts + membres. obdis/ob2c : rien
    (appels builtins génériques). Parité OC byte-identique + point fixe OK.
  - test `examples/ProcRun.Mod` : `rc=3` (exit 3), `cap=0 [hello]`, `err=[oops ]`,
    `pipe=0 [a b ]` (sort via stdin) — identique obvm / natif / VM.Mod. 8 phases → attendu 374/374.

- **02/12 (soir, 4) — sous-processus livrés (voir commit 8e1d2b6)** ; plan 03/12 noté dans TODO.md :
  validation sous WSL2 (gcc/make à vérifier, dépôt à copier dans ~/oberon, `make` + run_tests.sh,
  adaptations connues : SqlDemo → libsqlite3.so.0, ProcRun → sh -c, branches POSIX de
  ffi_glue.c et proc_glue.c à valider pour la première fois).

## 03/12/2026 — validation WSL2 (Linux natif) ✅

- WSL2 (Ubuntu, gcc+make déjà installés) : dépôt copié dans `~/oberon` (éviter /mnt/c).
- `make` à la racine → build/bin/{obc,obvm,obdis,ob2c,obcc,obcvm} en ELF + liboberon.so.
  Fix Makefile : `-fPIC` + `-ldl` sur la branche non-Windows (SHLINK/LIBLINK/CFLAGS), et
  `install-headers` ajouté comme prerequisite des règles obcc/obcvm.
- `run_tests.sh` rendu portable : `LD_LIBRARY_PATH=build/lib` exporté (exés natifs hors
  build/bin), séparateur OBERON_PATH `;`(Win)/`:`(POSIX) via `$SEP`/`$OPATH`, filtre
  `TESTS="..."` optionnel. Bug trouvé : `run_occtest` exécutait `tests/out/$name.occ.obc`
  (fichier jamais produit — passait sur Windows grâce aux résidus de tests/out) →
  utilise maintenant `examples/$name.obc`.
- Résultat WSL2 (tests/out nettoyé) : **376/376, rc=0**. Branches POSIX validées pour la
  1ère fois : `ffi_glue.c` (dlopen/dlsym, SqlDemo via libsqlite3.so.0 — déjà installé) et
  `proc_glue.c` (fork/dup2/execl sh -c).
- Portabilité : `lib/Sqlite.Mod` essaie sqlite3.dll → C:\Local\Tools\... → libsqlite3.so.0 →
  libsqlite3.so. `examples/ProcRun.Mod` portable : détecte l'OS via GETENV("OS")=Windows_NT
  → `cmd /c …` vs `sh -c "…"` (guillemets via CHR(34), pas d'escape dans nos chaînes) ;
  sortie identique des deux côtés.

## 05/12/2026 — module builtin `Net` (TCP/UDP) + XDR pur Oberon ✅

- `bootstrap/src/net_glue.c` (nouveau) : sockets BSD — Winsock sous Windows
  (`#ifdef _WIN32`, WSAStartup lazy, link `-lws2_32` ajouté à build.cmd/Makefile),
  BSD natif sous Linux/macOS. Un socket = un `LONGINT` (0 = invalide), port 0 = éphémère.
- Builtin ids **104–114** (append-only) : `TCPListen/TCPAccept/TCPConnect/UDPBind/
  Send/Recv/SendTo/RecvFrom/Close/SetTimeout/GetPort`. Déclarés dans parser.c
  (module builtin `Net`, `installImport`), dispatch dans rt.c (`refToBuf`/`bufToRef`,
  `strToArray`, `memWrite` pour les VAR out). **Chausse-trappe trouvé** : `SendTo` prend `port`
  par valeur (z5={0,1,0,0,0}) — un VAR ici passait une adresse taguée comme port →
  sendto -1 → « index out of range » en aval. `SetTimeout` déclaré avec type de retour
  LONGINT (cohérence hasResult). VM.Mod : `IMPORT Net` + cases 104–114 dans CallBuiltin
  (buffers internes 8192, helpers `RefToBuf`/`BufToGuest`) ; OC.Mod : module builtin `Net`
  déclaré → `.obc` **byte-identique** au stage-0 sur NetDemo.
- `lib/Xdr.Mod` (nouveau, pur Oberon) : codec **XDR RFC 4506** (big-endian, pad 4) :
  `PutInt/GetInt` (i32), `PutLong/GetLong` (i64), `PutReal/GetReal` (double IEEE-754
  via `SYSTEM.REALBITS/BITSREAL`), `PutBytes/GetBytes`, `PutString/GetString`, `Pad`.
- `examples/NetDemo.Mod` + `tests/expected/NetDemo.txt` + TESTS_LIST : **loopback
  déterministe** (UDPBind(0)+SendTo/RecvFrom soi-même, TCPListen(0)+Connect+Accept+Send/Recv,
  ports éphémères non affichés) → passe dans les 8 phases (PASS, PASS-C, PASS-EMBED,
  PASS-OCC, PASS-VM, PASS-VMN, PASS-OBCC, PASS-OBCVM, + PASS-OC byte-cmp).
- **Bug pré-existant révélé** : `LOADLIB("sqlite3.dll")` résolvait vers la copie sqlite3.dll
  embarquée de le-chat-desktop (présente dans le PATH système) → segfault dans CALLC.
  Fix `lib/Sqlite.Mod` : charger d'abord **`$OBERON_HOME/lib/sqlite3.dll` (chemin absolu)**,
  puis nom nu, puis `C:/Local/Tools/sqlite3/sqlite3.dll`, puis `.so` Linux. SqlDemo à nouveau OK.
- Tests : run complet en cours après rebuild (build.cmd) — NetDemo 8/8 en partiel (122/122).
- Note outils : ne PAS compiler les cibles natives avec le gcc MSYS2 ucrt64 contre
  liboberon.dll winlibs (mix de CRT → segfault) ; utiliser le gcc winlibs 16.2.0 comme
  run_tests.sh (`CC=/c/Local/Tools/mingw64-16.2.0/bin/gcc.exe`).

## 05/12/2026 — renommage cohérent des binaires auto-hébergés : `obcc.exe` → `OC.exe`, `obcvm.exe` → `VM.exe`

- `build/bin/` contient désormais : `obc obvm obdis ob2c` (bootstrap C) + **`OC.exe`** (OC.Mod transpilé C, embarqué) + **`VM.exe`** (VM.Mod transpilé C, embarqué).
- Mis à jour : Makefile (cibles `$(BIN)/OC`, `$(BIN)/VM`, `$(GEN)/OC.c`, `$(GEN)/VM.c`), build.cmd, `bootstrap/tests/run_tests.sh` (phases renommées **PASS-OCN** / **PASS-VME**, artefacts `.ocn.*` / `.vme.*`), README.md, docs/INSTALL.md, docs/REPRISE.md, docs/AUTOHEBERGEMENT.md, TODO.md.
- Les entrées d'historique de ce journal conservent les anciens noms (obcc/obcvm) : ils y sont datés.
- Tests : run complet Windows + WSL2 après renommage (résultat dans l'entrée suivante / REPRISE.md).

## 05/12/2026 — doc : le runtime C (rt.c, ffi_glue.c, proc_glue.c, net_glue.c, …) est DANS liboberon.dll/.so

Clarification suite relecture du README : depuis la réorganisation `build/`, tous les modules
de glue sont dans `HELPERS` du Makefile → compilés dans `liboberon.dll`/`.so`. Un exécutable natif
se link donc simplement avec `gcc -O2 -I$OBERON_HOME/include x.c -L$OBERON_HOME/lib -loberon -lm`
(+ `-lws2_32` Windows / `-ldl` Linux) — plus besoin d'ajouter `src/ffi_glue.c` à la ligne gcc.
Lignes périmées corrigées : README.md (×3), docs/REPRISE.md, docs/FFI.md (en-tête).

## 05/12/2026 — décision : SET reste 0..31 (32 éléments, conforme au rapport Oberon-07)

Un SET = un masque de 32 bits (bit i = élément i présent) — pas un entier 31 bits.
Union/diff/intersection/IN = une seule opération bit-à-bit (vm.c `& 0xFFFFFFFFLL`,
range check 0..31 ; idem VM.Mod). Pour plus de 32 éléments plus tard : `lib/BigSet.Mod`
(bitset sur ARRAY OF LONGINT) + bibliothèque de structures (listes, piles, files,
hash map) en pur Oberon — ajouté au TODO.md.

## 06/12/2026 — design GC précis à refs taguées (docs/GC.md)

Constat : pas de GC aujourd'hui (free-list + DISPOSE manuel, cycles de pointeurs fuient,
tas croissant ×2). Option retenue : refs taguées partout (cellule = MK_HEAP_ADDR(idx),
NIL=0, format .obc inchangé) + mark-sweep précis tracant via les descripteurs de types
(records : rtTag -> champs ; tableaux : header gagne un typeIdx). Racines = stack,
frames (+cref closures), globals, strRefs. Déclenchement à l'alloc, croissance ×2 en
dernier recours. Phases : 1) strate C, 2) VM.Mod en Oberon pur, 3) rien côté OC.Mod.
Tests prévus : GcStress (cycles sans DISPOSE), non-régression 8 phases, DISPOSE+GC mixte.
Option filet : GC conservateur (phase 0) sans changement de représentation.

## 06/12/2026 — GC phase 1, stage A : refs de tas taguées partout (386/386 ✅)

Règle : une cellule contenant une ref de tas contient toujours `MK_HEAP_ADDR(idx)`
(`TAG_HEAP` octet haut, NIL=0) ; strip via `HEAP_IDX()` avant d'indexer `heap[]`.
Modifié : ob.h (MASK56/HEAP_IDX/IS_HEAP_REF), vm.c (CONST_S, TO_ADDR, NEW/NEW_DYN/
ALLOC_ARRAY, ELEM_ADDR, LEN, ISTYPE/CHECKTYPE, COPY_STR), rt.c (refToStr/refToBuf/
bufToRef/strToArray, fileAlloc/fileOf, allocArrayObj/rtNew/rtNewDyn renvoient tagué,
rtDispose strip, rtProcVal closure taguée, builtins 3/8/23/25/26/27/48/102/103),
ffi_glue.c (refToCStr/cStrToRef), ob2c.c (émission C idem), OC.Mod (émetteur C idem).
`strRefs` reste brut (tagué au push par CONST_S). Le format .obc ne change pas.
Tests : run complet 386/386 (les 8 phases, y compris VM.Mod/OC natifs).

## 06/12/2026 — GC phase 1 (B+C) : mark-sweep précis, 389/389

- **Stage B** : header tableau `[-ndim, dims…, cells, gtype, data…]` (hdr = ndim+3) partout
  dans la strate C + émetteurs (rt.c, vm.c, ffi_glue.c, ob2c.c, parser.c, OC.Mod) ;
  `Type.gtype`, `gTypes[]`, `gTagType[]` (tags record globalement uniques) dans rt.c ;
  **VM.Mod porté au même layout** (hdr ndim+3 + cellule gtype placeholder) — sinon le
  compilateur émet des offsets d'en-tête nd+3 que la VM guest lisait en nd+2.
- **Stage C** : `vmGC()` mark-sweep dans rt.c ; racines = stack[0..sp), frames[].cref,
  globals de chaque module, strRefs ; trace via gtype (tableaux) / gTagType (records) /
  scan brut (closures) ; `SYSTEM.GC` = builtin 115 (retourne heapUsed) dans les 3 strates.
  Déclenchement dans heapAlloc : findFree → vmGC → findFree → grow×2.
- **Bugs corrigés** (détails docs/GC.md §9) : `fileAlloc` retournait `int` (tronquait le
  tag 0x02 → FileDesc de OCS.f non racine → libéré → parse cassé) ; `findFree` prend
  parfois le bloc entier (reste < 4) mais le header objet reste en n → balayage du sweep
  désaligné → table latérale **`vm->blkSize[]`** (vraie taille de bloc) ; trace tableaux
  `gt > 0` excluait gtype 0 → `gt >= 0` ; realloc gTypes/gTagType/vmTagBase zeroés.
- **Tests** : `examples/GcStress.Mod` + `tests/expected/GcStress.txt` + `PASS-GC` dans
  run_tests.sh (heapUsed=91 stable sur 200k allocs cycliques) ; HeapGrow.txt maj
  (cap1=401074, le GC libère avant de croître) ; OCS.obc copié dans build/lib (build.cmd
  le fait, le build rapide qb4.sh aussi désormais).
- Suite complète : **passed: 389 failed: 0** (32 exemples × 8 phases + PASS-OC byte-cmp +
  PASS-GC). OC.exe/VM.exe natifs reconstruits (OC.exe byte-identique au stage-0).
- Phase 2 (GC en Oberon pur dans VM.Mod) : reste à faire.

## 06/12/2026 — GC phase 2 : VmGC() dans VM.Mod (tas invité), 391/391

- `VmGC()` en Oberon pur : mark-sweep **conservateur** (refs brutes côté guest) —
  racines = stack/fcref/globals/strRefs/scratch, trace par scan des cellules des
  objets marqués, en-tête valide = array (h0<0) | CLOSURE_TAG | FILE_TAG | tag record
  1..tagCounter. Déclenchement dans HeapAlloc invité (findFree → VmGC → findFree →
  grow×2) + SYSTEM.GC (115) appelle VmGC.
- **`blk[]`** : vraie taille des blocs côté guest aussi (même bug de reste < 4 que la
  phase 1) ; GrowHeap réalloue blk (copié), gcmark, gcw.
- GcStress via VM.Mod/VM.exe : heapUsed=235 stable (vs 91 précis en C), keep OK,
  déterministe. Nouveaux tests PASS-GCVM/PASS-GCVN + expected/GcStress.vm.txt.
- Suite : **passed: 391 failed: 0**.

## 09/12/2026 — validation WSL2 (Linux) : build + tests OK

- `rsync` du dépôt vers `~/oberon` (sans build/, .git, *.obc), puis `make -j4`
  (gcc/make Ubuntu WSL2) : produit build/bin/{obc,obvm,obdis,ob2c,OC,VM} +
  build/lib/liboberon.so (rpath $ORIGIN/../lib, aucun env requis) + modules lib.
  Note : avec -j4, une cible peut invoquer un binaire en cours de link ("Permission
  denied") → relancer make (ou -j1).
- Smoke : `obc Hello.Mod && obvm H.obc` OK ; `OC Hello.Mod` → .obc **byte-identique**
  au stage-0 ; `VM H.obc` OK.
- Suite `bootstrap/tests/run_tests.sh` sous WSL2 : **passed: 389 failed: 0**
  (toutes les phases dont PASS-GC/GCVM/GCVN et SqlDemo via libsqlite3 système).
  391 sous Windows (2 phases PASS-OC/OCN en plus dues à un .obc résiduel Windows).

## 09/12/2026 — mesures de perfs (Windows, GC actif)

- Queens : obvm C **62 ms** (64–70 ms avec `OBERON_NOGC=1` → coût GC négligeable),
  VM.Mod sur obvm ~2,5 s, VM.exe natif ~2,2 s.
- GcStress (400k allocs cycliques + GC) : **135 ms** sur obvm, heapUsed borné à 91.
- Auto-compilation OC.Mod par OC sur obvm : **1,5 s** (contre 73 ms pour le compilateur
  C obc) — les 53 s mesurés avant la correction du sweep (blkSize) étaient le GC
  cassé qui re-croissait le tas à chaque alloc.
- Knob de diagnostic ajouté : `OBERON_NOGC=1` désactive le déclenchement du GC à
  l'alloc (rt.c heapAlloc) — utile pour mesurer/comparer, inerte sinon.

## 10/12/2026 — BigSet + GC invité : deux vrais bugs de perf trouvés et corrigés

- **`lib/BigSet.Mod`** : ensembles d'entiers de taille quelconque (bitset sur
  `ARRAY OF LONGINT`, 64 bits/mot, croissance auto via `Ensure`) : New/Incl/Exl/Member/
  Empty/Card (popcount)/Union/Inter/Diff/Subset/Equal/ForEach/Clear. Le `SET` 0..31 du
  rapport Wirth reste tel quel. `examples/SetDemo.Mod` : petites opérations +
  crible d'Ératosthène N=10000 → **1229 premiers**, 9973 oui / 9990 non, Clear → vide.
  Doc `docs/modules/BigSet.md`. OC byte-identique C↔Oberon sur BigSet et SetDemo.
- **VM.Mod : le GC invité faisait >5 min sur SetDemo, corrigé en 3 temps** :
  1. `IsObjH(x)` prend désormais l'**index** candidat et valide le header
     (avant : une cellule de données négative était prise pour un header de tableau
     à ndim énorme → `GcObjSize` hors limites → crash/balayage monstre) ;
  2. tentative de seuil `gcNext` + condition `freeHead # 0` dans `HeapAlloc` :
     **abandonnée** — un tas plein de garbage bump-alloué a justement `freeHead = 0`
     (GcStress ne DISPOSE jamais) et c'est quand le GC est indispensable ; retour au
     déclenchement « GC à chaque findFree manquant » (comme la VM C), le tas invité
     restant borné grâce au fix IsObjH (GcStress VM.Mod : heapUsed 235 → **211**,
     expected régénéré) ;
  3. racines `strRefs` scannées jusqu'à `nstr[m]` (nb réel de chaînes du module)
     au lieu de MAXSTR=1024 × nmods à chaque GC.
- **VM.Mod : tampons locaux géants promus en globales** — `CallBuiltin` déclarait
  `ob, eb, ib, nb: ARRAY 8192 OF CHAR` (+ `hb, nm`: 256) en **locaux** : chaque appel
  builtin invité (chaque `Out.*` du programme hôte !) allouait ~33 000 cellules sur le
  **tas hôte** puis les rendait garbage → un `vmGC` hôte complet (tas ~6 M cellules,
  dont 4 M pour les 4 tableaux du tas invité) à chaque instruction. SetProbe (100 Incl) :
  38 s → **2 s**, SetDemo (crible 10000) sur VM.Mod : >5 min → **6 s**, VM.exe natif **4 s**.
  Leçon : en Oberon auto-hébergé, **jamais de grand tableau en local d'une proc hot**.
- Mesure de référence : `OBERON_NOGC=1` désactive le GC hôte (diagnostic), `OBERON_HEAP`
  fixe le tas initial. VM.exe reconstruit depuis le nouveau VM.obc (build/bin).

## 10/12/2026 (soir) — perf GC hôte : OC.Mod compilé par OC passe de 58 s à 2 s

Symptôme : `obvm OC.obc OC.Mod` mettait ~1 min (voire plus) avec le GC actif, 2 s avec
`OBERON_NOGC=1`. Diagnostic (compteur dans vmGC) : **5000+ GC × tas moyen 4M cellules**
(jusqu'à 9,7M) = 20 G visites de cellules. Le tas grossissait car les gros blocs
(CodeBlock 4096) ne trouvaient plus de bloc libre contigu assez grand (fragmentation).
Correctif dans `rt.c` (donc aussi dans liboberon.dll → tous les natifs, OC.exe/VM.exe inclus) :
- **seuil gcNext** : sur un gros tas (>= 64k cellules), le GC auto ne se déclenche que si
  `heapUsed >= gcNext`, posé par le dernier GC à `2*vivant + 1024` (croissance géométrique,
  coût total O(tas final)). Petit tas (< 64k) : comportement d'avant (GC à chaque findFree
  manquant) → `GcStress` C inchangé (heapUsed=91). `.obc` émis par OC byte-identique.
- **Coalescing des blocs libres au sweep : testé puis REJETÉ** (10/12) — il désynchonise la
  marche des blocs (blkSize vs heap[h+1]) : sweep qui s'arrête en cours de route. Pas de
  coalescing, ni en C ni côté VM.Mod.
- Côté VM.Mod (GC invité conservateur) : on garde le GC à chaque findFree manquant —
  un seuil y fait exploser le tas (le conservateur sur-estime le vivant).
- Mesures : OC sur obvm 58 s → **2-3 s** (GC on), obc C ~0,1 s ; obvm SetDemo 1 s ; VM.Mod SetDemo 3 s.

## 10/12/2026 (soir, 2) — pile des valeurs configurable + extensible (OBERON_STACK / stack= / STACKCAP)

- **C (`rt.c`)** : `vmInit` lit `stack` comme `heap` (clé props `stack=`, env `OBERON_STACK`
  prioritaire, défaut 65536, min 4096, max 64M) → `stackCap` initial. La pile grandissait déjà
  x2 dans `push` (`rt.h`) : l'env ne fixe donc QUE la capacité initiale côté C.
- **VM.Mod** : `stack` statique 65536 → **`StackArr = POINTER TO ARRAY OF LONGINT`** alloué
  dans `Main` via `StackFloor()` (mêmes sources que `HeapFloor`, défaut 65536, max 16M),
  **`GrowStack`** (x2, copie bornée à l'ancienne longueur) appelé à chaque `Push` ET à chaque
  entrée de frame (H_OP_CALL, H_OP_CALLP, builtins, corps de module) — sinon `sp` dépassait
  la capacité sans passer par `Push` (bug trouvé par DeepRec : « index out of range in
  VM.GrowStack »). Closure : le chemin `capBase+total` grandit aussi.
- **Builtin `SYSTEM.STACKCAP()` = 116** (append-only) : rt.c (dispatch + hasResult),
  parser.c (déclaration module SYSTEM stage-0), VM.Mod (const + dispatch + hasResult), OC.Mod
  (const + membre) — OC émet du byte-identique (vérifié sur StackProp).
- **Tests** : `examples/StackProp.Mod` + 4 phases `props-stack-*` (app-file 131072,
  env-wins 262144, défaut 65536, guest VM.Mod 98304) ; `examples/DeepRec.Mod` (200 frames ×
  record inline 513 cellules → pile 102k > 65536, GrowStack vérifié : C stackcap=131072,
  VM.Mod=134656, résultat 40200 identique partout) ajouté à TESTS_LIST.
- **Doc** : `docs/MEMOIRE.md` (organisation mémoire complète : cellules taguées, régions,
  en-têtes d'objets, .obc, GC, tableau des limites/réglages) lié depuis README.md,
  docs/INSTALL.md §5 (stack=/OBERON_STACK), docs/LANGAGE.md (STACKCAP).

## 10/12/2026 (soir, 3) — profilage par opcode de VM.Mod (OBERON_PROFILE=1)

Ajout dans `selfhost/VM.Mod` : tableau parallèle `opid[]` (alloué seulement si
`OBERON_PROFILE=1`, rempli à la traduction threaded — id handler fusion ou opcode),
compteur `profCount[opid[cofs+pc]]` dans la boucle `Run`, dump trié (top 30, avec noms)
à la fin via `DumpProfile`/`OpName`. Zéro coût quand off (vérifié : Queens 1 s, sorties
identiques). Profils (VM.Mod sur obvm) :
- **Queens** (~550k instr) : CONST_I 152k, SWAP 74k, JZ 67k, IADD 64k, LOAD_AT 57k,
  LOAD_GLOBAL 42k, IMUL 37k, ELEM_ADDR 37k, STORE_AT 34k, JMP 25k, LOAD_LOCAL 22k, DUP 20k.
- **GcStress** (4M+ instr) : ADDR_GLOBAL 1,4M, STORE_AT 1,4M, CONST_I 1,2M, LOAD_GLOBAL 1M,
  LOAD_AT 1M, TO_ADDR 800k, AADD 800k, JZ 400k, NEW 400k.
- **Primes** : LOAD_GLOBAL/STORE_AT/LOAD_AT ~540 chacun, ADDR_GLOBAL 545, IADD 541, JZ 421, IMUL+ELEM_ADDR 310.
Pistes de fusion prioritaires : ELEM_ADDR+LOAD_AT / ELEM_ADDR+STORE_AT (accès tableau),
TO_ADDR+AADD (champs via pointeur), LOAD_GLOBAL+LOAD_AT, ADDR_GLOBAL+CONST_I+STORE_AT,
CONST_I+binop, SWAP+binop commutatif.

## 10/12/2026 (soir, 4) — superinstructions n°2 dans VM.Mod (12 nouvelles fusions, guidées par OBERON_PROFILE)

Nouvelles fusions peephole (ids F_* 112-123, append-only, MAXHAND=128) + handlers H_F_* :
- **F_ELEM_LD / F_ELEM_C_ST / F_ELEM_L_ST** (112-114) : ELEM_ADDR+LOAD_AT / +CONST_I+STORE_AT /
  +LOAD_LOCAL+STORE_AT — accès tableau 2-3 dispatchs → 1, bounds-check conservé.
- **F_LD_TOA_CADD / F_PTRF_G_ST / F_PTRF_C_ST** (115, 122, 123) : champ via pointeur
  `LOAD_AT+TO_ADDR+CONST_I+AADD` (+ valeur + STORE_AT) — jusqu'à 6 dispatchs → 1.
  **Chausse-trappe** : dans une fusion, le handler remplace TOUTE la séquence — il faut inclure
  l'effet du LOAD_AT de tête (`a := MemRead(Pop())`), sinon on re-tague une adresse déjà
  taguée → « bad address » (bug trouvé par SetDemo/GcStress, corrigé).
- **F_TOA_ADD / F_TOA_ADD_LD** (116-117) : TO_ADDR+AADD(+LOAD_AT).
- **F_AG_C_ST / F_AG_NEW_ST** (118-119) : ADDR_GLOBAL+CONST_I+STORE_AT et ADDR_GLOBAL+NEW+STORE_AT
  (NEW(p) sur globale : 3 dispatchs → 1).
- **F_CI_BIN / F_SWAP_CBIN** (120-121) : CONST_I+binop, SWAP+binop commutatif (IADD/IMUL/IEQ/INE).
Résultats (VM.Mod sur obvm) : Queens 673k → 508k dispatchs (-25%), GcStress 8,4M → 4,4M (-48%) ;
sorties identiques partout (Queens/Primes/GcStress/SetDemo/DeepRec/RecVar/Closure OK).
Profiling : `OBERON_PROFILE=1 obvm VM.obc X.obc` → top-30 handlers avec noms en fin de run.

## 12/12/2026 — doc docs/VM.md

`docs/VM.md` : les 3 moteurs (obvm C computed-goto / VM.exe natif / VM.Mod threaded), le modèle
d'exécution (cellules 64 bits taguées, pile valeurs + frames, liens statiques, closures), le jeu
d'instructions complet (97 opcodes avec opérandes et sémantique, tableau), le format .obc
(« OBC7 » v1, sections), les builtins (ids 255), le threaded code + fusions F_* 100-123 +
profilage OBERON_PROFILE=1, outils et réglages. Lié depuis README.md et REPRISE.md.

## 12/12/2026 — install relogeable : rpath $ORIGIN/../lib sous Linux

Réponse à la question « même phénomène sous Linux ? » : oui et non. Sous Windows, le loader
cherche les DLL dans le répertoire de l'exe PUIS dans le PATH (pas de $ORIGIN) : donc soit
copier liboberon.dll dans bin/, soit mettre %OBERON_HOME%\lib dans le PATH — les deux marchent.
Sous Linux, le loader ne regarde PAS le répertoire de l'exe : il lui faut un rpath/runpath ou
LD_LIBRARY_PATH. Le Makefile utilisait un rpath ABSOLU ($(CURDIR)/build/lib) : OK dans l'arbre
de build, mais cassé si l'install est déplacée. Corrigé : rpath relatif **$ORIGIN/../lib**
(baked, relogeable) + rpath absolu en repli. Vérifié sous WSL2 : binaire déplacé dans
/tmp/oberon_reloc/bin trouve ../lib/liboberon.so sans LD_LIBRARY_PATH. Doc INSTALL.md §3
mise à jour (procédure Windows vs Linux).

## 12/12/2026 — bug littéraux REAL : le signe de l'exposant était perdu

`1.0e-4` était lu 10000, `1.0e4` lu 1. Cause : dans le scan de l'exposant, le peek
(`fgetc` en C / `Files.ReadByte` en OCS.Mod) consommait le signe (ou le 1er chiffre)
puis `adv()` sautait encore un caractère — le buffer devenait "1.0E4". Corrigé des deux
côtés (lexer.c branches 'e'/'E', OCS.Mod ReadNumber) par ungetc/UnGet AVANT adv.
Vérifié : 1.0e-4=0.0001, 1.0e4=10000, 2.5e-1=0.25, 1E3=1000, 1.5E+2=150, 6.02e23, 1e-22,
et hex préservé (0EFH=239). `examples/RealT.Mod` ajouté à TESTS_LIST. OC byte-identique.

## 12/12/2026 — fix types pointeurs récursifs cross-module : format .obc v2 (defMod)

Bug : `MTObject = POINTER TO MTObjDesc` (record contenant le pointeur) n'était reconnu que
dans le module qui le définit — ailleurs « argument type mismatch », car les records étaient
comparés par identité de pointeur (`typeEquals`: `a == b`) et chaque .obc embarque sa propre
copie des types importés. Fix : canonicalisation des types composites nommés par nom qualifié
`defMod.nom` au chargement. Le module définissant chaque type (`defMod`) est désormais sérialisé
dans le .obc → **format version 2** (loader C et VM.Mod acceptent v1 et v2 ; v1 → defMod = nom
du module). C : map globale `gCanon[4096]` qname→Type* dans module.c (`canonLookup/canonRegister`,
`replaced[]` pour ne pas re-résoudre les types canoniques), `Type.defMod[64]`, dédup des tags
runtime records via `Type.rtTag` dans rt.c. VM.Mod : pool qnames `tq[65536]` + `tqOf[gid,k]`
(**tqN initialisé à 1** : 0 = « pas de qname »), alias des tags records par qname (`tqG/tqK/tqE`).
OC.Mod : `TypeDesc.defMod`, `WriteType`/`WriteModule` v2, `LoadObc` v1/v2 + canonicalisation —
émission **byte-identique** au stage-0 vérifiée (cmp). Ordre de sérialisation d'un type :
`u8 kind, str nom, str defMod, u8 exported` (chausse-trappe : ne pas lire exported avant defMod —
bug trouvé par VM.Mod « index out of range in LoadMod »). Exemple `examples/XModA/B/C.Mod`
(pointeur récursif cross-module + `IS` cross-module) ajouté à TESTS_LIST. Côté C et VM.Mod :
`42->nil` + `IS OK`.

## 12/12/2026 (soir) — bug 3 : alias de types non transparents cross-module ("TYPE T = M.T")

Deux causes :
1. `parseTypeDecl` (parser.c / OC.Mod) faisait `strcpy(t->name, n); strcpy(t->defMod, curMod)`
   sur le **pointeur Type rendu par parseQualType** — l'alias renommait et re-définissait le type
   importé EN PLACE (corruption de M.P lui-même dans le module en cours de compilation).
2. Après canonicalisation v2, l'entrée alias remplacée par le Type canonique faisait perdre le
   nom d'origine : la liste des membres du module importé utilisait `t->name` de la cible
   ("P" au lieu de "T") -> `B.T` introuvable quand M et B sont importés ensemble.

Fix (pas de bump de version, le format reste v2) : convention « defMod contenant un '.' = clé
canonique explicite ». Un alias `TYPE n = [Mod.]T` crée une **copie superficielle** du Type cible
avec `defMod = clé canonique de la cible` (ex. "M.P") et `name = n`. `typeKey`/`CanonKey` :
defMod avec '.' -> clé telle quelle, sinon "defMod.name". `typeEquals`/`TypeEquals` TK_RECORD :
égalité par clé canonique quand les deux types sont nommés (les records restent nominaux ;
les pointeurs restent structurels via `to`). La liste des membres d'un module importé mémorise
les noms d'origine lus dans le .obc (`tnames[]` C / `tNames[]` OC.Mod) — un alias canonicalisé
garde son nom d'export. VM.Mod : règle du point dans le qname `tq[]` (alias de tags inchangé).
Vérifié : alias pointeur + alias record cross-module, assignation, `IS` — C, OC (byte-identique),
VM.Mod invité et natifs. Nouvel exemple `examples/XAlM/XAlB/XAlC.Mod` dans TESTS_LIST.

## 12/12/2026 (soir 2) — bug 4 : constantes qualifiées cross-module (K.C)

Deux causes :
1. `constFactor` (parser.c / OC.Mod ConstFactor) ne gérait pas l'ident qualifié `K.C`
   dans les expressions constantes (déclarations CONST, labels CASE, dimensions) ->
   "'K' is not a constant". Corrigé : si le 1er ident est un module, lookup du membre const.
2. `writeModule` (module.c / OC.Mod) enregistrait les types des **constantes après** avoir
   sérialisé la section types : les `tidx` des consts exportées pointaient hors de la section
   -> type garbage au chargement -> "assignment/argument type mismatch" sur `K.Max`/`K.Flag`
   en expression générale. Corrigé : pré-pass `registerTypeDeep` sur `m->consts` AVANT le count.

Vérifié : `CONST Lim = K.Max + 2`, `CASE x OF ... | K.Max:`, `b := K.Flag`, `Out.Int(K.Max, 0)`
— C, OC byte-identique, VM.Mod. Exemple `examples/KC.Mod` + `XConst.Mod` dans TESTS_LIST.

## 12/12/2026 (soir 3) — bug 5 : sélecteurs sur résultat de fonction (f(x).champ, f(x)^)

`parseFactor`/`ParseFactor` rendaient le type de l'appel sans consommer les sélecteurs
 suivants -> `f(x).v` échouait ("argument type mismatch" car le record entier était passé).
Fix : extraction de la boucle de sélecteurs de `parseDesignator`/`ParseDesignator` dans
`parseSelectors(t, st, hdr, mode)` (parser.c + OC.Mod) ; après un appel de fonction en
expression, si `.`/`^`/`[` suit, on enchaîne dessus — record en retour = adresse payload sur
la pile (st=1, hdr=0), pointeur = valeur (st=0). Limité au contexte expression (pas
`f(x).champ := v` en statement). Exemple `XFnF` + `XFnW` (`F.Get().v`, `F.GetP(5)^.v`).
OC byte-identique, VM.Mod OK.

## 12/12/2026 (soir 4) — verdict bug 6 : INC/DEC — moitié conforme, moitié corrigé

Rapport Oberon-07 §10.2 (vérifié dans docs/PDF/Oberon07.Report.pdf) : table « INC(v) INC(v, n) »,
types « INTEGER INTEGER », et « v stands for a variable, x and n for expressions ».
- v = variable INTEGER uniquement : **conforme** (LONGINT n'existe pas en Oberon-07 ; notre
  extension pourrait l'ajouter, mais ce n'est pas un bug).
- 2e arg limité à une constante : **déviation réelle** (n est une expression quelconque).
  Corrigé dans parser.c et OC.Mod : `INC(v, n)` accepte toute expression INTEGER
  (codegen: DUP LOAD_AT <expr> IADD/ISUB STORE_AT). Exemple `examples/XInc.Mod`
  (INC(i, step) avec step variable -> 15, DEC(i, step) -> 10, etc.). OC byte-identique.

## 12/12/2026 (soir 5) — lib/Strings.Mod : P0+P1 (recherche, extraction, trim, casse, replace/delete, conversions)

Ajouté : `Pos` (-1 si absent), `Contains`, `Sub(s, from, len, VAR dst)`, `LTrim`/`RTrim`/`Trim`
(espace/tab/CR/LF), `Upper`/`Lower` (ASCII), `EqualNoCase`, `Replace(s, from, len, repl)`,
`Delete(s, from, len)` (= Replace avec ""), `StrToReal` (signe, fraction, exposant e/E borné à 400),
`CharToStr`. Convention inchangée : `ARRAY OF CHAR` 0X-terminé, `VAR dst` tronqué proprement.
Exemple `examples/SDemo2.Mod` dans TESTS_LIST. OC byte-identique sur lib/Strings.Mod et SDemo2.

## 12/12/2026 (soir 7) — install C:\Local\Tools\Oberon + fix auto-détection OBERON_HOME dans VM.Mod/OC.Mod

Installation propre dans C:\Local\Tools\Oberon (bin/ = 6 exes + liboberon.dll + sqlite3.dll,
lib/ = liboberon.dll/.dll.a + tous les .Mod/.obc de lib/ et selfhost, include/ = *.h,
docs/ = *.md, setenv.cmd corrigé). Testée avec env -i (aucune variable) depuis un répertoire
quelconque : obc/obvm/obdis/ob2c/OC/VM démarrent, OC.exe compile SDemo3 byte-identique,
VM.exe et VM.Mod (via obvm) l'exécutent — OBERON_HOME est auto-déduit du chemin de l'exe.

Deux bugs trouvés au passage dans l'auto-détection (VM.Mod OberonHome + OC.Mod OberonHome) :
le séparateur final était conservé (home = "...\bin\\") -> EndsWithBin échouait -> $home/lib
jamais ajouté. Fix: DEC(i) avant la copie. Et OC.Mod EndsWithBin n'acceptait que '/' (pas '\').
Tests: 531/531.

## 16/12/2026 (soir) — outils en Oberon pur : obdoc + obfmt (tools/), OCS.Mod : KeepCom/raw

Nouveau répertoire `tools/` : deux outils écrits en Oberon, compilés par obc, byte-identiques
via OC.Mod, et buildés natifs (ob2c --embed + gcc) en `build/bin/obdoc.exe` / `obfmt.exe`
(copiés aussi dans C:\Local\Tools\Oberon\bin, cibles ajoutées à build.cmd et Makefile).

- `tools/obdoc.Mod` : `obdoc <M.Mod>` imprime sur stdout le markdown de l'API exportée
  (sections Constantes/Types/Variables/Procédures, une ligne `- \`déclaration\`` par symbole `*`).
  Fonctionne sur les 11 modules de lib/ + selfhost + examples.
- `tools/obfmt.Mod` : `obfmt <M.Mod>` formate le source sur stdout (indentation 2 espaces,
  sauts de ligne structuraux, pile de blocs BEGIN/RECORD/CASE/IF/WHILE/FOR/REPEAT, commentaires
  conservés sur leur propre ligne). **Idempotent** et **sémantique préservée** : le source
  formaté recompile en bytecode identique (vérifié Queens/Hello/Control/Records/Primes) ;
  80/80 fichiers du projet passent sans erreur.
- `selfhost/OCS.Mod` (lexer autonome) : deux ajouts **en fin de module uniquement** (sinon les
  index de procédures/globales décalent et cassent OC.obc qui appelle OCS par index fixe !) :
  `KeepCom*/Com*/ComLen*` (accumulation des commentaires, séparés par 0X) et `raw*` (texte brut
  du token courant, rempli par les lecteurs existants + CASE inline dans Next pour les symboles).
  Piège: dans SkipComment un seul `Adv` (NextReal a déjà consommé l'étoile du `(*` via ReadByte).
  OCS.obc recompilé byte-identique obc == OC.

## 16/12/2026 (soir 2) — exceptions TRY/CATCH/FINALLY + RAISE (ext) dans les 3 strates

Nouveaux mots-clés `TRY CATCH FINALLY RAISE` (S_*=66..69, lexer.c + OCS.Mod) et opcodes
`OP_TRY=97 (u32 catchPc, u32 finPc), OP_POPH=98, OP_RAISE=99, OP_ENDFIN=100` (append-only).
Codes d'exceptions `EX_*` dans ob.h, miroirs dans `lib/Exceptions.Mod`.

- **VM C (vm.c/rt.c)** : pile de handlers `Handler{catchPc,finPc,sp,fp,jb}` dans VM ;
  `rtRaise` dépile le handler, restaure sp/fp/pc (longjmp `resumeJmp` dans l'interpréteur,
  `*jb` en C généré), push l'exception ou pose `pendingExc` (réémission par OP_ENDFIN).
  `vmRuntimeErrorC(code,msg)` : les erreurs runtime lèvent une exception codée si un handler
  est actif, sinon rapport identique à avant. `vmRun(VM * volatile vm)` — volatile indispensable
  (longjmp). GC : `pendingExc` est une racine. rtLeaveFrame dépile les handlers du frame.
  Pièges : copier le Handler avant rtPushH (realloc) ; NE PAS détruire la ligne setjmp avec sed.
- **parser.c / OC.Mod** : `TRY stmts [CATCH e DO stmts] [FINALLY stmts] END`, `RAISE [expr]`
  (bare RAISE = re-raise dans CATCH). Layout : `OP_TRY Lc Lf; corps; POPH; JMP Lf; Lc: STORE_LOCAL e; catch; POPH; Lf: fin; ENDFIN`. Variable CATCH = local ANY ; **piège** : dans le corps du module (level 0) une variable nommée est un global — d'où le flag `forceLocal` sur Obj (parser.c + OC.Mod). Byte-identique obc == OC vérifié (T0-T7, TryRaise/TryCatch) ; point fixe OC3==OC et VM2==VM OK.
- **ob2c / OC -c (natif)** : un `setjmp` par site OP_TRY dans le C généré ; `rtRaise` longjmpe
  vers le `jb` du handler (`raiseVal` 1=CATCH, 2=FINALLY). Testé PASS-C/PASS-EMBED.
- **VM.Mod** : handlers H_OP_TRY/POPH/RAISE/ENDFIN, pile hCatch/hFin/hSp/hFp, `RtRaise`/`RtError`
  (flag `raised` + `raiseSp` restauré dans la boucle — RtRaise retourne normalement en Oberon,
  donc les handlers font `RETURN` juste après RtError). F_* décalés à 101..127 (collision
  avec OP_ENDFIN=100). GC : pendingExc racine. H_OP_RET dépile les handlers du frame.
- Tests : `examples/TryRaise.Mod`, `examples/TryCatch.Mod` dans TESTS_LIST (toutes phases).

## 16/12/2026 (soir 3) — Dates.Mod + builtin SYSTEM.TIME (id 117)

- Nouveau builtin **`SYSTEM.TIME(): LONGINT = 117`** (append-only) : temps Unix en secondes UTC. Câblé dans parser.c (enum + scope SYSTEM), rt.c (`case 117: time(NULL)`, hasResult), OC.Mod (const + MkBuiltinProc), VM.Mod (const, BuiltinHasResult, `CallBuiltin | 117: stack[base] := SYSTEM.TIME()`). Natif (ob2c/OC -c) : automatique via `callBuiltin` de liboberon.dll.
- **`lib/Dates.Mod`** (pur Oberon) : record `Date` (year..second + dayOfWeek 0=dim..6=sam), conversions Hinnant `DaysFromCivil`/`CivilFromDays` en LONGINT (ok au-delà de 2038), `FromUnix`/`ToUnix`, `Now`/`Local` (offset `localOffsetHours`, défaut 0=UTC), `AddDays`/`DiffDays`/`DayOfWeekFromDays`, `IsLeap`/`DaysInMonth`, `ToString`/`Parse` ("YYYY-MM-DD[ HH:MM:SS]"), `DayName`. Pièges : pas de marque `*` sur les champs record ; records en param = VAR uniquement ; `&`/`OR` non short-circuit (bounds check avant `s[i]`).
- `examples/DateDemo.Mod` + `tests/expected/DateDemo.txt` (valeurs vérifiées vs `date -u` : 0→1970-01-01 jeu, 951782400→2000-02-29 mar, 2147483647→2038-01-19 03:14:07, -86400→1969-12-31 mer, roundtrip exact, +1j depuis 2000-02-29 → 2000-03-01, diffdays=11016, Parse 2026-12-16 17:05:09 → mer(3), 2026-02-30 rejeté). DateDemo dans TESTS_LIST. obc == OC byte-identique sur Dates.Mod ; VM.Mod et natif (ob2c+gcc) OK.
- Docs : `docs/modules/Dates.md`, README modules, SYSTEM.md, LANGAGE.md, TODO.md (livré vs proposé).

## 16/12/2026 (soir 4) — lib/ complétée : Random, Base64, Hash, Ini (pur Oberon)

- **`lib/Random.Mod`** : splitmix64, `Seed/Next/Range/Real`, graine auto = `SYSTEM.TIME()`. Constantes en décimal signé (hex ≥ 2^63 clampé par strtoll). Bug trouvé : `Seed` faisait `state := Next()` (écrasait l'état) → corrigé avec `dummy`. Vérifié vs Python (Seed 42 → 5864683652738197768, …).
- **`lib/Base64.Mod`** : `Encode/Decode/EncLen` RFC 4648. Pas de const chaîne nommée → alphabet en VAR module + `COPY` dans le corps. Vérifié vs `base64` coreutils. Decode : groupes de 4, `=` seulement en fin de dernier groupe, sinon -1.
- **`lib/Hash.Mod`** : `FNV1a64` + `SHA1`/`SHA1Hex` en LONGINT masqué 32 bits. 3 bugs corrigés : RotL32 devait masquer x AVANT le shift (bits de signe), extraction digest = shift droit `LSH(h, 8*i-24)`, hex haut `v DIV 16` ≥ 10. Vecteurs sha1sum exacts (abc/""/fox). Piège documenté : `CHR` exige INTEGER, indices INTEGER.
- **`lib/Ini.Mod`** : lecteur .props/.ini (commentaires #/;, sections `[s]` → clés `s.cle`, trim, 512 entrées max) via Files+Strings. `Strings.Pos` est **0-based** (doc Strings.md corrigée). `=` sur chaînes interdit → `Strings.Equal`. Tableaux locaux non initialisés → compteur explicite, pas `s[Len(s)]:=`.
- 4 exemples dans TESTS_LIST (RandomDemo, Base64Demo, HashDemo, IniDemo) + expected ; obc == OC byte-identique sur les 4 modules. Docs : `docs/modules/{Random,Base64,Hash,Ini}.md`.

## 16/12/2026 (soir 5) — décision concurrence : option 3 (thread OS = instance VM indépendante)

- Relecture de la discussion Ben-Ari : (1) coroutines coopératives impossibles dans VM.Mod sans CPS ; (2) green threads préemptifs rejetés (non-déterminisme des tests + coût boucle hot) ; (3) **retenu** : un thread OS = une instance VM indépendante, communication par messages (canaux C ring buffer + condvar, ou Net/PIPE).
- Aucun impact perf sur la boucle d'interprétation (builtin appelé rarement) — à mesurer Bench/Queens avant/après. Pas de fork de projet.
- PENSE-BÊTE posé dans TODO.md : shm/sémaphores OS cross-process = plus tard (segment mmap dédié hors tas GC).
- Plan : builtins THREADCREATE/THREADJOIN + CHAN*, lib/Threads.Mod, exemples Pipeline.Mod + Dining.Mod déterministes.
