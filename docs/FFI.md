# FFI — Foreign Function Interface (accès aux librairies C depuis Oberon)

> État au 29/11/2026, revu le 05/12. Implémentation : `bootstrap/src/ffi_glue.c`, compilée
> dans **`liboberon.dll`/`.so`** (Makefile `HELPERS`) — donc présente dans `obc/obvm/obdis/ob2c/OC/VM`
> et dans tout exécutable natif linké avec `-loberon` (aucun `.c` de glue à rajouter à la ligne gcc).
> Builtins `SYSTEM` ids **80–91** + **92–95**.
> Binding exemple complet : `lib/Sqlite.Mod` (SQLite **100 % Oberon**, testé par `examples/SqlDemo.Mod`).

## 1. Principe

Aucune édition de lien statique : les librairies externes (DLL `.dll`, `.dylib`, `.so`)
sont **chargées à l'exécution**, et les fonctions appelées via des pointeurs. Le bytecode
`.obc` et les programmes Oberon restent donc portables tels quels.

## 2. API Oberon (module `SYSTEM`)

```oberon
(* --- appel de fonctions C --- *)
PROCEDURE CALLC(fn: LONGINT; n: INTEGER; a0, a1, ..., a7: LONGINT): LONGINT;
   (* appelle fn avec n (0..8) args entiers/pointeurs 64 bits ; résultat = RAX *)
PROCEDURE CALLCA(fn: LONGINT; n: INTEGER; argsPtr: LONGINT): LONGINT;
   (* idem, n (0..32) args lus dans le tableau int64 pointé par argsPtr
      (p := MALLOC(8*n); POKE(p + 8*i, val)) — lève la limite des 8 args *)

(* --- chargement dynamique --- *)
PROCEDURE LOADLIB(path: ARRAY OF CHAR): LONGINT;   (* handle, 0 si échec *)
PROCEDURE SYMBOL(lib: LONGINT; name: ARRAY OF CHAR): LONGINT;  (* adresse, 0 si absent *)
PROCEDURE FREELIB(lib: LONGINT);

(* --- chaînes et mémoire C --- *)
PROCEDURE CSTR(s: ARRAY OF CHAR): LONGINT;          (* copie C NUL (malloc) — ne pas oublier FREE *)
PROCEDURE STR(p: LONGINT; VAR buf: ARRAY OF CHAR);  (* copie la chaîne C pointée par p dans buf *)
PROCEDURE MALLOC(size: LONGINT): LONGINT;
PROCEDURE FREE(p: LONGINT);
PROCEDURE PEEK(p: LONGINT): LONGINT;                (* lit 8 octets à l'adresse p *)
PROCEDURE POKE(p, v: LONGINT);                      (* écrit 8 octets *)

(* --- divers --- *)
PROCEDURE GETENV(name: ARRAY OF CHAR; VAR buf: ARRAY OF CHAR): BOOLEAN;
PROCEDURE EXEPATH(VAR buf: ARRAY OF CHAR): INTEGER; (* chemin de l'exécutable courant *)

(* --- accès mémoire brut (rapport §9.6, depuis 01/12) --- *)
PROCEDURE ADR(VAR x: ANY): LONGINT;              (* adresse interne (taguée) de x *)
PROCEDURE GET(a: LONGINT; VAR x: ANY);           (* x := cellule à l'adresse a *)
PROCEDURE PUT(a: LONGINT; x: LONGINT);           (* cellule à l'adresse a := x *)
(* SYSTEM.VAL(T, x) : cast cellule, traité par le compilateur (aucun code émis) *)
```

**Retour des fonctions** : `CALLC`/`CALLCA` renvoient le **registre RAX** sous forme de
`LONGINT` — c'est directement utilisable comme entier, pointeur ou handle.

## 3. Exemples d'usage

### 3.1 Appeler une fonction C simple (msvcrt)

```oberon
lib := SYSTEM.LOADLIB("msvcrt.dll");
strlen := SYSTEM.SYMBOL(lib, "strlen");
s := SYSTEM.CSTR("Bonjour");
n := SYSTEM.CALLC(strlen, 1, s, 0, 0, 0, 0, 0, 0, 0);   (* n = 7 *)
SYSTEM.FREE(s);
```

### 3.2 Plus de 8 arguments : `CALLCA` avec un tableau d'args

