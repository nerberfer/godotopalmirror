extends EnemyAbility
class_name AbSnare
## VINE LASHER - Snare Vine. A skillshot you can read and sidestep:
##   1. AIM  - a thin aim line tracks you while it rears back.
##   2. LOCK - the line stops tracking and flares bright: step out of it now.
##   3. WHIP - a thick vine shoots along the locked line (stops at walls). If it touches
##             you, you're yanked toward the Lasher, into range of its lash.
## Dodging through it (i-frames) also avoids the pull.

@export var pull_speed: float = 14.0
@export var anim: String = "snare"
@export var lock_time: float = 0.35
@export var whip_time: float = 0.16
@export var hit_width: float = 0.8

@export var aim_col := Color(0.95, 0.85, 0.3)
@export var vine_col := Color(0.4, 0.55, 0.18)
@export var vine_width: float = 0.13
## Show the aim line during the wind-up. Off = the attack animation is the only tell.
@export var show_aim: bool = true
## Where the vine comes from, in metres above the feet (< 0 = body centre).
@export var origin_height: float = -1.0
## ...and how far in front of the body (toward the target).
@export var origin_forward: float = 0.0
## Aim ahead of a moving target by this many seconds of its velocity (0 = aim at it).
@export var lead: float = 0.0

enum Phase { AIM, LOCK, WHIP, RETRACT }


func _init() -> void:
	dodged_by = ["dash", "slide"]

func _ready() -> void:
	var e := enemy
	if e:
		e.killed.connect(func(_x): _clear_beams())

func _clear_beams() -> void:
	for b in [_aim, _vine]:
		if is_instance_valid(b):
			b.queue_free()
	_aim = null
	_vine = null
var _phase := Phase.AIM
var _t := 0.0
var _dir := Vector3.FORWARD
var _len := 0.0
var _hit := false
var _aim: MeshInstance3D
var _vine: MeshInstance3D

func enter():
	_phase = Phase.AIM
	_t = maxf(windup - lock_time, 0.1)
	_hit = false
	enemy.stop()
	enemy.play_attack_anim(anim, windup)
	enemy.telegraph(windup)
	_aim = _beam(0.035, aim_col, true)
	_aim.visible = show_aim
	_vine = _beam(vine_width, vine_col, false)
	_vine.visible = false
	_track()

func process(delta: float):
	_t -= delta
	match _phase:
		Phase.AIM:
			_track()
			if not is_instance_valid(_aim):
				return
			var m := _aim.material_override as StandardMaterial3D
			m.albedo_color.a = 0.25 + 0.2 * sin(Time.get_ticks_msec() * 0.02)
			if _t <= 0.0:
				_phase = Phase.LOCK
				_t = lock_time
		Phase.LOCK:
			if not is_instance_valid(_aim):
				return
			var m := _aim.material_override as StandardMaterial3D
			m.albedo_color.a = 0.6 + 0.4 * sin(Time.get_ticks_msec() * 0.06)
			_place(_aim, 0.06 + 0.04 * (1.0 - _t / lock_time), _len)
			if _t <= 0.0:
				_phase = Phase.WHIP
				_t = whip_time
				if is_instance_valid(_aim):
					_aim.visible = false
				if is_instance_valid(_vine):
					_vine.visible = true
				enemy.lunge(0.2)
		Phase.WHIP:
			var k := clampf(1.0 - _t / whip_time, 0.0, 1.0)
			_place(_vine, vine_width, _len * k)
			if not _hit:
				_check_hit(_len * k)
			if _t <= 0.0:
				if not _hit and enemy.player_alive():
					# dodged off the line in time: a counter
					var rel := enemy.player.global_position - _origin()
					var along := clampf(rel.dot(_dir), 0.0, _len)
					evade((rel - _dir * along).length(), hit_width)
				_phase = Phase.RETRACT
				_t = 0.3
		Phase.RETRACT:
			_place(_vine, vine_width, _len * clampf(_t / 0.3, 0.0, 1.0))
			if _t <= 0.0:
				finish()

func physics_process(_delta: float):
	enemy.stop()

func exit():
	super()
	_clear_beams()

## Aim at the player; the line runs to max range or the first wall.
func _track() -> void:
	if not enemy.player_alive():
		return
	var p: Player = enemy.player
	var to := p.global_position + Vector3(p.velocity.x, 0.0, p.velocity.z) * lead
	_dir = (to - _origin()).normalized()
	var from := _origin()
	var end := from + _dir * max_range
	var q := PhysicsRayQueryParameters3D.create(from, end, 1)
	var hit := enemy.get_world_3d().direct_space_state.intersect_ray(q)
	_len = from.distance_to(hit.position) if not hit.is_empty() else max_range
	_place(_aim, 0.035, _len)

func _check_hit(reach: float) -> void:
	if not enemy.player_alive():
		return
	var p: Player = enemy.player
	var from := _origin()
	var rel := p.global_position - from
	var along := clampf(rel.dot(_dir), 0.0, reach)
	if (rel - _dir * along).length() > hit_width or along <= 0.0:
		return
	if rel.dot(_dir) > reach + 0.5:
		return
	_hit = true
	if p.health_component.is_invulnerable():
		return
	enemy.hit_player(damage_mult, 0.0)
	var pull := enemy.global_position - p.global_position
	pull.y = 0.0
	p.velocity = pull.normalized() * pull_speed + Vector3.UP * 3.5
	p.add_shake(0.35)
	FX.burst(enemy.get_parent(), p.global_position, vine_col, 12, 2.5)

func _beam(radius: float, col: Color, glow: bool) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.0
	cyl.bottom_radius = 1.0
	cyl.height = 1.0
	cyl.radial_segments = 6
	cyl.rings = 1
	mi.mesh = cyl
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	if glow:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color.a = 0.3
		m.no_depth_test = false
	else:
		m.emission_enabled = true
		m.emission = col * 0.4
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	enemy.add_child(mi)       # freed with the enemy, so a beam can never be left behind
	_place(mi, radius, 0.01)
	return mi

## Stretch a unit cylinder from the Lasher's centre along _dir.
func _place(mi: MeshInstance3D, radius: float, length: float) -> void:
	if not is_instance_valid(mi):
		return
	length = maxf(length, 0.01)
	var y := _dir
	var x := y.cross(Vector3.UP)
	if x.length() < 0.01:
		x = Vector3.RIGHT
	x = x.normalized()
	var z := x.cross(y).normalized()
	mi.global_transform = Transform3D(Basis(x * radius, y * length, z * radius), _origin() + _dir * length * 0.5)

func _origin() -> Vector3:
	if origin_height < 0.0:
		return enemy.center()
	var flat := Vector3(_dir.x, 0.0, _dir.z)
	if enemy.player_alive():
		flat = enemy.player.global_position - enemy.global_position
		flat.y = 0.0
	return enemy.global_position + Vector3.UP * origin_height + flat.normalized() * origin_forward
