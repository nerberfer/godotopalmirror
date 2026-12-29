extends Control
## The combo timer (MeleeCombo.time_left), low in the middle of the screen (Drayton, Dec 28 2026: "there is already so much going
## on with the reticle"): the combo count over a bar that closes in on its middle as the time runs out. The full width is
## TIMER_MAX, so the bar grows with the combo; the faint part is what the next hit fills. Lost, it goes cold, drops and fades.
## No class_name on purpose: the HUD preloads it.

const Art := preload("res://scripts/UI/hud_art.gd")
const WIDE := 180.0               # px at TIMER_MAX
const HIGH := 3.0
const LOW := 2.0                  # s left from which it blinks
const LOST := 0.7                 # s it takes to go
const DROP := 7.0                 # px
const C_FULL := Color(1.0, 0.76, 0.36)
const C_HOT := Color(1.0, 0.99, 0.94)
const C_LOST := Color(0.62, 0.58, 0.56)

var _left := 0.0
var _full := 0.0
var _hit := 0.0                   # 1 -> 0 after a hit filled it
var _saved := 0.0                 # 1 -> 0 after Steady Hands saved it
var _lost := 0.0                  # 1 -> 0 after it was lost
var _count: Label


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_count = Art.heading(Game.FONT_TITLE)
	add_child(_count)


## Once a frame, from the HUD.
func show_time(m: MeleeCombo, delta: float) -> void:
	_hit = maxf(_hit - delta * 5.0, 0.0)
	_saved = maxf(_saved - delta * 1.6, 0.0)
	_lost = maxf(_lost - delta / LOST, 0.0)
	if m.running():
		if m.time_left > _left + 0.1:
			_hit = 1.0
		_left = m.time_left
		_full = m.timer_full()
		_lost = 0.0
		Art.set_heading(_count, str(m.combo), size.x * 0.5, 17.0, 0.5)
	elif _lost <= 0.0:
		_left = 0.0
	visible = m.running() or _lost > 0.0
	queue_redraw()


func lost() -> void:
	_lost = 1.0


func saved() -> void:
	_saved = 1.0


func _draw() -> void:
	var fall := 1.0 - _lost if _lost > 0.0 else 0.0
	modulate.a = minf(_lost * 1.6, 1.0) if _lost > 0.0 else 1.0
	_count.modulate = C_LOST if _lost > 0.0 else Color.WHITE
	var at := Vector2(size.x * 0.5, 22.0 + DROP * fall * fall)
	var w := WIDE * _full / MeleeCombo.TIMER_MAX
	draw_rect(Rect2(at.x - w * 0.5 - 1.0, at.y - 1.0, w + 2.0, HIGH + 2.0), Color(0.04, 0.03, 0.05, 0.75))
	if _lost > 0.0:
		for side: float in [-1.0, 1.0]:                    # (it breaks in the middle)
			draw_rect(Rect2(at.x + side * (w * 0.25 + 3.0 * fall) - w * 0.25, at.y, w * 0.5, HIGH), C_LOST)
		return
	draw_rect(Rect2(at.x - w * 0.5, at.y, w, HIGH), Color(C_FULL, 0.22))
	var c := C_FULL.lerp(C_HOT, maxf(_hit, _saved))
	if _left < LOW:
		c = c.lerp(C_HOT, 0.5 + 0.5 * sin(_left * 14.0))
	var k := WIDE * _left / MeleeCombo.TIMER_MAX
	draw_rect(Rect2(at.x - k * 0.5, at.y, k, HIGH), c)
	if _saved > 0.0:
		var g := 1.0 + 4.0 * (1.0 - _saved)
		draw_rect(Rect2(at.x - w * 0.5 - g, at.y - g, w + g * 2.0, HIGH + g * 2.0), Color(C_HOT, _saved), false, 1.0)
