extends MeshInstance3D
class_name EyeBeam
## One of the Unblinking Sentry's stares, turning with it like a lighthouse's beam (AbEyeSweep). Its height says the
## move, as everywhere in that fight (SentryEyes):
##   HIGH  a beam at head height           slide (or crouch) under it
##   MID   a curtain (DashVeil)              dash through it
##   LOW   a beam along the floor          jump it
## Walls and pillars stop it. Looks: the Sentry arc's shader and colours; only the bright core (and the curtain) hits.

const SHADER := preload("res://shaders/enemy/sentry_gaze.gdshader")
const ARC := preload("res://scripts/World/sand_arc.gd")
const Y := [1.7, 1.15, 0.32]          # by SentryEyes.Kind
const HALF_WIDTH := 0.1
const NEAR := 1.3                     # where it has come down (or up) from the eye to its own height
const REACH := 18.0
const FLAME := [0.34, 0.0, 0.2]
const WAKE := 1.0
const MEND := 1.0                     # s until the curtain is whole again behind you

signal judged(result: String)

var kind := 0
var damage := 10.0
var source: Enemy = null
var source_name := ""
var shooter: Enemy:
	get:
		return source if is_instance_valid(source) else null
var angle := 0.0                      # world yaw it points along (atan2(x, z))
var speed := 0.0                      # rad/s it turns now, signed
var live := false                     # hitting; before that it is a thin line showing where it will start
var strength := 0.0                   # how solid it is drawn
var eye_at := Vector3.ZERO
var bands: Array = ARC.BLOOD           # another caster's colours (AbPillarRing)
var veil := [Color(0.30, 0.04, 0.08), Color(1.0, 0.36, 0.26)]      # and its curtain's: body, edge
var passes: Array[RID] = []            # bodies it goes through
var _limit := REACH
var _mesh := ImmediateMesh.new()
var _mat := ShaderMaterial.new()
var _judged_t := 0.0
var _veil: ShaderMaterial = null       # MID
var _torn_t := -1.0                   # s since you dashed through it, _torn_at metres out
var _torn_at := 0.0


func _ready() -> void:
	mesh = _mesh
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mat.shader = SHADER
	_mat.set_shader_parameter("bands", ARC._bands(bands))
	_mat.set_shader_parameter("metres", REACH)
	add_to_group("EnemyShot")
	if kind == SentryEyes.Kind.MID:
		_veil = DashVeil.make(veil[0], veil[1])
		_veil.set_shader_parameter("along", DashVeil.SWEEPING)


## Its node stands on the floor under the Sentry.
func dir() -> Vector3:
	return Vector3(sin(angle), 0, cos(angle))


## Turn to `to`; crossing the player on the way is the hit, or the dodge.
func turn(to: float, delta: float) -> void:
	var was := angle
	angle = to
	speed = angle_difference(was, to) / maxf(delta, 0.0001)
	_judged_t = maxf(_judged_t - delta, 0.0)
	var at := global_position + Vector3.UP * float(Y[kind])
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at, at + dir() * REACH, 1, passes))
	_limit = at.distance_to(hit.position) if not hit.is_empty() else REACH
	if live and _judged_t <= 0.0:
		var p := get_tree().get_first_node_in_group("Player") as Player
		if p and p.alive:
			_cross(p, was)
	if _veil:
		_follow(delta)
	_draw_beam()


## The curtain cracks where it will meet you; the hole you tore closes again before it comes round.
func _follow(delta: float) -> void:
	_veil.set_shader_parameter("solid", strength)
	var p := get_tree().get_first_node_in_group("Player") as Player
	if _torn_t >= 0.0:
		_torn_t += delta
		DashVeil.tear(_veil, _torn_at, _torn_t)
		if _torn_t > MEND:
			_torn_t = -1.0
			_veil.set_shader_parameter("torn", 0.0)
	elif p:
		var soon := eta(p)
		if live and soon < DashVeil.CRACK_FROM:
			DashVeil.spare_dash(p)
		DashVeil.follow(_veil, _flat(p), soon)


func _bearing(p: Node3D) -> float:
	var d := p.global_position - global_position
	return atan2(d.x, d.z)


func _flat(p: Node3D) -> float:
	return Vector2(p.global_position.x - global_position.x, p.global_position.z - global_position.z).length()


