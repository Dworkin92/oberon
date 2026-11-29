CC = /c/Local/Tools/mingw64-16.2.0/bin/gcc.exe
CFLAGS = -O2 -Wall -Wextra -std=gnu11 -g
BIN = build/bin
LIB = build/lib
INC = build/include
OBJ = build/obj
HELPERS = ob lexer model module parser rt vm ffi_glue
HELPER_O = $(patsubst %,$(OBJ)/%.o,$(HELPERS))
HEADERS = $(wildcard src/*.h)
INC_H = $(patsubst src/%.h,$(INC)/%.h,$(HEADERS))

all: $(BIN)/obc.exe $(BIN)/obvm.exe $(BIN)/obdis.exe $(BIN)/ob2c.exe install-lib

$(BIN) $(LIB) $(INC) $(OBJ):
	mkdir -p $(BIN) $(LIB) $(INC) $(OBJ)

# shared library: all helper objects (FFI glue included) -> liboberon.dll
$(OBJ)/%.o: src/%.c | $(OBJ)
	$(CC) $(CFLAGS) -c -o $@ $<

$(LIB)/liboberon.dll: $(HELPER_O) | $(LIB)
	$(CC) -shared -o $@ $(HELPER_O) -Wl,--out-implib,$(LIB)/liboberon.dll.a -Wl,--export-all-symbols -lm

$(INC)/%.h: src/%.h | $(INC)
	cp $< $@

# the tools: only their own main .c, linked against the DLL (-L$(LIB) -loberon)
$(BIN)/obc.exe: src/obc.c $(LIB)/liboberon.dll | $(BIN)
	$(CC) $(CFLAGS) -o $@ src/obc.c -L$(LIB) -loberon -lm

$(BIN)/obvm.exe: src/obvm.c $(LIB)/liboberon.dll | $(BIN)
	$(CC) $(CFLAGS) -o $@ src/obvm.c -L$(LIB) -loberon -lm

$(BIN)/obdis.exe: src/obdis.c $(LIB)/liboberon.dll | $(BIN)
	$(CC) $(CFLAGS) -o $@ src/obdis.c -L$(LIB) -loberon -lm

$(BIN)/ob2c.exe: src/ob2c.c $(LIB)/liboberon.dll | $(BIN)
	$(CC) $(CFLAGS) -o $@ src/ob2c.c -L$(LIB) -loberon -lm

# local install: library modules -> build/lib (copy sources, precompile .obc);
# PATH gets build/lib so the freshly built obc.exe finds liboberon.dll at runtime
install-lib: $(BIN)/obc.exe $(INC_H)
	rm -f $(LIB)/*.Mod $(LIB)/*.obc 2>/dev/null
	for m in ../lib/*.Mod; do cp "$$m" $(LIB)/ && PATH="$(CURDIR)/$(LIB):$$PATH" $(BIN)/obc.exe $(LIB)/$$(basename $$m) > /dev/null; done
	-[ -f /c/Local/Tools/sqlite3/sqlite3.dll ] && cp /c/Local/Tools/sqlite3/sqlite3.dll $(BIN)/

clean:
	rm -rf $(BIN) $(LIB) $(INC) $(OBJ) examples/*.obc ../lib/*.obc ../selfhost/*.obc

.PHONY: all install-lib clean
