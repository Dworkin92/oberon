# Module `Xdr` — codec XDR (RFC 4506) pur Oberon

`lib/Xdr.Mod`. Sérialise des valeurs dans un `ARRAY OF CHAR` en **big-endian avec
alignement 4 octets**, portable entre machines/OS (utilisé avec [Net.md](Net.md)).

## Procédures exportées

| Signature | Sémantique |
|---|---|
| `Xdr.Pad(n: INTEGER): INTEGER` | `n` arrondi au multiple de 4 supérieur |
| `Xdr.PutInt(VAR buf: ARRAY OF CHAR; VAR pos: INTEGER; v: INTEGER)` | entier 32 bits BE |
| `Xdr.GetInt(VAR buf; VAR pos): INTEGER` | lit un entier 32 bits BE |
| `Xdr.PutLong(VAR buf; VAR pos; v: LONGINT)` / `Xdr.GetLong(...)` | entier 64 bits BE (2 mots) |
| `Xdr.PutReal(VAR buf; VAR pos; r: REAL)` / `Xdr.GetReal(...)` | REAL IEEE 754 BE |
| `Xdr.PutBytes(VAR buf; VAR pos; VAR b: ARRAY OF CHAR; n: INTEGER)` | `n` octets + padding à 4 |
| `Xdr.GetBytes(VAR buf; VAR pos; VAR b: ARRAY OF CHAR): INTEGER` | lit (longueur implicite côté protocole), retourne le nb d'octets lus |
| `Xdr.PutString(VAR buf; VAR pos; s: ARRAY OF CHAR)` | longueur (u32 BE) + octets + padding |
| `Xdr.GetString(VAR buf; VAR pos; VAR s: ARRAY OF CHAR): INTEGER` | lit une string XDR, retourne la longueur |
| `Xdr.StrLen(VAR s: ARRAY OF CHAR): INTEGER` | longueur sans 0X |

## Chausses-trappes

- `pos` avance de lui-même ; prévoir `buf` assez grand (`Xdr.Pad` pour les tailles).
- Pas de longueur pour `PutBytes` : le protocole applicatif doit la transmettre (ou utiliser `PutString`).

## Exemple

```oberon
VAR buf: ARRAY 64 OF CHAR; pos, n: INTEGER;
BEGIN
  pos := 0;
  Xdr.PutInt(buf, pos, 42);
  Xdr.PutString(buf, pos, "abc");
  (* envoi: *) n := Net.Send(s, buf, pos);
  (* réception: *) pos := 0;
  n := Xdr.GetInt(buf, pos);        (* 42 *)
  n := Xdr.GetString(buf, pos, s)   (* "abc" *)
END
```

Exemple complet : `bootstrap/examples/NetDemo.Mod`. Voir [Net.md](Net.md).
