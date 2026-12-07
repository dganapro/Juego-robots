# Plan técnico v2 · Escuadrón Gaviota: Horda

Evolución de `gv3-slice` hacia mechas contra hordas de zombis, cooperativo, espadas,
4 chasis portados del proyecto web `juego-robots`, más realismo y mejoras.

## Fases

| Fase | Contenido | Estado |
|---|---|---|
| F0 | Base restaurada + red de seguridad (19 pruebas, prueba de estrés) | ✅ entrega 1 |
| F1 | Núcleo estable: cola de transiciones, limpieza garantizada, empuje con dueño | ✅ entrega 1 |
| F2 | Capa de datos (.tres): chasis, espadas, zombis, mejoras, oleadas · StatBlock | ✅ entrega 1 |
| F3 | Espadas: combos, embestida, cancelación controlada, 4 especiales, estela | ✅ entrega 1 |
| F4 | Zombis (enjambre/trepador, blindado, escupidor) + WaveDirector con pool | ✅ entrega 1 |
| F5 | Chasis modulares: GV-3, SR-5, TITÁN-V, TITÁN-01 con el mismo contrato de pivotes | ✅ entrega 1 (primitivas) |
| F6 | Realismo: shader de casco PBR (desgaste, suciedad, residuos), peso, resorte de cámara | ✅ parcial |
| F7 | Mejoras entre oleadas (cartas) + récord persistente | ✅ entrega 1 |
| F8 | Cooperativo: entrada por jugador lista; falta pantalla dividida y red | ◐ base lista |

### Pendiente (siguientes entregas)
- **Cooperativo local**: `Players` con N mechas, `SubViewport` por jugador (cámara + HUD), selección de mando.
- **Red**: `MultiplayerSpawner/Synchronizer`, anfitrión autoritativo (ver abajo). Solo escritorio.
- **Habilidades restantes del web**: Escudo y Cañón de riel (GV-3), Ráfaga de pulso (SR-5),
  Derrape y Dash estelar (TITÁN-V), Carga naval y Cañón de tormenta (TITÁN-01).
- **Navegación con NavigationMesh** para rodear coberturas complejas (hoy: dirección directa +
  separación + esquiva por rayos; el enjambre trepa).
- **Iluminación avanzada** solo en escritorio (SDFGI/volumétrica) con detección de renderizador.

## Qué se portó de cada archivo web

| Archivo web | Qué se tomó | Dónde quedó en Godot |
|---|---|---|
| `js/pilotos/gv3.js` | Proporciones, hoja de energía del antebrazo (`gvBlade`), paleta `M` (armor/steel/dark/orange), Barrena | `ChassisBuilder._build_gv3`, `data/chassis/gv3.tres`, `data/melee/gv3_blade.tres` |
| `js/pilotos/sr5.js` | Paleta `SRM`, faldones, núcleo de color, perfil Asalto (espadas, velocidad ×2), Esquiva relámpago, Descarga estática, `dmgK` (frágil) | `_build_sr5`, `sr5.tres` (`boost_iframes`), `sr5_twin_blades.tres` |
| `js/pilotos/titan-v.js` | Paleta `TM`, frente de camión, ruedas, espada de alta frecuencia del Guardián, Onda de tajo | `_build_titan_v`, `titan_v.tres`, `SlashWave.gd` |
| `js/pilotos/titan-01.js` + `titan01-core.js` + `src/titan01.ts` | `TITAN01_CONFIG.stats` (maxHp, armor 0.25, mass, turnRate), Sobrecarga (spinup, frente invulnerable 70°, tajo 360°, sobrecalentamiento 3 s), paleta `T1M` | `_build_titan01`, `titan01.tres`, `titan01_plasma.tres`, `MeleeAttack` + `MeleeSystem.begin_overheat` |
| `js/pilotos/comun.js` | Poses en cascada → animación procedural por pivotes compartidos | `MechaController._animate_*` |
| `js/motor/materiales.js` + `superficies.js` | Paneles grabados, bordes biselados que atrapan luz, rim, desgaste | `art/mecha/mecha_hull.gdshader` |
| `js/motor/particulas.js` | Chispas, humo, ondas, escombros | `FX.gd` (slash_impact, gore, shockwave, ground_stain) |
| `js/juego/combate.js` | `slash()` con embestida al blanco, fijación de blancos | `MeleeAttack._pick_lunge`, `WeaponSystem` |
| `js/juego/enemigos.js` + `ia.js` | Tipos con roles, oleadas crecientes, jefe con placas (Coloso) | `ZombieData`, `Zombie.gd` (placas del Blindado), `WaveDirector` |
| `js/interfaz/hud.js` | Retícula, indicadores, banners de oleada | `HUD.gd` (hangar, cartas, panel de horda) |

