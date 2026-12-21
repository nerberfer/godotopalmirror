extends EnemyAbility
class_name AbBurrow
## Track for up to 1.25 s, stop, then the mound over the burrower swells to the eruption's size and the ground
## rumbles before it erupts. Only the sink is interruptible.
##
## Underground it shows as a mound of sand pushed up ahead of it, with a furrow settling behind (Drayton, Dec 20
## 2026: no particles, and not the old trail of dust rings, which read as donuts).
const TUNNEL := 1.25
const TUNNEL_SPEED := 8.0
const RUMBLE := 0.8               # long enough to read the dust swelling to the eruption's size
const EXPOSE := 2.2
const EXPOSED_HEIGHT := 1.65
const STOP_SHORT := 1.15
@export var erupt_radius := 2.0
@export var launch_vy := 9.0

enum Phase { SINK, TUNNEL, RUMBLE, EXPOSED }
var _phase := Phase.SINK
var _t := 0.0
var _layer := 0
var _mask := 0
var _height := 0.0
var _marker: MeshInstance3D
var _body: CollisionShape3D
var _standing: Shape3D
var _mound: MeshInstance3D       # the sand pushed up over it while it's under
var _mound_r := 0.8              # its radius now (m)
var _furrow: Array = []          # [MeshInstance3D, age]: the trail settling behind it
var _last_at := Vector3.INF
var _pop := -1.0                 # s into the mound bursting at the eruption (< 0: not yet)
const MOUND_LEN := 1.5           # m the travelling mound is long (its radius across is _mound_r)
const MOUND_H := 0.42
const FURROW_EVERY := 0.35       # m between furrow bumps
const FURROW_TIME := 0.9         # s for one to settle away
const POP_TIME := 0.3
static var _mesh: ArrayMesh

func _init() -> void:
	dodged_by = ["jump"]

func enter():
	_phase = Phase.SINK
	_t = windup
	_layer = enemy.collision_layer
	_mask = enemy.collision_mask
	_height = enemy.body_height
	_body = enemy.get_node("CollisionShape3D")
	_standing = _body.shape
	enemy.stop()
	enemy.play_attack_anim("burrow", windup, 2)
	enemy.telegraph(windup)
	enemy.strike_in = windup + TUNNEL + RUMBLE

func process(delta: float):
	_t -= delta
	match _phase:
		Phase.SINK:
			if _t <= 0.0:
				_phase = Phase.TUNNEL
				_t = TUNNEL
				enemy.winding = 0.0
				_go_under(true)
				enemy.play_anim("tunnel", 1.0, true)
		Phase.TUNNEL:
			enemy.strike_in = minf(_t, maxf(0.0, enemy.distance_to_player() - STOP_SHORT) / TUNNEL_SPEED) + RUMBLE
			_trail(delta, 0.8)
			if _t <= 0.0 or enemy.distance_to_player() <= STOP_SHORT + 0.05:
				_phase = Phase.RUMBLE
				_t = RUMBLE
				enemy.stop()
				enemy.play_anim("tunnel", 2.2)
				Sfx.play_at("burrow", enemy.floor_point(), 0.0, 0.6)
		Phase.RUMBLE:
			enemy.strike_in = _t
			# the tunnel's dust swells out to the eruption's size, faster and faster, while the ground shakes
			var k := clampf(1.0 - _t / RUMBLE, 0.0, 1.0)
			_trail(delta, lerpf(0.8, erupt_radius, k * k * (3.0 - 2.0 * k)), k)
			if enemy.player_alive() and enemy.distance_to_player() < erupt_radius * 3.0:
				enemy.player.add_shake(0.012 + 0.03 * k)
			if _t <= 0.0:
				_phase = Phase.EXPOSED
				_t = EXPOSE
				_erupt()
		Phase.EXPOSED:
			if _t <= 0.0:
				finish()
	_settle(delta)

