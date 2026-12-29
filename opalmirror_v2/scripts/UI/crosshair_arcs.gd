extends Control
## Resource arcs around the crosshair (drawn centred on this control's position):
##   lower-right - stamina, one segment per bar (a refilling bar fills in; flashes red when
##                 you try a move you can't afford)
##   lower-left  - the off-hand: grapple hooks / spell charges as one segment each, shield
##                 guard as a smooth fill (red while broken / empty)
## Both fade out once everything is full and nothing has changed for a moment.
##   approach ring - a thin gold ring that closes in on the crosshair at the same speed every
##                 swing and lands on the blade's contact (MeleeCombo.ring_state), then glows
##                 and fades over the click window. After that, a faint opal outline while a
##                 dash/jump/slide still counts; a primed special is a bright opal ring that
##                 shrinks around as its time runs out.
##   combo timer - an arc outside the target circle: the time your combo has left (MeleeCombo.time_left). A whole turn is
##                 TIMER_MAX, so it grows with the combo; it shatters when the combo is lost. (Before Dec 28 2026 and with F1's
##                 old combo rules: a lit circle while the combo is alive.)

const RADIUS := 13.0
const WIDTH := 1.75
const GAP_DEG := 9.0
const STAM_ARC := Vector2(75.0, 10.0)     # degrees, screen space (0 = right, 90 = down): fills from .x (bottom) outwards
const HAND_ARC := Vector2(105.0, 170.0)   # the off-hand on the left, next to the off-hand item
## Stamina is opal (what dash, jump and slide spend: opal means movement everywhere); the off-hand
## is yellow. Each stays on its own side (off-hand on the off-hand side).
const C_STAM := Color(0.62, 0.9, 1.0)
const C_STAM_PART := Color(0.3, 0.48, 0.5)
const C_HAND := Color(0.98, 0.84, 0.36)
const C_HAND_PART := Color(0.62, 0.48, 0.2)
const C_BROKEN := Color(0.95, 0.35, 0.25)
const C_EMPTY := Color(0.06, 0.05, 0.08, 0.85)
const C_FLASH := Color(0.8, 0.15, 0.12)
const SHOW_FOR := 1.2                     # seconds after the last change before fading
const RING_FROM := 12.0                   # approach ring: starting radius...
const RING_TO := 4.5                      # ...and where it lands (just around the crosshair)
const RING_W := 0.6
## ring colour, strongest alpha and thickness by streak (0, 1, 2+): one warm family that gets
## brighter and thicker (no orange: warm-to-red reads as a mistake next to the red miss flash).
## Finisher next: bright pale gold, drawn as a double ring.
const C_RING := [Color(0.95, 0.95, 0.95), Color(1.0, 0.96, 0.86), Color(1.0, 0.92, 0.68)]
const A_RING := [0.35, 0.5, 0.65]
const W_RING := [1.0, 1.3, 1.6]
const C_RING_FIN := Color(1.0, 0.94, 0.74)
const FIN_GAP := 1.6                       # px between the finisher's two rings
const C_MILE := Color(1.0, 0.7, 0.86)       # combo milestones (as in the string list)
const KEPT_TURN := 0.8                        # s: one lap of the light round a primed ring that is being held for you
const KEPT_TAIL := 0.45                       # share of the ring its tail covers
const C_CLICK := Color(1.0, 0.99, 0.94)       # click now: white hot, thick and swelling, nothing like the lit circle under it
const CLICK_W := 1.7
const CLICK_SWELL := 1.5                      # px it starts out wider, settling as the window runs out
const C_RING_ARMED := Color(0.62, 0.9, 1.0)   # a special is primed (moved on the beat): click to fire
## The Arcanist's cast countdown uses Arcane Bolt's colour, so it reads apart from movement opal (Drayton).
const C_RING_SPELL: Color = ItemDB.ARCANE_BOLT.color

