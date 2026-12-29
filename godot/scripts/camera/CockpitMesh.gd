class_name CockpitMesh
extends RefCounted
## Mallas de la cabina (una por forma, con caché). Dos tipos:
##  · frame(kind): armazón en coordenadas de PANTALLA (x, y en −1..1 a z = −1; lo escala CockpitView).
##  · parts(kind): mandos e instrumentos en unidades cuadradas (1 = media altura de pantalla).
## UV2.x = superficie: 0 armazón · 1 filo encendido · 2 pantalla · 3 botones · 4 alarma ·
## 5 horizonte · 6 velocímetro · 7 cuentavueltas · 8 franjas de aviso · 9 goma · 10 pintura del robot ·
## 11 latón (casquillos). UV2.y = luz.

const K := CockpitView.Kind
static var _frames: Dictionary = {}
static var _parts: Dictionary = {}

static func frame(kind: int) -> ArrayMesh:
	if not _frames.has(kind):
		var b := B.new()
		match kind:
			K.JET: _jet(b)
			K.BIKE: _bike(b)
			K.TANK: _tank(b)
			K.JEEP: _jeep(b)
			K.HELI: _heli(b)
			_: _robot(b)
		_frames[kind] = b.done()
	return _frames[kind]

## [{mesh, at, z, id}]
static func parts(kind: int) -> Array:
	if not _parts.has(kind):
		var out: Array = []
		match kind:
			K.JET:
				out = [_gauge(5, 0.17, Vector2(-0.30, -0.80)), _gauge(6, 0.14, Vector2(0.24, -0.80)),
					{"mesh": _stick(), "at": Vector2(0.44, -0.86), "z": 0.68, "id": &"stick"},
					{"mesh": _throttle(), "at": Vector2(-0.49, -0.82), "z": 0.68, "id": &"throttle"}]
			K.BIKE:
				out = [{"mesh": _handlebar(), "at": Vector2(0.0, -0.80), "z": 1.0, "id": &"bar"},
					_gauge(6, 0.17, Vector2(-0.23, -0.79)), _gauge(7, 0.17, Vector2(0.23, -0.79))]
			K.TANK:
				out = [{"mesh": _barrel(), "at": Vector2(0.47, -0.62), "z": 1.6, "id": &"barrel"},
					_gauge(6, 0.13, Vector2(-0.24, -0.82)), _gauge(7, 0.13, Vector2(0.24, -0.82))]
			K.JEEP:
				out = [{"mesh": _wheel(), "at": Vector2(-0.33, -0.94), "z": 0.66, "id": &"wheel"},
					_gauge(6, 0.13, Vector2(0.23, -0.82)), _gauge(7, 0.11, Vector2(0.38, -0.84))]
			K.HELI:
				out = [_gauge(5, 0.16, Vector2(-0.24, -0.80)), _gauge(6, 0.13, Vector2(0.21, -0.80)), _gauge(7, 0.11, Vector2(0.36, -0.83)),
					{"mesh": _stick(), "at": Vector2(0.50, -0.90), "z": 0.66, "id": &"stick"}]
		_parts[kind] = out
	return _parts[kind]

