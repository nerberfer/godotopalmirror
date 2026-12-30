extends RefCounted
## What the two hands do besides the strikes (Drayton, Dec 30 2026): putting one weapon away and bringing the next one
## up, raising a shield, bashing, casting, firing the hook, and each class's own way of standing about. Every move is a
## few keys: it goes out at once (the game acts on the frame you press), overshoots, recoils and settles, and the other
## hand answers it. The Viewmodel adds `out` to the resting poses; nothing here touches timing, reach or what is hit.

## One key: [seconds, weapon hand x y (px of 480x270, y down), roll (deg), size, off-hand x y (px), its turn (deg about
## X, Y, Z), nearer (m), drive]. `drive` is the off-hand's own move 0..1: the bash, the staff's thrust, the launcher's punch.
enum {T, WX, WY, WROLL, WSIZE, OX, OY, RX, RY, RZ, NEAR, DRIVE, N}

const ACTS := {
	# the shield goes out and round; the weapon hand is pulled back by it, then both drop past rest
	"bash": [[0.05, 20, 14, -9, -0.05, 6, -20, 0, 0, 0, 0, 1.0], [0.12, 25, 18, -11, -0.05, 7, -22, 0, 0, 0, 0, 0.94],
		[0.28, -6, -4, 4, 0.02, -7, 13, 7, 0, 5, 0.07, -0.12], [0.42, 1, 1, -1, 0, 1, -2, -1, 0, -1, 0, 0.02], [0.52]],
	# a blow on the raised shield drives both hands back to you
	"hit": [[0.035, 8, 12, -5, 0.03, -7, 15, 9, 0, -6, 0.14, 0], [0.09, 6, 9, -4, 0.02, -5, 11, 7, 0, -5, 0.1, 0],
		[0.22, -2, -2, 1, 0, 2, -3, -2, 0, 1, -0.02, 0], [0.32]],
	# a perfect one is thrown back out
	"perfect": [[0.03, 4, 7, -3, 0, -3, 7, 4, 0, -3, 0.06, 0], [0.09, 12, 10, -7, -0.02, 6, -14, -9, 0, 5, -0.16, 0],
		[0.26, -3, -2, 2, 0, -2, 4, 2, 0, -1, 0.03, 0], [0.38]],
	# casts: a thrust for what flies out, and a shape of its own for the rest
	"arcane": [[0.045, 9, 8, -4, 0, 0, 0, 0, 0, 0, 0, 1.0], [0.1, 10, 9, -5, 0, 0, 0, 0, 0, 0, 0, 0.94],
		[0.25, -3, -3, 2, 0, -5, 9, 5, 0, 2, 0.05, -0.16], [0.38, 1, 0, 0, 0, 1, -1, -1, 0, 0, 0, 0.03], [0.5]],
	"spark": [[0.04, 6, 6, -3, 0, 10, -8, 0, 0, -20, 0, 0.8], [0.09, 7, 6, -3, 0, 13, -6, 0, 0, -25, 0, 0.7],
		[0.2, -2, -2, 1, 0, -6, 4, 0, 0, 9, 0, -0.1], [0.3, 0, 0, 0, 0, 1, -1, 0, 0, -2, 0, 0], [0.4]],
	# Stone Fist comes up out of the floor: the staff is driven down
	"stone": [[0.05, 6, -12, -5, 0.02, 2, 46, -14, 0, -4, 0.04, 0.55], [0.13, 7, -14, -6, 0.02, 2, 50, -15, 0, -4, 0.04, 0.5],
		[0.32, -2, 5, 2, 0, 0, -12, 5, 0, 1, 0, -0.05], [0.46, 0, -1, 0, 0, 0, 2, -1, 0, 0, 0, 0], [0.58]],
	# Blink pulls you after it: the hands are left behind, then catch up
	"blink": [[0.05, 14, 22, -7, 0.06, -16, 26, 13, 0, 8, 0.14, 0.35], [0.12, 12, 18, -6, 0.05, -14, 22, 11, 0, 7, 0.12, 0.25],
		[0.28, -5, -7, 3, -0.02, 5, -9, -4, 0, -2, -0.04, 0], [0.42]],
	# Ward is held up before you
	"ward": [[0.07, 5, 9, -3, 0, 26, -34, 5, 0, -13, 0.1, 0.3], [0.24, 5, 10, -3, 0, 28, -37, 5, 0, -14, 0.1, 0.3],
		[0.46, -1, -2, 1, 0, -2, 6, -2, 0, 3, 0, 0], [0.6]],
	# the hook leaves: the fist punches out and is kicked back up by it
	"fire": [[0.05, 13, 11, -7, 0, 0, 0, 0, 0, 0, 0, 1.0], [0.13, 14, 12, -7, 0, 0, -2, 3, 0, 0, 0, 0.95],
		[0.26, -3, -3, 2, 0, -8, -9, 13, 0, 4, 0.08, -0.15], [0.4, 0, 0, 0, 0, 2, 2, -2, 0, -1, 0, 0.06], [0.52]],
	# ... and knocks the launcher as it docks
	"dock": [[0.04, 2, 3, -1, 0, -7, 13, 9, 0, -4, 0.08, 0], [0.16, -1, -1, 0, 0, 2, -4, -3, 0, 1, -0.02, 0], [0.28]],
	# what the off-hand holds is changed
	"off_away": [[0.12, 3, 4, -2, 0, -46, 190, 0, 0, 24, 0, 0]],
	"off_up": [[0.0, 3, 4, -2, 0, -46, 190, 0, 0, 24, 0, 0], [0.17, -2, -3, 1, 0, 5, -10, 0, 0, -7, 0, 0],
		[0.29, 0, 1, 0, 0, -1, 3, 0, 0, 2, 0, 0], [0.4]],
}

