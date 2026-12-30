# Oberon-07 → Bytecode → VM

> 🇬🇧 **English version: [README.md](README.md)** — this file is the French version.

## Avant-Propos

Le compilateur Oberon que vous trouverez dans ce dépôt a été généré avec
l'aide de l'IA Française Mistral AI à partir des spécifications de Niklaus Wirth
telles que consignées dans son dernier Oberon-report (Oberon v07) dont vous
trouverez le PDF dans docs/pdf.

Cette suite, composée d'une VM Bytecode (obvm) et d'un compilateur (obc) écrits en C, a
rapidement été complétée avec un outil de désassemblage (obdis) et un transpiler 
Oberon -> C (ob2c). Le tout s'est poursuivi avec une idée, pas si folle que cela
en fin de compte, de réécrire le compilateur Oberon et la VM complétement en langage Oberon.

C'est désormais chose faite, même si au niveau des performances, le code C initial
est bien plus rapide que le code Oberon transpilé.

Certains esprits chagrins diront : "vous ne l'avez pas réalisé vous-même ! ce
travail ne vaut rien !". Je leur répondrai : rien que pour écrire un sous-ensemble
de ce qui a été réalisé avec l'aide de Mistral AI, cela m'aurait pris plus de 6 mois.
Ici en une dizaine de jours, j'ai déjà un compilateur pleinement fonctionnel, capable
d'accéder à une immense librairie C grâce à un mécanisme FFI, et j'ai pu tester 
plusieurs choix d'architecture en quelques heures ! Si nous avions eu un tel outil
il y a 30a, les progrès que nous aurions fait auraient été extraordinaires.

## Pourquoi un compilateur Oberon ?

Oui : mais pourquoi donc s'évertuer à rescuciter ce langage vieux de 30a ? Plusieurs raisons :

1. la première est que ce langage est suffisament simple pour permettre les expérimentations avec l'IA

2. la deuxième : ce langage est d'une élégance rare : il allie tout à la fois,
   - la simplicité avec peu de mots-clés
   - un typage fort empêchant de nombreuses erreurs,
   - un mécanisme d'héritage simple des enregistrements
   - une surcharge des modules
   - il permet de créer des programmes complexes et sophistiqués tout en conservant des structures claires et simples à comprendre

## Description

Vous trouverez dans ce dépôt un **compilateur Oberon-07** écrit en C avec quelques
augmentations par rapport aux travaux originels de Width.

Ce compilateur est à plusieurs niveaux :
* obc.exe compile les modules Oberon `*.Mod` en **bytecode binaire** (`.obc`),
* ces modules peuvent ensuite être exécutés sur une **machine virtuelle** propre à Oberon : `obvm.exe`
* `ob2c` permet également une transpilation en C des modules `.obc` que vous pourrez directement compiler avec gcc.
* Si vous êtes un peu curieux sur le bytecode généré, la commande `obdis` permet d'en faire le désassemblage

