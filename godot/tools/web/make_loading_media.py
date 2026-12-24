"""Imágenes, video y shots.json de la pantalla de carga (tools/web/loading/).

  GODOT=/ruta/godot python3 tools/web/make_loading_media.py [--frames CARPETA] [toma ...]
Graba las tomas de tools/film_loading.tscn (solo las que falten en CARPETA) y las monta con ffmpeg.
Después: python3 tools/web/package_web.py --shell-only ../horda-beta
En una máquina sin GPU cada toma tarda varios minutos.
"""
import json
import os
import re
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
OUT = os.path.join(HERE, "loading")
FPS = 30
# toma, nombre, rol, encuadre horizontal en pantallas verticales (%), primer cuadro, cuántos, cuadro de la imagen
SHOTS = [
    ("desliza", "GV-3 Gaviota", "Robot, caza y guardián aéreo", 50, 2, 62, 34),
    ("transforma", "GV-3 Gaviota", "Modo caza", 50, 8, 74, 60),
    ("firelord", "Firelord", "Samurái ígneo: fuego y velocidad", 36, 2, 86, 26),
    ("titan", "TITÁN-01", "Coloso naval", 48, 2, 70, 44),
    ("m9", "M-9 Valkyr", "Militar pesado: miniguns y artillería", 36, 2, 74, 28),
    ("horda", "La horda", "Aguanta, mejora y sigue", 50, 2, 46, 34),
    ("coloso", "El Coloso", "Jefe cada 5 oleadas", 45, 2, 66, 20),
]


def film(shot: str, folder: str) -> None:
    os.makedirs(os.path.join(folder, shot), exist_ok=True)
    log = subprocess.run(["xvfb-run", "-a", "-s", "-screen 0 1600x900x24", os.environ.get("GODOT", "godot"),
        "--rendering-driver", "opengl3", "--path", ROOT, "--write-movie", os.path.join(folder, shot, "f.png"),
        "--fixed-fps", str(FPS), "--resolution", "1600x900", "res://tools/film_loading.tscn", "--", shot],
        capture_output=True, text=True).stdout
    open(os.path.join(folder, shot + ".log"), "w").write(log)


def ff(*args: str) -> None:
    subprocess.run(["ffmpeg", "-v", "error", "-y", *args], check=True)


def main() -> None:
    args = sys.argv[1:]
    folder = args[args.index("--frames") + 1] if "--frames" in args else os.path.join(ROOT, "build", "loading")
    os.makedirs(OUT, exist_ok=True)
    listing, shots, t = [], [], 0.0
    for shot, name, role, x, first, count, still in SHOTS:
        if not os.path.isfile(os.path.join(folder, shot + ".log")):
            film(shot, folder)
        cut = int(re.search(r"CORTE (\d+)", open(os.path.join(folder, shot + ".log")).read()).group(1))
        frame = lambda k: os.path.join(folder, shot, "f%08d.png" % (cut + k))
        listing += ["file '%s'\nduration %.6f" % (frame(first + k), 1 / FPS) for k in range(count)]
        ff("-i", frame(still), "-c:v", "libwebp", "-quality", "80", os.path.join(OUT, shot + ".webp"))
        shots.append({"img": shot + ".webp", "name": name, "role": role, "x": x, "t": round(t, 3)})
        t += count / FPS
    lst = os.path.join(folder, "list.txt")
    open(lst, "w").write("\n".join(listing))
    src = ["-f", "concat", "-safe", "0", "-i", lst, "-r", str(FPS), "-an"]
    for size, w, vp9, x264 in (("big", 1280, "1000k", "1050k"), ("small", 854, "480k", "520k")):
        vf = ["-vf", f"scale={w}:-2:flags=lanczos,format=yuv420p"]
        path = os.path.join(OUT, "video-" + size)
        for p in ("1", "2"):
            tail = ["-f", "null", "/dev/null"] if p == "1" else [path + ".webm"]
            ff(*src, *vf, "-c:v", "libvpx-vp9", "-b:v", vp9, "-row-mt", "1", "-deadline", "good", "-cpu-used", "2", "-pass", p, "-passlogfile", lst, *tail)
        for p in ("1", "2"):
            tail = ["-f", "null", "/dev/null"] if p == "1" else ["-movflags", "+faststart", path + ".mp4"]
            ff(*src, *vf, "-c:v", "libx264", "-preset", "slow", "-profile:v", "high", "-b:v", x264, "-pass", p, "-passlogfile", lst + "264", *tail)
    with open(os.path.join(OUT, "shots.json"), "w", encoding="utf-8") as f:
        json.dump(shots, f, ensure_ascii=False, indent=1)
    print("%.1f s" % t)
    for n in sorted(os.listdir(OUT)):
        print("  ", n, os.path.getsize(os.path.join(OUT, n)))


if __name__ == "__main__":
    main()
