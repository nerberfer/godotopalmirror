extends Enemy
class_name SunBall
## The Scarab Sunroller's ball of burning sand (AbSunBall). An Enemy in name only, so that everything you can hit an enemy with (a swing on
## your beat, a spell, a counter's surge) can hit it too; it never thinks, takes no damage and counts for nothing.
##   PACK  swells between its forelegs                    HELD  finished, waiting for the shove
##   BACK  on its way to you: can be struck (`struck`). It reaches the spot in front of you, STAND_OFF inside your weapon's reach, just as your
##         swing does: while a swing is under way it keeps to that swing's contact time, up to SLACK later than it was sent for.
##         Left alone it carries on into you (dash or slide out of it) and breaks on whatever is behind you.
##   OUT   on its way to the beetle, untouchable, glowing hotter each time (`arrived`)
## A shot from a gun or a hook counts as a strike like any other hit.

signal struck(by_melee: bool)
signal arrived
## Broke without coming back: `hurt` you, or missed.
signal lost(hurt: bool)

enum Mode { PACK, HELD, BACK, OUT }
const SHADER := preload("res://shaders/enemy/sun_ball.gdshader")
const RADIUS := 0.68
const SAND := Color(0.95, 0.71, 0.38)
const EMBER := Color(1.0, 0.55, 0.16)
const SLACK := 0.75               # s it will hang back for a swing already on its way
const MERCY := 0.55               # while you recover from a swing it comes on this much slower (inside SLACK)
const RISE := 1.1                 # its middle over the floor as it reaches you

var mode := Mode.PACK
var damage := 10.0
var from_boss: Enemy = null
var heat := 0.0
var _body: MeshInstance3D
var _mat := ShaderMaterial.new()
var _light: OmniLight3D
var _start := Vector3.ZERO
var _goal := Vector3.ZERO         # OUT: where it is headed (its middle)
var _u := 0.0                     # share of the flight done
var _left := 1.0                  # s of it to go
var _slack := 0.0
var _hop := 0.45                  # how high it bounces on the way (a long return is a lob)
var _v := Vector3.ZERO
var _past := false                # by the spot in front of you: flying straight on
var _past_t := 0.0
var _trail := 0.0
var _r := 0.1
var _gone := false


func _ready() -> void:
	super()
	collision_layer = 0
	flying = true
	kinematic = true
	remove_from_group("Enemy")             # (in it only while it can be struck)
	_mat.shader = SHADER
	_body = MeshInstance3D.new()
	_body.name = "Ball"
	_body.mesh = _lump()
	_body.material_override = _mat
	add_child(_body)
	Outline.apply(_body.get_parent(), ["Ball"])
	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.6, 0.22)
	_light.omni_range = 4.5
	_light.light_energy = 0.3
	add_child(_light)
	size_to(0.12)


## A ball packed by legs, not turned on a lathe: a sphere with its surface pushed in and out.
static var _mesh: ArrayMesh
static func _lump() -> ArrayMesh:
	if _mesh:
		return _mesh
	var s := SphereMesh.new()
	s.radius = 1.0
	s.height = 2.0
	s.radial_segments = 28
	s.rings = 14
	var arrays := s.surface_get_arrays(0)
	var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var n := FastNoiseLite.new()
	n.seed = 5
	n.frequency = 0.9
	for i in v.size():
		v[i] *= 1.0 + 0.16 * n.get_noise_3dv(v[i] * 1.6) + 0.05 * n.get_noise_3dv(v[i] * 5.0)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_TANGENT] = null
	var raw := ArrayMesh.new()
	raw.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var st := SurfaceTool.new()
	st.create_from(raw, 0)
	st.generate_normals()
	_mesh = st.commit()
	return _mesh


func size_to(r: float) -> void:
	_r = r
	if _body:
		_body.scale = Vector3.ONE * r
		_body.position.y = body_height * 0.5
	if _shadow:
		_shadow.scale = Vector3.ONE * r / RADIUS


func glow(h: float) -> void:
	heat = h
	_mat.set_shader_parameter("heat", h)
	_light.light_energy = 0.4 + 1.8 * h


## Its middle.
func put(at: Vector3) -> void:
	global_position = at - Vector3.UP * body_height * 0.5


## Turn it as if it rolled `d`.
func roll(d: Vector3) -> void:
	var axis := Vector3.UP.cross(d)
	if axis.length() > 0.0001:
		_body.global_basis = Basis(axis.normalized(), d.length() / maxf(_r, 0.1)) * _body.global_basis


## Sent back at you, to reach you `time` s from now.
func come(time: float) -> void:
	mode = Mode.BACK
	_start = center()
	_u = 0.0
	_left = time
	_slack = SLACK
	_hop = 0.45 + 1.7 * maxf(time - 1.2, 0.0)
	_past = false
	_past_t = 0.0
	collision_layer = 4
	add_to_group("Enemy")
	strike_in = time


## Struck: off to the beetle.
func leave(goal: Vector3, time: float) -> void:
	mode = Mode.OUT
	_start = center()
	_goal = goal
	_hop = 0.45
	_u = 0.0
	_left = time
	_quiet()


func _quiet() -> void:
	collision_layer = 0
	strike_in = 99.0
	remove_from_group("Enemy")


## How far from you its middle is when your swing should meet it.
func stand_off() -> float:
	return clampf(float(Game.stats.reach) * 0.72, 1.25, 2.3) + RADIUS * 0.5


## The next contact of the swing you are in, s from now (99: none coming).
func _swing_in() -> float:
	var m: MeleeCombo = player.melee
	if m.phase not in ["wind", "active"] or m._contact_known:
		return 99.0
	var s := (m._contact - m._clock) / maxf(m._speed, 0.001)
	return s if s > 0.0 else 99.0


