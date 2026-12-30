# Référence du langage Oberon-07 (dialecte implémenté)

Ce document décrit **exactement** le langage accepté par `obc` et exécuté par
`obvm` — un sous-ensemble d'Oberon-07 (rapport de Wirth) avec quelques
extensions marquées **(ext)**.

- Compilateur : `obc.exe fichier.Mod [-o fichier.obc]`
- VM : `obvm.exe fichier.obc`
- Les mots-clés sont en **majuscules** et sensibles à la casse (conforme au
  rapport Oberon). Les identificateurs sont sensibles à la casse.

**Note importante** : la syntaxe qui suit est exprimée en EBNF. En EBNF :

- `{ expression }` : indique 0 ou + `expression`.
- `[ expression ]` : signifie 0 ou 1 `expression`.
- une règle de production commence toujour par : `token =`
- une règle de production se termine toujours par un `.`

---

## 1. Structure d'un module

```ebnf
Module       = "MODULE" ident ";" [ ImportList ] DeclarationSequence
               [ "BEGIN" StatementSequence ] "END" ident "." .
ImportList   = "IMPORT" Import { "," Import } ";" .
Import       = [ ident ":=" ] ident .        (* alias := nomRéel *)
DeclarationSequence = { "CONST" { ConstDecl } | "TYPE" { TypeDecl }
                      | "VAR" { VarDecl } | ProcedureDecl } .
ConstDecl    = ident [ "*" ] "=" ConstExpression ";" .
TypeDecl     = ident [ "*" | "-" ] "=" Type ";" .
VarDecl      = ident { "," ident } [ "*" ] ":" Type ";" .
ProcedureDecl= "PROCEDURE" ident [ "*" ] [ FormalParameters ] [ ":" Type ] ";"
               ( "FORWARD" ";"                       (* déclaration différée, Oberon-07 *)
               | DeclarationSequence [ "BEGIN" StatementSequence ] "END" [ ident ] ";" ) .
FormalParameters = "(" [ FPSection { ";" FPSection } ] ")" .
FPSection    = [ "VAR" ] ident { "," ident } ":" Type .
```

**Open arrays (paramètres formels)** : dans une liste de paramètres, `ARRAY OF T`
déclare un *open array* (tableau ouvert) : l'argument peut être n'importe quel
`ARRAY ... OF T`, de n'importe quelle taille ; `LEN(a, 0)` retourne la taille réelle
passée. `VAR a: ARRAY OF T` passe par référence (écriture possible). Un littéral
chaîne est accepté comme `ARRAY OF CHAR` (paramètre valeur). Exemple :
`examples/OpenArr.Mod`, et `MathLib.SumArr*(a: ARRAY OF INTEGER)` appelé depuis
un autre module (`UseMath.Mod`).

**Open arrays nommés (ext, 02/12)** : `ARRAY OF T` est aussi accepté dans une
déclaration de type, pour servir de base à un pointeur : `TYPE A = ARRAY OF INTEGER;`
`TYPE P = POINTER TO A;` (ou directement `POINTER TO ARRAY OF T`). Interdit comme
variable (`VAR x: A`) ou champ de record — message d'erreur explicite.