```oberon
fn := SYSTEM.SYMBOL(lib, "sum20");      (* int64_t sum20(int64_t x20) dans une DLL *)
p := SYSTEM.MALLOC(8 * 20);
i := 0; WHILE i < 20 DO SYSTEM.POKE(p + 8*i, i + 1); INC(i) END;
r := SYSTEM.CALLCA(fn, 20, p);          (* r = 210 *)
SYSTEM.FREE(p);
```
(Test réel : `bootstrap/tests/out/ffi/FfiArgs.Mod` + `ffitest.dll`, 20 args → 210 ✓.)

### 3.3 Chaîne renvoyée par la fonction C

```oberon
p := SYSTEM.CALLC(SYSTEM.SYMBOL(lib, "getenv"), 1, SYSTEM.CSTR("PATH"), 0,0,0,0,0,0,0);
SYSTEM.STR(p, buf);                     (* buf: ARRAY 1024 OF CHAR *)
```

### 3.4 `double` en argument ou en retour (contournement par pointeur de sortie)

`CALLC` ne touche pas aux registres XMM, donc pas de `double` en arg/retour direct :

```oberon
(* au lieu de r := sin(1.0), appeler une fonction C qui écrit le double via un pointeur : *)
p := SYSTEM.MALLOC(8);
SYSTEM.CALLC(fnSinOut, 2, SYSTEM.REALBITS(1.0), p, 0,0,0,0,0,0);  (* fnSinOut(double x, double* out) *)
r := SYSTEM.BITSREAL(SYSTEM.PEEK(p));   (* REAL depuis les 8 octets *)
SYSTEM.FREE(p);
```

### 3.5 Binding complet : SQLite (`lib/Sqlite.Mod`)

```oberon
lib := SYSTEM.LOADLIB("sqlite3.dll");   (* ou chemin absolu en repli *)
pOpen := SYSTEM.SYMBOL(lib, "sqlite3_open");
rc := SYSTEM.CALLC(pOpen, 2, SYSTEM.CSTR("test.db"), pp, 0,0,0,0,0,0);
```
Voir `lib/Sqlite.Mod` (Open/Exec/Prepare/Step/ColumnInt/ColumnText/Errmsg…) et
`examples/SqlDemo.Mod`. Note : `Exec` passe un **callback NULL** et on boucle en
`Prepare/Step` — voir limitation 4.3.

### 3.6 Passer l'adresse d'une variable Oberon à du C (out-params) : `SYSTEM.ADR` + `GET`/`PUT`

Depuis le 01/12, `SYSTEM.ADR`/`GET`/`PUT` (rapport Oberon-07 §9.6) sont implémentés
(builtins 96–98 + `VAL` traité par le compilateur) dans les trois strates
(stage-0 C, `VM.Mod`, `OC.Mod`) — test `examples/SysAdr.Mod` :

```oberon
VAR x: LONGINT; p: LONGINT;
p := SYSTEM.MALLOC(8);                       (* double* out côté C *)
SYSTEM.CALLC(fnSinOut, 2, SYSTEM.REALBITS(1.0), p, 0,0,0,0,0,0);
r := SYSTEM.BITSREAL(SYSTEM.PEEK(p));

(* adresse d'une variable Oberon passée à C : *)
a := SYSTEM.ADR(x);                          (* adresse taguée interne *)
SYSTEM.CALLC(fnGetInt, 1, a, 0,0,0,0,0,0,0); (* fnGetInt(int64_t* out) écrit dans x *)
Out.Long(x, 0);                              (* lu après l'appel *)

(* lecture/écriture mémoire directe (cellules 64 bits) : *)
SYSTEM.PUT(a, 12345);
SYSTEM.GET(a, y);                            (* y: LONGINT := 12345 *)
```

`ADR` fonctionne sur variable globale, locale, champ de record, élément de tableau
et champ de record heap (`p^.b`). `VAL(T, v)` reinterprète la cellule sans code émis
(ex. `SYSTEM.VAL(REAL, 4609434218613702656)` = 1.5).

## 4. Limitations actuelles

1. **Arguments entiers/pointeurs 64 bits uniquement** (`CALLC` ≤ 8 args, `CALLCA` ≤ 32).
   Les `float`/`double` passent dans les registres XMM (x64) / V0-V7 (ARM64), que le FFI
   ne touche pas → **wrapper C mince** ou **pointeur de sortie** (ex. 3.4, 3.6).
2. **Retour = RAX uniquement** (entier/pointeur). Un `double` en retour est dans XMM0 :
   même contournement (pointeur de sortie + `PEEK` + `BITSREAL`).
3. **Pas de structs by value** (passées/retournées par valeur) — les passer via pointeur.
4. **Pas de callback C→Oberon** : la fonction C appelée ne doit pas rappeler dans la VM
   (pas de réentrance). Choisir des API sans callback (boucle `prepare/step` plutôt que
   `sqlite3_exec` avec callback).
