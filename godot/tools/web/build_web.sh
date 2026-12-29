#!/usr/bin/env bash
# Ciclo completo: regenerar escenas → pruebas → exportar web → empaquetar
# (build/artifact = página de Claude · build/pages = GitHub Pages instalable).
# Uso: GODOT=/ruta/a/godot tools/web/build_web.sh
set -euo pipefail
cd "$(dirname "$0")/../.."
GODOT="${GODOT:-godot}"
"$GODOT" --headless --path . --import >/dev/null 2>&1 || true
"$GODOT" --headless --path . -s res://tools/build_scenes_cli.gd
"$GODOT" --headless --path . res://tests/TestRunner.tscn 2>&1 | grep -E "OK|FALLO|Fallos"
mkdir -p build/web
"$GODOT" --headless --path . --export-release "Web" build/web/index.html >/dev/null 2>&1
python3 tools/web/package_web.py
# Versión instalable para GitHub Pages (pantalla completa real en celular)
mkdir -p build/pwa
"$GODOT" --headless --path . --export-release "Web PWA" build/pwa/index.html >/dev/null 2>&1
"$GODOT" --headless --main-pack build/pwa/index.pck -s tools/check_export.gd
python3 tools/web/package_web.py --pages
