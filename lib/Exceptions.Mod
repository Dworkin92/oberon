MODULE Exceptions;
(* Codes d'exceptions leves automatiquement par les erreurs runtime (miroir des EX_ de ob.h).
   RAISE expr accepte nimporte quelle valeur sur une cellule (code INTEGER, message, ref...). *)
CONST Other* = 0; Index* = 1; Nil* = 2; DivZero* = 3; Case* = 4; IO* = 5; Assert* = 6; Type* = 7; User* = 100;
END Exceptions.
