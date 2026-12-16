# Module `Json` — JSON minimal en pur Oberon

`lib/Json.Mod` (parseur récursif descendant + sérialiseur). S'appuie sur `Lists` et `Strings`.

## Types et constantes

`Value* = POINTER TO VDesc` — champs publics : `kind`, `b: BOOLEAN`, `r: REAL`,
`s: Strings.StrRef`, `arr: Lists.List` (éléments `Value`), `keys`/`vals: Lists.List` (objet).
Constantes : `JNULL=0 JBOOL=1 JNUM=2 JSTR=3 JARR=4 JOBJ=5`.

## Procédures

| Signature | Sémantique |
|---|---|
| `Parse(text): Value` | parse un document JSON complet, **NIL si invalide** (état interne remis à zéro à chaque appel) |
| `Stringify(v, VAR dst)` | resérialise (échappement des `"` `\` CR LF tab, nombres en REAL) |
| `Kind(v): INTEGER` | -1 si NIL, sinon la constante J* |
| `Get(v, key): Value` | champ d'un objet (NIL si absent) |
| `Index(v, i): Value` | élément d'un tableau (NIL si hors bornes) |
| `Count(v): INTEGER` | taille d'un tableau/objet |

Chaînes JSON = `Strings.StrRef` (copies heap) : lire avec `v.s^` / `Out.String(v.s^)`.
Échappes gérés : `\" \ \/ \b \f \n \r \t \u00XX`. Nombres stockés en `REAL`.
Exemple : `bootstrap/examples/JsonDemo.Mod`.
