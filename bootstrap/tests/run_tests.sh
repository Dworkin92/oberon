#!/bin/bash
# Test suite: compile and run each example, compare with expected output.
# usage: tests/run_tests.sh   (from the project root)
cd "$(dirname "$0")/.." || exit 1
ROOT=$(pwd)
PROOT=$(cd .. && pwd)
BIN=$PROOT/build/bin
case "$(uname -s)" in MINGW*|MSYS*|CYGWIN*) EXE=.exe;; *) EXE=;; esac
# Windows-style root for env vars read by the NATIVE exes (MSYS does not translate
# arbitrary env vars: "/c/..." in OBERON_PATH is not understood by fopen on Windows)
WINROOT=$(echo "$PROOT" | sed 's|^/\([a-zA-Z]\)/|\U\1:/|')
# OBERON_PATH separator: ";" on Windows, ":" on POSIX
case "$(uname -s)" in MINGW*|MSYS*|CYGWIN*) SEP=";";; *) SEP=":";; esac
OPATH="$WINROOT/bootstrap/examples${SEP}$WINROOT/selfhost${SEP}$WINROOT/lib"
export OBERON_HOME="$WINROOT/build"   # exercise the OBERON_HOME/lib search path
# liboberon.dll lives in build/lib: put it on PATH so every native exe finds it at runtime
export PATH="$PROOT/build/lib:$PATH"
# Linux: the .so is found via LD_LIBRARY_PATH for exes built outside build/bin (tests/out);
# build/bin exes use rpath $ORIGIN/../lib. Ignored on Windows.
export LD_LIBRARY_PATH="$PROOT/build/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
mkdir -p tests/expected tests/out
rm -f ../lib/*.obc   # force recompilation of library modules from lib/*.Mod
# generated C is compiled against the shared runtime library:
#   -Ibuild/include (headers)  -Lbuild/lib -loberon (liboberon.dll, FFI glue included)
INC="-I$PROOT/build/include"
RTLIB="-L$PROOT/build/lib -loberon"
CC=gcc
if [ -x "/c/Local/Tools/mingw64-16.2.0/bin/gcc.exe" ]; then CC="/c/Local/Tools/mingw64-16.2.0/bin/gcc.exe"; fi
pass=0; fail=0

# build the Oberon-written VM once (selfhost/VM.Mod -> ../selfhost/VM.obc)
if [ ! -f ../selfhost/VM.obc ] || [ ../selfhost/VM.Mod -nt ../selfhost/VM.obc ]; then
  $BIN/obc$EXE ../selfhost/VM.Mod > /dev/null 2>&1 || echo "WARN: cannot compile ../selfhost/VM.Mod (VM phases skipped)"
fi
HAVE_VM=$([ -f ../selfhost/VM.obc ] && echo 1 || echo 0)
# build the Oberon-written compiler (selfhost/OC.Mod, needs OCS.Mod) -> ../selfhost/OC.obc
if [ ! -f ../selfhost/OCS.obc ] || [ ../selfhost/OCS.Mod -nt ../selfhost/OCS.obc ]; then
  $BIN/obc$EXE ../selfhost/OCS.Mod > /dev/null 2>&1 || echo "WARN: cannot compile ../selfhost/OCS.Mod"
fi
if [ ! -f ../selfhost/OC.obc ] || [ ../selfhost/OC.Mod -nt ../selfhost/OC.obc ] || [ ../selfhost/OCS.obc -nt ../selfhost/OC.obc ]; then
  $BIN/obc$EXE ../selfhost/OC.Mod > /dev/null 2>&1 || echo "WARN: cannot compile ../selfhost/OC.Mod (OC phase skipped)"
fi
HAVE_OC=$([ -f ../selfhost/OC.obc ] && echo 1 || echo 0)
# and its native version: ob2c + gcc (étape 5) -> tests/out/vm_native$EXE
HAVE_VMN=0
if [ "$HAVE_VM" = 1 ]; then
  if $BIN/ob2c$EXE ../selfhost/VM.obc -o tests/out/VM.gen.c 2>/dev/null \
     && $CC -O2 -std=gnu11 -w $INC -o tests/out/vm_native$EXE tests/out/VM.gen.c $RTLIB -lm 2>/dev/null; then
    HAVE_VMN=1
  else
    echo "WARN: native VM.Mod build failed (VMN phase skipped)"
  fi
fi

# OC phase: the Oberon-written compiler (OC.Mod on obvm) must emit a byte-identical .obc
run_octest() {
  local name=$1
  if [ "$HAVE_OC" != 1 ]; then return; fi
  if ! $BIN/obvm$EXE ../selfhost/OC.obc "examples/$name.Mod" -o "tests/out/$name.oc.obc" 2> "tests/out/$name.oc.log"; then
    echo "FAIL-OC $name (oc compile)"; head -3 "tests/out/$name.oc.log"; fail=$((fail+1)); return
  fi
  if cmp -s "examples/$name.obc" "tests/out/$name.oc.obc"; then
    echo "PASS-OC $name"; pass=$((pass+1))
  else
    echo "FAIL-OC $name (.obc differs from stage-0)"; cmp -l "examples/$name.obc" "tests/out/$name.oc.obc" | head -3; fail=$((fail+1))
  fi
}

# OC C-backend phase: OC.Mod emits C (-c), gcc compiles it natively, run, diff vs reference
run_occtest() {
  local name=$1; local input=$2; shift 2
  if [ "$HAVE_OC" != 1 ]; then return; fi
  if ! $BIN/obvm$EXE ../selfhost/OC.obc "examples/$name.Mod" -c -o "tests/out/$name.occ.c" 2> "tests/out/$name.occ.log"; then
    echo "FAIL-OCC $name (OC -c)"; head -3 "tests/out/$name.occ.log"; fail=$((fail+1)); return
  fi
  if ! $CC -O2 -std=gnu11 -w $INC -o "tests/out/$name.occ$EXE" "tests/out/$name.occ.c" $RTLIB -lm 2> "tests/out/$name.occ.gcc.log"; then
    echo "FAIL-OCC $name (gcc)"; head -5 "tests/out/$name.occ.gcc.log"; fail=$((fail+1)); return
  fi
  if [ -n "$input" ]; then
    printf '%b' "$input" | OBERON_PATH="$OPATH" "tests/out/$name.occ$EXE" "examples/$name.obc" "$@" > "tests/out/$name.occ.txt" 2>&1
  else
    OBERON_PATH="$OPATH" "tests/out/$name.occ$EXE" "examples/$name.obc" "$@" > "tests/out/$name.occ.txt" 2>&1
  fi
  sed -i 's/\r$//' "tests/out/$name.occ.txt"
  if diff -q "tests/expected/$name.txt" "tests/out/$name.occ.txt" > /dev/null; then
    echo "PASS-OCC $name"; pass=$((pass+1))
  else
    echo "FAIL-OCC $name (output differs)"; diff "tests/expected/$name.txt" "tests/out/$name.occ.txt" | head -10
    fail=$((fail+1))
  fi
}

run_test() {
  local name=$1; local input=$2; shift 2   # extra args = program args (SYSTEM.ARGV)
  rm -f "examples/$name.obc"
  if ! $BIN/obc$EXE "examples/$name.Mod" > "tests/out/$name.compile.log" 2>&1; then
    echo "FAIL $name (compile)"; cat "tests/out/$name.compile.log"; fail=$((fail+1)); return
  fi
  if [ -n "$input" ]; then
    printf '%b' "$input" | $BIN/obvm$EXE "examples/$name.obc" "$@" > "tests/out/$name.txt" 2>&1
  else
    $BIN/obvm$EXE "examples/$name.obc" "$@" > "tests/out/$name.txt" 2>&1
  fi
  local rc=$?
  # normalize CRLF
  sed -i 's/\r$//' "tests/out/$name.txt"
  if [ ! -f "tests/expected/$name.txt" ]; then
    cp "tests/out/$name.txt" "tests/expected/$name.txt"
    echo "NEW  $name (expected output recorded)"
    pass=$((pass+1)); return
  fi
  if diff -q "tests/expected/$name.txt" "tests/out/$name.txt" > /dev/null; then
    echo "PASS $name"
    pass=$((pass+1))
  else
    echo "FAIL $name (output differs)"; diff "tests/expected/$name.txt" "tests/out/$name.txt" | head -10
    fail=$((fail+1))
  fi
}

# C-backend phase: transpile the .obc to C (ob2c), compile with gcc, run, diff vs the same reference
run_ctest() {
  local name=$1; local input=$2; shift 2
  if ! $BIN/ob2c$EXE "examples/$name.obc" -o "tests/out/$name.gen.c" 2> "tests/out/$name.ob2c.log"; then
    echo "FAIL-C $name (ob2c)"; cat "tests/out/$name.ob2c.log"; fail=$((fail+1)); return
  fi
  if ! $CC -O2 -std=gnu11 -w $INC -o "tests/out/$name.native$EXE" "tests/out/$name.gen.c" $RTLIB -lm 2> "tests/out/$name.gcc.log"; then
    echo "FAIL-C $name (gcc)"; head -5 "tests/out/$name.gcc.log"; fail=$((fail+1)); return
  fi
  if [ -n "$input" ]; then
    printf '%b' "$input" | "tests/out/$name.native$EXE" "examples/$name.obc" "$@" > "tests/out/$name.native.txt" 2>&1
  else
    "tests/out/$name.native$EXE" "examples/$name.obc" "$@" > "tests/out/$name.native.txt" 2>&1
  fi
  sed -i 's/\r$//' "tests/out/$name.native.txt"
  if diff -q "tests/expected/$name.txt" "tests/out/$name.native.txt" > /dev/null; then
    echo "PASS-C $name"
    pass=$((pass+1))
  else
    echo "FAIL-C $name (output differs)"; diff "tests/expected/$name.txt" "tests/out/$name.native.txt" | head -10
    fail=$((fail+1))
  fi
}

# VM-in-Oberon phase: run the example through selfhost/VM.Mod executed by obvm
run_vmtest() {
  local name=$1; local input=$2; shift 2
  if [ "$HAVE_VM" != 1 ]; then return; fi
  if [ -n "$input" ]; then
    printf '%b' "$input" | $BIN/obvm$EXE ../selfhost/VM.obc "examples/$name.obc" "$@" > "tests/out/$name.vm.txt" 2>&1
  else
    $BIN/obvm$EXE ../selfhost/VM.obc "examples/$name.obc" "$@" > "tests/out/$name.vm.txt" 2>&1
  fi
  sed -i 's/\r$//' "tests/out/$name.vm.txt"
  if diff -q "tests/expected/$name.txt" "tests/out/$name.vm.txt" > /dev/null; then
    echo "PASS-VM $name"
    pass=$((pass+1))
  else
    echo "FAIL-VM $name (output differs)"; diff "tests/expected/$name.txt" "tests/out/$name.vm.txt" | head -10
    fail=$((fail+1))
  fi
}

# embed phase: ob2c --embed embarque le .obc principal dans le C généré ;
# l'exe natif tourne SANS le fichier .obc (imports via OBERON_PATH/OBERON_HOME/lib)
run_embedtest() {
  local name=$1; local input=$2; shift 2
  if ! $BIN/ob2c$EXE "examples/$name.obc" --embed -o "tests/out/$name.emb.c" 2> "tests/out/$name.emb.ob2c.log"; then
    echo "FAIL-EMBED $name (ob2c --embed)"; cat "tests/out/$name.emb.ob2c.log"; fail=$((fail+1)); return
  fi
  if ! $CC -O2 -std=gnu11 -w $INC -o "tests/out/$name.emb$EXE" "tests/out/$name.emb.c" $RTLIB -lm 2> "tests/out/$name.emb.gcc.log"; then
    echo "FAIL-EMBED $name (gcc)"; head -5 "tests/out/$name.emb.gcc.log"; fail=$((fail+1)); return
  fi
  # run from ROOT (relative file paths of the examples work as in the other phases) ;
  # the .obc is NOT passed: main module is embedded, imports resolve via OBERON_PATH + OBERON_HOME/lib
  # (Windows-style paths in OBERON_PATH: the native exe does not understand /c/...)
  if [ -n "$input" ]; then
    printf '%b' "$input" | OBERON_PATH="$OPATH" "tests/out/$name.emb$EXE" "$@" > "tests/out/$name.emb.txt" 2>&1
  else
    OBERON_PATH="$OPATH" "tests/out/$name.emb$EXE" "$@" > "tests/out/$name.emb.txt" 2>&1
  fi
  sed -i 's/\r$//' "tests/out/$name.emb.txt"
  if diff -q "tests/expected/$name.txt" "tests/out/$name.emb.txt" > /dev/null; then
    echo "PASS-EMBED $name"
    pass=$((pass+1))
  else
    echo "FAIL-EMBED $name (output differs)"; diff "tests/expected/$name.txt" "tests/out/$name.emb.txt" | head -10
    fail=$((fail+1))
  fi
}

# native VM.Mod phase (étape 5): VM.Mod transpilé en C par ob2c, compilé par gcc
run_vmntest() {
  local name=$1; local input=$2; shift 2
  if [ "$HAVE_VMN" != 1 ]; then return; fi
  if [ -n "$input" ]; then
    printf '%b' "$input" | "tests/out/vm_native$EXE" ../selfhost/VM.obc "examples/$name.obc" "$@" > "tests/out/$name.vmn.txt" 2>&1
  else
    "tests/out/vm_native$EXE" ../selfhost/VM.obc "examples/$name.obc" "$@" > "tests/out/$name.vmn.txt" 2>&1
  fi
  sed -i 's/\r$//' "tests/out/$name.vmn.txt"
  if diff -q "tests/expected/$name.txt" "tests/out/$name.vmn.txt" > /dev/null; then
    echo "PASS-VMN $name"
    pass=$((pass+1))
  else
    echo "FAIL-VMN $name (output differs)"; diff "tests/expected/$name.txt" "tests/out/$name.vmn.txt" | head -10
    fail=$((fail+1))
  fi
}

# OC.exe phase: the native embedded Oberon compiler (build/bin/OC) must emit the same .obc as stage-0
HAVE_OCN=$([ -f "$BIN/OC$EXE" ] && echo 1 || echo 0)
run_ocntest() {
  local name=$1
  if [ "$HAVE_OCN" != 1 ]; then return; fi
  if ! "$BIN/OC$EXE" "examples/$name.Mod" -o "tests/out/$name.ocn.obc" 2> "tests/out/$name.ocn.log"; then
    echo "FAIL-OCN $name (OC.exe compile)"; head -3 "tests/out/$name.ocn.log"; fail=$((fail+1)); return
  fi
  if cmp -s "examples/$name.obc" "tests/out/$name.ocn.obc"; then
    echo "PASS-OCN $name"; pass=$((pass+1))
  else
    echo "FAIL-OCN $name (.obc differs from stage-0)"; fail=$((fail+1))
  fi
}

# VM.exe phase: run the example on the native embedded Oberon VM (build/bin/VM)
HAVE_VME=$([ -f "$BIN/VM$EXE" ] && echo 1 || echo 0)
run_vmetest() {
  local name=$1; local input=$2; shift 2
  if [ "$HAVE_VME" != 1 ]; then return; fi
  if [ -n "$input" ]; then
    printf '%b' "$input" | "$BIN/VM$EXE" "examples/$name.obc" "$@" > "tests/out/$name.vme.txt" 2>&1
  else
    "$BIN/VM$EXE" "examples/$name.obc" "$@" > "tests/out/$name.vme.txt" 2>&1
  fi
  sed -i 's/\r$//' "tests/out/$name.vme.txt"
  if diff -q "tests/expected/$name.txt" "tests/out/$name.vme.txt" > /dev/null; then
    echo "PASS-VME $name"; pass=$((pass+1))
  else
    echo "FAIL-VME $name (output differs)"; diff "tests/expected/$name.txt" "tests/out/$name.vme.txt" | head -10
    fail=$((fail+1))
  fi
}

# optional filter: TESTS="Hello Queens" ./tests/run_tests.sh  (main loop only)
TESTS_LIST=${TESTS:-"Hello Factorial Arrays Records Sets Control CaseLabels OpenArr UseMath StringsDemo Nested Primes Sem Queens Longint FilesDemo DynArr RealConv WithDemo ProcVar Closure RecVar WhileElsif TypeCase CapDemo SqlDemo Fwd BytePack MinMax SysAdr NewN HeapGrow ProcRun NetDemo ListDemo MapDemo SetDemo DeepRec RealT XModC XAlC XConst XFnW XInc SDemo2 SDemo3 DListDemo StackDemo QueueDemo JsonDemo TryRaise TryCatch DateDemo RandomDemo Base64Demo HashDemo IniDemo"}
for m in $TESTS_LIST; do
  run_test "$m" ""
  run_ctest "$m" ""
  run_embedtest "$m" ""
  run_occtest "$m" ""
  run_vmtest "$m" ""
  run_vmntest "$m" ""
  run_ocntest "$m"
  run_vmetest "$m" ""
done
run_test Echo '7\n2.5\nOberon\n';        run_ctest Echo '7\n2.5\nOberon\n';   run_embedtest Echo '7\n2.5\nOberon\n'; run_occtest Echo '7\n2.5\nOberon\n'; run_vmtest Echo '7\n2.5\nOberon\n';   run_vmntest Echo '7\n2.5\nOberon\n'; run_ocntest Echo; run_vmetest Echo '7\n2.5\nOberon\n'
run_test Bytes 'AB\000\377';             run_ctest Bytes 'AB\000\377';      run_embedtest Bytes 'AB\000\377';    run_occtest Bytes 'AB\000\377';    run_vmtest Bytes 'AB\000\377';      run_vmntest Bytes 'AB\000\377'; run_ocntest Bytes; run_vmetest Bytes 'AB\000\377'
run_test SysDemo '' alpha 42;            run_ctest SysDemo '' alpha 42;     run_embedtest SysDemo '' alpha 42;   run_occtest SysDemo '' alpha 42;   run_vmtest SysDemo '' alpha 42;     run_vmntest SysDemo '' alpha 42; run_ocntest SysDemo; run_vmetest SysDemo '' alpha 42
# LexDump : test du scanner Oberon selfhost/OCS.Mod (dump des tokens de Hello.Mod)
run_test LexDump '' examples/Hello.Mod; run_ctest LexDump '' examples/Hello.Mod; run_embedtest LexDump '' examples/Hello.Mod; run_occtest LexDump '' examples/Hello.Mod; run_vmtest LexDump '' examples/Hello.Mod; run_vmntest LexDump '' examples/Hello.Mod; run_ocntest LexDump; run_vmetest LexDump '' examples/Hello.Mod
# SqlDemo passe par lib/Sqlite.Mod : binding PUR Oberon au-dessus du FFI SYSTEM
# (LOADLIB "sqlite3.dll" -> C:\Local\Tools\sqlite3\sqlite3.dll en repli, SYMBOL, CALLC).

# OC phase: OC.Mod (compilateur écrit en Oberon) doit émettre un .obc identique au stage-0
for m in examples/*.Mod; do
  n=$(basename "$m" .Mod)
  # recompile stage-0 first: examples/$n.obc may be stale (older .obc format version)
  $BIN/obc$EXE "examples/$n.Mod" > /dev/null 2>&1 && run_octest "$n" && run_ocntest "$n"
done

# GC phase (06/12): C stratum only — precise mark-sweep (SYSTEM.GC, auto at alloc).
# VM.Mod guest GC is phase 2, so GcStress is NOT in TESTS_LIST.
run_gctest() {
  local name=$1
  if ! $BIN/obc$EXE "examples/$name.Mod" 2> "tests/out/$name.gc.log"; then
    echo "FAIL-GC $name (compile)"; head -3 "tests/out/$name.gc.log"; fail=$((fail+1)); return
  fi
  $BIN/obvm$EXE "examples/$name.obc" > "tests/out/$name.gc.txt" 2>&1
  sed -i 's/\r$//' "tests/out/$name.gc.txt"
  if diff -q "tests/expected/$name.txt" "tests/out/$name.gc.txt" > /dev/null; then
    echo "PASS-GC $name"; pass=$((pass+1))
  else
    echo "FAIL-GC $name (output differs)"; diff "tests/expected/$name.txt" "tests/out/$name.gc.txt" | head -5; fail=$((fail+1))
  fi
}
run_gctest GcStress

# GC phase 2 (06/12): guest GC inside VM.Mod (conservative mark-sweep, VmGC) —
# bounded heap + rooted object survives. Expected output is GcStress.vm.txt
# (conservative scan retains a bit more than the precise C GC: 235 vs 91).
run_gcvmtest() {
  local name=$1
  if [ "$HAVE_VM" != 1 ]; then return; fi
  $BIN/obvm$EXE "../selfhost/VM.obc" "examples/$name.obc" > "tests/out/$name.gcvm.txt" 2>&1
  sed -i 's/\\r$//' "tests/out/$name.gcvm.txt"
  if diff -q "tests/expected/$name.vm.txt" "tests/out/$name.gcvm.txt" > /dev/null; then
    echo "PASS-GCVM $name"; pass=$((pass+1))
  else
    echo "FAIL-GCVM $name (output differs)"; diff "tests/expected/$name.vm.txt" "tests/out/$name.gcvm.txt" | head -5; fail=$((fail+1))
  fi
  if [ "$HAVE_VME" != 1 ]; then return; fi
  OBERON_PATH="$OPATH" "$BIN/VM$EXE" "examples/$name.obc" > "tests/out/$name.gcvn.txt" 2>&1
  sed -i 's/\\r$//' "tests/out/$name.gcvn.txt"
  if diff -q "tests/expected/$name.vm.txt" "tests/out/$name.gcvn.txt" > /dev/null; then
    echo "PASS-GCVN $name"; pass=$((pass+1))
  else
    echo "FAIL-GCVN $name (output differs)"; diff "tests/expected/$name.vm.txt" "tests/out/$name.gcvn.txt" | head -5; fail=$((fail+1))
  fi
}
run_gcvmtest GcStress

# ---- per-application properties file: X.props next to X.obc overrides oberon.prop per key;
#      OBERON_HEAP env var wins over everything ----
$BIN/obc$EXE examples/HeapProp.Mod -o tests/out/HeapProp.obc > /dev/null 2>&1
printf '# per-app heap floor\nheap=65536\n' > tests/out/HeapProp.props
o=$($BIN/obvm$EXE tests/out/HeapProp.obc 2>/dev/null | tr -d '\r')
[ "$o" = "65536" ] && { echo "PASS props-app-file (HeapProp.props heap=65536)"; pass=$((pass+1)); } || { echo "FAIL props-app-file: got '$o' want 65536"; fail=$((fail+1)); }
o=$(OBERON_HEAP=131072 $BIN/obvm$EXE tests/out/HeapProp.obc 2>/dev/null | tr -d '\r')
[ "$o" = "131072" ] && { echo "PASS props-env-wins (OBERON_HEAP=131072)"; pass=$((pass+1)); } || { echo "FAIL props-env-wins: got '$o' want 131072"; fail=$((fail+1)); }
mv tests/out/HeapProp.props tests/out/HeapProp.props.bak
o=$($BIN/obvm$EXE tests/out/HeapProp.obc 2>/dev/null | tr -d '\r')
[ "$o" = "8192" ] && { echo "PASS props-default (no props file -> 8192)"; pass=$((pass+1)); } || { echo "FAIL props-default: got '$o' want 8192"; fail=$((fail+1)); }
mv tests/out/HeapProp.props.bak tests/out/HeapProp.props
# native (ob2c + gcc) also honors the per-app file via vmLoad(argv[1])
$BIN/ob2c$EXE tests/out/HeapProp.obc -o tests/out/HeapProp.c > /dev/null 2>&1 && \
  $CC -O2 -std=gnu11 -w $INC -o tests/out/hp tests/out/HeapProp.c $RTLIB -lm 2>/dev/null && \
  o=$(tests/out/hp tests/out/HeapProp.obc 2>/dev/null | tr -d '\r') && \
  { [ "$o" = "65536" ] && { echo "PASS props-app-file-native"; pass=$((pass+1)); } || { echo "FAIL props-app-file-native: got '$o'"; fail=$((fail+1)); }; }

echo "-----------------------------------"
# ---- 10/12: same for the value stack: OBERON_STACK env > <app>.props "stack" > oberon.props > 65536 ----
$BIN/obc$EXE examples/StackProp.Mod -o tests/out/StackProp.obc > /dev/null 2>&1
printf "# per-app stack floor
stack=131072
" > tests/out/StackProp.props
o=$($BIN/obvm$EXE tests/out/StackProp.obc 2>/dev/null | tr -d "")
[ "$o" = "131072" ] && { echo "PASS props-stack-app-file"; pass=$((pass+1)); } || { echo "FAIL props-stack-app-file: got $o"; fail=$((fail+1)); }
o=$(OBERON_STACK=262144 $BIN/obvm$EXE tests/out/StackProp.obc 2>/dev/null | tr -d "")
[ "$o" = "262144" ] && { echo "PASS props-stack-env-wins"; pass=$((pass+1)); } || { echo "FAIL props-stack-env-wins: got $o"; fail=$((fail+1)); }
mv tests/out/StackProp.props tests/out/StackProp.props.bak
o=$($BIN/obvm$EXE tests/out/StackProp.obc 2>/dev/null | tr -d "")
[ "$o" = "65536" ] && { echo "PASS props-stack-default"; pass=$((pass+1)); } || { echo "FAIL props-stack-default: got $o"; fail=$((fail+1)); }
mv tests/out/StackProp.props.bak tests/out/StackProp.props
o=$(OBERON_STACK=98304 $BIN/obvm$EXE ../selfhost/VM.obc tests/out/StackProp.obc 2>/dev/null | tr -d "")
[ "$o" = "98304" ] && { echo "PASS props-stack-guest-vm"; pass=$((pass+1)); } || { echo "FAIL props-stack-guest-vm: got $o"; fail=$((fail+1)); }
echo "passed: $pass  failed: $fail"
[ $fail -eq 0 ]
