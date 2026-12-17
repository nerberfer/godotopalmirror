extends Control
class_name StaminaBar
## Segmented stamina meter: one pip per stamina bar, the current pip filling as it regenerates.
## Flashes red when you try a move you can't afford.

const C_FULL := Color(0.98, 0.84, 0.36)
const C_FILL := Color(0.78, 0.62, 0.24)
const C_EMPTY := Color(0.1, 0.09, 0.12)
const C_EDGE := Color(0.0, 0.0, 0.0)
const PIP_W := 14.0
const PIP_H := 4.0
const GAP := 2.0

var value := 3.0
var maximum := 3.0
var _flash := 0.0

func set_stamina(v: float, mx: float) -> void:
	value = v
	maximum = mx
	custom_minimum_size = Vector2(mx * (PIP_W + GAP), PIP_H)
	queue_redraw()

func flash() -> void:
	_flash = 0.35
	queue_redraw()

func _process(delta: float) -> void:
	if _flash > 0.0:
		_flash = maxf(_flash - delta, 0.0)
		queue_redraw()

func _draw() -> void:
	var n := int(ceilf(maximum - 0.001))
	for i in n:
		# a fractional last bar (4.1 stamina = 4 pips + a 0.1-wide sliver) is drawn at its real width
		var cap := minf(1.0, maximum - i)
		var r := Rect2(Vector2(i * (PIP_W + GAP), 0), Vector2(maxf(PIP_W * cap, 2.0), PIP_H))
		draw_rect(r.grow(1.0), C_EDGE)
		draw_rect(r, C_EMPTY.lerp(Color(0.6, 0.1, 0.1), _flash / 0.35))
		var fill := clampf(value - i, 0.0, cap)    # in bars, 0..cap
		if fill > 0.0:
			draw_rect(Rect2(r.position, Vector2(PIP_W * fill, PIP_H)), C_FULL if fill >= cap - 0.001 else C_FILL)
