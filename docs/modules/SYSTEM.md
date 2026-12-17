# Module `SYSTEM` — interface bas niveau avec l'OS

Builtin (ext). Tout est en `LONGINT` (64 bits) sauf indication.

## Opérateurs bit à bit

`BAND(a,b)`, `BOR(a,b)`, `BXOR(a,b)`, `BNOT(a)`, `LSH(a,n)` (décalage gauche, n négatif = droite logique), `ROT(a,n)` (rotation), `BIT(a,n)` (bit n → 0/1).

## Programme, horloge, sortie

| Signature | Sémantique |
|---|---|
| `ARGC(): INTEGER` | nb d'arguments (hors argv[0]) |
| `ARGV(i: INTEGER; VAR buf: ARRAY OF CHAR)` | argument i (0 = chemin du programme) |
| `TICKS(): LONGINT` | horloge en millisecondes |
| `TIME(): LONGINT` | temps Unix en secondes (UTC, depuis 1970-01-01 ; 16/12) — voir `Dates.Mod` |
| `EXIT(code: INTEGER)` | termine avec ce code |
| `GETENV(name: ARRAY OF CHAR; VAR buf: ARRAY OF CHAR): BOOLEAN` | lit une variable d'environnement |
| `GC(): LONGINT` | force le GC mark-sweep, retourne le tas utilisé (cellules) |
| `HEAPCAP(): LONGINT` | capacité du tas (cellules) |

## Mémoire brute (Oberon-07 §9.6) — adresses taguées

Les adresses sont des cellules taguées (octet haut : 0 = pile, 1 = globale, 2 = tas, 3 = proc).

| Signature | Sémantique |
|---|---|
| `ADR(VAR x: ANY): LONGINT` | adresse de `x` |
| `VAL(T, x: ANY): T` | cast de cellule (ex. `VAL(P, a)` pour relire un pointeur stocké dans un `ANY`) |
| `GET(a: LONGINT; VAR x: ANY)` | `x :=` contenu mémoire à `a` |
| `PUT(a: LONGINT; x: LONGINT)` | écrit `x` à l'adresse `a` |

## Casts de valeurs

`L2I(x: LONGINT): INTEGER`, `I2REAL(x: INTEGER): REAL`, `REALBITS(r: REAL): LONGINT`, `BITSREAL(b: LONGINT): REAL`, `PROCV(x: LONGINT): PROCEDURE()`, `PROCC(p: PROCEDURE()): LONGINT`.

## FFI — appel de fonctions C (voir [FFI.md](../FFI.md))

| Signature | Sémantique |
|---|---|
| `LOADLIB(path: ARRAY OF CHAR): LONGINT` | charge une DLL/.so (`LoadLibraryA`/`dlopen`) ; 0 si échec. Chemin absolu conseillé |
| `SYMBOL(lib: LONGINT; name: ARRAY OF CHAR): LONGINT` | adresse d'une fonction exportée ; 0 si absente |
| `FREELIB(lib: LONGINT)` | décharge la librairie |
| `CALLC(fn: LONGINT; n: INTEGER; a0..a7: LONGINT): LONGINT` | appelle `fn` avec ≤ 8 args (entiers/pointeurs), résultat RAX |
| `CALLCA(fn: LONGINT; n: INTEGER; argsPtr: LONGINT): LONGINT` | idem ≤ 32 args via tableau de cellules (`MALLOC` + `POKE`) |
| `CSTR(s: ARRAY OF CHAR): LONGINT` | chaîne C NUL allouée (MALLOC) |
| `STR(p: LONGINT; VAR buf: ARRAY OF CHAR)` | copie la chaîne C pointée par `p` |
| `MALLOC(size: LONGINT): LONGINT` / `FREE(p: LONGINT)` | allocation C brute |
| `PEEK(p: LONGINT): LONGINT` / `POKE(p, v: LONGINT)` | lit/écrit 8 octets à l'adresse `p` |

Limites FFI : args entiers/pointeurs uniquement, résultat RAX uniquement, pas de struct par valeur, pas de callback C→Oberon. Voir [FFI.md](../FFI.md) pour la portabilité OS/CPU.

## Sous-processus (ext)

| Signature | Sémantique |
|---|---|
| `RUN(cmd: ARRAY OF CHAR): LONGINT` | lance via le shell, hérite des stdio, retourne le code de sortie |
| `CAPTURE(cmd; VAR out, err: ARRAY OF CHAR): LONGINT` | capture stdout/stderr (tronqués, 0X final) + code |
| `PIPE(cmd; in: ARRAY OF CHAR; VAR out, err: ARRAY OF CHAR): LONGINT` | idem + envoie `in` sur stdin du fils |

## Exemple

```oberon
MODULE SysDemo;
IMPORT Out, SYSTEM;
VAR a: ANY; p: POINTER TO ARRAY 8 OF CHAR; i: INTEGER;
BEGIN
  a := 65;
  i := SYSTEM.VAL(INTEGER, a);            (* ANY -> INTEGER *)
  Out.Int(i, 0); Out.Ln;                   (* 65 *)
  Out.Long(SYSTEM.BAND(255, 15), 0); Out.Ln;   (* 15 *)
  Out.Int(SYSTEM.ARGC(), 0); Out.Ln
END SysDemo.
```

Exemples complets : `bootstrap/examples/SysDemo.Mod`, `SysAdr.Mod` (ADR/GET/PUT/VAL),
`ProcRun.Mod` (RUN/CAPTURE/PIPE), `SqlDemo.Mod` (FFI sqlite3). Voir [FFI.md](../FFI.md).
