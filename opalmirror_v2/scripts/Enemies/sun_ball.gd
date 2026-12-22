extends Enemy
class_name SunBall
## The Scarab Queen's ball of burning sand (AbSunBall). An Enemy in name only, so that everything you can hit an enemy with (a swing on
## your beat, a spell, a counter's surge) can hit it too; it never thinks, takes no damage and counts for nothing.
##   PACK  swells between its forelegs                    HELD  finished, waiting for the shove
##   BACK  on its way to you: can be struck (`struck`), anywhere in your weapon's reach. It comes at one speed from the shove till it is hit
##         or breaks, whatever you do. (It used to slow down and speed up to meet your swing, which crawled to 1 m/s in front of you:
##         "the ball part behaves really strangely", Drayton, Dec 22 2026. AbSunBall times the shove instead.) It follows your steps
##         until LOCK m from you, then flies straight: dash or slide out of it. It breaks on whatever is behind you.
##         The first of a fight only rolls (`settle`): it slows down, comes to rest within your weapon's reach and smoulders there for
##         FUSE s before it bursts, so that you find out by hitting it that it can be hit.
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
const LOCK := 1.7                 # m from you it stops following you
const TOUCH := RADIUS + 0.4       # its middle this near you: it hits
const ROLL_TIME := 1.5            # settle: s it rolls,
const FUSE := 3.5                 # lies there,
const BURST_NEAR := 3.4                # and hurts you this near when it bursts
const HOT := Color(1.0, 0.77, 0.32)   # its outline while you can hit it: the gold of anything Exposed (BossBar.C_EXPOSED)
const HOP := 0.45                 # how high it bounces on the way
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
var _left := 1.0                  # s of it to go (BACK: till it is where your swing should meet it)
var _speed := 5.0                 # BACK: m/s along the floor, the same all the way
var _way := 1.0                   # BACK: m it had to go when it was sent
var _dir := Vector3.FORWARD
var _v := Vector3.ZERO
var _past := false                # by the spot in front of you: flying straight on
var _past_t := 0.0
var _trail := 0.0
var _r := 0.1
var _gone := false
var _settling := -1.0             # settle: s since it was sent
var _beat := 0.0                  # till its next flare
var _flare := 0.0
var _hot_line: ShaderMaterial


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


## m from its middle to where your swing should meet it.
func way() -> float:
	return maxf(_flat_to_you().length() - stand_off(), 0.0)


func _flat_to_you() -> Vector3:
	var to := player.global_position - center()
	to.y = 0.0
	return to


## Sent at you, at `speed` m/s.
func come(speed: float) -> void:
	mode = Mode.BACK
	_start = center()
	_u = 0.0
	_speed = speed
	_way = maxf(way(), 0.5)
	_left = _way / speed
	_dir = _flat_to_you().normalized()
	_past = false
	_past_t = 0.0
	collision_layer = 4
	add_collision_exception_with(player)       # it hits you or misses you, but never pushes you along in front of it
	player.add_collision_exception_with(self)
	add_to_group("Enemy")
	strike_in = _left
	_line(true)


## Sent rolling at you, to come to rest where your swing meets it.
func settle() -> void:
	come(1.0)
	_way = way()
	_settling = 0.0
	strike_in = 99.0


## Gold outline while you can hit it, the usual black one else.
func _line(hot: bool) -> void:
	var o := _body.get_node_or_null(Outline.NODE_NAME) as MeshInstance3D
	if o == null:
		return
	if _hot_line == null:
		_hot_line = (o.material_override as ShaderMaterial).duplicate()
		_hot_line.set_shader_parameter("line_color", HOT)
		_hot_line.set_shader_parameter("width_px", 2.0)
	o.material_override = _hot_line if hot else Outline._mat(Color.BLACK)


## Struck: off to the beetle.
func leave(goal: Vector3, time: float) -> void:
	mode = Mode.OUT
	_start = center()
	_goal = goal
	_u = 0.0
	_left = time
	_quiet()


func _quiet() -> void:
	_settling = -1.0
	_line(false)
	collision_layer = 0
	strike_in = 99.0
	remove_from_group("Enemy")


## How far from you its middle is when your swing should meet it: the middle of your weapon's sweet range.
func stand_off() -> float:
	return player.melee._sweet_mid() + body_radius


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
	at.y += sin(PI * _u) * HOP
	put(at)
	_v = (at - was) / delta
	roll(at - was)


## Rolls to a stop, lies there flaring faster and faster, bursts.
func _settle_step(delta: float) -> void:
	_settling += delta
	var u := minf(_settling / ROLL_TIME, 1.0)
	var was := center()
	var at := _start + _dir * _way * (1.0 - (1.0 - u) * (1.0 - u))
	at.y = lerpf(_start.y, _floor_y() + RADIUS * 0.92, minf(u * 3.0, 1.0))
	put(at)
	_v = (at - was) / delta
	roll(at - was)
	_flare = maxf(_flare - delta * 3.0, 0.0)
	var left := ROLL_TIME + FUSE - _settling
	if u >= 1.0:
		_beat -= delta
		if _beat <= 0.0:
			_beat = clampf(left * 0.22, 0.12, 0.7)
			_flare = 1.0
			FX.burst(get_parent(), at, EMBER, 5, 2.2, 0.1)
			Sfx.play_at("sunball_hit", at, -12.0, 1.5 - 0.15 * left)
	glow(0.75 * _flare)
	_body.scale = Vector3.ONE * _r * (1.0 + 0.07 * _flare)
	strike_in = left if u >= 1.0 and _flat_to_you().length() < BURST_NEAR else 99.0
	if left > 0.0:
		return
	var hurt := player.alive and _flat_to_you().length() < BURST_NEAR and Enemy.strike_player(player, damage, self, 7.0, ["dash", "slide"])
	shatter(1.3)
	lost.emit(hurt)


func _come_step(delta: float) -> void:
	if _settling >= 0.0:
		_settle_step(delta)
		return
	var to := _flat_to_you()
	if not _past and to.length() > LOCK:
		_dir = to.normalized()
	else:
		_past = true
		_past_t += delta
	_left = maxf(to.length() - stand_off(), 0.0) / _speed if not _past else 0.0
	_u = maxf(_u, 1.0 - _left * _speed / _way)
	var was := center()
	var at := was + _dir * _speed * delta
	at.y = lerpf(_start.y, _floor_y() + RISE, _u) + sin(PI * _u) * HOP
	put(at)
	_v = _dir * _speed
	roll(at - was)
	strike_in = maxf(to.length() - TOUCH, 0.0) / _speed
	var off := player.global_position - center()
	off.y = 0.0
	# (a blade already coming down gets to meet it first, till the ball is by you)
	if player.melee.phase == "active" and not player.melee._contact_known and off.dot(_dir) > -0.6:
		return
	if player.alive and off.length() < TOUCH and mode == Mode.BACK:
		if Enemy.strike_player(player, damage, self, 7.0, ["dash", "slide"]):
			shatter()
			lost.emit(true)
			return
		_pass_by()
	elif _past and off.dot(_dir) < -0.3 and mode == Mode.BACK and collision_layer != 0:
		player.melee.try_dodge(["dash", "slide"])     # you got out of its way just in time
		_pass_by()
	if _past and (_past_t > 1.2 or _blocked()):
		shatter()
		lost.emit(false)


## By you: it can't be struck any more.
func _pass_by() -> void:
	_quiet()
	_past = true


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
	_settling = -1.0
	size_to(RADIUS)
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
