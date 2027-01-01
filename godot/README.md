# Escuadrón Gaviota · Horda (Godot 4.7)

Acción de mechas en tercera persona contra hordas de zombis. **4 mechas** portados del
proyecto web (GV-3, SR-5, TITÁN-V, TITÁN-01), espadas con combos y especiales, mejoras entre
oleadas y base lista para cooperativo. Plan, mapa de portado y diseño cooperativo: `docs/PLAN_V2.md`.

**Estado:** las novedades de abajo son de las versiones 2 y 3; lo posterior está en `docs/PLAN_V3.md`. Diagnóstico de rendimiento y arquitectura: `docs/PLAN_V3.md`.

## Novedades v3 (estilo Gundam Breaker 4, ligero)
- **Ciudad industrial destruida** (sin rejilla de prototipo): asfalto con avenida, grietas y charcos,
  barreras jersey, edificios en ruinas con ventanas, plataformas de acero con franjas, contenedores,
  horizonte, escombros y farolas. Shaders procedurales sin texturas, iluminación de atardecer con ACES.
- **Mechas biselados**: todas las piezas con bisel real; el desgaste aparece en las aristas.
- **Combate GB4**: mantener F = pesado · F y mantener F = lanzador (malabares) · F F F y mantener F = remate en
  área · en el aire F combo aéreo y mantener F picado · seguir manteniendo = carga de nivel 1 y 2. Cancelar en boost, especial o disparo.
  Arquetipos: sable de haz, hojas gemelas, mandoble y alabarda.
- **Ruptura (BREAK!)**: barra por zombi. Al romperse queda aturdido, recibe ×daño y explota sobre la
  horda; suelta **piezas** o núcleos.
- **Build por piezas**: 7 ranuras (cabeza, torso, brazos, piernas, mochila, arma CC, arma a distancia),
  15 piezas con estadísticas, pasivas (misiles, ruptura, Burst, calor) y accesorios visuales.
- **Full Burst (V)**: con la barra llena, el mecha se eleva invulnerable, lanza 4 salvas de misiles
  teledirigidos con rayo y remata con una onda.
- **Optimización**: rejilla espacial, pools de efectos, rótulos y luces (máx. 4; 0 en web/móvil),
  mallas compartidas, MultiMesh, sombras de 4096 con 2 cortes, cámara estable a pocos FPS.
- **Controles de mando cambiados**: Y = pesado, L3 = transformar, Back = Burst, Start = hangar.

## Novedades v2
- **Hangar**: elige mecha al empezar (1-4) y cámbialo entre oleadas (H). Las mejoras se conservan.
- **Espada (F)**: combo propio de cada mecha, embestida al blanco, hit-stop, estela y cancelación con
  Quick Boost solo tras la ventana de cada golpe. **Especial (R)**: Barrena · Descarga estática ·
  Onda de tajo · Sobrecarga.
- **Zombis**: Enjambre (rápido, salta y trepa), Blindado (placas frontales que solo ceden a espada o
  golpes pesados; golpe en área), Escupidor (ácido en arco desde lejos).
- **Oleadas** con presupuesto de amenaza, pool de zombis, récord guardado y **cartas de mejora**
  (chasis, propulsores, armas, espada).
- **Realismo**: casco PBR procedural con desgaste de bordes, suciedad desde los pies y residuos de
  combate; giro e inercia según la masa; resorte de cámara en pisadas y aterrizajes.
- **Estabilidad**: cola de transiciones en la StateMachine, empuje con dueño (el bucle del propulsor
  ya no puede quedar sonando), entrada por jugador (`MechaInput`).

### Compatibilidad con v1
- Escenas y scripts existentes se mantienen. `take_damage()` ganó un 6.º parámetro opcional
  (`poise_multiplier`), así que las llamadas antiguas siguen funcionando.
- `MechaController.can_transform()` pasó a ser la propiedad `can_transform` (dato del chasis) más
  el método `can_transform_now()`: había que distinguir "este chasis se transforma" de "puede ahora".
- Los estados ya no llaman `Input.*` ni `set_thrust()`: usan `pressed()` y `thrust()` de `MechaState`
  (entrada por jugador y empuje que se libera solo). `set_thrust()` sigue existiendo por compatibilidad.