func _physics_process(delta: float) -> void:
	if _gone or player == null:
		return
	if _shadow:
		_shadow.global_position = Vector3(global_position.x, _floor_y() + 0.03, global_position.z)
	match mode:
		Mode.OUT:
			_left -= delta
			_step_to(_goal, delta)
			if _left <= 0.0:
				arrived.emit()
		Mode.BACK:
			_come_step(delta)
	if mode in [Mode.OUT, Mode.BACK]:
		RuinFog.stir(center(), _v, 0.9, 8.0)
		_trail -= delta
		if _trail <= 0.0:
			_trail = 0.045
			FX.debris(get_parent(), center(), SAND, 2, 1.0, 0.08)
			if heat > 0.2:
				FX.burst(get_parent(), center() - _v.normalized() * _r, EMBER, 1 + int(heat * 3.0), 1.2, 0.09)


func _process(_delta: float) -> void:
	pass


## Along the rest of the way in the time that is left, in a low hop.
func _step_to(goal: Vector3, delta: float) -> void:
	var du := (1.0 - _u) * clampf(delta / maxf(_left + delta, delta), 0.0, 1.0)
	_u = minf(_u + du, 1.0)
	var was := center()
	var at := _start.lerp(goal, _u)
	at.y += sin(PI * _u) * _hop
	put(at)
	_v = (at - was) / delta
	roll(at - was)


func _come_step(delta: float) -> void:
	var feet := _floor_y()
	var flat := player.global_position - from_boss.global_position if is_instance_valid(from_boss) else player.global_position - _start
	flat.y = 0.0
	flat = flat.normalized()
	if not _past:
		# keep to your swing
		var want := _swing_in()
		var step := 0.0
		if want < 90.0:
			step = clampf(want - _left, -delta * 3.0, delta * 3.0)
		elif player.melee.phase in ["follow", "hold", "ret"]:
			step = delta * MERCY
		if step > 0.0:
			step = minf(step, _slack)
			_slack -= step
		_left = maxf(_left + step - delta, 0.0)
		var spot := Vector3(player.global_position.x, feet + RISE, player.global_position.z) - flat * stand_off()
		_step_to(spot, delta)
		strike_in = _left + maxf(stand_off() - RADIUS - 0.4, 0.0) / 9.0
		if _left <= 0.0:
			_past = true
			_v = flat * clampf(_v.length(), 8.0, 13.0)
	else:
		_past_t += delta
		put(center() + _v * delta)
		roll(_v * delta)
	var off := player.global_position - center()
	off.y = 0.0
	if player.alive and off.length() < RADIUS + 0.4 and mode == Mode.BACK:
		if Enemy.strike_player(player, damage, self, 7.0, ["dash", "slide"]):
			shatter()
			lost.emit(true)
			return
		_pass_by()
	elif _past and off.dot(_v.normalized()) < -0.3 and mode == Mode.BACK and collision_layer != 0:
		player.melee.try_dodge(["dash", "slide"])     # you got out of its way just in time
		_pass_by()
	if _past and (_past_t > 1.2 or _blocked()):
		shatter()
		lost.emit(false)


## By you: it can't be struck any more.
func _pass_by() -> void:
	_quiet()
	_past = true
	if _v.length() < 8.0:
		_v = _v.normalized() * 8.0


func _blocked() -> bool:
	var q := PhysicsRayQueryParameters3D.create(center(), center() + _v.normalized() * (RADIUS + 0.15), 1)
	return not get_world_3d().direct_space_state.intersect_ray(q).is_empty()


## Anything that would hurt an enemy sends it back instead.
func take_hit(attack: Attack) -> bool:
	if mode != Mode.BACK or _gone or collision_layer == 0:
		return false
	var by_melee := attack.slashed
	if by_melee:
		attack.stone = 1.0                     # a mark on the ball, and the blade sticks in it a moment
		player.melee.stone_hit(1.0)
	mode = Mode.HELD
	struck.emit(by_melee)
	return false


func shatter(k: float = 1.0) -> void:
	if _gone:
		return
	_gone = true
	_quiet()
	is_dead = true
	var at := center()
	var lvl := get_parent()
	FX.debris(lvl, at, SAND, int(30 * k), 4.5, 0.14)
	FX.debris(lvl, at, Color(0.45, 0.27, 0.12), int(12 * k), 3.0, 0.18)
	FX.burst(lvl, at, EMBER, int(22 * k), 6.0, 0.12)
	FX.puffs(lvl, at, SAND, int(10 * k), 2.6, 0.32)
	Sfx.play_at("sunball_burst", at, linear_to_db(clampf(k, 0.3, 1.5)))
	queue_free()


# an Enemy in name only: nothing holds, stuns, marks or drags it
func beat_hold(_time: float, _cost: float, _free: bool = false) -> bool:
	return false
func stagger(_time: float, _interrupt: bool = false) -> void:
	pass
func launch(_speed: float) -> void:
	pass
func yank(_by: Node3D, _time: float) -> void:
	pass
func hitstop(_time: float) -> void:
	pass
func expose(_time: float, _natural: bool = false) -> bool:
	return false
func apply_burn(_total: float, _time: float) -> void:
	pass
func apply_chill(_fraction: float, _time: float) -> void:
	pass
func apply_slow(_fraction: float, _time: float) -> void:
	pass
func apply_poison(_stacks: int, _dps: float) -> void:
	pass
func apply_charge(_time: float = 0.0) -> void:
	pass
func apply_siphon(_dps: float, _time: float = 0.0) -> void:
	pass
