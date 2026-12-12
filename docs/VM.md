# La machine virtuelle Oberon (`obvm` / `VM.exe` / `VM.Mod`)

Ce document décrit la **VM qui exécute le bytecode `.obc`** : son modèle de mémoire,
son jeu d'instructions, le format du fichier `.obc`, et les trois façons de la faire tourner.
Pour l'organisation mémoire détaillée (cellules, tags, tas, GC), voir [`docs/MEMOIRE.md`](MEMOIRE.md).

## 1. Les trois moteurs

| Moteur | Comment | Perf |
|---|---|---|
| `obvm` (C, stage-0) | `build/bin/obvm prog.obc [args...]` | la plus rapide (dispatch par **computed goto**, `vm.c`) |
| `VM.exe` (natif) | `ob2c VM.obc --embed` + gcc → `build/bin/VM.exe prog.obc` | VM.Mod compilée en C |
| `VM.Mod` (Oberon) | `obvm ../selfhost/VM.obc prog.obc` | VM écrite en Oberon, **threaded code** (dispatch par valeur procédurale) |

Outils associés : `obdis prog.obc` (désassembleur), `ob2c prog.obc [-o prog.c] [--embed]`
(transpile en C, embarque ou non le `.obc`), `obc X.Mod` (compilateur → `.obc`).

## 2. Modèle d'exécution

- **Cellule = 64 bits** (`Cell = int64_t`) : entier 32/64 bits, `REAL` (ses bits), booléen,
  caractère, ensemble (31 bits), ou **adresse taguée** (octet haut : `0x00` pile,
  `0x01` globale, `0x02` tas, `0x03` valeur procédurale — voir `docs/MEMOIRE.md`).
- **Pile des valeurs** (`stack[]`, capacité initiale 65536 cellules, extensible x2) + **pile des
  frames** (`frames[]` : mod, proc, pc, base, slink, extra, cref). Les paramètres et locaux
  d'une procédure vivent dans `stack[base..]`.
- **Liens statiques** : `slink` chaîne vers la frame de la déclaration englobante (procédures
  imbriquées). Les **closures** (`OP_PROCVAL` avec steps) sont des snapshots de frames sur le
  tas, matérialisés à `OP_CALLP`.
- **Tas** : free-list first-fit + découpe, croissance x2, GC mark-sweep (voir MEMOIRE.md §GC).

## 3. Le jeu d'instructions (97 opcodes, `bootstrap/src/ob.h`)

Convention : les opérandes suivent l'opcode, **1 octet par cellule** ; `u32` = 4 cellules
(petit-boutiste dans le `.obc`, lues en mémoire dans la VM C). Les opcodes sont **append-only**.