# =====================================================================
# Armazones
# =====================================================================
static func _robot(b: B) -> void:
	for sd: float in [-1.0, 1.0]:
		# E18 · Montante blindado: viga gruesa inclinada, con ventanilla lateral por fuera.
		b.quad([1.03 * sd, -0.74, 0.90, 0.88 * sd, -0.72, 0.95, 0.70 * sd, 1.15, 0.95, 0.85 * sd, 1.15, 0.90], 0, 0.40)
		b.quad([0.88 * sd, -0.72, 0.95, 0.845 * sd, -0.70, 1.12, 0.665 * sd, 1.15, 1.12, 0.70 * sd, 1.15, 0.95], 0, 0.82)
		b.quad([1.03 * sd, -0.74, 0.90, 1.055 * sd, -0.74, 1.05, 0.875 * sd, 1.15, 1.05, 0.85 * sd, 1.15, 0.90], 0, 0.22)
		b.quad([0.838 * sd, -0.55, 1.11, 0.832 * sd, -0.55, 1.11, 0.705 * sd, 0.76, 1.11, 0.711 * sd, 0.76, 1.11], 1, 1.0)
		# Refuerzos atornillados y franjas de aviso al pie.
		for y: float in [-0.12, 0.42]:
			var x: float = 0.955 - (y + 0.73) * 0.0963
			b.quad([(x + 0.085) * sd, y - 0.055, 0.89, (x - 0.080) * sd, y - 0.040, 0.93, (x - 0.088) * sd, y + 0.040, 0.93, (x + 0.077) * sd, y + 0.025, 0.89], 0, 0.62)
			for bx: float in [-0.055, 0.050]:
				b.quad([(x + bx - 0.008) * sd, y - 0.020, 0.88, (x + bx + 0.008) * sd, y - 0.020, 0.88, (x + bx + 0.008) * sd, y + 0.008, 0.88, (x + bx - 0.008) * sd, y + 0.008, 0.88], 0, 1.5)
		b.quad([1.028 * sd, -0.70, 0.885, 0.882 * sd, -0.68, 0.94, 0.872 * sd, -0.57, 0.94, 1.018 * sd, -0.59, 0.885], 8, 1.0)
		# Marco exterior de la ventanilla.
		b.quad([1.25 * sd, -0.74, 0.85, 1.13 * sd, -0.72, 0.88, 1.02 * sd, 1.15, 0.88, 1.25 * sd, 1.15, 0.85], 0, 0.26)
		# Dintel: viga del techo con canto claro.
		b.quad([1.25 * sd, 0.90, 0.92, 0.0, 0.925, 0.95, 0.0, 1.2, 0.85, 1.25 * sd, 1.2, 0.82], 0, 0.36)
		b.quad([1.25 * sd, 0.865, 1.06, 0.0, 0.89, 1.08, 0.0, 0.925, 0.95, 1.25 * sd, 0.90, 0.92], 0, 0.20)
		# Tablero: ala, borde superior y pantalla inclinada.
		b.quad([1.25 * sd, -0.70, 0.92, 0.30 * sd, -0.665, 0.98, 0.36 * sd, -1.15, 0.72, 1.25 * sd, -1.15, 0.72], 0, 0.40)
		b.quad([1.25 * sd, -0.665, 1.05, 0.27 * sd, -0.625, 1.10, 0.30 * sd, -0.665, 0.98, 1.25 * sd, -0.70, 0.92], 0, 0.74)
		b.quad([0.90 * sd, -0.677, 1.03, 0.31 * sd, -0.652, 1.05, 0.31 * sd, -0.657, 1.04, 0.90 * sd, -0.682, 1.02], 1, 1.0)
		b.quad([0.34 * sd, -0.70, 0.93, 0.50 * sd, -0.706, 0.92, 0.51 * sd, -0.80, 0.86, 0.36 * sd, -0.80, 0.86], 3, 1.0)
		_alarm(b, 0.905 * sd, 0.865 * sd, 0.12)
	_console(b, -0.625, 0.80, 0.50)
	b.quad([-0.30, 0.90, 0.95, 0.30, 0.90, 0.95, 0.34, 1.15, 0.85, -0.34, 1.15, 0.85], 0, 0.42)

