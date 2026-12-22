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
import hashlib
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
# --beta: nombre de app y caché propios para horda-beta/ (no choca con horda/).
BETA = "--beta" in sys.argv
SRC = os.path.join(ROOT, "build", "pwa" if PAGES else "web")
OUT = os.path.join(ROOT, "build", "pages" if PAGES else "artifact")
SHELL = os.path.join(os.path.dirname(__file__), "shell.html")
SHADERS = os.path.join(os.path.dirname(__file__), "shaders.json")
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
    if PAGES:
        patch_service_worker(os.path.join(OUT, "index.service.worker.js"), build)
        if BETA:
            mp = os.path.join(OUT, "index.manifest.json")
            man = json.load(open(mp, encoding="utf-8"))
            man["name"] = "Gaviota BETA"
            with open(mp, "w", encoding="utf-8") as f:
                f.write(json.dumps(man, ensure_ascii=False, separators=(",", ":")))
    shell = open(SHELL, encoding="utf-8").read()
    head_extra = ""
    if PAGES:
        head_extra = ('<link rel="manifest" href="index.manifest.json">\n'
                      '<link rel="apple-touch-icon" href="index.apple-touch-icon.png">\n'
                      '<link rel="icon" href="index.icon.png">\n<meta name="theme-color" content="#071219">')
    shell = shell.replace("<!--HEAD_EXTRA-->", head_extra)
    # Shaders para precompilar en PC (los captura capture_shaders.py del juego empaquetado).
    shaders = "null"
    if os.path.isfile(SHADERS):
        shutil.copy2(SHADERS, os.path.join(OUT, "index.shaders.json"))
        shaders = json.dumps("index.shaders.json?v=" + hashlib.sha1(open(SHADERS, "rb").read()).hexdigest()[:10])
    shell = shell.replace("__EXTENSIONS__", json.dumps(engine_extensions(os.path.join(SRC, "index.js"))))
    shell = shell.replace("__SHADERS__", shaders).replace("__PARTS__", json.dumps(parts)).replace("__CONFIG__", json.dumps(config)).replace("__BUILD__", build)
    with open(os.path.join(OUT, "index.html"), "w", encoding="utf-8") as f:
        f.write(shell)
    print("OK", build, "·", ", ".join(f"{p['file']} {p['size'] / 1048576:.1f} MB" for p in parts))
    for name in sorted(os.listdir(OUT)):
        print("  ", name, os.path.getsize(os.path.join(OUT, name)))


def engine_extensions(path: str) -> list:
    """Extensiones WebGL que activa el motor al crear su contexto (leídas de index.js)."""
    js = open(path, encoding="utf-8").read()
    m = re.search(r"supportedExtensions=(\[[^\]]*\])", js)
    assert m, "lista de extensiones no encontrada en index.js"
    names = [e for e in json.loads(m.group(1)) if "lose_context" not in e and "debug" not in e]
    return names + [e for e in re.findall(r'getExtension\("([A-Za-z0-9_]+)"\)', js) if e not in names]


# Archivos que se piden SIEMPRE a la red primero (la caché solo sirve sin conexión).
# index.wasm no cambia entre builds del mismo Godot: se queda cache-first.
NETWORK_FIRST = ["index.html", "index.js", "index.pck", "index.pck.js"]


def patch_service_worker(path: str, build: str) -> None:
    """Actualización automática del service worker de Godot:
    · skipWaiting + clients.claim: el SW nuevo toma el control al instante.
    · Red primero para la página y los archivos pequeños (sin servir un index.html
      viejo con un .pck nuevo, que dejaba el arranque colgado).
    · CACHE_VERSION lleva la fecha del build: cada publicación es una caché nueva."""
    sw = open(path, encoding="utf-8").read()
    sw, n = re.subn(r"const CACHE_VERSION = '([^']*)';", lambda m: "const CACHE_VERSION = '%s|%s';" % (m.group(1), build.replace("build ", "")), sw)
    assert n == 1, "CACHE_VERSION no encontrado"
    if BETA:
        sw, n = re.subn(r"const CACHE_PREFIX = '[^']*';", "const CACHE_PREFIX = 'Escuadron Gaviota BETA-sw-cache-';", sw)
        assert n == 1, "CACHE_PREFIX no encontrado"
    old_install = "event.waitUntil(caches.open(CACHE_NAME).then((cache) => cache.addAll(CACHED_FILES)));"
    assert old_install in sw, "install no encontrado"
    sw = sw.replace(old_install, "event.waitUntil(caches.open(CACHE_NAME).then((cache) => cache.addAll(CACHED_FILES)).catch(() => {}).then(() => self.skipWaiting()));")
    old_activate = "return ('navigationPreload' in self.registration) ? self.registration.navigationPreload.enable() : Promise.resolve();\n\t}));"
    assert old_activate in sw, "activate no encontrado"
    sw = sw.replace(old_activate, "return ('navigationPreload' in self.registration) ? self.registration.navigationPreload.enable() : Promise.resolve();\n\t}).then(() => self.clients.claim()));")
    old_fetch = "\t\t\t\tconst cache = await caches.open(CACHE_NAME);\n"
    assert old_fetch in sw, "fetch no encontrado"
    sw = sw.replace(old_fetch, old_fetch + """\t\t\t\t// Red primero: página y archivos pequeños (siempre la última versión publicada).
\t\t\t\tif (isNavigate || NETWORK_FIRST.includes(local)) {
\t\t\t\t\ttry {
\t\t\t\t\t\tlet fresh = await fetch(event.request.url, { cache: 'no-cache', credentials: 'same-origin' });
\t\t\t\t\t\tif (fresh.ok) {
\t\t\t\t\t\t\tif (ENSURE_CROSSORIGIN_ISOLATION_HEADERS) {
\t\t\t\t\t\t\t\tfresh = ensureCrossOriginIsolationHeaders(fresh);
\t\t\t\t\t\t\t}
\t\t\t\t\t\t\tcache.put(event.request, fresh.clone());
\t\t\t\t\t\t\treturn fresh;
\t\t\t\t\t\t}
\t\t\t\t\t} catch (e) {
\t\t\t\t\t\t// Sin conexión: se usa la caché.
\t\t\t\t\t}
\t\t\t\t\tconst stale = await cache.match(event.request);
\t\t\t\t\tif (stale != null) {
\t\t\t\t\t\treturn ENSURE_CROSSORIGIN_ISOLATION_HEADERS ? ensureCrossOriginIsolationHeaders(stale) : stale;
\t\t\t\t\t}
\t\t\t\t\tif (isNavigate) {
\t\t\t\t\t\treturn caches.match(OFFLINE_URL);
\t\t\t\t\t}
\t\t\t\t}
""", 1)
    sw = sw.replace("const FULL_CACHE = CACHED_FILES.concat(CACHEABLE_FILES);",
                    "const FULL_CACHE = CACHED_FILES.concat(CACHEABLE_FILES);\nconst NETWORK_FIRST = %s;" % json.dumps(NETWORK_FIRST), 1)
    with open(path, "w", encoding="utf-8") as f:
        f.write(sw)


if __name__ == "__main__":
    main()
