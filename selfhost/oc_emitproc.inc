PROCEDURE EmitProc(g, pidx, n: INTEGER);
VAR pc, here, op, i, ld, off: INTEGER; a, b, cc, cnt, base, def, t: LONGINT;
BEGIN
  (* pre-pass: collect jump targets *)
  i := 0; WHILE i < n DO cIsT[i] := 0; INC(i) END;
  pc := 0;
  WHILE pc < n DO
    op := ORD(cBuf[pc]); INC(pc);
    IF (op = OP_JMP) OR (op = OP_JZ) OR (op = OP_JNZ) THEN
      a := Rd32(pc); IF a < n THEN cIsT[SYSTEM.L2I(a)] := 1 END
    ELSIF op = OP_JUMPTABLE THEN
      cnt := Rd32(pc); base := Rd32(pc); def := Rd32(pc);
      IF def < n THEN cIsT[SYSTEM.L2I(def)] := 1 END;
      i := 0; WHILE i < cnt DO t := Rd32(pc); IF t < n THEN cIsT[SYSTEM.L2I(t)] := 1 END; INC(i) END
    ELSE
      pc := pc + OpLen(op)
    END
  END;
  (* header *)
  Files.Write(cOut, "static void f", 13); CI(g); Files.WriteByte(cOut, ORD('_')); CI(pidx); CS("(VM *vm) {");
  CS("  Frame *fr = &vm->frames[vm->fp - 1];");
  CS("  VMMod *cur = vm->mods[fr->mod];");
  CS("  (void)fr; (void)cur;");
  (* body *)
  pc := 0;
  WHILE pc < n DO
    here := pc;
    IF cIsT[here] # 0 THEN Files.Write(cOut, "L", 1); CI(here); CS(": ;") END;
    op := ORD(cBuf[pc]); INC(pc);
    CASE op OF
      OP_NOP: CS("  ;")
    | OP_CONST_I:
        a := Rd32(pc);
        Files.Write(cOut, "  push(vm, (Cell)(int32_t)", 26); CI(SYSTEM.L2I(a)); CS("));")
    | OP_CONST_R, OP_CONST_L:
        a := Rd64(pc);
        Files.Write(cOut, "  push(vm, (Cell)(int64_t)UINT64_C(0x", 38); CH(a); CS("));")
    | OP_CONST_S:
        a := Rd32(pc);
        Files.Write(cOut, "  push(vm, cur->strRefs[", 23); CI(a); CS("]);")
    | OP_LOAD_LOCAL, OP_STORE_LOCAL, OP_ADDR_LOCAL:
        a := Rd32(pc);
        ld := SYSTEM.L2I(a DIV 65536); off := SYSTEM.L2I(a MOD 65536);
        Files.Write(cOut, "  { int ld = ", 13); CI(ld); Files.Write(cOut, ", off = ", 8); CI(off);
        CS("; int fi = vm->fp - 1;");
        CS("    while (ld-- > 0) { fi = vm->frames[fi].slink; if (fi < 0) vmRuntimeError(vm, ""bad static link""); }");
        CS("    int slot = vm->frames[fi].base + off;");
        IF op = OP_LOAD_LOCAL THEN CS("    push(vm, vm->stack[slot]); }")
        ELSIF op = OP_STORE_LOCAL THEN CS("    vm->stack[slot] = pop(vm); }")
        ELSE CS("    push(vm, MK_STACK_ADDR(slot)); }") END
    | OP_LOAD_GLOBAL, OP_STORE_GLOBAL, OP_ADDR_GLOBAL:
        b := ORD(cBuf[pc]); INC(pc);
        a := Rd32(pc);
        Files.Write(cOut, "  { int g = cur->map[", 20); CI(b); CS("];");
        IF op = OP_LOAD_GLOBAL THEN
          Files.Write(cOut, "    push(vm, vm->mods[g]->globals[", 33); CI(a); CS("]); }")
        ELSIF op = OP_STORE_GLOBAL THEN
          Files.Write(cOut, "    vm->mods[g]->globals[", 24); CI(a); CS("] = pop(vm); }")
        ELSE
          Files.Write(cOut, "    push(vm, MK_GLOBAL_ADDR(g, ", 28); CI(a); CS(")); } /* absolute gid */")
        END
    | OP_LOAD_AT:   CS("  { Cell a = pop(vm); push(vm, memRead(vm, a)); }")
    | OP_STORE_AT:  CS("  { Cell v = pop(vm); Cell a = pop(vm); memWrite(vm, a, v); }")
    | OP_TO_ADDR:   CS("  { Cell r = pop(vm); push(vm, MK_HEAP_ADDR(r)); }")
    | OP_IADD: CS("  { Cell b = pop(vm), a = pop(vm); push(vm, (Cell)(int32_t)((int32_t)a + (int32_t)b)); }")
    | OP_ISUB: CS("  { Cell b = pop(vm), a = pop(vm); push(vm, (Cell)(int32_t)((int32_t)a - (int32_t)b)); }")
    | OP_IMUL: CS("  { Cell b = pop(vm), a = pop(vm); push(vm, (Cell)(int32_t)((int32_t)a * (int32_t)b)); }")
    | OP_IDIV:
        CS("  { Cell b = pop(vm), a = pop(vm); if (b == 0) vmRuntimeError(vm, ""division by zero""); Cell q, r; idivmod(a, b, &q, &r); push(vm, q); }")
    | OP_IMOD:
        CS("  { Cell b = pop(vm), a = pop(vm); if (b == 0) vmRuntimeError(vm, ""division by zero""); Cell q, r; idivmod(a, b, &q, &r); push(vm, r); }")
    | OP_INEG: CS("  { Cell a = pop(vm); push(vm, (Cell)(int32_t)(-(int32_t)a)); }")
    | OP_IABS: CS("  { Cell a = pop(vm); int32_t v = (int32_t)a; push(vm, v < 0 ? (Cell)(-v) : a); }")
    | OP_IODD: CS("  { Cell a = pop(vm); push(vm, ((int32_t)a) & 1); }")
    | OP_FADD: CS("  { Cell b = pop(vm), a = pop(vm); push(vm, cellFromDouble(cellToDouble(a) + cellToDouble(b))); }")
    | OP_FSUB: CS("  { Cell b = pop(vm), a = pop(vm); push(vm, cellFromDouble(cellToDouble(a) - cellToDouble(b))); }")
    | OP_FMUL: CS("  { Cell b = pop(vm), a = pop(vm); push(vm, cellFromDouble(cellToDouble(a) * cellToDouble(b))); }")
    | OP_FDIV: CS("  { Cell b = pop(vm), a = pop(vm); push(vm, cellFromDouble(cellToDouble(a) / cellToDouble(b))); }")
    | OP_FNEG: CS("  { Cell a = pop(vm); push(vm, cellFromDouble(-cellToDouble(a))); }")
    | OP_FABS: CS("  { Cell a = pop(vm); double d = cellToDouble(a); push(vm, cellFromDouble(d < 0 ? -d : d)); }")
    | OP_FFLOOR: CS("  { Cell a = pop(vm); double d = cellToDouble(a); push(vm, (Cell)(int32_t)(int64_t)floor(d)); }")
    | OP_I2F:  CS("  { Cell a = pop(vm); push(vm, cellFromDouble((double)(int32_t)a)); }")
    | OP_F2I:  CS("  { Cell a = pop(vm); double d = cellToDouble(a); push(vm, (Cell)(int32_t)(int64_t)d); }")
    | OP_ILT: CS("  { Cell b = pop(vm), a = pop(vm); push(vm, (int32_t)a < (int32_t)b); }")
    | OP_ILE: CS("  { Cell b = pop(vm), a = pop(vm); push(vm, (int32_t)a <= (int32_t)b); }")
    | OP_IGT: CS("  { Cell b = pop(vm), a = pop(vm); push(vm, (int32_t)a > (int32_t)b); }")
    | OP_IGE: CS("  { Cell b = pop(vm), a = pop(vm); push(vm, (int32_t)a >= (int32_t)b); }")
    | OP_IEQ: CS("  { Cell b = pop(vm), a = pop(vm); push(vm, a == b); }")
    | OP_INE: CS("  { Cell b = pop(vm), a = pop(vm); push(vm, a != b); }")
    | OP_FLT: CS("  { Cell b = pop(vm), a = pop(vm); push(vm, cellToDouble(a) < cellToDouble(b)); }")
    | OP_FLE: CS("  { Cell b = pop(vm), a = pop(vm); push(vm, cellToDouble(a) <= cellToDouble(b)); }")
    | OP_FGT: CS("  { Cell b = pop(vm), a = pop(vm); push(vm, cellToDouble(a) > cellToDouble(b)); }")
    | OP_FGE: CS("  { Cell b = pop(vm), a = pop(vm); push(vm, cellToDouble(a) >= cellToDouble(b)); }")
    | OP_FEQ: CS("  { Cell b = pop(vm), a = pop(vm); push(vm, cellToDouble(a) == cellToDouble(b)); }")
    | OP_FNE: CS("  { Cell b = pop(vm), a = pop(vm); push(vm, cellToDouble(a) != cellToDouble(b)); }")
    | OP_EQ:  CS("  { Cell b = pop(vm), a = pop(vm); push(vm, a == b); }")
    | OP_NE:  CS("  { Cell b = pop(vm), a = pop(vm); push(vm, a != b); }")
    | OP_AND: CS("  { Cell b = pop(vm), a = pop(vm); push(vm, a && b); }")
    | OP_OR:  CS("  { Cell b = pop(vm), a = pop(vm); push(vm, a || b); }")
    | OP_NOT: CS("  { Cell a = pop(vm); push(vm, !a); }")
    | OP_SET_UNION:  CS("  { Cell b = pop(vm), a = pop(vm); push(vm, (a | b) & 0xFFFFFFFFLL); }")
    | OP_SET_DIFF:   CS("  { Cell b = pop(vm), a = pop(vm); push(vm, (a & ~b) & 0xFFFFFFFFLL); }")
    | OP_SET_INTER:  CS("  { Cell b = pop(vm), a = pop(vm); push(vm, (a & b) & 0xFFFFFFFFLL); }")
    | OP_SET_MEMBER:
        CS("  { Cell s = pop(vm), x = pop(vm); if (x < 0 || x > 31) vmRuntimeError(vm, ""set element out of range""); push(vm, (s >> x) & 1); }")
    | OP_SHL: CS("  { Cell b = pop(vm), a = pop(vm); push(vm, (Cell)(int32_t)((uint32_t)(int32_t)a << (b & 31))); }")
    | OP_SHR: CS("  { Cell b = pop(vm), a = pop(vm); push(vm, (Cell)(int32_t)((uint32_t)(int32_t)a >> (b & 31))); }")
    | OP_JMP:
        a := Rd32(pc); Files.Write(cOut, "  goto L", 9); CI(a); CS(";")
    | OP_JZ:
        a := Rd32(pc); Files.Write(cOut, "  if (pop(vm) == 0) goto L", 26); CI(a); CS(";")
    | OP_JNZ:
        a := Rd32(pc); Files.Write(cOut, "  if (pop(vm) != 0) goto L", 26); CI(a); CS(";")
    | OP_CALL:
        a := Rd32(pc); b := Rd32(pc); cc := Rd32(pc);
        Files.Write(cOut, "  { int lmod = ", 14); CI(a);
        Files.Write(cOut, ", procIdx = ", 11); CI(b);
        Files.Write(cOut, ", steps = ", 9); CI(cc); CS(";");
        CS("    if (lmod == 255) {");
        CS("      int nparams = builtinNparams(procIdx);");
        CS("      int base = vm->sp - nparams;");
        CS("      callBuiltin(vm, procIdx, base, nparams);");
        CS("      vm->sp = base + (builtinHasResult(procIdx) ? 1 : 0);");
        CS("    } else {");
        Files.Write(cOut, "      int g = cur->map[", 19); CI(a); CS("];");
        CS("      VMMod *callee = vm->mods[g];");
        CS("      LProc *cp = &callee->lm->procs[procIdx];");
        CS("      int base = vm->sp - cp->nparams;");
        CS("      int fi = vm->fp - 1;");
        CS("      int st = steps;");
        CS("      while (st-- > 0) { fi = vm->frames[fi].slink; if (fi < 0) break; }");
        CS("      if (vm->fp >= vm->frameCap) {");
        CS("        vm->frameCap *= 2;");
        CS("        vm->frames = realloc(vm->frames, vm->frameCap * sizeof(Frame));");
        CS("        fr = &vm->frames[vm->fp - 1];");
        CS("      }");
        CS("      Frame *nf = &vm->frames[vm->fp++];");
        CS("      nf->mod = g; nf->proc = procIdx; nf->pc = 0; nf->base = base; nf->slink = fi;");
        CS("      nf->extra = 0; nf->cref = 0;");
        CS("      vm->sp = base + cp->nlocals;");
        CS("      procTab[g][procIdx](vm);");
        CS("      fr = &vm->frames[vm->fp - 1];");
        CS("      cur = vm->mods[fr->mod];");
        CS("      if (!vm->running) return;");
        CS("    }");
        CS("  }")
    | OP_RET:
        CS("  rtLeaveFrame(vm);");
        CS("  return;")
    | OP_NEW:
        b := ORD(cBuf[pc]); INC(pc); a := Rd32(pc);
        Files.Write(cOut, "  push(vm, rtNew(vm, ", 21); CI(b); Files.Write(cOut, ", ", 2); CI(a); CS("));")
    | OP_DISPOSE:
        b := ORD(cBuf[pc]); INC(pc); a := Rd32(pc);
        Files.Write(cOut, "  rtDispose(vm, pop(vm), ", 24); CI(b); Files.Write(cOut, ", ", 2); CI(a); CS(");")
    | OP_PROCVAL:
        a := Rd32(pc); b := Rd32(pc); cc := Rd32(pc);
        Files.Write(cOut, "  push(vm, rtProcVal(vm, ", 23); CI(a); Files.Write(cOut, ", ", 2); CI(b); Files.Write(cOut, ", ", 2); CI(cc); CS("));")
    | OP_CALLP:
        CS("  { rtCallP(vm, pop(vm));");
        CS("    Frame *tf = &vm->frames[vm->fp - 1];");
        CS("    procTab[tf->mod][tf->proc](vm);");
        CS("    fr = &vm->frames[vm->fp - 1];");
        CS("    cur = vm->mods[fr->mod];");
        CS("    if (!vm->running) return;");
        CS("  }")
    | OP_ALLOC_ARRAY:
        b := ORD(cBuf[pc]); INC(pc); a := Rd32(pc);
        Files.Write(cOut, "  { VMMod *tm = vm->mods[cur->map[", 33); CI(b); CS("]];");
        Files.Write(cOut, "    Type *t = tm->lm->types[", 27); CI(a); CS("];");
        CS("    if (t->kind != TK_ARRAY) vmRuntimeError(vm, ""ALLOC_ARRAY on non-array"");");
        CS("    push(vm, allocArrayObj(vm, t)); }")
    | OP_ELEM_ADDR:
        CS("  { Cell acc = pop(vm); Cell ref = pop(vm);");
        CS("    if (ref == 0) vmRuntimeError(vm, ""nil pointer dereference"");");
        CS("    Cell tag = vm->heap[ref];");
        CS("    if (tag >= 0) vmRuntimeError(vm, ""indexing non-array"");");
        CS("    int ndim = (int)-tag; Cell total = vm->heap[ref + ndim + 1];");
        CS("    if (acc < 0 || acc >= total) vmRuntimeError(vm, ""index out of range"");");
        CS("    push(vm, MK_HEAP_ADDR(ref + ndim + 2 + acc)); }")
    | OP_LEN:
        a := Rd32(pc);
        Files.Write(cOut, "  { uint32_t d = ", 16); CI(a); CS("; Cell ref = pop(vm);");
        CS("    if (ref == 0) vmRuntimeError(vm, ""LEN of nil"");");
        CS("    Cell tag = vm->heap[ref];");
        CS("    if (tag >= 0) vmRuntimeError(vm, ""LEN of non-array"");");
        CS("    int ndim = (int)-tag;");
        CS("    if ((int)d < 0 || (int)d >= ndim) vmRuntimeError(vm, ""bad LEN dimension"");");
        CS("    push(vm, vm->heap[ref + 1 + d]); }")
    | OP_ISTYPE, OP_CHECKTYPE:
        b := ORD(cBuf[pc]); INC(pc); a := Rd32(pc);
        Files.Write(cOut, "  { VMMod *tm = vm->mods[cur->map[", 33); CI(b); CS("]];");
        Files.Write(cOut, "    int tag = tm->rtTag[", 22); CI(a); CS("];");
        CS("    Cell ref = pop(vm); int ok = 0;");
        CS("    if (ref != 0) { int t = (int)vm->heap[ref];");
        CS("      while (t > 0) { if (t == tag) { ok = 1; break; } t = vmTagBase[t]; } }");
        IF op = OP_CHECKTYPE THEN
          CS("    if (!ok) vmRuntimeError(vm, ""type guard failed""); push(vm, ref); }")
        ELSE
          CS("    push(vm, ok); }")
        END
    | OP_COPY:
        a := Rd32(pc);
        CS("  { Cell src = pop(vm); Cell dst = pop(vm);");
        Files.Write(cOut, "    for (uint32_t i = 0; i < ", 29); CI(a); CS("; i++) memWrite(vm, dst + (Cell)i, memRead(vm, src + (Cell)i)); }")
    | OP_COPY_STR:
        CS("  { Cell dstRef = pop(vm); Cell srcRef = pop(vm);");
        CS("    if (srcRef == 0 || dstRef == 0) vmRuntimeError(vm, ""COPY with nil array"");");
        CS("    int snd = (int)-vm->heap[srcRef]; int dnd = (int)-vm->heap[dstRef];");
        CS("    int stot = (int)vm->heap[srcRef + snd + 1]; int dtot = (int)vm->heap[dstRef + dnd + 1];");
        CS("    int nn = stot < dtot ? stot : dtot;");
        CS("    int shdr = snd + 2, dhdr = dnd + 2;");
        CS("    for (int i = 0; i < nn; i++) vm->heap[dstRef + dhdr + i] = vm->heap[srcRef + shdr + i]; }")
    | OP_AADD: CS("  { Cell b = pop(vm), a = pop(vm); push(vm, a + b); }")
    | OP_LADD: CS("  { Cell b = pop(vm), a = pop(vm); push(vm, a + b); }")
    | OP_LSUB: CS("  { Cell b = pop(vm), a = pop(vm); push(vm, a - b); }")
    | OP_LMUL: CS("  { Cell b = pop(vm), a = pop(vm); push(vm, a * b); }")
    | OP_LDIV:
        CS("  { Cell b = pop(vm), a = pop(vm); if (b == 0) vmRuntimeError(vm, ""division by zero""); Cell q, r; idivmod(a, b, &q, &r); push(vm, q); }")
    | OP_LMOD:
        CS("  { Cell b = pop(vm), a = pop(vm); if (b == 0) vmRuntimeError(vm, ""division by zero""); Cell q, r; idivmod(a, b, &q, &r); push(vm, r); }")
    | OP_LNEG: CS("  { Cell a = pop(vm); push(vm, -a); }")
    | OP_LABS: CS("  { Cell a = pop(vm); push(vm, a < 0 ? -a : a); }")
    | OP_LODD: CS("  { Cell a = pop(vm); push(vm, (int64_t)a & 1); }")
    | OP_LLT: CS("  { Cell b = pop(vm), a = pop(vm); push(vm, (int64_t)a < (int64_t)b); }")
    | OP_LLE: CS("  { Cell b = pop(vm), a = pop(vm); push(vm, (int64_t)a <= (int64_t)b); }")
    | OP_LGT: CS("  { Cell b = pop(vm), a = pop(vm); push(vm, (int64_t)a > (int64_t)b); }")
    | OP_LGE: CS("  { Cell b = pop(vm), a = pop(vm); push(vm, (int64_t)a >= (int64_t)b); }")
    | OP_LEQ: CS("  { Cell b = pop(vm), a = pop(vm); push(vm, a == b); }")
    | OP_LNE: CS("  { Cell b = pop(vm), a = pop(vm); push(vm, a != b); }")
    | OP_L2I: CS("  { Cell a = pop(vm); push(vm, (Cell)(int32_t)(int64_t)a); }")
    | OP_JUMPTABLE:
        cnt := Rd32(pc); base := Rd32(pc); def := Rd32(pc);
        Files.Write(cOut, "  { Cell sv = pop(vm); int32_t idx = (int32_t)sv - ", 46); CI(SYSTEM.L2I(base)); CS(";");
        CS("    switch (idx) {");
        i := 0;
        WHILE i < cnt DO
          t := Rd32(pc);
          Files.Write(cOut, "      case ", 12); CI(i); Files.Write(cOut, ": goto L", 9); CI(t); CS(";");
          INC(i)
        END;
        Files.Write(cOut, "      default: goto L", 18); CI(def); CS("; } }")
    | OP_DUP:   CS("  push(vm, peek(vm));")
    | OP_DROP:  CS("  pop(vm);")
    | OP_SWAP:  CS("  { Cell b = pop(vm), a = pop(vm); push(vm, b); push(vm, a); }")
    ELSE
      Err("OC(C): unsupported opcode")
    END
  END;
  CS("}")
