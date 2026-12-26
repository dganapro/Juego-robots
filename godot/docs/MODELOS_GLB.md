# Modelos .glb modulares (v3.3)

Los mechas siguen funcionando sobre el **rig procedural**: pivotes, animación, armas, espada y física. Cada pieza puede venir de un `.glb`. Lo que falte se construye por código como antes (fallback por pieza), así que se puede migrar de a una pieza.

## 1. Carpetas

```
res://art/models/
├── gv3/                  ← model_set del chasis (ChassisData.model_set = &"gv3")
│   ├── head.glb          → pivote Neck
│   ├── torso.glb         → Spine
│   ├── pelvis.glb        → Pelvis
│   ├── backpack.glb      → Backpack
│   ├── upper_arm_l.glb   → Shoulder_L   (sin _r: se espeja la _l)
│   ├── forearm_l.glb     → Elbow_L
│   ├── thigh_l.glb       → Hip_L
│   ├── shin_l.glb        → Knee_L
│   ├── foot_l.glb        → Ankle_L
│   └── vehicle.glb       → JetForm/Airframe (forma vehículo completa)
├── sr5/ titan_v/ titan01/   (mismos nombres)
└── parts/
    └── shield_kite.glb   ← PartData.model_path (+ socket, model_offset)
```

Para activarlo:
- **Chasis:** `model_set` en `tools/DataBuilder.gd`. Solo el GV-3 lo tiene (piloto).
- **Pieza:** `_part_model(id, ruta, pivote, offset, espejo)` en `tools/DataBuilder.gd`.

## 2. Convenciones de exportación (Blender → glTF 2.0 binario)

| Regla | Por qué |
|---|---|
| Origen del objeto = articulación del pivote (base del cuello, hombro, cadera…) | La pieza rota con el pivote sin desplazarse |
| Unidades de diseño: mecha de 8 m (GV-3); +Y arriba, **−Z al frente** | El rig ya escala al alto del chasis (`Rig.scale`) |
| Una malla por pieza con **una superficie por material** | 1 draw call por material y pieza |
| Material llamado con un rol: `hull_primary`, `hull_secondary`, `hull_accent`, `hull_dark`, `hull_joint`, `glow`, `glass`, `tire`, `flame` | Se sustituye por el material **compartido** del chasis (`mecha_hull.gdshader`): mismo color de escuadrón, sin texturas nuevas |
| Color de vértice R = 1 en aristas/biseles (atributo `Col`) | El shader pone el desgaste en `COLOR.r` |
| Sin colisiones, luces ni cámaras (si las hay, `ModelLibrary.sanitize` las borra) | La física usa solo la cápsula del mecha; capas intactas |
| No nombrar nodos como pivotes del rig (`Neck`, `Spine`…). Excepción: `Wheel_*` en `vehicle.glb` | `find_child` encontraría el nodo equivocado; las ruedas sí se animan solas |
| Presupuesto orientativo: cabeza ≤ 1,5 k triángulos, torso ≤ 3 k, vehículo ≤ 6 k | Web/móvil. El importador genera LOD automáticos |

## 3. Sockets

Son nodos vacíos con el nombre `Socket_<NodoDelRig>`. Al cargar la pieza, el nodo del rig se mueve a la posición del socket. Así las armas y los efectos salen del modelo nuevo.

| Pieza | Sockets recomendados |
|---|---|
| backpack | `Socket_ThrusterFX_L`, `Socket_ThrusterFX_R`, `Socket_ThrusterFX_C` |
| forearm_r / forearm_l | `Socket_WeaponMount_R` / `Socket_WeaponMount_L` |
| arma (si va en el antebrazo) | `Socket_Muzzle_Primary`, `Socket_Muzzle_Secondary` |
| foot_l / foot_r | `Socket_FootFX_L` / `Socket_FootFX_R` |
| vehicle | `Socket_JetMuzzle_L`, `Socket_JetMuzzle_R`, `Socket_JetThrusterFX_L`, `Socket_JetThrusterFX_R`, `Socket_JetWeaponMount_L/R` |

Las llamas cuelgan de los marcadores `ThrusterFX_*`: al moverse el marcador, la llama se mueve con él.

## 4. Rendimiento

