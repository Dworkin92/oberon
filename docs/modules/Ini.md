# Module `Ini` — lecteur de fichiers de propriétés / .ini

`lib/Ini.Mod` (pur Oberon, via `Files` + `Strings`). Format :

```ini
# commentaire (; aussi)
cle = valeur
[section]
sous-cle = autre valeur
```

Les clés d'une section sont préfixées : `section.sous-cle`. Espaces rognés des deux
côtés. Jusqu'à 512 entrées.

## Procédures exportées

| Signature | Sémantique |
|---|---|
| `Load(path: ARRAY OF CHAR): BOOLEAN` | charge le fichier (FALSE si introuvable) |
| `Count(): INTEGER` | nombre d'entrées chargées |
| `Get(key: ARRAY OF CHAR; VAR val: ARRAY OF CHAR): BOOLEAN` | valeur texte de `key` |
| `GetInt(key: ARRAY OF CHAR; VAR x: INTEGER): BOOLEAN` | via `Strings.StrToInt` |
| `GetBool(key: ARRAY OF CHAR; VAR b: BOOLEAN): BOOLEAN` | `1/true/yes/on` → TRUE, `0/false/no/off` → FALSE (insensible à la casse) |
| `Key(i: INTEGER; VAR dst: ARRAY OF CHAR): BOOLEAN` | itération des clés (0-based) |

## Notes / pièges

- `Strings.Pos` retourne un index **0-based** (-1 si absent) — la doc de Strings.md
  était fausse, corrigée le 16/12.
- `=` entre chaînes n'existe pas dans le dialecte → `Strings.Equal`.
- `Files.ReadByte` retourne -1 à EOF ; `Files.WriteByte` prend un INTEGER (pas `0AX`).
- Tableau local non initialisé : ne pas faire `s[Len(s)] := c` sans poser le 0X —
  utiliser un compteur explicite.

## Exemple

Voir `examples/IniDemo.Mod` (crée `tests/out/inidemo.props`, le relit, affiche
`name=Oberon`, `version=7`, `server.host=localhost`, `server.port=8080`, `debug=T`…).

## Voir aussi

- [Files.md](Files.md), [Strings.md](Strings.md), `oberon.props` côté VM (`docs/MEMOIRE.md`)
