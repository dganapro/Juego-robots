class_name AllyInput
extends NetInput
## Entrada de un aliado: la IA (AllyPilot) escribe aquí lo que "pulsa" y el mecha la lee
## igual que la de un jugador (mismos estados, armas y espada).

func hold(action: StringName, on: bool) -> void:
	var i: int = BUTTONS.find(action)
	if i < 0:
		return
	if on and not ((_held >> i) & 1):
		_cnt[i] = (_cnt[i] + 1) & 0xFF
	_held = (_held | (1 << i)) if on else (_held & ~(1 << i))

## Toque corto: pulsa un tick sin mantener.
func tap(action: StringName) -> void:
	var i: int = BUTTONS.find(action)
	if i >= 0:
		_cnt[i] = (_cnt[i] + 1) & 0xFF

func release_all() -> void:
	_held = 0
	move = Vector2.ZERO