- El Visual del GV-3 ahora lo construye `ChassisBuilder` con los mismos nombres de pivotes.

## Abrir y jugar
1. Instala **Godot 4.7.1 estable** (también funciona en 4.4–4.6).
2. Administrador de proyectos → **Importar** → `project.godot`.
3. Pulsa **F5**. Clic en la ventana para capturar el mouse; **Esc** lo libera.

## Probar en el navegador
La versión web es el mismo proyecto exportado con Godot (renderizador Compatibility, sin hilos).
```
GODOT=/ruta/a/godot tools/web/build_web.sh   # regenera, prueba, exporta y empaqueta en build/artifact/
python -m http.server -d build/artifact 8080  # abrir http://localhost:8080
```
Requiere las plantillas de exportación de Godot 4.7.1 (Editor → Administrar plantillas de exportación).
`index.wasm` se publica en dos partes y `index.pck` como base64 (`index.pck.js`) porque el hosting
de páginas no sirve archivos de más de 32 MB ni la extensión `.pck`; `tools/web/shell.html` los reensambla.

## Controles
| Acción | Teclado / mouse | Joystick (Xbox) |
|---|---|---|
| Mover | W A S D | Stick izquierdo |
| Mirar | Mouse · flechas | Stick derecho |
| Saltar · propulsión (mantener en el aire) · ascender en caza | Espacio | A |
| Descender (caza) | Ctrl | LB |
| **Quick Boost** | Shift | B |
| **Transformar** robot ↔ caza | Q | Y |
| Ráfaga (brazo derecho) | Clic izquierdo | RT |
| Cañón pesado (brazo izquierdo) | Clic derecho | LT |
| **Espada** (combo) | F · botón lateral 1 | X |
| **Golpe pesado** (seguir manteniendo = carga) | Mantener F · botón lateral 1 | Y |
| **Especial** del mecha | R · botón lateral 2 | RB |
| Hangar · elegir carta | H · 1 2 3 4 | Back · cruceta |
| Fijar / soltar blanco | E · clic central | R3 |
| Liberar mouse | Esc | Start |
| Combos y comandos / depuración | F1 / F3 | Start → Combos y comandos |

Las teclas son **físicas** (funcionan igual en teclado español o inglés). Todas viven en
`autoloads/InputSetup.gd`; en código usa siempre sus constantes (`InputSetup.QUICK_BOOST`).

## Criterios de aceptación (pruébalos en el juego)
1. **Peso al caminar:** al soltar W el GV-3 frena en ~0,4 s y al invertir la dirección derrapa antes de girar. Cada pisada sacude levemente la cámara y levanta polvo.
2. **Quick Boost:** Shift + dirección recorre **~12 m en 0,3 s** (las líneas naranjas del suelo están cada 10 m). Se encadena pulsando de nuevo y en el aire te deja suspendido durante el dash.
3. **Transformación:** Q hace un giro de barril de 0,38 s y pasa a caza (~190 km/h en el HUD). Pulsar Shift durante el giro lo completa al instante y sales disparado. Q en el aire vuelve a robot.
4. **Hit-stop y sacudida:** el cañón (clic derecho) sobre el enemigo amarillo congela la imagen un instante, lo empuja varios metros, lo destella en blanco y muestra el daño en naranja. La ráfaga no congela: solo números blancos.
5. **Esquiva e indicador:** el enemigo rojo de la plataforma alta brilla antes de disparar. Un Quick Boost lateral en ese momento esquiva la bola; si te da, aparece un arco rojo en el HUD apuntando hacia él.
6. **Apuntado asistido:** al acercar la retícula a un enemigo aparecen corchetes naranjas y los disparos corrigen hasta 6°. Con E los corchetes pasan a rojo con un rombo giratorio y la cámara lo sigue con suavidad.
7. **Recuperación:** un impacto de la bola del disparador aturde al GV-3 (se inclina hacia atrás y pierde el control). Tras un instante, Shift cancela el aturdimiento (cuesta energía extra).