## Caza: burbuja casi limpia, morro delante y visera corrida.
static func _jet(b: B) -> void:
	# Morro: dos caras (luz y sombra) hasta la punta, y tubo pitot.
	b.quad([-0.23, -0.64, 2.4, 0.0, -0.58, 2.4, 0.0, -0.44, 2.6, -0.018, -0.445, 2.6], 10, 0.95)
	b.quad([0.23, -0.64, 2.4, 0.0, -0.58, 2.4, 0.0, -0.44, 2.6, 0.018, -0.445, 2.6], 10, 0.55)
	b.quad([-0.003, -0.45, 2.55, 0.003, -0.45, 2.55, 0.002, -0.38, 2.6, -0.002, -0.38, 2.6], 9, 1.0)
	# Visera: joroba central y alas caídas.
	var top: Array = [[-1.25, -0.80], [-0.66, -0.69], [-0.40, -0.60], [0.40, -0.60], [0.66, -0.69], [1.25, -0.80]]
	for i: int in 5:
		var p: Array = top[i]
		var q: Array = top[i + 1]
		var lit: float = 0.70 if i == 2 else 0.52
		b.quad([p[0], p[1], 1.08, q[0], q[1], 1.08, q[0], q[1] - 0.045, 0.98, p[0], p[1] - 0.045, 0.98], 9, 1.0 + lit)
		b.quad([p[0], p[1] - 0.045, 0.98, q[0], q[1] - 0.045, 0.98, q[0], -1.15, 0.74, p[0], -1.15, 0.74], 0, lit * 0.75)
	b.quad([-0.40, -0.652, 0.97, 0.40, -0.652, 0.97, 0.40, -0.657, 0.97, -0.40, -0.657, 0.97], 1, 1.0)
	for sd: float in [-1.0, 1.0]:
		# Arco de la burbuja: tres tramos finos que se cierran arriba.
		var arc: Array = [[1.06, -0.80], [0.99, -0.15], [0.80, 0.55], [0.50, 1.12]]
		for i: int in 3:
			var p: Array = arc[i]
			var q: Array = arc[i + 1]
			b.quad([p[0] * sd, p[1], 1.0, (p[0] - 0.060) * sd, p[1], 1.0, (q[0] - 0.060) * sd, q[1], 1.0, q[0] * sd, q[1], 1.0], 0, 0.62)
			b.quad([(p[0] - 0.060) * sd, p[1], 1.0, (p[0] - 0.076) * sd, p[1], 1.02, (q[0] - 0.076) * sd, q[1], 1.02, (q[0] - 0.060) * sd, q[1], 1.0], 0, 1.05)
		# Riel lateral de la burbuja.
		b.quad([1.25 * sd, -0.66, 0.9, 1.0 * sd, -0.74, 0.95, 1.0 * sd, -0.80, 0.94, 1.25 * sd, -0.80, 0.88], 0, 0.60)
		_alarm(b, 0.70 * sd, 0.66 * sd, -0.80)

## Moto: sin techo ni montantes. Carenado, cúpula baja y la rueda abriendo camino.
static func _bike(b: B) -> void:
	b.quad([-0.050, -0.70, 1.6, 0.050, -0.70, 1.6, 0.040, -0.55, 1.7, -0.040, -0.55, 1.7], 9, 0.9)
	for sd: float in [-1.0, 1.0]:
		b.quad([0.0, -0.66, 1.25, 0.17 * sd, -0.70, 1.22, 0.36 * sd, -1.15, 1.10, 0.0, -1.15, 1.10], 10, 0.95 if sd < 0.0 else 0.65)
		b.quad([0.17 * sd, -0.70, 1.21, 0.25 * sd, -0.78, 1.18, 0.50 * sd, -1.15, 1.05, 0.36 * sd, -1.15, 1.09], 10, 0.40)
		# Cúpula: solo el filo del cristal.
		b.quad([0.0, -0.560, 1.24, 0.13 * sd, -0.585, 1.23, 0.13 * sd, -0.592, 1.23, 0.0, -0.567, 1.24], 1, 1.0)
		b.quad([0.13 * sd, -0.585, 1.23, 0.21 * sd, -0.700, 1.20, 0.205 * sd, -0.705, 1.20, 0.125 * sd, -0.592, 1.23], 1, 0.8)
		# Horquilla.
		b.quad([0.075 * sd, -0.72, 1.5, 0.095 * sd, -0.72, 1.5, 0.062 * sd, -0.56, 1.65, 0.050 * sd, -0.56, 1.65], 0, 1.3)

