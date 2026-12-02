# Feuille de route — auto-hébergement (VM et compilateur écrits en Oberon)

Ce document consigne les décisions de conception pour passer de la chaîne
d'outils C (**stage-0**) à une VM puis un compilateur écrits en Oberon eux-mêmes.
**État au 02/12/2026 : l'auto-hébergement est atteint** — voir §6. Pour le dialecte,
voir [`LANGAGE.md`](LANGAGE.md) ; pour l'architecture du stage-0 et les commandes,
voir le `README.md` ; point d'entrée après compactage : [`REPRISE.md`](REPRISE.md).

## Vue d'ensemble

```
stage-0 (C)          obc / obvm / obdis / ob2c en C — build racine (make / build.cmd)
   │                 → build/bin/{obc,obvm,obdis,ob2c,obcc,obcvm} + build/lib + build/include
   ├─► étape 1 ✅ : module SYSTEM + opérateurs bitwise + casts (builtins 40–54)
   ├─► étape 2 ✅ : computed goto dans la VM C (dispatch rapide)
   ├─► étape 3 ✅ : backend C (`ob2c` : .obc → C déroulé, gcc ; option --embed autonome)
   ├─► étape 4 ✅ : VM.Mod écrit en Oberon (~2040 lignes, 163 procs), exécuté par obvm
   ├─► étape 5 ✅ : VM.Mod transpilé en C par ob2c + gcc → obcvm.exe (natif embarqué)
   └─► étape 6 ✅ : compilateur en Oberon (OCS.Mod lexer + OC.Mod ~3980 lignes) émettant
                   du .obc octet-identique au stage-0 ET du C (backend -c), avec
                   auto-compilation au point fixe ; oc.obc → oc2.c → gcc → oc2 identique
```

`gcc` reste le substrat final, en bas de la pile. `ob2c` reste utile pour produire des
exécutables natifs **autonomes** (--embed) à partir de n'importe quel .obc ; le backend
C d'OC.Mod (`-c`) sert surtout à l'auto-hébergement du compilateur lui-même.

Tests : **366/366** (`bootstrap/tests/run_tests.sh`) = 33 exemples × 8 phases
(obvm C, natif ob2c, natif --embed, natif OC -c, VM.Mod sur obvm, VM.Mod natif,
obcc, obcvm) + `PASS-OC` (cmp octet du .obc émis par OC.Mod vs stage-0) + 4 cas props.

## 1. Interface avec l'OS : le module `SYSTEM`

> ✅ **Implémenté dans le stage-0** : builtins 40–54 (bitwise 64 bits, ARGC/ARGV, TICKS,
> EXIT, casts L2I/REALBITS/BITSREAL/I2REAL), 80–95 (FFI : CALLC/CALLCA/LOADLIB/SYMBOL/
> MALLOC/PEEK/POKE/…), 92–94 (BYTECHK/PACK/UNPK), **96–98 ADR/GET/PUT + 99 VAL** (01/12,
> rapport §9.6), **100 HEAPCAP** (01–02/12). Tests : `SysDemo.Mod`, `SysAdr.Mod`,
> `HeapProp.Mod`.

| Fonction | Sert à |
|---|---|
| `BAND/BOR/BXOR/BNOT/LSH/ROT/BIT` (`LONGINT`) | décoder opcodes et adresses taguées, manipuler les en-têtes du tas |
| `ARGC`, `ARGV(i, VAR s)` | récupérer le `.obc` à exécuter, les arguments du compilateur |
| `TICKS: LONGINT` | benchmarks (dispatch, VM Oberon vs VM C) |
| `EXIT(code)` | code de retour propre |
| `ADR(VAR x: ANY): LONGINT`, `GET(a, VAR x: ANY)`, `PUT(a, x)` | accès mémoire brut sur adresses taguées — out-params FFI (docs/FFI.md §3.6) |
| `VAL(T, x)` | cast au niveau cellule, traité par le compilateur (aucun code émis) |
| `HEAPCAP(): LONGINT` | capacité courante du tas (lisible dans les programmes, ex. HeapProp) |
| FFI 80–95 (`CALLC`, `LOADLIB`, `SYMBOL`, `MALLOC`, `PEEK/POKE`, …) | accès aux librairies C (SQLite via `lib/Sqlite.Mod`, test `SqlDemo.Mod`) |

