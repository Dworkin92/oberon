# Module `Net` — sockets TCP/UDP

Builtin (ext, ids 104–114, `src/net_glue.c`). Sockets BSD : Winsock sous Windows,
BSD natif sous Linux/macOS. Un socket est un simple `LONGINT` (0 = invalide).
Fonctionne dans les 3 strates (VM C, `VM.Mod`, natif transpilé).

## Procédures exportées

| Signature | Sémantique |
|---|---|
| `Net.TCPListen(port: INTEGER): LONGINT` | socket en écoute ; `port = 0` → port éphémère |
| `Net.TCPAccept(ls: LONGINT): LONGINT` | bloque jusqu'à une connexion, retourne le socket client |
| `Net.TCPConnect(host: ARRAY OF CHAR; port: INTEGER): LONGINT` | connexion client |
| `Net.UDPBind(port: INTEGER): LONGINT` | socket UDP lié |
| `Net.Send(s: LONGINT; VAR buf: ARRAY OF CHAR; len: INTEGER): LONGINT` | octets envoyés (-1 = erreur) |
| `Net.Recv(s: LONGINT; VAR buf: ARRAY OF CHAR; max: INTEGER): LONGINT` | octets reçus (0 = fermé, -1 = erreur/timeout) |
| `Net.SendTo(s; VAR buf; len; host: ARRAY OF CHAR; port: INTEGER): LONGINT` | UDP datagramme vers host:port |
| `Net.RecvFrom(s; VAR buf; max; VAR host: ARRAY OF CHAR; VAR port: INTEGER): LONGINT` | UDP, renseigne l'expéditeur |
| `Net.Close(s: LONGINT)` | ferme le socket |
| `Net.SetTimeout(s: LONGINT; ms: INTEGER): LONGINT` | timeout de `Recv` en ms (-1 = infini) |
| `Net.GetPort(s: LONGINT): LONGINT` | port local effectif (utile après `TCPListen(0)`) |

## Chausses-trappes

- `Send`/`Recv`/`SendTo` travaillent sur des `ARRAY OF CHAR` : **un octet par cellule** (comme `Files`).
- UDP est non fiable/non ordonné — préférer TCP pour des données critiques, ou ajouter XDR + ACK applicatif.
- Pour des données structurées portables entre machines hétérogènes, sérialiser en XDR (big-endian, alignement 4) avec [`Xdr.md`](Xdr.md).

## Exemple

```obern
MODULE UdpEcho;
IMPORT Net, Out;
VAR s, c: LONGINT; buf: ARRAY 256 OF CHAR; host: ARRAY 64 OF CHAR; port, n: INTEGER;
BEGIN
  s := Net.UDPBind(0); port := SYSTEM.VAL(INTEGER, Net.GetPort(s));
  Out.Int(port, 0); Out.Ln;                       (* port choisi *)
  n := SYSTEM.VAL(INTEGER, Net.RecvFrom(s, buf, 256, host, port));
  Net.SendTo(s, buf, n, host, port);               (* renvoie le datagramme *)
  Net.Close(s)
END UdpEcho.
```

Exemple complet (boucle de rappel 127.0.0.1 UDP + TCP, déterministe) :
`bootstrap/examples/NetDemo.Mod`. Voir [Xdr.md](Xdr.md) pour le codec.
