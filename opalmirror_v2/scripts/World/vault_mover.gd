extends Node3D
## Vault (Grappler): moves its children between two points.
##   "track" - a hook ring sliding back and forth along a track, forever.
##   "pull"  - a ledge (AnimatableBody3D child) with a ring on its side. Hook the ring
##             and the ledge glides over to you, waits, then glides home - carrying
##             you with it if you're standing on it.

var mode := "track"
var a := Vector3.ZERO            # home (pull) / one end (track)
var b := Vector3.ZERO            # other end / where it comes to when pulled
var period := 4.0                # track: seconds for a full there-and-back
var travel := 1.6                # pull: seconds each way
var wait := 3.0                  # pull: seconds it waits by you
var _t := 0.0
var _state := 0                  # pull: 0 home, 1 coming, 2 waiting, 3 going home


func _ready() -> void:
	global_position = a


func _physics_process(delta: float) -> void:
	if mode == "track":
		_t += delta
		var k := 0.5 - 0.5 * cos(TAU * _t / period)
		global_position = a.lerp(b, k)
		return
	match _state:
		1:
			_t += delta / travel
			global_position = a.lerp(b, _ease(_t))
			if _t >= 1.0:
				_state = 2
				_t = wait
		2:
			_t -= delta
			if _t <= 0.0:
				_state = 3
				_t = 0.0
		3:
			_t += delta / travel
			global_position = b.lerp(a, _ease(_t))
			if _t >= 1.0:
				_state = 0


## The player's hook caught our ring.
func hook_pull(_by: Node3D) -> void:
	if mode == "pull" and _state == 0:
		_state = 1
		_t = 0.0


static func _ease(k: float) -> float:
	k = clampf(k, 0.0, 1.0)
	return k * k * (3.0 - 2.0 * k)