**ADR/GET/PUT/VAL sont finalement implémentés (01/12)** — le « choix délibéré » initial
de s'en passer a été levé : ils ouvrent le FFI aux paramètres de sortie C. La mémoire de
VM.Mod reste un `ARRAY OF LONGINT` ; les adresses taguées restent un détail interne.

**Signaux : gérés par l'hôte, pas par le langage.** Aucune surface dialecte pour
l'instant.

## 2. Dispatch rapide — trois niveaux

1. **VM C (stage-0)** ✅ : *computed goto* GCC (`OPLABEL` + `dispatchTab` dans `vmRun`,
   fallback switch portable). Mesuré à l'époque (`Bench` 20M itérations) : 2133 ms
   computed goto vs 3067 ms switch (×1,44).
2. **`VM.Mod` en Oberon** ✅ : threaded code — au chargement, chaque slot d'instruction
   reçoit la valeur procédurale de son handler (`handlers[op]`, cast `PROCV`), la boucle
   fait `h := PROCV(code[cofs+pc]); INC(pc); h()`. C'est notre *computed goto* à nous.
   Resynchronisation de `pc` depuis la frame seulement quand celle-ci change (call/ret).
3. **Superinstructions / fusion** ✅ partielle :
   - `OP_JUMPTABLE` (86) : `CASE` dense → saut O(1) (obvm) / vrai `switch` C (ob2c).
   - Fusion de peephole au chargement dans VM.Mod (29/11) : 12 handlers fusionnés
     (ids internes 100–111 : `F_LL_BIN`, `F_LC_BIN`, `F_STK_L_BIN`, `F_LL_BIN_ST`,
     `F_INC_L`, `F_MOV_LL`, `F_GG_BIN`, `F_GC_BIN`, `F_STK_G_BIN`, `F_GG_BIN_GST`,
     `F_INC_G`, `F_MOV_GG`), longueur identique (cibles de saut valides sans remap).
     Mesuré : Bench 20M, VM.Mod natif 141124 → 93078 ms (×1,52).
   - Reste : affiner avec un **profiler par handler** (compteurs dans un build debug),
     puis éventuellement `GLOAD_ADD`/`LLOAD_ADD`/`CALL_STMT`/`DJNZ`.

   Le format `.obc` reste **append-only** (magic `OBC7` + version) : les nouveaux
   opcodes vont en fin d'enum (`OP_NEW_DYN` = 96 le 02/12, `OP_COUNT` = 97), les
   anciens .obc continuent de charger. Source de vérité : `bootstrap/src/ob.h`
   (constantes recopiées à la main dans VM.Mod et OC.Mod — générées par script).

## 3. Contrat de stabilité du format `.obc`

- Magic `"OBC7"` + `u32 version` ; opcodes **append-only** ; kinds de types append-only
  (`TK_BYTE` = 12, `TK_PROC` = 11).
- Loader partagé compilateur/VM (`bootstrap/src/module.c`, lecture depuis mémoire ou
  fichier) ; OC.Mod lit/écrit ce format depuis Oberon via `Files` — d'où le format
  documenté dans le `README.md`.

## 4. Extensions du dialecte motivées par l'auto-hébergement

| Extension (ext) | Pourquoi | Quand |
|---|---|---|
| `LONGINT` 64 bits, `Out.Long` | cellules = adresses taguées 64 bits | 24/11 |
| `Files` (I/O binaire), `Out.Byte`/`In.Byte` | loader .obc, strings | 24/11 |
| open arrays `VAR a: ARRAY OF T` + `LEN` | passage de buffers | 25/11 |
| `NEW`/`DISPOSE` sur `POINTER TO ARRAY OF T` | tas dynamique | 25/11 |
| types procéduraux + closures | threaded code (handlers) | 26/11 |
| records en ligne / VAR record / ARRAY OF RECORD | tables de symboles d'OC.Mod | 27/11 |
| BYTE + PACK/UNPK + BYTECHK | rapport §6.1/§10.2 | 29/11 |
| `SYSTEM.ADR/GET/PUT/VAL` | FFI out-params, accès brut | 01/12 |
| props `oberon.props` / `<app>.props` / `OBERON_HEAP` + `HEAPCAP()` | réglage du tas, lisible des programmes | 01/12 |
| **`ARRAY OF T` en déclaration de type + `NEW(p, n)`** (`OP_NEW_DYN`=96) | **tas extensible de VM.Mod** | 02/12 |

## 5. Tas extensible (01–02/12)