## Pruebas automáticas
```
godot --headless --path . res://tests/TestRunner.tscn
```
Simulan la entrada del jugador y miden: aceleración al caminar, distancia del Quick Boost,
salto y propulsión, transformación y vuelo, cancelación con boost, calor de la ráfaga,
hit-stop (y que el tiempo vuelva a 1,0), apuntado asistido, disparos enemigos y aturdimiento.
Pásalas antes de subir cambios a GitHub.

## Arquitectura
```
GameFeelManager (autoload) ◄── report_hit() ── Projectile ──► take_damage() ── DummyEnemy / GV-3
      │ trauma_requested ─► CameraRig (shake)          ▲
      │ impact_registered ─► HUD (números de daño)     │ Projectile.fire()
      │ player_damaged ────► HUD (indicador)       WeaponSystem (apuntado asistido)
      └ hit_stop() ─► Engine.time_scale                ▲
                                                   MechaController ── StateMachine ── 7 estados
```
- **Composición y señales:** ningún sistema conoce al HUD ni a la cámara. Todo golpe pasa por `GameFeelManager.report_hit()`.
- **Orden por tick (MechaController):** búfer de entrada → estado actual → `move_and_slide()` → aterrizaje → orientación → animación.
- **Búfer de entrada (0,14 s):** pulsar boost o transformar justo antes de que termine otra acción también cuenta.
- **Física interpolada:** activada en el proyecto, así que el movimiento se ve fluido a 120/144 Hz aunque la física corra a 60.
- **Proyectiles con barrido por raycast**, no `Area3D`: a 340 m/s un área atravesaría al enemigo entre dos ticks. Usan las mismas máscaras de `CollisionLayers`.

### Estados del GV-3 (`scripts/mecha/states/`)
| Estado | Entra con | Sale a |
|---|---|---|
| `Idle` / `Walk` | suelo | Airborne, QuickBoost, Transform |
| `Airborne` | salto, caída, coyote time 0,12 s | Idle/Walk al aterrizar, QuickBoost, Transform |
| `QuickBoost` | Shift (cancela cualquier estado) | estado neutro, otro boost, Transform |
| `Transform` | Q | FlightMode / Airborne; QuickBoost la completa |
| `FlightMode` | modo caza | Transform, QuickBoost |
| `Stagger` | daño acumulado ≥ 110 en 1,2 s | estado neutro; cancelable con boost tras 0,2 s |

## Ajustar sin programar
Selecciona el nodo en la escena y cambia los valores en el **Inspector** (todos son `@export`):
| Quiero cambiar… | Nodo | Propiedades |
|---|---|---|
| Velocidad y peso | `GV3` (MechaController) | grupo *Suelo* y *Aire* (`gravity_multiplier`) |
| Quick Boost | `GV3` | `boost_distance`, `boost_duration`, `boost_decay` |
| Vuelo | `GV3` | grupo *Modo caza* |
| Armas y asistencia | `GV3/WeaponSystem` | grupos *Primaria*, *Secundaria*, *Apuntado asistido* |
| Cámara | `GV3/CameraRig` | sensibilidad, FOV, distancia, shake |
| Hit-stop y trauma | `autoloads/GameFeelManager.gd` | grupo *Hit-stop* y *Trauma* |
| Enemigos | cada `Enemy_*` en Main | vida, poise, cadencia, velocidad del proyectil |

## Regenerar escenas
`Arena`, `GV3`, `DummyEnemy`, `HUD` y `Main` se generan con `tools/SceneBuilder.gd`.
Para cambios de **estructura** (piezas, arena, nodos), edita `SceneBuilder.gd` y vuelve a generar:
- Editor: abre `res://tools/BuildScenes.gd` → **Archivo → Ejecutar** (Ctrl+Shift+X).
- Consola: `godot --headless --path . -s res://tools/build_scenes_cli.gd`

⚠️ Regenerar **sobrescribe** los valores que cambiaste en el Inspector dentro de esas escenas.
Cuando el ajuste sea definitivo, cambia el valor por defecto en el script correspondiente.

