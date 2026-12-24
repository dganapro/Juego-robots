class_name PadGlyphs
extends RefCounted
## Nombres de botones según el mando conectado (Xbox/genérico o PlayStation).
## La fuente por defecto de Godot no trae ✕ ○ □ △, así que los símbolos de
## PlayStation se dibujan como texturas pequeñas y se insertan en un
## RichTextLabel del HUD (add_image).

enum Style { XBOX, PLAYSTATION }

## Para pruebas: -1 = detectar; 0/1 = forzar estilo.
static var force_style: int = -1
static var _tex: Dictionary = {}

const PS_TEXT: Dictionary = {"RB": "R1", "LB": "L1", "RT": "R2", "LT": "L2", "Back": "SHARE", "Start": "OPTIONS"}
const PS_FACE: Dictionary = {"A": &"cross", "B": &"circle", "X": &"square", "Y": &"triangle"}
const PS_COLORS: Dictionary = {
	&"cross": Color(0.55, 0.7, 1.0), &"circle": Color(1.0, 0.45, 0.45),
	&"square": Color(1.0, 0.55, 0.85), &"triangle": Color(0.4, 0.95, 0.75),
}

static func is_playstation_name(n: String) -> bool:
	var s: String = n.to_lower()
	for key: String in ["ps4", "ps5", "playstation", "dualshock", "dualsense", "sony", "054c", "wireless controller"]:
		if s.contains(key):
			return true
	return false

static func style() -> Style:
	if force_style >= 0:
		return force_style as Style
	for d: int in Input.get_connected_joypads():
		if is_playstation_name(Input.get_joy_name(d)):
			return Style.PLAYSTATION
	return Style.PLAYSTATION if _web_says_playstation() else Style.XBOX

## En la web Godot llama a todos los mandos estándar igual ("Standard Gamepad
## Mapping"): el nombre real solo lo sabe el navegador. Se consulta cada 2 s.
static var _web_ps: bool = false
static var _web_next_ms: int = 0

static func _web_says_playstation() -> bool:
	if not OS.has_feature("web") or Input.get_connected_joypads().is_empty():
		return false
	var now: int = Time.get_ticks_msec()
	if now >= _web_next_ms:
		_web_next_ms = now + 2000
		var ids: Variant = JavaScriptBridge.eval("Array.from(navigator.getGamepads?navigator.getGamepads():[]).map(g=>g?g.id:'').join('|')", true)
		_web_ps = is_playstation_name(str(ids))
	return _web_ps

## Texto simple (sin imágenes): L1/R1/R2… y para las caras "Cruz"/"Círculo"…
static func key_text(token: String) -> String:
	if style() != Style.PLAYSTATION:
		return token
	return PS_TEXT.get(token, token)

## Parte un texto de ayuda de mando ("X ligero · RB especial") en trozos:
## [["t", "texto"], ["i", &"square"], …]. Con mando Xbox queda un solo trozo.
static func segments(text: String) -> Array:
	if style() != Style.PLAYSTATION:
		return [["t", text]]
	var re := RegEx.create_from_string("\\b(RB|LB|RT|LT|Back|Start|A|B|X|Y)\\b")
	var out: Array = []
	var last: int = 0
	var buf: String = ""
	for m: RegExMatch in re.search_all(text):
		buf += text.substr(last, m.get_start() - last)
		var t: String = m.get_string()
		if PS_FACE.has(t):
			out.append(["t", buf])
			buf = ""
			out.append(["i", PS_FACE[t]])
		else:
			buf += PS_TEXT.get(t, t)
		last = m.get_end()
	out.append(["t", buf + text.substr(last)])
	return out

## Escribe el texto en un RichTextLabel con los símbolos dibujados.
static func fill_rich(rtl: RichTextLabel, text: String, size: int = 20) -> void:
	rtl.clear()
	for seg: Array in segments(text):
		if seg[0] == "i":
			rtl.add_image(texture(seg[1]), size, size)
		elif String(seg[1]) != "":
			rtl.add_text(seg[1])

static func texture(kind: StringName) -> ImageTexture:
	if _tex.has(kind):
		return _tex[kind]
	var n: int = 48
	var img := Image.create_empty(n, n, false, Image.FORMAT_RGBA8)
	var col: Color = PS_COLORS.get(kind, Color.WHITE)
	var c := Vector2(n, n) * 0.5
	for y: int in n:
		for x: int in n:
			var p := Vector2(x + 0.5, y + 0.5) - c
			var d: float = _sdf(kind, p, n * 0.3)
			var a: float = clampf(1.5 - absf(d) * 0.9, 0.0, 1.0)   # trazo de ~3 px
			var ring: float = clampf(1.0 - absf(p.length() - n * 0.46) * 0.8, 0.0, 1.0) * 0.55
			var px := Color(col, a)
			if ring > a:
				px = Color(0.85, 0.9, 1.0, ring)
			img.set_pixel(x, y, px)
	var tex := ImageTexture.create_from_image(img)
	_tex[kind] = tex
	return tex

## Distancia con signo al contorno del símbolo (0 = sobre la línea).
static func _sdf(kind: StringName, p: Vector2, s: float) -> float:
	match kind:
		&"circle":
			return p.length() - s
		&"square":
			var q := Vector2(absf(p.x), absf(p.y)) - Vector2(s, s) * 0.85
			return maxf(q.x, q.y)
		&"triangle":
			# Triángulo equilátero con vértice arriba: distancia a sus 3 lados.
			var pts: Array[Vector2] = [Vector2(0, -s), Vector2(s * 0.95, s * 0.7), Vector2(-s * 0.95, s * 0.7)]
			return minf(_seg(p, pts[0], pts[1]), minf(_seg(p, pts[1], pts[2]), _seg(p, pts[2], pts[0])))
		_:
			var a: float = _seg(p, Vector2(-s, -s) * 0.8, Vector2(s, s) * 0.8)
			var b: float = _seg(p, Vector2(-s, s) * 0.8, Vector2(s, -s) * 0.8)
			return minf(a, b)

static func _seg(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab: Vector2 = b - a
	var t: float = clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
	return (p - (a + ab * t)).length()