- **VM C** : tas `malloc`/`realloc`, croissance ×2 (`heapAlloc`), floor lu dans
  `OBERON_HEAP` > `<app>.props` > `oberon.props` (CWD, `$OBERON_HOME`) > 8192 cellules,
  min 1024, suffixes K/M/G (`obPropLongApp`/`obAppPropsPath` dans module.c).
- **VM.Mod** : idem, en Oberon pur — `heap: POINTER TO ARRAY OF LONGINT` alloué par
  `NEW(heap, floor)`, `GrowHeap` ×2+1024 jusqu'à `MAXHEAP` = 64M cellules, floor lu par
  `PropLong`/`HeapFloor` (mêmes fichiers, même précédence). `HEAPCAP` = `heapCap`.
  Conséquence : `obcvm OC.obc …` fonctionne avec un `OC.props` (`heap=64M`) à côté de
  OC.obc (OC.Mod a besoin de ~21,5M–38,5M cellules). Croissance mesurée identique à la C
  (`HeapGrow.Mod` : 8192 → 401068 des deux côtés).

## 6. Le compilateur en Oberon : OC.Mod ✅

- `selfhost/OCS.Mod` (lexer, ~470 lignes) + `selfhost/OC.Mod` (~3980 lignes, 120 procs) :
  parseur single-pass qui émet du `.obc` **octet-identique** au stage-0 sur tous les
  exemples (phase `PASS-OC` = `cmp`), et **se compile lui-même au point fixe**
  (OC.obc → OC2.obc → OC3.obc identiques).
- Backend C : `obvm OC.obc X.Mod -c [-e|--embed] -o X.c` → gcc → exécutable natif ;
  point fixe C vérifié (`oc2` recompile OC.Mod en C identique). Phase `PASS-OCC`.
- Binaires natifs embarqués : `build/bin/obcc.exe` (OC.Mod compilé natif) et
  `build/bin/obcvm.exe` (VM.Mod compilé natif), construits par le build racine.

## 7. Benchmarks compilateurs (02/12, `Bench2.Mod` = 54 Ko / 200 procs, .obc identique cmp)

| Configuration | Temps | × vs C |
|---|---|---|
| `obc.exe` (C) | ~80 ms | 1,0 |
| `obcc.exe` (OC.Mod → C → gcc, natif) | ~233 ms | ×3 |
| `obvm OC.obc` (OC.Mod sur VM C) | ~466 ms | ×6 |
| `obcvm OC.obc` (OC.Mod sur VM.Mod natif, `OC.props heap=64M`) | ~14,3 s | ×180 |

Sur OC.Mod lui-même (~4000 lignes) : 90 ms / 450 ms / 1,35 s / ~49 s.
Conclusion : la chaîne 100 % Oberon produit le même bytecode mais coûte ~2 niveaux
d'interprétation ; le chemin performant reste `obc` (compile) et `ob2c`+gcc (exécution).

## 8. Plan d'exécution — tout est livré ✅

| Étape | Livrable | Validé par |
|---|---|---|
| 0 ✅ | toolchain C `obc`/`obvm`/`obdis`/`ob2c` | `run_tests.sh` (366/366) |
| 1 ✅ | module SYSTEM + bitwise + casts (40–54) | `SysDemo.Mod` |
| 2 ✅ | computed goto dans `vm.c` | Bench : ×1,44 vs switch |
| 3 ✅ | `ob2c` .obc → C (+ `--embed`) | phases PASS-C / PASS-EMBED |
| 4 ✅ | `selfhost/VM.Mod` (threaded code) | phase PASS-VM |
| 5 ✅ | VM.Mod natif (`obcvm.exe`) | phase PASS-VMN |
| 6 ✅ | `OCS.Mod` + `OC.Mod` → .obc identique + backend C, point fixe | phases PASS-OC / PASS-OCC / PASS-OBCC |

## 9. Reste à faire (hors de cette feuille de route)

- GUI : projet séparé `oberon-gui` (SDL2 + Nuklear, `lib/Gui.Mod` pur Oberon via FFI).
- Profiler VM.Mod (compteurs par handler) puis superinstructions restantes (§2.3).
- Validation de la branche POSIX du FFI (`dlopen`/`dlsym`) sur Linux/macOS — voir docs/FFI.md.
- `SYSTEM.SIZE` (rapport §9.6) non implémenté — à ajouter si besoin réel.