func _cross(p: Player, was: float) -> void:
	var b := _bearing(p)
	var d0 := angle_difference(was, b)
	var d1 := angle_difference(angle, b)
	# (your side of it last frame against this one; the player's own steps move `b`, so keep last frame's side)
	if _side == 0.0 or absf(d1) > 1.0:
		_side = signf(d1) if absf(d1) <= 1.0 else 0.0
		return
	if signf(d1) == _side and signf(d0) == _side:
		return
	_side = signf(d1)
	if _flat(p) > _limit:
		return
	_judged_t = 0.4
	var body := p.get_node("CollisionShape3D") as CollisionShape3D
	var half := (body.shape as CapsuleShape3D).height * 0.5
	var feet := body.global_position.y - half
	var top := body.global_position.y + half
	var y := global_position.y + float(Y[kind])
	match kind:
		SentryEyes.Kind.HIGH:
			if top < y - HALF_WIDTH:
				judged.emit("dodge" if p.melee.try_dodge(["slide"]) else "miss")
				return
			if feet > y + HALF_WIDTH:
				return
		SentryEyes.Kind.LOW:
			if feet > y + HALF_WIDTH:
				if feet < y + 2.5:
					judged.emit("dodge" if p.melee.try_dodge(["jump"], ARC.JUMP_WINDOW) else "miss")
				return
			if top < y - HALF_WIDTH:
				return
		_:
			if feet > global_position.y + DashVeil.TALL or top < global_position.y:
				return
	if not Enemy.strike_player(p, damage, self, 5.0, ["dash"] if kind == SentryEyes.Kind.MID else []):
		_torn_t = 0.0
		_torn_at = _flat(p)
		DashVeil.broke(p)
		judged.emit("dodge")
		return
	judged.emit("block" if p.melee.just_blocked() else "hit")

var _side := 0.0


## Seconds until it reaches the player (MeleeCombo._threat_soon).
func eta(p: Node3D) -> float:
	if not live or absf(speed) < 0.2 or _flat(p) > _limit:
		return 99.0
	var gap := angle_difference(angle, _bearing(p)) * signf(speed)
	return gap / absf(speed) if gap >= 0.0 else 99.0


func _draw_beam() -> void:
	_mesh.clear_surfaces()
	if strength <= 0.01:
		return
	var y := Vector3.UP * float(Y[kind])
	var along := dir()
	var a := along * minf(NEAR, _limit) + y
	var b := along * _limit + y
	var w := HALF_WIDTH * (1.0 if live else 0.25)
	var side := along.cross(Vector3.UP).normalized()
	var back := side * (signf(speed) if absf(speed) > 0.05 else 0.0)      # behind it as it turns
	if back.dot(Vector3(cos(angle), 0, -sin(angle)) * signf(speed)) > 0.0:
		back = -back
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _mat)
	for off in [Vector3.UP * w, Vector3.DOWN * w, side * w, -side * w]:
		_mesh.surface_set_color(Color(0.0, 1, 1, strength))
		_quad(a, b, a + off, b + off, 1.0, 0.0)
		_quad(eye_at - global_position, a, eye_at - global_position + off * 0.6, a + off, 1.0, 0.0, 0.1)
	if live:
		if kind != SentryEyes.Kind.MID:           # (its curtain is below, in its own material)
			_mesh.surface_set_color(Color(0.4, 1, 1, strength))
			var up := Vector3.UP * float(FLAME[kind])
			_quad(a, b, a + up, b + up, 0.0, 1.0)
		_mesh.surface_set_color(Color(0.7, 1, 1, strength * 0.85))
		_quad(a, b, a + back * WAKE * 0.3, b + back * WAKE, 0.0, 1.0)
	_mesh.surface_end()
	if live and _veil:
		var foot := Vector3.UP * 0.03
		var n := minf(NEAR, _limit)
		_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _veil)
		DashVeil.piece(_mesh, along * n + foot, along * _limit + foot, n, _limit)
		_mesh.surface_end()


func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, near: float, far: float, share: float = 1.0) -> void:
	var w := share * a.distance_to(b) / REACH
	var m := _mesh
	m.surface_set_uv(Vector2(0, near)); m.surface_add_vertex(a)
	m.surface_set_uv(Vector2(w, near)); m.surface_add_vertex(b)
	m.surface_set_uv(Vector2(0, far)); m.surface_add_vertex(c)
	m.surface_set_uv(Vector2(0, far)); m.surface_add_vertex(c)
	m.surface_set_uv(Vector2(w, near)); m.surface_add_vertex(b)
	m.surface_set_uv(Vector2(w, far)); m.surface_add_vertex(d)
