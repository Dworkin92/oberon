MODULE HeapProp;
IMPORT Out, SYSTEM;
(* prints the heap capacity (cells) of the running VM — set by oberon.prop key
   "heap", per-app file HeapProp.props, or the OBERON_HEAP env var (highest priority) *)
BEGIN
  Out.Long(SYSTEM.HEAPCAP(), 0); Out.Ln
END HeapProp.
