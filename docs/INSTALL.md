# Installation et utilisation d'Oberon

> Document de synthèse : pré-requis, construction, installation dans `OBERON_HOME`,
> et manuel des commandes. Voir aussi [`REPRISE.md`](REPRISE.md) (démarrage rapide en
> session de développement), [`LANGAGE.md`](LANGAGE.md) (référence du langage) et
> [`FFI.md`](FFI.md) (accès aux librairies C).

---

## 0. Quelle chaîne utiliser ? (recommandation)

| Besoin | Chaîne conseillée |
|---|---|
| **Binaire performant à livrer** | `OC -c` (ou `ob2c --embed`) + gcc → exécutable natif autonome. Mesuré sur `Bench` (20M itérations) : ~0,4–0,6 s natif, vs 2,6 s sur `obvm`, 93 s sur `VM.Mod` natif |
| **Développement / test rapide** | `obc MonProg.Mod` puis `obvm MonProg.obc` |
| **Désassembler / inspecter le bytecode** | `obdis MonProg.obc` |
| **Vérifier la sémantique** (CI) | `tests/run_tests.sh` — les phases `PASS-VM`/`PASS-VMN` font tourner chaque exemple sur la VM écrite en Oberon (oracle indépendant d'`obvm` et d'`ob2c`) |
| **Faire évoluer le langage** | modifier `selfhost/OC.Mod` : c'est la **source de vérité** du dialecte ; le parser C du stage-0 (`bootstrap/src/parser.c`) reste figé. `OC.Mod` émet du `.obc` byte-identique au stage-0 **et** du C directement (`-c`), avec point fixe vérifié (OC.Mod se recompile en C identique) |
| **Exécuter sans gcc disponible** | `obvm` (la VM C suffit) — `VM.Mod` (VM en Oberon) sert surtout d'oracle de test et de preuve d'auto-hébergement |

Règle d'or : **le code rare et complexe (le compilateur) en Oberon lisible ; le code livré et exécuté souvent en natif via `ob2c`/`OC -c` + gcc.**

## 1. Pré-requis

