class_name BossBar
extends Control
## Barra del jefe (arriba al centro): nombre, vida, ruptura y las partes que le quedan.
## Se dibuja en un solo Control y solo se redibuja cuando algo cambia.

const W: float = 620.0
var boss: BossZombie
var _key: String = ""
var _lag: float = 1.0
var _font: Font

func _ready() -> void:
	_font = ThemeDB.fallback_font
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	anchor_left = 0.5
	anchor_right = 0.5
	offset_left = -W * 0.5
	offset_right = W * 0.5
	offset_top = 26.0
	offset_bottom = 110.0
	visible = false

func _process(delta: float) -> void:
	if boss == null or not is_instance_valid(boss) or not boss.active:
		boss = null
		for n: Node in get_tree().get_nodes_in_group(&"boss"):
			if (n as BossZombie).active:
				boss = n as BossZombie
				_lag = 1.0
				break
		visible = boss != null
		if boss == null:
			return
	var hp: float = clampf(boss.health / boss.data.max_health, 0.0, 1.0)
	_lag = maxf(move_toward(_lag, hp, delta * 0.25), hp)
	var k: String = "%.3f %.3f %.2f %s" % [hp, _lag, boss.break_ratio(), boss.is_broken()]
	for p: BossPart in boss.parts.values():
		k += " %.2f" % p.ratio()
	if k != _key:
		_key = k
		queue_redraw()

func _draw() -> void:
	if boss == null:
		return
	var hp: float = clampf(boss.health / boss.data.max_health, 0.0, 1.0)
	var red := Color(1.0, 0.32, 0.22)
	draw_string_outline(_font, Vector2(0, 20), boss.data.display_name.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 22, 6, Color(0, 0, 0, 0.8))
	draw_string(_font, Vector2(0, 20), boss.data.display_name.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 22, red)
	if boss.is_broken():
		draw_string(_font, Vector2(0, 20), "¡ROTO! · DAÑO ×2", HORIZONTAL_ALIGNMENT_RIGHT, W, 20, Color(1.0, 0.75, 0.3))
	draw_rect(Rect2(0, 28, W, 16), Color(0.02, 0.05, 0.07, 0.85))
	draw_rect(Rect2(0, 28, W * _lag, 16), Color(1.0, 0.85, 0.6, 0.7))
	draw_rect(Rect2(0, 28, W * hp, 16), red)
	draw_rect(Rect2(0, 46, W, 4), Color(0.02, 0.05, 0.07, 0.85))
	draw_rect(Rect2(0, 46, W * boss.break_ratio(), 4), Color(1.0, 0.75, 0.3))
	var n: int = boss.parts.size()
	var cw: float = (W - 8.0 * (n - 1)) / n
	var i: int = 0
	for p: BossPart in boss.parts.values():
		var x: float = i * (cw + 8.0)
		var col: Color = Color(0.5, 0.91, 1.0) if p.alive else Color(0.45, 0.45, 0.45)
		draw_rect(Rect2(x, 56, cw, 22), Color(0.02, 0.05, 0.07, 0.8))
		draw_rect(Rect2(x, 56, cw * p.ratio(), 22), Color(col, 0.35))
		draw_rect(Rect2(x, 56, cw, 22), Color(col, 0.7), false, 1.0)
		draw_string(_font, Vector2(x, 73), p.label if p.alive else p.label + (" ROTA" if p.label.ends_with("A") else " ROTO"),
			HORIZONTAL_ALIGNMENT_CENTER, cw, 15, Color.WHITE if p.alive else col)
		i += 1
