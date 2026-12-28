# TODO — compilateur Oberon auto-hébergé

> ⭐ Après un compactage ou une nouvelle session, repartir de [`docs/REPRISE.md`](docs/REPRISE.md).

État au 29/11/2026 (soir) : groupes A/B/C ✅, **build/ à la racine** (Makefile Linux/MSYS2 + build.cmd Windows), **build/bin = obc obvm obdis ob2c + OC VM** (OC.Mod/VM.Mod natifs embarqués), liboberon.dll/.so, FFI portable (#ifdef dlopen/dlsym), MIN/MAX + `&`/`OR` court-circuitants, VM.Mod à 93 s sur Bench (fusion de peephole ×1,52). **332/332 tests** (34 exemples × 8 phases : PASS, PASS-C, PASS-EMBED, PASS-OCC, PASS-VM, PASS-VMN, PASS-OBCC, PASS-OBCVM + PASS-OC). Voir
[`docs/REPRISE.md`](docs/REPRISE.md) (point d'entrée) et [`docs/AUTOHEBERGEMENT.md`](docs/AUTOHEBERGEMENT.md) (vision).

## ✅ Fait

- [x] Étape 0 — toolchain C dans `bootstrap/` (obc/obvm/obdis), 15 tests
- [x] Étape 1 — module `SYSTEM` (bitwise 64 bits, `ARGC/ARGV`, `TICKS`, `EXIT`, casts `L2I/REALBITS/BITSREAL/I2REAL`)
- [x] Étape 2 — computed goto dans `vm.c` (×1,44 vs switch)
- [x] Étape 3 — `ob2c` : `.obc` → C déroulé + gcc (×4 vs obvm sur Bench), runtime `rt.[ch]` partagé
- [x] **`ob2c --embed`** (28/11 soir) — le `.obc` principal embarqué dans le C généré (`obc_embed[]` + `vmLoadMem`) : **exe natif autonome, tourne sans fichier .obc** (imports via OBERON_PATH/OBERON_HOME/lib) ; parseur `.obc` refactorisé sur curseur mémoire (`loadModuleMem`) ; phase `PASS-EMBED` dans run_tests.sh
- [x] Étape 4 — `selfhost/VM.Mod` : la VM en Oberon (~700 lignes), phase de tests `PASS-VM`
- [x] Étape 5 — `VM.Mod` transpilé en natif (`vm_native`), phase `PASS-VMN`
- [x] Superinstruction `OP_JUMPTABLE` (CASE dense → saut O(1) ; Queens via VM.Mod natif : 523 ms)
- [x] Bugs stage-0 corrigés : `CASE` multi-labels, constantes `LONGINT` tronquées
- [x] **Répertoire `lib/`** à la racine + chemin de recherche des imports (`D/`, `D/../lib/`, `D/../../lib/`) dans `obc`, `obvm`, `ob2c` **et** `VM.Mod` ; `lib/MathLib.Mod` + nouveau `lib/Strings.Mod` (Len/Equal/Compare/Append/Insert/IntToStr/StrToInt), démo `StringsDemo` — 76/76
- [x] Bug `visited` : flag de registration des types partagé entre compilations → stamp `gTypeStamp` par `writeModule` (sinon types de base manquants dans le .obc d'un module qui importe)
- [x] Bug adresses globales : `ADDR_GLOBAL` stockait l'index d'import local, résolu contre le mauvais module au déréférencement → stocke maintenant le **gid absolu** (résolu à la création), idem dans `VM.Mod` ; garde 256 modules

## 🎯 Prochaine grosse étape : OC.Mod (étape 6, le compilateur en Oberon)

### A. Fondations langage manquantes (dans le stage-0 d'abord) — ✅ toutes faites le 27/11

- [x] **Open arrays** : `PROCEDURE P(VAR a: ARRAY OF CHAR)` (paramètre de taille dynamique, `LEN(a,0)` = taille réelle passée) — fait : flag `isOpen` sur `Type`, sentinelle `0xFFFFFFFF` dans le `.obc`, tests `OpenArr.Mod` + `MathLib.SumArr` (72/72)
- [x] **Bibliothèque `lib/`** : `MathLib` déplacé, `Strings` ajouté, chemin de recherche `D/`, `D/../lib/`, `D/../../lib/` dans obc/obvm/ob2c/VM.Mod (76/76)
- [x] **`NEW`/`DISPOSE` sur pointeurs vers tableaux** : free-list first-fit, `OP_DISPOSE`=87, `p[i]`/`LEN(p)`/passage en param ouvert implicites — `DynArr.Mod`, 80/80
- [x] **`NEW(p)` sur `POINTER TO ARRAY OF T` + `DISPOSE`** — fait : `OP_DISPOSE` (87), free-list first-fit avec découpe dans le tas (rt.c + VM.Mod), `p[i]` implicite, `LEN(p,0)`, passage à params ouverts, `DISPOSE` met NIL (double DISPOSE = no-op). Test `DynArr.Mod` + stress 200k NEW/DISPOSE dans le tas borné de VM.Mod → 80/80
- [x] **Conversion implicite `INTEGER` → `REAL`** — fait : `I2F` émis dans `+ - * /` (mixte), comparaisons, assignation, arguments valeur, `RETURN` ; `7/2 = 3.5` maintenant. Test `RealConv.Mod` → 84/84
- [x] **`WITH p: T DO … END`** — fait : shadowing de la variable (POINTER TO T) dans le corps + check runtime CHECKTYPE ; multi-gardes OK. Test `WithDemo.Mod` (hiérarchie Shape/Circle/Rect, param, multi-gardes, restauration du type après) → 88/88
- [x] **Types procéduraux / variables procédurales** (26/11) — `TYPE P = PROCEDURE(...)[: T]`, `f := Proc`, `f(args)`, `f = NIL`, proc en argument ; `OP_PROCVAL`=88 (3 u32) / `OP_CALLP`=89 ; test `ProcVar.Mod` → 92/92
- [x] **Closures** (26/11) — proc imbriquée comme valeur : snapshot de la chaîne de frames dans un objet heap `CLOSURE_TAG` (OP_PROCVAL steps≠-1), matérialisation + réécriture au RET (Frame.extra/cref, `rtProcVal`/`rtCallP`/`rtLeaveFrame` dans rt.c, idem VM.Mod) ; `RETURN ProcIdent` ; test `Closure.Mod` (MakeAdder + compteur à état) → **96/96**
- [x] **Threaded code dans VM.Mod** (27/11) — dispatch par valeur procédurale (`h := PROCV(code[pc]); h()`), traduction au chargement, handlers `H_OP_*` + `InitHandlers` + `OpLen`, prédéfinis `PROCV`/`PROCC` ; lexer : pushback de tokens (hist/pb) à la place de fseek ; perfs VM.Mod natif ×1,3 sur Queens → **96/96**
- [x] **`VAR` record params + variables record en ligne + `ARRAY OF RECORD`** (27/11) — `VAR pt: Point` (payload en ligne), `q := pt`, `P(VAR p: Point)` avec arg `pt`/`p^`/`a[i]` ; `ARRAY OF Record` : taille heap = `total × payload` (header `total` en cellules, index × elemCells), `NEW`/`DISPOSE` OK ; test `RecVar.Mod` → **100/100**. Paramètres record *valeur* refusés (utiliser `VAR`).
- [x] **Conformité rapport Oberon-07** (27/11, vérifié contre l'EBNF officiel `Oberon07.Report.pdf` rev. 3.5.2016 : `statement = [assignment | ProcedureCall | IfStatement | CaseStatement | WhileStatement | RepeatStatement | ForStatement]` — **pas de LOOP/EXIT/WITH en Oberon-07**) :
  - `WHILE c1 DO S1 {ELSIF c2 DO S2} END` — boucle gardée de Dijkstra (chaque itération exécute la première garde vraie puis reboucle ; sortie si toutes fausses) — test `WhileElsif.Mod`
  - `CASE p OF T1: S1 | T2: S2 ELSE S3 END` (CASE de type, remplace WITH) — `ISTYPE` sur la chaîne d'extension + `CHECKTYPE` + narrowing statique du sélecteur dans la branche — test `TypeCase.Mod`
  - `CAP(c)` prédéfini — expansion inline (opcodes existants, aucun opcode nouveau) — test `CapDemo.Mod`
  - → **112/112** (28 ex × 4 moteurs). `WITH` conservé comme extension (hors rapport mais testé).
  - **`FORWARD`** (28/11, Oberon-07) : `PROCEDURE P(...); FORWARD;` — déclaration différée, déclaration réelle avec corps plus tard dans la même portée (mutual recursion) — `S_FORWARD`=65 (append-only), `Obj.forward` dans model.h, parser C + OC.Mod — test `examples/Fwd.Mod` (31e exemple) → **151/151** avec OC.Mod.
- [x] `SYSTEM.VAL/ADR/GET/PUT` — **01/12** : `ADR(VAR x: ANY): LONGINT`, `GET(a, VAR x: ANY)`, `PUT(a, x: LONGINT)` en vrais builtins (ids 96–98), `VAL(T, x)` cas spécial parser (identité cellule, aucun code) ; `Type.anyType` marker dans model.c/OC.Mod ; test `examples/SysAdr.Mod` → 340/340. Ouvre le FFI aux out-params (voir docs/FFI.md §3.4).

### B. OC.Mod émettant du bytecode d'abord — ✅ terminé le 28/11 (soir)

- [x] Porter le lexer en Oberon — **`selfhost/OCS.Mod` fait le 28/11** (26 procs, pushback tokens, test `LexDump.Mod` sur les 4 moteurs → 120/120)
- [x] Porter le parser single-pass en Oberon — **`selfhost/OC.Mod` fait le 28/11** (~2900 lignes, 103 procs) : tables de symboles, types, scopes, expressions, toutes les statements, imports réels (LoadObc + chemin de recherche), writer .obc **byte-identique** au stage-0 sur les 31 exemples
- [x] Buffers extensibles (blocs de code chaînés 4096 octets via NEW/DISPOSE, `Patch32` octet par octet)
- [x] Helpers chaînes — `lib/Strings.Mod` + helpers internes OC
- [x] Test : `obvm OC.obc X.Mod -o X.oc.obc` ; `cmp X.obc X.oc.obc` identique pour les 31 exemples ; OC-produit tourne correctement
- [x] **Auto-compilation (point fixe)** : `obvm OC.obc OC.Mod -o OC2.obc` (OC2 dans `selfhost/` pour trouver OCS.obc), puis OC2→OC3, `cmp OC.obc OC3.obc` **identique** 🎉
- [x] Branché dans la suite de tests (phase `PASS-OC` ×31) → **151/151**

### C. Backend C dans OC.Mod — ✅ terminé le 29/11, point fixe natif atteint 🎉

- [x] Émettre du C (bytecode = IR, déplié en C : une fonction par proc, `goto`, `procTab`, `main` vmLoad/vmLoadMem) — `OC.Mod -c -o X.c`, option `--embed` — phase `PASS-OCC` (31/31) + sweep `tests/oc_c_sweep.sh`
- [x] Test ultime : `obvm OC.obc OC.Mod -c -o OC.c` → gcc → `oc2.exe` → `oc2.exe OC.obc OC.Mod -c -o OC.c` → `cmp` **identique** ; oc2 recompile Primes byte-identique au stage-0
- [x] `bootstrap/tests/expected/` comme banc de régression complet (6 phases × 31 exemples)

## 🔌 FFI / accès C et SGBDR

- [x] **FFI générique** (27/11, niveau 2) — `SYSTEM` ids 80–89 dans `src/ffi_glue.c` (linké dans obvm.exe + natifs) : `CALLC(fn,n,a0..a7)` (prototypes C fixes F0..F8 → ABI Windows x64 correct, retour RAX ; max 8 args entiers/pointeurs, **pas de flottants**), `LOADLIB`/`SYMBOL`/`FREELIB` (LoadLibraryA/GetProcAddress — **DLL chargées à l'exécution**, aucun link statique), `CSTR`/`STR` (chaînes), `MALLOC`/`FREE`/`PEEK`/`POKE` (mémoire C, out-params). Wrappers VM.Mod dans CallBuiltin. L'ancien builtin SQLite statique (ids 60–70, amalgamation vendue) a été **remplacé** par cette approche.
- [x] **SQLite via FFI, binding pur Oberon** (27/11) — `lib/Sqlite.Mod` : `LOADLIB("sqlite3.dll")` (repli `C:\Local\Tools\sqlite3\sqlite3.dll`) + 10 `SYMBOL` + `CALLC`, handles = LONGINT. Test `examples/SqlDemo.Mod` → 116/116 sur les 4 moteurs.
- [x] **Sémantique des bodies de modules** (27/11, bug trouvé grâce à Sqlite) : le body (proc 0) de **chaque** module chargé tourne au démarrage, dépendances d'abord — `rtEnterBody` (rt.c) empile une frame par module, `ob2c.c` génère une boucle `while (running && fp>0)`, idem dans `VM.Mod` (Run).
- [x] **Sockets TCP/UDP (builtin `Net`, 05/12)** — `src/net_glue.c`, builtin ids 104–114 : `TCPListen/TCPAccept/TCPConnect/UDPBind/Send/Recv/SendTo/RecvFrom/Close/SetTimeout/GetPort`, sockets = `LONGINT` (0 = invalide), port 0 = éphémère. BSD sockets : Winsock (`-lws2_32`, WSAStartup lazy) sous Windows, natif sous Linux/macOS (`#ifdef _WIN32`). Présent dans les 3 strates (VM C, `VM.Mod` via `IMPORT Net`, natif transpilé C) et dans OC.Mod (module builtin, `.obc` byte-identique). Test `examples/NetDemo.Mod` (loopback UDP+TCP déterministe) dans les 8 phases de run_tests.sh.
- [x] **XDR (RFC 4506) en pur Oberon (05/12)** — `lib/Xdr.Mod` : `PutInt/GetInt` (i32 BE), `PutLong/GetLong` (i64 BE), `PutReal/GetReal` (double IEEE-754 via `SYSTEM.REALBITS/BITSREAL`), `PutBytes/GetBytes`, `PutString/GetString`, alignement 4 octets. Buffer + position explicites → messages réseau et enregistrements binaires.
- [ ] Protocoles wire SGBDR en pur Oberon sur `Net` (niveau 3) : `lib/Pg.Mod` (PostgreSQL v3 : startup, auth md5 puis SCRAM-SHA-256 — SHA-256/HMAC/PBKDF2 en Oberon, simple query 'Q', parse DataRow/RowDescription) et `lib/MariaDB.Mod` (protocole MySQL). Zéro dépendance C côté client.
- [ ] Déclaration `FOREIGN "sym" LIB "dll"` dans le dialecte pour OC.Mod (émettre `extern` + link en C) — seulement si besoin réel, le FFI builtin couvre le reste.

## 📦 Layout installé (fait ✅ 28/11)

- [x] `OBERON_HOME` (env, sinon dir de l'exe sans `/bin` final) + `OBERON_PATH` (`.` en tête + entrées env, sep `;`/`:` + `$OBERON_HOME/lib` en fin), premier trouvé gagne → surcharge de modules. Implémenté dans `module.c` (obc/obvm/ob2c) + `SYSTEM.GETENV`/`EXEPATH` (90–91) + VM.Mod (TryDirs en Oberon). `build/bin` + `build/lib` = OBERON_HOME local ; install finale = `$OBERON_HOME/bin` + `$OBERON_HOME/lib` seuls.

## 🧹 Polish / plus tard

- [x] **Bibliothèque de structures de données en pur Oberon** (`lib/`, d'après les bouquins d'algorithmique de Wirth) : listes chaînées (`lib/Lists.Mod`), dictionnaire / hash map (`lib/HashMap.Mod`), et **ensembles au-delà de 32 éléments** ✅ **10/12 : `lib/BigSet.Mod`** (bitset sur `ARRAY OF LONGINT`, 64 bits/mot, croissance auto — le `SET` 0..31 du rapport reste tel quel) + `examples/SetDemo.Mod` (crible d'Ératosthène N=10000 → 1229 premiers). Restent : listes doublement chaînées (`lib/DLists.Mod`), pile (`lib/Stack.Mod`), file FIFO (`lib/Queue.Mod`). Modules testables unitairement via `examples/` + `tests/expected/`.
- [ ] Monter les tailles heap de `VM.Mod` (CONST) pour les grosses compilations
- [x] GC mark-sweep précis à refs taguées — fait le 06/12 (phases 1+3, voir section 🗑️ ci-dessous et `docs/GC.md`) ; `DISPOSE` = free-list en prime
- [x] `WITH`, `DISPOSE` prédéfinis ✅ ; `MIN`/`MAX` prédéfinis ✅ (29/11, OP_IMIN..OP_FMAX = 90..95)
- [x] `&`/`OR` **court-circuitants** ✅ (29/11, ext : JZ/JNZ + branche constante, sémantique Wirth-2)
- [x] Benchmarks officiels VM.Mod natif vs obvm dans le README (Bench 20M : obvm C 2642 ms ; VM.Mod natif 141124 ms → 93078 ms après fusion de peephole au chargement, 29/11))
- [ ] Documentation : porter `docs/LANGAGE.md` à jour à chaque extension
- [x] **Tas invité de VM.Mod extensible (02/12)** : `NEW(p,n)` (étape 2) + `heap: POINTER TO ARRAY OF LONGINT` alloué par `NEW(heap, floor)` + croissance ×2+1024 jusqu'à `MAXHEAP`=64M (`GrowHeap`). Floor lu dans VM.Mod (Oberon pur) avec la même précédence que la VM C : `OBERON_HEAP` > `<invité>.props` > `oberon.props` (CWD, `$OBERON_HOME`) > 8192. Résultat : `VM OC.obc` fonctionne avec `OC.props` (`heap=64M`) → .obc identique. Tests : HeapGrow (croissance 8192→401068, identique C et VM.Mod). Contexte : OC.obc a besoin de ~21,5M–38,5M cellules.

## 📌 Ordre conseillé

1. Open arrays + NEW/DISPOSE tableaux + conversion int→real (A, dans le stage-0, testés)
2. OC.Mod → bytecode (B), testé via obvm/VM.Mod
3. OC.Mod → C (C), auto-compilation
4. Polish

## 📌 ✅ Validation Linux/WSL2 faite le 03/12 — 376/376 sous WSL2 (tests/out nettoyé)

- [x] WSL2 présent, gcc+make OK (`/usr/bin/gcc`, `/usr/bin/make`)
- [x] Dépôt copié dans `~/oberon` dans WSL, `make` OK → ELF + liboberon.so (fix Makefile : `-fPIC` + `-ldl`, `install-headers` prerequisite de OC/VM)
- [x] `run_tests.sh` : **376/376, rc=0** — rendu portable (LD_LIBRARY_PATH, séparateur OBERON_PATH `;`/`:`, filtre `TESTS=`, bug `occ.obc` → `examples/.obc`)
  - [x] `SqlDemo.Mod` : `lib/Sqlite.Mod` essaie `libsqlite3.so.0`/`libsqlite3.so` (présent dans WSL2)
  - [x] `ProcRun.Mod` : variante `sh -c` via GETENV("OS") — sortie identique Win/Linux
- [x] ffi_glue.c POSIX validée (dlopen libsqlite3.so.0, SqlDemo OK)
- [x] proc_glue.c POSIX validée (fork/dup2/sh -c, ProcRun OK)
- [x] Optionnel : WSL2 + `apt install libsdl2-dev` pour préparer le projet `oberon-gui`

## 🌀 Concurrence / coroutines — ✅ DÉCISION PRISE le 16/12 : **option 3, un thread OS = une instance VM indépendante**

- Modèles évalués : (1) coroutines coopératives `Cor.Transfer` — **impossible dans VM.Mod** (l'état de l'interpréteur est la pile d'appels Oberon ; sans CPS on ne peut pas geler une procédure) ; (2) green threads préemptifs — **rejeté** (entrelacement non déterministe → tests non reproductibles, + coût dans la boucle hot) ; (3) **un thread OS = une VM indépendante, communication par messages** — retenu.
- Avantages de 3 : zéro instruction ajoutée à la boucle d'interprétation (pas de ralentissement d'obvm — à vérifier avec Bench/Queens avant/après) ; GC mono-thread par instance, aucune mutex sur la free-list ; pas de fork de projet (juste un builtin dans le runtime + `lib/Threads.Mod`) ; VM.Mod hérite du builtin via l'hôte.
- 📌 **PENSE-BÊTE : shm / sémaphores OS plus tard** — pas de mémoire partagée entre instances au départ ; communication par canaux (ring buffer C + condvar, builtins `CHAN*`) ou `Net`/`SYSTEM.PIPE`. Si besoin un jour de vrai shared memory cross-process : sémaphores nommés OS + segment mmap dédié (hors tas GC).
- À implémenter : builtins `THREADCREATE(procval) → handle`, `THREADJOIN(handle) → code`, canaux `CHANOPEN/CHANSEND/CHANRECV/CHANCLOSE` (bloquants) ; `lib/Threads.Mod` (`Thread`, `Start`, `Join`, `Channel`) ; exemples déterministes : `Pipeline.Mod` (reader ch-1 → middle ch+1 → afficheur), `Dining.Mod` (5 philosophes + arbitre).
- Niveau au-dessus déjà dispo : `SYSTEM.RUN/CAPTURE/PIPE` (processus OS). Exemples rédigés en réflexion le 05/12 (voir journal.md).

## 🗑️ GC précis à refs taguées — ✅ phases 1+3 faites le 06/12 (389/389), voir docs/GC.md §9

- [x] Phase 1 : refs taguées partout (`MK_HEAP_ADDR` dans les cellules, NIL=0) dans la strate C — vm.c, rt.c, ob2c.c ; header tableau + `gtype` ; mark-sweep précis (racines = stack, frames+cref, globals, strRefs ; trace via `gTypes`/`gTagType` ; **`blkSize[]` pour le balayage contigu**, voir bug #2 dans GC.md §9) ; déclenchement à l'alloc (findFree → vmGC → findFree → grow×2)
- [x] Phase 2 : idem dans VM.Mod — fait le 06/12, GC conservateur `VmGC()` + `blk[]` (docs/GC.md §10), 391/391
- [x] Phase 3 : OC.Mod — rien côté bytecode ; tas natif couvert par la phase 1 (OC.obc compile à l'identique sous GC)
- [x] Tests : `examples/GcStress.Mod` (cycles sans DISPOSE, heapUsed=91 stable sur 200k allocs) + `PASS-GC` dans run_tests.sh + non-régression 389/389
- [ ] Option filet : phase 0 GC conservateur sans changement de représentation

## 📚 Bibliothèque `lib/` — état livré vs proposé (16/12)

- [x] `Lists.Mod`, `DLists.Mod`, `Stack.Mod`, `Queue.Mod`, `HashMap.Mod`, `BigSet.Mod`, `Json.Mod`, `Strings.Mod`, `MathLib.Mod`, `Xdr.Mod`, `Sqlite.Mod`, `Exceptions.Mod`
- [x] **`Dates.Mod` (16/12)** : calendrier grégorien pur Oberon (Hinnant), `FromUnix`/`ToUnix`/`Now`/`Local`, `AddDays`/`DiffDays`, `ToString`/`Parse` (`YYYY-MM-DD HH:MM:SS`), `DayOfWeek`, `IsLeap`, `DaysInMonth`, offset local `localOffsetHours` ; nouveau builtin **`SYSTEM.TIME() = 117`** (temps Unix secondes UTC) dans les 4 strates (parser.c/rt.c, OC.Mod, VM.Mod ; natif via callBuiltin) ; exemple `DateDemo.Mod` (valeurs vérifiées vs `date -u`), doc `docs/modules/Dates.md`
- [x] `Random.Mod` (splitmix64 seedable, vérifié vs Python) — 16/12, `examples/RandomDemo.Mod`
- [x] `Base64.Mod` (RFC 4648, vérifié vs coreutils) — 16/12, `examples/Base64Demo.Mod`
- [x] `Hash.Mod` (FNV-1a 64 + SHA-1 pur Oberon, vecteurs sha1sum) — 16/12, `examples/HashDemo.Mod`
- [x] `Ini.Mod` (lecteur .props/.ini avec sections, via Files+Strings) — 16/12, `examples/IniDemo.Mod`