var stam := 3.0
var stam_max := 3.0
var hand := 0.0
var hand_max := 0.0
var hand_broken := false
var hand_shown := false
var _flash := 0.0
var _idle := 0.0
var _alpha := 0.0
var _ring := {"mode": ""}
var _player: Node = null
var _streak := 0
var _fin_next := false
var _ripple := 0.0                         # 1 -> 0 after a timed step (an expanding ring)
var _ripple_fin := false
var _miss := 0.0                           # 1 -> 0 after a click off the beat (a faint red flash)
var _miss_d := 0.0                         # how early (-) or late (+) that click was, in seconds
const C_TARGET := Color(0.95, 0.95, 0.95, 0.28)   # the fixed target circle the timing ring lands on
const C_GHOST := Color(1.0, 0.42, 0.34)    # where the ring was on a mistimed click
var centre := Vector2.ZERO                 # where to draw (the crosshair's centre in this control)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## A click off the beat: a faint red flash round the crosshair (the combo starts over), and a
## red ghost ring where the timing ring was when you clicked: still outside the target circle if
## you were early, already shrunk inside it if you were late. d: seconds from the cue (- early).
func miss(d: float = 0.0) -> void:
	_miss = 1.0
	_miss_d = d


## A combo step landed on the beat: a ring ripples out from the crosshair.
## A combo milestone (Drayton, Dec 2026: the old pink screen-edge flash and shake read like being
## hit): a burst out from the crosshair instead, a pink ring flying out with short streaks.
## Good things burst out from the centre; damage presses in from the edges. Every
## second milestone of a combo (10, 20...): a second, trailing ring and more streaks.
const BURST_TIME := 0.32
const BURST_R := 38.0
var _burst := 0.0
var _burst_double := false
func milestone_burst(double: bool) -> void:
	_burst = 1.0
	_burst_double = double
	_burst_grand = Game.perk("standing_ovation")


## Standing Ovation: the burst reaches further, with more streaks and a last ring inside it.
const GRAND_R := 62.0
var _burst_grand := false


## The combo is alive (MeleeCombo.alive; Drayton, Dec 27 2026: "a better indicator of if the combo is alive or not"): the
## target circle stays lit the whole time, brighter as the count grows. When the combo is lost it shatters
## and the pieces fall away. Breaking only ever means lost.
## A thin, quiet bronze: as bright and thick as the click ring it looked stuck on "click now" (Drayton, Dec 27 2026).
const C_ALIVE := Color(0.93, 0.68, 0.3)
const ALIVE_A := Vector2(0.55, 0.8)           # its strength at 1 combo, and at ALIVE_FULL
const ALIVE_W := 0.6
const ALIVE_FULL := 10.0
const ALIVE_TRACK := 0.3                      # x that, under the blue ring running down (it must read first)
const OVER_TIME := 0.6
const OVER_FALL := 15.0                       # px the pieces drop
const C_OVER := Color(0.62, 0.58, 0.56)       # the pieces go cold
var _alive := false
var _count := 0
var _over := 0.0
var _over_n := 0
func combo_over(n: int) -> void:
	_over = 1.0
	_over_r = _lit_r()
	_over_n = n


const TIMER_R := 8.5                          # clear of the target circle and the blue ring, inside the stamina arc
const TIMER_W := 1.1
const TIMER_LOW := 2.0                        # s left from which it blinks
const C_TIMER := Color(1.0, 0.76, 0.36)
var _time := 0.0
var _time_full := 0.0
var _over_r := RING_TO
func _lit_r() -> float:
	return TIMER_R if Game.combo_timer else RING_TO


func _draw_timer() -> void:
	var from := -PI * 0.5
	draw_arc(centre, TIMER_R, from, from + TAU * _time_full / MeleeCombo.TIMER_MAX, 48, Color(0.05, 0.03, 0.05, 0.5), TIMER_W + 1.0, false)
	draw_arc(centre, TIMER_R, from, from + TAU * _time_full / MeleeCombo.TIMER_MAX, 48, Color(C_TIMER, 0.22), TIMER_W, false)
	var c := C_TIMER
	if _time < TIMER_LOW:
		c = c.lerp(C_CLICK, 0.5 + 0.5 * sin(_time * 14.0))
	c.a = 0.9
	if _time > 0.0:
		draw_arc(centre, TIMER_R, from, from + TAU * _time / MeleeCombo.TIMER_MAX, 48, c, TIMER_W, false)