## Standing about: something each class does now and then.
const IDLES := {
	# settles the shield on the arm, then rolls the weapon's weight
	"guardian": [
		[[0.35, 0, 1, 0, 0, 3, -15, -3, 0, -5, 0, 0], [0.5, 0, 1, 0, 0, 3, -16, -3, 0, -5, 0, 0], [0.62, 0, 5, -1, 0, -1, 7, 2, 0, 2, 0.02, 0],
			[0.8, 0, -1, 0, 0, 0, -2, 0, 0, 0, 0, 0], [1.05]],
		[[0.4, 7, 9, 13, 0.02, 0, 1, 0, 0, 0, 0, 0], [0.75, 5, 8, 14, 0.02, 0, 1, 0, 0, 0, 0, 0], [1.05, -3, -7, -7, 0, 0, 0, 0, 0, 0, 0, 0],
			[1.35, 0, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0], [1.6]],
	],
	# leans the staff's head in to look at it, or turns it slowly
	"arcanist": [
		[[0.6, 3, 5, -2, 0, 15, -13, 6, 0, -9, 0.12, 0.0], [1.0, 4, 6, -2, 0, 17, -15, 6, 22, -10, 0.13, 0.22], [1.6, 4, 6, -2, 0, 16, -14, 6, -16, -9, 0.13, 0.22],
			[2.2, 0, -1, 0, 0, -1, 2, 0, 0, 1, 0, 0], [2.6]],
		[[0.3, 0, 0, 0, 0, 1, -12, 0, 0, 2, 0, 0], [0.45, 0, 1, 0, 0, 1, 7, 0, 0, 0, 0, 0.12], [0.62, 0, 0, 0, 0, 0, -3, 0, 0, 0, 0, 0], [0.9]],
	],
	# looks the launcher over, or bounces the weapon in the hand
	"grappler": [
		[[0.4, 1, 3, -1, 0, 22, -34, 6, -14, 10, 0, 0], [0.75, 1, 4, -1, 0, 24, -37, 6, -16, 24, 0, 0], [1.15, 1, 4, -1, 0, 23, -36, 6, -14, -12, 0, 0],
			[1.55, 0, 0, 0, 0, -2, 4, 0, 0, 0, 0, 0], [1.85]],
		[[0.16, 0, 8, -3, 0, 0, 1, 0, 0, 0, 0, 0], [0.34, -2, -13, 11, 0, 0, -1, 0, 0, 0, 0, 0], [0.52, 0, 9, -4, 0, 0, 1, 0, 0, 0, 0, 0],
			[0.68, 0, -3, 1, 0, 0, 0, 0, 0, 0, 0, 0], [0.9]],
	],
}
const IDLE_FIRST := Vector2(4.0, 6.0)      # s of standing still before the first
const IDLE_NEXT := Vector2(7.0, 12.0)
const IDLE_OFF := 0.12                     # s to drop it when you do something

