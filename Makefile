# Oberon-07 toolchain — root Makefile (Linux, or MSYS2/mingw on Windows).
# Windows without make: use build.cmd (same steps, cmd.exe).
#
# Produces the install tree in build/:
#   build/bin/    obc obvm obdis ob2c  (C bootstrap)  +  obcc obcvm  (Oberon-written, native, embedded)
#   build/lib/    liboberon.so|dll (+ import lib) + library modules (*.Mod + *.obc) + OCS.obc
#   build/include/ public headers for gcc-compiling generated C
#   build/gen/    generated C of obcc/obcvm
#   build/obj/    intermediate .o of liboberon
#
# On Linux the exes find liboberon.so via rpath ($ORIGIN/../lib); on Windows
# liboberon.dll is found through PATH (add build/lib to PATH, see docs/INSTALL.md).

CC ?= gcc
CFLAGS ?= -O2 -std=gnu11 -Wall
SRC = bootstrap/src
BUILD = build
BIN = $(BUILD)/bin
LIB = $(BUILD)/lib
INC = $(BUILD)/include
GEN = $(BUILD)/gen
OBJ = $(BUILD)/obj
HELPERS = ob lexer model module parser rt vm ffi_glue proc_glue net_glue
HELPER_O = $(patsubst %,$(OBJ)/%.o,$(HELPERS))

UNAME_S := $(shell uname -s)
IS_WIN := $(findstring MINGW,$(UNAME_S))$(findstring MSYS,$(UNAME_S))$(findstring CYGWIN,$(UNAME_S))$(findstring Windows,$(OS))
ifneq (,$(IS_WIN))
  # Windows (MSYS2/MinGW make or Linux make with OS=Windows_NT): DLL + PATH lookup
  EXE = .exe
  SHARED = $(LIB)/liboberon.dll
  SHLINK = -shared -Wl,--out-implib,$(LIB)/liboberon.dll.a -Wl,--export-all-symbols -lws2_32
  LIBLINK = -L$(LIB) -loberon -lws2_32
  SQLITE_DLL = $(if $(wildcard /c/Local/Tools/sqlite3/sqlite3.dll),/c/Local/Tools/sqlite3/sqlite3.dll,)
else
  # Linux/macOS: shared object + rpath so build/bin exes find ../lib without env vars
  EXE =
  SHARED = $(LIB)/liboberon.so
  SHLINK = -shared -ldl
  LIBLINK = -L$(LIB) -loberon -Wl,-rpath,$(CURDIR)/$(LIB) -ldl
  CFLAGS += -fPIC   # required to link a .so from these objects
  SQLITE_DLL =
endif

TOOLS = $(BIN)/obc$(EXE) $(BIN)/obvm$(EXE) $(BIN)/obdis$(EXE) $(BIN)/ob2c$(EXE)
SELFHOST = $(BIN)/obcc$(EXE) $(BIN)/obcvm$(EXE)

all: $(TOOLS) $(SELFHOST) install-lib install-selfhost

$(BIN) $(LIB) $(INC) $(GEN) $(OBJ):
	mkdir -p $(BIN) $(LIB) $(INC) $(GEN) $(OBJ)

# ---- shared runtime library: all helper objects -> liboberon ----
$(OBJ)/%.o: $(SRC)/%.c | $(OBJ)
	$(CC) $(CFLAGS) -c -o $@ $<

$(SHARED): $(HELPER_O) | $(LIB)
	$(CC) $(SHLINK) -o $@ $(HELPER_O) -lm

# ---- public headers ----
install-headers: | $(INC)
	cp $(SRC)/*.h $(INC)/

# ---- the four C bootstrap tools: own main + -loberon ----
$(BIN)/obc$(EXE): $(SRC)/obc.c $(SHARED) | $(BIN)
	$(CC) $(CFLAGS) -o $@ $(SRC)/obc.c $(LIBLINK) -lm
$(BIN)/obvm$(EXE): $(SRC)/obvm.c $(SHARED) | $(BIN)
	$(CC) $(CFLAGS) -o $@ $(SRC)/obvm.c $(LIBLINK) -lm
$(BIN)/obdis$(EXE): $(SRC)/obdis.c $(SHARED) | $(BIN)
	$(CC) $(CFLAGS) -o $@ $(SRC)/obdis.c $(LIBLINK) -lm
$(BIN)/ob2c$(EXE): $(SRC)/ob2c.c $(SHARED) | $(BIN)
	$(CC) $(CFLAGS) -o $@ $(SRC)/ob2c.c $(LIBLINK) -lm

# ---- obcc: the Oberon-written compiler (selfhost/OC.Mod) as a native embedded exe ----
# chain: obc compiles OCS.Mod+OC.Mod -> obvm runs OC.obc to emit OC.Mod as C (--embed:
# OC.obc is embedded in the C, OCS.obc stays a runtime import in build/lib) -> gcc
$(BIN)/obcc$(EXE): $(BIN)/obvm$(EXE) selfhost/OCS.Mod selfhost/OC.Mod install-headers | $(GEN)
	$(BIN)/obc$(EXE) selfhost/OCS.Mod
	$(BIN)/obc$(EXE) selfhost/OC.Mod
	$(BIN)/obvm$(EXE) selfhost/OC.obc selfhost/OC.Mod -c --embed -o $(GEN)/obcc.c
	$(CC) -O2 -std=gnu11 -w -I$(INC) -o $@ $(GEN)/obcc.c $(LIBLINK) -lm
	cp selfhost/OCS.obc $(LIB)/

# ---- obcvm: the Oberon-written VM (selfhost/VM.Mod) as a native embedded exe ----
# chain: obc compiles VM.Mod -> ob2c --embed emits VM.obc as C -> gcc
$(BIN)/obcvm$(EXE): $(BIN)/ob2c$(EXE) selfhost/VM.Mod install-headers | $(GEN)
	$(BIN)/obc$(EXE) selfhost/VM.Mod
	$(BIN)/ob2c$(EXE) selfhost/VM.obc --embed -o $(GEN)/obcvm.c
	$(CC) -O2 -std=gnu11 -w -I$(INC) -o $@ $(GEN)/obcvm.c $(LIBLINK) -lm

# ---- library modules -> build/lib (sources + precompiled .obc) ----
install-lib: $(BIN)/obc$(EXE) install-headers
	rm -f $(LIB)/*.Mod $(LIB)/*.obc 2>/dev/null || true
	for m in lib/*.Mod; do cp "$$m" $(LIB)/; \
	  PATH="$(CURDIR)/$(LIB):$$PATH" LD_LIBRARY_PATH="$(CURDIR)/$(LIB):$$LD_LIBRARY_PATH" \
	  $(BIN)/obc$(EXE) $(LIB)/$$(basename $$m) > /dev/null; done
ifneq ($(SQLITE_DLL),)
	cp $(SQLITE_DLL) $(LIB)/
endif

# ---- selfhost modules (Oberon-written compiler + VM) -> build/lib ----
# so an installed $OBERON_HOME/lib is self-contained: obvm $OBERON_HOME/lib/OC.obc ...
install-selfhost: $(SELFHOST)
	cp selfhost/*.Mod selfhost/*.obc $(LIB)/

test: all
	cd bootstrap && ./tests/run_tests.sh

clean:
	rm -rf $(BUILD) selfhost/*.obc lib/*.obc bootstrap/examples/*.obc bootstrap/tests/out

.PHONY: all install-lib install-selfhost install-headers test clean