- **Culling por distancia:** `visibility_range_end` de 220 m en piezas de chasis y 140 m en accesorios, además del culling por cámara de Godot.
- **LOD:** los genera el importador (`meshes/generate_lods`, definido para todo el proyecto en `[importer_defaults]` de `project.godot`). Sin animaciones importadas ni bake de luz.
- **Sombras:** las piezas pequeñas, emisivas y de cristal no proyectan sombra.
- **Materiales:** los de rol se reutilizan, no se crea ninguno nuevo por pieza.
- **Peso del build:** al exportar, Godot incluye solo la versión importada (`.scn` comprimido), no el `.glb` original.
- **Escena guardada:** `GV3.tscn` guarda el Visual procedural, sin dependencia de los `.glb`. En ejecución, `MechaController` lo reconstruye con modelos si el chasis tiene `model_set`.
- **Interruptor global:** `ModelLibrary.enabled = false` vuelve a todo procedural (calidad mínima o depuración).

## 5. Probar con el piloto GV-3 antes de migrar

1. **Muestras incluidas:** `gv3/head.glb` (casco con antena en V), `gv3/backpack.glb` (toberas con sockets) y `parts/shield_kite.glb` (escudo de la pieza «Escudo de antebrazo»). Para regenerarlas:
   ```
   godot --headless --path . -s res://tools/make_sample_models.gd
   godot --headless --path . --import
   ```
2. **Reemplázalas** por tus exportaciones de Blender con el mismo nombre.
3. **Regenera las escenas:**
   ```
   godot --headless --path . -s res://tools/build_scenes_cli.gd
   ```
4. **Prueba:**
   ```
   godot --headless --path . res://tests/TestRunner.tscn
   ```
   Lo cubre «Modelos .glb…». Verifica:
   - que se cargaron los slots;
   - que no quedan mallas procedurales en el pivote;
   - que el socket mueve la llama;
   - que se usa el material compartido;
   - el culling;
   - que no hay física ni luces;
   - el fallback con el interruptor apagado y con una carpeta inexistente;
   - la limpieza de un `.glb` «sucio»;
   - el modelo en juego y la pieza con `.glb`.
5. **Revisa a ojo:**
   ```
   xvfb-run godot --path . --rendering-driver opengl3 res://tests/Capture.tscn
   ```
6. **Cuando el GV-3 esté completo** (todas sus piezas), copia el patrón a `sr5/`, `titan_v/` y `titan01/` y pon su `model_set`.

## 6. GV-3 en Blender (E5)

- Fuente: `tools/blender/gv3_build.py` (bpy). Regenerar: `pip install bpy==5.1.2 && python3 tools/blender/gv3_build.py art/models/gv3`, luego `godot --headless --import`.
- Color de vértice: R = arista, B = oclusión. `MeshMerge.unify_model` junta cada pieza en una superficie y guarda la zona de daño en `CUSTOM1.w`.
- Mallas `Plate_*` = placas que saltan con el daño (`ZoneDamage`). `FoldFeathers` se oculta al desplegar las alas.
- Armas: `rifle.glb` y `cannon.glb` reemplazan la malla de los nodos `Rifle` y `Cannon`.
- Retratos: `tools/snap_gv3.tscn -- <prefijo> [chasis] [1 = con daño]`.

## 7. Los otros mechas en Blender

- Fuente: `tools/blender/mechs_build.py` (usa las primitivas de `gv3_build.py`). Desde `tools/blender`: `python3 mechs_build.py ../../art/models [id…]`, luego `godot --headless --import`. La carpeta de salida es el `model_set` del chasis.
- Líneas de diseño (originales, sin copiar modelos existentes): héroe ágil = GV-3, SR-5, Kage-Pyro · coloso = TITÁN-01, IGNIS-01 · vehículo visible = TITÁN-V, M-9.
- Slots nuevos: `skirt_l/r`, `nozzle_l/r`, `artillery`, `pod`. Lo de `ChassisBuilder.STAY_WITH_MODEL` (bufanda, vaina, veletas, respiraderos, cañón) sigue siendo de código.
- El Kage-Pyro tiene su propio script (§8).
- M-9 lleva el muslo fundido, sin placa suelta, para caber en el presupuesto de mallas.
- `ChassisBuilder.merge_enabled = false` construye solo el esqueleto por código, sin modelos (respaldo y pruebas de forma).
- Las formas de vehículo siguen siendo por código.
- `MechaPose._update_pauldrons`: `Plate_pauldron` cuelga del torso y solo acompaña 22 % al brazo (M-9 no: su insignia es otra pieza).
- Capturas en partida: `tools/snap_mechas.tscn -- <prefijo>`.

## 8. Firelord en Blender (samurái ígneo)

Nombre visible: **Firelord** (antes Kage-Pyro Shinobi-07). Avión: **Jet ígneo** (antes Jet sombra). Especial: **Infierno carmesí** (antes Infierno ninja). El id interno sigue siendo `kage_pyro` (carpetas, partidas guardadas, red y pruebas).