**`NEW(p, n)` (ext, 02/12)** : pour `p: POINTER TO ARRAY OF T` (open array), `NEW(p, n)`
alloue un tableau de longueur `n` (INTEGER) choisie à l'exécution : `LEN(p^)` = n,
indexable `p^[i]`, `DISPOSE(p)` libère (la taille est lue dans l'en-tête objet).
Opcode `OP_NEW_DYN` = 96 (append-only). Test : `examples/NewN.Mod`.

- `*` après un identifiant = identifiant **exporté** (visible des modules qui importent).
- Le corps `BEGIN ... END M.` est exécuté au chargement du module (proc 0 du bytecode).
- **Procédures fonction (ext)** : `PROCEDURE F(x: INTEGER): INTEGER; ... RETURN expr END F;`
  (dans Oberon-07 strict, `RETURN` n'a pas d'expression).
- **`FORWARD`** (Oberon-07) : `PROCEDURE P(x: INTEGER); FORWARD;` réserve la signature ;
  la déclaration réelle (avec le corps) peut apparaître plus tard dans la même portée,
  y compris après des procédures qui l'appellent déjà (`examples/Fwd.Mod`).

## 2. Types

| Type | Description | Taille / représentation VM |
|---|---|---|
| `INTEGER` | entier signé 32 bits (wraparound) | cellule 64 bits, tronqué à 32 bits |
| `LONGINT` **(ext)** | entier signé 64 bits | cellule 64 bits |
| `BYTE` (Oberon-07) | entier 0..255, compatible `INTEGER` dans les deux sens ; contrôle de domaine à l'assignation/param/RETURN (trap si hors plage) | cellule 64 bits |
| `ANY` **(ext 09/12)** | cellule 64 bits acceptant **toute** valeur (INTEGER, LONGINT, REAL bits, string, pointeur, proc-val — les refs heap restent taguées) ; lecture typée par `SYSTEM.VAL(T, v)` ; `ANY = ANY` compare les cellules ; tracée par le GC comme un pointeur | cellule 64 bits |
| `REAL` | double précision IEEE | 8 octets |
| `BOOLEAN` | `TRUE` / `FALSE` | 0/1 |
| `CHAR` | point de code | entier |
| `SET` | ensemble de 0..31 | masque 32 bits |
| `ARRAY d1, d2, ... OF T` | tableau multidimensionnel (row-major) | objet heap avec en-tête |
| `RECORD (Base) champs END` | record avec extension optionnelle | objet heap, tag de type |
| `POINTER TO Record` | pointeur vers record (`NIL` = 0) | référence heap |
| `PROCEDURE (params) [: T]` **(ext)** | type procédural (variable de procédure) | cellule taguée `0x03` : [tag][gid module][index proc] |

Déclarations de types :

```ebnf
Type = "ARRAY" ConstExpr { "," ConstExpr } "OF" Type
     | "RECORD" [ "(" qualident ")" ] [ FieldList ] "END"
     | "POINTER" "TO" ident          (* référence avant possible *)
     | "PROCEDURE" [ Formals ] [ ":" Type ]   (* type procédural, ext *)
     | qualident .
FieldList = [ ident { "," ident } ":" Type { ";" ident { "," ident } ":" Type } ] .
```

Règles :
- `POINTER TO Node` avant la déclaration de `Node` est accepté (listes chaînées).
- **Variables record en ligne** : `VAR pt: Point;` est accepté (le record occupe `payload` cellules
  en ligne dans la frame / le segment global) ; accès champs `pt.x`, assignation `q := pt`,
  passage en **`VAR` record param** (`PROCEDURE P(VAR p: Point)` — l'argument effectif peut être
  une variable record, `p^`, ou un élément `a[i]` d'un `ARRAY OF Record`). Les **paramètres record
  valeur** sont refusés (utiliser `VAR`).
- **`ARRAY OF Record`** supporté : les éléments record sont stockés en ligne dans l'objet heap
  (taille = `total × payload`, index converti en cellules), `a[i].x`, `a[i] := a[j]`,
  `NEW`/`DISPOSE` sur `POINTER TO ARRAY n OF Record`.
- **Types procéduraux (ext)** : `TYPE Op = PROCEDURE (x, y: INTEGER): INTEGER;` puis
  `VAR f: Op;` — on assigne une procédure de **signature identique** (mêmes types de
  paramètres, mêmes marques `VAR`, même type de résultat) : `f := Add;` (ou `f := M.Add`),
  on copie (`g := f`), on compare à `NIL` (`f = NIL`, `f # NIL`), on appelle indirectement
  `f(3, 4)` (statement ou expression si la signature a un résultat), on passe une procédure
  comme argument là où le paramètre formel est de type procédural, et on peut `RETURN` une
  procédure. Appeler une variable `NIL` → erreur d'exécution « call of NIL procedure ».
  - **Closures (ext)** : une procédure **imbriquée** mise dans une variable capture son
    environnement : à `f := P` (P imbriquée), la chaîne des frames englobantes est copiée
    dans un objet heap (`CLOSURE_TAG`), et chaque appel reconstruit ces frames sur la pile
    puis les réécrit à la sortie (`RETURN`) — l'état capturé est donc persistant et partagé :
    `PROCEDURE MakeCounter(): Maker; VAR c: INTEGER; PROCEDURE Next(...): ...; BEGIN c := 0; RETURN Next END`
    donne un compteur fonctionnel. `OP_PROCVAL` a 3 opérandes (lmod, proc, steps) :
    `steps = 0xFFFFFFFF` → valeur simple taguée `0x03` (proc de niveau module) ;
    sinon snapshot de la chaîne de `steps` liens statiques.

### Assignabilité

- types identiques ; `NIL` → tout pointeur **et toute variable procédurale** ;
- littéral chaîne → `ARRAY OF CHAR` de taille suffisante ;
- `INTEGER` → `LONGINT` (promotion, **(ext)**) ;
- pointeur dérivé → pointeur de base (extension de record) ;
- type procédural : égalité **structurelle** de signature (paramètres et résultat), ou `NIL`.

## 3. Expressions

```ebnf
Expression   = SimpleExpr [ Relation SimpleExpr ] .
Relation     = "=" | "#" | "<" | "<=" | ">" | ">=" | "IN" | "IS" .
SimpleExpr   = [ "+" | "-" ] Term { ("+" | "-" | "OR") Term } .
Term         = Factor { ("*" | "/" | "DIV" | "MOD" | "&") Factor } .
Factor       = number | string | char | "TRUE" | "FALSE" | "NIL"
             | Designator [ "(" Type ")" ]      (* garde de type p(T) *)
             | "(" Expression ")" | "~" Factor
             | Call                              (* procédure fonction (ext) *)
             | "{" [ SetElement { "," SetElement } ] "}" .
SetElement   = SimpleExpr [ ".." SimpleExpr ] .  (* bornes dynamiques OK (ext) *)
Designator   = qualident { "." ident | "[" ExprList "]" | "^" | "(" Type ")" } .
ExprList     = Expression { "," Expression } .
```

Sémantique des opérateurs :

| Opérateur | Types | Sémantique |
|---|---|---|
| `+ - *` | INT/LONGINT/REAL | arithmétique ; `INTEGER`+`LONGINT` → `LONGINT` ; **mixte `INTEGER`/`REAL` → `REAL` (ext)** |
| `+ - *` | SET | union / différence / intersection |
| `/` | INT/REAL | division réelle ; **les opérandes `INTEGER` sont convertis en `REAL` (ext)**, donc `7/2 = 3.5` |
| `DIV MOD` | INT/LONGINT | **division euclidienne vers −∞** : `q = a DIV b`, `r = a MOD b`, `r` du signe de `b`, `a = q*b + r` |
| `& OR ~` | BOOLEAN | et / ou / non — **`&` et `OR` court-circuitent** (ext, 29/11) |
| `= #` | nombres, CHAR, BOOLEAN, SET, pointeurs | égalité |
| `< <= > >=` | INT, LONGINT, REAL, CHAR | comparaison |
| `IN` | `x IN s` : x entier/char, s SET | test d'appartenance (0..31) |
| `IS` | `p IS T` | test de type (T = record ou pointeur vers record) |
| `p(T)` | garde | avorte l'exécution si le test échoue |

### Littéraux

- entiers : `123`, hexadécimal `0FFH`, caractère hex `41X` ;
- **(ext)** un littéral entier hors plage 32 bits devient `LONGINT` ;
- réels : `3.14`, `1E3`, `2.5E-2` (point obligatoire avant `E`) ;
- chaînes : `"abc"` (`""` = guillemet littéral) ;
- **(ext)** caractères : `'a'` accepté en plus de `97X`.

## 4. Statements

```ebnf
StatementSequence = [ Statement { ";" Statement } ] .
Statement = [ Designator ( ":=" Expression | [ "(" [ ExprList ] ")" ] )  (* appel sans () si 0 param (ext) *)
           | "IF" Expression "THEN" StatementSequence { "ELSIF" Expression "THEN" StatementSequence }
             [ "ELSE" StatementSequence ] "END"
           | "CASE" Expression "OF" Case { "|" Case } [ "ELSE" StatementSequence ] "END"
           | "WHILE" Expression "DO" StatementSequence { "ELSIF" Expression "DO" StatementSequence } "END"
           | "REPEAT" StatementSequence "UNTIL" Expression
           | "FOR" ident ":=" Expression "TO" Expression [ "BY" ConstExpr ] "DO" StatementSequence "END"
           | "WITH" Guard { "," Guard } "DO" StatementSequence "END"   (* ext *)
           | "TRY" StatementSequence [ "CATCH" ident "DO" StatementSequence ]
             [ "FINALLY" StatementSequence ] "END"                    (* ext, 16/12 *)
           | "RAISE" [ Expression ]                                     (* ext, 16/12 *)
           | "RETURN" [ Expression ] ] .
Guard = ident ":" QualType .   (* la variable doit être POINTER TO Record ; le type de garde
                                  doit être le pointé ou une extension ; check runtime (CHECKTYPE) *)
Case = Label { "," Label } ":" StatementSequence .
Label = ConstExpr [ ".." ConstExpr ] | QualType   (* CASE de type si le sélecteur est POINTER TO RECORD *)
```

- `CASE` sur `INTEGER`/`CHAR` : étiquettes = constantes ou plages `a..b` (table de saut `OP_JUMPTABLE` si dense).
- `CASE` de type (Oberon-07, remplace `WITH` retiré du langage) : sélecteur `POINTER TO RECORD`,
  étiquettes = types (record ou pointeur). Runtime : `p IS Tj` dans l'ordre (chaîne d'extension),
  puis `CHECKTYPE` ; dans une branche, le sélecteur a **statiquement** le type de l'étiquette
  (narrowing) — ex. `CASE sh OF Circle: ... sh.r ... END`.
- `WHILE ... {ELSIF ...} END` (Oberon-07) : boucle gardée, forme de Dijkstra — à chaque itération,
  la première garde vraie est exécutée puis on reboucle ; sortie quand toutes les gardes sont fausses.
  Remplace `LOOP...EXIT` (Oberon-2, retiré d'Oberon-07).
- `FOR` : variable de contrôle `INTEGER`, `LONGINT` **(ext)** ou `CHAR` ; `BY` = constante non nulle
  (négative = boucle descendante). La borne `TO` est évaluée une fois.
- `RETURN expr` uniquement dans une procédure fonction.
- **`TRY … [CATCH e DO …] [FINALLY …] END` et `RAISE [expr]` (ext, 16/12)** — exceptions :
  - `RAISE expr` lève la valeur `expr` (une cellule : `INTEGER`, `LONGINT`, chaîne, pointeur, `ANY`…)
    et dépile les appels jusqu'au `CATCH` le plus proche ; `RAISE` seul dans un `CATCH` = re-raise.
  - `CATCH e DO … END` lie `e` (type `ANY`) à la valeur levée — lire le code avec
    `SYSTEM.VAL(INTEGER, e)`. Au moins une des deux clauses `CATCH`/`FINALLY` est requise.
  - `FINALLY … END` s'exécute **toujours** (chemin normal, exception rattrapée ou propagée).
  - Les **erreurs runtime** (index hors limites, déréf NIL, division par zéro, type guard…)
    lèvent automatiquement une exception avec un code de `lib/Exceptions.Mod` :
    `Index=1, Nil=2, DivZero=3, Case=4, IO=5, Assert=6, Type=7` (et `User=100`+ pour `RAISE`).
    Non rattrapée, une exception termine le programme comme l'ancienne erreur runtime
    (`runtime error: …` / `uncaught exception: …`, code de sortie 1). `HALT(n)` reste non interceptable.
  - Exemples : `examples/TryRaise.Mod`, `examples/TryCatch.Mod`. Implémenté dans les 3 strates
    (VM C, `VM.Mod`, natif C via `setjmp` par site `TRY`) ; opcodes `OP_TRY=97` (u32 catchPc, u32 finPc),
    `OP_POPH=98`, `OP_RAISE=99`, `OP_ENDFIN=100`.

## 5. Procédures prédéfinies

| Nom | Signature | Sémantique |
|---|---|---|
| `ABS(x)` | INT/LONGINT/REAL → idem | valeur absolue |
| `MIN(a, b)` / `MAX(a, b)` | INT/LONGINT/REAL (mêmes types) → idem | minimum / maximum (ext, 29/11) |
| `ODD(x)` | INT/LONGINT → BOOLEAN | `x` impair |
| `LEN(a [, d])` | ARRAY → INTEGER | longueur de la dimension `d` (0 par défaut) |
| `ORD(c)` | CHAR → INTEGER | code du caractère |
| `CAP(c)` | CHAR → CHAR | majuscule (`'a'..'z'` → `'A'..'Z'`, sinon inchangé) |
| `CHR(i)` | INTEGER → CHAR | caractère de code `i` |
| `ENTIER(x)` | REAL → INTEGER | troncature vers zéro |
| `FLOOR(x)` | REAL → INTEGER | **(ext)** partie entière vers −∞ |
| `PACK(VAR x: REAL; n: INTEGER)` | — | Oberon-07 §10.2 : `x := x * 2^n` (exact) |
| `UNPK(VAR x: REAL; VAR n: INTEGER)` | — | Oberon-07 §10.2 : `n :=` exposant, `x` normalisé dans [1,2) |
| `INC(x [, n])` / `DEC(x [, n])` | VAR INTEGER | `x := x ± n` (n = 1 par défaut) |
| `INCL(s, e)` / `EXCL(s, e)` | VAR SET, INTEGER | `s := s + {e}` / `s - {e}` |
| `COPY(x, y)` | char arrays | copie `x` dans `y` |
| `NEW(p)` | VAR POINTER TO Record **ou** POINTER TO `ARRAY n OF T` **(ext)** | alloue le record / le tableau (tas avec free-list) |
| `DISPOSE(p)` | VAR POINTER (record ou tableau) **(ext)** | libère l'objet (free-list, first-fit avec découpe) et fait `p := NIL` ; `DISPOSE` sur `NIL` est un no-op |
| `HALT(n)` | INTEGER | termine la VM avec code de sortie `n` |

## 6. Modules prédéfinis (builtins)
>Référence détaillée module par module (types, constantes, procédures, exemples) : **[docs/modules/](modules/README.md)**.

### `Out` — sortie standard
`Out.Int(x, w)`, `Out.Real(x, w)`, `Out.Char(c)`, `Out.String(s)`,
`Out.Long(x, w)` **(ext, LONGINT)**, `Out.Byte(b)` **(ext, octet brut)**,
`Out.Ln` (appel aussi accepté sans parenthèses).

### `In` — entrée standard
`In.Int(VAR x)`, `In.Real(VAR x)`, `In.Char(VAR c)`, `In.Line(VAR s: ARRAY OF CHAR)`,
`In.Byte(VAR b)` **(ext)** : octet brut, `b = -1` à la fin de l'entrée.

### `Files` — fichiers **(ext)**
```oberon
TYPE File = POINTER TO FileDesc; (* opaque *)
PROCEDURE Open(name: ARRAY OF CHAR): File;        (* lecture, NIL si absent *)
PROCEDURE Create(name: ARRAY OF CHAR): File;      (* écriture (tronque) *)
PROCEDURE Close(f: File);
PROCEDURE ReadByte(f: File): INTEGER;              (* 0..255, -1 à la fin *)
PROCEDURE WriteByte(f: File; b: INTEGER);
PROCEDURE Read(f: File; buf: ARRAY OF CHAR; len: INTEGER): INTEGER;  (* nb lus *)
PROCEDURE Write(f: File; buf: ARRAY OF CHAR; len: INTEGER);
PROCEDURE Eof(f: File): BOOLEAN;
PROCEDURE Length(f: File): LONGINT;
PROCEDURE Pos(f: File): LONGINT;
PROCEDURE Set(f: File; pos: LONGINT);
PROCEDURE Delete(name: ARRAY OF CHAR): BOOLEAN;
PROCEDURE Exists(name: ARRAY OF CHAR): BOOLEAN;
```
`buf` accepte aussi un littéral chaîne pour `Write`. Les tableaux de `CHAR`
stockent un caractère par cellule de 8 octets (les échanges avec les fichiers
sont faits octet par octet côté VM).

### `Net` — sockets TCP/UDP **(ext)**

Module builtin (ids 104–114, `src/net_glue.c`, sockets BSD : Winsock sous Windows,
BSD natif sous Linux/macOS). Un socket est un simple `LONGINT` (0 = invalide).

```oberon
PROCEDURE TCPListen(port: INTEGER): LONGINT;      (* 0 = port éphémère ; écoute *)
PROCEDURE TCPAccept(ls: LONGINT): LONGINT;         (* bloque jusqu'à connexion *)
PROCEDURE TCPConnect(host: ARRAY OF CHAR; port: INTEGER): LONGINT;
PROCEDURE UDPBind(port: INTEGER): LONGINT;
PROCEDURE Send(s: LONGINT; VAR buf: ARRAY OF CHAR; len: INTEGER): LONGINT;   (* octets envoyés, -1 erreur *)
PROCEDURE Recv(s: LONGINT; VAR buf: ARRAY OF CHAR; max: INTEGER): LONGINT;   (* 0 = fermé, -1 erreur *)
PROCEDURE SendTo(s: LONGINT; VAR buf: ARRAY OF CHAR; len: INTEGER; host: ARRAY OF CHAR; port: INTEGER): LONGINT;
PROCEDURE RecvFrom(s: LONGINT; VAR buf: ARRAY OF CHAR; max: INTEGER; VAR host: ARRAY OF CHAR; VAR port: INTEGER): LONGINT;
PROCEDURE Close(s: LONGINT);
PROCEDURE SetTimeout(s: LONGINT; ms: INTEGER): LONGINT;  (* timeout recv en ms, -1 = infini *)
PROCEDURE GetPort(s: LONGINT): LONGINT;            (* port local effectif (utile après port 0) *)
```

`Send`/`Recv`/`SendTo` travaillent sur des `ARRAY OF CHAR` (un octet par cellule,
comme `Files`). Pour des données structurées portables entre machines, utiliser
le codec XDR pur Oberon [`lib/Xdr.Mod`](../lib/Xdr.Mod) (`PutInt/GetInt`,
`PutLong/GetLong`, `PutReal/GetReal`, `PutBytes/GetBytes`, `PutString/GetString`,
big-endian + alignement 4 octets, RFC 4506). Voir `examples/NetDemo.Mod` (boucle
de rappel 127.0.0.1 en UDP et TCP, déterministe).

### `SYSTEM` — interface bas niveau avec l'OS **(ext)**

```oberon
PROCEDURE BAND(a, b: LONGINT): LONGINT;          (* ET bit à bit *)
PROCEDURE BOR(a, b: LONGINT): LONGINT;           (* OU bit à bit *)
PROCEDURE BXOR(a, b: LONGINT): LONGINT;          (* OU exclusif bit à bit *)
PROCEDURE BNOT(a: LONGINT): LONGINT;             (* complément à 1 *)
PROCEDURE LSH(x: LONGINT; n: LONGINT): LONGINT;  (* décalage gauche si n >= 0, droit logique si n < 0 *)
PROCEDURE ROT(x: LONGINT; n: LONGINT): LONGINT;  (* rotation gauche de n mod 64 (n < 0 -> droite) *)
PROCEDURE BIT(x: LONGINT; n: LONGINT): BOOLEAN;  (* bit n de x *)
PROCEDURE ARGC: INTEGER;                         (* nb d'arguments programme (après le .obc) *)
PROCEDURE ARGV(i: INTEGER; VAR s: ARRAY OF CHAR); (* copie l'argument i dans s *)
PROCEDURE TICKS: LONGINT;                        (* horloge en millisecondes *)
PROCEDURE TIME: LONGINT;                         (* temps Unix en secondes, UTC (16/12, ext) *)
PROCEDURE EXIT(code: INTEGER);                   (* termine avec ce code de retour *)
PROCEDURE ADR(VAR x: ANY): LONGINT;              (* adresse de x (rapport §9.6) *)
PROCEDURE GET(a: LONGINT; VAR x: ANY);           (* x := contenu mémoire à l'adresse a *)
PROCEDURE PUT(a: LONGINT; x: LONGINT);           (* écrit x à l'adresse a *)
PROCEDURE HEAPCAP(): LONGINT;                    (* capacité du tas de la VM, en cellules *)
PROCEDURE STACKCAP(): LONGINT;                  (* capacité de la pile des valeurs, en cellules (10/12 ; OBERON_STACK / props "stack", défaut 65536, croissance x2) *)
PROCEDURE GC(): LONGINT;                         (* force un GC mark-sweep précis ; retourne le tas utilisé (cellules) — GC auto à l'alloc, voir docs/GC.md *)
PROCEDURE RUN(cmd: ARRAY OF CHAR): LONGINT;      (* lance cmd via le shell, hérite des stdio, retourne le code de sortie *)
PROCEDURE CAPTURE(cmd: ARRAY OF CHAR; VAR out, err: ARRAY OF CHAR): LONGINT;
                                                 (* capture stdout→out, stderr→err (tronqués, 0X final), code de sortie *)
PROCEDURE PIPE(cmd: ARRAY OF CHAR; in: ARRAY OF CHAR; VAR out, err: ARRAY OF CHAR): LONGINT;
                                                 (* idem + envoie `in` sur l'entrée standard du fils *)
```

`RUN`/`CAPTURE`/`PIPE` (ext, 02/12 — builtins 101–103, glue C `proc_glue.c`) lancent des
**sous-processus** : exécutés via `cmd /c` (Windows) ou `sh -c` (POSIX), en synchrone, avec
redirection par fichiers temporaires (pas d'interblocage). `CAPTURE`/`PIPE` écrivent dans
les tableaux passés (tronqués à `LEN-1`, terminés par `0X`). Test : `examples/ProcRun.Mod`.
Sous VM.Mod, `in`/`out`/`err` sont tronqués à 8191 caractères (buffers internes).

`SYSTEM.VAL(T, x)` (rapport §9.6) est un **cast au niveau cellule**, traité par le
compilateur : aucun code n'est émis, la valeur de `x` est reinterpretée comme `T`
(ex. `SYSTEM.VAL(REAL, SYSTEM.REALBITS(1.5))`, `SYSTEM.VAL(LONGINT, x)`).
`ADR` retourne l'adresse interne taguée (pile / globale / tas) ; `GET`/`PUT`
y accèdent par cellule 64 bits. Ces procédures ouvrent la porte au FFI
(out-params C, voir `docs/FFI.md`) — à manipuler avec précaution.


`ARGC` et `TICKS` sont aussi appelables sans parenthèses (`SYSTEM.ARGC`).
Les arguments programme sont ceux passés à `obvm` après le fichier `.obc`
(ex. `obvm prog.obc alpha 42` → `ARGC = 2`, `ARGV(0, s)` donne `"alpha"`) ;
`ARGV` tronque à la capacité du tableau et termine par `0X`.
Conçu pour la VM auto-hébergée (`VM.Mod`, voir `docs/AUTOHEBERGEMENT.md`) :
décoder opcodes et adresses taggées, récupérer le `.obc` à exécuter, profiler.

#### FFI générique **(ext, builtin ids 80–89)** — DLL loadables + appel de fonctions C

```oberon
PROCEDURE CALLC(fn: LONGINT; n: INTEGER; a0, a1, ..., a7: LONGINT): LONGINT;
                              (* appelle le pointeur de fonction C fn avec n (0..8) args 64 bits ;
                                 retour dans RAX.  Args flottants/retour double NON supportés
                                 (XMM) : prevoir un wrapper C mince pour ces fonctions. *)
PROCEDURE CALLCA(fn: LONGINT; n: INTEGER; argsPtr: LONGINT): LONGINT;
                              (* idem mais n (0..32) args lus dans le tableau int64 pointé par
                                 argsPtr (ex. p := MALLOC(8*n); POKE(p+8*i, val)) — lève la
                                 limite des 8 arguments. Prototypes C internes F0..F32 :
                                 100 % portable (l'ABI est gérée par le compilateur C). *)
PROCEDURE LOADLIB(path: ARRAY OF CHAR): LONGINT;   (* LoadLibraryA / dlopen ; 0 si echec — portable Win/POSIX depuis 29/11 *)
PROCEDURE SYMBOL(lib: LONGINT; name: ARRAY OF CHAR): LONGINT;  (* GetProcAddress ; adresse ou 0 *)
PROCEDURE FREELIB(lib: LONGINT);
PROCEDURE CSTR(s: ARRAY OF CHAR): LONGINT;         (* copie C NUL (malloc) de la chaine Oberon *)
PROCEDURE STR(p: LONGINT; VAR buf: ARRAY OF CHAR); (* copie la chaine C pointée par p dans buf *)
PROCEDURE MALLOC(size: LONGINT): LONGINT;
PROCEDURE FREE(p: LONGINT);
PROCEDURE PEEK(p: LONGINT): LONGINT;               (* lit 8 octets a l'adresse p *)
PROCEDURE POKE(p, v: LONGINT);                      (* ecrit 8 octets *)
```
Implémenté en C dans `src/ffi_glue.c` (linké dans `obvm.exe` et les binaires natifs ;
les DLL sont chargées **à l'exécution**, aucun link statique). Exemple complet :
`lib/Sqlite.Mod` = binding **pur Oberon** de `sqlite3.dll` au-dessus de ce FFI
(`LOADLIB` → `SYMBOL` × 10 → `CALLC`/`CSTR`/`MALLOC`/`PEEK`), testé par
`examples/SqlDemo.Mod`. Voir aussi la sémantique des bodies de modules :
le corps (proc 0) de **chaque** module chargé tourne au démarrage, dépendances d'abord.

**Restrictions du FFI** :
- `CALLC` : max **8 arguments** ; `CALLCA` : max **32 arguments** (via tableau), tous
  entiers/pointeurs 64 bits (le compilateur C génère l'appel ABI correct pour la cible :
  registres puis pile, retour dans RAX — portable x64/ARM64/macOS). **Pas de flottants**
  (ils passent en XMM sur x64) : pour une fonction C avec args/retour `double`, écrire un
  wrapper C mince (ex. dans `ffi_glue.c`) ou passer par un pointeur de sortie
  (`MALLOC`/`POKE`/`PEEK` + `BITSREAL`) ; idem structs retournées par valeur.
- **Pas de callback C→Oberon** : la fonction C appelée ne doit pas rappeler dans la VM
  (pas de réentrance). Choisir des API sans callback (ex. boucle `prepare/step` de SQLite
  plutôt que `sqlite3_exec` avec callback).
- `LOADLIB` : Windows = ordre de recherche Windows (répertoire de l'exe, PATH, System32…) ;
  Linux/macOS = `dlopen` (`LD_LIBRARY_PATH`/`DYLD_LIBRARY_PATH`, noms `lib*.so`/`*.dylib`).
  Mettre la librairie à côté de l'exécutable (ou dans $OBERON_HOME/lib) ou donner un chemin absolu.
- Les chaînes Oberon (1 `CHAR` par cellule) passent par `CSTR` (copie C allouée, à libérer
  avec `FREE`) ; en retour `STR` tronque à `LEN(buf)-1` et termine par `0X`.
- Mémoire C (`MALLOC`/`FREE`) et tas de la VM sont distincts : ne jamais `DISPOSE` un
  pointeur C, ne jamais passer un ref heap à une fonction C sans `CSTR`.

## 7. Lexique

- **Commentaires** : `(* ... *)`, imbriqués.
- **Identificateurs** : lettre ou `_`, puis lettres/chiffres/`_` ; max 63 caractères significatifs.
- **Mots-clés** (majuscules, réservés) : `ARRAY BEGIN BY CASE CONST DIV DO ELSE ELSIF END
  FOR IF IMPORT IN IS MOD MODULE NIL OF OR POINTER PROCEDURE RECORD REPEAT RETURN THEN
  TO TYPE UNTIL VAR WHILE WITH` + **(ext 16/12)** `TRY CATCH FINALLY RAISE`.
- `HALT`, `TRUE`, `FALSE`, `ABS`... sont des **identificateurs prédéfinis**, pas des mots-clés.

## 8. Extensions au Oberon-07 strict (récapitulatif)

1. `LONGINT` (64 bits) + promotion `INTEGER` → `LONGINT` + littéraux larges auto-`LONGINT`.
2. Procédures fonction `PROCEDURE F(...): T` + `RETURN expr`.
3. Littéraux caractère `'a'` (en plus de `97X`).
4. Appel de procédure sans paramètres sans parenthèses : `Out.Ln`.
5. `FLOOR`, `Out.Long`, `Out.Byte`, `In.Byte`.
6. Module `Files`.
7. Constructeurs d'ensembles avec bornes dynamiques `{x..y}`.
8. `FOR` sur `LONGINT` et `CHAR`.
9. Module `SYSTEM` : opérateurs bit à bit 64 bits (`BAND/BOR/BXOR/BNOT/LSH/ROT/BIT`),
   arguments programme (`ARGC/ARGV`), horloge (`TICKS`), sortie (`EXIT`), et casts
   `L2I` (LONGINT→INTEGER), `REALBITS` (REAL→bits), `BITSREAL` (bits→REAL), `I2REAL`
   (INTEGER→REAL) — voir [`AUTOHEBERGEMENT.md`](AUTOHEBERGEMENT.md).
10. **Open arrays** en paramètres formels : `ARRAY OF T` accepte tout tableau de `T`,
    `LEN(a, 0)` = taille réelle ; littéraux chaîne acceptés pour `ARRAY OF CHAR`.
- Pointeurs vers tableaux **(ext)** : `VAR p: POINTER TO ARRAY 100 OF INTEGER` (ou `POINTER TO` un type tableau nommé) ; `NEW(p)` alloue, `p[i]` indexe (déréférencement implicite), `LEN(p, 0)` marche, et `p` est accepté comme argument (valeur ou `VAR`) là où un `ARRAY OF T` ouvert est attendu. `DISPOSE(p)` libère et met `p := NIL`.
11. **Types procéduraux / variables procédurales + closures (ext)** : `TYPE P = PROCEDURE (x: INTEGER): INTEGER; VAR f: P;` — `f := MaProc;`, `f(3)`, `f = NIL`, passage en argument, `RETURN MaProc`. Opcodes `OP_PROCVAL` (88, **3 opérandes u32** : lmod, proc, steps) / `OP_CALLP` (89) ; valeur simple = cellule taguée `0x03` [gid 8 bits][proc 32 bits], closure = objet heap `CLOSURE_TAG` (snapshot des frames capturées + réécriture au retour). C'est la base du **threaded code** de la VM en Oberon.
12. **Casts bit-à-bit (ext)** : `PROCV(x: LONGINT): PROCEDURE()` et `PROCC(p: PROCEDURE()): LONGINT` — identités sans code émis, utiles pour stocker des valeurs procédurales dans des `ARRAY OF LONGINT` (threaded code de `VM.Mod`).
13. **Module `Net` (sockets TCP/UDP, ext)** : voir section 6 ci-dessus ; codec XDR pur Oberon dans `lib/Xdr.Mod`. Fonctionne dans les 3 strates (VM C, `VM.Mod`, natif transpilé C) et sous Windows/Linux (Winsock vs BSD).
14. **Type `ANY` (ext 09/12)** : cellule 64 bits générique — accepte toute valeur à l'assignation/param, se lit typée via `SYSTEM.VAL(T, v)`, `ANY = ANY` compare les cellules, tracée par le GC comme un pointeur (TK_ANY=13). Base des conteneurs génériques `lib/Lists.Mod` (listes chaînées) et `lib/HashMap.Mod` (hash map clé/valeur, hash/eq fournis par l'utilisateur, `StrHash`/`StrEq` pour les chaînes).
15. **Exceptions `TRY/CATCH/FINALLY` + `RAISE` (ext 16/12)** : voir section 4. Les erreurs runtime
    lèvent des exceptions codées (`lib/Exceptions.Mod`) rattrapables ; `HALT(n)` reste non interceptable.

## 9. Limitations connues (v1)

- `DISPOSE` existe avec **free-list** (pas de GC) : un bloc libéré est réutilisé par le prochain `NEW`/`ALLOC_ARRAY` de taille compatible (first-fit avec découpe).
- `WITH p: T DO … END` **(ext)** : `p` (variable `POINTER TO Record`) a le type statique `POINTER TO T` dans le corps, avec vérification de type à l'exécution (`CHECKTYPE`, erreur « type guard failed »). Multi-gardes `WITH a: T, b: U DO … END` supportées.
- Paramètres record **valeur** refusés (utiliser `VAR`). `SYSTEM.VAL/ADR/GET/PUT` sont
  implémentés (voir `SYSTEM` ci-dessus) ; `SYSTEM.SIZE` n'est pas implémenté.
- `SET` limité à 32 éléments ; `CHAR` = point de code (32 bits).
- Conversion implicite `INTEGER` → `REAL` **(ext)** : dans `+ - * /`, les comparaisons, l'assignation, les arguments valeur et `RETURN` — un opérande `INTEGER` est converti (`I2F`) quand l'autre côté est `REAL`. `DIV`/`MOD` restent strictement entiers ; `LONGINT` ne se convertit pas en `REAL` implicitement.
- Le signe unaire n'est autorisé qu'en tête de `SimpleExpr` (donc `7 DIV (-2)`, pas `7 DIV -2`).
- `Out.Real` utilise le format `%g`.
- Les signaux (ex. `SIGINT`) sont gérés par l'hôte C (`obvm`), pas par le langage.
- `&` et `OR` **court-circuitent** (ext, 29/11) : dans `a & b`, `b` n'est évalué que si `a` est vrai ; dans `a OR b`, `b` n'est évalué que si `a` est faux.
- `INC(v)` / `INC(v, n)` : `v` = variable `INTEGER`, `n` = **expression quelconque** de type `INTEGER` (conforme au rapport Oberon-07 §10.2 : « x and n for expressions »). `LONGINT` non accepté (hors rapport).
- Open arrays uniquement en **paramètres formels** (`ARRAY OF T`) ; ailleurs, les tableaux ont une taille fixe exacte (`VAR a: ARRAY 256 OF CHAR`).
- Pas d'indexation partielle : `t[i]` sur un `ARRAY n, m OF T` exige les deux indices.
- Max 16 identificateurs par déclaration (`VAR a, b, ... : T`).
- `RETURN expr` exige un type strictement égal au type de résultat.
- Bornes de `FOR` : expressions dynamiques OK (évaluées une fois), mais `BY` doit être une constante non nulle.
- Types procéduraux : l'appel indirect `f(args)` n'est reconnu que sur un identificateur
  simple (pas sur `a[i](...)` ou `r.f(...)`). Les closures récursives avec état muté capturé
  voient l'état de la capture au début de l'appel externe (pas d'entrelacement de réécriture).
- Modules importés : pour `IMPORT M` depuis un fichier situé dans le répertoire `D`, on cherche dans l'ordre `D/M.obc`, `D/M.Mod`, puis `D/../lib/…`, puis `D/../../lib/…` (le `lib/` de la racine du projet). Si seul `M.Mod` est trouvé, il est compilé à la volée en `M.obc` à côté du source. Même recherche côté exécution (`obvm`, `ob2c`, `VM.Mod`). Voir `lib/` (`MathLib`, `Strings`, `Sqlite`, `Xdr`).

## 10. Exemple complet

```oberon
MODULE Demo;
IMPORT Out, Files;

TYPE
  NodePtr = POINTER TO Node;
  Node = RECORD value: INTEGER; next: NodePtr END;

VAR head: NodePtr; i: INTEGER;

PROCEDURE Push(v: INTEGER);
VAR n: NodePtr;
BEGIN
  NEW(n); n.value := v; n.next := head; head := n
END Push;

BEGIN
  FOR i := 1 TO 3 DO Push(i * 10) END;
  WHILE head # NIL DO
    Out.Int(head.value, 4);
    head := head.next
  END;
  Out.Ln
END Demo.
```

```sh
obc.exe Demo.Mod && obvm.exe Demo.obc     (* affiche:   30  20  10 *)
```
