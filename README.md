# Escuadrón Gaviota

Juego 3D de mechas para navegador (Three.js r128). Se juega en PC y en celular en horizontal.
Pilotos: **GV-3 Gaviota · SR-5 Centella · TITÁN-V · TITÁN-01**. Todos los diseños son originales.

## Versión Godot 4 · modo Horda (v3.4 + Etapas 1–4)

- **Jugar en el navegador o en el celular (pantalla completa, instalable):** `https://dganapro.github.io/Juego-robots/horda/`
  (requiere GitHub Pages activado: *Settings → Pages → rama `main`, carpeta `/ (root)`*).
- **Proyecto Godot** en [`godot/`](godot/): abrir `godot/project.godot` con Godot 4.7.
  Pruebas: `godot --headless --path godot res://tests/TestRunner.tscn` (51 de 51; también en GitHub Actions).
- **Trabajar siempre actualizado (Windows):** clona el repo una vez, edita la ruta de Godot al inicio de
  [`abrir_juego.bat`](abrir_juego.bat) y ábrelo con doble clic: hace `git pull` y abre el editor.
  Documentación: [`godot/docs/PLAN_V3.md`](godot/docs/PLAN_V3.md) y [`godot/docs/MODELOS_GLB.md`](godot/docs/MODELOS_GLB.md).
  Fichas de los robots (controles, habilidades, y nombres e historias por proponer): [`godot/docs/FICHAS_ROBOTS.docx`](godot/docs/FICHAS_ROBOTS.docx).
- Build web lista en [`horda/`](horda/) (generada con `godot/tools/web/build_web.sh`).

> **El juego actual es el de Godot** (carpeta `godot/`): la dirección principal abre la versión estable
> (`horda/`). El prototipo Three.js que describe este archivo está en `prototipo/`, y todas las rutas de
> abajo (`index.html`, `js/`, `css/`, `src/`) son relativas a esa carpeta.

## Cómo jugar / probar (versión Three.js)

- **Doble clic en `index.html`**: funciona directamente, no necesita servidor.
- **En VS Code**: instala la extensión *Live Server*, clic derecho en `index.html` → *Open with Live Server*. La página se recarga sola cada vez que guardas.
- **En internet**: GitHub → *Settings* → *Pages* → rama `main`, carpeta `/ (root)`. Queda en `https://dganapro.github.io/Juego-robots/`.

## Estructura

```
index.html                  HTML del HUD y menús + lista de scripts (en orden)
css/estilos.css             todo el estilo (HUD, menús, controles táctiles)
js/
  nucleo/utilidades.js      lerp, clamp, vectores, detección táctil
  motor/
    render.js               WebGL, cámara, bloom, filtro de película
    escenario.js            terreno, cielo, luces, ciudad, fuegos
    particulas.js           chispas, humo, ondas de choque, escombros
    superficies.js          MechSurface: normales suaves, mapas de relieve, materiales de casco
    materiales.js           materiales, texturas y helpers de piezas (box, cyl, part, pair…)
    camara.js               cámara de seguimiento
  pilotos/
    gv3.js                  GV-3: modelo, brazos, espada, armas
    sr5.js                  SR-5: modelo, perfiles, núcleo · setChar() (cambio de piloto)
    titan-v.js              TITÁN-V: modelo y lógica
    titan01-core.js         clase Titan01 compilada (máquina de estados, núcleo, enfriamientos)
    titan-01.js             TITÁN-01: modelo, ajustes (T1CFG) y adaptador al juego
    comun.js                poses en cascada, escudo, rayo, sombras
  juego/
    estado.js               jugador (P), enemigos, balas, puntaje · reset()
    entrada.js              teclado, ratón, táctil
    combate.js              fijación de blanco, habilidades, disparos
    enemigos.js             enemigos, Coloso, cajas, daño
    jugador.js              movimiento y transformaciones de cada piloto
    ia.js                   IA enemiga, proyectiles, oleadas
  interfaz/
    hud.js                  HUD de cabina
    pantallas.js            menú, selección de piloto, pausa, fin
  main.js                   bucle principal y arranque
src/titan01.ts              fuente TypeScript de titan01-core.js
```

### Regla importante: el orden de los scripts

Los archivos son scripts normales que comparten las mismas variables globales. Cada uno puede usar lo que
definen los que se cargan **antes** en `index.html`. Si creas un archivo nuevo, agrégalo a la lista de
`<script>` en el lugar correcto (los pilotos van entre `materiales.js` y `comun.js`).

Por eso funciona con doble clic: no usa módulos `import/export`, que el navegador bloquea al abrir archivos locales.

## Cambios rápidos

| Quiero cambiar…                    | Archivo                                   |
| ---------------------------------- | ----------------------------------------- |
| Daño, alcance o duración del TITÁN-01 | `js/pilotos/titan-01.js` → `T1CFG`     |
| Velocidad, turbo, salto            | `js/juego/jugador.js`                     |
| Enemigos y oleadas                 | `js/juego/enemigos.js`, `js/juego/ia.js`  |
| Textos del menú y de cada piloto   | `js/interfaz/pantallas.js` (`GV_TXT`, `SR_TXT`, `TT_TXT`, `T1_TXT`) |
| Colores y tamaños del HUD          | `css/estilos.css`                         |
| Luz, niebla, bloom                 | `js/motor/render.js`, `js/motor/escenario.js` |

## Agregar un piloto nuevo (piloto 4)

Cada piloto tiene un número: `CH` = 0 GV-3, 1 SR-5, 2 TITÁN-V, 3 TITÁN-01. El nuevo sería `4`.
Busca en VS Code (Ctrl+Shift+F) `CH ===` y `.at(CH)` para ver todos los puntos donde cada piloto se trata distinto.

1. **Modelo**: copia `js/pilotos/titan-v.js` como plantilla → `js/pilotos/nuevo.js`. Crea su grupo raíz
   (`nuevoRoot`, colgado de `mech`), sus brazos, armas y espada con los helpers de `materiales.js`
   (`part`, `pair`, `box`, `cyl`, `makeGun`). Agrega el `<script>` en `index.html` antes de `comun.js`.
2. **Superficies**: en `js/pilotos/comun.js` añade `MS.upgrade(nuevoRoot, UPG);`.
3. **Selección** (`setChar` en `js/pilotos/sr5.js`): agrega `4` a la lista válida, `nuevoRoot.visible = CH === 4;`
   y su entrada en las listas `arms`, `guns`, `blade`.
4. **Datos por piloto** (`js/pilotos/sr5.js`): su caso en `hitR()` (radio de impacto), `dmgK()` (daño recibido)
   y `footH()` (altura de pisada), y en su propio archivo una lista de habilidades `ABIL5` igual que `ABIL3`/`ABIL4`.
5. **Movimiento** (`js/juego/jugador.js`): añade su rama `if (CH === 4) { … }` en `updPlayer` (velocidad, poses, formas).
6. **Habilidades y armas** (`js/juego/combate.js`): su caso en `ability()` y en los disparos.
7. **HUD** (`js/interfaz/hud.js`): nombre en `NAMES`, sus habilidades en `[ABIL, ABIL2, ABIL3, ABIL4]`, esquema holográfico.
8. **Menú** (`js/interfaz/pantallas.js`): su botón `data-c="4"` en `showMenu()` y su texto `XX_TXT`.

Prueba cada paso con Live Server abierto y la consola del navegador (F12) a la vista: un error ahí indica el archivo y la línea.

## Depuración

En la consola (F12): `__g.P` (jugador), `__g.enemies`, `__g.state`, `__g.T1`, `__g.spawn('elite')`, `__g.boss()`.
