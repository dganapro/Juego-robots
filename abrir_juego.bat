@echo off
REM ============================================================
REM  Escuadron Gaviota - actualizar desde GitHub y abrir en Godot
REM  1) Ajusta GODOT_EXE a la ruta de tu Godot 4.7.x
REM  2) Doble clic: hace "git pull" y abre el proyecto godot/
REM ============================================================
set "GODOT_EXE=C:\Godot\Godot_v4.7.2-stable_win64.exe"

cd /d "%~dp0"

where git >nul 2>nul
if errorlevel 1 (
  echo [ERROR] No se encontro git. Instala Git for Windows o GitHub Desktop.
  pause
  exit /b 1
)

echo Actualizando desde GitHub...
git pull --ff-only
if errorlevel 1 (
  echo.
  echo [AVISO] No se pudo actualizar: tienes cambios locales sin commit
  echo         o tu rama se separo de GitHub. Haz commit o descarta tus
  echo         cambios y vuelve a ejecutar este archivo.
  pause
  exit /b 1
)

if not exist "%GODOT_EXE%" (
  echo [ERROR] No se encontro Godot en: %GODOT_EXE%
  echo         Edita GODOT_EXE al inicio de este archivo.
  pause
  exit /b 1
)

start "" "%GODOT_EXE%" --path "%~dp0godot" -e
