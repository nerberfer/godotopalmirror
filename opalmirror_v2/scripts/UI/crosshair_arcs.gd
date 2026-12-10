extends Control
## Resource arcs around the crosshair (drawn centred on this control's position):
##   lower-left  - stamina, one segment per bar (a refilling bar fills in; flashes red when
##                 you try a move you can't afford)
##   lower-right - the off-hand: grapple hooks / spell charges as one segment each, shield
##                 guard as a smooth fill (red while broken / empty)
## Both fade out once everything is full and nothing has changed for a moment.
##   approach ring - a thin gold ring that closes in on the crosshair during a combo step and
##                 lands as the beat window opens (MeleeCombo.beat_state); it glows while the
##                 window is open, and goes once you've clicked.

const RADIUS := 13.0
const WIDTH := 1.75
const GAP_DEG := 9.0
const STAM_ARC := Vector2(105.0, 170.0)   # degrees, screen space (0 = right, 90 = down): fills from .x (bottom) outwards
const HAND_ARC := Vector2(75.0, 10.0)
const C_STAM := Color(0.98, 0.84, 0.36)
const C_STAM_PART := Color(0.62, 0.48, 0.2)
const C_HAND := Color(0.62, 0.78, 0.95)
const C_HAND_PART := Color(0.4, 0.52, 0.68)
const C_BROKEN := Color(0.95, 0.35, 0.25)
const C_EMPTY := Color(0.06, 0.05, 0.08, 0.85)
const C_FLASH := Color(0.8, 0.15, 0.12)
const SHOW_FOR := 1.2                     # seconds after the last change before fading
const RING_FROM := 17.0                   # approach ring: starting radius...
const RING_TO := 4.5                      # ...and where it lands (just around the crosshair)
const C_RING := Color(1.0, 0.8, 0.35)

var stam := 3.0
var stam_max := 3.0
var hand := 0.0
var hand_max := 0.0
var hand_broken := false
var hand_shown := false
var _flash := 0.0
var _idle := 0.0
var _alpha := 0.0
var _beat := Vector2(-1.0, 0.0)
var _player: Node = null
var _pulse := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_stamina(cur: float, mx: float) -> void:
	if absf(cur - stam) > 0.001 or absf(mx - stam_max) > 0.001:
		_idle = 0.0
	stam = cur
	stam_max = mx


func flash() -> void:
	_flash = 0.35
	_idle = 0.0


func set_offhand(cur: float, mx: float, broken: bool, shown: bool) -> void:
	if absf(cur - hand) > 0.001 or broken != hand_broken or shown != hand_shown:
		_idle = 0.0
	hand = cur
	hand_max = mx
	hand_broken = broken
	hand_shown = shown


func _process(delta: float) -> void:
	_flash = maxf(_flash - delta, 0.0)
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("Player")
	var m = _player.get("melee") if _player else null
	_beat = m.beat_state() if m != null else Vector2(-1.0, 0.0)
	_pulse = _pulse + delta * 18.0 if _beat.y > 0.0 else 0.0
	var full := stam >= stam_max - 0.001 and (not hand_shown or hand >= hand_max - 0.001)
	_idle = _idle + delta if full else 0.0
	var want := 0.0 if _idle > SHOW_FOR else 1.0
	_alpha = move_toward(_alpha, want, delta * (6.0 if want > _alpha else 2.5))
	queue_redraw()


func _draw() -> void:
	if _beat.x >= 0.0:
		var k: float = clampf(_beat.x, 0.0, 1.0)
		var r := lerpf(RING_FROM, RING_TO, k * k * (3.0 - 2.0 * k))
		var c := C_RING
		if _beat.y > 0.0:
			c = c.lightened(0.35)
			r += 0.4 * sin(_pulse)
			draw_arc(Vector2.ZERO, r, 0.0, TAU, 32, c, 1.4, false)
		else:
			c.a = lerpf(0.15, 0.85, k)
			draw_arc(Vector2.ZERO, r, 0.0, TAU, 32, c, 0.9, false)
	if _alpha <= 0.01:
		return
	var stam_col := C_STAM.lerp(C_FLASH, _flash / 0.35)
	_segments(STAM_ARC, int(round(stam_max)), stam, stam_col, C_STAM_PART)
	if hand_shown and hand_max > 0.0:
		var col := C_BROKEN if hand_broken else C_HAND
		if hand_max <= 8.0:
			_segments(HAND_ARC, int(round(hand_max)), hand, col, C_HAND_PART)
		else:
			_fill(HAND_ARC, hand / hand_max, col)


## n segments along the arc; `value` of them full (the next one part-filled).
func _segments(arc: Vector2, n: int, value: float, full: Color, part: Color) -> void:
	if n <= 0:
		return
	var span := arc.y - arc.x
	var seg := (absf(span) - GAP_DEG * (n - 1)) / n * signf(span)
	var step := seg + GAP_DEG * signf(span)
	for k in n:
		var a0 := arc.x + step * k
		_arc(a0, a0 + seg, C_EMPTY)
		var f := clampf(value - k, 0.0, 1.0)
		if f > 0.0:
			_arc(a0, a0 + seg * f, full if f >= 1.0 else part)


## One continuous bar along the arc, filled to `frac`.
func _fill(arc: Vector2, frac: float, col: Color) -> void:
	_arc(arc.x, arc.y, C_EMPTY)
	if frac > 0.0:
		_arc(arc.x, lerpf(arc.x, arc.y, clampf(frac, 0.0, 1.0)), col)


func _arc(a0: float, a1: float, col: Color) -> void:
	var c := col
	c.a *= _alpha
	var pts := maxi(3, int(absf(a1 - a0) / 3.0))
	draw_arc(Vector2.ZERO, RADIUS, deg_to_rad(a0), deg_to_rad(a1), pts, c, WIDTH, false)
