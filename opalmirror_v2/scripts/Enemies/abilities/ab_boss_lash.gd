extends EnemyAbility
class_name AbBossLash
## GULPING MOSSBACK - tongue lash (Dec 22 2026). Drayton: "the different tongue swipes need some work. the swipe should be duckable but the
## gulp tongue should just dart straight at you". So the two look nothing alike: here its jaws stay shut, one cheek swells up to the size of
## its head and the head cocks over it. Then the tongue shoots out on that side and whips across the pit at head height to the other: slide
## or duck under it as it passes. `again`: it stays out and whips back.
const HEIGHT := AbTongue.HEIGHT  # m over the floor: level with your eyes, so it reads as one to go under (at 1.6 it sloped down
                                 # below your crosshair and looked like a jump; Dec 29 2026, with the Toad Leaper's)
const REACH := 16.0
const OUT := 0.16                # s to shoot out
const SWEEP := 0.42              # s to whip across...
const BACK_AT := 1.22            # ...and s after leaving the mouth that it starts back (lash2: 2.42)
const ARC := 62.0                # degrees either side of you
const RETRACT := 0.28
const WIDTH := 0.55
const BOW := 1.3
const CUE := preload("res://audio/sfx/enemy/mossback_cheek.wav")

var again := false
var side := 1.0                  # which cheek: +1 the one on your right as it faces you
var _t := 0.0
var _dir := Vector3.FORWARD
var _ang := 0.0
var _passed := [false, false]
var _two := false
var _tongue: ToadTongue


func _init() -> void:
	dodged_by = ["slide"]
	committed = true
	windup = WIND_STD
	cooldown = 0.0
	max_range = 14.0


func _ready() -> void:
	enemy.killed.connect(func(_e: Enemy) -> void: _drop())


## Inside the open mouth, from the jaw's hinge.
static func mouth_of(e: Enemy) -> Vector3:
	var sk: Skeleton3D = e.get_meta("skel") if e.has_meta("skel") else null
	if sk == null or not is_instance_valid(sk):
		var found := e.find_children("*", "Skeleton3D", true, false)
		if found.is_empty():
			return e.center()
		sk = found[0]
		e.set_meta("skel", sk)
	var b := (sk.global_transform * sk.get_bone_global_pose(sk.find_bone("Head"))).basis.orthonormalized()
	return (sk.global_transform * sk.get_bone_global_pose(sk.find_bone("Jaw"))).origin + b * Vector3(0.0, -0.1, 0.75)


func enter():
	_t = 0.0
	_two = again
	_passed = [false, false]
	side = 1.0 if randf() < 0.5 else -1.0
	enemy.stop()
	enemy.play_anim(("lash2_" if _two else "lash_") + ("r" if side > 0.0 else "l"), 1.0, true)
	enemy.telegraph(windup + OUT + SWEEP * 0.5)
	play_cue(CUE, 0.0)
	_tongue = ToadTongue.new()
	_tongue.thick = 1.6
	enemy.add_child(_tongue)
	_aim()


func _aim() -> void:
	if enemy.player_alive():
		_dir = enemy.direction_to_player()
	enemy.face_lock = _dir


func process(delta: float):
	_t += delta
	var t := _t - windup
	if t < 0.0:
		_aim()
		return
	if t - delta < 0.0:
		Sfx.play_at("mossback_lash", mouth_of(enemy), 2.0)
	if _two and t >= BACK_AT and t - delta < BACK_AT:
		Sfx.play_at("mossback_lash", mouth_of(enemy), 2.0, 1.12)
	var end := (BACK_AT if _two else OUT) + SWEEP
	var arc := deg_to_rad(ARC)
	var prev := _ang
	var bow := 0.0
	var n := 1 if _two and t >= BACK_AT else 0
	var start := BACK_AT if n == 1 else OUT
	var from := side * (1.0 if n == 0 else -1.0)
	var k := clampf((t - start) / SWEEP, 0.0, 1.0)
	_ang = from * arc * (1.0 - 2.0 * smoothstep(0.0, 1.0, k))
	if n == 0 and _two and k >= 1.0 and enemy.player_alive():
		# out on the far side it turns to where you are now
		_dir = _dir.slerp(enemy.direction_to_player(), 1.0 - exp(-delta * 6.0)).normalized()
		enemy.face_lock = _dir
	bow = sin(PI * k) * from
	enemy.strike_in = 99.0
	if not _passed[n] and k < 0.6:
		enemy.strike_in = maxf(start + SWEEP * 0.5 - t, 0.0)
	elif _two and n == 0:
		enemy.strike_in = BACK_AT + SWEEP * 0.5 - t
	var out := clampf(t / OUT, 0.0, 1.0)
	var slack := 0.0
	if t > end:
		out = clampf(1.0 - (t - end) / RETRACT, 0.0, 1.0)
		slack = 1.0 - out
	elif _two and n == 0 and k >= 1.0:
		slack = 0.35
	var root := mouth_of(enemy)
	var tip := _tip()
	_tongue.stretch(root, root.lerp(tip, out), slack, -bow * BOW, NAN, true)
	if k > 0.0 and t - delta <= start + SWEEP and not _passed[n]:
		_check(n, prev if t - delta > start else from * arc, _ang)
	if t > end + RETRACT + 0.35:
		finish()


## Where its tip is: level at HEIGHT, out to REACH or the first wall that way.
func _tip() -> Vector3:
	var from := enemy.floor_point() + Vector3.UP * HEIGHT
	var to := from + _dir.rotated(Vector3.UP, _ang) * REACH
	var hit := enemy.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1))
	return to if hit.is_empty() else hit.position


## Did it pass you between two angles? Then it hit you, or you were under it.
func _check(n: int, prev: float, now: float) -> void:
	if not enemy.player_alive():
		return
	var p := enemy.player
	var from := enemy.floor_point() + Vector3.UP * HEIGHT
	var rel := p.global_position - from
	rel.y = 0.0
	var dist := rel.length()
	if dist < 0.05 or dist > from.distance_to(_tip()) + 0.6:
		return
	var bearing := _dir.signed_angle_to(rel / dist, Vector3.UP)
	var half := atan2(WIDTH, dist)
	if bearing < minf(prev, now) - half or bearing > maxf(prev, now) + half:
		return
	var body := p.get_node("CollisionShape3D") as CollisionShape3D
	var tall := (body.shape as CapsuleShape3D).height * 0.5
	if body.global_position.y + tall < from.y - 0.05:
		_passed[n] = true
		p.melee.try_dodge(["slide"])                 # slid or ducked under it: a counter
		return
	if body.global_position.y - tall > from.y + 0.1:
		return
	_passed[n] = true
	Enemy.strike_player(p, enemy.attack_damage * damage_mult, enemy, 5.0, [])


func physics_process(_delta: float):
	enemy.stop()


func _drop() -> void:
	if is_instance_valid(_tongue):
		_tongue.queue_free()
	_tongue = null


func exit():
	super()
	_drop()