## Blindado: se mira por una rendija. Acero grueso, remaches y almohadilla.
static func _tank(b: B) -> void:
	b.quad([-1.25, 0.52, 0.86, 1.25, 0.52, 0.86, 1.25, 1.15, 0.72, -1.25, 1.15, 0.72], 0, 0.30)
	b.quad([-0.86, 0.45, 1.10, 0.86, 0.45, 1.10, 0.92, 0.52, 0.86, -0.92, 0.52, 0.86], 0, 0.95)
	b.quad([-1.25, -0.64, 0.86, 1.25, -0.64, 0.86, 1.25, -1.15, 0.72, -1.25, -1.15, 0.72], 0, 0.36)
	b.quad([-0.86, -0.57, 1.10, 0.86, -0.57, 1.10, 0.92, -0.64, 0.86, -0.92, -0.64, 0.86], 0, 1.25)
	b.quad([-0.80, 0.70, 0.80, 0.80, 0.70, 0.80, 0.84, 0.84, 0.76, -0.84, 0.84, 0.76], 9, 1.5)
	b.quad([-0.34, -0.585, 1.06, 0.34, -0.585, 1.06, 0.34, -0.591, 1.05, -0.34, -0.591, 1.05], 1, 1.0)
	for sd: float in [-1.0, 1.0]:
		b.quad([1.25 * sd, -1.1, 0.80, 0.92 * sd, -0.64, 0.86, 0.92 * sd, 0.52, 0.86, 1.25 * sd, 1.1, 0.80], 0, 0.27)
		b.quad([0.92 * sd, -0.64, 0.86, 0.86 * sd, -0.57, 1.10, 0.86 * sd, 0.45, 1.10, 0.92 * sd, 0.52, 0.86], 0, 0.72)
		# Esquinas en chaflán.
		b.tri([0.865 * sd, 0.455, 1.09, 0.76 * sd, 0.455, 1.09, 0.865 * sd, 0.29, 1.09], 0, 0.55)
		b.tri([0.865 * sd, -0.575, 1.09, 0.76 * sd, -0.575, 1.09, 0.865 * sd, -0.41, 1.09], 0, 0.95)
		for i: int in 5:
			for y: float in [0.60, -0.70]:
				var x: float = (0.12 + 0.18 * i) * sd
				b.quad([x - 0.009, y - 0.016, 0.82, x + 0.009, y - 0.016, 0.82, x + 0.009, y + 0.016, 0.82, x - 0.009, y + 0.016, 0.82], 0, 1.35)
		_alarm(b, 0.905 * sd, 0.880 * sd, 0.10)
		b.quad([0.36 * sd, -0.76, 0.80, 0.52 * sd, -0.76, 0.80, 0.52 * sd, -0.88, 0.77, 0.36 * sd, -0.88, 0.77], 3, 1.0)

## Jeep: parabrisas abatible, capó largo y tablero plano.
static func _jeep(b: B) -> void:
	b.quad([-0.70, -0.70, 2.0, 0.0, -0.68, 2.0, 0.0, -0.47, 2.3, -0.44, -0.49, 2.3], 10, 0.95)
	b.quad([0.70, -0.70, 2.0, 0.0, -0.68, 2.0, 0.0, -0.47, 2.3, 0.44, -0.49, 2.3], 10, 0.70)
	b.quad([-0.10, -0.68, 1.95, 0.10, -0.68, 1.95, 0.06, -0.50, 2.2, -0.06, -0.50, 2.2], 10, 1.25)
	b.quad([-1.25, 0.86, 0.95, 1.25, 0.86, 0.95, 1.25, 0.94, 0.93, -1.25, 0.94, 0.93], 0, 0.75)
	b.quad([-1.25, 0.845, 0.96, 1.25, 0.845, 0.96, 1.25, 0.86, 0.95, -1.25, 0.86, 0.95], 0, 1.3)
	b.quad([-1.25, -0.64, 1.08, 1.25, -0.64, 1.08, 1.25, -0.69, 0.98, -1.25, -0.69, 0.98], 0, 1.05)
	b.quad([-1.25, -0.69, 0.98, 1.25, -0.69, 0.98, 1.25, -1.15, 0.76, -1.25, -1.15, 0.76], 0, 0.46)
	b.quad([0.42, -0.72, 0.95, 0.53, -0.72, 0.95, 0.53, -0.79, 0.92, 0.42, -0.79, 0.92], 3, 1.0)
	# Limpiaparabrisas en reposo.
	b.quad([-0.62, -0.625, 1.07, -0.60, -0.635, 1.07, -0.10, -0.600, 1.07, -0.10, -0.593, 1.07], 9, 1.0)
	b.quad([0.05, -0.625, 1.07, 0.07, -0.635, 1.07, 0.57, -0.600, 1.07, 0.57, -0.593, 1.07], 9, 1.0)
	for sd: float in [-1.0, 1.0]:
		b.quad([1.03 * sd, -0.66, 1.0, 0.945 * sd, -0.66, 1.02, 0.895 * sd, 0.90, 1.02, 0.98 * sd, 0.90, 1.0], 0, 0.80)
		b.quad([0.945 * sd, -0.66, 1.02, 0.930 * sd, -0.66, 1.04, 0.880 * sd, 0.90, 1.04, 0.895 * sd, 0.90, 1.02], 0, 1.35)
		_alarm(b, 0.62 * sd, 0.58 * sd, -0.80)

