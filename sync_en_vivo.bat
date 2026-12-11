@echo off
setlocal EnableExtensions
REM ============================================================
REM  Escuadron Gaviota - sincronizacion en vivo con GitHub
REM  Doble clic: actualiza, abre Godot y cada 30 s trae los
REM  commits nuevos de GitHub (git pull --ff-only).
REM  Nunca pisa tu trabajo: si tienes cambios sin commit, no
REM  actualiza y te avisa. Cierra esta ventana para detenerlo.
REM ============================================================
set "GODOT_EXE=C:\Godot\Godot_v4.7.2-stable_win64.exe"
set "INTERVALO=30"

cd /d "%~dp0"
title Escuadron Gaviota - sync en vivo

where git >nul 2>nul
if errorlevel 1 (
  echo [ERROR] No se encontro git. Instala Git for Windows o GitHub Desktop.
  pause
  exit /b 1
)
if not exist "%GODOT_EXE%" (
  echo [ERROR] No se encontro Godot en: %GODOT_EXE%
  echo         Edita GODOT_EXE al inicio de este archivo.
  pause
  exit /b 1
)

echo Actualizando desde GitHub...
git pull --ff-only
if errorlevel 1 echo [AVISO] No se pudo actualizar ahora; sigo con lo que tienes.

start "" "%GODOT_EXE%" --path "%~dp0godot" -e

for /f "delims=" %%b in ('git rev-parse --abbrev-ref HEAD') do set "RAMA=%%b"
echo.
echo Sincronizando rama %RAMA% cada %INTERVALO% s. Cierra esta ventana para detener.
echo Cuando llegue un commit: vuelve a Godot, acepta "Recargar" y prueba con F6.
echo.

:bucle
timeout /t %INTERVALO% /nobreak >nul
git fetch --quiet origin 2>nul
if errorlevel 1 (
  echo [%time:~0,8%] Sin conexion con GitHub; reintento.
  goto bucle
)
set "LOCAL="
set "REMOTO="
for /f "delims=" %%a in ('git rev-parse HEAD') do set "LOCAL=%%a"
for /f "delims=" %%r in ('git rev-parse "@{u}" 2^>nul') do set "REMOTO=%%r"
if not defined REMOTO goto bucle
if "%LOCAL%"=="%REMOTO%" goto bucle

git diff --quiet
if errorlevel 1 goto sucio
git diff --cached --quiet
if errorlevel 1 goto sucio

git pull --ff-only --quiet
if errorlevel 1 (
  echo [%time:~0,8%] No se pudo avanzar: tu rama se separo de GitHub. Revisa en GitHub Desktop.
  goto bucle
)
for /f "delims=" %%m in ('git log -1 "--format=%%h %%s"') do echo [%time:~0,8%] Nuevo commit: %%m  -^> vuelve a Godot y recarga
goto bucle

:sucio
echo [%time:~0,8%] Hay commits nuevos, pero tienes cambios sin commit: no actualizo.
goto bucle
