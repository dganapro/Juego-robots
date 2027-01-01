# v3 · Estilo Gundam Breaker 4, ligero

Este documento cubre el diagnóstico de peso y rendimiento, la arquitectura nueva y el estado de las pruebas.
Base: v2.1 (horda, 4 chasis, espadas, mejoras, táctil).

## 1. Diagnóstico de peso y rendimiento (antes → después)

| # | Problema (v2.1) | Coste | Solución v3 | Archivo |
|---|---|---|---|---|
| 1 | Cada zombi recorría el grupo `enemies` en cada tick para separarse | O(n²) y un Array nuevo por zombi y tick | `EnemyRegistry`: una lista por tick y una rejilla de 8 m. La separación se recalcula 1 de cada 3 ticks y solo mira los vecinos | `scripts/core/EnemyRegistry.gd`, `Zombie.gd` |
| 2 | Raycast de esquiva por zombi en cada tick | 36 raycasts por tick | Escalonado: 1 de cada 3 ticks, con la normal en caché | `Zombie.gd` |
| 3 | Cada zombi creaba unas 25 `BoxMesh` propias | Cientos de mallas únicas y VRAM | `BevelMesh.box()` en caché: todo el pool comparte las mallas. Un material de piel por tipo | `BevelMesh.gd`, `Zombie.gd` |
| 4 | Destello de daño con un `Tween` nuevo por golpe | Asignaciones en horda | Temporizador en el tick | `Zombie.gd` |
| 5 | Cada efecto creaba `CPUParticles3D`, `QuadMesh`, `Gradient`, `Curve` y una `OmniLight3D` | Picos de memoria. Las luces dinámicas son lo más caro | Pool de 48 emisores, mallas y curvas compartidas, **máx. 4 luces** (0 en web y móvil), manchas y ondas en pool | `scripts/fx/FX.gd` |
| 6 | Cada proyectil creaba su material y su malla, y una luz si era pesado o esfera | 11 materiales/s por arma | Caché por color y tamaño; luz solo en pesados y nunca en calidad baja; `PhysicsRayQueryParameters3D` reutilizado | `Projectile.gd` |
| 7 | `MeleeSystem` y `SlashWave` creaban la forma y la consulta en cada tick activo | Asignaciones por golpe | Forma y consulta en caché | `MeleeSystem.gd`, `SlashWave.gd` |
| 8 | `WeaponSystem._update_aim` recorría `enemies` en cada tick | O(n) por tick | Re-búsqueda a 10 Hz con `EnemyRegistry`; raycast de apuntado reutilizado | `WeaponSystem.gd` |
| 9 | `find_child("FootFX")` en cada paso y `set_shader_parameter` × materiales en cada tick | Búsqueda en el árbol | Pies en caché; `ground_ref` solo si la altura cambia > 5 cm | `MechaController.gd` |
| 10 | HUD: un `Label` nuevo por número de daño | Nodos creados y destruidos sin parar | Pool de 40 rótulos | `HUD.gd` |
| 11 | Arena CSG (se recalcula al cargar) y sombra direccional de 8192 con 4 cortes | Carga lenta y GPU | `StaticBody3D` + `BoxShape3D` + mallas compartidas + `MultiMeshInstance3D` (horizonte, escombros, farolas, cráteres). Sombra de 4096 (2048 en móvil), 2 cortes, 180 m | `tools/ArenaBuilder.gd`, `project.godot` |
| 12 | Resorte de la cámara (Euler explícito) divergía con pocos FPS | Cámara bajo el suelo en móvil o web lento | Sub-pasos de ≤ 1/120 s y límite de 2,5 m | `CameraRig.gd` |
| 13 | Recursos sin uso | — | Eliminados `art/prototype/` (shader de rejilla y 5 materiales) y `art/gv3/` (7 materiales sustituidos por `ChassisBuilder`) | — |

**Peso del build web.**
- El motor (`index.wasm` ≈ 37,7 MB sin comprimir) es casi todo el peso.
- El `.pck` del juego pesa menos de 1 MB: todo es procedural (sin texturas ni modelos) y el audio se importa comprimido (QOA).
- GitHub Pages sirve el wasm con gzip, unos 9 MB de transferencia.
- Siguiente ahorro posible: una plantilla web propia (`scons platform=web target=template_release optimize=size disable_3d_physics=no module_text_server_adv_enabled=no module_text_server_fb_enabled=yes` y quitar módulos sin uso: webrtc, webxr, openxr, navigation 2D, etc.). Bajaría el wasm unos 8 a 12 MB. Exige compilar Emscripten; no está incluido.

**Calidad automática.**
- Web: `FX.lights_enabled = false`.
- Táctil (`TouchControls`):
  - escala 3D al 0,7, sin MSAA;
  - 24 zombis como máximo;
  - `FX.set_low_quality(true)`: sin luces de destello y 60 % de partículas.
- El SSAO del `Environment` solo actúa en Forward+. Compatibility (web) lo ignora sin coste.

## 2. Arquitectura v3

```
scripts/core/BevelMesh.gd        Cajas biseladas en caché (COLOR rojo = arista → desgaste en shaders)
scripts/core/EnemyRegistry.gd    Lista de enemigos por tick + rejilla espacial
tools/ArenaBuilder.gd            Ciudad industrial destruida (mismas colisiones y spawns que v2)
art/env/*.gdshader               Asfalto (líneas viales, grietas, charcos), hormigón (juntas, manchas, ventanas), acero (nervios, óxido, peligro)
art/zombie/zombie_skin.gdshader  Piel moteada con venas emisivas que pulsan
art/mecha/mecha_hull.gdshader    Desgaste en los biseles reales (antes: atlas UV de BoxMesh)

scripts/data/MeleeStep.gd        + launch, self_launch, break_damage, aoe_radius, wave_distance, plunge_speed, burst_gain
scripts/data/MeleeData.gd        + archetype, heavy/launcher/finisher/aerial_combo/plunge/charged, niveles de carga, dual_wield, axe_head
scripts/data/PartData.gd         Pieza: ranura, rareza, stats ("%" = MULTIPLY), accesorio visual
scripts/data/ZombieData.gd       + break_gauge, break_stun, break_damage_taken, break_aoe_*, *_drop_chance

scripts/combat/MeleeSystem.gd    resolve(kind) → golpe según contexto, area_hit, plunge_impact, charge_changed, hit_landed
scripts/mecha/states/MeleeAttack.gd  carga (nivel 0–2), combo aéreo, picado, cancelaciones (boost, especial, DISPARO)
scripts/mecha/states/FullBurst.gd    4 salvas de misiles teledirigidos + rayo + onda final, invulnerable
scripts/combat/Projectile.gd     + misiles (homing_target, turn_rate)
scripts/combat/WeaponSystem.gd   + missile_count (salva con el cañón), heat_mult

scripts/build/BuildManager.gd    7 ranuras, equipado automático por rareza, reciclado en barra Burst, accesorios
scripts/build/PartPickup.gd      Botín con imán (pieza o núcleo)
MechaController.rebuild_modifiers()  ÚNICA vía: clear → Upgrades.contribute → Build.contribute → recompute
```

### Controles nuevos

| Acción | Teclado | Mando | Táctil |
|---|---|---|---|
| Golpe pesado (seguir manteniendo = carga) | Mantener F | Y | PESADO |
| Full Burst | V | Back/Select | BURST (aparece con la barra llena) |
| Transformar | Q | L3 (antes Y) | TRANSF. |
| Hangar | H | Start (antes Back) | HANGAR |

### Árbol de golpes (por chasis, en `DataBuilder._heavy_tree`)

| Entrada | Golpe | Efecto |
|---|---|---|
| F ×N | combo | Combo base de cada arma (se conserva de v2) |
| Mantener F | pesado | Ruptura alta |
| F → mantener F | lanzador | Eleva al zombi (malabares) y el mecha sube detrás |
| F F F → mantener F | remate | Golpe en área, gran ruptura |
| En el aire: F | aéreo I-II-III | El mecha queda suspendido |
| En el aire: mantener F | picado | Caída vertical con explosión en área |
| Seguir manteniendo F | cargado | Nivel 1 a 0,45 s, nivel 2 a 1,0 s: ×1,6 / ×2,5 de daño, giro, onda de tajo e invulnerabilidad en el nivel 2 |

Arquetipos:
- GV-3: sable de haz (equilibrado).
- SR-5: hojas gemelas (rápidas, poco hit-stop, segunda hoja visible).
- TITÁN-V: mandoble (lento, ×2,9 de carga, más sacudida).
- TITÁN-01: alabarda (alcance de 13 m, cabeza de hacha).

### Bucle de ruptura

Romper → pieza → build más fuerte → arrasar la siguiente oleada.

| Zombi | Barra | Al romperse | Botín |
|---|---|---|---|
| Enjambre | 45 | Aturdido | 3 % pieza, 12 % núcleo |
| Escupidor | 110 | Revienta el saco de ácido y daña a los zombis cercanos (11 m) | 30 % pieza, 40 % núcleo |
| Blindado | 520 | Pierde las placas, queda aturdido 3 s con ×2 de daño y explota sobre los zombis cercanos (14 m) | 85 % pieza (más raras), núcleo seguro |

- La espada rompe con `break_damage`; los disparos rompen al 35 % de su daño.
- El núcleo repara un 8 % del blindaje, da 30 de energía y +10 de Burst.

### Barra de Full Burst

- Se llena con los impactos cuerpo a cuerpo (`burst_gain` de cada golpe, ×1,5 si rompe), con la onda de tajo y con las piezas recicladas.
- Las piezas y mejoras `burst_gain_mult` aceleran la carga; `burst_missiles` añade misiles a cada salva.

## 3. Compatibilidad

- `take_damage` mantiene sus 6 parámetros. Zombie acepta un 7.º opcional (`break_damage`).
- Las capas de colisión, los grupos y las señales de v2 no cambian.
- Los modificadores ahora se reconstruyen desde cero (mejoras + piezas). Los porcentajes se suman: +15 % de mejora y +12 % de pieza dan ×1,27, sin efecto bola de nieve.

## 4. Pruebas

Ejecutar `godot --headless --path . res://tests/TestRunner.tscn`: **26 de 26**. Son las 20 de v2 más 6 nuevas:
- pesado, lanzador y remate;
- carga de nivel 2;
- combo aéreo y picado;
- malabares y ruptura con botín;
- piezas (estadísticas, misiles, reciclado, convivencia con mejoras, imán);
- Full Burst.

Capturas: `xvfb-run godot --path . --rendering-driver opengl3 res://tests/Capture.tscn`.

---

# v3.1 · Transformaciones de los 4 chasis y pulido visual y jugable

## Transformación y habilidades por forma

Q (L3 en mando, TRANSF. en táctil) alterna entre robot y vehículo. R usa la habilidad de la forma actual.

| Chasis | Vehículo | Habilidad en robot | Habilidad en vehículo |
|---|---|---|---|
| GV-3 | Caza (vuela) + Guardián (C, o LB+Q, o botón GUARDIÁN) | Barrena | **Cañón de riel**: rayo perforante de 220 m |
| SR-5 | Moto de asalto | Descarga estática | **Esquiva relámpago**: embestida eléctrica invulnerable |
| TITÁN-V | Transporte blindado de 6 ruedas | Onda de tajo | **Derrape**: trompo de 360° en dos pasadas |
| TITÁN-01 | Acorazado terrestre sobre orugas | Sobrecarga | **Cañón de tormenta**: 10 pulsos en un cono de 30° |

Las habilidades de vehículo vienen de la web (`juego-robots`). Los vehículos de tierra:
- tienen conducción tipo arcade relativa a la cámara, con giro limitado y agarre lateral (derrape);
- frenan con Ctrl/LB (freno de mano), usan Shift como turbo y saltan con Espacio;
- **atropellan zombis** según su velocidad y masa.

## Archivos tocados en v3.1

| Archivo | Cambio |
|---|---|
| `scripts/data/ChassisData.gd` | Enums `Vehicle` y `VehicleSpecial`; datos del vehículo y de su habilidad; `vehicle_flies()` |
| `scripts/mecha/MechaController.gd` | `Mode.GUARDIAN`; `is_vehicle()`, `is_flying_form()`, `is_ground_vehicle()` y `next_mode()`; estadísticas de vehículo de tierra; rumbo controlado por el vehículo; ruedas animadas; pose de Guardián |
| `scripts/mecha/MechaState.gd` | `try_transform()` (también Guardián) y `try_vehicle_special()`; `neutral_state` → `VehicleMode` |
| `scripts/mecha/states/VehicleMode.gd` (nuevo) | Conducción, freno de mano, salto, turbo y atropello |
| `scripts/combat/VehicleAbility.gd` (nuevo) | Las 4 habilidades de vehículo; `overrides_movement()` |
| `scripts/mecha/states/{FlightMode,Transform,QuickBoost,Stagger,MeleeAttack}.gd` | Modos genéricos; Guardián; turbo en tierra; cancelación en Full Burst; el golpe aéreo persigue al enemigo lanzado |
| `scripts/mecha/chassis/ChassisBuilder.gd` | Moto, transporte y acorazado. Detalle de Mobile Suit para los 4 (careta, ceja, mejillas, tomas del pecho, escotilla, faldones, núcleo y verniers de la mochila). Costuras de energía y contorno por material |
| `art/mecha/mecha_hull.gdshader` | Rugosidad y metal por panel; costuras de energía que pulsan; contorno (rim) |
| `scripts/build/BuildManager.gd` | Los accesorios usan el shader de casco (biseles, paneles, energía) |
| `scripts/build/PartPickup.gd` | Fragmentos de núcleo (`SHARD`); columna de luz sin luz real para piezas raras y épicas; destello al recoger |
| `autoloads/GameFeelManager.gd` | Cadena de rupturas (`current_break_chain()`, ventana de 6 s) |
| `scripts/zombies/Zombie.gd` | Anillo de aturdido/roto (malla compartida); pulso naranja al estar roto; estallido de fragmentos; botín que mejora con la cadena |
| `art/zombie/zombie_skin.gdshader` | Contorno teñido por tipo (lectura en la horda) |
| `scripts/combat/MeleeSystem.gd` | Hit-stop y sacudida que crecen con la cadena (tope +35 %); empujón de cámara direccional; FOV en lanzador, remate, cargado y picado |
| `art/env/{concrete,steel,asphalt}.gdshader` | Oclusión de contacto con el suelo, aristas más definidas, rozaduras, huellas y manchas de aceite |
| `tools/ArenaBuilder.gd` | Niebla de altura, más contraste sol/ambiente, bordillos con MultiMesh |
| `scripts/fx/FX.gd` | `beam()` en pool de 6 |
| `scripts/ui/HUD.gd`, `TouchControls.gd`, `autoloads/InputSetup.gd`, `scripts/player/MechaInput.gd` | Nombre de la forma; habilidad del vehículo en el panel; «BREAK ×N»; botón GUARDIÁN; acción `guardian` (C) |
| `tools/DataBuilder.gd`, `tools/SceneBuilder.gd` | Datos de vehículos; nodos `VehicleMode` y `VehicleAbility` |

Rendimiento:
- Sin texturas ni luces nuevas.
- Mallas y materiales compartidos (anillo, columna, rayo), un solo nodo de anillo por zombi del pool y consultas de física reutilizadas.

## Pruebas

`godot --headless --path . res://tests/TestRunner.tscn` → **28 de 28**. Las 2 nuevas:
- los 4 vehículos se transforman, se mueven, usan su habilidad y vuelven a robot;
- el Guardián del GV-3 vuela, usa la espada y vuelve a robot.

Al tocar estos sistemas, conviene revisar en particular:
- Cancelación controlada.
- Transformación a caza.
- Ruptura.
- Piezas.
- Full Burst.
- Estrés.

---

