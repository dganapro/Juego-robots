# Escuadrón Gaviota

Juego 3D de mechas contra hordas de zombis, hecho en Godot 4.7. Se juega en PC y en celular en horizontal.
Todos los diseños son originales.

## Jugar

- **Navegador (PC o celular):** https://dganapro.github.io/Juego-robots/horda/
- **Windows y Android:** [última versión](https://github.com/dganapro/Juego-robots/releases/latest)

## Carpetas

| Carpeta | Qué es |
|---|---|
| [`godot/`](godot/) | Proyecto del juego (abrir `godot/project.godot`) |
| [`horda/`](horda/) | Versión web publicada, generada con `godot/tools/web/build_web.sh` |
| `horda-beta/` | Solo redirige a `horda/`, para quien tenga guardada la dirección antigua |

## Trabajar

- Windows: doble clic en [`abrir_juego.bat`](abrir_juego.bat) (actualiza desde GitHub y abre Godot). Guía: [`COMO_TRABAJAR.md`](COMO_TRABAJAR.md).
- Pruebas: `godot --headless --path godot res://tests/TestRunner.tscn` (también en GitHub Actions).
- Documentación: [`PLAN_V3.md`](godot/docs/PLAN_V3.md) (historia de cada etapa), [`MODELOS_GLB.md`](godot/docs/MODELOS_GLB.md),
  [`METRICAS.md`](godot/docs/METRICAS.md) y [`FICHAS_ROBOTS.docx`](godot/docs/FICHAS_ROBOTS.docx).
