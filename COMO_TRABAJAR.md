# Cómo trabajar Escuadrón Gaviota (Godot + GitHub + celular)

## 1. Una sola vez (PC con Windows)
1. Instala **Godot 4.7.x** y **GitHub Desktop** (o Git for Windows).
2. Clona el repo: GitHub Desktop → *File → Clone repository* → `dganapro/Juego-robots` → por ejemplo `C:\Proyectos\Juego-robots`.
3. Abre `abrir_juego.bat` con el Bloc de notas y pon en `GODOT_EXE` la ruta de tu Godot.
4. Doble clic en `abrir_juego.bat`: actualiza desde GitHub y abre el editor.

## 2. Cada vez que trabajes
| Paso | Qué hacer |
|---|---|
| Abrir | Doble clic en `abrir_juego.bat` (hace `git pull` y abre Godot) |
| Probar en vivo lo que se sube a GitHub | Doble clic en `sync_en_vivo.bat`: abre Godot y trae los commits nuevos cada 30 s (no actualiza si tienes cambios sin commit). Al llegar uno: vuelve a Godot → *Recargar* → F6 |
| Probar en PC | `Main.tscn` → **F6** |
| Comprobar que nada se rompió | `tests/TestRunner.tscn` → **F6** → debe decir `Fallos: 0 de N` |
| Guardar tus cambios | GitHub Desktop → escribe un resumen → *Commit to main* → *Push origin* |
| Probar una rama nueva sin fusionar | Cierra Godot → GitHub Desktop → *Current branch* → elige la rama → `abrir_juego.bat` |

- `godot/.godot/` es caché y no va en git. Si algo se ve raro tras un pull grande, cierra Godot, borra esa carpeta y vuelve a abrir.
- Si cambiaste algo en Godot y vas a bajar cambios nuevos, primero haz commit de lo tuyo.
- Cada push corre las pruebas en GitHub (pestaña **Actions**): ✓ verde = sana.

## 3. Probar en el celular
- **Versión publicada (la de `main`):** https://dganapro.github.io/Juego-robots/horda/
  - Se actualiza sola unos minutos después de cada push a `main` que incluya la carpeta `horda/`.
  - En el celular: ábrela en Chrome y ponlo en horizontal. *Menú → Agregar a pantalla de inicio* la instala como app a pantalla completa.
  - Si no ves el cambio, cierra la app o pestaña y vuelve a abrir (el service worker guarda caché).
- **Probar desde tu PC sin publicar** (misma red Wi-Fi):
  1. En Godot: *Editor → Configuración del editor → Exportar → Web* → **HTTP Host** = `0.0.0.0` (por defecto solo escucha en tu PC).
  2. Arriba a la derecha, **Remote Deploy → Ejecutar en el navegador** (requiere el preset *Web* y las plantillas de exportación instaladas).
  3. En el celular abre `http://<IP-de-tu-PC>:8060/tmp_js_export.html` (la IP sale con `ipconfig`). Si el firewall pregunta, permite el acceso en redes privadas.
  4. Si el navegador del celular lo bloquea por no ser HTTPS, usa la versión publicada.
- **Regenerar la carpeta `horda/`** (build web para publicar): lo hace `godot/tools/web/build_web.sh` (Linux o WSL). Si solo cambias código en Godot, pide la regeneración en la siguiente etapa o expórtala con el preset *Web*.

## 4. Ramas
- `main` = versión estable, la que se publica en el celular.
- `etapa-N-...` = trabajo nuevo; se prueba y luego se fusiona a `main` con un PR.
