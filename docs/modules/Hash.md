# Module `Hash` — FNV-1a 64 et SHA-1

`lib/Hash.Mod` (pur Oberon). Tout est calculé en `LONGINT` avec masque 32 bits
explicite (`BAND(..., 0FFFFFFFFH)`) — les opérations INTEGER 32 bits ne wrappent
pas de façon fiable, et `LSH` sur LONGINT conserve les bits de signe (masquer **avant**
de shifter).

## Procédures exportées

| Signature | Sémantique |
|---|---|
| `FNV1a64(s: ARRAY OF CHAR): LONGINT` | hash FNV-1a 64 bits de la chaîne 0X-terminée |
| `SHA1(s: ARRAY OF CHAR; VAR digest: ARRAY 20 OF CHAR)` | SHA-1 (FIPS 180-4), 20 octets |
| `SHA1Hex(s: ARRAY OF CHAR; VAR hex: ARRAY OF CHAR)` | SHA-1 en 40 caractères hex majuscules, 0X-terminé |

## Vecteurs de test vérifiés (vs `sha1sum` / référence Python)

- `FNV1a64("abc")` = `-1792535898324117685`, `FNV1a64("")` = `-3750763034362895579`
- `SHA1("abc")` = `A9993E364706816ABA3E25717850C26C9CD0D89D`
- `SHA1("")` = `DA39A3EE5E6B4B0D3255BFEF95601890AFD80709`
- `SHA1("The quick brown fox jumps over the lazy dog")` = `2FD4E1C67A2D28FCED849EE1BB76E7391B93EB12`

Voir `examples/HashDemo.Mod`.

## Pièges rencontrés (ne pas régresser)

- `RotL32` : masquer x à 32 bits **avant** `LSH(x, n-32)` (shift logique 64 bits sur
  négatif inclut les bits de signe).
- Extraction du digest : shift **droit** logique `LSH(h, 8*i-24)`, pas gauche.
- Conversion hex : `v DIV 16` peut valoir 10..15 → helper `HexDig`.
- `CHR` exige INTEGER (`SYSTEM.L2I` sur LONGINT), les indices de tableau doivent être INTEGER.

## Voir aussi

- [HashMap.md](HashMap.md) (table de hachage générique, hachage de chaînes possible via `FNV1a64`)
