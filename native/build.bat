@echo off
setlocal
cd /d "%~dp0\.."

echo === Building SeverWater for Windows x86_64 ===

set "ZIG_EXE="
if exist "%LOCALAPPDATA%\Programs\zig\zig.exe" set "ZIG_EXE=%LOCALAPPDATA%\Programs\zig\zig.exe"
if not defined ZIG_EXE (
    where zig >nul 2>&1
    if %ERRORLEVEL%==0 set "ZIG_EXE=zig"
)

if defined ZIG_EXE (
    echo Using Zig: %ZIG_EXE%
    "%ZIG_EXE%" cc -target x86_64-windows-gnu -shared -O3 -ffp-contract=fast -fno-math-errno -o native\libsever.windows.x86_64.dll native\sever.c
    if errorlevel 1 goto fail
    echo [OK] Built native\libsever.windows.x86_64.dll
    exit /b 0
)

where clang >nul 2>&1
if not errorlevel 1 (
    echo Using Clang...
    clang -shared -O3 -ffp-contract=fast -fno-math-errno -o native\libsever.windows.x86_64.dll native\sever.c -lm
    if errorlevel 1 goto fail
    echo [OK] Built native\libsever.windows.x86_64.dll
    exit /b 0
)

where gcc >nul 2>&1
if not errorlevel 1 (
    echo Using GCC...
    gcc -shared -O3 -ffp-contract=fast -fno-math-errno -o native\libsever.windows.x86_64.dll native\sever.c -lm
    if errorlevel 1 goto fail
    echo [OK] Built native\libsever.windows.x86_64.dll
    exit /b 0
)

where cl >nul 2>&1
if not errorlevel 1 (
    echo Using MSVC cl...
    cl /LD /O2 /fp:fast /std:c11 /Fe:native\libsever.windows.x86_64.dll native\sever.c
    del /q sever.obj sever.exp sever.lib 2>nul
    if errorlevel 1 goto fail
    echo [OK] Built native\libsever.windows.x86_64.dll
    exit /b 0
)

echo [ERROR] No C compiler found (zig, clang, gcc, or cl).
exit /b 1

:fail
echo [ERROR] Build failed.
exit /b 1