# v3.2 · HUD limpio, siluetas de vehículos y lectura en horda

## Archivos modificados

| Archivo | Cambio |
|---|---|
| `scripts/ui/HUD.gd` | Distribución de la pantalla: arriba-izq. forma; arriba-der. horda; abajo-izq. AP/EN/BURST; **abajo-der. ARSENAL** (chip de tecla CLIC/RT, CLIC D/LT, R/RB + nombre + barra para ráfaga, cañón y habilidad de la forma ACTUAL); derecha-centro combo y **BREAK ×N**; **izquierda-centro botín** (3 avisos apilados con fondo y borde de rareza); abajo-centro **una línea de ayuda contextual** (según forma y dispositivo; 7 s y se desvanece; F1 abre un panel de controles de 3 columnas). Se quitan la ayuda de 2 líneas de 14 px, el cartel central «¡BREAK!» y el aviso de pieza sobre las barras. Los números de daño son más pequeños y en hordas de más de 18 solo se muestran los fuertes. Máx. 2 rótulos «BREAK» flotantes a la vez. La fila R solo toca nodos si su texto cambia. Barras finas propias (`HudBar`): ProgressBar imponía ~24 px de alto y tapaba el texto |
| `scripts/ui/TouchControls.gd` | El botón de especial lleva el nombre corto de la habilidad de la forma actual y su anillo de recarga sirve también para la habilidad del vehículo; el botón de transformar dice a qué forma pasa (MOTO, ROBOT…) |
| `scripts/mecha/chassis/ChassisBuilder.gd` | Siluetas rehechas. **Caza**: morro en 2 tramos, delta con LERX, canards, derivas en V, toberas con anillo. **Moto**: más ancha (neumático trasero gordo, carenado y flancos, manillar con puños, vainas con cañones, barra de luz y toberas dobles). **Transporte**: cabina baja + módulo de carga alto, 6 ruedas con guardabarros, rejillas, pilotos y torreta remota pequeña. **Acorazado**: bajo y ancho (6,8 m), orugas con eslabones, faldones inclinados, cuña con espolón, una torreta grande con 2 cañones largos y un puente pequeño detrás |
| `scripts/mecha/states/FlightMode.gd` | Guardián: vuelo bajo estable; mantiene la altura al soltar subir/bajar, entre 2,5 y 14 m sobre el suelo (raycast cada 6 ticks) |
| `scripts/mecha/states/VehicleMode.gd` | Polvo del derrape (deslizamiento lateral o trompo) cada 0,12 s como máximo y una sacudida leve según la masa |
| `scripts/zombies/Zombie.gd` | Anillo: los rotos siempre; los aturdidos solo si no son enjambre. Contorno del enjambre más suave (0,22) |
| `scripts/build/PartPickup.gd` | Máx. 4 columnas de luz a la vez (las épicas siempre) y más transparentes |
| `scripts/camera/CameraRig.gd` | Empujes de cámara limitados (velocidad máx. 9 y ×0,45 si llegan con menos de 60 ms de separación); FOV entre −12° y +12°; la sacudida rinde menos cuanto más alta está |
| `scripts/fx/FX.gd` | Las partículas bajan al 70 % con más de 20 zombis y al 50 % con más de 32 (usa la lista en caché de `EnemyRegistry`) |
| `tests/test_runner.gd` | Test nuevo de HUD (botín apilado, BREAK ×N sin cartel, ayuda contextual, fila R por forma, tope de columnas). El test del Guardián comprueba también que mantiene la altura |
| `tests/capture.gd` | Capturas de cada vehículo en marcha visto desde atrás y del HUD con botín y cadena |

Peso y rendimiento: 0 texturas y 0 luces nuevas. Todo reutiliza mallas y materiales en caché. Las siluetas añaden unas decenas de cajas biseladas compartidas por vehículo (solo visibles en forma vehículo).

## Pruebas

`godot --headless --path . res://tests/TestRunner.tscn` → **29 de 29**.

Al tocar cada sistema, conviene revisar:

| Si tocas… | Revisa |
|---|---|
| HUD | «HUD v3.2», «Controles táctiles», «Hangar» |
| Vehículos | «Vehículos: los 4 se transforman…», «GV-3 Guardián» |
| Cámara/FX | «Estrés» y el visual con `tests/Capture.tscn` |

---

# v3.3 · Modelos .glb modulares con fallback procedural

Guía de carpetas, sockets y flujo de trabajo: `docs/MODELOS_GLB.md`.

| Archivo | Cambio |
|---|---|
| `scripts/core/ModelLibrary.gd` (nuevo) | Rutas por `model_set`/slot y caché, que también recuerda las ausencias. `instantiate_visual()` y `sanitize()` quitan colisiones, cuerpos, luces, cámaras y animadores. Cambia materiales por rol al material compartido, aplica culling por distancia y quita sombras a piezas pequeñas. Además: sockets, `xform_to` y el interruptor `enabled` |
| `scripts/data/ChassisData.gd` | `model_set` |
| `scripts/data/PartData.gd` | `model_path`, `socket`, `model_offset`, `model_rotation_deg`, `mirror_pair` |
| `scripts/mecha/chassis/ChassisBuilder.gd` | `_apply_models()`: cada pieza `.glb` sustituye a las mallas procedurales de su pivote; espeja la `_l` si falta la `_r`; añade `vehicle.glb` al Airframe; alinea los sockets. `restyle()` también recolorea los materiales por superficie |
| `scripts/build/BuildManager.gd` | `_glb_pieces()`: accesorios desde `.glb` (materiales por rol con el tinte de la pieza, opción espejada). Si no hay modelo, usa el accesorio procedural |
| `scripts/mecha/MechaController.gd` | En `_ready` reconstruye el Visual con modelos si hay `model_set`; `_bind_visual` también recoge los materiales por superficie (residuos y suelo) |
| `tools/SceneBuilder.gd` | La escena se guarda con el Visual procedural, sin dependencias `.glb` |
| `tools/DataBuilder.gd` | GV-3 con `model_set = &"gv3"` (piloto); «Escudo de antebrazo» con `parts/shield_kite.glb`; `_part_model()` |
| `tools/make_sample_models.gd` (nuevo) | Genera los `.glb` de muestra con `GLTFDocument` (una superficie por rol, `COLOR` en biseles, sockets) |
| `project.godot` | `[importer_defaults]` para escenas: LOD y mallas de sombra sí; animación y bake de luz no |
| `tests/test_runner.gd` | Test «Modelos .glb…». El test de piezas parte de una build limpia (el botín aleatorio de pruebas anteriores podía equipar piezas) |

Peso: los 3 `.glb` de muestra pesan unos 180 KB de fuente; al exportar solo va la versión importada y comprimida.

Pruebas: **30 de 30**. Si tocas modelos, revisa «Modelos .glb…», «Chasis: los 4 se aplican…», «Vehículos…» y «Piezas…».

---

# v3.4 · Menú de pausa con ajustes, IGNIS-01 «Brasa» y combos más fluidos

## Plan por archivos

| Archivo | Cambio |
|---|---|
| `autoloads/Settings.gd` (nuevo, autoload) | Ajustes que se aplican al instante y se guardan en `user://settings.cfg`. **Pantalla**: completa (escritorio), V-Sync, escala 3D 50–100 %, límite de FPS 30/60/120. **Gráficos**: preajuste Bajo/Medio/Alto (atlas de sombras 1024/2048/4096, sol sin sombra en Bajo, cortes, SSAO, glow, niebla de altura, MSAA y partículas/luces de FX) y modelos `.glb` (`ModelLibrary.enabled`). **Audio**: crea los buses `SFX` y `Ambient` y aplica los volúmenes de Master/SFX/Ambiente. **Controles**: sensibilidad de ratón y mando, invertir Y, ayudas y controles táctiles. Señal `changed`. Web y táctil arrancan en Medio con escala 0,8 |
| `scripts/ui/PauseMenu.gd` (nuevo) | Menú con Esc/P/Start/botón II que pausa el árbol y libera el ratón. Páginas **Pausa** (Reanudar, Ajustes, Build, Reiniciar oleada, Hangar —solo entre oleadas—, Salir —oculto en web—), **Ajustes** (4 pestañas) y **Build** (piezas por ranura con color de rareza, totales, mejoras de oleada y récord de cadena). Navegable con ratón, táctil y mando. Esc dentro de una subpágina vuelve a la principal |
| `autoloads/InputSetup.gd` | Acción `pause` (Esc, P, Start). `toggle_mouse` pasa a F2. El hangar con mando se abre desde la pausa. `pick_5` (tecla 5) para el 5.º chasis |
| `scripts/camera/CameraRig.gd` | Sensibilidad e inversión desde Settings; `capture_mouse()` público; no recaptura el ratón con el juego en pausa |
| `scripts/ui/TouchControls.gd` | Botón **II** (pausa); respeta «Controles táctiles». La escala 3D y la calidad las lleva Settings |
| `scripts/ui/HUD.gd` | La ayuda respeta «Mostrar ayudas». Cadena BREAK con su recompensa («botín +40 % · fragmentos ×5»). El hangar indica las piezas que se conservan (N/7). Picks 1–5. La línea de vuelo solo menciona el Guardián si el chasis lo tiene |
| `scripts/zombies/WaveDirector.gd` | `restart_wave()`: retira la horda, repara a los jugadores y repite la oleada tras 2 s |
| `autoloads/GameFeelManager.gd` | `best_break_chain` y `break_loot_bonus()` |
| `scripts/data/ChassisData.gd` | `Style.IGNIS`, `Vehicle.METEOR` (vuela), `VehicleSpecial.METEOR_STRIKE` |
| `scripts/data/MeleeData.gd` | `Special.ERUPTION`, `Archetype.FISTS` |
| `scripts/mecha/chassis/ChassisBuilder.gd` | `_build_ignis()`: luchador original (cintura estrecha, guanteletes con nudilleras, cresta en V con cuerno, aletas ígneas en hombros y pantorrillas, halo de 5 álabes de energía). `_build_meteor()`: proyectil blindado con puño-ariete y alas de llama |
| `scripts/combat/MeleeSystem.gd` | Puños de llama para FISTS (sin hoja); `eruption()`; `had_contact()` |
| `scripts/mecha/states/MeleeAttack.gd` | ERUPCIÓN (embestida invulnerable y explosión al final). **Fluidez**: ligero tras pesado/remate/cargado/picado reinicia el combo al 40 % de la recuperación; si el golpe conectó, se puede cancelar a la mitad de su fase activa |
| `scripts/mecha/MechaController.gd` | Búfer largo de 0,24 s para ligero, pesado, especial y Burst |
| `scripts/combat/VehicleAbility.gd` | IMPACTO METEORO: embestida ígnea hacia la mira y explosión en área |
| `tools/DataBuilder.gd` | Datos del IGNIS-01: combo de 5 golpes (jab, directo, gancho, patada giratoria y uppercut que lanza), árbol pesado, Erupción, meteoro y `model_set = &"ignis01"` |
| `art/models/ignis01/LEEME.md` | Carpeta lista para sus `.glb`; vacía = 100 % procedural |
| `tools/SceneBuilder.gd` | Nodo `PauseMenu` en Main; los audios van a los buses SFX o Ambient |
| `scripts/zombies/Zombie.gd` | La voz de los zombis va al bus SFX |
| `project.godot` | Autoload `Settings` |
| `tests/test_runner.gd` | 4 tests nuevos (pausa, ajustes, IGNIS-01, fluidez de combos). Los tests de chasis, especiales, vehículos y estrés incluyen el 5.º chasis |
| `tests/capture.gd` | Capturas del IGNIS-01 (robot y meteoro) y del menú de pausa |

Peso: 0 texturas y 0 luces nuevas. El IGNIS-01 es procedural con materiales compartidos. El menú se construye por código con controles estándar de Godot.

## Pruebas

**34 de 34.** Si tocas estos sistemas, revisa:

| Si tocas… | Revisa |
|---|---|
| Pausa | «Pausa…», «Ajustes…», «HUD v3.2» |
| IGNIS-01 | «IGNIS-01…», «Chasis: los 5…», «Especiales de los 5…», «Vehículos: los 5…» |
| Combos | «Combos GB4…», «GB4: pesado…», «GB4: golpe pesado cargado…», «Cancelación…» |

## Vertical slice · Etapa 1 — Métricas de partida

- Nuevo `MatchStats` (hijo de `Main`): tiempo por oleada, golpes más usados, muertes, bajas, daño, formas y chasis. Resumen al terminar y al cerrar la ventana. Detalle en `docs/METRICAS.md`.
- Nueva página **Pausa → Estadísticas** con «Copiar resumen».
- Única señal nueva: `MeleeSystem.attack_started(label)`. Sin cambios en firmas, capas, `EnemyRegistry` ni pools.
- CI: `.github/workflows/godot-tests.yml` corre las 36 pruebas en headless en cada push o PR.
- Pruebas: 34 → 36 (`Métricas: golpes por tipo…`, `Métricas: al terminar guarda…`).

| Si tocas… | Revisa |
|---|---|
| Métricas / pausa | «Métricas: …», «Pausa…» |

## Vertical slice · Etapa 2 — Pulido del GV-3 (golpes, cámara y lectura)

Sin chasis, modos ni sistemas nuevos. Sin luces dinámicas nuevas; el `.pck` solo cambia por código y por el `.glb` de muestra de la mochila. Firmas, capas, señales, pools y `EnemyRegistry` quedan iguales.

| Archivo | Qué corrige |
|---|---|
| `scripts/combat/MeleeSystem.gd` | Tabla `FEEL` por tipo de golpe (hit-stop, sacudida, empujón y FOV): el ligero casi no sacude; remate y cargado congelan más y acercan la cámara; el lanzador la eleva. La estela se interpola en arco (≤ 14° entre muestras) y se dibuja solo en la mitad exterior de la hoja: el corte cargado ya no forma un plano/disco que tape al GV-3. |
| `scripts/mecha/states/MeleeAttack.gd` | El ligero en el último golpe reinicia el combo a media recuperación. Una segunda pulsación durante un golpe pasa al siguiente en vez de perderse. Un aéreo que toca suelo devuelve el control sin recuperación. |
| `autoloads/GameFeelManager.gd` | Tope de 0,16 s por hit-stop y presupuesto de 0,38 s por segundo: una ráfaga de golpes en la horda ya no traba el juego. |
| `scripts/camera/CameraRig.gd` | Colisión propia con barrido esférico (r 0,7 m) en vez del rayo del SpringArm. El hombro se recoge contra muros laterales; la retracción es inmediata y la vuelta suave. Con la cámara encajonada se recorta la sacudida y el FOV (`obstruction`). |
| `scripts/combat/WeaponSystem.gd` | Retroceso de cámara en el cañón y micro-retroceso en la ráfaga (solo en robot). |
| `scripts/mecha/MechaController.gd`, `scripts/mecha/chassis/ChassisBuilder.gd` | Llamas de la mochila con ancho proporcional al empuje y emisión 3,2 (antes eran discos blancos con poco empuje). Toberas con material `joint`, sin costuras de energía. |
| `tools/make_sample_models.gd` → `art/models/gv3/backpack.glb` | Boca de tobera oscura con núcleo pequeño (antes, dos discos `glow` de 0,3 m). |
| `tools/ArenaBuilder.gd` | Niebla de altura a la mitad (lavaba a los zombis). Franja de peligro en el borde superior de las coberturas bajas y zócalo oscuro al pie de las altas: 2 MultiMesh, sin colisión ni luces. |
| `art/zombie/zombie_skin.gdshader`, `scripts/zombies/Zombie.gd`, `tools/DataBuilder.gd` | Contorno fresnel emisivo por tipo, pieles más frías u oscuras que el entorno cálido, y parpadeo de aviso al 70 % de la barra de ruptura. |
| `scripts/build/PartPickup.gd` | Columna de botín más gruesa y con pulso; se apaga al imantarse. |
| `scripts/ui/HUD.gd` | Con un combo vivo, la ayuda y el feed de botín bajan a segundo plano. El texto de bonificación de BREAK es más grande. |
| `scripts/ui/TouchControls.gd` | Botones secundarios atenuados y BURST listo con pulso. Las nuevas `layout_for()` y `overlapping_buttons()` permiten verificar el diseño en varias resoluciones. |