## Helicóptero: burbuja hasta los pies, pedestal estrecho y panel sobre la cabeza.
static func _heli(b: B) -> void:
	var top: Array = [[-0.56, -0.74], [-0.44, -0.62], [0.44, -0.62], [0.56, -0.74]]
	for i: int in 3:
		var p: Array = top[i]
		var q: Array = top[i + 1]
		b.quad([p[0], p[1], 1.06, q[0], q[1], 1.06, q[0], q[1] - 0.04, 0.98, p[0], p[1] - 0.04, 0.98], 9, 1.7)
		b.quad([p[0], p[1] - 0.04, 0.98, q[0], q[1] - 0.04, 0.98, q[0] * 0.80, -1.15, 0.78, p[0] * 0.80, -1.15, 0.78], 0, 0.55)
	b.quad([-0.42, 0.92, 0.92, 0.42, 0.92, 0.92, 0.50, 1.15, 0.80, -0.50, 1.15, 0.80], 0, 0.45)
	b.quad([-0.30, 0.95, 0.90, 0.30, 0.95, 0.90, 0.32, 1.02, 0.86, -0.32, 1.02, 0.86], 3, 1.0)
	for sd: float in [-1.0, 1.0]:
		var arc: Array = [[0.70, -1.15], [0.68, -0.40], [0.62, 0.40], [0.42, 1.0]]
		for i: int in 3:
			var p: Array = arc[i]
			var q: Array = arc[i + 1]
			b.quad([(p[0] + 0.012) * sd, p[1], 1.0, (p[0] - 0.012) * sd, p[1], 1.0, (q[0] - 0.012) * sd, q[1], 1.0, (q[0] + 0.012) * sd, q[1], 1.0], 0, 0.95)
		b.quad([1.25 * sd, -0.28, 0.95, 0.68 * sd, -0.40, 1.0, 0.68 * sd, -0.44, 1.0, 1.25 * sd, -0.34, 0.95], 0, 0.70)
		b.quad([1.25 * sd, -1.1, 0.9, 1.04 * sd, -1.1, 0.93, 0.95 * sd, 1.1, 0.93, 1.25 * sd, 1.1, 0.9], 0, 0.42)
		_alarm(b, 0.555 * sd, 0.525 * sd, -0.88)

static func _alarm(b: B, x0: float, x1: float, y: float) -> void:
	b.quad([x0, y, 0.93, x1, y, 0.93, x1 - 0.005 * signf(x1), y + 0.10, 0.93, x0 - 0.005 * signf(x0), y + 0.10, 0.93], 4, 1.0)

## Consola central: aloja el radar del visor.
static func _console(b: B, y: float, lit: float, face: float) -> void:
	b.quad([-0.27, y, 1.10, 0.27, y, 1.10, 0.30, y - 0.04, 0.98, -0.30, y - 0.04, 0.98], 0, lit)
	b.quad([-0.30, y - 0.04, 0.98, 0.30, y - 0.04, 0.98, 0.36, -1.15, 0.72, -0.36, -1.15, 0.72], 0, face)