## Steady Hands: a click off the beat that didn't break the string. The lit circle swells in gold and settles (it used to
## crack in pieces, which read as the combo breaking: Drayton, Dec 27 2026).
const HELD_TIME := 0.5
const C_HELD := Color(1.0, 0.92, 0.68)
var _held := 0.0
func held() -> void:
	_held = 1.0


## A Flawless hit (Drayton, Dec 17 2026: make it noticeable but not obtrusive): a thin gold
## diamond, the combo list's Flawless mark, flies out from the crosshair and fades, with four
## small diamonds on its corners. Smaller and shorter than the milestone burst; no sound.
const FLAWLESS_TIME := 0.3
const FLAWLESS_R := 17.0
const C_FLAWLESS := Color(1.0, 0.84, 0.4)
var _flawless := 0.0
func flawless_burst() -> void:
	_flawless = 1.0


func ripple(finisher: bool) -> void:
	_ripple = 1.0
	_ripple_fin = finisher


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
	_ring = m.ring_state() if m != null else {"mode": ""}
	_streak = int(m.streak) if m != null else 0
	_fin_next = m != null and _streak > 0 and m.finisher_next()
	_ripple = maxf(_ripple - delta * 3.0, 0.0)
	_burst = maxf(_burst - delta / BURST_TIME, 0.0)
	_held = maxf(_held - delta / HELD_TIME, 0.0)
	_over = maxf(_over - delta / OVER_TIME, 0.0)
	_alive = m != null and m.alive
	_count = int(m.combo) if m != null else 0
	_time = float(m.time_left) if m != null else 0.0
	_time_full = float(m.timer_full()) if m != null else 0.0
	_flawless = maxf(_flawless - delta / FLAWLESS_TIME, 0.0)
	_miss = maxf(_miss - delta * 2.0, 0.0)     # held a little longer, so the ghost ring can be read
	var full := stam >= stam_max - 0.001 and (not hand_shown or hand >= hand_max - 0.001)
	_idle = _idle + delta if full else 0.0
	var want := 0.0 if _idle > SHOW_FOR else 1.0
	_alpha = move_toward(_alpha, want, delta * (6.0 if want > _alpha else 2.5))
	queue_redraw()