## Breathing: [px across, px up and down, breaths a second, roll] for the weapon hand; the off-hand half a beat behind.
const BREATH := {"guardian": [0.8, 2.4, 0.2, 0.7], "arcanist": [2.6, 1.7, 0.16, 1.0], "grappler": [1.1, 1.9, 0.34, 1.3]}

## Changing weapons: away, and up again a little past its place. A heavy one takes longer and sags as it stops.
const AWAY := 0.12
const RISE := 0.26
const DROP := Vector2(46, 300)
const DROP_ROLL := -38.0

## The shield's rise and fall between your side and your guard: springs (stiffness, damping).
const GUARD_UP := Vector2(620.0, 33.0)
const GUARD_DOWN := Vector2(190.0, 24.0)
const BRACE := [15.0, 20.0, -8.0]          # the weapon hand behind a raised shield: x, y, roll

var out: Array[float] = []                 # this frame's sum, laid out like a key
var guard := 0.0                           # 0 at your side .. 1 up (a little past as it stops)
var swap_t := -1.0                         # s into changing weapons (< 0: not)
var heft := 1.0
var _guard_v := 0.0
var _act: Array = []                       # keys, the first where the hands were as it began
var _act_t := 0.0
var _now: Array[float] = []                # the act's own part of `out`
var _idle: Array = []
var _idle_t := 0.0
var _idle_k := 0.0
var _still := 0.0
var _wait := 5.0
var _breath := 0.0
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	out = _zero()
	_now = _zero()


static func _zero() -> Array[float]:
	var a: Array[float] = []
	a.resize(N)
	a.fill(0.0)
	return a


## Start a move from wherever the last one has the hands.
func play(act: String) -> void:
	var from := _now.duplicate()
	from[T] = 0.0
	_act = [from] + ACTS[act] if float(ACTS[act][0][T]) > 0.0 else ACTS[act]
	_act_t = 0.0
	_drop_idle()


func start_swap(weight: float) -> void:
	heft = weight
	swap_t = 0.0


func _drop_idle() -> void:
	_still = 0.0
	_wait = _rng.randf_range(IDLE_FIRST.x, IDLE_FIRST.y)


## `busy`: anything but standing there.
func step(delta: float, cls: String, block: bool, busy: bool) -> void:
	var to := 1.0 if block else 0.0
	var sp := GUARD_UP if block else GUARD_DOWN
	var left := minf(delta, 0.1)
	while left > 0.0:
		var dt := minf(left, 1.0 / 240.0)
		left -= dt
		_guard_v += ((to - guard) * sp.x - _guard_v * sp.y) * dt
		guard += _guard_v * dt
	_now = _zero()
	if not _act.is_empty():
		_act_t += delta
		if _act_t >= float(_act[-1][T]) and (_act[-1] as Array).size() == 1:
			_act = []
		else:
			_now = _at(_act, _act_t)
	if swap_t >= 0.0:
		swap_t += delta
		if swap_t > AWAY + RISE * heft * 1.7:
			swap_t = -1.0
	for i in N:
		out[i] = _now[i]
	_stand(delta, cls, busy or block or not _act.is_empty() or swap_t >= 0.0)
	var g := clampf(guard, 0.0, 1.2)
	out[WX] += BRACE[0] * g
	out[WY] += BRACE[1] * g
	out[WROLL] += BRACE[2] * g
	_swap()