**Pruebas:** 36 → 42 («Golpes: perfil…», «Hit-stop: tope…», «Combo: el ligero…», «Cámara: contra un edificio…», «Estela…», «Lectura…»).

**Cómo probar en `Main.tscn` (F6):**
- Combo: machaca el ligero; el combo de 3 debe reiniciarse sin cortes.
- Golpes: compara un ligero, un pesado (mantén F 0,3 s) y un cargado (mantén F 1 s). Cada uno debe congelar y sacudir distinto.
- Cámara: pégate de espaldas a un edificio y gira. La cámara no entra en el muro y vuelve suave al salir.
- Arena: los bordes de cobertura llevan franja amarilla. Los zombis a punto de romperse parpadean.
- Pruebas: `res://tests/TestRunner.tscn` (F6) debe terminar con «Fallos: 0 de 42».

## Etapa 3 — Armas con retroceso, salva aérea + Temperatura y vehículo espectacular

Sin cambios en firmas, capas, `EnemyRegistry`, pools existentes ni en el límite de luces: no hay luces nuevas y en web siguen apagadas. El pool nuevo de cintas es de 8 mallas sin luz.

### Controles nuevos
| Acción | Teclado | Mando | Táctil |
|---|---|---|---|
| Salva aérea (con Temperatura ≥ 75 %: **purga térmica**) | **X** | **Cruceta ↑** (entre oleadas, con el hangar abierto, sigue eligiendo carta 2) | Botón **SALVA/PURGA** (late en naranja en zona de purga) |
| Embestida con estela | Shift (Quick Boost) en vehículo a ≥ 55 % de la velocidad punta | B | BOOST |

### Archivos
| Archivo | Cambio |
|---|---|
| `scripts/combat/WeaponSystem.gd` | **Retroceso físico**: cada soporte de arma retrocede en el eje del cañón, cabecea y vuelve con un resorte amortiguado (sub-pasos de 1/240 s). El cañón interior se desliza aparte. Perfiles `RECOIL`: ráfaga corta, cañón largo con cabeceo de 12–16°, vehículo alterno L/R y mochila en la salva. **Temperatura única** con `add_heat()`, `heat_zone()` y la señal `heat_zone_changed`: la suben ráfaga, cañón (+14), Quick Boost (+10) y salva (+30). A 100 quedan bloqueados ráfaga, cañón y salva. **Salva aérea**: 8 misiles en racimo (0,05 s) que suben en abanico, caen en parábola y convergen con giro creciente en el blanco, o sin blanco en una zona a 35–90 m del punto de mira. **Purga térmica** (≥ 75 %): onda de 15 m con daño y ruptura que escalan con el calor; deja la Temperatura en 0. Señales nuevas `salvo_fired` y `purged`. |
| `scripts/mecha/MechaController.gd` | `boost_cost()`: sobrecalentado el boost cuesta ×1,6. **Inclinación dinámica** según el giro real (rad/s), más fuerte y con el morro abajo en boost o embestida; la moto y los terrestres se tumban según giro × velocidad. **Estelas** con el pool de cintas: toberas en el aire, rastro en el suelo bajo el caza a baja altura y dos rastros tras las ruedas en tierra. Se sueltan al volver a robot. |
| `scripts/mecha/states/QuickBoost.gd` | Suma calor y aplica el coste de energía real. En vehículo rápido (velocidad medida antes del dash) arranca la embestida. |
| `scripts/combat/VehicleAbility.gd` | **Embestida con estela**: 0,4 s de barrido frontal (radio del chasis × 2,2 + 2 m) con daño × 1,8 que lanza y empuja hacia fuera. Hit-stop solo al primer impacto. La habilidad R y su recarga no se tocan. Señales `ram_dash_started` y `ram_dash_hit`. |
| `scripts/fx/FXRibbons.gd` (nuevo), `scripts/fx/FX.gd` | Pool de 8 cintas (`ImmediateMesh`, aditivas, sin luz) con `FX.ribbon_feed`, `ribbon_release` y `ribbon_clear_all`. Si una cinta deja de recibir puntos se recoge sola y vuelve al pool; si las 8 están ocupadas cede la más vacía. |
| `scripts/zombies/WaveDirector.gd` | `restart_wave()` corta todas las cintas. |
| `autoloads/InputSetup.gd`, `scripts/player/MechaInput.gd` | Acción `salvo` (X / cruceta ↑) con flanco para el mando de cada jugador. |
| `scripts/ui/HUD.gd` | Panel de arsenal con 4 filas: la Temperatura (antes «Ráfaga») lleva una marca blanca en el 75 % y se tiñe naranja en zona de purga; se añade la fila SALVA/PURGA. **Aviso central** sobre la mira: arco que late y «PURGA X/↑», en rojo y más rápido a 100. Rótulo y titular al purgar. Con el hangar abierto, la cruceta ↑ no dispara la salva. |
| `scripts/ui/TouchControls.gd` | Botón SALVA/PURGA con anillo de recarga y pulso en zona de purga. Sin solapes en 4 resoluciones (prueba existente). |

**Pruebas:** 42 → 47.
- «Armas: retroceso físico…»
- «Salva aérea…»
- «Temperatura única…»
- «Vehículo: estelas…»
- «Embestida con estela…»

### Cómo probar en `Main.tscn` (F6)
1. Dispara la ráfaga y luego el cañón (clic derecho) mirando el brazo: la ráfaga patea corto y el cañón patea largo y cabecea.
2. En caza (Q), dispara: las alas alternan izquierda y derecha.
3. Pulsa **X** con un blanco fijado (E): 8 misiles suben y convergen. Sin blanco caen en la zona frente a ti.
4. Calienta el mecha con boost, ráfaga, cañón y salva. Al llegar al 75 % aparece «PURGA X» sobre la mira; pulsa X junto a zombis para purgar. A 100 queda «SOBRECALENTADO» y las armas no disparan.
5. En caza o moto a toda velocidad: el vehículo se inclina en las curvas y deja estela. Shift a alta velocidad hace la embestida, que lanza zombis.
6. Pruebas: `res://tests/TestRunner.tscn` (F6) debe terminar con «Fallos: 0 de 47».

## Etapa 4 — Peso y carga del armado

Inspirado en AC6, con nombres propios. Sin cambios en firmas, capas, señales existentes ni pools. Solo se agregan campos, señales y un script.

### Fórmula (`scripts/build/LoadModel.gd`, sin estado)
| Concepto | Cálculo |
|---|---|
| Masa | `chasis.base_mass + Σ pieza.mass` |
| Penalización de peso `pen` | `clamp((masa / chasis.mass_limit − 1) / 0,5, 0, 1)`: 0 bajo el límite, 1 al 150 % |
| Penalización EN `pen_en` | `clamp((Σ pieza.en_load / (chasis.en_capacity + Σ en_capacity_bonus) − 1) / 0,5, 0, 1)` |
| Velocidad (marcha, vuelo, vehículo) | −35 % · pen. Suelo garantizado: 60 % de la base aunque se combinen otros malus |
| Quick Boost | distancia −30 % · pen; coste +60 % · pen |
| Giro (robot y vehículo) | −40 % · pen. Aceleración en tierra −30 % · pen (más inercia) |
| Recarga de energía | −50 % · pen_en |
| Botín automático | Si la pieza dejaría el armado por encima del **110 %** de peso o EN, se recicla en Burst con el aviso «RECICLADA POR PESO/CARGA EN». Se equipa igual si alivia la carga actual |

### Valores
| Chasis | Armazón | Límite | Capacidad EN |
|---|---|---|---|
| GV-3 | 40 t | 78 t | 70 |
| SR-5 | 30 t | 64 t | 80 |
| TITÁN-V | 62 t | 104 t | 70 |
| TITÁN-01 | 85 t | 132 t | 75 |
| IGNIS-01 | 38 t | 74 t | 65 |

- Piezas: de 3 a 9 t y de 3 a 18 de EN. Las comunes son ligeras; las raras y épicas rinden más pero pesan y consumen más.
- El torso reactor aporta +22 de capacidad EN.
- En GV-3, un armado lleno de raras y épicas queda cerca del 110 %.
- `PartData.weight` sigue siendo la **probabilidad de botín**; la masa es `PartData.mass`.

### Archivos
| Archivo | Cambio |
|---|---|
| `scripts/build/LoadModel.gd` (nuevo) | Fórmula, `modifiers()`, `preview()`, regla `auto_equip_allowed()` y `delta_text()` |
| `scripts/data/PartData.gd`, `scripts/data/ChassisData.gd` | Campos `mass`, `en_load` y `en_capacity_bonus` / `base_mass`, `mass_limit` y `en_capacity` |
| `tools/DataBuilder.gd` | Valores de las 15 piezas y los 5 chasis (`_part_load`) |
| `scripts/build/BuildManager.gd` | `load_state()`, `load_preview()`; señales `load_changed` y `part_overload_salvaged`. La penalización entra por `contribute()` con el suelo de velocidad. Cambiar de chasis recalcula modificadores y vuelve a emitir |
| `scripts/ui/HUD.gd` | Barras PESO y CARGA EN en el panel de vitales, con marca en el 100 %, ámbar sobre 100 % y rojo sobre 130 %, más el aviso «SOBRECARGA». El feed de piezas muestra el Δ («+6 t · EN +16») y el motivo del reciclaje, junto con un rótulo «SOBREPESO» |
| `scripts/progression/MatchStats.gd` | `peso_medio_t` ponderado por tiempo, `tiempo_sobrecarga_s`, `tiempo_sobrecarga_en_s` y `recicladas_por_peso`; también en el resumen |

**Pruebas:** 47 → 51.
- «Peso: fórmula exacta…»
- «Peso aplicado…»
- «Botín con peso…»
- «Peso: tope de velocidad…»

### Cómo probar en `Main.tscn` (F6)
1. Recoge piezas: el panel de vitales muestra PESO y CARGA EN, y cada pieza nueva muestra su «+X t · EN +Y».
2. Con un armado pesado, compara la velocidad y el boost frente a un armado vacío. Pausa → Estadísticas muestra el peso medio y el tiempo en sobrecarga.
3. Cambia a SR-5 con las mismas piezas: el límite baja a 64 t y la penalización sube al instante.
4. Una pieza que te pasaría del 110 % aparece como «RECICLADA POR PESO» y suma Burst.
5. Pruebas: `res://tests/TestRunner.tscn` (F6) debe terminar con «Fallos: 0 de 51».

## Etapa 4.5 — Táctil pro
Rama `etapa-4.5-tactil-pro`, encima de `main`.

### Controles y mecánicas
- **Editor de botones**: Pausa → Ajustes → Controles → «Editar botones táctiles». Arrastras cada botón y ajustas su tamaño y la opacidad general. «Listo» guarda en `user://controles.cfg`.
- **Presets**: Clásico, Pro (garra, con BOOST/SALTO/FIJAR arriba para el índice) y Zurdo (espejo de Clásico, con el joystick a la derecha).
- **Gestos**:
  - Deslizar rápido y soltar en la zona de mirar hace un Quick Boost en esa dirección y deshace el giro de cámara que causó el gesto.
  - Doble toque fija el blanco.
  - Mantener ESPADA activa el pesado cargado.
- **Joystick**: zona muerta y sensibilidad ajustables, y sprint ×1,3 al empujar hasta el borde.
- **Cámara**: sensibilidad X/Y, aceleración y asistencia de apuntado (fricción sobre el blanco más un leve imán al disparar).
- **Vibración** (Android/Chrome): en golpe, BREAK, purga y daño recibido. iOS no lo permite.
- **Botones contextuales** con íconos vectoriales, efecto de pulsado y anillos de recarga. En el vehículo no aparecen ESPADA ni PESADO.
- **Mando**: lo táctil se oculta al conectar o usar un mando. Con mando PlayStation, el HUD muestra ✕ ○ □ △ (dibujados, porque la fuente no los trae) y R1/R2/L2.
- En pausa, los toques se convierten en clics, así que el menú funciona con el dedo.

### Archivos
| Archivo | Cambio |
|---|---|
| `scripts/ui/TouchLayout.gd` (nuevo) | Presets, personalización, guardado y carga |
| `scripts/ui/Haptics.gd` (nuevo) | Vibración con intervalos mínimos |
| `scripts/ui/PadGlyphs.gd` (nuevo) | Estilo de mando y símbolos PS |
| `scripts/ui/TouchControls.gd` | Diseño por preset, editor, gestos, sprint, cámara, asistencia, contextuales, íconos y mando |
| `scripts/ui/PauseMenu.gd` | Pestaña Táctil y entrada al editor |
| `scripts/ui/HUD.gd` | Ayuda con símbolos PS y detección del último dispositivo usado |
| `autoloads/Settings.gd` | `touch_layout` |
| `MechaController.gd` | `touch_sprint` |
| `Walk.gd` | Aplica el sprint |
| `MeleeAttack.gd` | El pesado mantenido tras un combo puede cargar |

**Pruebas:** 51 → 55.

## Chasis Kage-Pyro (Shinobi-07)
Rama `etapa-kage-pyro`, encima de 4.5. Ninja ígneo, ligero y ágil: masa 33 t, límite 68, EN 75. No tiene vehículo.

- **Fusión ígnea**: se enciende y apaga con Transformar (Q/L3, o el botón táctil FUSIÓN).
  - Daño ×1,35, ruptura ×1,6 y alcance ×1,15. La hoja se vuelve incandescente.
  - Sube la Temperatura +5/s y +4 por golpe.
  - Se apaga sola al sobrecalentarse.
- **Salva de shurikens**: 6 shurikens giratorios. Sin blanco salen en abanico recto de 50°; con blanco convergen sobre él. Cada salva suma 22 de Temperatura y recarga en 4,5 s.
- **Infierno ninja** (especial): asalto que deja un rastro de fuego durante 3,2 s.
  - El rastro es un MultiMesh (1 llamada de dibujo) más una cinta FXRibbons, sin luces.
  - Quema 10 de daño cada 0,25 s a lo que lo pise.
  - Cuesta 30 de energía y 18 de Temperatura.
- **Métricas** (`habilidades_chasis`): usos y segundos de fusión, golpes con fusión, salvas y shurikens, usos de infierno y daño por quemadura.

**Archivos:** `ChassisData.gd` (`salvo_kind`, `fusion_blade`), `MeleeData.gd` (`INFERNO_DASH`), `DataBuilder.gd`, `ChassisBuilder.gd` (`_build_kage`), `FireTrail.gd` (nuevo), `MeleeSystem.gd`, `MeleeAttack.gd`, `MechaState.gd`, `WeaponSystem.gd`, `Projectile.gd` (forma shuriken), `HUD.gd`, `TouchControls.gd`, `MatchStats.gd`, `tools/snap_chassis.gd` (capturas de verificación).

**Pruebas:** 55 → 59.

## Chasis M-9 Valkyr
Rama `etapa-m9-valkyr`, encima de Kage-Pyro. Militar pesado-táctico: masa 58 t, límite 100, EN 85.