func _draw() -> void:
	if _alive and Game.combo_timer:
		_draw_timer()
	elif _alive:
		var grown := clampf((_count - 1) / (ALIVE_FULL - 1.0), 0.0, 1.0)
		var lc := C_ALIVE
		lc.a = lerpf(ALIVE_A.x, ALIVE_A.y, grown) * (ALIVE_TRACK if _ring.get("mode", "") == "armed" else 1.0)
		draw_arc(centre, RING_TO, 0.0, TAU, 40, Color(0.05, 0.03, 0.05, lc.a * 0.6), ALIVE_W + 1.0, false)   # (a dark edge, to read on bright enemies)
		draw_arc(centre, RING_TO, 0.0, TAU, 40, lc, ALIVE_W, false)
	if _over > 0.0:
		_draw_shatter()
	if _miss > 0.0:
		# the target circle, and the ring where it was when you clicked: early = still outside it,
		# late = already shrunk inside it (so you can see which way to adjust)
		var tc := C_TARGET
		tc.a *= _miss * 1.6
		draw_arc(centre, RING_TO, 0.0, TAU, 40, tc, RING_W, false)
		var gr := RING_TO
		if _miss_d < 0.0:
			var gk := clampf(1.0 + _miss_d / MeleeCombo.APPROACH, 0.0, 1.0)
			gr = lerpf(RING_FROM, RING_TO, gk * gk * (3.0 - 2.0 * gk))
			gr = maxf(gr, RING_TO + 1.5)
		else:
			gr = clampf(RING_TO - 1.5 - 2.0 * _miss_d / maxf(MeleeCombo.CLICK_LATE, 0.01), 1.2, RING_TO - 1.5)
		var gc := C_GHOST
		gc.a = 0.85 * _miss
		draw_arc(centre, gr, 0.0, TAU, 32, gc, RING_W * 1.2, false)
	if _held > 0.0:
		var swell := sin(minf((1.0 - _held) * 1.6, 1.0) * PI)
		var hc := C_HELD
		hc.a = 0.95 * minf(_held * 2.5, 1.0)
		draw_arc(centre, _lit_r() + 2.5 * swell, 0.0, TAU, 40, hc, 1.0 + 0.6 * swell, false)
	if _burst > 0.0:
		var far := GRAND_R if _burst_grand else BURST_R
		var k := 1.0 - _burst
		var e := 1.0 - (1.0 - k) * (1.0 - k)           # fast out, easing off
		var bc := C_MILE
		bc.a = 0.85 * _burst
		draw_arc(centre, lerpf(RING_TO, far, e), 0.0, TAU, 48, bc, 1.4, false)
		if _burst_double:
			var e2 := clampf(e * 0.78, 0.0, 1.0)
			draw_arc(centre, lerpf(RING_TO, far, e2), 0.0, TAU, 48, bc, 1.0, false)
		if _burst_grand:
			draw_arc(centre, lerpf(RING_TO, far, e * 0.6), 0.0, TAU, 48, Color(1.0, 0.92, 0.72, 0.8 * _burst), 1.0, false)
		var n := (12 if _burst_double else 8) + (8 if _burst_grand else 0)
		for i in n:
			var a := TAU * float(i) / n + PI / n
			var d := Vector2(cos(a), sin(a))
			var r0 := lerpf(RING_FROM - 2.0, far - 6.0, e)
			var r1 := r0 + lerpf(7.0, 2.0, e)
			draw_line(centre + d * r0, centre + d * r1, bc, 1.0)
	if _flawless > 0.0:
		var fk := 1.0 - _flawless
		var fe := 1.0 - (1.0 - fk) * (1.0 - fk)        # fast out, easing off
		var fc := C_FLAWLESS
		fc.a = 0.9 * _flawless
		var r := lerpf(RING_TO + 2.0, FLAWLESS_R, fe)
		var dia := PackedVector2Array([centre + Vector2(0, -r), centre + Vector2(r, 0), centre + Vector2(0, r),
				centre + Vector2(-r, 0), centre + Vector2(0, -r)])
		draw_polyline(dia, fc, 1.0)
		var s := lerpf(1.6, 0.8, fe)
		for i in 4:
			var p := centre + Vector2.from_angle(PI * 0.5 * i + PI * 0.25) * (r * 0.75 + 3.0)
			draw_colored_polygon(PackedVector2Array([p + Vector2(0, -s), p + Vector2(s, 0), p + Vector2(0, s), p + Vector2(-s, 0)]), fc)
	if _ripple > 0.0:
		var rc: Color = C_RING_FIN if _ripple_fin else C_RING[2]
		rc.a = 0.6 * _ripple
		draw_arc(centre, lerpf(RING_TO, RING_FROM + 4.0, 1.0 - _ripple), 0.0, TAU, 40, rc, RING_W, false)
	var mode: String = _ring.get("mode", "")
	if mode != "":
		var k: float = clampf(float(_ring.get("k", 1.0)), 0.0, 1.0)
		var lvl := mini(_streak, 2)
		var c: Color = C_RING_FIN if _fin_next else C_RING[lvl]
		var top: float = A_RING[lvl] + (0.1 if _fin_next else 0.0)
		var w: float = RING_W * (1.6 if _fin_next else float(W_RING[lvl]))
		match mode:
			"approach":                                  # closing in, lands on the hit
				draw_arc(centre, RING_TO, 0.0, TAU, 40, C_TARGET, RING_W, false)   # where it must land
				c.a = lerpf(0.05, top, k)
				_streak_ring(lerpf(RING_FROM, RING_TO, k * k * (3.0 - 2.0 * k)), c, w)
			"glow":                                      # landed: click while it glows
				c = c.lerp(C_CLICK, 0.8)
				c.a = k
				_streak_ring(RING_TO + CLICK_SWELL * k * k, c, CLICK_W)
			"move":                                      # a dash/jump/slide still counts
				var mc := C_RING_ARMED
				mc.a = 0.22
				draw_arc(centre, RING_TO, 0.0, TAU, 40, mc, RING_W, false)
			"charge":                                    # charging: closes in pale gold (opal means movement), full when it lands
				var cc := C_RING_FIN
				var ck: float = clampf(float(_ring.get("k", 0.0)), 0.0, 1.0)
				if _ring.get("late", false):
					cc.a = 0.25
					draw_arc(centre, RING_TO, 0.0, TAU, 40, cc, RING_W, false)
				elif ck >= 1.0:
					cc.a = top + 0.3
					draw_arc(centre, RING_TO, 0.0, TAU, 40, cc, RING_W * 1.5, false)
				else:
					cc.a = lerpf(0.1, top + 0.1, ck)
					draw_arc(centre, lerpf(RING_FROM, RING_TO, ck * ck * (3.0 - 2.0 * ck)), 0.0, TAU, 40, cc, RING_W, false)
			"not_yet":                                   # hold your swing: faint and wide open, till it is asked for again
				var nc := C_RING_ARMED
				nc.a = 0.16
				draw_arc(centre, RING_FROM, 0.0, TAU, 40, nc, RING_W, false)
			"armed":                                     # primed: click before it runs out
				var ac := C_RING_SPELL if _ring.get("spell", false) else C_RING_ARMED
				ac.a = top + 0.2
				if _ring.get("kept", false):         # held for you through a boss's attacks: a light runs round it, so it doesn't look stuck
					_running_light(ac)
				else:
					draw_arc(centre, RING_TO, -PI * 0.5, -PI * 0.5 + TAU * k, 40, ac, RING_W * 1.5, false)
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