## Audio
Los sonidos de `audio/sfx/` se mezclan con `tools/audio/mix_sfx.py` a partir de grabaciones CC0 (fuentes en `audio/CREDITOS.md`); `Nombre_2.wav`, `_3`… son variantes que `MechaAudio` alterna.
Para usar los tuyos, reemplaza el archivo manteniendo el nombre (`.wav` u `.ogg`) y regenera las escenas:
`SFX_Footstep`, `SFX_Landing`, `SFX_ThrusterLoop` (bucle), `SFX_QuickBoost`, `SFX_Transform`,
`SFX_ImpactMetal`, `SFX_FirePrimary`, `SFX_FireHeavy`, `SFX_EnemyShot`, `SFX_Explosion`.

## Reemplazar el GV-3 por el modelo de Blender
El nodo `Visual` puede cambiarse por un `.glb` sin tocar la lógica si conserva estos nombres:
- **Pivotes (animación procedural):** `Pelvis`, `Spine`, `Neck`, `Hip_L/R`, `Knee_L/R`, `Ankle_L/R`, `Shoulder_L/R`, `Elbow_L/R` (robot) y `Airframe` (caza), dentro de `RobotForm` y `JetForm`.
- **Anclajes:** `Muzzle_Primary`, `Muzzle_Secondary`, `JetMuzzle_L/R`, `ThrusterFX_L/R`, `JetThrusterFX_L/R`, `FootFX_L/R`, `CameraTarget`, `LockOnCenter`.

## Estructura
```
res://
├─ project.godot           física 60 ticks + interpolación, capas con nombre, autoloads
├─ autoloads/              InputSetup (controles) · GameFeelManager (hit-stop, trauma, señales)
├─ scripts/
│  ├─ core/                CollisionLayers (capas y máscaras)
│  ├─ mecha/               MechaController, StateMachine, MechaState
│  │  └─ states/           Idle, Walk, Airborne, QuickBoost, Transform, FlightMode, Stagger
│  ├─ camera/              CameraRig
│  ├─ combat/              WeaponSystem, Projectile
│  ├─ enemies/             DummyEnemy (estático, patrulla, disparador)
│  ├─ fx/                  FX (destellos, chispas, polvo, explosiones, residuos)
│  ├─ data/                ChassisData, MeleeData, MeleeStep, ZombieData, UpgradeData, WaveData, StatBlock
│  ├─ player/              MechaInput (entrada por jugador)
│  ├─ zombies/             Zombie, WaveDirector
│  ├─ progression/         UpgradeManager
│  ├─ mecha/chassis/       ChassisBuilder (4 chasis por piezas)
│  └─ ui/                  HUD
├─ scenes/                 Main · arena/ · mecha/ · enemies/ · ui/   (generadas)
├─ data/                  chasis, espadas, zombis, mejoras y oleadas (.tres, los genera DataBuilder)
├─ docs/PLAN_V2.md        plan técnico, mapa de portado web → Godot, cooperativo, assets
├─ art/                    shader de casco de mecha, materiales de prototipo y enemigos
├─ audio/sfx/              sonidos (reemplazables)
├─ tests/                  TestRunner (pruebas automáticas)
└─ tools/                  SceneBuilder, BuildScenes, build_scenes_cli, audio/mix_sfx.py, film_transform (video con sonido)
```

## Capas de colisión (`scripts/core/CollisionLayers.gd`)
| Nodo | Capa | Detecta |
|---|---|---|
| Arena (CSG) | 1 Escenario | — |
| GV-3 | 2 Jugador | 1, 3 |
| SpringArm de la cámara | — | **solo** 1 |
| DummyEnemy | 3 Enemigos | 1, 2, 3 |
| Proyectil del jugador (raycast) | 4 | 1, 3 |
| Proyectil enemigo (raycast) | 5 | 1, 2 |
| Rayo de apuntado | — | 1, 3 |

## Siguientes pasos sugeridos
- Modelo del GV-3 en Blender respetando el contrato de nombres.
- Sonidos definitivos y mezcla con buses (SFX, música).
- Enemigos con IA real (navegación con `NavigationAgent3D`) y un jefe con fases.
- Un primer mapa con identidad propia a partir de la arena de pruebas.
