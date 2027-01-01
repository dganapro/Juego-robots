class_name NoiseTex
extends RefCounted
## Textura de ruido 32³ que comparten los shaders (art/style/noise.gdshaderinc). Se crea una vez al
## arrancar y se fija como valor por defecto de cada shader: los materiales no cambian.

const N: int = 32
const SHADERS: PackedStringArray = [
	"res://art/mecha/mecha_hull.gdshader", "res://art/zombie/enemy_body.gdshader", "res://art/zombie/zombie_skin.gdshader",
	"res://art/env/concrete.gdshader", "res://art/env/steel.gdshader", "res://art/env/asphalt.gdshader",
]

## Capas que lee la mancha de arena del suelo (ArtStyle, asphalt: z = 40 y sus octavas 82,8 y 165,2):
## llevan los valores que daba la fórmula original, para que calles y arena queden donde estaban.
const GROUND: Dictionary = {8: 40, 9: 41, 18: 82, 19: 83, 5: 165, 6: 166}

static func _wrap(v: int) -> float:
	return float(v if v < N / 2 else v - N)

## Misma fórmula que hash13 de los shaders.
static func _hash(x: float, y: float, z: float) -> float:
	x = fposmod(x * 0.3183099 + 0.1, 1.0) * 17.0
	y = fposmod(y * 0.3183099 + 0.1, 1.0) * 17.0
	z = fposmod(z * 0.3183099 + 0.1, 1.0) * 17.0
	return fposmod(x * y * z * (x + y + z), 1.0)

static var _tex: ImageTexture3D
static var _keep: Array[Shader] = []   # cargados una vez: el valor por defecto no se pierde

## Shader creado en marcha (RigMesh.variant).
static func attach(sh: Shader) -> void:
	if _tex != null:
		sh.set_default_texture_parameter(&"gav_noise", _tex)

static func install() -> void:
	if _tex != null or DisplayServer.get_name() == "headless":
		return
	var slices: Array[Image] = []
	for z: int in N:
		var d := PackedByteArray()
		d.resize(N * N)
		var w: int = int(GROUND.get(z, z))
		for i: int in N * N:
			d[i] = int(_hash(_wrap(i % N), _wrap(i / N), w) * 255.0)
		slices.append(Image.create_from_data(N, N, false, Image.FORMAT_R8, d))
	_tex = ImageTexture3D.new()
	_tex.create(Image.FORMAT_R8, N, N, N, false, slices)
	for p: String in SHADERS:
		var sh := load(p) as Shader
		sh.set_default_texture_parameter(&"gav_noise", _tex)
		_keep.append(sh)
