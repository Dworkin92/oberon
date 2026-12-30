# Module `Base64` — encodage Base64 (RFC 4648)

`lib/Base64.Mod` (pur Oberon). Les données sont des `ARRAY OF CHAR` dont chaque
caractère vaut un octet (0..255) — permet de passer des données binaires.

## Procédures exportées

| Signature | Sémantique |
|---|---|
| `EncLen(len: INTEGER): INTEGER` | taille encodée de `len` octets (`4*((len+2)/3)`) |
| `Encode(data: ARRAY OF CHAR; len: INTEGER; VAR out: ARRAY OF CHAR)` | encode `len` octets, `out` 0X-terminé, padding `=` |
| `Decode(src: ARRAY OF CHAR; VAR out: ARRAY OF CHAR): INTEGER` | décode ; retourne le nb d'octets, **-1 si entrée invalide** (`=` mal placé, caractère hors alphabet) |

## Notes

- **Pourquoi l'alphabet est une `VAR` et pas une `CONST` ?** Le dialecte n'accepte pas
  les constantes chaîne nommées : `CONST ALPHA = "ABC…";` est rejeté par le compilateur
  (« expected constant expression, got string »). On déclare donc une variable de
  module `VAR ALPHA: ARRAY 65 OF CHAR;` et on la remplit dans le corps du module
  (qui s'exécute au chargement) :
  ```oberon
  BEGIN COPY("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/", ALPHA)
  END Base64.
  ```
- Vérifié contre `base64` coreutils : `"Hello, Oberon!"` → `SGVsbG8sIE9iZXJvbiE=`,
  `"Hi"` → `SGk=`, `"A"` → `QQ==`, octets `00 FF 10` → `AP8Q`
  (voir `examples/Base64Demo.Mod`).

## Exemple

```oberon
IMPORT Base64, Out;
VAR enc: ARRAY 64 OF CHAR; dec: ARRAY 64 OF CHAR; n: INTEGER;
BEGIN
  Base64.Encode("Hello", 5, enc); Out.String(enc); Out.Ln;   (* SGVsbG8= *)
  n := Base64.Decode(enc, dec); Out.String(dec); Out.Ln
END.
```

## Voir aussi

- [Hash.md](Hash.md), [Xdr.md](Xdr.md) (autres encodages binaires)