5. **`LOADLIB`** : ordre de recherche de l'OS (Windows : répertoire de l'exe, PATH,
   System32…). Mettre la DLL **à côté de l'exécutable** ou donner un **chemin absolu**
   (un chemin relatif n'a pas fonctionné dans nos tests).
6. Les pointeurs C (`CSTR`, `MALLOC`) sont à libérer explicitement (`FREE`) — pas de GC.

## 5. Portabilité OS / processeur

| Aspect | État | Pour porter ailleurs |
|---|---|---|
| Appel C (ABI registres/pile) | ✅ portable — prototypes C `F0..F32`, le compilateur C génère l'ABI de la cible (x64-Windows RCX/RDX/…, x64-macOS/Linux SysV RDI/RSI/…, ARM64 X0–X7…) | rien à faire |
| Bytecode `.obc`, VM, OC.Mod, `rt.c` | ✅ C standard portable | rien (déjà `#ifdef _WIN32` pour le chemin de l'exe) |
| Chargement dynamique (`LOADLIB`/`SYMBOL`/`FREELIB`) | ✅ **porté 29/11 et validé sous WSL2 le 03/12** : wrappers `obLoadLib`/`obGetSym`/`obFreeLib` dans `ffi_glue.c` — `#ifdef _WIN32` → `LoadLibraryA`/`GetProcAddress`/`FreeLibrary`, sinon `dlopen(RTLD_NOW|RTLD_GLOBAL)`/`dlsym`/`dlclose` (`.dylib` macOS, `.so` Linux, link `-ldl`) | recherche : `PATH` (Win) / `LD_LIBRARY_PATH`+`DYLD_LIBRARY_PATH` + répertoire de l'exe. **Branche POSIX testée OK sous WSL2** (SqlDemo via `libsqlite3.so.0`) ; macOS à valider |
| macOS | — | ABI SysV gérée par les prototypes ; penser au **code signing** (hardened runtime) et aux chemins `*.dylib` (`@rpath`, `install_name_tool`) |
| ARM64 (Windows Snapdragon, Mac M) | — | ABI gérée par les prototypes C ; la chaîne de build (gcc/clang cible ARM64) est le seul vrai travail |
| Trampoline asm générique | ❌ volontairement **non fait** | inutile : les prototypes C couvrent 0..32 args portablement ; l'asm n'aurait été utile que pour les flottants (XMM) — géré par wrapper C |
| Flottants / structs by value / callbacks | ❌ | wrapper C mince par fonction, ou vendor **libffi** (backends x64+ARM64 inclus, ~100–300 Ko) si besoin de callbacks C→Oberon (closures) |

### Plan de portage macOS/Linux (quand besoin)

1. `ffi_glue.c` : ✅ fait 29/11 (wrappers `obLoadLib`/`obGetSym`/`obFreeLib`, `#ifdef _WIN32` / `dlfcn.h`). ✅ validé sous WSL2 le 03/12 (dlopen/dlsym, SqlDemo via libsqlite3.so.0) ; macOS reste à valider.
2. Suffixes de librairies et variables d'env de recherche à adapter (`DYLD_LIBRARY_PATH`, `LD_LIBRARY_PATH`).
3. `Makefile` racine : choisir gcc/clang selon l'OS (`CC=... make`) ; binaires sans `.exe` sous Linux.
4. Tests : la suite `run_tests.sh` est déjà POSIX-shell ; `SqlDemo` charge `libsqlite3.dylib`/`.so`.

## 6. Fichiers concernés

- `bootstrap/src/ffi_glue.c` — tout le FFI C (ids 80–95).
- `bootstrap/src/rt.c` — aussi les builtins 96–98 (`ADR`/`GET`/`PUT` via `memRead`/`memWrite` sur adresses taguées).
- `bootstrap/src/rt.c` — `callBuiltin`, `builtinNparams`/`builtinHasResult`.
- `bootstrap/src/parser.c` — déclaration des procédures `SYSTEM.*` (ids append-only).
- `selfhost/VM.Mod` — wrappers `CallBuiltin` (VM en Oberon fait suivre au host).
- `selfhost/OC.Mod` — idem pour le compilateur en Oberon.
- `lib/Sqlite.Mod` — binding SQLite pur Oberon (référence d'usage).
- `bootstrap/tests/out/ffi/FfiArgs.Mod` — test manuel `CALLCA` à 20 args (`ffitest.dll`).