- **Formas**: robot ↔ jeep de guerra (Q/L3; 4 ruedas, inclinación, embestida en Quick Boost y miniguns gemelas en la barra antivuelco) ↔ helicóptero (C, o LB+L3). El helicóptero usa la forma guardián con el rotor desplegado girando y el rotor de cola.
- **Miniguns** en ambos brazos: la ráfaga alterna de brazo y de patada, los cañones giran, 16 disparos/s y 1,9 de calor por disparo.
- **Artillería de hombro**: perfil de retroceso `artillery`, con patada de unos 1,3 m, cabeceo y retorno amortiguado.
- **Salva**: 10 misiles desde la caja del hombro izquierdo.
- **Dos cuchillas térmicas** con cortes alternados.
- **Modo Berserker** (especial), 6 s:
  - Velocidad de ataque ×1,4, empuje ×1,35 y daño ×1,15.
  - Calor +12 al empezar y +4/s mientras dura.
  - Escapes ámbar en torso y hombros.
  - Al terminar: +25 de Temperatura y 2,5 s al 80 % de velocidad.
- **HUD y táctil**: el HUD muestra BERSERKER ACTIVO o ENFRIANDO. El botón táctil del tercer modo dice HELI, y la marca «M-9 VALKYR» va en las hombreras (Label3D).
- **Métricas**: `forma_por_chasis_s` (tiempo en robot/vehículo/guardián por chasis), y usos y golpes de Berserker.
- El hangar estrecha las cartas para que quepan 7, y las teclas van de 1 a 9.

**Archivos:** `ChassisData.gd` (`M9`, `JEEP`, `guardian_name`, `dual_primary`, `heavy_artillery`), `MeleeData.gd` (`BERSERKER`), `DataBuilder.gd`, `ChassisBuilder.gd` (`_build_m9`, `_build_jeep`), `MechaController.gd` (rotor), `WeaponSystem.gd`, `MeleeSystem.gd`, `MeleeAttack.gd` (velocidad de golpe), `HUD.gd`, `TouchControls.gd`, `MatchStats.gd`, `Projectile.gd` (`origin`).

**Pruebas:** 59 → 63.

### Cómo probar
- **`Main.tscn` (F6)**: hangar (H en el intermedio o la tecla de carta) → elige Kage-Pyro o M-9.
  - Kage-Pyro: Q = fusión, X = shurikens, R = infierno.
  - M-9: Q = jeep, C = helicóptero, R = Berserker.
- **`TestRunner.tscn` (F6)**: debe terminar con «Fallos: 0 de 63». Para correr un solo grupo: `GODOT_TEST_ONLY=tactil|kage|m9`.
- **Celular**: https://dganapro.github.io/Juego-robots/horda-beta/ (build de esta rama).

## Etapa 4.6 — Hangar estilo Gundam Breaker 4
Rama `etapa-4.6-hangar-gb4`, encima de `etapa-m9-valkyr`.
- **`HangarScreen`** (nuevo, lo crea el HUD): a la izquierda la lista de mechas; en el centro el modelo 3D real girando sobre una plataforma; a la derecha la ficha.
  - El modelo se gira arrastrando y tiene botones ROBOT / vehículo / tercera forma (jeep y HELICÓPTERO del M-9, con rotor desplegado).
  - La ficha muestra barras de rendimiento, peso y EN con TUS piezas (LoadModel), armas y habilidades.
- **Al elegir**: pantalla «CARGANDO · NOMBRE» de 0,75 s. El chasis se aplica a mitad de la carga y se conservan las mejoras y las piezas.
- **Cuándo aparece**:
  - Al inicio: sin pausa y hay que elegir un mecha.
  - Con HANGAR entre oleadas: pausa el árbol (temporizador de `WaveDirector`, `MatchStats` y pools congelados), se puede VOLVER sin elegir y se reanuda al salir.
- **Visor**: `SubViewport` con mundo propio, iluminado solo con ambiente y glow (sin luces). Se crea al abrir y se destruye al cerrar, sin `hide()`. En el perfil móvil va a media resolución (`stretch_shrink = 2`) sin glow; el texto mantiene su tamaño.
- **Entrada**: toques (convertidos en clics), ratón, teclado y mando (`ui_*`), y las teclas 1–9.
  - La pausa no se abre encima del hangar.
  - Las cartas antiguas (`_open_hangar`) quedan solo como selección rápida para las pruebas antiguas y para las mejoras.
- **Archivos**: `scripts/ui/HangarScreen.gd` (nuevo), `HUD.gd` (`open_hangar_screen`, `is_hangar_screen_open`, `touch_layout_active`), `PauseMenu.gd`, `TouchControls.gd`, `tools/snap_hangar.tscn` (captura).
- **Pruebas**: 63 → 66 (sin solapes, flujo de inicio y flujo entre oleadas).

## Etapa 4.7 — Planeador kunai (Kage-Pyro) y helicóptero real (M-9)
Rama `etapa-4.7-kage-planeador`, encima de 4.6.

### Kage-Pyro
- **Transformación (Q / L3):** pasa a **planeador kunai** (`Vehicle.KUNAI_GLIDER`, forma voladora).
  - El cuerpo tiene forma de kunai, con punta roja y anilla.
  - Las dos tiras de la bufanda funcionan como alas largas (pivotes `ScarfWing_*`) que ondulan más rápido cuanto más rápido vuela.
  - Lleva lanzadores de kunai bajo las alas.
  - Vuelo: 64 m/s, aceleración 52 y alabeo de 48°.
- **Picada de shurikens** (R en el planeador): picado hacia la mira (siempre hacia abajo) que suelta abanicos de 3 shurikens al suelo cada 0,12 s y remonta solo al final o cerca del suelo. Cuesta 25 de EN y 15 de Temperatura, y recarga en 6 s.
- **Fusión ígnea:** pasa a **C** (LB+L3); el botón táctil del tercer modo dice FUSIÓN. Solo se activa en robot.

### M-9 Valkyr
- **Helicóptero real:** el tercer modo es una forma propia (`HeliForm`), no el robot con hélices. Tiene:
  - fuselaje y cabina;
  - alas cortas con miniguns (`HeliMuzzle_L/R`), caja de misiles (`HeliSalvoOrigin`) y artillería (`HeliMuzzle_Cannon`);
  - rotor principal de 4 palas, cola con rotor y patines con ruedas.
- **Comportamiento en vuelo:** cabecea al avanzar y se inclina al girar. En helicóptero no hay espadas ni especial; se usan miniguns, artillería y misiles.
- **Transformación:** las formas se encogen y se cruzan, igual que robot ↔ vehículo.
- **Menos llamadas de dibujo:** el robot del M-9 pasa de 117 a 82 mallas visibles.

### Pruebas y archivos
- **Pruebas:** el presupuesto de mallas ahora se mide por forma visible. Antes sumaba todas las formas ocultas.
- **Archivos:** `ChassisData.gd`, `DataBuilder.gd`, `ChassisBuilder.gd` (`_build_glider`, `_build_heli`), `MechaController.gd` (`heli_form`, transformación genérica, alas), `MechaState.gd`, `VehicleAbility.gd` (`SHURIKEN_DIVE`), `WeaponSystem.gd`, `TouchControls.gd`, `HUD.gd`, `HangarScreen.gd`, `MatchStats.gd`.
- **Total:** de 66 a 68 pruebas.

### Ajuste 12-12: jet sombra supersónico
La forma vehículo del Kage-Pyro deja de ser un planeador y pasa a ser un **JET SOMBRA**. Es un diseño original inspirado en los reactores de reconocimiento supersónicos:
- Fuselaje largo y plano con «chines», morro afilado y ala delta.
- Dos góndolas de motor con conos de admisión y escapes ámbar.
- Derivas gemelas inclinadas hacia dentro.
- Negro mate con filetes rojos.
- Dos cintas de bufanda que ondean tras las derivas.

Cambios de valores:
- Vuelo: 64 → 76 m/s; aceleración 52 → 58; alabeo 48° → 52°.
- 77 mallas en la forma más cargada.

El enum interno sigue siendo `Vehicle.KUNAI_GLIDER`; el nombre visible pasa a «JET SOMBRA». Solo se reconstruye `horda-beta/`.