## The mound over it: travelling, it's long and low along its way; rumbling (k 0..1) it swells round and
## trembles out to the eruption's size. Behind it, small bumps of churned sand settle away.
func _trail(delta: float, radius: float, k: float = 0.0) -> void:
	var at := enemy.floor_point()
	if _mound == null:
		_mound = _make_mound()
		_last_at = at
	_mound_r = lerpf(_mound_r, radius, minf(delta * 10.0, 1.0))
	var step := Vector3(at.x - _last_at.x, 0.0, at.z - _last_at.z)
	var length := lerpf(MOUND_LEN, _mound_r * 2.0, k) if k > 0.0 else MOUND_LEN
	var shake := 0.03 * k * sin(_age() * 60.0)
	_mound.global_position = at + Vector3(shake, -0.02, shake * 0.7)
	if step.length() > 0.01 and k <= 0.0:
		_mound.global_basis = Basis.looking_at(step.normalized(), Vector3.UP)
	var h := lerpf(MOUND_H, 0.45, k) * (1.0 + 0.08 * sin(_age() * 13.0))
	_mound.scale = Vector3(_mound_r, h, length * 0.5)
	if step.length() >= FURROW_EVERY:
		_last_at = at
		var bump := _make_mound()
		bump.global_position = at - step.normalized() * MOUND_LEN * 0.35 + Vector3.DOWN * 0.02
		bump.global_basis = _mound.global_basis
		bump.scale = Vector3(0.45, 0.16, 0.5)
		_furrow.append([bump, 0.0])

func _age() -> float:
	return Time.get_ticks_msec() / 1000.0

func _settle(delta: float) -> void:
	for f in _furrow:
		f[1] += delta
		var mi: MeshInstance3D = f[0]
		var u := clampf(float(f[1]) / FURROW_TIME, 0.0, 1.0)
		mi.scale.y = 0.16 * (1.0 - u) + 0.001
		mi.position.y -= delta * 0.08
	while _furrow.size() and float(_furrow[0][1]) >= FURROW_TIME:
		(_furrow.pop_front()[0] as Node).queue_free()
	if _pop >= 0.0 and is_instance_valid(_mound):
		_pop += delta
		var u := clampf(_pop / POP_TIME, 0.0, 1.0)
		_mound.scale = Vector3(_mound_r * (1.0 + 0.25 * u), 0.45 * (1.0 - u) + 0.001, _mound_r * (1.0 + 0.25 * u))
		if u >= 1.0:
			_mound.queue_free()
			_mound = null
			_pop = -1.0

func _make_mound() -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = _mound_mesh()
	var hump := enemy.model.find_child("Hump", true, false) as MeshInstance3D if enemy.model else null
	if hump and hump.mesh:
		mi.material_override = hump.get_active_material(0)   # the same sand as the heap round its neck
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	enemy.get_parent().add_child(mi)
	return mi

## A dome of sand, radius 1 and height 1, base at its origin, lumpy and paler on top.
static func _mound_mesh() -> ArrayMesh:
	if _mesh:
		return _mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 14
	var grid := []
	for j in n + 1:
		var row := []
		for i in n + 1:
			var x := lerpf(-1.0, 1.0, float(i) / n)
			var z := lerpf(-1.0, 1.0, float(j) / n)
			var r := Vector2(x, z).length()
			var dome := pow(maxf(1.0 - r * r, 0.0), 1.4)
			var lump := 0.08 * sin(x * 7.0 + 1.3) * sin(z * 6.0 - 0.4) * dome
			var h := dome + lump - 0.06
			var c := SandWave.SAND.darkened(0.4).lerp(SandWave.SAND.lightened(0.12), clampf(dome * 1.3, 0.0, 1.0))
			row.append([Vector3(x, h, z), c])
		grid.append(row)
	for j in n:
		for i in n:
			var a: Array = grid[j][i]
			var b: Array = grid[j][i + 1]
			var c2: Array = grid[j + 1][i + 1]
			var d: Array = grid[j + 1][i]
			for v in [a, b, c2, a, c2, d]:                 # clockwise from above: Godot's front face
				st.set_color(v[1])
				st.set_uv(Vector2(v[0].x, v[0].z) * 1.2)
				st.add_vertex(v[0])
	st.generate_normals()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 1.0
	mat.emission_enabled = true
	mat.emission = Color(0.22, 0.16, 0.08)
	st.set_material(mat)
	_mesh = st.commit()
	return _mesh