# =====================================================================
# Mandos e instrumentos
# =====================================================================
static func _gauge(tag: int, r: float, at: Vector2) -> Dictionary:
	var b := B.new()
	b.flat([-r, -r, r, -r, r, r, -r, r], 0.0, tag, 1.0)
	return {"mesh": b.done(), "at": at, "z": 0.70, "id": &"gauge"}

## Casquillo: vaina de latón con culote y boca oscura (alto ≈ 1).
static var _shell: ArrayMesh
static func shell() -> ArrayMesh:
	if _shell == null:
		var b := B.new()
		b.rod(Vector2(-0.46, 0.0), Vector2(0.30, 0.0), 0.150, 0.140, 0.0, 11, 1.0)
		b.rod(Vector2(0.30, 0.0), Vector2(0.50, 0.0), 0.105, 0.100, 0.0, 11, 0.85)
		b.rod(Vector2(-0.52, 0.0), Vector2(-0.45, 0.0), 0.172, 0.172, 0.002, 11, 0.75)
		b.rod(Vector2(0.485, 0.0), Vector2(0.505, 0.0), 0.095, 0.095, 0.002, 9, 0.6)
		_shell = b.done()
	return _shell

static func _stick() -> ArrayMesh:
	var b := B.new()
	b.rod(Vector2(0.0, -0.42), Vector2(0.0, 0.02), 0.030, 0.026, 0.0, 0, 0.9)
	b.rod(Vector2(0.0, 0.00), Vector2(0.015, 0.20), 0.042, 0.050, 0.01, 9, 1.8)
	b.rod(Vector2(-0.035, 0.20), Vector2(0.055, 0.215), 0.030, 0.026, 0.015, 9, 2.2)
	b.flat([-0.022, 0.205, 0.010, 0.205, 0.010, 0.232, -0.022, 0.232], 0.03, 4, 1.0)
	b.flat([0.025, 0.205, 0.050, 0.205, 0.050, 0.230, 0.025, 0.230], 0.03, 1, 0.8)
	return b.done()

static func _throttle() -> ArrayMesh:
	var b := B.new()
	b.rod(Vector2(0.0, -0.40), Vector2(0.0, 0.02), 0.026, 0.024, 0.0, 0, 0.9)
	b.rod(Vector2(-0.085, 0.05), Vector2(0.085, 0.05), 0.045, 0.045, 0.01, 9, 1.9)
	b.flat([-0.07, 0.075, 0.07, 0.075, 0.07, 0.085, -0.07, 0.085], 0.02, 1, 0.9)
	return b.done()

static func _handlebar() -> ArrayMesh:
	var b := B.new()
	b.rod(Vector2(-0.16, 0.0), Vector2(0.16, 0.0), 0.050, 0.050, 0.0, 0, 1.0)
	for sd: float in [-1.0, 1.0]:
		b.rod(Vector2(0.14 * sd, 0.0), Vector2(0.52 * sd, 0.115), 0.026, 0.024, 0.01, 0, 1.6)
		b.rod(Vector2(0.50 * sd, 0.115), Vector2(0.88 * sd, 0.050), 0.046, 0.042, 0.02, 9, 2.0)
		b.rod(Vector2(0.88 * sd, 0.050), Vector2(0.91 * sd, 0.045), 0.050, 0.050, 0.025, 0, 1.6)
		b.rod(Vector2(0.50 * sd, 0.165), Vector2(0.82 * sd, 0.135), 0.013, 0.009, 0.03, 0, 1.9)   # maneta
		b.rod(Vector2(0.46 * sd, 0.10), Vector2(0.50 * sd, 0.105), 0.055, 0.055, 0.03, 0, 0.8)
		# Espejos.
		b.rod(Vector2(0.47 * sd, 0.13), Vector2(0.60 * sd, 0.33), 0.010, 0.009, 0.0, 0, 1.3)
		b.rod(Vector2(0.54 * sd, 0.36), Vector2(0.76 * sd, 0.38), 0.052, 0.044, 0.01, 0, 0.7)
		b.rod(Vector2(0.56 * sd, 0.362), Vector2(0.74 * sd, 0.378), 0.038, 0.032, 0.02, 2, 1.0)
	return b.done()

