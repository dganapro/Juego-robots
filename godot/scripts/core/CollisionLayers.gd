class_name CollisionLayers
extends RefCounted
## Única fuente de verdad para capas y máscaras de colisión.
## Los nombres coinciden con [layer_names] de project.godot.
## Uso: body.collision_layer = CollisionLayers.PLAYER
##      body.collision_mask = CollisionLayers.PLAYER_BODY_MASK

# --- Capas (bit = 1 << (número de capa - 1)) ---
const SCENERY: int = 1 << 0             # Capa 1: Escenario
const PLAYER: int = 1 << 1              # Capa 2: Jugador
const ENEMIES: int = 1 << 2             # Capa 3: Enemigos
const PLAYER_PROJECTILES: int = 1 << 3  # Capa 4: Proyectiles jugador
const ENEMY_PROJECTILES: int = 1 << 4   # Capa 5: Proyectiles enemigos

# --- Máscaras por tipo de nodo ---
## GV-3 (CharacterBody3D): choca con el escenario y empuja/es bloqueado por enemigos.
const PLAYER_BODY_MASK: int = SCENERY | ENEMIES
## Enemigos (CharacterBody3D): chocan con el escenario, el jugador y entre ellos.
const ENEMY_BODY_MASK: int = SCENERY | PLAYER | ENEMIES
## Proyectil del jugador (Area3D): detecta escenario y enemigos.
const PLAYER_PROJECTILE_MASK: int = SCENERY | ENEMIES
## Proyectil enemigo (Area3D): detecta escenario y jugador.
const ENEMY_PROJECTILE_MASK: int = SCENERY | PLAYER
## SpringArm3D de la cámara: SOLO escenario, para no meterse dentro del GV-3.
const CAMERA_MASK: int = SCENERY
## Raycast de apuntado asistido: escenario (oclusión) y enemigos.
const AIM_MASK: int = SCENERY | ENEMIES
## Geometría del escenario: no necesita detectar nada.
const SCENERY_MASK: int = 0
