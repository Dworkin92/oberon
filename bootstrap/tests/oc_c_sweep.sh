#!/bin/bash
# Sweep: OC.Mod (the Oberon-written compiler) emits C (-c), gcc compiles it, run, diff vs expected.
# usage: tests/oc_c_sweep.sh   (from bootstrap/)
cd "$(dirname "$0")/.." || exit 1
ROOT=$(pwd)
PROOT=$(cd .. && pwd)
BIN=$PROOT/build/bin
case "$(uname -s)" in MINGW*|MSYS*|CYGWIN*) EXE=.exe;; *) EXE=;; esac
WINROOT=$(echo "$PROOT" | sed 's|^/\([a-zA-Z]\)/|\U\1:/|')
CC=gcc
if [ -x "/c/Local/Tools/mingw64-16.2.0/bin/gcc.exe" ]; then CC="/c/Local/Tools/mingw64-16.2.0/bin/gcc.exe"; fi
export OBERON_HOME="$WINROOT/build"
export PATH="$PROOT/build/lib:$PATH"   # liboberon.dll found at runtime by native exes
INC="-I$PROOT/build/include"
RTLIB="-L$PROOT/build/lib -loberon"
mkdir -p tests/out/occ
pass=0; fail=0

run_one() {
  local n=$1; local input=$2; shift 2
  if ! $BIN/obvm$EXE ../selfhost/OC.obc "examples/$n.Mod" -c -o "tests/out/occ/$n.c" > "tests/out/occ/$n.oc.log" 2>&1; then
    echo "FAIL-OCC $n (OC -c)"; head -3 "tests/out/occ/$n.oc.log"; fail=$((fail+1)); return
  fi
  if ! $CC -O2 -std=gnu11 -w $INC -o "tests/out/occ/$n.occ$EXE" "tests/out/occ/$n.c" $RTLIB -lm 2> "tests/out/occ/$n.gcc.log"; then
    echo "FAIL-OCC $n (gcc)"; head -5 "tests/out/occ/$n.gcc.log"; fail=$((fail+1)); return
  fi
  if [ -n "$input" ]; then
    printf '%b' "$input" | OBERON_PATH="$WINROOT/examples;$WINROOT/../selfhost;$WINROOT/../lib" "tests/out/occ/$n.occ$EXE" "tests/out/occ/$n.obc" "$@" > "tests/out/occ/$n.txt" 2>&1
  else
    OBERON_PATH="$WINROOT/examples;$WINROOT/../selfhost;$WINROOT/../lib" "tests/out/occ/$n.occ$EXE" "tests/out/occ/$n.obc" "$@" > "tests/out/occ/$n.txt" 2>&1
  fi
  sed -i 's/\r$//' "tests/out/occ/$n.txt"
  if [ ! -f "tests/expected/$n.txt" ]; then
    cp "tests/out/occ/$n.txt" "tests/expected/$n.txt"; echo "NEW  $n"; pass=$((pass+1)); return
  fi
  if diff -q "tests/expected/$n.txt" "tests/out/occ/$n.txt" > /dev/null; then
    echo "PASS-OCC $n"; pass=$((pass+1))
  else
    echo "FAIL-OCC $n (output)"; diff "tests/expected/$n.txt" "tests/out/occ/$n.txt" | head -6; fail=$((fail+1))
  fi
}

for m in Hello Factorial Arrays Records Sets Control CaseLabels OpenArr UseMath StringsDemo Nested Primes Sem Queens Longint FilesDemo DynArr RealConv WithDemo ProcVar Closure RecVar WhileElsif TypeCase CapDemo SqlDemo Fwd BytePack; do
  run_one "$m" ""
done
run_one Echo '7\n2.5\nOberon\n'
run_one Bytes 'AB\000\377'
run_one SysDemo '' alpha 42
run_one LexDump '' examples/Hello.Mod

echo "-----------------------------------"
echo "PASS-OCC passed: $pass  failed: $fail"
[ $fail -eq 0 ]
