extends Control
## One of the lessons' small moving pictures: what the crosshair shows at that moment, in its own shapes and colours
## (crosshair_arcs.gd), or the enemy to watch. No class_name on purpose: the lesson screen preloads it.

const Arcs := preload("res://scripts/UI/crosshair_arcs.gd")
const Art := preload("res://scripts/UI/hud_art.gd")
const FOE := preload("res://assets/ui/portraits/sentry.png")
const SIZE := 34.0
const LOOP := 1.9                # s
const LAND := 0.95               # when the ring meets the circle

var kind := "":
	set(v):
		kind = v
		queue_redraw()
var _t := 0.0


func _init() -> void:
	custom_minimum_size = Vector2.ONE * SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	_t = fmod(_t + delta, LOOP)
	if is_visible_in_tree():
		queue_redraw()


func _hoop(r: float, c: Color, w := 1.0, part := 1.0) -> void:
	draw_arc(Vector2.ONE * SIZE * 0.5, r, -PI * 0.5, -PI * 0.5 + TAU * part, 40, c, w, false)


## The combo timer: the score drains, and a hit (`hit` over 0) fills it (style_panel.gd).
var _score: Label
func _timer(hit: float) -> void:
	if _score == null:
		_score = Art.heading(Game.FONT_SMALL)
		_score.material = ShaderMaterial.new()
		_score.material.shader = StylePanel.FILL
		add_child(_score)
	var foot := Game.ui_font.get_ascent(Game.FONT_SMALL)
	Art.set_heading(_score, "90" if hit > 0.0 else "60", SIZE - 3.0, SIZE - 3.0, 1.0)
	for pair: Array in [["top", foot - 7.0], ["foot", foot], ["level", 1.0 if hit > 0.0 else 1.0 - 0.8 * _t / LAND], ["clock", _t]]:
		_score.material.set_shader_parameter(pair[0], pair[1])


func _draw() -> void:
	draw_rect(Rect2(0, 0, SIZE, SIZE), Color(0.04, 0.03, 0.05, 0.85))
	draw_rect(Rect2(0.5, 0.5, SIZE - 1, SIZE - 1), Color(0.55, 0.42, 0.22, 0.8), false, 1.0)
	var c := Vector2.ONE * SIZE * 0.5
	if kind in ["foe", "strike"]:                      # the Sentry, and its ring coming at you
		if kind == "strike":
			var out := fmod(_t / LOOP * 1.5, 1.0)
			draw_set_transform(c + Vector2(0, 10), 0.0, Vector2(1.0, 0.36))
			draw_arc(Vector2.ZERO, lerpf(4.0, 16.0, out), 0.0, TAU, 32, Color(1.0, 0.5, 0.2, 1.0 - out * 0.6), 2.0, false)
			draw_set_transform(Vector2.ZERO)
		draw_texture_rect(FOE, Rect2(3, 2, SIZE - 6, SIZE - 6), false)
		return
	for d: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		draw_line(c + d * 1.0, c + d * 3.0, Color(0.95, 0.95, 0.95, 0.85), 1.0)
	var to: float = Arcs.RING_TO + 1.5
	var k := clampf(_t / LAND, 0.0, 1.0)
	k = k * k * (3.0 - 2.0 * k)
	var after := clampf((_t - LAND) / (LOOP - LAND), 0.0, 1.0)
	var closing := lerpf(14.0, to, k)
	var gold: Color = Arcs.C_RING[2]
	match kind:
		"close", "double":
			_hoop(to, Color(1, 1, 1, 0.35))
			_timer(after)
			var a := 0.25 + 0.6 * k if after <= 0.0 else 1.0 - after
			_hoop(closing, Color(gold if after <= 0.0 else Arcs.C_CLICK, a), 1.0 if after <= 0.0 else 2.5)
			if kind == "double":
				_hoop(closing + 2.2, Color(gold, a * 0.7))
		"move":                                        # the same, met by a movement ability
			_hoop(to, Color(1, 1, 1, 0.35))
			_timer(0.0)
			if after <= 0.0:
				_hoop(closing, Color(gold, 0.25 + 0.6 * k))
			else:
				_hoop(to, Arcs.C_RING_ARMED, 2.0)
		"miss":
			_hoop(to, Color(1, 1, 1, 0.35))
			if _t < LAND * 0.6:
				_hoop(closing, Color(gold, 0.25 + 0.6 * k))
			else:
				var s := clampf(LAND * 0.6 / LAND, 0.0, 1.0)
				_hoop(lerpf(14.0, to, s * s * (3.0 - 2.0 * s)), Color(Arcs.C_GHOST, 1.0 - clampf((_t - LAND * 0.6) / 1.1, 0.0, 1.0) * 0.8), 1.5)
		"armed":
			_hoop(to, Arcs.C_RING_ARMED, 2.0, 1.0 - _t / LOOP)
		"refill":                                      # (it runs down, then a second movement ability fills it again)
			var half := LOOP * 0.5
			_hoop(to, Arcs.C_RING_ARMED, 2.0, 1.0 - fmod(_t, half) / LOOP * 1.6)
		"spell":
			_hoop(to, Arcs.C_RING_SPELL, 2.0, 1.0 - _t / LOOP)
		"milestone":
			var out := minf(_t / 0.45, 1.0)
			_hoop(to, Color(1, 1, 1, 0.35))
			_hoop(lerpf(to, 14.0, out), Color(Arcs.C_MILE, clampf(1.6 - _t, 0.0, 0.95)), 1.5)
		"flawless":
			var r := lerpf(5.0, 14.0, minf(_t / 0.45, 1.0))
			var fc := Color(Arcs.C_FLAWLESS, clampf(1.6 - _t, 0.0, 1.0))
			draw_polyline(PackedVector2Array([c + Vector2(0, -r), c + Vector2(r, 0), c + Vector2(0, r), c + Vector2(-r, 0), c + Vector2(0, -r)]), fc, 1.0)