Pour vous aider :
> 📖 **Référence du langage** (grammaire EBNF, types, statements, modules
> `Out`/`In`/`Files`/`SYSTEM`, extensions, limitations) : [`docs/LANGAGE.md`](docs/LANGAGE.md)
> - Référence module par module : [`docs/modules/`](docs/modules/README.md)
>
> 🧠 **Organisation de la mémoire de la VM** (cellules 64 bits, adresses taguées, pile,
> frames, tas, pools de chaînes, GC, réglages `OBERON_HEAP`/`OBERON_STACK`/props) :
> [`docs/MEMOIRE.md`](docs/MEMOIRE.md)
>
> ⚙️ **La machine virtuelle** (les 3 moteurs `obvm`/`VM.exe`/`VM.Mod`, le jeu d'instructions
> complet, le format `.obc`, les builtins, le threaded code et ses superinstructions, le
> profilage `OBERON_PROFILE=1`) : [`docs/VM.md`](docs/VM.md)
>
> 🗺️ **Feuille de route d'auto-hébergement** (module `SYSTEM`, dispatch rapide
> par computed goto / variables procédurales, superinstructions, VM puis
> compilateur écrits en Oberon) : [`docs/AUTOHEBERGEMENT.md`](docs/AUTOHEBERGEMENT.md)
>
> 🔌 **FFI — appeler des librairies C depuis Oberon** (`SYSTEM.LOADLIB`/`SYMBOL`/`CALLC`/
> `CALLCA`/`MALLOC`/`CSTR`/`ADR`..., permet de se connecter à des librairies en C et de les
> encapsuler dans des modules Oberon. En exemple, un binding SQLite en pur Oberon.
> Limitations, portabilité, OS/processeur sont expliquées dans le 
> document : [`docs/FFI.md`](docs/FFI.md)
>
> 📦 **Pré-requis, construction, installation dans `OBERON_HOME`, manuel des commandes**
> (`obc`/`obvm`/`obdis`/`ob2c`/`OC`/`VM`, `OBERON_PATH`, `oberon.props`) :
> [`docs/INSTALL.md`](docs/INSTALL.md) — dont la §0 « Quelle chaîne utiliser ? »
> (recommandation : binaire livré = `ob2c`/`OC -c` + gcc ; compilateur = `OC.Mod` en Oberon)

## Arborescence

La structure du projet est la suivante :

```
 oberon/
   README.md                ce fichier
   journal.md               journal de bord
   docs/
     REPRISE.md             ⭐ point d'entrée rapide après compactage / nouvelle session
     LANGAGE.md             référence du dialecte Oberon supporté
     MEMOIRE.md             organisation mémoire de la VM (pile, tas, frames, GC, réglages)
     VM.md                  la machine virtuelle : instructions, .obc, builtins, threaded code
     AUTOHEBERGEMENT.md     feuille de route : VM/compilateur auto-hébergés en Oberon
     FFI.md                 accès aux librairies C (SYSTEM 80–95), exemples, portabilité
     INSTALL.md             pré-requis, build, installation OBERON_HOME, manuel des commandes
     modules/               documentation sur chacun des modules de la bibliothèque accompagnant le langage
   Makefile                 build racine (Linux / MSYS2) ; build.cmd = idem pour Windows (cmd.exe)
   build/                   OBERON_HOME local, produit par make / build.cmd :
     bin/                   obci, obvm, obdis, ob2c (bootstrap C) + OC, VM (compilateur et VM
                            écrits en Oberon, compilés nativement avec gcc en mode --embed)
     lib/                   liboberon.dll/.so runtime partagé (+ .dll.a) + [sqlite3.dll]
                            + modules lib/ et selfhost/ précompilés (.Mod/.obc)
     include/               headers publics pour compiler le C généré (-Ibuild/include)
     gen/ obj/              C généré (OC/VM) et .o intermédiaires
   lib/                     bibliothèque de modules réutilisables (MathLib, Strings, Lists, DLists,
                            Stack, Queue, HashMap, BigSet, Json, Sqlite, Xdr, Dates, Random, Base64,
                            Hash, Ini, Exceptions — voir docs/modules/)
   bootstrap/               stage-0 : la chaîne d'outils 100 % C (sources uniquement)
     src/                   obc / obvm / obdis / ob2c + runtime partagé rt.[ch]
                            + ffi_glue.c (FFI SYSTEM ids 80–95 : LOADLIB/SYMBOL/CALLC/...)
                            + proc_glue.c (RUN/CAPTURE/PIPE ids 101–103)
                            + net_glue.c (Net ids 104–114, TCP/UDP, -lws2_32 sous Windows)
     examples/              programmes de démo (.Mod)
     tests/                 run_tests.sh + oc_c_sweep.sh + sorties de référence
   selfhost/
     OC.Mod                 le compilateur Oberon écrit en Oberon, compilé par bootstrap/obc
     VM.Mod                 la VM écrite en Oberon, compilée par bootstrap/obc
     OCS.Mod                le lexer autonome en Oberon (pushback de tokens, commentaires
                            conservables via KeepCom, texte brut des tokens via raw*)
   tools/
     obdoc.Mod              générateur de doc API markdown (obdoc.exe)
     obfmt.Mod              formateur de source (obfmt.exe)
```

Actuellement, aussi bien le bootstrap que le module de compilationi auto-hébergé, produisent
le même bytecode obc à l'octet prêt.

## VM auto-hébergée (`selfhost/VM.Mod`)

La machine virtuelle est réécrite **en Oberon** (`selfhost/VM.Mod`, ~700 lignes) :
elle lit un `.obc`, reconstruit modules/tas/pile/frames et interprète le bytecode,
avec les builtins guest (`Out`/`In`/`Files`/`SYSTEM`) réimplémentés en Oberon via
ceux de l'hôte. Plusieurs façons d'exécuter un programme (toutes testées, 51/51) :

```sh
cd bootstrap
%OBERON_HOME%/bin/obvm.exe examples/Queens.obc                    # 1. appel direct de la VM C

%OBERON_HOME%/bin/ob2c.exe examples/Queens.obc -o /tmp/Q.c && gcc -O2 -I%OBERON_HOME%/include -o /tmp/q /tmp/Q.c -L%OBERON_HOME%/lib -loberon -lm && /tmp/q examples/Queens.obc   # 2. transforme le bytecode en C natif puis le compile avec gcc (runtime dans liboberon.dll — build/lib dans le PATH). on a toujours besoin du bytecode pour le layout des structures.

%OBERON_HOME%/bin/VM.exe examples/Queens.obc  # 3. VM.Mod (Oberon) transpilée faisant tourner le bytecode

# 4. VM.Mod transpilé en C natif : la suite de tests le fait via tests/out/vm_native.exe
%OBERON_HOME%/bin/ob2c.exe examples/Queens.obc -e -o /tmp/Q.c && gcc -O2 -I%OBERON_HOME%/include -o /tmp/q /tmp/Q.c -L%OBERON_HOME%/lib -loberon -lm && /tmp/q   # 5. C natif embedded (.obc principal embarqué dans le C)
```

```
bootstrap/examples/Hello.Mod ──[obc]──> Hello.obc ──[obvm]──> exécution (VM)
                               │        │
                               │        └──[ob2c]──> Hello.c ──[gcc]──> exécution (natif)
                               └──[obdis]──> désassemblage lisible
```

## Outils (depuis `build/bin`)

| Outil | Rôle |
|---|---|
| `obc.exe <file.Mod> [-o file.obc]` | Compilateur Oberon-07 → bytecode. Compile récursivement les modules importés (`M.Mod` → `M.obc`) s'ils n'ont pas encore de `.obc`. |
| `obvm.exe <file.obc>` | La VM : charge le module + ses imports, exécute le corps du module. Code de sortie = `HALT(n)`. |
| `obdis.exe <file.obc>` | Désassembleur : tables (types, globales, chaînes, procédures) + code de chaque procédure. |
| `ob2c.exe <file.obc> [-e\|--embed] [-o file.c]` | **Backend C** (stage-0) : transpile le bytecode en C linéaire (une fonction C par procédure, `goto` pour les sauts, table `procTab` pour les appels). Compiler depuis la racine : `gcc -O2 -Ibuild/include file.c -Lbuild/lib -loberon -lm` (Windows : ajouter `-lws2_32`, Linux : `-ldl`) ; exécuter : `./a.out file.obc [args...]`. Tout le runtime (rt.c, ffi_glue.c, proc_glue.c, net_glue.c, …) est déjà compilé dans `liboberon.dll`/`.so`. Avec **`--embed`**, le `.obc` du module principal est embarqué dans le C généré (`static const unsigned char obc_embed[]`) : l'exécutable natif tourne **sans aucun fichier `.obc`** (`./a.out [args...]`) — les imports se résolvent via `OBERON_PATH` / `$OBERON_HOME/lib`. |
| `obvm.exe selfhost/OC.obc <file.Mod> [-c] [--embed] [-o out.c\|out.obc]` | **OC.Mod, le compilateur écrit en Oberon** (auto-hébergé). Sans `-c` : émet un `.obc` **byte-identique** au stage-0 (et se compile lui-même à l'identique : point fixe `OC3.obc == OC.obc`). Avec **`-c`** : émet directement du **C natif** (même forme que `ob2c`, `--embed` embarque le `.obc`) → `gcc` → exécutable autonome. **Point fixe C vérifié** : `oc.c → gcc → oc2.exe → oc2.c`, `cmp` identique. |
| `obdoc.exe <file.Mod>` | **Générateur de doc API** (écrit en Oberon, `tools/obdoc.Mod`) : imprime sur stdout le markdown de l'API exportée d'un module (constantes/types/variables/procédures marquées `*`). Ex. `obdoc.exe lib/Strings.Mod`. |
| `obfmt.exe <file.Mod>` | **Formateur de source** (écrit en Oberon, `tools/obfmt.Mod`) : indentation 2 espaces, sauts de ligne structuraux, commentaires conservés ; sortie sur stdout (`obfmt.exe M.Mod > M.fmt.Mod`). Idempotent, et le source formaté recompile en **bytecode identique**. |

## Backend C natif (`ob2c`)

`ob2c` déroule chaque procédure du `.obc` en **C linéaire** (pile explicite,
`goto L<n>` pour les sauts) ; le `main` généré charge le `.obc` via le runtime
partagé (`rt.c`, parseur mémoire `loadModuleMem`) puis appelle directement la
procédure corps du module — il n'y a plus de boucle d'interprétation des bytecodes.
La suite de tests valide les deux chemins (`PASS` = VM, `PASS-C` = natif gcc,
`PASS-EMBED` = natif avec `.obc` embarqué tournant sans fichier) :
**voir `tests/run_tests.sh>**.

Benchmark `bootstrap/examples/Bench.Mod` (boucle arithmétique 20M itérations, `SYSTEM.TICKS`) :

| Exécution | Temps |
|---|---|
| `obvm` build switch pur (`-DOB_NO_COMPUTED_GOTO`) | ~3067 ms |
| `obvm` computed goto (défaut) | ~2133–2344 ms |
| **natif `ob2c` + `gcc -O2`** | **~587 ms (×4 vs obvm)** |

donc si les performances sont importantes pour vous, utilisez de préférence la transpilation embedded en C.
 
## Construction

```sh
make               # Linux / MSYS2 (Makefile racine) — ou build.cmd sous Windows (cmd.exe)
# -> build/bin/{obc,obvm,obdis,ob2c,OC,VM} + build/lib (liboberon + modules + OCS.obc
#    [+ sqlite3.dll]) + build/include/*.h.  build/ = notre OBERON_HOME local.
./bootstrap/tests/run_tests.sh     # depuis bootstrap/ : 322 tests (VM, C natif, embarqué,
                                   # OC.Mod, VM.Mod, OC, VM)
```

## Variables d'environnement (installation)

Déterminer un répertoire dans lequel placer une copie du contenu de `build/`.
**Exemple :** `C:\Local\Oberon` (sous windows) ou `/usr/local/Oberon` sous Linux
Y copier également 

- **`OBERON_HOME`** : racine de l'installation. Si absent, déduit du chemin de
  l'exécutable courant avec un éventuel `/bin` (ou `\bin`) final retiré
  (`SYSTEM.EXEPATH` donne le chemin de l'exe).

- **`OBERON_PATH`** : liste de répertoires de recherche des modules, séparés par
  `;` sous Windows, `:` sous POSIX. Le répertoire courant `.` est ajouté
  automatiquement en tête ; `$OBERON_HOME/lib` est ajouté en fin s'il n'y est pas déjà.

- Ordre de recherche d'un module `M` (le premier trouvé l'emporte → surcharge possible) :
  répertoire du fichier courant `D`, `D/../lib`, `D/../../lib`, puis `OBERON_PATH`
  dans l'ordre, puis `$OBERON_HOME/lib`. À la compilation (`obc`) on accepte
  `M.obc` puis `M.Mod` (compilé à la volée) ; à l'exécution (`obvm`, natif, VM.Mod)
  seulement `M.obc`.

- **`OBERON_HEAP`** : taille **initiale** du tas de la VM C / des binaires natifs,
  en cellules de 8 octets, suffixes `K`/`M`/`G` acceptés (défaut : 8192 = 64 Ko,
  minimum 1024). Le tas croît ensuite automatiquement (×2) autant que nécessaire,
  donc cette valeur n'est qu'un plancher de démarrage rapide. Priorité :
  `OBERON_HEAP` > fichier **par application** `X.props` (à côté de `X.obc`, ou
  `<exe>.props` à côté d'un exécutable embarqué) > fichier global **`oberon.props`**
  (clé `heap=...`, répertoire courant puis `$OBERON_HOME`) > défaut 8192.
  Ex. `oberon.props` : `# config\nheap=64M` ; ex. `OC.props` à côté de `OC.obc` :
  `heap=256M` (ne s'applique qu'à OC). Test : `examples/HeapProp.Mod` affiche
  `SYSTEM.HEAPCAP()`. Le tas de **VM.Mod** (VM écrite en Oberon) est lui aussi extensible
  (02/12) : alloué par `NEW(heap, floor)` avec le même floor lu dans les mêmes fichiers
  (`OBERON_HEAP` / `<invité>.props` / `oberon.props`), puis croissance ×2 jusqu'à
  `MAXHEAP` = 64M cellules — ex. `OC.props` (`heap=64M`) à côté de `OC.obc` permet à
  `VM OC.obc …` de compiler de gros modules.

FFI : les DLL externes (ex. `sqlite3.dll`) sont chargées **à l'exécution** via
`SYSTEM.LOADLIB` — aucun link statique. Le glue FFI (`src/ffi_glue.c`, comme tout le
runtime : `rt.c`, `proc_glue.c`, `net_glue.c`, …) est compilé dans **`liboberon.dll`/`.so`** :
un natif se contente de `-L$OBERON_HOME/lib -loberon`. Voir `lib/Sqlite.Mod` + `examples/SqlDemo.Mod`.

Réseau : module builtin **`Net`** (sockets TCP/UDP, ids 104–114, `src/net_glue.c` — Winsock
`-lws2_32` sous Windows, BSD natif sous Linux/macOS ; sockets = `LONGINT`, port 0 = éphémère) :
`TCPListen/TCPAccept/TCPConnect/UDPBind/Send/Recv/SendTo/RecvFrom/Close/SetTimeout/GetPort`.
Pour des échanges portables entre machines, codec **XDR (RFC 4506) pur Oberon** dans
`lib/Xdr.Mod`. Démo déterministe (loopback) : `examples/NetDemo.Mod`. Voir `docs/LANGAGE.md` §6.

## Exemple

```oberon
MODULE Hello;
IMPORT Out;
BEGIN
  Out.String("Hello, World!"); Out.Ln
END Hello.
```

L'exemple suivant convient pour Linux
```sh
cd bootstrap
$OBERON_HOME/bin/obc.exe examples/Hello.Mod     # compiler le module Oberon et ses dépendances
$OBERON_HOME/bin/obvm.exe examples/Hello.obc    # exécuter le module dans la VM
$OBERON_HOME/bin/obdis.exe examples/Hello.obc   # voir le bytecode
$OBERON_HOME/bin/ob2c.exe examples/Hello.obc -o /tmp/Hello.c && gcc -O2 -I$OBERON_HOME/include -o /tmp/hello /tmp/Hello.c -L $OBERON_HOME/lib -loberon -lm && /tmp/hello examples/Hello.obc   # version native C (runtime + FFI)
```

## Architecture

```
bootstrap/src/
  ob.[ch]          types communs, cellules 64 bits, buffer, opcodes, erreurs
  lexer.[ch]       scanner Oberon (mots-clés en casse exacte, commentaires (* *) imbriqués)
  model.[ch]       types, objets/symboles, tables de portée, assignabilité
  module.[ch]      structure Module + sérialisation binaire .obc (chargeur partagé compilateur/VM)
  parser.[ch]      compilateur "single-pass" façon Wirth : analyse + sémantique + émission de code
  rt.[ch]          runtime partagé : loader, tas, mémoire taggée, pile (push/pop inline), builtins Out/In/Files/SYSTEM
  vm.c             la boucle d'interprétation (dispatch par computed goto)
  obc.c            CLI compilateur
  obvm.c           CLI VM
  obdis.c          CLI désassembleur
  ob2c.c           CLI transpiler .obc -> C (backend natif)
```

### Modèle d'exécution de la VM

- **Cellule = 64 bits** : entier 32 bits, double (REAL), booléen, caractère,
  ensemble (32 bits), ou référence heap (index d'objet, `0` = NIL).
- **Pile de valeurs** + **pile de frames** (base, lien statique, pc, module).
  Les paramètres sont les premiers slots de la frame ; les variables locales
  suivent. L'accès aux variables des procédures englobantes se fait par
  **liens statiques** (champ `steps` de `CALL`).
- **Adressage tagué** (octet de poids fort) : `0x00` = pile, `0x01` = global
  (module, offset), `0x02` = heap. Les paramètres `VAR` passent des adresses
  taguées ; `LOAD_AT`/`STORE_AT` déréférencent.
- **Tas (heap)** : objets avec en-tête. Tableau : `[-ndim, dim0..dimN, total, données...]` ;
  record : `[tag, taille, champs...]` (tag = type runtime, pour `IS`/guard).
  `NEW` alloue un record. **GC mark-sweep précis** depuis le 06/12 (`docs/GC.md`) ; `DISPOSE` = free-list.
- **Modules** : chaque module a son segment de globales ; les accès inter-modules
  passent par une table de mapping (id local → id global) résolue au chargement.
- **Dispatch** : *computed goto* (`&&label`, extension GCC) sous `__GNUC__`, sinon
  `switch` — mesuré ~×1,44 plus rapide sur `bootstrap/examples/Bench.Mod` (20M itérations,
  `SYSTEM.TICKS`) ; `-DOB_NO_COMPUTED_GOTO` permet de recompiler le `switch` pour comparer.

### Jeu d'instructions de la VM (extraits)

| Catégorie | Opcodes |
|---|---|
| Constantes | `CONST_I`, `CONST_R`, `CONST_S` (pool de chaînes) |
| Variables | `LOAD/STORE/ADDR_LOCAL` (ld, off), `LOAD/STORE/ADDR_GLOBAL` (mod, off), `LOAD_AT`, `STORE_AT`, `TO_ADDR`, `AADD` (adressage 64 bits) |
| Arithmétique | `IADD ISUB IMUL IDIV IMOD INEG IABS IODD`, `FADD FSUB FMUL FDIV FNEG FABS FFLOOR`, `I2F F2I` (DIV/MOD arrondis vers −∞, conforme Oberon) |
| Comparaisons | `ILT..INE` (entiers), `FLT..FNE` (réels), `EQ NE` (générique), `AND OR NOT` |
| Ensembles | `SET_UNION SET_DIFF SET_INTER SET_MEMBER` (`IN`), `SHL/SHR` (INCL/EXCL) |
| Contrôle | `JMP JZ JNZ`, `CALL mod proc steps`, `RET`, `DUP DROP SWAP`, `JUMPTABLE` (superinstruction : `CASE` dense → saut O(1) via table, jump table gcc en natif) |
| Objets | `NEW`, `ALLOC_ARRAY`, `ELEM_ADDR`, `LEN`, `ISTYPE`, `CHECKTYPE`, `COPY`, `COPY_STR` |

Détail complet : `bootstrap/src/ob.h` (enum des opcodes) et `obdis.exe` pour les voir en clair.

### Format `.obc` (binaire, little-endian)

```
"OBC7" | u32 version=2 | str nomModule
| u32 nimports, str imports...
| u32 globalSize | u32 nGlobals, par globale: str nom, u32 offset, u32 typeIdx, u8 exported
| u32 nTypes, par type: u8 kind, str nom, str defMod, u8 exported,
    (v2: defMod = module définissant le type, pour la canonicalisation cross-module
     des types nommés par "defMod.nom" ; le loader accepte aussi la version 1)
    ARRAY: u32 ndim, u32 dims[], u32 elemIdx
    RECORD: u32 payload, u32 baseIdx(-1), u32 nFields, (str nom, u32 typeIdx, u32 offset)...
    POINTER: u32 toIdx
| u32 nProcs, par proc: str nom, u8 exported, u8 isBody, u32 nParams,
    (str nom, u32 typeIdx, u8 isVar)... , u32 nlocals, u8 hasResult, u32 resultTypeIdx,
    u32 codeLen, octets code
| u32 nStrings, str...
```
(`str` = u32 longueur + octets. La proc 0 est toujours le corps du module.)

## Sous-ensemble Oberon-07 supporté

- Modules, `IMPORT` (avec alias `A := M`), déclarations `CONST`/`TYPE`/`VAR`/procédures, corps `BEGIN ... END`.
- Types : `INTEGER` `REAL` `BOOLEAN` `CHAR` `SET` `LONGINT` (64 bits), `ARRAY n, m OF T` (multidimensionnel), `RECORD (Base) ... END` avec extension, `POINTER TO Record` (références avant déclarées OK).
  - Extensions : `LONGINT` (littéral entier hors plage 32 bits devient automatiquement `LONGINT`, `INTEGER` se promeut en `LONGINT` dans les expressions et à l'assignation) ; I/O octet brut `Out.Byte(b)` / `In.Byte(VAR b)` (b = -1 à la fin d'entrée) — la VM passe stdin/stdout en mode binaire.
  - Module **`Files`** (builtin) pour les fichiers binaires/texte :
    `File` (handle opaque), `Open(name): File`, `Create(name): File`, `Close(f)`,
    `ReadByte(f): INTEGER` (-1 à la fin), `WriteByte(f, b)`,
    `Read(f, buf, len): INTEGER`, `Write(f, buf, len)` (buf = `ARRAY OF CHAR` ou littéral chaîne),
    `Eof(f): BOOLEAN`, `Length(f): LONGINT`, `Pos(f): LONGINT`, `Set(f, pos)`,
    `Delete(name): BOOLEAN`, `Exists(name): BOOLEAN`.
- Procédures imbriquées, récursion, paramètres valeur et `VAR`, **procédures fonction** (extension : `PROCEDURE F(...): T` + `RETURN expr`).
- Statements : assignation, appel, `IF/ELSIF/ELSE`, `CASE` (int ou char, plages `a..b`), `WHILE`, `REPEAT/UNTIL`, `FOR ... TO ... BY`, `RETURN`, et **(ext 16/12)** exceptions `TRY … [CATCH e DO …] [FINALLY …] END` + `RAISE [expr]` — les erreurs runtime (index, NIL, division par zéro…) lèvent une exception codée (`lib/Exceptions.Mod`) rattrapable ; non rattrapée, elle termine comme l'ancienne erreur runtime. Voir [`docs/LANGAGE.md`](docs/LANGAGE.md) §4 et `examples/TryCatch.Mod`.
- Expressions : arithmétique, comparaisons, `IN`, `IS`, gardes de type `p(T)`, `~`, ensembles `{1, 2..5}`, littéraux chaîne `"..."` et caractère `'c'` (extension) / `41X`.
- Prédéfinis : `ABS ODD LEN ORD CHR ENTIER FLOOR INC DEC INCL EXCL COPY NEW HALT`, modules `Out` (`Int Real Char String Long Byte Ln`), `In` (`Int Real Char Line Byte`) et `SYSTEM` (`BAND BOR BXOR BNOT LSH ROT BIT ARGC ARGV TICKS EXIT` — interface OS bas niveau, voir [`docs/AUTOHEBERGEMENT.md`](docs/AUTOHEBERGEMENT.md)).
- Mots-clés en **majuscules** (conforme au rapport Oberon), commentaires `(* ... *)` imbriqués.

### Limitations

- Records en ligne OK depuis le 27/11 (`VAR r: Rec`, paramètres record `VAR`, `ARRAY OF RECORD` — ex. `RecVar.Mod`) ; les records passés **par valeur** en paramètre restent refusés (utiliser `VAR`).
- Pas de tableaux d'éléments record en ligne imbriqués au-delà de `ARRAY OF RECORD`.
- Open arrays (`ARRAY OF T`) en paramètres formels, et — depuis le 02/12 — aussi en déclaration de type pour `NEW(p, n)` (`POINTER TO ARRAY OF T`) ; `LEN(a, 0)` donne la taille réelle passée (ex. `bootstrap/examples/OpenArr.Mod`, `NewN.Mod`).
- `INTEGER` = 32 bits, `LONGINT` = 64 bits, `SET` = 32 éléments, `CHAR` = point de code.
- `Out.Real` utilise le format `%g`.
- `LONGINT` + `Files` + `SYSTEM` permettent de lire/écrire des `.obc` depuis un programme Oberon : c'est ce que fait le compilateur auto-hébergé `OC.Mod` (voir [`docs/AUTOHEBERGEMENT.md`](docs/AUTOHEBERGEMENT.md)).

## Bibliothèque (`lib/`)

Modules réutilisables importables depuis n'importe quel programme. **Chemin de recherche** de `IMPORT M` (dans l'ordre) :
1. `M.obc` puis `M.Mod` dans le répertoire du fichier qui importe ;
2. idem dans `<dir>/../lib` ;
3. idem dans `<dir>/../../lib` (le `lib/` de la racine du projet — couvre `bootstrap/examples/` et `selfhost/`).

Si seul `M.Mod` est trouvé, il est compilé à la volée en `M.obc` à côté du source. La même recherche est faite par le compilateur (`obc`), la VM C (`obvm`), `ob2c` et la VM en Oberon (`VM.Mod`). Contenu actuel : `MathLib` (math + `SumArr` sur tableau ouvert), `Strings` (chaînes 0X-terminées : `Len/Equal/Compare/Append/Insert/IntToStr/StrToInt/StrToReal` + recherche `Pos/Contains`, extraction `Sub`, `Trim/LTrim/RTrim`, casse `Upper/Lower/EqualNoCase`, `Replace/Delete`, `CharToStr`, découpage `Split`/`Join` via `Lists` — voir `docs/modules/Strings.md`), démos dans `bootstrap/examples/StringsDemo.Mod`, `SDemo2.Mod` et `SDemo3.Mod`. Voir aussi `Dates` (16/12 : calendrier grégorien, `FromUnix`/`ToUnix`/`Now`, format/parse — `docs/modules/Dates.md`, démo `examples/DateDemo.Mod`) et la liste à jour dans [`docs/modules/README.md`](docs/modules/README.md).

## Exemples (`bootstrap/examples/`)

Liste générée depuis `TESTS_LIST` dans `bootstrap/tests/run_tests.sh` (57 exemples, chacun compilé et exécuté dans les 8 phases de la suite de tests) :

- `Hello`
- `Factorial` (récursion)
- `Arrays` (tri à bulles, tableau 2D, LEN)
- `Records` (listes chaînées, NEW, extension, IS)
- `Sets` (INCL/EXCL/IN/opérations)
- `Control` (WHILE/REPEAT/FOR BY/CASE)
- `CaseLabels` (labels CASE locaux)
- `OpenArr` (tableaux ouverts)
- `UseMath` (import de lib/ (MathLib))
- `StringsDemo` (lib/Strings)
- `Nested` (procédures imbriquées, liens statiques, VAR)
- `Primes` (crible)
- `Sem` (DIV/MOD/ENTIER/FLOOR/HALT)
- `Queens` (8 dames = 92 solutions (bench aussi))
- `Longint` (64 bits)
- `FilesDemo` (module Files (binaire))
- `DynArr` (NEW/DISPOSE sur POINTER TO ARRAY OF T)
- `RealConv` (INTEGER→REAL implicite)
- `WithDemo` (WITH multi-gardes + check runtime)
- `ProcVar` (types procéduraux)
- `Closure` (closures (snapshot de frame))
- `RecVar` (records en ligne, VAR record, ARRAY OF RECORD)
- `WhileElsif` (WHILE/ELSIF)
- `TypeCase` (CASE de type)
- `CapDemo` (CAP)
- `SqlDemo` (SQLite via FFI (lib/Sqlite))
- `Fwd` (déclarations forward)
- `BytePack` (BYTE + PACK/UNPK)
- `MinMax` (min/max génériques (ANY))
- `SysAdr` (SYSTEM.ADR/GET/PUT/VAL)
- `NewN` (NEW(p, n))
- `HeapGrow` (tas extensible (OBERON_HEAP/props))
- `ProcRun` (sous-processus SYSTEM.RUN/CAPTURE/PIPE)
- `NetDemo` (sockets TCP/UDP loopback (builtin Net + lib/Xdr))
- `ListDemo` (lib/Lists)
- `MapDemo` (lib/HashMap)
- `SetDemo` (lib/BigSet (crible N=10000))
- `DeepRec` (grosse pile de frames (OBERON_STACK))
- `RealT` (REAL (PACK/UNPK, bits))
- `XModC` (types cross-module (v2 .obc))
- `XAlC` (alias de types cross-module)
- `XConst` (constantes qualifiées)
- `XFnW` (champ sur résultat de fonction)
- `XInc` (INC/DEC étendu)
- `SDemo2` (lib/Strings (2))
- `SDemo3` (lib/Strings (3))
- `DListDemo` (lib/DLists)
- `StackDemo` (lib/Stack)
- `QueueDemo` (lib/Queue)
- `JsonDemo` (lib/Json)
- `TryRaise` (RAISE)
- `TryCatch` (TRY/CATCH/FINALLY)
- `DateDemo` (lib/Dates (SYSTEM.TIME))
- `RandomDemo` (lib/Random (splitmix64))
- `Base64Demo` (lib/Base64)
- `HashDemo` (lib/Hash (FNV-1a64 + SHA-1))
- `IniDemo` (lib/Ini (.props))

Exemples hors suite (outils/manuels) : `Bench` (perfs), `GcStress` (GC), `HeapProp` (props heap), `LexDump` (lexeur), `Echo` (stdin).
