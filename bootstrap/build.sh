#!/bin/bash
# Build the Oberon-07 toolchain into build/ (our local OBERON_HOME):
#   build/bin/      obc.exe obvm.exe obdis.exe ob2c.exe
#   build/lib/      liboberon.dll + liboberon.dll.a (import lib) + [sqlite3.dll] + lib modules (*.Mod + *.obc)
#   build/include/  public headers (*.h) for compiling ob2c/OC-generated C (-I$OBERON_HOME/include)
#   build/obj/      intermediate .o files of the shared library
#
# The tools link against the shared library (-Lbuild/lib -loberon). At runtime Windows
# locates liboberon.dll through PATH: add %OBERON_HOME%\lib to PATH (see docs/INSTALL.md).
cd "$(dirname "$0")" || exit 1
CC=${CC:-gcc}
# prefer winlibs 16.2.0 when present (toolchain upgrade 28/11)
if [ "$CC" = "gcc" ] && [ -x "/c/Local/Tools/mingw64-16.2.0/bin/gcc.exe" ]; then
  CC="/c/Local/Tools/mingw64-16.2.0/bin/gcc.exe"
fi
CFLAGS="-O2 -std=gnu11 -Wall"
BIN=build/bin
LIB=build/lib
INC=build/include
OBJ=build/obj
mkdir -p "$BIN" "$LIB" "$INC" "$OBJ"
set -e

# the DLL must be findable at runtime while we run the freshly built tools below
export PATH="$(pwd)/$LIB:$PATH"

# 1. shared library: every helper object (FFI glue included) -> liboberon.dll
HELPERS="ob lexer model module parser rt vm ffi_glue"
rm -f "$OBJ"/*.o
for h in $HELPERS; do
  $CC $CFLAGS -c -o "$OBJ/$h.o" "src/$h.c"
done
$CC -shared -o "$LIB/liboberon.dll" "$OBJ"/*.o \
    -Wl,--out-implib,"$LIB/liboberon.dll.a" -Wl,--export-all-symbols -lm

# 2. public headers, for generated C: gcc -I$OBERON_HOME/include ...
cp src/*.h "$INC/"

# 3. the four tools: only their own main .c, linked against the DLL
$CC $CFLAGS -o $BIN/obc.exe   src/obc.c   -L"$LIB" -loberon -lm
$CC $CFLAGS -o $BIN/obvm.exe  src/obvm.c  -L"$LIB" -loberon -lm
$CC $CFLAGS -o $BIN/obdis.exe src/obdis.c -L"$LIB" -loberon -lm
$CC $CFLAGS -o $BIN/ob2c.exe  src/ob2c.c  -L"$LIB" -loberon -lm

# 4. library modules -> build/lib (copy sources, precompile .obc with the new obc)
rm -f $LIB/*.Mod $LIB/*.obc 2>/dev/null
for m in ../lib/*.Mod; do
  [ -e "$m" ] || continue
  cp "$m" "$LIB/"
  "$BIN/obc.exe" "$LIB/$(basename "$m")" > /dev/null
done
# sqlite3.dll into build/lib (which is on PATH, like liboberon.dll):
# SYSTEM.LOADLIB("sqlite3.dll") finds it there at runtime
if [ -f /c/Local/Tools/sqlite3/sqlite3.dll ]; then cp /c/Local/Tools/sqlite3/sqlite3.dll "$LIB/"; fi
echo "built: $BIN/{obc,obvm,obdis,ob2c}.exe + $LIB/liboberon.dll + $INC/*.h + $LIB/ (lib modules)"
echo "hint: add $LIB to PATH so the exes find liboberon.dll at runtime (docs/INSTALL.md)"
