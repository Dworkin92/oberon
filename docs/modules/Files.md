# Module `Files` — fichiers

Builtin (ext). Fichiers ouverts en **binaire** (pas de traduction CRLF/LF).
Un `File` est un pointeur opaque vers un descripteur tas.

## Types exportés

```oberon
TYPE File* = POINTER TO FileDesc;   (* opaque *)
```

## Procédures exportées

| Signature | Sémantique |
|---|---|
| `Files.Open(name: ARRAY OF CHAR): File` | ouvre en lecture ; `NIL` si absent |
| `Files.Create(name: ARRAY OF CHAR): File` | crée/tronque pour écriture ; `NIL` si échec |
| `Files.Close(f: File)` | ferme |
| `Files.ReadByte(f: File): INTEGER` | octet 0..255, **-1 à la fin** |
| `Files.WriteByte(f: File; b: INTEGER)` | écrit un octet |
| `Files.Read(f: File; VAR buf: ARRAY OF CHAR; len: INTEGER): INTEGER` | lit jusqu'à `len` octets, retourne le nb lu (0 = fin) |
| `Files.Write(f: File; VAR buf: ARRAY OF CHAR; len: INTEGER)` | écrit `len` octets |
| `Files.Eof(f: File): BOOLEAN` | fin atteinte |
| `Files.Length(f: File): LONGINT` | taille en octets |
| `Files.Pos(f: File): LONGINT` | position courante |
| `Files.Set(f: File; pos: LONGINT)` | positionne (seek) |
| `Files.Delete(name: ARRAY OF CHAR): BOOLEAN` | supprime le fichier |
| `Files.Exists(name: ARRAY OF CHAR): BOOLEAN` | test d'existence |

## Chausses-trappes

- `ARRAY OF CHAR` = **un caractère par cellule** (8 octets) : `Read`/`Write` travaillent cellule par cellule, pas octet par octet compressé.
- Toujours tester `NIL` après `Open`/`Create`.
- Le GC trace le descripteur (objet tas tagué) : un `File` non rooté n'est pas fermé automatiquement — fermer explicitement.

## Exemple

```oberon
MODULE Copy1;
IMPORT Files, In, Out;
VAR f, g: Files.File; c: INTEGER;
BEGIN
  f := Files.Open("in.txt"); g := Files.Create("out.txt");
  IF (f = NIL) OR (g = NIL) THEN Out.String("open failed"); Out.Ln; HALT(1) END;
  c := Files.ReadByte(f);
  WHILE c >= 0 DO Files.WriteByte(g, c); c := Files.ReadByte(f) END;
  Files.Close(f); Files.Close(g)
END Copy1.
```

Exemple complet : `bootstrap/examples/FilesDemo.Mod`, `bootstrap/examples/Bytes.Mod`.