END EmitProc;

PROCEDURE EmitModuleBodies(g: INTEGER);
VAR f: Files.File; magic: ARRAY 4 OF CHAR; ni, np, i, j, m, npar, codelen, k: INTEGER;
BEGIN
  f := Files.Open(cMods[g].path);
  IF f = NIL THEN ErrN("cannot open", cMods[g].path) END;
  Files.Read(f, magic, 4);
  RU32(f); (* version *)
  dummyR := RStr(f); (* name *)
  ni := SYSTEM.L2I(RU32(f)); i := 0;
  WHILE i < ni DO dummyR := RStr(f); INC(i) END;
  np := SkipGlobalsTypes(f);
  i := 0;
  WHILE i < np DO
    dummyR := RStr(f); R8(f); R8(f); (* name, exported, isBody *)
    npar := SYSTEM.L2I(RU32(f)); j := 0;
    WHILE j < npar DO dummyR := RStr(f); RU32(f); R8(f); INC(j) END;
    RU32(f); R8(f); RU32(f); (* nlocals, hasResult, result *)
    codelen := SYSTEM.L2I(RU32(f));
    IF codelen > CODEBUF THEN Err("proc code too large for C backend buffer") END;
    j := 0;
    WHILE j < codelen DO
      k := 4096; IF codelen - j < 4096 THEN k := codelen - j END;
      Files.Read(f, scratch, k);
      m := 0; WHILE m < k DO cBuf[j + m] := scratch[m]; INC(m) END;
      j := j + k
    END;
    EmitProc(g, i, codelen);
    INC(i)
  END;
  Files.Close(f)