- Fuente: `tools/blender/kage_build.py` (usa las herramientas de `gv3_build.py`). Regenerar: `python3 tools/blender/kage_build.py art/models/kage_pyro`, luego `godot --headless --import`. Robot ~16 k triángulos, caza ~4 k; 37 mallas, 9 placas `Plate_*`.
- Sustituye al Kage-Pyro «cuervo» de la primera versión de `mechs_build.py`.
- Slots propios: `skirt_l/r` (faldones con bisagra), `upper_arm_r` (kanji 侍; la izquierda lleva la flor), `wing_a/b/c_l`, `katana` (material `blade`), `jet_nose`, `jet_body`, `jet_engine_l`, `jet_tail_l`.
- `scripts/mecha/chassis/KageKit.gd` monta lo que no es pieza de pivote: alas, katana en `Elbow_R`, capa (`Scarf_A`), brasas, velo de la transformación y el caza por piezas.
- Fuego sin luces ni texturas: `art/mecha/fire_sheet.gdshader` (llamas), `katana_fire.gdshader` (hoja; `heat` = Fusión ígnea), `burning_cape.gdshader`.
- Plegado (`TransformFold.kit`, 0,8 s): 0–0,30 despliegue · 0,25–0,72 reconfiguración · 0,72–1 caza completo. Las hojas del ala son la misma malla en las dos formas. No usa `FoldNose` ni `DeployWing`: esos nombres activan el guardián GERWALK, que es solo del GV-3.
- Capturas: `tools/snap_kage.tscn -- <prefijo> [robot|fold|jet|all]`.

## 9. GV-3 de tres formas con un solo modelo (E7)

- Robot, caza y guardián usan las mismas piezas. `TransformFold.unified` se activa si el chasis trae `wing_in_l`, `wing_out_l`, `nose` y `vehicle`.
- **Reposo:** `backpack.glb › FoldRest` son las alas y la proa ya plegadas (una malla). Al empezar a transformarse se oculta y aparecen las piezas vivas (`DeployWing_*`, `TipWing_*`, `FoldNose`) en la misma postura.
- **Caza:** `vehicle.glb` es el robot plegado (p = 1) congelado en una malla. El cambio de nodo no se ve. El color de vértice G guarda la zona de daño / 10.
- **Regla:** las poses de caza y de reposo están en `TransformFold.gd` y en `gv3_build.py` (`JET`, `REST`, `vehicle()`). Si cambia una, cambia la otra y se vuelve a exportar. Lo vigila la prueba «E7: … misma figura».
- **Guardián vivo:** `MechaController._animate_guardian` alimenta `aim`, `leg_sway` y `wing_flex`.
- Retratos: `tools/snap_gv3.tscn -- <prefijo> gv3 0 <robot|caza|guardian>`.

## 10. El vehículo es el robot plegado (E8): SR-5, TITÁN-V, TITÁN-01, IGNIS-01 y M-9

- `scripts/mecha/VehicleMorph.gd` tiene, por chasis, la pose de vehículo (`SPECS`): cuerpo, pivotes, hombreras, armas, piezas y ruedas. El M-9 tiene dos: `vehicle` (jeep) y `heli`.
- Piezas que completan el vehículo (`kit_*.glb`: ruedas, orugas, caja, popa, carenados, caparazón): `tools/blender/vehicles_build.py`. Desde `godot/`: `python3 tools/blender/vehicles_build.py art/models [id…]` y luego `godot --headless --import`.
- Las piezas esperan ocultas en `Visual/VehicleKit` y salen del cuerpo al transformarse. Nada encoge.
- `vehicle.res` / `heli.res` = el robot plegado y sus piezas en una malla (2–4 superficies, con LOD). **Tras cambiar una pose, una pieza o un modelo de estos chasis:** `godot --headless --path . res://tools/bake_vehicles.tscn [-- id…]`. Lo vigila la prueba «E8: … misma figura» (filtro `cuerpo`).
- Las ruedas y las armas de mano siguen sueltas (giran, doblan, retroceden).
- Sin modelos (`merge_enabled = false` o archivos ausentes) quedan los vehículos por código como respaldo.
- Ver poses y etapas: `tools/pose_lab.tscn -- <carpeta> <id,id[:heli]> [form|fold]`. En partida: `tools/snap_vehicles.tscn -- <prefijo>`.

## 11. Cañones que apuntan (E9)
Regla: **cada disparo sale por la punta de un cañón o tubo visible y en su dirección**. Lo que el soporte no alcanza, no se dispara.

