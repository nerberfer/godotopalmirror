extends EnemyAbility
class_name AbShardVolley
## CRYSTAL WISP - Shard volley (Drayton, Dec 20 2026; replaces the Prism fan and the Seeker). The three pink shards on
## its rings are its ammo, and you can count them. Its rings half rise and whirl (clip `volley`), then it fires the
## shards one after another (SHOTS after the wind-up), each leaving its place on the ring, flying level at head height
## (HEAD above your feet) and leading your walk. Dash through one (a counter), or slide or crouch under them (a slide
## just before one passes counters it too). Then its cage opens to grow them back (clip `open`): REGROW s Exposed, its
## opening. Drayton, Dec 20 2026: it doesn't read as a slide attack, and that's fine: keep it as it is, a general
## dodge-the-shots attack, not the wisp's "slide" lesson.

const CUE := preload("res://audio/sfx/enemy/wisp_volley_charge.wav")
const REGROW_CUE := preload("res://audio/sfx/enemy/wisp_regrow.wav")
const BOLT := preload("res://scenes/enemies/projectiles/bolt.tscn")
const ORDER := ["Shard0", "Shard1", "Shard2"]
const SHOTS := [0.0, 0.4, 0.8]  # s after the wind-up (wisp_rig.py VOLLEY_SHOTS 1.2, 1.6, 2.0)
const SPEED := 13.0
const HEAD := 1.65              # m above your feet: over a slide or crouch (1.3 m), into a standing body
const LEAD := 0.8               # share of your walk until it arrives that it aims ahead
const REGROW := 2.4             # s the cage stays open
const SHARD_AXIS := Vector3(0.0, 1.0, 0.2)   # roughly along a rider shard (wisp_concepts: lean [-0.3 side, 1, 0.2])
const COL := Color(1.0, 0.6, 0.85)

var _t := 0.0
var _shot := 0
var _open := false


func _init() -> void:
	dodged_by = ["slide", "dash"]
	windup = WIND_QUICK
	clip_windup = WIND_STD
	min_range = 3.0
	max_range = 11.0
	cooldown = 5.5
	weight = 1.2
	damage_mult = 0.7
	return_state = "EnemyKite"


func usable(dist: float, sees: bool) -> bool:
	if not super.usable(dist, sees) or enemy.model == null:
		return false
	for nm in ORDER:                        # all three grown back and the ring home
		var n: Node3D = enemy.model.part(nm)
		if n == null or not n.is_visible_in_tree() or n.scale.x < 0.99:
			return false
	return true


func enter():
	_t = 0.0
	_shot = 0
	_open = false
	enemy.stop()
	enemy.play_attack_anim("volley", windup)
	enemy.telegraph(windup)
	play_cue(CUE, -6.0, CUE.get_length() - windup)


func process(delta: float):
	_t += delta
	if not _open:
		while _shot < SHOTS.size() and _t >= windup + SHOTS[_shot]:
			_fire(_shot)
			_shot += 1
		if _shot >= SHOTS.size() and _t >= windup + SHOTS[-1] + 0.3:
			_open_cage()
	else:
		var k := clampf((_t - _open_at()) / REGROW, 0.0, 1.0)
		_grow(k)
		if k >= 1.0:
			finish()
			enemy.flurry_over(OPENING)          # its cage stood open for REGROW: that was the long rest


func physics_process(_delta: float):
	enemy.stop()
	if not _open and _shot > 0 and _shot < SHOTS.size():
		enemy.strike_in = windup + SHOTS[_shot] - _t        # the next shard


func exit():
	if _shot > 0:
		_grow_later()                       # cut short: the shards still grow back
	super.exit()


func _open_at() -> float:
	return windup + SHOTS[-1] + 0.3


func _fire(i: int) -> void:
	if not enemy.player_alive():
		return
	var src: Node3D = enemy.model.part(ORDER[i])
	var from: Vector3 = src.global_position if src else enemy.center()
	var p := enemy.player
	var target := Vector3(p.global_position.x, p.global_position.y - 1.0 + HEAD, p.global_position.z)
	var flight := from.distance_to(target) / SPEED
	var v := Vector3(p.velocity.x, 0.0, p.velocity.z)
	target += (v * flight * LEAD).limit_length(3.0)
	var dir := (target - from).normalized()
	var b = BOLT.instantiate()
	enemy.get_parent().add_child(b)
	b.global_position = from
	b.dodged_by = dodged_by.duplicate()
	b.launch(dir * SPEED, enemy.attack_damage * damage_mult, enemy, 0.0, 0.0, 0.0, 3.0)
	(b.get_node("Sprite") as Node3D).visible = false
	if src:
		var look := src.duplicate() as Node3D
		look.scale = Vector3.ONE
		EnemyModel.detach_copy(look)
		b.add_child(look)
		var axis := SHARD_AXIS.normalized()
		look.global_transform = Transform3D(Basis(Quaternion(axis, dir)).scaled(Vector3.ONE * 1.7), b.global_position)
		src.scale = Vector3.ONE * 0.01     # gone from the ring
	Sfx.play_at("wisp_shard", from)
	enemy.lunge(-0.08)


func _open_cage() -> void:
	_open = true
	enemy.play_anim("open", 1.0, true)
	enemy.expose_weak(REGROW)
	enemy.calm()
	play_cue(REGROW_CUE, -9.0)


## The shards grow back (k 0..1), one after another.
func _grow(k: float) -> void:
	if enemy.model == null:
		return
	for i in ORDER.size():
		var n: Node3D = enemy.model.part(ORDER[i])
		if n:
			var u := clampf(k * 1.5 - 0.25 * i, 0.0, 1.0)
			n.scale = Vector3.ONE * maxf(0.01, u * u * (3.0 - 2.0 * u))


func _grow_later() -> void:
	if enemy == null or enemy.model == null:
		return
	for nm in ORDER:
		var n: Node3D = enemy.model.part(nm)
		if n and n.scale.x < 0.99:
			var tw: Tween = n.create_tween()
			tw.tween_property(n, "scale", Vector3.ONE, REGROW).set_trans(Tween.TRANS_SINE)