## Salto visual · Fase A — Entorno, shaders e iluminación
Rama `etapa-salto-visual-optimizacion`, encima de `etapa-4.6-hangar-gb4` (PR #4 sin fusionar).
- **Bug grave corregido (existía desde v3)**:
  - `build_scenes_cli` corre en `--headless`. El servidor de render "dummy" no guarda el buffer de los MultiMesh, así que `Arena.tscn` salía sin transformaciones.
  - Resultado: en el juego **nunca se dibujaron** el skyline, los escombros, las farolas, los bordillos, los cráteres ni los bordes de cobertura.
  - Solución: `scripts/core/MultiMeshFill.gd` guarda las transformaciones como `@export` y rellena el MultiMesh en `_ready` (una sola vez; `@tool` para verlo en el editor).
- **Props industriales a escala humana** (`ArenaBuilder`, nodo `Decor/Industrial`). Son 8 familias, sin colisión; cada familia es 1 malla con 1 superficie, o sea 1 llamada de dibujo.
  - `WallModules`: pasarela a 16 m con baranda, rodapié, ménsulas, escalera de servicio y 2 tuberías con abrazaderas. Son 32 tramos de 30 m y proyectan sombra.
  - `IBeams`: vigas en I de 12 m apoyadas en las ruinas y apiladas. Proyectan sombra.
  - `Barrels`: bidones de 0,9 m, algunos volcados o apilados.
  - `Bollards`: bolardos con franjas de peligro.
  - `MiniJersey`: barreras jersey de 0,85 m.
  - `HazardMarks`: marcos de peligro en el suelo y franja a pie de muro.
  - `Backdrop`: silos con anillos, tubería y cintas, más torres de celosía, horneados en 1 malla.
  - `Beacons`: balizas rojas emisivas, sin luces.
- **Contrafuertes**: pasaron de 36 `MeshInstance3D` a 1 MultiMesh (compensa el coste de las sombras del sol más bajo).
- **Shaders** (`art/env/`):
  - `env_common`: `planar_uv` (triplanar barato), `rough_var` (rugosidad procedural), `base_grime` y `top_dust`.
  - Asfalto: triplanar en caras inclinadas, grietas de ~3 m (antes eran losas de 8 m), 2 marcas de aterrizaje gastadas con quemadura de tobera y rugosidad variable.
  - Acero: suciedad que sube desde el suelo, polvo en caras superiores y rugosidad variable. **Corrección**: las UV se escalan con la instancia, así las franjas ya no se estiran en cajas MultiMesh escaladas.
  - Hormigón: polvo en cornisas, suciedad al pie y rugosidad variable.
  - Skyline: material propio más oscuro (`m_concrete_far`).
- **Iluminación** (`ArenaBuilder._environment`):
  - Sol a 30°, más cálido; relleno de cielo frío.
  - Glow solo HDR (`bloom 0`, umbral 1.25).
  - SSAO más definido.
  - Niebla exponencial gris acero (la de profundidad no se aplica en Compatibility/web) y niebla de altura 0.006.
  - `Settings` ya no fuerza la niebla de altura a 0.018, que lavaba la arena de beige: respeta la de la escena y la apaga en Bajo.
- **StressBench** (`tools/bench/StressBench.tscn`): horda + piloto automático determinista, 4 s de calentamiento y 20 s de medición. Mide FPS medio, 1 % bajo, ms medio/p95/p99, llamadas de dibujo, primitivas, objetos y memoria. Muestra los resultados en pantalla, en la consola y en `user://bench/stressbench.csv`.
  - Escritorio: F6, o `-- --bench --quality=low|medium|high`.
  - Celular: `horda-beta/?bench=1&quality=medium`.
- **Herramienta de captura** `tools/snap_arena.gd`: 6 vistas, con las llamadas de dibujo y primitivas por vista. Acepta `build` (construir en vivo) y el nombre de una familia a ocultar, para medir su coste.
- **Llamadas de dibujo por vista** (Compatibility, 1280×720; dependen de la escena, no de la GPU):

  | Vista | Antes (juego real, decoración invisible) | Antes (decoración visible) | Fase A |
  |---|---|---|---|
  | Avenida | 195 | 210 | 197 |
  | Plataformas | 111 | 126 | 116 |
  | Aterrizaje | 111 | 126 | 115 |
  | Muro | 45 | 53 | 69 |
  | Pasarela | 49 | 60 | 63 |
  | Aérea | 179 | 192 | 160 |

  - Los props nuevos cuestan entre +10 y +12 por vista (medido ocultando la familia).
  - En "Muro" y "Pasarela" el resto viene de las sombras del sol a 30°.
  - Triángulos nuevos: unos 42 k.
  - `index.pck` web: 1,62 → 2,08 MB.
- **Pruebas**: 66 → 72 (`GODOT_TEST_ONLY=visual`): colisiones y spawns idénticos por huella; MultiMesh con datos; presupuesto de familias (1 superficie, ≤ 3 con sombra); sin luces nuevas; entorno y niebla por perfil; métricas de StressBench.
- **Pendiente**: FPS y ms reales con StressBench en la HP Pavilion y en el celular. La VM no tiene GPU, así que esas cifras no se miden aquí.

## Salto visual · Fase B — Perfiles, optimización y pulido del mecha
Misma rama, ya rebasada sobre `etapa-4.7-kage-planeador` (`f484d27`).
- **Perfiles** (`Settings.PROFILES`). La prueba existente fija que Bajo no tiene sombras.

  | | Bajo | Medio | Alto |
  |---|---|---|---|
  | Sombras | no | 2048, 130 m | 4096, 2 cortes, 180 m |
  | SSAO | no | no | sí |
  | Glow | no | sí | sí |
  | Niebla de altura | no | sí | sí |
  | MSAA | no | no | 2× |
  | Destellos de luz | no | no | sí |
  | Partículas | 45 % | 75 % | 100 % |
  | Props menores | 45 % | 75 % | 100 % |
  | Tope de proyectiles (jugador/enemigos) | 80/50 | 110/70 | 140/90 |

  - **Web/móvil**: modificador sobre el perfil elegido. Sin MSAA ni destellos, partículas ×0,8, props ×0,8 y topes ×0,75.
- **Auto** (por defecto). `Settings.classify()` decide el perfil:
  - GPU dedicada → Alto.
  - GPU integrada, web o móvil → Medio.
  - Render por software → Bajo.
  - En Compatibility se decide por el nombre del adaptador.
  - Se guarda `quality_auto`. Un archivo antiguo con calidad guardada respeta la elegida.
- **Densidad**: bidones, bolardos, jersey pequeñas, vigas y escombros se aclaran con `visible_instance_count`, sin recrear nada ni tocar colisiones. `ArenaBuilder` mezcla su orden para que el corte sea parejo; los bidones apilados van al final, así nunca queda uno flotando.
- **Pausa → Gráficos**: Calidad «Auto (perfil · motivo)», Baja, Media o Alta. Casilla «Mostrar FPS, ms y llamadas de dibujo», que pone un contador en la esquina y se ve también en pausa.
- **`Projectile`**:
  - Pool de nodos (antes, `new()` + `MeshInstance3D.new()` + `queue_free()` por disparo).
  - Tope estricto por bando: en el tope, el más viejo se reutiliza en el acto.
  - Los reciclados salen del árbol al final del frame.
  - `MeleeSystem` devuelve al pool los proyectiles que borra.
  - La firma de `fire()` no cambia.
- **Casco** (`mecha_hull.gdshader`):
  - Uniforms `heat`, `overdrive` y `heat_response` por rol: rejillas 1,0, placas oscuras 0,7, secundario 0,35, blindaje 0,2.
  - Juntas y biseles al rojo desde ~35 % de Temperatura.
  - En Berserker o Fusión, las costuras se tiñen de rojo fundido y laten más rápido.
- **`MechaController`**:
  - `heat_changed` está conectado y solo escribe si cambia ≥ 2 % o cambia la sobrecarga: de 0 a 100 son ~47 escrituras en vez de una por frame.
  - `residue` y `ground_ref` también se escriben solo con cambios.
- **`FX.ground_sparks`**: chispas rasantes desde el pool de emisores, sin luces. Salen al aterrizar fuerte, al derrapar con un vehículo y en Quick Boost en el suelo.
- **Pruebas**: 74 → 79 (`GODOT_TEST_ONLY=perfiles`): perfiles + Web, detección y persistencia, pool y tope de proyectiles, caché de calor y sobrecarga, chispas.

## Controles táctiles estilo MOBA (Wild Rift)
Rama `etapa-controles-movil-moba`. Nuevo preset **MOBA**, que es el preset por defecto en instalaciones nuevas. Un `controles.cfg` existente conserva su preset. Clásico, Pro y Zurdo siguen igual.

### Distribución
| Zona | Control | Gestos |
|---|---|---|
| Pulgar izq. | Joystick flotante | Nace donde apoyas el pulgar; el aro se aleja de los bordes de gestos de Android/HyperOS (`TouchLayout.SAFE_EDGE_PX`); empujar al borde = sprint |
| Pulgar izq. | **TRANSFORMAR** | Toque = siguiente forma del chasis. Mantener 0,3 s o deslizar = selector radial (Robot / Vehículo / 3.ª forma; Kage: FUSIÓN). Elegir una forma lejana encadena los pasos (Heli → Robot → Jeep) |
| Pulgar der. | **ATAQUE** (grande) | Mantener = disparo primario con fijado suave. A < 6 m de un enemigo, el toque corto da un golpe de espada |
| | ESPADA (sub-botón) | Combo completo; mantener = pesado cargado (lanzador y remate intactos) |
| | H1 CAÑÓN | Toque = al blanco · mantener+arrastrar = línea de apuntado |
| | H2 SALVA / SHURIKEN / S. AÉREA | Toque · arrastrar = círculo de área a distancia variable |
| | H3 BOOST / TURBO / IMPULSO | Toque = dash hacia el joystick · arrastrar = dash hacia el arrastre · mantener = propulsión/subir |
| | **DEFINITIVA** | Anillo de recarga del especial + anillo dorado del Full Burst; se tiñe en Berserker o Infierno ninja |
| | BLANCO | Fija el blanco actual; con un blanco fijado pasa al siguiente |
| Pantalla | Cancelar | Arrastrar hasta la "X" superior: no lanza nada ni gasta EN ni Temperatura |
| Pantalla | Cámara | Arrastrar en zona libre = girar · tocar un enemigo = fijarlo |
| HUD | Temperatura | Tocarla en ámbar o rojo = purga térmica |

- **Prioridades**:
  - **Auto-espada**: solo se activa con un toque corto del ATAQUE. Si mantienes o arrastras el ATAQUE, o usas cualquier habilidad del abanico, se hace esa acción y no la espada.
  - **DEFINITIVA**:
    - Un toque o un arrastre usan el especial del chasis (Berserker, Infierno ninja o la habilidad del vehículo) si está listo.
    - Si el especial está en recarga y el Full Burst está al 100 %, el toque lanza el Full Burst.
    - Mantener 0,45 s sin arrastrar lanza el Full Burst directo (si está al 100 %).
    - En el helicóptero el toque siempre lanza el Full Burst.
- **Contexto por forma**: las etiquetas y acciones del abanico se recalculan solas en Robot, Vehículo, Vuelo y Heli, y vuelven a Robot al destransformar. Ejemplos: TURBO en el jeep; ARTILLADO como definitiva del jeep; S. AÉREA en vuelo.
- **Pausa → Ajustes → Táctil**: escala global (0,7 a 1,4) y opacidad. Distribución: Clásico, Pro, Zurdo o MOBA. Los controles se ocultan al usar teclado o mando y vuelven al tocar la pantalla.

### Archivos
- `scripts/ui/SkillWheelButton.gd` (nuevo): lógica pura del gesto (toque, apuntado, mantener, cancelar). La acción solo se pulsa al soltar.
- `scripts/ui/AimIndicator.gd` (nuevo): un solo plano sin sombreado ni sombras (línea, cono o círculo por shader). Está oculto salvo mientras se arrastra.
- `TouchLayout.gd`: preset `MOBA`, anclas "l" (desde la izquierda) y "c" (desde el centro), `ui_scale`, `cancel_zone()` y `safe_edge()`.
- `TouchControls.gd`: abanico, auto-espada, selector radial, tocar para fijar, purga desde el HUD y joystick seguro.
- `WeaponSystem.gd`: métodos aditivos `set_aim_override()`, `lock_onto()`, `cycle_lock()` y `secondary_ready_ratio()`.
- `HUD.gd`: `heat_touch_rect()` y `try_touch_purge()`.
- `PauseMenu.gd`: deslizadores de escala y opacidad.
- `Haptics.gd`: patrón `skill`.
- Las firmas públicas no cambian, y las entradas de teclado y mando tampoco.

### Pruebas (79 → 85, `GODOT_TEST_ONLY=moba`)
1. Sin solapes, bordes de gestos ni choques con el joystick o la "X" en 2340×1080, 2400×1080, 1920×1080 y tablet 1920×1440, más escala 1,25 en teléfonos. También: MOBA por defecto, respeto de un cfg existente y ajustes en Pausa.
2. SkillWheel: cancelar sin gasto; toque; mantener+arrastrar con indicador de área; BOOST con toque y con mantener.
3. Ataque dual: toque a < 6 m = espada; mantener = disparo; lejos = disparo; ESPADA contextual.
4. Abanico contextual del M-9 (Robot → Jeep → Heli → Robot) y del GV-3 en vuelo; prioridad DEFINITIVA / Full Burst.
5. Selector de forma: el toque cicla; el radial salta directo, con encadenado Heli → Jeep; la fusión del Kage aparece como opción.
6. Purga desde la Temperatura (solo en ámbar o rojo), tocar para fijar, cambio de blanco e indicador sin luces.
- El runner fija Clásico de arranque para las pruebas antiguas, que no se modificaron.

### Guía de prueba en el celular (`horda-beta/`)
1. Abre `…/horda-beta/` en horizontal. Si ya tenías `controles.cfg`, elige **Pausa → Ajustes → Distribución táctil → MOBA**.
2. Junto a un zombi, toca ATAQUE: golpe de espada. Mantenlo: dispara.
3. Arrastra CAÑÓN o SALVA: debe aparecer la línea o el círculo en el suelo. Suelta para lanzar, o arrastra a la "X" para cancelar (la Temperatura no sube).
4. Toca TRANSFORMAR para ciclar. Mantenlo y desliza hasta HELI o JEEP con el M-9.
5. Calienta el arma por encima del 75 % y toca la barra de Temperatura: purga.
6. Toca un zombi en pantalla para fijarlo y usa BLANCO para cambiar.
7. Prueba **Pausa → Táctil → Escala de los controles** (0,7 a 1,4) y la opacidad.

### Ajuste: dash, correr y golpe pesado (rama `etapa-controles-dash-sprint`)
| Control | Antes | Ahora |
|---|---|---|
| BOOST táctil | Toque = dash · mantener = subir | Toque simple: nada · **dos toques = dash** · **mantener = correr** (robot y vehículo de tierra) · en vuelo, mantener = subir · arrastrar = dash dirigido |
| Shift / B (mando) | Toque = dash | **Mantener = correr** · **dos toques (< 0,3 s) = dash** |
| ATAQUE cerca (< 6 m) | Mantener = ráfaga | Toque = combo de espada · **mantener = golpe pesado cargado** (lejos, mantener sigue siendo ráfaga) |
| Botón vertical (MOBA) | BAJAR solo en vuelo | **SALTO** en tierra · BAJAR en vuelo |
- Transformación sin cambios: un toque cicla; mantener abre el selector radial (mechas con dos transformaciones: GV-3 y M-9).
- `quick_boost` queda sin tecla propia (lo pulsa `MechaInput` al detectar el doble toque); `sprint` = Shift / B. `sprint_factor()` vale en robot y vehículo de tierra.
- Pruebas: 85 → 87 (`_test_sprint_dash_keys`, `_test_moba_jump_button`). Dos pruebas MOBA de la etapa anterior se ajustaron al nuevo comportamiento pedido (BOOST y ATAQUE mantenido).

## Etapa 4.9a — Vuelo con inercia, postura y respuesta de cámara
Rama `etapa-4.9a-vuelo-inercia` (sobre `main`). Objetivo: que volar se sienta pesado (estilo AC6/GB4), sin "subir en línea recta sin peso". Las velocidades punta no cambian (caza 52 m/s, jet sombra 76 m/s); cambian las curvas.

### Física
- **Régimen de propulsores** (`thrust_spool`, 0..1): sube en `thrust_spool_time · √masa` (0,28 s en el GV-3) y baja más rápido al soltar. El empuje arranca al 30 % y crece con el régimen; el Quick Boost lo deja al 100 % para encadenar.
- **Empuje horizontal en curva** (`thrust_horizontal`): 1,3× de aceleración al arrancar → 0,55× cerca de la punta, × `inertia_scale()` (1/√masa, acotado 0,7–1,2).
- **Al soltar** (`drag_horizontal`): arrastre exponencial `flight_drag` (0,3/s) + frenado lineal suave (30 % de `flight_brake`). Medido en el GV-3: llega al 50 % de la punta en 1,0 s y tarda 1,7 s en perderla.
- **Vertical** (`thrust_vertical`): sube en curva y al soltar sigue subiendo un instante (`flight_vertical_carry` = 0,55) antes de estabilizar. El guardián/helicóptero conserva su sujeción firme a la altura fijada.
- **Hover del robot** (`Airborne`): el empuje frena la caída y sube progresivamente con el régimen y la masa. Consumo de EN proporcional al empuje real (en vuelo y en hover).
- **Quick Boost en aire/vuelo**: conserva el 70 % del momento horizontal previo, que decae a 1,5/s; la vertical arranca con el 35 % de la previa. En vuelo no se trunca la vertical al salir. **En suelo no cambia nada** (la distancia exacta la cubre `_test_quick_boost`).
- **Carga**: `LoadModel.FLIGHT_ACCEL_KEYS` (`flight_acceleration`, `flight_vertical_acceleration`, `hover_thrust`) reciben la misma penalización que `ground_acceleration` en sobrecarga.

### Postura y animación
- **Robot en el aire**: el `RobotForm` gira alrededor de su centro de masa (no de los pies). Cabecea hacia delante al avanzar y hacia atrás al subir con los propulsores (`air_pose_pitch_deg` = 16°), y se alabea en giros y boost lateral (`air_pose_roll_deg` = 18°). Vuelve a 0 al aterrizar.
- Las piernas se arrastran hacia atrás en vuelo rápido y los brazos se abren para equilibrar el alabeo. En melé la postura se reduce al 40 %.
- **Caza**: el morro adelanta la aceleración vertical y se tumba hacia el lado del boost lateral.
- **Helicóptero**: el cabeceo sigue a la velocidad real (con inercia) y el rotor gira más rápido con el empuje.

### Cámara y FX
- `CameraRig`: en el aire y a velocidad, el seguimiento se relaja (`flight_follow_sharpness` 9) y el retraso máximo sube a 7,5 m con **tope suave** (tanh desde el 60 %): sin tirón al llegar al límite. FOV total acotado a 96°.
- **Vibración fina de propulsores** (`thrust_rumble_deg` 0,3°) solo en el aire, según el empuje real y la velocidad; se recorta con la cámara encajonada.
- **Estelas**: el robot en boost aéreo o en vuelo rápido alimenta 2 ranuras del pool de cintas (8 y 9). El ancho de las estelas del caza también escala con el empuje.
- **Polvo rasante**: bajo 7 m y a más del 55 % de la punta, 1 emisor del pool cada 0,14 s como máximo. Sin luces nuevas.

### Pruebas (grupo `GODOT_TEST_ONLY=vuelo`, +6 → **93**)
| Prueba | Comprueba |
|---|---|
| Vuelo con inercia | Arranque con régimen, punta exacta, frena más lento de lo que acelera, vertical en curva con inercia al soltar |
| Quick Boost con momento | Boost lateral en caza y en robot aéreo conserva el avance previo |
| Masa y carga | Masa 1,8 acelera menos que 1,0; la sobrecarga resta empuje de vuelo/hover |
| Postura dinámica | Cabeceo y alabeo en el aire, morro arriba al subir en caza, vuelta a 0 al aterrizar |
| Cámara de vuelo | Retraso ≤ tope, salto entre cuadros < 1,2 m, FOV ≤ 96°, sin vibración en suelo |
| FX de vuelo | Cintas en boost aéreo (≤ 2), se apagan al aterrizar, polvo con ritmo limitado, sin luces nuevas |

### Qué probar a mano (F6 en `Main.tscn`)
1. **Q (caza)**: acelera hacia delante y suelta. Debe planear unos 2 s antes de quedar casi quieto.
2. **Espacio sostenido en caza**: el morro sube y la subida es progresiva. Al soltar sigue subiendo un poco y se estabiliza.
3. **Robot**: salta, mantén Espacio y avanza, y haz un boost lateral. El cuerpo se inclina y se alabea, la estela sale de la mochila y al aterrizar vuelve recto.
4. **Encadenar 2–3 boosts en el aire**: cada boost debe sumar al anterior, sin cortes secos.
5. **Con piezas pesadas** (sobrecarga): el caza tarda más en arrancar.
---

## Etapa UI · escalado (`etapa-ui-escalado`) — Fase A: puntero y resolución

### Diagnóstico del desfase del clic
1. **Toques convertidos en clics (confirmado y corregido).** `TouchControls._forward_to_gui` inyectaba con `Input.parse_input_event` posiciones en coordenadas del viewport (1920×1080 estirado). Godot las trata como coordenadas de ventana y vuelve a aplicarles el estiramiento `canvas_items`, así que el clic solo caía bien con una ventana de exactamente 1920×1080. Con el código anterior acertaba 6 de 24 casos en la prueba nueva. Ahora se convierten con `get_final_transform()`. Afecta a laptops táctiles, celulares y tablets en la pausa y el hangar.
2. **Ventana más grande que el área útil (corregido).** El proyecto abría la ventana a 1920×1080. En un monitor 1080p con Windows al 125–150 % no cabe (barra de título y barra de tareas). Ahora arranca en 1600×900, se maximiza en "Nativa" y una resolución fija se ajusta al área útil descontando la decoración.
3. **Ratón real:** la prueba nueva recorre 320 controles en 8 tamaños y aspectos de ventana (720p, 1366×768, 1080p, 1440p, 4K, 2560×1080, 3440×1440 y 1024×640) y en todos el control bajo el cursor coincide con el que se ve. Las listas desplegables también eligen el elemento correcto.

### Ajustes nuevos (`Settings.gd`)
- `window_mode`: Ventana / Sin bordes (pantalla completa sin cambiar el modo del monitor) / Pantalla completa (exclusiva). Un `settings.cfg` antiguo con `fullscreen = true` pasa a Sin bordes.
- `resolution_index`: Nativa, 720p, 1080p, 1440p, 4K, 2560×1080 y 3440×1440. La lista solo ofrece las que caben en el monitor.
  - **En Ventana:** la resolución fija el tamaño de la ventana, ajustado al área útil, y "Nativa" la maximiza.
  - **En Sin bordes y Pantalla completa:** la ventana ocupa el monitor y la resolución limita los píxeles 3D mediante `effective_3d_scale`. El HUD y los menús se siguen viendo nítidos.
- La ventana solo se reajusta cuando cambia el modo o la resolución, no al mover otros ajustes.
- `project.godot`: `window_width/height_override = 1600×900`, `resizable` y `allow_hidpi` explícitos. El `stretch` sigue en `canvas_items` + `expand`, de modo que en UltraWide se ve más campo a los lados sin deformar la imagen.

### Pruebas (87 → 93, `GODOT_TEST_ONLY=ui`)
1. Ajuste al área útil, lista de resoluciones según el monitor y escala 3D efectiva.
2. Guardar y cargar el modo y la resolución, migración del ajuste antiguo y aplicación.
3. Ratón real: control visible = control bajo el cursor en 8 tamaños y aspectos.
4. Toque → clic en la pausa en 8 tamaños (falla con el código anterior).
5. Listas desplegables: el clic elige el elemento bajo el ratón.
6. Tras cerrar la pausa y el hangar no queda ningún control oculto capturando el ratón.

## Etapa UI · escalado — Fase B: perfiles de calidad con Ultra (`etapa-ui-escalado-b`)

### Perfiles (`Settings.PROFILES`; Web/móvil sigue siendo un modificador encima)
| Parámetro | Bajo | Medio | Alto | Ultra |
|---|---|---|---|---|
| Escala 3D base · modo | 75 % · FSR1 | 85 % · FSR1 | 100 % · bilinear + MSAA 2× | 100 % · FSR2 (AA temporal) + MSAA 2× |
| Sombras: atlas · distancia · cascadas | no | 2048 · 130 m · ortogonal | 4096 · 180 m · 2 | 8192 · 240 m · 4 |
| Filtro · desenfoque | duro · 0 | muy bajo · 0,8 | bajo · 1,0 | medio · 1,5 |
| SSAO | no | no | media | alta |
| Glow (niveles) | no | 1 | 2 | 4 |
| Niebla atmosférica · de altura | ×0,85 · no | ×1 · ×1 | ×1 · ×1 | ×1,15 · ×1,3 |
| SSR | no | no | no | sí (cascos metálicos y asfalto) |
| Props menores · partículas | 45 % · ×0,45 | 75 % · ×0,75 | 100 % · ×1 | 100 % · ×1,25 |
| Emisores FX · cintas en uso (pool 48 · 8) | 20 · 4 | 32 · 6 | 48 · 8 | 48 · 8 |
| `mesh_lod_threshold` | 4 | 2 | 1 | 0,5 |
| Distancia de dibujo de zombis ↻ | 130 m | 160 m | 190 m | 240 m |
| Proyectiles [jugador, enemigos] | 80/50 | 110/70 | 140/90 | 160/100 |

- **Web/móvil encima de cualquier perfil:** sin MSAA, destellos ni SSR, escala bilinear, atlas ≤ 4096 y ≤ 2 cascadas, props y partículas ×0,8 y proyectiles ×0,75. El modo de escalado se elige según el renderizador (`Settings.scaling_mode_for`): FSR2 solo en Forward+, FSR1 en Forward+/Mobile y bilinear en Compatibility.
- **SDFGI descartado:** no se justifica en una arena abierta con un único sol y no añade luces. Las claves bool `ssao`, `glow` y `height_fog` se mantienen por contrato con las pruebas anteriores; los valores numéricos están en `ssao_q`, `glow_levels` y `height_fog_mult`.
- **Auto:** `classify` nunca elige Ultra; Ultra es solo manual. Un `settings.cfg` con calidad 0–2 carga igual y un índice fuera de rango se acota a Ultra.
- **Escala 3D:** al elegir un perfil, la escala vuelve a la base de ese perfil (≤ 0,8 en táctil o web) y el deslizador de Pantalla la ajusta después. `effective_3d_scale` de la Fase A se aplica encima.
- **Pools:** `FX.emitter_cap` y `FXRibbons.ribbon_cap` limitan cuántos elementos se usan; `MAX_EMITTERS` y `MAX_RIBBONS` no cambian.
- **Aplicación:** todo se aplica al instante salvo la distancia de dibujo de zombis (↻), que se fija al crear el pool. La pestaña Gráficos lo avisa con una etiqueta ámbar y tiene el botón **↻ Reiniciar escena** (`Settings.restart_scene` → `reload_current_scene`; la escena nueva fija el perfil en `apply_to_scene`).

### StressBench en el VM (llvmpipe, 2 núcleos, 1920×1080, 20 s)
| Perfil | Renderizador | FPS medio | ms medio | ms p99 | Draw calls (medio/máx.) | Primitivas | VRAM |
|---|---|---|---|---|---|---|---|
| Bajo | Compatibility | 15,2 | 66,0 | 79,1 | 310 / 636 | 56 k | 25 MB |
| Medio | Compatibility | 10,0 | 99,9 | 116,1 | 623 / 892 | 104 k | 32 MB |
| Alto | Compatibility | 7,7 | 129,1 | 147,7 | 636 / 900 | 142 k | 53 MB |
| Ultra | Compatibility | 7,7 | 129,2 | 146,5 | 992 / 1320 | 215 k | 51 MB |
| Bajo | Forward+ | 7,8 | 127,6 | 147,3 | 274 / 413 | 57 k | 207 MB |
| Medio | Forward+ | 7,7 | 129,3 | 148,7 | 416 / 554 | 100 k | 236 MB |
| Alto | Forward+ | 7,8 | 128,3 | 146,9 | 490 / 630 | 140 k | 291 MB |
| Ultra | Forward+ | 7,6 | 130,9 | 148,0 | 817 / 943 | 215 k | 541 MB |

- Por perfil difieren las llamadas de dibujo, las primitivas (las cascadas de sombra) y la VRAM (el atlas 8192 y SSR). En el VM los FPS los limita la CPU (2 núcleos sin GPU), así que no sirven para medir el coste de GPU: hay que medirlo en la HP Pavilion y en el celular (`horda-beta/?bench=1&quality=ultra`).
- Ultra solo para GPU dedicada: suma unos 250 MB de VRAM y 1,7 veces las llamadas de dibujo de Alto.

### Pruebas (93 → 99, `GODOT_TEST_ONLY=calidad`)
1. Los 4 perfiles aplican valores crecientes (≥ 4 parámetros suben de un perfil al siguiente) y Bajo sigue sin sombras.
2. Ultra se guarda y se carga; los cfg antiguos 0–2 cargan igual; Auto nunca elige Ultra.
3. Web/móvil sobre Ultra: sin MSAA, destellos ni SSR; bilinear, sombras acotadas y menos densidad.
4. Cambio en caliente: sin luces nuevas, pools y colisiones iguales; la pausa marca lo que requiere reinicio.
5. Topes de uso: en Bajo, 30 efectos usan ≤ 20 emisores y solo 4 dueños reciben cinta; en Ultra los 6.
6. Reiniciar escena reaplica el perfil (sombras de 4 cascadas, SSR, SSAO y densidad) y los zombis nuevos usan la distancia del perfil.

### Siguiente
- Fase C: menú de pausa nuevo con Reiniciar oleada y Reiniciar partida.
- Etapa Modelos (propuesta, pendiente de OK): primitivas `HullMesh` (placas cónicas o achaflanadas, piezas torneadas), siluetas nuevas para los 7 chasis y los zombis, y paneles en el shader. Mismo presupuesto de mallas y sin luces nuevas.

## Etapa Modelos · M1 + M2 (2026-12-14)
Rama `etapa-modelos-m1`. Técnica procedural (sin Blender), piloto GV-3 + zombi runner.

**M1 · `HullMesh` + `MeshMerge`**
- `scripts/core/HullMesh.gd`: `shaped()` (caja biselada en tronco de pirámide, cuña o placa inclinada), `lathe()` (pieza torneada: articulaciones con anillos, toberas) y `blob()` (volumen orgánico con bultos). Misma convención de color de vértice que `BevelMesh`, con caché.
- `scripts/core/MeshMerge.gd`: junta las piezas estáticas hijas directas de cada pivote en una sola malla (`HullMerged`). Las piezas de casco van en UNA superficie con un material único (`use_role_table` en `mecha_hull`: tabla de color/metálico/rugosidad/desgaste/energía/rim/calor por rol; CUSTOM0 = posición local + rol, CUSTOM1 = normal local, así los paneles se ven igual). Otros materiales: una superficie por material.
- No se fusionan las piezas que el código busca o anima: `ChassisBuilder.MERGE_KEEP_NAMES` (Rifle, Cannon, JetGun, Visor, Saya, Core) y `MERGE_KEEP_PREFIXES` (Scarf, Wheel, Flame, BerserkVent, rotores, Vane, UnitMark, Model_). Zombis: placas del bruto y saco del escupidor quedan sueltos; piel + hueso en una superficie (`zombie_skin` con `merged`).
- Interruptores: `ChassisBuilder.merge_enabled`, `Zombie.merge_enabled`. Informe: `res://tools/model_report.tscn`.

**M2 · piloto**
- GV-3 (`_v2`): torso, muslos, espinillas, pies, brazos, pelvis y cintura en tronco de pirámide; articulaciones torneadas; toberas en campana; hombreras en capas con rejilla; pistones de rodilla y codo; tomas de aire, flancos y abdomen segmentado. Cabeza y mochila siguen siendo los `.glb` de `gv3`.
- Runner: piel con `HullMesh.blob`, cresta de púas y garras.
- Capturas: `res://tools/snap_models.tscn -- <png> <ángulo> mecha|zombis`.

**Medido (VM, llvmpipe, Compatibility)**
| | Antes | Después |
|---|---|---|
| Superficies por mecha (forma robot) | 72–98 | 21–32 (−60 a −72 %) |
| Superficies por zombi | 22–30 | 11–15 (−40 a −63 %) |
| StressBench Bajo 1080p: draw calls media / máx | 338 / 511 | 288 / 396 |
| Primitivas | 57 k | 65 k |
En la VM solo hay ~5 zombis vivos (CPU lenta): con horda real el ahorro por zombi pesa más. El resto de llamadas es la arena: la meta ≤ 180 en Bajo queda para M4 (LOD + arena).

Pruebas: 103 (99 + 4 `modelos`). `GODOT_TEST_ONLY=modelos`.

## Integración 2026-12-14: 4.9a + UI escalado A+B + Modelos M1+M2 en `main`
- La rama `etapa-4.9a-vuelo-inercia-v2` integra `main` (UI A+B) y `etapa-modelos-m1`. Conflictos solo aditivos (listas de `test_runner.gd`, secciones de este documento) y el build de `horda-beta/`, que se rehízo.
- Interacción encontrada: las estelas aéreas del robot (4.9a) se encendían justo al volver de caza a robot en pleno vuelo y rompían `_test_vehicle_trails` ("sin colas al volver a robot"). Arreglo en `MechaController`: `AIR_TRAIL_HOLD_AFTER_TRANSFORM` = 1 s sin estelas aéreas tras la transformación. La prueba no se modificó.
- Suite: **109/109** (87 + 6 vuelo + 6 ui + 6 calidad + 4 modelos).


## Etapa E4 · Mecha real, parte 1 (2026-12-23)
Rama `etapa-e4-mecha-real`. Puntos 1, 2, 3 y 7 del plan aprobado. Sin luces, nodos dinámicos ni shaders nuevos.

**Movimiento (`scripts/mecha/MechaPose.gd`, sustituye al vaivén por senos de `MechaController`)**
- Causa del "brazos hacia atrás": el codo tenía el signo invertido en los 7 (−14° quieto, −31° corriendo). Ahora flexiona hacia delante.
- Cadera → avance y torso/cabeza → mira, con límites (`HIP_LIMIT`, `TORSO_LIMIT`, `NECK_LIMIT`) y amortiguación según `mass`. Hacia atrás camina en reversa.
- Piernas con cinemática inversa: el pie apoyado se queda en el suelo. La zancada máxima sale del largo de la pierna.
- Muelles de altura e inclinación: pisada, aterrizaje, arranque y frenada.
- `facing_yaw`, colisión, velocidad y firmas públicas no cambian.

**Puntería**: cada antebrazo apunta al punto de mira desde su hombro. M-9: `ArtilleryYoke` (nuevo pivote) apunta y `ArtilleryMount` sigue haciendo el retroceso.

**Táctil**: preset MOBA con ESPADA y SALTO en columna; FORMA, HANGAR y BLANCO en riel superior; selector de formas hacia abajo. `controles.cfg` lleva `layout/version = 2`: un Clásico o MOBA anterior pasa una sola vez al diseño nuevo (se conservan sensibilidad, escala y opacidad; las posiciones a medida se reinician). HUD táctil sin teclas de PC y sin las filas que ya muestran los botones.

**Otros**: `WaveDirector.start()` ignora zombis ya liberados.

Pruebas: **149/149** (142 + 7). `GODOT_TEST_ONLY=mecha_real`.

**Parte 2 (pendiente)**: puntos 4, 5 y 6: hombros unidos, cuello, pistones, faldones, placas, toberas; shader y hangar; inercia de vuelo, empuje y cámara. También puntas flotantes de Kage e IGNIS y bruma al sol.

## Etapa E4 · Mecha real, parte 2 (2026-12-23)
Rama `etapa-e4-parte2`, encima de E5 (estilo cómic, GV-3 de Blender, daño por zonas). El GV-3 no cambia; aplica a los otros 6 chasis.
- `ChassisBuilder._mechanics()`: clavícula y zócalo entre pecho y brazo, trapecio, cuello con anillos, gorguera, abdomen en láminas, tapas de cadera, pistones, codera, espinillera, talón y manos con dedos. Cuelga de pivotes existentes: se funde en su malla.
- Pivotes nuevos: `Skirt_L/R` (el muslo levanta el faldón) y `Nozzle_L/R` (tobera orientable; `ThrusterFX_*` cuelga de ella). Los mueve `MechaPose._update_plates`.
- Corregido: puntas de hombrera del Kage y base de la cresta y del halo del IGNIS, que flotaban.
- `QuickBoost`: el empuje sube en 35-80 ms según la masa, con la misma distancia total. `CameraRig`: alabeo lateral de 1,2 grados en suelo y 2,6 en aire (`bank_*_deg`).
- Pruebas: **157/157**. `GODOT_TEST_ONLY=mecha_forma`.
- Pendiente: pintura e iluminación del hangar, resto de chasis en Blender, FPS reales.

## Controles: teclas seguras en web y táctil más claro (2026-12-24)
Rama `etapa-controles-pc-tactil`. Puntos 1 a 4 del plan aprobado.

| Acción | Antes | Ahora |
|---|---|---|
| Bajar / freno de mano (PC) | Ctrl (Ctrl + W cierra la pestaña) | **Z** · Ctrl sigue solo en el `.exe` |
| Dash (PC) | Shift ×2 | **C** · Shift ×2 sigue igual |
| Guardián / tercera forma (PC) | C | **T** |
| Mantener ATAQUE a < 6 m (táctil) | Golpe pesado | **Ráfaga**, igual que lejos (toque = espada) |
| Golpe pesado (táctil) | Mantener ATAQUE cerca o ESPADA | **Mantener ESPADA**, también con los gestos apagados |
| BLANCO y FORMA (táctil) | Riel superior, ~6 mm | **~9 mm**, columna a la izquierda del arco del pulgar |

- `shell.html`: `beforeunload` pide confirmación al cerrar o recargar en plena partida (solo PC, solo jugando).
- Mando sin cambios. El selector de formas se abre hacia la izquierda y arriba.
- **Vuelo táctil**: SUBIR (el mismo sitio de SALTO) y BAJAR justo debajo, en caza, guardián y helicóptero; arrastrar desde ellos gira la cámara. BOOST ya no sube: en vuelo solo hace dash. En guardián, ESPADA pasa a `melee_air`.
- Pruebas: 172. Se actualizaron tres que fijaban la conducta anterior: `_test_moba_auto_melee_priority`, `_test_sprint_dash_keys` y `_test_e4_touch_rail`.
- Captura: `tools/snap_touch.tscn -- <prefijo> [chasis]`.

## Comandos en pantalla y COMBOS (2026-12-24)
Una sola fuente, `scripts/ui/MoveList.gd`: lee las teclas y el mando del Input Map y los golpes, daños y costes de los `.tres`. Para cambiar una tecla se toca solo `InputSetup`; la ayuda se actualiza sola.

- **Partida (PC y mando)**: `CommandPanel` bajo el panel de horda, siempre visible, a la mitad de opacidad durante un combo. Cambia con la forma, el robot y el último control usado (teclado, Xbox, PlayStation). Se apaga en Ajustes → Controles. Sin sitio (pantalla dividida) queda la línea de ayuda de antes.
- **Celular**: `TouchControls.begin_guide()` numera los botones y dice qué hace cada uno. Sale sola la primera vez (`touch_guide_seen`) y se repite desde Pausa → Ver botones en pantalla.
- **COMBOS** (`MovesView`): última pestaña de Ajustes, botón en Pausa y **F1**. Robot, control y categoría. Con mando, LB/RB cambian de robot.
- **FRENO** táctil en moto, transporte, acorazado y jeep (Clásico y MOBA).
- **TITÁN-01**: su combo tiene 2 ligeros, así que «tres ligeros + pesado» daba lanzador y nunca remate. `MeleeSystem._looped` cuenta el tercero seguido. Los otros 6 no cambian.
- Pruebas: 183 (`GODOT_TEST_ONLY=comandos`). `_test_hud_readability` comprueba ahora el panel en lugar de la línea de ayuda.
- Capturas: `tools/snap_commands.tscn -- <carpeta>`.

**Recorrido de prueba en Chrome (PC, toques y mando simulados), corregido:**
- Mando en menús: Godot 4.7 no asigna A ni B a `ui_accept`/`ui_cancel`; no se podía elegir robot ni usar la pausa. `InputSetup._bind_menu_pad`; B vuelve atrás en `PauseMenu`.
- PlayStation en web: Godot da el mismo nombre a todos los mandos; `PadGlyphs` pregunta al navegador. Símbolos dibujados con trazos en `KeyRow`.
- COMBOS en celular: la lista se arrastra con el dedo (`MovesView._touch_scroll`).
- Pruebas:  (con los ajustes de calidad integrados).

## Nivel 1 con final, tutorial y medición (2026-12-25)
- **Nivel** = `LevelData` (`data/levels/level_01.tres`, lo genera `DataBuilder._build_levels`): oleadas 1 a 5, la última con el Coloso. Sin nivel (`null`) es Supervivencia, igual que antes. `WaveDirector.start(nivel)`; al superar `last_wave` pasa a `Phase.VICTORY` y emite `level_completed`; `continue_survival()` sigue la misma partida sin final.
- **Hangar inicial**: botones NIVEL 1 / SUPERVIVENCIA. Hasta superar el nivel 1, abre en NIVEL 1. CONTINUAR recuerda el nivel (`RunSave.level` y `time`; los guardados viejos son Supervivencia).
- **Victoria** (`LevelResult`): tiempo de combate (sin descansos), mejor marca, bajas y puntos. Repetir empieza sin mejoras ni piezas.
- **Progreso permanente** (`LevelProgress`): en `user://progress.cfg`, aparte de la partida guardada.
- **Tutorial** (`TutorialCoach`): moverse, disparar, espada y transformar durante la oleada 1, en cualquier orden. Sale una vez; se salta con Enter, cruceta abajo o tocando el panel.
- **En línea**: el nivel viaja en la instantánea (`NetCodec.VERSION` 2). Sin Coloso; el invitado ve la victoria y espera al anfitrión. No se puede repetir el nivel dentro de la sala.
- **Medición** (`Telemetry`): ver `docs/METRICAS.md`.
- Pruebas: 193 (`GODOT_TEST_ONLY=nivel`, 5). Capturas: `tools/snap_level.tscn -- <carpeta> [touch] [moba]`.

## E11 · Peso, cabinas propias y cifras (2026-12-26)
- **Zombis** (`Zombie._shove`, `lift_speed`, `_leap`): los empujes se fijan en metros. Lanzador = 3 m (`LAUNCH_APEX`), salto del Enjambre ≤ 2 m (`LEAP_APEX`) y nunca hacia un blanco más de 4 m por encima (`LEAP_REACH`). Gravedad completa en el aire. Desde masa 1,7 (Escudero, Blindado) no se despegan. Antes, una explosión por debajo podía subirlos más de 40 m.
- **Robot** (`MechaController`): `start_weight`, `stop_weight`, `turn_rate_max` y `fall_weight`, repartidos por √masa. `_slam` (aterrizaje) y `_crush` (pisada) aplastan a los de hasta 5,2 m; `FX.ground_crack` agrieta el suelo (`art/fx/ground_crack.gdshader`). `_update_air_pass`: en el aire atraviesa a los enemigos y al tocar suelo los aparta; antes rebotaba o quedaba de pie sobre ellos.
- **Cabinas** (`CockpitView.Kind`, mallas en `CockpitMesh`): robot, caza, moto, blindado, jeep y helicóptero. Solo el alabeo mueve la vista, para no desviar la mira. El balanceo de Ajustes en 0 lo quita todo. Conduciendo desde dentro, A/D giran también la vista (`steer_follow`).
- **Cifras**: `HangarScreen.stat_rows` da km/h, PV y daño/s; `AbilityCallout` muestra la habilidad usada y suma su daño en vivo (cuenta todo el daño del jugador mientras dura).
- El salto propio del lanzador bajó de 17 a 10,5 m/s: el combo aéreo es más corto.
- Pruebas: `GODOT_TEST_ONLY=peso` (6). Capturas: `tools/snap_cockpits.tscn -- <carpeta>`.

### E11, segunda entrega: derribo, aviso del salto y Avispa atascada
- **Oleada que no terminaba**: una Avispa podía salir por encima del muro y quedar atascada fuera (en `LevelBench`, 4 de 14 partidas sin terminar; en la que se registró, quedaba solo ella). `DroneZombie.BOUND` 114 m, y parada mira hacia donde quiere ir. `LevelBench` lista a los enemigos vivos si la partida no termina.
- **Derribo**: quien cae de AIRBORNE queda tendido (`_down`, `_lying`, `_lay_down`) y se levanta en `DOWN_TIME` 1 s.
- **Aviso del salto**: `POUNCE_WINDUP` 0,28 s agazapado. Usa WINDUP: no hay estado nuevo en la red.
- **Masa en los golpes**: `MeleeSystem.heft()` escala arrastre, pausa de impacto y sacudida. El daño no cambia.
- Medidor `tools/bench/HitBench.tscn` (altura, aire y arrastre por golpe) y capturas `tools/snap_weight.tscn -- <prefijo>` con `--fixed-fps 60`. Pruebas en el filtro `peso`.

### Correcciones tras la prueba en línea del 12-27
- **Avispas mudas**: el contador de turnos de disparo (`DroneZombie._shooters`) no bajaba si la escena se recargaba con Avispas disparando. `_exit_tree` devuelve el turno.
- **Caer junto a una Avispa**: `Zombie.body_radius()` suponía una cápsula y la Avispa usa una esfera (error de script).
- **Pantalla completa**: el botón ya no tapa CABINA en celular ni la oleada en PC.
- **Dos pestañas en el mismo PC**: `GavGuard` ya no toma la otra partida abierta como un cierre inesperado (Web Locks).

## E12 · Combate de guerra, Resistencia y TOP mundial (2026-12-27)
- **Disparos** (`FX.muzzle_flash`, `shell_trail`, `ground_blast`, `Projectile._tracer`): lengua de fuego, humo que queda, polvo bajo el cañón y trazador con núcleo blanco. `WarDebris` dibuja casquillos, marcas, llamas y cortes en 4 mallas múltiples, sin física ni luces.
- **Impacto según material** (`FX.surface_of`, `impact_on`): metal = chispas, carne = residuo, concreto = polvo y marca de 14 s. El destello blanco del enemigo bajó de 0,8 a 0,16 de opacidad por bala.
- **Error antiguo**: los emisores de partículas reciclados se interpolaban y las partículas nacían entre el efecto anterior y el nuevo. Van con la interpolación apagada.
- **Espada** (`MeleeSystem.contact_point`, `_brake_on`, `bite`): el golpe sale en la piel, deja un corte al rojo 1,5 s, la hoja se clava y el robot se frena según la masa del enemigo. Tiempos, daño y cancelaciones no cambian.
- **Sonido**: `mix_sfx.py <colección> war` rehace ráfaga (4), cañón (3), espada en carne (3) y en metal (3, `SFX_MetalCut`). El calibre y la masa bajan el tono (`WeaponSystem.primary_pitch`, `heavy_pitch`).
- **Resistencia** (`WaveDirector.start_endurance`): 3 vidas, sin aliados, sin reiniciar oleada y sin guardado (cerrar el juego sería una vida gratis). Puntos: bajas × oleada; cadena < 4 s, +5 % por baja hasta ×2; tiempo, 1 × oleada por segundo hasta 90 s por oleada; oleada superada 50 × oleada; sin daño 100 × oleada. Desde la oleada 6 la horda pega 7 % más por oleada (`Zombie.threat`).
- **TOP** (`Leaderboard`, `RankBoard`, `EnduranceResult`, `tools/online/top.sql`): hoy, semana e histórico, un puesto por jugador. Solo se publica con el botón. El servidor exige que el tiempo haya pasado de verdad, que los puntos sean posibles para la oleada y acepta cada partida una vez. El puntaje se calcula en el equipo del jugador: no frena toda trampa. Moderación: instrucciones al inicio de `top.sql`. Si cambian presupuestos, puntos por enemigo o bonos, actualizar `top.presupuesto` y `top.maximo`.
- Pruebas: filtros `guerra` (2) y `resistencia` (4). Capturas: `tools/snap_war.tscn -- <carpeta> [touch]` con `--fixed-fps 60`.

## E13 · Ritmo de combate (2026-12-27)
- **Cortar con dash** (`MechaController.can_dash_cancel`, `pay_dash_cancel`, `cancel_energy_cost` 8): cuesta el dash más 8 de energía. En la espada, los pesados tardan hasta 0,14 s más (`MeleeAttack.HEAVY_CANCEL_DELAY`); pasada media recuperación vuelve a ser gratis. Sin reserva hay que esperar ese momento.
- **Cañón** (`WeaponSystem.dash_cancel_shot`): un dash en los 0,5 s siguientes deja la recarga en 30 % (ligero) a 60 % (TITÁN-01). El calor y la energía limitan la cadena.
- **Aterrizaje** (`drained`, `landing_lag`, `_land_energy`): caer con reserva recarga energía a los 0,12 s; si en el aire la energía bajó de un dash, el robot queda clavado 0,36 a 0,6 s según su masa (puede disparar). Solo en forma robot.
- **Visor**: una marca por dash en el arco de energía, destello blanco al cortar, "SIN IMPULSO" y "ATERRIZAJE PESADO"; el aviso bajó para no tapar las cifras de la mira.
- Pruebas: filtro `ritmo` (4). En línea, el destello solo lo ve el anfitrión.
- LevelBench antes de integrar la E12 (7 semillas, piloto al azar): combate 224 → 272 s y Coloso 111 → 150 s de media, 0 caídas. Falta calibrar con personas.

## E14 · Combate híbrido, entrega 1 (2026-12-27)
- **Misiles** (`Projectile`, forma `"missile"`; `ProjectileMesh`): cuerpo con aletas, 0,13 s de expulsión, encendido, espiral que se cierra a 26 m y estela a distancia fija. Si su blanco cae, busca otro a ≤ 60 m. Explota con `CombatFX.blast`.
- **Nubes** (`CombatFX`, `art/fx/puff.gdshader`): estelas, fuego y polvo en 1 llamada de dibujo; la CPU escribe cada nube una vez y el shader la mueve. `FX.explosion` también las usa. Casquillos, marcas y llamas siguen en `WarDebris`.
- **Fijación múltiple** (`WeaponSystem.marks`): mantener SALVA > 0,22 s marca hasta un enemigo por misil (cono de 38°, 200 m, con línea de visión) y al soltar se reparten. El toque sale al soltar; la purga, al pulsar. En celular: mantener SALVA sin arrastrar. En línea el invitado reparte igual, pero no ve los rombos.
- **Munición** (`WeaponSystem.GUNS`): trazadora, `beam`, `plasma` o `shell` según el robot. Solo las balas botan casquillos.
- **Combos de 5** (`data/melee`, generado por `DataBuilder`): `MeleeStep.sweep` elige la postura de cuerpo entero (`MeleePoses`) y el corte cae en la ventana que daña. Durante el golpe los pies se plantan (`MechaPose._melee_w`). Más masa = combo más lento.
- **Quemarropa** (`MeleeAttack`, `kind: shot`): tras conectar, disparar suelta 3 balas (×1,5) o el cañón y el siguiente ligero sigue la cadena. La salva sale en mitad de un golpe sin cortarlo.
- **Rebote**: el derribado rebota una vez, a ~0,3 m. Sin malabares altos (decisión del usuario).
- Pruebas: filtro `combate` (7). La lista de COMBOS pasó de 7 a 8 filas por el movimiento nuevo. Capturas: `tools/snap_combat.tscn -- <carpeta> [misiles] [disparos] [golpes] [quemarropa]`.
- Entrega 2 (aprobación pendiente): dos armas a la vez, partes que se rompen y saltan, habilidades que se cargan al encadenar.
- LevelBench nivel 1, antes de integrar el dash de la E13 (2 semillas): 217 y 185 s, 0 caídas; `main` de entonces, 269 s y una sin terminar. El combate es algo más rápido: falta calibrar con personas.

## E15 · Mapa de 480 m, misiones, Coloso por fases, música y taller (2026-12-27)
- **Mapa** (`tools/ArenaDistricts.gd`, `scripts/world/`): muros de ±120 a ±240 m (`ArenaMap.HALF`), 4 veces el área. El centro no cambia. Norte: planta de energía; este: puerto seco; oeste: aeródromo; sur: barrio alto; esquinas: tanques, coloso caído, plaza y vagones. Una malla por material y distrito. Tras tocarlo: `tools/build_scenes_cli.gd` y actualizar `ARENA_FINGERPRINT`.
- **Caminos** (`ArenaMap.route`, `Zombie._steer`): rejilla de 4 m horneada en `Arena.tscn`; solo se usa si algo tapa al blanco. `WaveDirector._recall_strays` acerca a quien quedó a más de 165 m y fuera de la vista.
- **Rompibles** (`Breakable`): contenedores, camiones y tanques que estallan. En línea no se rompen: el invitado no simula daño.
- **Misiones** (`MissionDirector`, `LevelData.missions`): oleada 2 reactor, 3 transporte, 4 balizas. En Supervivencia se repiten cada 5 oleadas. No hay en línea ni en Resistencia (el TOP compara partidas iguales; el kit tampoco entra). Nadie se atasca: al transporte se le revienta una rueda a los 70 s y las cúpulas se agotan a los 75 s.
- **Coloso**: `stage` 2 y 3 (66 % y 33 %), charcos (`AcidPool`), rompe estructuras, entrada y caída con cámara (`BossCinema`, se salta con cualquier botón). Vida 5200 → 7200.
- **Música** (`MusicDirector`, `tools/audio/make_music.py`): calma, combate, jefe y victoria. En web la toca la página (`window.GavMusic`) desde `music/`, fuera del `.pck`.
- **Radio** (`RadioScript`): toda la historia en un archivo. **Taller** (`PilotProfile`, `WorkshopPanel`): nivel 1 a 20, kit de salida de hasta 4 piezas y 8 pinturas, en `user://piloto.cfg`.
- **Corregido**: un blanco liberado rompía `WeaponSystem`; al repetir una oleada desde la 2 no había pausa.
- Pruebas: filtro `misiones` (13); se aceptan varios filtros separados por coma. Medidor: `LevelBench -- --missions=1`. Capturas: `tools/snap_missions.tscn -- <carpeta> [touch]` con `--fixed-fps 60`.

### Ajuste del Coloso (2026-12-28)
- Vida 7200 → 6000 en todos los modos (`boss.tres` y `DataBuilder`). LevelBench, 7 semillas por caso, 2 aliados. Duración media del Coloso con 7200 / 6000 / 5200: piloto que apunta (`--missions=1`) 53 / 52 / 42 s; piloto al azar 198 / 132 / 132 s. 0 caídas en el Coloso.
- La oleada 4 (balizas) dura 106 s de media con el piloto que apunta y concentra las 2 caídas de las 21 partidas. Falta separar cuánto se debe a las balizas y cuánto a la horda.

## E16 · Impacto y vuelo (2026-12-28)
Referencia del usuario: un video con SPARE (vuelo, humo, escala) y un juego de mechas en el desierto. Se mantiene el estilo cómic con efectos realistas; diseños propios.
- **Humo pesado** (`CombatFX.smoke_column`, `plume`, `art/fx/plume.gdshader`): columna negra y nube clara de hasta 7,5 s, en su propia lista de 260 nubes y 1 llamada de dibujo. Explosiones de radio ≥ `FX.BIG_BLAST` (4,5) y proyectil pesado. Dura menos en perfiles bajos. A menos de 15 m de la cámara se abre en trama para no tapar la vista.
- **Onda de presión** (`FX.shock_dome`, `shock_dome.gdshader`): esfera que solo se ve de canto. Pool de 5, sin luces ni lectura de pantalla.
- **Restos ardiendo** (`BurningWreck`): `launch` copia las mallas de una pieza, la lanza, rebota y arde; `fire` es un foco fijo. Tope de 8. Lo usan las 4 partes del Coloso, su cuerpo, los tanques y las misiones. No hacen daño.
- **Propulsores** (`Thrusters`): `cold` = encendido rojo y corto (0,24 s); `glow` = luz del chorro sobre el casco, calculada en `mecha_hull` (`jet_glow`, `jet_from`, `jet_color`); `retro` = dos chorros en V desde el pecho al frenar o ir hacia atrás, solo en robot. Se crean al usarlos por primera vez.
- **Cámara** (`CameraRig`): base 13,5 → 15 m, +3 m con propulsores a tope; frente al Coloso (`boss_k`) se aleja, sube y se corre al hombro sin mover la mira. Una explosión a menos de 45 m la empuja al lado contrario.
- **Cadena aérea** (`AirChain`): en el aire, alternar dash, cañón, salva y corte (1,7 s entre acciones, con un enemigo a < 90 m). Desde el segundo eslabón, cada uno devuelve 5 de energía y adelanta la habilidad un 10 %. Con 2 o más, la caída de espada cierra: +15 % de daño por eslabón, hasta ×1,75. Fila nueva en COMBOS (9) y rótulo en el visor.
- Límites: en línea, el invitado no ve el rótulo de la cadena ni los chorros de frenado; el resto de efectos depende de lo que ya se replicaba.
- Pruebas: filtro `impacto` (6). Capturas: `tools/snap_impact.tscn -- <carpeta> [explosion] [propulsor] [coloso] [cadena]` con `--fixed-fps 60`.
- Pendiente: FPS reales en celular y PC (es más carga que E15) y opinión del usuario.

## E17 · Combate híbrido, entrega 2 (2026-12-28)
- **Fuego doble** (`WeaponSystem._update_dual`, `dual_firing`): con los dos gatillos, el otro brazo dispara ráfaga además de su cañón (60 % de la cadencia, 85 % del daño). Más calor y dispersión ×1,8. Miniguns gemelas: las dos a la vez. En celular entra solo tras 0,8 s de ATAQUE con la Temperatura bajo 60 %.
- **Miembros** (`Zombie._hurt_limb`, `sever_arm`, `cripple_leg`, `limbs_lost`): brazo arrancado = −35 % de daño cuerpo a cuerpo cada uno; pierna rota = 60 % de velocidad, cojera y sin salto. La ruptura arranca un brazo (menos al Enjambre). El Escudero no los pierde con el muro entero. La Avispa suelta sus rotores (`PlateDebris.launch_limb`, tope de 18); las partes del Coloso son de `BurningWreck` (E16). En red van en 3 bits libres de cada enemigo.
- **Carga de la habilidad** (`MeleeSystem.skill_charge`, 0 a 3): variar golpes +0,34, repetir +0,10, arrancar pieza +0,40 (Enjambre, la mitad). Cada nivel: +25 % de daño y +8 % de alcance al especial del robot (Berserker: +1 s). Cada golpe acorta la recarga 0,3 s. Sin pegar 5 s, se pierde. No afecta a las habilidades de vehículo. En línea el anillo solo lo ve el anfitrión.
- Pruebas: filtro `piezas` (5). Capturas: `tools/snap_combat.tscn -- <carpeta> [doble] [piezas]`.
- LevelBench `--missions=1`, semillas 3 y 6: 267 y 264 s, 0 caídas (E15: 189 y 240 s).

## E18 · Las dos vistas, cabina y tercera persona, al mismo nivel (2026-12-28)
Referencia del usuario: un video en cabina con arma enorme al lado, fogonazos y casquillos. Se mantiene el estilo cómic y el atardecer. B / cruceta derecha / CABINA siguen alternando y el juego recuerda la última vista. Los escenarios apocalípticos quedan para otra etapa.
- **Señal única** (`WeaponSystem.muzzle_fired`): cada fogonazo propio, también el del segundo brazo. `MechaController._on_muzzle_fired` la reparte a cuerpo, casco, cámara y cabina. Solo aspecto: daño, cadencia y puntería no cambian.
- **Cabina** (`CockpitMesh._robot`): montantes blindados inclinados con ventanilla lateral, dintel, refuerzos y franjas de aviso (superficie 8). El pecho propio no se dibuja (en los colosos tapaba el tablero). `MechaPose._update_cockpit_arms` sube y acerca los hombros solo mirando desde dentro (`COCKPIT_ARM`); el disparo sigue saliendo de la boca visible. En el M-9 el ojo se corre a la izquierda para que el obús no tape la mira.
- **Disparo en cabina** (`CockpitView.on_shot`): luz sobre el tablero del lado del arma (`flash` en `cockpit.gdshader`), velo cálido solo con el cañón, y casquillos frente al vidrio (9; 4 en celular). `CombatFX.inside` achica y acorta el humo para no tapar la mira.
- **Tercera persona**: `MechaPose.recoil` (el hombro que dispara se va atrás, el pecho cede), `gun_glow` en `mecha_hull` (fogonazo sobre el casco, sin luces) y un resplandor dibujado por delante del robot, que antes tapaba su propia boca.
- **Cámara** (`CameraRig.gun_kick`, `footstep`): muelle que gira solo la imagen; la mira sale de `pitch_node` y no se desvía. Con "Balanceo de la cabina" en 0, dentro de la cabina no se mueve nada, tampoco por explosiones.
- **Cambio de vista**: arco por encima del hombro, robot oculto al cruzar el casco (`_veiled`), encendido del visor con sonido y, al salir, la cámara se abre de más un momento (`reveal_spring`).
- Pruebas: filtro `vistas` (3). Capturas: `tools/snap_vistas.tscn -- <carpeta> [chasis,…]` con `--fixed-fps 60`.
- Límite: en línea, el invitado no ve estos efectos de sus propios disparos. Pendiente: FPS reales en celular y PC, y opinión del usuario (mareo, cantidad de fogonazo).

## E19 · Sobriedad y armas separadas (2026-12-29)
- **Con dos armas solo se dispara** (`MechaController.can_swing`): ni CORTE, ni toque de ATAQUE, ni F golpean. La habilidad de cada robot vale con cualquier equipo. El botón táctil que cambia de equipo se llama ESPADA / ARMAS y CORTE solo aparece con la espada.
- Se quitaron el disparo a quemarropa y la salva en mitad del golpe (E14). La cadena aérea se cierra sacando la espada.
- **Propulsores** (`visible_thrust`, `Thrusters.WIDTH/LENGTH`): sin llama al caminar ni al deslizar; solo dash, BOOST, Full Burst, salto y vuelo. Piernas solo a plena potencia. Sin chorros de frenado en el pecho (E16). Estela solo en dash o BOOST.
- **Franjas y toberas** (`ChassisBuilder._sober_trim`, meta `trim` del visual): material propio, apagado en reposo y caliente al empujar. Siguen encendidos ojos, visor, sensores y faros. Firelord conserva su fuego.
- Los aliados y el piloto de LevelBench sacan la espada de cerca y vuelven a las armas de lejos.
- Pruebas: filtro `sobrio` (3). El runner saca la espada solo al pulsar un golpe (`_arm_for`); la regla se prueba a mano.
- **Revisión en la build web, modo celular (2026-12-29)**: la guía de botones ya no promete espada al tocar ATAQUE con las armas, y la radio del escuadrón sale bajo "Primeros pasos" en vez de taparlo (`MissionHUD.radio_rect`).

## E20 · El mapa se usa entero (2026-12-29)
Pedido: "que se podría mejorar, que el escenario sea más grande". El mapa sigue en 480 m: se sentía chico porque todo pasaba cerca del jugador. Ampliar a 720 m queda para cuando haya FPS medidos en celular y PC.
- **Sectores** (`ArenaMap.SECTORS`, misión `sweep` en `MissionDirector`): la oleada 1 va del centro al Puerto Seco; en Supervivencia, las oleadas 6, 11, 16… recorren tres distritos que rotan (`route_for`). Cada sector suelta su parte del presupuesto (`_sector_spent`) y nadie aparece hasta que llegas; a los 32 s (`TRAVEL_MAX`) la horda sale donde estés. La amenaza total de la oleada no cambia.
- **Aparición por zona** (`WaveDirector._pick_in_area`, `spawn_area`): dentro del sector y a más de 42 m del jugador. En las balizas, el 60 % guarda la más cercana. `_recall_strays` sigue usando al jugador.
- **Repetidor aéreo** (`MissionTarget.Type.RELAY`): flota a 78 m sobre el último sector y retiene la oleada. A los 45 s baja a 30 m: ningún robot se queda sin alcanzarlo.
- **Techo** (`ArenaMap.sky`): 70 → 140 m; el caza se nivela al llegar y no gasta energía empujando contra él. `MechaController._stay_inside`: por encima del muro ya no se puede salir de la arena (antes sí). Un tercio de las Avispas patrulla a 26–36 m sobre su blanco (`fly_high`).
- **Fondo lejano** (`ArenaBuilder._far_city`, `art/env/far.gdshader`): ciudad arrasada, dos cordilleras y siete columnas de humo hasta 1060 m. Una malla, 1 llamada de dibujo, 6848 triángulos, sin luz, sombras ni colisión. Su tono lo fija `ArtStyle.apply_scene`.
- **Resistencia no cambia**: sin sectores, techo de 70 m y sin patrulla alta ni borde nuevo; el TOP sigue siendo comparable. En línea no hay misiones: solo cambian techo, borde, patrulla alta y fondo.
- Pruebas: 3 nuevas en el filtro `misiones`. LevelBench `--missions=1`, semillas 3 y 6: 296 y 283 s, 0 caídas; la oleada 1 dura 79 y 72 s. Capturas: `tools/snap_missions.tscn` (`sector_viaje`, `repetidor`, `altura`).
- Pendiente: FPS reales en celular y PC, y opinión del usuario (tiempo de viaje, altura del repetidor).
- **Error antiguo corregido**: el nivel 1 exportado (web) salía sin `missions` ni `budget_mult`: Godot 4.7 descartaba los arreglos `Packed*` de `level_01.tres` al convertirlo. Desde E15 la web jugaba el nivel 1 sin reactor, transporte ni balizas, y desde `39d9efa` sin su dificultad. En Godot y en LevelBench sí estaban, por eso no se vio. Ahora son `Array[String]` y `Array[float]`; `tools/check_export.gd` lo comprueba sobre el `.pck`.
- También: `Thrusters._update_trim` escribía un error por cuadro en los modelos sin `trim`.
- **Torreta de prueba retirada** (`DummyEnemy.retire`): `Enemy_Shooter`, del prototipo, disparaba 70 de daño a 240 m, revivía y no contaba como zombi. Fuera en Nivel 1 y Supervivencia; sigue en Resistencia (TOP comparable). El flujo de Windows comprueba el `.exe` con `check_export.gd`.

## App para Android (2026-12-29)
- Preset "Android" (`export_presets.cfg`): `com.ganadev.escuadrongaviota`, arm64, Android 7 o superior, `gl_compatibility` (el mismo dibujado que la web). Misma huella que la web y el `.exe` del mismo commit: comparten salas.
- `windows-build.yml` la exporta, comprueba misiones y WebRTC, la abre en un emulador (`tools/android/probar_emulador.sh`; las capturas van en base64 al registro) y la suma a la Release.
- Firma: secretos `ANDROID_KEYSTORE_B64` y `ANDROID_KEYSTORE_PASS`. Sin ellos, clave de un solo uso: actualizar exige desinstalar y se pierde el progreso.
- "Atrás" = Esc (`PauseMenu._notification`). Pantalla completa siempre en móvil (`Settings._apply_display`).

## Rendimiento · 60 FPS estables (2027-01-01)
Medido en la laptop "ganadev" (Radeon 740M, web, 1536×1152, calidad Media, `?bench=1`): 48 → 60 FPS, CPU por cuadro 17,9 → 5,2 ms, cuadros de más de 20 ms 199 → 0 de 600. El freno era la CPU: ~1.100 llamadas de dibujo por cuadro (hoy ~250–350) y shaders que se compilaban en plena partida (tirones de hasta 0,9 s).
- **`RigMesh`**: cada robot y enemigo es UNA malla; las piezas las mueve el shader de vértices (`#define RIG`, `uniform vec4 rig[]`). Las piezas sueltas siguen existiendo como nodos sin dibujar: poses, sockets y pruebas las usan igual. El esqueleto del motor no sirve aquí: en WebGL cuesta ~0,5 ms de GPU por cuerpo. Apagado sin pantalla (`RigMesh.enabled`).
- **Enemigos horneados**: `art/models/enemies/*_rig.res`. Tras tocar un modelo de enemigo: `godot --headless --path godot res://tools/bake_rigs.tscn`.
- **`StaticBatch`**: une lo fijo de la arena por material y zona. Lo que se mueve o se rompe queda fuera.
- **`SparkFX`**: chispas y fogonazos en 2 MultiMesh calculados en la GPU, solo en estilo cómic.
- **`NoiseTex`** + `art/style/noise.gdshaderinc`: el ruido sale de una textura 3D de 32³ en vez de calcularse por píxel.
- **`HudDraw`**: HUD y controles táctiles en lotes. No usar `draw_arc`/`draw_line` suavizados en algo que se redibuja cada cuadro: cada uno es una llamada.
- **`HordeWarmup`**: bajo el velo "PREPARANDO COMBATE N %" carga audio, modelos y datos, y dibuja una vez cada efecto, proyectil, forma y pieza rota. Todo efecto o shader nuevo debe pasar por ahí. En web avisa con `window.gavWarm`. Mientras dibuja (`HordeWarmup.drawing`), el hangar no puede apagar el mundo 3D. Comprobado en Chromium: en el banco, 0 shaders enlazados en combate; en la partida normal queda 1, al desplegar.
- **`shell.html`** guarda en caché las consultas de estado de WebGL (`getParameter`, `enable`, `isProgram`…).
- Enemigos fuera de cámara: animación a media frecuencia. Con el hangar abierto no se dibuja la arena.
- Medir: `tools/bench/PerfBench.tscn` (`--frames --wave --quality --phone --static --shot --census --hitch`) o en la web `?perf=1&quality=medium&frames=600`.
- Pruebas: grupo `rendimiento` (4); total 273. Pendiente: celular físico y apps nativas.