## The circle in uneven pieces: knocked outward, then tumbling down as they go cold. A short combo's are fainter.
func _draw_shatter() -> void:
	var t := 1.0 - _over
	var c := C_ALIVE.lerp(C_OVER, minf(t * 2.5, 1.0))
	c.a = minf(_over * 2.0, 1.0) * lerpf(0.6, 1.0, clampf((_over_n - 1) / 3.0, 0.0, 1.0))
	for i in 6:
		var a0 := TAU * i / 6.0 + 0.3 * sin(i * 2.7)
		var a1 := TAU * (i + 1) / 6.0 + 0.3 * sin((i + 1) % 6 * 2.7) - 0.2
		var mid := Vector2.from_angle((a0 + a1) * 0.5)
		var out := mid * (1.5 + 5.0 * (1.0 - (1.0 - t) * (1.0 - t))) * (0.8 + 0.35 * (i % 2))
		var at := centre + mid * _over_r + out + Vector2.DOWN * OVER_FALL * t * t * (0.75 + 0.2 * (i % 3))
		draw_set_transform(at, t * 2.2 * (1.0 if i % 2 == 0 else -1.0))
		draw_arc(-mid * _over_r, _over_r, a0, a1, 8, Color(0.05, 0.03, 0.05, c.a * 0.6), 2.2, false)
		draw_arc(-mid * _over_r, _over_r, a0, a1, 8, c, 1.2, false)
	draw_set_transform(Vector2.ZERO)


## A faint ring with a light running round it, its tail fading behind.
func _running_light(c: Color) -> void:
	var full := c.a
	c.a = full * 0.25
	draw_arc(centre, RING_TO, 0.0, TAU, 40, c, RING_W, false)
	var head := fmod(Time.get_ticks_msec() * 0.001 / KEPT_TURN, 1.0) * TAU
	var bit := TAU * KEPT_TAIL / 10.0
	for i in 10:
		c.a = full * (1.0 - i / 10.0)
		draw_arc(centre, RING_TO, head - bit * (i + 1), head - bit * i, 4, c, RING_W * 2.0, false)


## The timing ring; a second, fainter ring outside it when the next timed hit is the finisher.
func _streak_ring(r: float, c: Color, w: float) -> void:
	draw_arc(centre, r, 0.0, TAU, 40, c, w, false)
	if _fin_next:
		var c2 := c
		c2.a *= 0.6
		draw_arc(centre, r + FIN_GAP, 0.0, TAU, 40, c2, w * 0.7, false)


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
	draw_arc(centre, RADIUS, deg_to_rad(a0), deg_to_rad(a1), pts, c, WIDTH, false)
