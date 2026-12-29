extends RefCounted
## The hands belong to a moving body: they trail a turn, are thrown back by a dash, a sprint or a stop, sink as a
## jump pushes off, float up on the way down and dip on landing. Springs, stepped once a frame by the Viewmodel,
## which adds the result to every weapon and off-hand. It lets go of the weapon hand during a swing, so the
## authored strikes and what they hit are untouched. The camera's own dip on landing and lean in a strafe
## (`cam_dip`, `cam_lean`) are for the Player, which leaves them out with Screen shake off.

static var on := true              # F1: off = the hands as they were, to compare

## Pixels of the 480x270 screen, y down; degrees.
const TURN_PX := Vector2(17, 11)   # the most a turn trails the hands (across, up and down)
const TURN_RATE := 5.0             # rad/s of turning that gets three quarters of the way there
const TURN_ROLL := 6.0
const SHOVE := Vector2(34, 26)     # px/s of spring speed for each m/s gained (sideways, forward)
const SHOVE_SIZE := 0.16           # forward also brings the fist nearer: size/s for each m/s
const SHOVE_MAX := 11.0            # m/s of change counted in one step (a blast or teleport isn't more)
const STRAFE_ROLL := 2.5           # held while moving sideways at a run
const RISE_PX := 1.7               # px for each m/s up (hands sink) or down (hands float)
const RISE_MAX := 9.0
const LAND := 26.0                 # px/s of dip for each m/s you land at
const LAND_MAX := 11.0             # m/s
const STEP := 1.0 / 240.0

const CAM_DIP := 0.25              # m/s of eye speed for each m/s you land at
const CAM_LEAN := 0.9              # degrees at a full strafe

## How heavy each head hangs in the hand: more = slower to follow and swings further.
const HEFT := {"sickle": 0.85, "hatchet": 1.0, "pick": 1.05, "spear": 1.1, "maul": 1.35}


## One hand: a spring for its place, roll and size.
class Hand:
	var pos := Vector2.ZERO
	var vel := Vector2.ZERO
	var roll := 0.0
	var roll_v := 0.0
	var size := 0.0                # added to 1
	var size_v := 0.0

	func step(dt: float, to: Vector2, to_roll: float, k: float, c: float) -> void:
		vel += ((to - pos) * k - vel * c) * dt
		pos += vel * dt
		roll_v += ((to_roll - roll) * k - roll_v * c) * dt
		roll += roll_v * dt
		size_v += (-size * k - size_v * c) * dt
		size = clampf(size + size_v * dt, -0.12, 0.12)


var weapon := Hand.new()
var off := Hand.new()
var weapon_k := 1.0                # 0 while a swing has the weapon hand
var cam_dip := 0.0                 # metres, down is negative
var cam_lean := 0.0                # degrees
var _cam_v := 0.0
var _yaw := 0.0
var _pitch := 0.0
var _rate := Vector2.ZERO          # smoothed turning, rad/s (left, up)
var _was := Vector3.ZERO           # last velocity (world)
var _fall := 0.0
var _air := false
var _fresh := true


func reset() -> void:
	_fresh = true


## `swing`: a swing has the weapon hand. `still`: hold everything at rest (climbing a ledge).
func step(delta: float, yaw: float, pitch: float, velocity: Vector3, on_floor: bool, run: float, head: String,
		swing: bool, still: bool) -> void:
	if delta <= 0.0:
		return
	var v := Basis(Vector3.UP, -yaw) * velocity
	if _fresh or not on:
		_fresh = false
		_yaw = yaw
		_pitch = pitch
		_was = velocity
		_rate = Vector2.ZERO
		_air = not on_floor
		if not on:
			weapon = Hand.new()
			off = Hand.new()
			cam_dip = 0.0
			cam_lean = 0.0
			_cam_v = 0.0
			return
	# how fast you're turning (eased over a few ms: the mouse reports in lumps)
	var rate := Vector2(angle_difference(_yaw, yaw), pitch - _pitch) / delta
	_yaw = yaw
	_pitch = pitch
	_rate = _rate.lerp(rate, 1.0 - exp(-delta * 45.0))
	var turn := Vector2(tanh(_rate.x / TURN_RATE), tanh(_rate.y / TURN_RATE))
	# what your body did since the last frame, in the world: turning on the spot isn't a shove
	var gained := v - Basis(Vector3.UP, -yaw) * _was
	_was = velocity
	var shove := Vector2(gained.x, -gained.z).limit_length(SHOVE_MAX)       # right, forward
	# off the ground: remember the fall, and dip as it ends
	var landed := 0.0
	if on_floor:
		if _air:
			landed = minf(_fall, LAND_MAX)
		_fall = 0.0
	else:
		_fall = maxf(_fall, -velocity.y)
	_air = not on_floor
	if landed < 2.0:                                                       # a step or a kerb
		landed = 0.0
	var rise := 0.0 if on_floor else clampf(velocity.y * RISE_PX, -RISE_MAX, RISE_MAX)
	var side := clampf(v.x / maxf(run, 0.1), -1.0, 1.0) if on_floor else 0.0
	if still:
		turn = Vector2.ZERO
		shove = Vector2.ZERO
		rise = 0.0
		side = 0.0
	weapon_k = move_toward(weapon_k, 0.0 if swing else 1.0, delta * (14.0 if swing else 5.0))
	var heft: float = HEFT.get(head, 1.0)
	# turning left leaves the hands to the right, looking up leaves them low; they roll with it
	var to := Vector2(turn.x * TURN_PX.x, turn.y * TURN_PX.y + rise)
	var to_roll := turn.x * TURN_ROLL + side * STRAFE_ROLL
	var left := minf(delta, 0.1)
	for h: Hand in [weapon, off]:
		var w := heft if h == weapon else 1.0
		h.vel += Vector2(-shove.x * SHOVE.x, shove.y * SHOVE.y) * w + Vector2(0.0, landed * LAND * w)
		h.size_v += shove.y * SHOVE_SIZE * w
	while left > 0.0:
		var dt := minf(left, STEP)
		left -= dt
		weapon.step(dt, to * _reach(heft), to_roll * _reach(heft), 190.0 / heft, 15.0 / sqrt(heft))
		off.step(dt, to * 0.8, to_roll * 0.8, 230.0, 18.0)                 # the off-hand is held closer: quicker, less
		_cam_v += (-cam_dip * 170.0 - _cam_v * 19.0) * dt
		cam_dip += _cam_v * dt
	_cam_v -= landed * CAM_DIP
	cam_lean = lerpf(cam_lean, -side * CAM_LEAN, 1.0 - exp(-delta * 9.0))


static func _reach(heft: float) -> float:
	return lerpf(1.0, heft, 0.5)
