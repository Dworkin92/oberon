MODULE StackProp;
IMPORT Out, SYSTEM;
(* 10/12: prints the value-stack capacity (cells) of the running VM — set by the
   OBERON_STACK env var, the per-app file StackProp.props key "stack", or oberon.props,
   default 65536. The stack still grows x2 on demand; this is the initial capacity. *)
BEGIN
  Out.Long(SYSTEM.STACKCAP(), 0); Out.Ln
END StackProp.
