extends AudioStreamPlayer3D
class_name SandPull
## The dune bowl's sand slides down to its middle and carries you with it while you stand on it (Drayton, Dec 22 2026:
## "the whole room should be pulling you in towards the center slowly when on the ground"). In the air, or on one of
## the hanging platforms, it can't. In the middle it pours over the edge of a hole into the abyss (Drayton, Dec 23 2026). Only you: the enemies there float, are rooted, or swim in it. The sand you see
## (flowing_sand.gdshader) moves at the same speed(), so you ride it and never skate over it.

const PULL := 1.6                # m/s on the slope (you run at 6.2)
const HOLE := 2.2                # the radius of the hole in the middle: a running jump clears it
const LIP := 0.6                 # it slows to this share of the pull at the hole's edge...
const FULL := 5.0                # ...from full pull here
const BACK := 6.0                # fall in, and you're put back this far from the middle
const SOUND := "res://audio/sfx/world/sand_flow.wav"

var reach := 16.0                # out to the walls, where it's still again for EASE m (you don't slide out of a doorway)
const EASE := 1.8
var rise := 3.0                  # its rim's height over its middle
var foot := 7.3                  # the level middle's radius, and how far out the slope goes from there
var slope := 6.4


static func speed(r: float, reach_m: float) -> float:
	return PULL * lerpf(LIP, 1.0, smoothstep(HOLE, FULL, r)) * (1.0 - smoothstep(reach_m - EASE, reach_m, r))


## Is `at` on this sand? (You can't get a grip on it: LedgeClimb.) Dunes stand up to 1.7 m off the bare slope.
func holds(at: Vector3) -> bool:
	var off := at - global_position
	var r := Vector2(off.x, off.z).length()
	return r < reach and absf(off.y - clampf((r - foot) / slope, 0.0, 1.0) * rise) < 1.7


func _ready() -> void:
	add_to_group("loose_sand")
	stream = load(SOUND)
	bus = "SFX"
	volume_db = -14.0
	unit_size = 9.0
	max_distance = 26.0


func _physics_process(_delta: float) -> void:
	var p = get_tree().get_first_node_in_group("Player")   # (untyped: checks build floors without the game running)
	if p == null:
		return
	var off: Vector3 = p.global_position - global_position
	var r := Vector2(off.x, off.z).length()
	var near := r < reach and off.y > -1.0 and off.y < 12.0
	if near != playing:
		if near:
			play(randf() * stream.get_length())
		else:
			stop()
			p.drift = Vector3.ZERO
	if not near:
		return
	var tilt := rise / slope if r > foot and r < foot + slope else 0.0
	var ground := clampf((r - foot) / slope, 0.0, 1.0) * rise
	var on_sand: bool = p.is_on_floor() and off.y - p.FEET - ground < 1.0
	p.drift = -Vector3(off.x / r, tilt, off.z / r) * speed(r, reach) if on_sand and r > 0.1 else Vector3.ZERO
	if on_sand and r > 0.1 and r < BACK:                   # (not on the edge you slid off)
		p._safe_pos = global_position + Vector3(off.x / r * BACK, p.FEET, off.z / r * BACK)


func _exit_tree() -> void:
	var p = get_tree().get_first_node_in_group("Player")
	if p != null and playing:
		p.drift = Vector3.ZERO