| Outil | Rôle | Où le trouver |
|---|---|---|
| **gcc** (chaîne winlibs MinGW-w64) | compile la chaîne stage-0 en C | `C:\Local\Tools\mingw64-16.2.0\bin\gcc.exe` (détecté automatiquement par `build.cmd` ; sinon tout gcc ≥ C11 dans le `PATH`, ou `CC=/chemin/gcc make`) |
| **bash** (Git Bash / MSYS2) | lance `make` (MSYS2) et `tests/run_tests.sh` | installé avec Git for Windows |
| **make** *(optionnel)* | `make` à la racine (Linux/MSYS2) ; sous Windows pur : `build.cmd` (cmd.exe) | `mingw32-make` ou make de MSYS2 |
| **sqlite3.dll** *(optionnel)* | uniquement pour l'exemple FFI `SqlDemo.Mod` (chargée à l'exécution, jamais linkée statiquement) | `C:\Local\Tools\sqlite3\sqlite3.dll` (build.cmd/Makefile la copie dans `build/lib/` s'il la trouve — trouvée via le `PATH`, comme `liboberon.dll`) |
| clang/LLVM *(optionnel)* | `CC=clang make` fonctionne aussi (winlibs 16.2.0 fournit clang 23) | `C:\Local\Tools\mingw64-16.2.0\bin\clang.exe` |

**Aucun Python, Node ou autre runtime n'est nécessaire** : tout est en C + Oberon.


**Note :** Le kit winlibs (https://winlibs.com/) actuellement utilisé pour Oberon est le dernier kit Win64, POSIX + LLVM/CLANG + MinGW-w64 + UCRT (Universal C RunTime, remplaçe MSVCRT dans les binairesi Windows modernes) :
https://github.com/brechtsanders/winlibs_mingw/releases/download/16.2.0posix-23.1.3-14.0.0-ucrt-r3/winlibs-x86_64-posix-seh-gcc-16.2.0-mingw-w64ucrt-14.0.0-r3.zip


Configuration requise : Windows 64 bits. (Le code C est portable POSIX — le portage
macOS/Linux ne concerne que le chargement de DLL dans `ffi_glue.c`, voir
[`FFI.md`](FFI.md) §5.)

---

## 2. Construire Oberon (depuis les sources)

```bash
cd C:\Local\Projets\oberon
make                # Linux / MSYS2 (Makefile racine)
build.cmd           # Windows pur cmd.exe (mêmes étapes)
```

Produit l'**installation locale** à la racine du projet (notre `OBERON_HOME` de développement) :

```
build/
  bin/      obc obvm obdis ob2c            <- bootstrap C (.exe sous Windows)
            OC VM                     <- compilateur et VM écrits en Oberon,
                                              compilés natif gcc en mode --embed
  lib/      liboberon.dll/.so (+ .dll.a)   <- la librairie partagée (tout le runtime C)
            [sqlite3.dll]  MathLib/Strings/Sqlite .Mod/.obc  + selfhost /*.Mod/.obc (OC, OCS, VM)
  include/  ob.h lexer.h model.h module.h parser.h rt.h vm.h   <- headers publics
  gen/ obj/ C généré (OC/VM) et .o intermédiaires
```

Le `Makefile` racine (Linux/MSYS2) et `build.cmd` (Windows) compilent **une seule fois**
tous les modules helpers C (`ob`, `lexer`, `model`, `module`, `parser`, `rt`, `vm`,
`ffi_glue`) en objets, les linkent en **`liboberon`** (`.so` / `.dll` + `.dll.a`),
puis linkent les 4 outils contre cette librairie (`-Lbuild/lib -loberon`) : un outil ne
recompile plus que son propre `main`. Les headers sont copiés dans `build/include/`,
les modules de `lib/` dans `build/lib/` et **pré-compilés en `.obc`** avec `obc`.
`OC`/`VM` sont obtenus par auto-hébergement : `obc` compile `selfhost/OCS.Mod` +
`selfhost/OC.Mod`, puis `obvm OC.obc OC.Mod -c --embed` émet le compilateur en C
(embarqué) ; de même `ob2c VM.obc --embed` pour la VM ; gcc finalise.

**Vérifier que tout marche** (environ 8 min, 322 tests) :

```bash
cd C:\Local\Projets\oberon\bootstrap
./tests/run_tests.sh        # 322 tests
```

Chaque exemple de `examples/` est compilé puis exécuté sous 6 moteurs (VM C, natif C
via `ob2c`+gcc, binaire embarqué, compilateur OC.Mod, VM.Mod, VM.Mod natif) et la
sortie comparée à `tests/expected/`.

---

## 3. Installer dans son emplacement définitif (`OBERON_HOME`)

Layout cible (identique au `build/` produit à la racine du projet) :

```
$OBERON_HOME/
  bin/      obc.exe obvm.exe obdis.exe ob2c.exe
  lib/      liboberon.dll  liboberon.dll.a        <- runtime partagé (tous les helpers C)
            [sqlite3.dll]  MathLib.obc Strings.obc Sqlite.obc ... (+ les .Mod sources)
  include/  *.h  (headers publics pour compiler le C généré)
  oberon.props   (optionnel — voir §5)
```

**Copie manuelle** :

```bash
cp -r build/bin      C:/Oberon/bin
cp -r build/lib      C:/Oberon/lib
cp -r build/include  C:/Oberon/include
# optionnel, pour SqlDemo : la DLL ira dans lib/ (trouvée via le PATH)
cp /c/Local/Tools/sqlite3/sqlite3.dll  C:/Oberon/lib/
```

**Variables d'environnement** (Windows : `;` comme séparateur, `:` sous Linux) :

```bat
setx OBERON_HOME C:\Oberon
setx OBERON_PATH C:\MesProjetsOberon\lib
setx PATH "%PATH%;%OBERON_HOME%\lib"
```

> ⚠️ Sous **Windows**, le loader cherche `liboberon.dll` d'abord **dans le répertoire de
> l'exe** (`bin/`), puis dans le `PATH` — il n'existe pas d'équivalent de `$ORIGIN`.
> Deux possibilités équivalentes :
> - copier `liboberon.dll` (et `sqlite3.dll`) **dans `bin/`** à côté des exes, ou
> - laisser les DLL dans `lib/` et mettre **`%OBERON_HOME%\lib` dans le `PATH`** (cf. `setx` ci-dessus).
>
> Sous **Linux/macOS**, le loader ne regarde **pas** le répertoire de l'exe : le Makefile
> baked dans chaque binaire un rpath **`$ORIGIN/../lib`** (relogeable : l'installation peut être
> déplacée sans réinstaller) plus le rpath absolu de l'arbre de build. Rien à faire à l'install ;
> repli si besoin : `LD_LIBRARY_PATH=$OBERON_HOME/lib`.

- **`OBERON_HOME`** : racine de l'installation. Si absent, il est déduit automatiquement
  du chemin de l'exécutable lancé, en retirant le `\bin` final — c'est pourquoi les
  binaires **doivent** résider dans `$OBERON_HOME\bin`.
- **`OBERON_PATH`** : répertoires de recherche des modules importés, dans l'ordre.
  Le répertoire courant `.` est toujours ajouté **en tête**, et `$OBERON_HOME/lib`
  est toujours ajouté **en fin** s'il n'y figure pas. **Le premier module trouvé
  gagne** : on peut donc surcharger un module de la librairie en plaçant le sien plus
  tôt dans `OBERON_PATH`.

**Ordre de recherche complet** d'un `IMPORT M` (premier match retenu) :

1. répertoire du fichier `.Mod`/`.obc` en cours (`D`)
2. `D/../lib`, `D/../../lib` (layout historique du projet)
3. `.` (répertoire courant), puis les entrées de `OBERON_PATH`, puis `$OBERON_HOME/lib`

Pour chaque répertoire, on cherche `M.obc` puis `M.Mod` (le `.Mod` est alors compilé à la volée).

> ⚠️ Sous MSYS2/Git Bash, les chemins passés aux **exécutables natifs** Windows dans
> des variables d'environnement doivent être au format Windows (`C:/Oberon/lib`, pas
> `/c/Oberon/lib`) — MSYS ne retraduit pas les variables d'env arbitraires.

---

## 4. Les commandes

Toutes se trouvent dans `$OBERON_HOME/bin`. Depuis n'importe quel répertoire de projets :

### `obc` — compilateur Oberon-07 → bytecode

```bash
obc Hello.Mod                 # produit Hello.obc à côté du source
obc Hello.Mod -o /chemin/out.obc
```

### `obvm` — la machine virtuelle (interprète un `.obc`)

```bash
obvm Hello.obc                # exécute
obvm Echo.obc                 # lit sur stdin, ex.:  echo 42 | obvm Echo.obc
obvm Hello.obc arg1 arg2      # args accessibles via SYSTEM.ARGC / SYSTEM.ARGV(i)
```

### `obdis` — désassembleur

```bash
obdis Hello.obc               # listing lisible du bytecode sur stdout
```

### `ob2c` — transpiler bytecode → C (exécutable natif autonome)

```bash
ob2c Hello.obc -o Hello.c
gcc -O2 -std=gnu11 -o Hello.exe Hello.c $OBERON_HOME/... # runtime : voir ci-dessous
# version embarquée : le .obc est inclus dans le C, plus besoin du fichier .obc
ob2c Hello.obc --embed -o Hello_emb.c
```

Pour compiler le C généré, on link contre la **librairie partagée** et les headers
publics de l'installation :

```bash
gcc -O2 -std=gnu11 -w -I%OBERON_HOME%\include -o Hello.exe Hello.c -L%OBERON_HOME%\lib -loberon -lm
# sous bash/MSYS2 :
gcc -O2 -std=gnu11 -w -I"$OBERON_HOME/include" -o Hello.exe Hello.c -L"$OBERON_HOME/lib" -loberon -lm
```

(`-loberon` trouve `liboberon.dll.a` puis `liboberon.dll` ; `-lm` pour les maths du runtime.)

### `OC` — le compilateur écrit en Oberon (`selfhost/OC.Mod`), exécuté par `obvm`

```bash
obvm $OBERON_HOME/../selfhost/OC.obc Hello.Mod -o Hello.obc   # .obc byte-identique à obc
obvm OC.obc Hello.Mod -c -o Hello.c                          # backend C direct
obvm OC.obc Hello.Mod -c --embed -o Hello_emb.c               # C embarqué autonome
```

(Le point fixe est vérifié par la suite de tests : `OC.obc` recompile `OC.Mod` en un
`OC.c` identique, etc.)

### `VM` — la VM écrite en Oberon (`selfhost/VM.Mod`), exécutée par `obvm`

```bash
obvm VM.obc Hello.obc         # exécute Hello.obc sur la VM en Oberon
```

### `OC` / `VM` — les versions Oberon compilées en natif embarqué (construites par `make`/`build.cmd`)

Ce sont `OC.Mod` et `VM.Mod` compilés en C (mode `--embed` : leur `.obc` est embarqué
dans l'exécutable) puis gcc — aucun interprète requis, autonomes :

```bash
OC Hello.Mod -o Hello.obc            # compilateur Oberon natif : .obc byte-identique à obc
OC Hello.Mod -c --embed -o Hello.c   # émet du C embarqué, comme OC -c
VM Hello.obc                        # exécute Hello.obc sur la VM écrite en Oberon, en natif
```

(Le point fixe est vérifié par les phases `PASS-OBCC`/`PASS-OBCVM` de la suite de tests.)

### Chaîne complète « programme natif autonome » (exemple)

```bash
obc MonProg.Mod                                   # -> MonProg.obc
ob2c MonProg.obc --embed -o MonProg.c             # C autonome (obc embarqué)
gcc -O2 -std=gnu11 -w -I%OBERON_HOME%\include -o MonProg.exe MonProg.c -L%OBERON_HOME%\lib -loberon -lm
./MonProg.exe                                     # plus besoin de obvm ni de .obc !
```

---

## 5. Fichier de propriétés `oberon.props`

Fichier texte `key=value` lu au démarrage dans le répertoire courant, puis dans
`$OBERON_HOME/oberon.props` (`#` = commentaire, `=` ou `:` comme séparateur,
**pas d'espace avant le séparateur**, première occurrence gagnante, lignes de
512 caractères max) :

```properties
# taille du tas de la VM, en cellules de 8 octets (défaut 8192 = 64 Ko, min 1024)
# suffixes K / M / G acceptés ; la variable d'env OBERON_HEAP a priorité sur le fichier
heap=1M
# taille initiale de la pile des valeurs, en cellules (défaut 65536, min 4096) — 10/12
# la pile grandit de toute façon x2 à la demande ; ceci ne fixe que la capacité de départ
# la variable d'env OBERON_STACK a priorité sur le fichier
stack=256K
```

```bash
OBERON_HEAP=64M obvm GrosProg.obc    # prioritaire sur oberon.props
OBERON_STACK=1M obvm GrosProg.obc     # idem pour la pile des valeurs (10/12)
```

Lecture depuis un programme Oberon : `SYSTEM.HEAPCAP()` et `SYSTEM.STACKCAP()`
(retournent la capacité courante, en cellules). Voir `docs/MEMOIRE.md` pour l'organisation
mémoire complète (pile, frames, tas, code, pools de chaînes, GC).

### 5.1 Fichier de propriétés **par application** (`X.props`)

En plus du `oberon.props` global, chaque application peut avoir son propre fichier
à côté de son `.obc` : `GrosProg.obc` → **`GrosProg.props`** dans le même répertoire
(pour un exécutable embarqué `prog.exe` : `prog.props` à côté de l'exe).
Même format `key=value` ; le fichier application **écrase clé par clé** le global.

```properties
# GrosProg.props — ne s'applique qu'à GrosProg.obc
heap = 256M
```

Ordre de priorité final : `OBERON_HEAP` (env) > `X.props` (application) >
`oberon.props` (global : CWD puis `$OBERON_HOME`) > défaut. Test :
`examples/HeapProp.Mod` affiche la capacité du tas via `SYSTEM.HEAPCAP()`.

Laisser le tas petit par défaut garde la VM rapide ; ne l'augmenter que pour les
programmes gourmands en données.

---

## 6. Récapitulatif rapide

```bash
# 1. construire depuis les sources
cd C:\Local\Projets\oberon && make && cd bootstrap && ./tests/run_tests.sh

# 2. installer
cp -r build/bin C:\Oberon\bin ; cp -r build/lib C:\Oberon\lib ; cp -r build/include C:\Oberon\include
setx OBERON_HOME C:\Oberon

# 3. utiliser
obc MonProg.Mod && obvm MonProg.obc
```
