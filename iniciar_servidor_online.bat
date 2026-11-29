@echo off
setlocal EnableDelayedExpansion
title Servidor Dedicado - Arena 3D Online
echo =========================================================
echo   INICIANDO SERVIDOR DEDICADO ONLINE (UDP Puerto 7777)
echo   Emparejamiento automatico + Relleno con Bots IA
echo =========================================================
echo.

REM 1. Si el usuario definio GODOT_BIN en sus variables de entorno, usarlo
if defined GODOT_BIN (
    if exist "%GODOT_BIN%" (
        set "GODOT_EXE=%GODOT_BIN%"
        goto :run_server
    )
)

REM 2. Si 'godot' esta en el PATH del sistema, usarlo directamente
where godot >nul 2>nul
if %ERRORLEVEL% EQU 0 (
    set "GODOT_EXE=godot"
    goto :run_server
)

REM 3. Busqueda automatica y portable en carpetas comunes de cualquier PC Windows
for %%D in (
    "C:\Godot"
    "%USERPROFILE%\Desktop"
    "%USERPROFILE%\Downloads"
    "%LOCALAPPDATA%\Programs"
    "C:\Program Files\Godot"
) do (
    if exist "%%~D" (
        for /f "delims=" %%F in ('dir /b /s "%%~D\Godot*_console.exe" 2^>nul') do (
            set "GODOT_EXE=%%F"
            goto :run_server
        )
        for /f "delims=" %%F in ('dir /b /s "%%~D\Godot*.exe" 2^>nul') do (
            set "GODOT_EXE=%%F"
            goto :run_server
        )
    )
)

echo [ERROR] No se encontro el ejecutable de Godot en este equipo.
echo Agregalo al PATH de Windows o define la variable de entorno GODOT_BIN.
pause
exit /b 1

:run_server
echo Usando Godot: "%GODOT_EXE%"
echo.
"%GODOT_EXE%" --path "%~dp0." --headless -- --dedicated --port=7777 --queue=15 --warmup=10
pause