func physics_process(delta: float):
	if _phase != Phase.TUNNEL or not enemy.player_alive():
		enemy.stop()
		return
	# Approach at a readable speed without overshooting a nearby player.
	var gap := maxf(0.0, enemy.distance_to_player() - STOP_SHORT)
	# Take the direct line on open ground. A remote navigation waypoint can
	# otherwise pull the short tunnel sideways even with a clear approach.
	var start := enemy.floor_point() + Vector3.UP * 0.4
	var target := enemy.player.global_position + Vector3.DOWN * (Player.FEET - 0.4)
	var query := PhysicsRayQueryParameters3D.create(start, target, 1)
	var clear := enemy.get_world_3d().direct_space_state.intersect_ray(query).is_empty()
	var dir := enemy.direction_to_player() if clear else enemy.path_direction_to_player()
	enemy.move(dir, minf(TUNNEL_SPEED, gap / delta))

func _go_under(under: bool) -> void:
	if enemy._shadow:
		enemy._shadow.visible = not under
	if enemy.model:
		enemy.model.hidden = under                 # under the floor only the travelling mound shows (the model's heap read as a donut)
	enemy.unstoppable = under
	enemy.damage_taken_mult = 0.0 if under else 1.0
	enemy.collision_layer = 0 if under else _layer
	enemy.collision_mask = 1 if under else _mask

func _clear_marker() -> void:
	if is_instance_valid(_marker):
		_marker.hide()
		_marker.queue_free()
		_marker = null

func _erupt() -> void:
	_clear_marker()
	_go_under(false)
	enemy.strike_in = 99.0
	enemy.play_anim("erupt", 1.0, true)
	# Lower the mesh independently of the sprite's hit-stop shake. Match the
	# capsule and melee target to the part still above the sand.
	var cap := _standing.duplicate() as CapsuleShape3D
	cap.height = EXPOSED_HEIGHT
	_body.shape = cap
	_body.position.y = EXPOSED_HEIGHT * 0.5
	enemy.body_height = EXPOSED_HEIGHT
	(enemy.sprite.mesh as QuadMesh).center_offset.y = -1.15
	enemy.expose_weak(EXPOSE)
	enemy.calm()
	if _mound:
		_pop = 0.0                                   # the mound bursts open round it
	_coil_dirt(false)                                # the burst mound is the sand now: no dirt ring over the coil
	if not enemy.player_alive():
		return
	var p := enemy.player
	var dist := enemy.distance_to_player()
	if dist > erupt_radius:
		var start := p.melee.move_origin - enemy.global_position
		if Vector2(start.x, start.z).length() <= erupt_radius and absf(start.y - Player.FEET) < 0.8:
			p.melee.try_evade()
	elif enemy.height_gap() >= 0.8:
		p.melee.try_dodge(dodged_by)
	elif enemy.height_gap() > -1.8:
		var before := p.health_component.health
		enemy.hit_player(damage_mult, 3.0)
		if p.health_component.health < before:
			p.velocity.y = maxf(p.velocity.y, launch_vy)
			p.add_shake(0.35)

func _coil_dirt(show: bool) -> void:
	if enemy.model == null:
		return
	var d: Node3D = enemy.model.part("DirtCoil")
	if d:
		d.visible = show

func exit():
	super.exit()
	_clear_marker()
	if is_instance_valid(_mound):
		_mound.queue_free()
	_mound = null
	_pop = -1.0
	for f in _furrow:
		(f[0] as Node).queue_free()
	_furrow.clear()
	_go_under(false)
	if _phase == Phase.EXPOSED:
		_body.shape = _standing
		_body.position.y = _height * 0.5
		enemy.body_height = _height
		(enemy.sprite.mesh as QuadMesh).center_offset.y = 0.0
		enemy.close_weak()