static func _wheel() -> ArrayMesh:
	var b := B.new()
	var n: int = 28
	for i: int in n:
		var a0: float = TAU * i / n
		var a1: float = TAU * (i + 1.08) / n
		b.rod(Vector2.from_angle(a0) * 0.34, Vector2.from_angle(a1) * 0.34, 0.030, 0.030, 0.0, 9, 2.0)
	for a: float in [PI * 0.5 + PI, 0.30, PI - 0.30]:
		b.rod(Vector2.ZERO, Vector2.from_angle(a) * 0.33, 0.032, 0.022, -0.01, 0, 1.0)
	b.rod(Vector2(-0.075, 0.0), Vector2(0.075, 0.0), 0.075, 0.075, 0.01, 9, 1.5)
	b.flat([-0.03, -0.012, 0.03, -0.012, 0.03, 0.012, -0.03, 0.012], 0.02, 1, 0.8)
	return b.done()

## Cañón que asoma a la derecha de la rendija y apunta al centro; recula al disparar.
static func _barrel() -> ArrayMesh:
	var b := B.new()
	b.rod(Vector2(0.10, -0.12), Vector2(-0.12, 0.12), 0.125, 0.095, 0.0, 10, 0.75)
	b.rod(Vector2(-0.10, 0.10), Vector2(-0.38, 0.37), 0.070, 0.044, 0.01, 0, 1.25)
	b.rod(Vector2(-0.35, 0.34), Vector2(-0.45, 0.44), 0.062, 0.054, 0.02, 0, 0.9)
	b.rod(Vector2(-0.445, 0.435), Vector2(-0.455, 0.445), 0.054, 0.052, 0.025, 9, 0.5)
	return b.done()

## Constructor de mallas sin luces: cada cara lleva su propia "luz".
class B extends RefCounted:
	var st := SurfaceTool.new()
	func _init() -> void:
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
	func done() -> ArrayMesh:
		return st.commit()
	func _v(p: Vector3, uv: Vector2, tag: float, shade: float) -> void:
		st.set_uv(uv)
		st.set_uv2(Vector2(tag, shade))
		st.add_vertex(p)
	## 4 puntos (x, y de pantalla y profundidad z): se escalan por su z.
	func quad(a: Array, tag: int, shade: float) -> void:
		var uv: Array[Vector2] = [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
		for i: int in [0, 1, 2, 0, 2, 3]:
			var z: float = a[i * 3 + 2]
			_v(Vector3(float(a[i * 3]) * z, float(a[i * 3 + 1]) * z, -z), uv[i], tag, shade)
	func tri(a: Array, tag: int, shade: float) -> void:
		var uv: Array[Vector2] = [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1)]
		for i: int in 3:
			var z: float = a[i * 3 + 2]
			_v(Vector3(float(a[i * 3]) * z, float(a[i * 3 + 1]) * z, -z), uv[i], tag, shade)
	## Cara plana en unidades cuadradas, adelantada z.
	func flat(a: Array, z: float, tag: int, shade: float) -> void:
		var uv: Array[Vector2] = [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
		for i: int in [0, 1, 2, 0, 2, 3]:
			_v(Vector3(a[i * 2], a[i * 2 + 1], z), uv[i], tag, shade)
	## Barra redonda fingida: cinco franjas de luz a lo ancho.
	func rod(p: Vector2, q: Vector2, w0: float, w1: float, z: float, tag: int, shade: float) -> void:
		var d: Vector2 = (q - p).normalized()
		var n := Vector2(-d.y, d.x)
		if n.y < 0.0:
			n = -n   # la luz viene de arriba
		var lit: Array[float] = [0.35, 0.60, 1.0, 1.35, 0.85]
		for i: int in 5:
			var a: float = -1.0 + 0.4 * i
			var c: float = a + 0.4
			flat([p.x + n.x * w0 * a, p.y + n.y * w0 * a, q.x + n.x * w1 * a, q.y + n.y * w1 * a,
				q.x + n.x * w1 * c, q.y + n.y * w1 * c, p.x + n.x * w0 * c, p.y + n.y * w0 * c], z, tag, shade * lit[i])
