"""Empaqueta la exportación web de Godot para publicarla como página.

Pasos:
  1. godot --headless --path . --export-release "Web" build/web/index.html
  2. python tools/web/package_web.py
Resultado en build/artifact/: index.html (shell propio), index.js, index.pck,
worklets de audio, index.pck como base64 (index.pck.js) e index.wasm
dividido en partes de menos de 30 MB (el hosting no sirve .pck ni archivos > 32 MB).
Para servirlo localmente: python -m http.server -d build/artifact 8080
"""
import base64
import json
import os
import re
import shutil
import sys
from datetime import datetime

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
# Uso: package_web.py            → build/web  → build/artifact (página de Claude: wasm en partes)
#      package_web.py --pages    → build/pwa  → build/pages    (GitHub Pages, app instalable)
PAGES = "--pages" in sys.argv
SRC = os.path.join(ROOT, "build", "pwa" if PAGES else "web")
OUT = os.path.join(ROOT, "build", "pages" if PAGES else "artifact")
SHELL = os.path.join(os.path.dirname(__file__), "shell.html")
PART_SIZE = 20 * 1024 * 1024


def main() -> None:
    html = open(os.path.join(SRC, "index.html"), encoding="utf-8").read()
    m = re.search(r"const GODOT_CONFIG = (\{.*?\});", html)
    if not m:
        sys.exit("No se encontró GODOT_CONFIG en build/web/index.html")
    config = json.loads(m.group(1))
    config["ensureCrossOriginIsolationHeaders"] = False  # el hosting no permite service workers

    if os.path.isdir(OUT):
        shutil.rmtree(OUT)
    os.makedirs(OUT)
    for name in os.listdir(SRC):
        if name in ("index.html", "index.wasm") or name.endswith(".import"):
            continue
        if not PAGES and (name == "index.pck" or name.endswith(".png")):
            continue
        shutil.copy2(os.path.join(SRC, name), os.path.join(OUT, name))

    parts = []
    if PAGES:
        shutil.copy2(os.path.join(SRC, "index.wasm"), os.path.join(OUT, "index.wasm"))
        parts.append({"file": "index.wasm", "size": os.path.getsize(os.path.join(SRC, "index.wasm"))})
    with open(os.path.join(SRC, "index.wasm"), "rb") as f:
      if not PAGES:
        i = 1
        while True:
            chunk = f.read(PART_SIZE)
            if not chunk:
                break
            name = f"index.part{i}.wasm"
            with open(os.path.join(OUT, name), "wb") as out:
                out.write(chunk)
            parts.append({"file": name, "size": len(chunk)})
            i += 1

    # El hosting no sirve .pck: se convierte a base64 dentro de un script.
    pck = open(os.path.join(SRC, "index.pck"), "rb").read()
    with open(os.path.join(OUT, "index.pck.js"), "w", encoding="ascii") as f:
        f.write("window.GV3_PCK_B64=\"" + base64.b64encode(pck).decode("ascii") + "\";\n")

    build = datetime.now().strftime("build %Y-%m-%d %H:%M")
    shell = open(SHELL, encoding="utf-8").read()
    head_extra = ""
    if PAGES:
        head_extra = ('<link rel="manifest" href="index.manifest.json">\n'
                      '<link rel="apple-touch-icon" href="index.apple-touch-icon.png">\n'
                      '<link rel="icon" href="index.icon.png">\n<meta name="theme-color" content="#071219">')
    shell = shell.replace("<!--HEAD_EXTRA-->", head_extra)
    shell = shell.replace("__PARTS__", json.dumps(parts)).replace("__CONFIG__", json.dumps(config)).replace("__BUILD__", build)
    with open(os.path.join(OUT, "index.html"), "w", encoding="utf-8") as f:
        f.write(shell)
    print("OK", build, "·", ", ".join(f"{p['file']} {p['size'] / 1048576:.1f} MB" for p in parts))
    for name in sorted(os.listdir(OUT)):
        print("  ", name, os.path.getsize(os.path.join(OUT, name)))


if __name__ == "__main__":
    main()
