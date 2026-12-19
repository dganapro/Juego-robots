"""Captura los programas de shader que usa la build web y los guarda en shaders.json.

package_web.py lo publica como index.shaders.json y shell.html los compila en paralelo
antes de jugar (en Windows la primera visita se congelaba 30-50 s compilándolos).
Repetir cuando cambien shaders, materiales o la versión de Godot:
  1. exportar "Web PWA" y python3 tools/web/package_web.py --pages --beta
  2. python3 tools/web/capture_shaders.py      (pip install playwright + Chromium)
  3. python3 tools/web/package_web.py --pages --beta
Uso: capture_shaders.py [carpeta servida=build/pages] [segundos por perfil=240]
Un shaders.json viejo no rompe nada: lo que no coincida se compila al vuelo.
"""
import functools
import http.server
import json
import os
import sys
import threading
import time

from playwright.sync_api import sync_playwright

HERE = os.path.dirname(os.path.abspath(__file__))
PAGES = sys.argv[1] if len(sys.argv) > 1 else os.path.join(HERE, "..", "..", "build", "pages")
SECONDS = int(sys.argv[2]) if len(sys.argv) > 2 else 240
OUT = os.path.join(HERE, "shaders.json")
# Solo el perfil por defecto en web (Medio) y el arranque normal: sumar Bajo y Alto
# añadiría ~45 programas a la espera de la primera visita.
RUNS = ["bench=1&quality=medium", ""]

HOOK = """
window.__rec = []; window.__log = [];
{
  const P = WebGL2RenderingContext.prototype, o = {};
  for (const k of ['createShader', 'shaderSource', 'attachShader', 'bindAttribLocation', 'transformFeedbackVaryings', 'linkProgram']) o[k] = P[k];
  const rec = (p) => (p.__r ??= { s: [], a: [], tf: null });
  P.createShader = function (t) { const s = o.createShader.call(this, t); s.__t = t; return s; };
  P.shaderSource = function (s, t) { s.__s = t; o.shaderSource.call(this, s, t); };
  P.attachShader = function (p, s) { rec(p).s.push([s.__t, s.__s]); o.attachShader.call(this, p, s); };
  P.bindAttribLocation = function (p, i, n) { rec(p).a.push([i, n]); o.bindAttribLocation.call(this, p, i, n); };
  P.transformFeedbackVaryings = function (p, v, m) { rec(p).tf = [[...v], m]; o.transformFeedbackVaryings.call(this, p, v, m); };
  P.linkProgram = function (p) { __rec.push(rec(p)); o.linkProgram.call(this, p); };
  const log = console.log; console.log = (...a) => { __log.push(a.join(' ')); log.apply(console, a); };
}
"""


class Quiet(http.server.SimpleHTTPRequestHandler):
    def log_message(self, *args):
        pass


def pack(programs: list) -> dict:
    """Las fuentes casi no cambian entre variantes: tabla de líneas + tramos."""
    lines, index, sources, source_id = [], {}, [], {}
    out = []
    for prog in programs:
        stages = []
        for kind, text in prog["s"]:
            if text not in source_id:
                runs = []
                for line in text.split("\n"):
                    i = index.get(line)
                    # Preferir continuar el tramo si la línea siguiente de la tabla es igual.
                    if runs and runs[-1][0] + runs[-1][1] < len(lines) and lines[runs[-1][0] + runs[-1][1]] == line:
                        i = runs[-1][0] + runs[-1][1]
                    elif i is None or not line.strip():
                        i = len(lines)
                        lines.append(line)
                        index.setdefault(line, i)
                    if runs and runs[-1][0] + runs[-1][1] == i:
                        runs[-1][1] += 1
                    else:
                        runs.append([i, 1])
                flat = [v for r in runs for v in r]
                assert "\n".join("\n".join(lines[a:a + n]) for a, n in runs) == text
                source_id[text] = len(sources)
                sources.append(flat)
            stages.append([kind, source_id[text]])
        entry = {"s": stages}
        if prog["a"]:
            entry["a"] = prog["a"]
        if prog["tf"]:
            entry["tf"] = prog["tf"]
        out.append(entry)
    return {"lines": lines, "sources": sources, "programs": out}


def main() -> None:
    srv = http.server.ThreadingHTTPServer(("127.0.0.1", 0), functools.partial(Quiet, directory=PAGES))
    threading.Thread(target=srv.serve_forever, daemon=True).start()
    seen, programs = set(), []
    with sync_playwright() as pw:
        for query in RUNS:
            browser = pw.chromium.launch(args=["--use-gl=angle", "--use-angle=swiftshader", "--enable-unsafe-swiftshader", "--ignore-gpu-blocklist"])
            page = browser.new_page(viewport={"width": 480, "height": 300})
            page.add_init_script(HOOK)
            page.route("**/index.shaders.json*", lambda r: r.abort())  # sin precompilar al capturar
            page.goto(f"http://127.0.0.1:{srv.server_port}/index.html?{query}")
            page.wait_for_selector("#play:not([disabled])", timeout=120000)
            page.evaluate("document.getElementById('play').click()")
            end = time.time() + SECONDS
            while time.time() < end and not page.evaluate("__log.some(l => l.startsWith('CSV:'))"):
                page.wait_for_timeout(2000)
            got = page.evaluate("__rec")
            new = 0
            for prog in got:
                key = json.dumps(prog)
                if key not in seen:
                    seen.add(key)
                    programs.append(prog)
                    new += 1
            print(f"{query or 'juego normal'}: {len(got)} programas, {new} nuevos", flush=True)
            browser.close()
    with open(OUT, "w", encoding="utf-8") as f:
        json.dump(pack(programs), f, ensure_ascii=False, separators=(",", ":"))
    print(f"{OUT}: {len(programs)} programas, {os.path.getsize(OUT) / 1024:.0f} KB")


if __name__ == "__main__":
    main()