| Pieza | Qué hace |
|---|---|
| `scripts/mecha/GunAim.gd` | Soportes con topes de guiñada y cabeceo, velocidad de giro y riel opcional (`slide`). Datos en la meta `gun_aim` del pivote. |
| `WeaponSystem.BATTERIES` | Bocas por forma (robot, vehículo, helicóptero), primaria y secundaria. Dispara la siguiente que alcanza el blanco. |
| `WeaponSystem.barrel_axis / along_barrel` | Eje real del cañón (meta `axis` de la boca) y recorte del tiro a `MAX_OFF_AXIS`. |
| `VehicleMorph.SPECS … "live"` | Armas del robot que siguen vivas en el vehículo, fuera de la malla horneada. |
| `VehicleMorph.SPECS … "turret"` | Centro de la torreta de 360° (TITÁN-V). |
| `ChassisBuilder._apply_gun_design` | Bocas en la punta del modelo, torretas del TITÁN-01 separadas de la hombrera y lanzadores de mochila. |
| `ChassisBuilder.JET_GIMBAL` | Topes de las armas colgadas de `JetWeaponMount_*`. |
| `WeaponSystem.launch_tube(i)` | Salida de misiles: lanzador modelado → torretas de hombro → cañones. |

- Tras tocar `live`, un lanzador o la hombrera del TITÁN-01: hornear con `tools/bake_vehicles.tscn`.
- Auditoría: `godot --headless --fixed-fps 60 --path . res://tools/audit_guns.tscn` (con pantalla y `-- <prefijo> [chasis,…]` guarda fotos con las bocas marcadas). `dist` ≈ 0, `tapa` = 0 y `desv` < 8° es lo correcto.
- Pruebas: filtro `canones`.


## 12. Enemigos biomecánicos en Blender

Fuente: `tools/blender/enemies_build.py` (bpy 5.1.2 y scikit-image) → `art/models/enemies/<id>.glb`. Con `--blend <carpeta>` guarda además el `.blend` para abrirlo en Blender.

| Enemigo | Triángulos | Superficies (antes) | Idea |
|---|---|---|---|
| Enjambre (`runner`) | 6,1 k | 13 (11) | Depredador flaco con patas de perro, columna de acero y brazo izquierdo de mecha con cuchillas |
| Blindado (`brute`) | 10,0 k | 15 (15) | Mole con brazo derecho de mecha y tres chapas y yelmo que se rompen; debajo, costillas y núcleo |
| Escupidor (`spitter`) | 6,8 k | 12 | Zancudo de cuello largo: saco de ácido entre las costillas, tanques y mangueras de mecha hasta la boca |
| Escudero (`guard`) | 8,5 k | 12 | Achaparrado, con motor en la espalda, detrás de una compuerta de casco con mirilla y dientes (`Plate_wall`) |
| Avispa (`drone`) | 4,5 k | 5 | Insecto con dos rotores carenados, ojos encendidos, cañón en la boca y aguijón. Se modela en metros |
| Coloso (`boss`) | 15,3 k | 13 | Restos de varios mechas: bola de demolición, garra de grúa, reactor en el pecho y saco dorsal en una jaula |

- Unidades de diseño: 3,6 de altura; `Zombie.gd` escala por `height / 3.6 × STANCE.size`. Cada malla se llama como su pivote (`Hip_L`, `Knee_L`, `Torso`, `Head`, `Jaw`…). `Plate_*` = placas rompibles.
- Todo el cuerpo es una superficie por pivote con `enemy_body.gdshader`: UV.x = material (piel, hueso, metal, goma, pintura, luz), UV.y = herida, color R = arista, B = oclusión. Los materiales se comparten por tipo (sano o malherido × brillo).
- Las versiones livianas a distancia las genera Godot al importar (`meshes/generate_lods`).
- `Zombie.MODELS` decide quién usa modelo; `STANCE` es la postura de reposo. `_animate_model` apoya siempre el pie más bajo en el suelo. Con menos de 45 % de vida se abren las heridas; al morir cae alejándose del último golpe.
- Nombres con función: `Sac` (pivote que late y se oculta al reventar), `Plate_wall` (el juego lo mantiene a plomo y lleva las manos a sus asas), `Plate_helm`, `Rotor_L/R` y `Abdomen` (Avispa). Las partes del Coloso cuelgan de `Elbow_R`, `Elbow_L`, `Torso` y `Head`.
- `BossZombie._tune_pose` da una postura de aviso distinta a cada ataque (maza arriba, garra al frente, agachado para el saco, rugido).
- Capturas: `tools/snap_enemies.tscn -- <prefijo> [dusk] [film] [runner,brute,spitter,guard,drone,boss]`. Prueba: filtro `enemigos`.