END EmitModuleBodies;

PROCEDURE EmitC(mainObc, outC: ARRAY OF CHAR);
VAR g, p: INTEGER;
BEGIN
  nCMod := 0;
  NEW(cBuf); NEW(cIsT);
  WalkC(modName); (* inDir already set from the source file *)
  cOut := Files.Create(outC);
  IF cOut = NIL THEN ErrN("OC(C): cannot write", outC) END;
  Files.Write(cOut, "/* generated by OC (Oberon-written compiler) from ", 47);
  Files.Write(cOut, mainObc, StrLenA(mainObc));
  CS(" — do not edit. */");
  CS("   bytecode unrolled to straight-line C; runtime in rt.c.");
  IF cEmbed THEN
    CS("   --embed: the main module .obc is embedded below; the exe is standalone");
    CS("   (imports still resolve via OBERON_PATH / OBERON_HOME/lib at runtime).")
  END;
  CS("   build (from bootstrap/): gcc -O2 -Isrc <out.c> src/rt.c src/ob.c src/model.c src/module.c src/ffi_glue.c -lm");
  IF cEmbed THEN CS("   run:   ./a.out [args...]   (no .obc needed)")
  ELSE CS("   run:   ./a.out <file.obc> [args...]") END;
  CS("#include ""rt.h""");
  CS("#ifdef _WIN32");
  CS("#include <fcntl.h>");
  CS("#include <io.h>");
  CS("#endif");
  CS("typedef void (*ProcFn)(VM *);");
  IF cEmbed THEN EmitEmbed(mainObc) END;
  (* forward declarations *)
  g := 0;
  WHILE g < nCMod DO
    p := 0;
    WHILE p < cMods[g].nprocs DO
      Files.Write(cOut, "static void f", 13); CI(g); Files.WriteByte(cOut, ORD('_')); CI(p); CS("(VM *vm);");
      INC(p)
    END;
    INC(g)
  END;
  (* per-module proc tables *)
  g := 0;
  WHILE g < nCMod DO
    Files.Write(cOut, "static ProcFn tab", 17); CI(g); Files.Write(cOut, "[] = { ", 7);
    p := 0;
    WHILE p < cMods[g].nprocs DO
      IF p > 0 THEN Files.Write(cOut, ", ", 2) END;
      Files.Write(cOut, "f", 1); CI(g); Files.WriteByte(cOut, ORD('_')); CI(p);
      INC(p)
    END;
    CS(" };");
    INC(g)
  END;
  Files.Write(cOut, "static ProcFn *procTab[] = { ", 29);
  g := 0;
  WHILE g < nCMod DO
    IF g > 0 THEN Files.Write(cOut, ", ", 2) END;
    Files.Write(cOut, "tab", 3); CI(g);
    INC(g)
  END;
  CS(" };");
  (* function bodies *)
  g := 0;
  WHILE g < nCMod DO EmitModuleBodies(g); INC(g) END;
  (* main *)
  CS("int main(int argc, char **argv) {");
  IF cEmbed THEN
    CS("  (void)argc;");
    CS("#ifdef _WIN32");
    CS("  _setmode(_fileno(stdout), _O_BINARY);");
    CS("  _setmode(_fileno(stdin), _O_BINARY);");
    CS("#endif");
    CS("  initBasicTypes();");
    CS("  if (setjmp(obJmp)) return 1;");
    CS("  VM *vm = vmLoadMem(obc_embed, sizeof obc_embed, \".\");");
    CS("  vmSetArgs(argc - 1, argv + 1);");
  ELSE
    CS("  if (argc < 2) { fprintf(stderr, ""usage: %s <file.obc> [args...]\n"", argv[0]); return 2; }");
    CS("#ifdef _WIN32");
    CS("  _setmode(_fileno(stdout), _O_BINARY);");
    CS("  _setmode(_fileno(stdin), _O_BINARY);");
    CS("#endif");
    CS("  initBasicTypes();");
    CS("  if (setjmp(obJmp)) return 1;");
    CS("  VM *vm = vmLoad(argv[1]);");
    CS("  vmSetArgs(argc - 2, argv + 2);");
  END;
  CS("  rtEnterBody(vm);");
  CS("  while (vm->running && vm->fp > 0) {");
  CS("    Frame *fr = &vm->frames[vm->fp - 1];");
  CS("    procTab[fr->mod][fr->proc](vm);");
  CS("  }");
  CS("  fflush(stdout);");
  CS("  return vm->haltCode;");
  CS("}");
  Files.Close(cOut)
END EmitC;

