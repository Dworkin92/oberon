@echo off
rem Oberon-07 toolchain — Windows build (cmd.exe). Linux/MSYS2 alternative: Makefile (make).
rem Produces the install tree in build\:
rem   build\bin\   obc.exe obvm.exe obdis.exe ob2c.exe  (C bootstrap)
rem                OC.exe VM.exe obdoc.exe obfmt.exe  (Oberon-written, native, embedded)
rem   build\lib\   liboberon.dll + liboberon.dll.a + lib modules (*.Mod/.obc) + OCS.obc [+ sqlite3.dll]
rem   build\include\  public headers
rem   build\gen\   generated C of OC/VM
rem At runtime the exes find liboberon.dll through PATH: add build\lib to PATH
rem (see docs\INSTALL.md).
setlocal
set ROOT=%~dp0
cd /d %ROOT%

rem ---- compiler: winlibs 16.2.0 if present, else gcc from PATH, else MSYS2 ucrt64 ----
set CC=gcc
if exist "C:\Local\Tools\mingw64-16.2.0\bin\gcc.exe" set CC=C:\Local\Tools\mingw64-16.2.0\bin\gcc.exe
%CC% --version >nul 2>nul
if errorlevel 1 set CC=C:\Local\Tools\msys64\ucrt64\bin\gcc.exe
%CC% --version >nul 2>nul || (echo no gcc found & exit /b 1)

set CFLAGS=-O2 -std=gnu11 -Wall
set BIN=build\bin
set LIB=build\lib
set INC=build\include
set GEN=build\gen
set OBJ=build\obj
if not exist %BIN% mkdir %BIN%
if not exist %LIB% mkdir %LIB%
if not exist %INC% mkdir %INC%
if not exist %GEN% mkdir %GEN%
if not exist %OBJ% mkdir %OBJ%

rem the DLL must be findable while we run the freshly built tools below
set PATH=%ROOT%%LIB%;%PATH%

rem ---- 1. shared library: helper objects -> liboberon.dll ----
for %%h in (ob lexer model module parser rt vm ffi_glue proc_glue net_glue) do %CC% %CFLAGS% -c -o %OBJ%\%%h.o bootstrap\src\%%h.c || exit /b 1
%CC% -shared -o %LIB%\liboberon.dll %OBJ%\*.o -Wl,--out-implib,%LIB%\liboberon.dll.a -Wl,--export-all-symbols -lm -lws2_32 || exit /b 1

rem ---- 2. public headers ----
copy /Y bootstrap\src\*.h %INC%\ >nul

rem ---- 3. the four C bootstrap tools ----
%CC% %CFLAGS% -o %BIN%\obc.exe   bootstrap\src\obc.c   -L%LIB% -loberon -lm -lws2_32 || exit /b 1
%CC% %CFLAGS% -o %BIN%\obvm.exe  bootstrap\src\obvm.c  -L%LIB% -loberon -lm -lws2_32 || exit /b 1
%CC% %CFLAGS% -o %BIN%\obdis.exe bootstrap\src\obdis.c -L%LIB% -loberon -lm -lws2_32 || exit /b 1
%CC% %CFLAGS% -o %BIN%\ob2c.exe  bootstrap\src\ob2c.c  -L%LIB% -loberon -lm -lws2_32 || exit /b 1

rem ---- 4. library modules -> build\lib (sources + precompiled .obc) ----
del /Q %LIB%\*.Mod %LIB%\*.obc 2>nul
for %%m in (lib\*.Mod) do (
  copy /Y "%%m" %LIB%\ >nul
  %BIN%\obc.exe %LIB%\%%~nxm >nul || exit /b 1
)
if exist "C:\Local\Tools\sqlite3\sqlite3.dll" copy /Y "C:\Local\Tools\sqlite3\sqlite3.dll" %LIB%\ >nul

rem ---- 5. OC: OC.Mod (Oberon-written compiler) as native embedded exe ----
rem obc compiles OCS.Mod+OC.Mod; OC.obc on obvm emits OC.Mod as C (--embed); gcc links it
%BIN%\obc.exe selfhost\OCS.Mod || exit /b 1
%BIN%\obc.exe selfhost\OC.Mod || exit /b 1
%BIN%\obvm.exe selfhost\OC.obc selfhost\OC.Mod -c --embed -o %GEN%\OC.c || exit /b 1
%CC% -O2 -std=gnu11 -w -I%INC% -o %BIN%\OC.exe %GEN%\OC.c -L%LIB% -loberon -lm -lws2_32 || exit /b 1
copy /Y selfhost\OCS.obc %LIB%\ >nul

rem ---- 6. VM: VM.Mod (Oberon-written VM) as native embedded exe ----
%BIN%\obc.exe selfhost\VM.Mod || exit /b 1
%BIN%\ob2c.exe selfhost\VM.obc --embed -o %GEN%\VM.c || exit /b 1
%CC% -O2 -std=gnu11 -w -I%INC% -o %BIN%\VM.exe %GEN%\VM.c -L%LIB% -loberon -lm -lws2_32 || exit /b 1

rem ---- 7. selfhost modules (Oberon-written compiler + VM) -> build\lib ----
rem installed $OBERON_HOME/lib is then self-contained: obvm $OBERON_HOME/lib/OC.obc ...
copy /Y selfhost\*.Mod %LIB%\ >nul
copy /Y selfhost\*.obc %LIB%\ >nul

rem ---- 8. Oberon-written tools (tools\*.Mod) as native embedded exes ----
rem obc compiles the tool; ob2c --embed emits its .obc as C; gcc links it
rem (OCS.obc stays a runtime import found in %LIB%)
for %%T in (obdoc obfmt) do (
  %BIN%\obc.exe tools\%%T.Mod || exit /b 1
  %BIN%\ob2c.exe tools\%%T.obc --embed -o %GEN%\%%T.c || exit /b 1
  %CC% -O2 -std=gnu11 -w -I%INC% -o %BIN%\%%T.exe %GEN%\%%T.c -L%LIB% -loberon -lm -lws2_32 || exit /b 1
)

echo built: %BIN%\obc.exe obvm.exe obdis.exe ob2c.exe OC.exe VM.exe obdoc.exe obfmt.exe + %LIB% + %INC%
echo hint: add %ROOT%%LIB% to PATH so the exes find liboberon.dll at runtime (docs\INSTALL.md)