### 3.1 Constantes et variables
| Opcode | Opérandes | Sémantique |
|---|---|---|
| `OP_CONST_I` 1 | u32 | push entier 32 bits (signé) |
| `OP_CONST_R` 2 | f64 | push REAL (bits) |
| `OP_CONST_S` 3 | u32 idx | push réf de chaîne (pool) |
| `OP_CONST_L` 70 | i64 | push LONGINT 64 bits |
| `OP_LOAD_LOCAL` 4 / `OP_STORE_LOCAL` 5 / `OP_ADDR_LOCAL` 6 | u32 `(leveldiff<<16)|off` | accès local via lien statique |
| `OP_LOAD_GLOBAL` 7 / `OP_STORE_GLOBAL` 8 / `OP_ADDR_GLOBAL` 9 | u8 mod, u32 off | accès global (mod = id d'import local, résolu en gid absolu) |
| `OP_LOAD_AT` 10 / `OP_STORE_AT` 11 | — | lecture/écriture via adresse taguée (mémoire indirection) |
| `OP_TO_ADDR` 12 | — | pop réf tas raw, push adresse taguée `0x02…` |

### 3.2 Arithmétique et comparaisons
- `OP_IADD..OP_IODD` (13-20) : entiers 32 bits (résultat tronqué via `ToI32`).
- `OP_FADD..OP_FFLOOR` (21-27), conversions `OP_I2F` 28 / `OP_F2I` 29.
- Comparaisons entières `OP_ILT..OP_INE` (30-35) → 0/1 ; REAL `OP_FLT..OP_FNE` (36-41) ;
  générique `OP_EQ`/`OP_NE` (42-43) sur toute cellule 64 bits.
- Booléens : `OP_AND` 44, `OP_OR` 45, `OP_NOT` 46 (**non court-circuitants**).
- Ensembles (31 bits) : `OP_SET_UNION/DIFF/INTER/MEMBER` (47-50).
- `OP_SHL`/`OP_SHR` (67-68) ; `OP_AADD` 69 : addition 64 bits **pour l'arithmétique d'adresses
  taguées** (ne pas utiliser `OP_IADD` sur des adresses : il tronque à 32 bits et détruit le tag).
- LONGINT : `OP_LADD..OP_LODD` (71-78), comparaisons `OP_LLT..OP_LNE` (79-84), `OP_L2I` 85
  (troncature LONGINT→INTEGER).
- Min/max : `OP_IMIN/IMAX` 90-91, `OP_LMIN/LMAX` 92-93, `OP_FMIN/FMAX` 94-95.

### 3.3 Contrôle de flux et appels
| Opcode | Opérandes | Sémantique |
|---|---|---|
| `OP_JMP` 51 / `OP_JZ` 52 / `OP_JNZ` 53 | u32 cible (octet) | saut ; JZ/JNZ dépilent la condition |
| `OP_JUMPTABLE` 86 | u32 n, u32 base, u32 default, n×u32 cibles | superinstruction CASE : dépile le sélecteur, jump |
| `OP_CALL` 54 | u32 mod, u32 proc, u32 steps | appel ; steps = niveaux de liens statiques à remonter |
| `OP_RET` 55 | — | retour (dépile la frame, restaure pc) |
| `OP_PROCVAL` 88 | **3× u32** (lmod, proc, steps) | push valeur procédurale (tag `0x03`) ; steps=0xFFFFFFFF → valeur simple, sinon closure |
| `OP_CALLP` 89 | — | appel indirect via valeur procédurale dépilée |

### 3.4 Tas, tableaux, records
- `OP_NEW` 56 (u8 mod, u32 typeidx) : alloue le record pointé, push réf raw.
- `OP_NEW_DYN` 96 (u8 mod, u32 typeidx; dépile n) : `NEW(p, n)` sur pointeur vers open array (ext).
- `OP_ALLOC_ARRAY` 57 (u8 mod, u32 typeidx) : alloue un tableau (locaux), push réf.
- `OP_ELEM_ADDR` 61 : dépile index plat, dépile réf tableau → push **adresse taguée** de l'élément
  (avec bounds-check) ; suivi de `LOAD_AT`/`STORE_AT`. En-tête tableau : `[-ndim, dims…, total, gtype, …]`.
- `OP_LEN` 58 (u32 dim) ; `OP_ISTYPE` 59 / `OP_CHECKTYPE` 60 (u8 mod, u32 typeidx) : tests de type
  dynamique (tags runtime des records).
- `OP_COPY` 62 (u32 ncells), `OP_COPY_STR` 63 : copie mémoire bloc / chaîne.
- `OP_DISPOSE` 87 (u8 mod, u32 typeidx) : dépile adresse du slot, libère l'objet, écrit NIL.

### 3.5 Pile
`OP_DUP` 64, `OP_DROP` 65, `OP_SWAP` 66.

## 4. Le format `.obc` (« OBC7 », version 2)

Fichier binaire, lu en mémoire (`loadModuleMem`) ou embarqué dans un exécutable natif
(`ob2c --embed`). Par module, dans l'ordre (`module.c`) :

1. magic `"OBC7"` + version u32 (**2** ; le loader accepte aussi 1 — les vieux .obc v1
   sont lus avec `defMod` = nom du module courant)
2. nom du module (str), imports (u32 n + n str)
3. globales : u32 n, puis par globale (nom, type, offset, export) — le segment global est
   alloué au chargement ; les variables tableau globales y sont allouées sur le tas
4. types : u32 ntypes + sérialisation de chaque type : `u8 kind, str nom, str defMod, u8 exported`
   (depuis la v2, `defMod` = **module définissant le type**, utilisé pour canonicaliser les types
   nommés cross-module par nom qualifié `defMod.nom` — même record = même type = même tag runtime,
   même `IS`/extension), puis selon le kind : base, champs, dims, payload…
   (`isOpen` = sentinelle `0xFFFFFFFF` pour les open arrays)
5. procs : u32 nprocs ; **la proc 0 est toujours le corps du module** (créée en premier). Par proc :
   nom, export, nparams + params, nlocals, hasResult, **clen + code** (octets)
6. pool de chaînes : u32 n + n str (allouées sur le tas au chargement, `strRefs`)
7. section constantes (ignorée au chargement : les constantes sont pliées à la compilation)

Au chargement, les corps de modules s'exécutent **imports d'abord, module principal en dernier**.

## 5. Builtins (module fictif 255)

`OP_CALL mod=255, proc=id` appelle un builtin C/Oberon ; le résultat éventuel est écrit dans
`stack[base]` (`builtinHasResult`). IDs append-only (`parser.c`) : `Out.*` 0-12, `In.*` 5-8,
`Files.*` 20-32, `SYSTEM` 40-54 + `ADR/GET/PUT/VAL` 96-99 + `HEAPCAP` 100 + `STACKCAP` 116 +
`GC` 115, FFI 80-95 (`LOADLIB/SYMBOL/CALLC/CALLCA/MALLOC/FREE/PEEK/CSTR/STR/POKE/GETENV/EXEPATH/BYTECHK`),
sous-processus 101-103 (`RUN/CAPTURE/PIPE`), module `Net` 104-114 (TCP/UDP). Voir `docs/LANGAGE.md`,
`docs/FFI.md`, `docs/modules/`.

## 6. VM.Mod : le threaded code (selfhost/VM.Mod)

La VM écrite en Oberon traduit le bytecode au chargement en **code threadé** : le slot d'un
opcode contient directement la **valeur procédurale du handler** (`PROCC(handlers[op])`), les
opérandes restent des octets verbatim (1 octet/cellule — y compris le `n` de `OP_JUMPTABLE`, sur
4 cellules). Dispatch : `h := PROCV(code[cofs+pc]); INC(pc); h();` — un appel de procédure par
instruction, d'où l'intérêt des **superinstructions**.

**Fusions peephole** (`TryFuse`, ids `F_*` 100-123) : une séquence reconnue est remplacée par un
seul handler suivi des octets originaux (longueur conservée → cibles de saut valides). Dans un
handler fusionné, `cofs+pc` pointe sur le premier octet original et le handler avance `pc` de
`fuseLen-1` ; il doit inclure l'effet de toute la séquence. **Profilage** : `OBERON_PROFILE=1`
→ compteurs par handler + dump top-30 en fin de run.

## 7. Outils et réglages

```bash
build/bin/obvm prog.obc [args]          # exécuter
build/bin/obdis prog.obc                 # désassembler
build/bin/ob2c prog.obc -o prog.c         # transpiler en C (runtime = liboberon)
build/bin/ob2c prog.obc --embed -o prog.c # + .obc embarqué (exe autonome)
build/bin/obvm selfhost/VM.obc prog.obc   # via la VM Oberon
OBERON_PROFILE=1 ...                    # profilage des handlers (VM.Mod)
OBERON_HEAP=1M / OBERON_STACK=256K      # tailles initiales tas / pile (K/M/G)
OBERON_NOGC=1                           # diagnostic : désactive le GC auto
oberon.props / <app>.props               # clés heap= / stack=
```

Voir `docs/INSTALL.md` (installation, `OBERON_HOME`/`OBERON_PATH`), `docs/MEMOIRE.md` (mémoire),
`docs/LANGAGE.md` (langage), `docs/AUTOHEBERGEMENT.md` (feuille de route).
