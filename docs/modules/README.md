# Référence des modules

Un fichier par module. Convention :

- **Rôle** : à quoi sert le module.
- **Types / records exportés** : déclarations copiables.
- **Constantes exportées**.
- **Procédures exportées** : signature + sémantique + chausses-trappes éventuels.
- **Exemple** : extrait compilable inline ; lien vers l'exemple complet dans
  `bootstrap/examples/` quand il existe.
- **Voir aussi** : modules liés, docs (LANGAGE.md, FFI.md, GC.md…).

## Modules prédéfinis (builtins, toujours disponibles sans import de .obc)

| Module | Fichier | Rôle |
|---|---|---|
| `Out` | [Out.md](Out.md) | sortie standard (texte + octets) |
| `In` | [In.md](In.md) | entrée standard |
| `Files` | [Files.md](Files.md) | fichiers binaires/texte, octet par octet |
| `SYSTEM` | [SYSTEM.md](SYSTEM.md) | OS bas niveau : bits 64 bits, env, ADR/GET/PUT/VAL, FFI (CALLC/CALLCA, LOADLIB…), sous-processus, GC |
| `Net` | [Net.md](Net.md) | sockets TCP/UDP (Windows + Linux) |

## Bibliothèque `lib/` (import via le search path, .obc précompilés dans `build/lib`)

| Module | Fichier | Rôle |
|---|---|---|
| `Lists` | [Lists.md](Lists.md) | listes chaînées génériques (cellules `ANY`) |
| `HashMap` | [HashMap.md](HashMap.md) | table de hachage clé/valeur générique |
| `DLists` | [DLists.md](DLists.md) | listes doublement chaînées (ANY), parcours avant/arrière |
| `Stack` | [Stack.md](Stack.md) | pile LIFO (ANY) |
| `Queue` | [Queue.md](Queue.md) | file FIFO (ANY) |
| `Json` | [Json.md](Json.md) | parseur/sérialiseur JSON minimal (pur Oberon) |
| `BigSet` | [BigSet.md](BigSet.md) | ensembles d'entiers de taille quelconque (> 31) |
| `Strings` | [Strings.md](Strings.md) | chaînes : longueur, comparaison, concaténation, conversions |
| `MathLib` | [MathLib.md](MathLib.md) | arithmétique (exemple d'import/export) |
| `Xdr` | [Xdr.md](Xdr.md) | codec XDR (RFC 4506) pur Oberon pour `Net` |
| `Sqlite` | [Sqlite.md](Sqlite.md) | accès SQLite3 via FFI (`sqlite3.dll` / `libsqlite3`) |
| `Dates` | [Dates.md](Dates.md) | dates/heures : conversions Unix ↔ civil, format/parse `YYYY-MM-DD HH:MM:SS`, heure locale (16/12) |
| `Random` | [Random.md](Random.md) | PRNG splitmix64 seedable (16/12) |
| `Base64` | [Base64.md](Base64.md) | encodage/décodage Base64 RFC 4648 (16/12) |
| `Hash` | [Hash.md](Hash.md) | FNV-1a 64 + SHA-1 pur Oberon (16/12) |
| `Ini` | [Ini.md](Ini.md) | lecteur de fichiers .props/.ini avec sections (16/12) |

## Modules internes (auto-hébergement, dans `selfhost/`)

`OCS` (scanner), `OC` (compilateur) — voir [AUTOHEBERGEMENT.md](../AUTOHEBERGEMENT.md).