func _stand(delta: float, cls: String, busy: bool) -> void:
	var br: Array = BREATH.get(cls, BREATH.guardian)
	_breath += delta * float(br[2]) * TAU
	var calm := 0.35 if busy else 1.0
	out[WX] += sin(_breath * 0.5) * float(br[0]) * calm
	out[WY] += sin(_breath) * float(br[1]) * calm
	out[WROLL] += sin(_breath * 0.5 + 0.8) * float(br[3]) * calm
	out[OX] += sin(_breath * 0.5 - 0.9) * float(br[0]) * calm
	out[OY] += sin(_breath - 0.6) * float(br[1]) * calm
	if busy:
		_drop_idle()
	else:
		_still += delta
		if _idle.is_empty() and _still > _wait:
			_idle = [_zero()] + (IDLES.get(cls, IDLES.guardian) as Array)[_rng.randi() % 2]
			_idle_t = 0.0
			_idle_k = 1.0
	if _idle.is_empty():
		return
	_idle_t += delta
	if busy:
		_idle_k -= delta / IDLE_OFF
	if _idle_t >= float(_idle[-1][T]) or _idle_k <= 0.0:
		_idle = []
		_still = 0.0
		_wait = _rng.randf_range(IDLE_NEXT.x, IDLE_NEXT.y)
		return
	var v := _at(_idle, _idle_t)
	for i in range(1, N):
		out[i] += v[i] * _idle_k


## The old weapon sinks away outward; the new one comes up from there, swings a little past upright and sags into the hand.
func _swap() -> void:
	if swap_t < 0.0:
		return
	var down := 1.0
	if swap_t < AWAY:
		down = pow(swap_t / AWAY, 1.7)
	else:
		var x := (swap_t - AWAY) / (RISE * heft)
		down = exp(-4.6 * x) * cos(x * 3.6) if x < 1.7 else 0.0
	out[WX] += DROP.x * down
	out[WY] += DROP.y * down
	out[WROLL] += DROP_ROLL * down


## The keys at t: through each one at the pace of the keys round it, still at every turning point.
static func _at(ks: Array, t: float) -> Array[float]:
	var r := _zero()
	var n := ks.size()
	var i := 0
	while i < n - 2 and t > float(ks[i + 1][T]):
		i += 1
	var a: Array = ks[i]
	var b: Array = ks[mini(i + 1, n - 1)]
	var h := maxf(float(b[T]) - float(a[T]), 0.0001)
	var u := clampf((t - float(a[T])) / h, 0.0, 1.0)
	for c in range(1, N):
		var va := _v(a, c)
		var vb := _v(b, c)
		var ma := _slope(ks, i, c) * h
		var mb := _slope(ks, i + 1, c) * h
		r[c] = (2.0 * u * u * u - 3.0 * u * u + 1.0) * va + (u * u * u - 2.0 * u * u + u) * ma \
				+ (3.0 * u * u - 2.0 * u * u * u) * vb + (u * u * u - u * u) * mb
	return r


static func _v(k: Array, c: int) -> float:
	return float(k[c]) if c < k.size() else 0.0


static func _slope(ks: Array, i: int, c: int) -> float:
	if i <= 0 or i >= ks.size() - 1:
		return 0.0
	var l := (_v(ks[i], c) - _v(ks[i - 1], c)) / maxf(float(ks[i][T]) - float(ks[i - 1][T]), 0.0001)
	var r := (_v(ks[i + 1], c) - _v(ks[i], c)) / maxf(float(ks[i + 1][T]) - float(ks[i][T]), 0.0001)
	return 0.0 if l * r <= 0.0 else 2.0 * l * r / (l + r)