### Duplicidades encontradas en el código web
- `src/titan01.ts` y `js/pilotos/titan01-core.js` contienen **la misma** configuración
  (`TITAN01_CONFIG`); el `.js` es la compilación del `.ts`. Solo difieren en formato (`.25` vs `0.25`).
- `js/pilotos/titan-01.js` **sobrescribe** esa configuración con valores a escala del juego
  (`T1CFG`: maxHp 100, staggerThreshold 32, slashRadius 420…).
- **Base de diseño elegida:** `titan01.ts` para la estructura y las proporciones (es la fuente
  tipada y la más coherente), y los valores de juego de `titan-01.js` como referencia de balance.
  El radio de la Sobrecarga (420 en el web, que cubría la pantalla) se escaló a 30 m.
- `hitR()`, `dmgK()` y `footH()` (en `sr5.js`) mezclaban datos de los 4 pilotos con `if (CH === …)`.
  En Godot cada chasis tiene sus datos en su propio `.tres`.

## Cooperativo: arquitectura

```
Jugador (dispositivo) ─► MechaInput ─► MechaController (estados, armas, espada)
                                         │  take_damage() / report_hit()  ◄── único punto de daño
WaveDirector (horda) ─► Zombie ──────────┘
HUD (por jugador, player_index) · CameraRig (por mecha)
```
- **Entrada separada** (`MechaInput`): `device = -1` teclado/mouse, `0..n` un mando por jugador
  (lee solo ese mando). Ningún estado lee `Input` directamente.
- **Identidad**: `MechaController.player_index` + `chassis`. El HUD se asocia por `player_index`.
- **Mejoras por jugador**: `Upgrades` (UpgradeManager) en cada mecha; en red basta sincronizar
  `levels` (diccionario pequeño) y llamar `set_levels()`.
- **Local (siguiente)**: N mechas bajo `Players`, un `SubViewportContainer` por jugador con su
  cámara y su HUD (`player_index`). El WaveDirector ya elige al jugador más cercano y reparte cartas.
- **Red (después, escritorio)**: anfitrión autoritativo. Clientes envían su `MechaInput`
  (subclase que aplica lo recibido por RPC); el anfitrión simula zombis, proyectiles y daño.
  Se sincronizan: transform y estado del mecha, vida/energía, `levels` de mejoras, spawns del
  pool de zombis (id + posición) y eventos de impacto para FX/HUD. La página web no puede
  probar red (bloquea conexiones externas).

## Qué se resolvió con código y qué necesita assets

| Hecho con código / shaders / generación | Requiere assets externos |
|---|---|
| Los 4 chasis por piezas, mismo contrato de pivotes | Modelos finales de los mechas (Blender, `.glb` con los mismos nombres) |
| Zombis por piezas con animación procedural | **Zombis con esqueleto y animaciones** (caminar, correr, saltar, atacar, morir) |
| Shader de casco: paneles, desgaste, suciedad, residuos | Texturas PBR reales (ambientCG, Poly Haven) para mapas de normales y detalle |
| Estelas, chispas, ondas, manchas | Partículas con texturas (humo, fuego) |
| 16 sonidos provisionales sintetizados | Sonidos y música definitivos (mismos nombres en `audio/sfx/`) |
