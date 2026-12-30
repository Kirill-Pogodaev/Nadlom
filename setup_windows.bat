@echo off
setlocal
cd /d "%~dp0"

echo ==================================================
echo   NADLOM (Taiga) - Windows Setup
echo ==================================================
echo.

call native\build.bat
if errorlevel 1 (
    echo.
    echo Install Zig or LLVM and run setup_windows.bat again.
    pause
    exit /b 1
)

echo.
where godot >nul 2>&1
if not errorlevel 1 (
    echo [OK] Godot found in PATH.
) else (
    where godot4 >nul 2>&1
    if not errorlevel 1 (
        echo [OK] Godot 4 found in PATH.
    ) else (
        echo [INFO] Godot 4.8 not found in PATH. Open Taiga\project.godot in Godot 4.8 stable.
    )
)

echo.
echo [DONE] Windows GDExtension built: native\libsever.windows.x86_64.dll
pause
endlocal
