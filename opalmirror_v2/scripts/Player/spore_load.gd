extends Node
class_name SporeLoad
## The live spores you carry in the Sporemother's fight (Drayton, Dec 22 2026: "i like carry the spores"): each of her
## attacks you dodge cleanly leaves some stuck to your weapon, and any hit on her throws them all back into her
## (PufferBoss). More than MOST of them, or FUSE s since the last one stuck, and they burst on you.
## No text says any of it (Drayton, of the Scarab Queen's ball: "i wish we could avoid the text prompt and have the solution
## suggested through the design of the attack instead"). It is all on the weapon: the spores cling to the thing you hit her
## with; near her they strain toward its tip and glow, most of all as you swing; and
## when their time runs short they swell, throb and tick, faster and faster.
## A child of the Player; PufferBoss makes it and takes it away.

signal burst

const MOST := 14
const FUSE := 11.0                # s since the last spore stuck: long enough that a missed finisher still gets you to the next chain
const WARN := 3.5                 # of it: they throb and tick
const FLY := 0.38                 # s from the attack to your weapon
const POD := 0.024                # m, on the weapon (its own small world: Weapon3D)
const RIPE := Color(1.0, 0.42, 0.12)

var count := 0
var left := 0.0                   # s before they burst
var boss: Enemy
var damage := 20.0
var _player: Player
var _pods: Array[Node3D] = []
var _model: Node3D                # the weapon they are on: a new one when you change parts
var _loose := 0.0
var _t := 0.0
var _tick := 0.0
var _phase := 0.0
var _mat: StandardMaterial3D
static var _pod_mesh: ArrayMesh
var _pop: Array[float] = []       # s since each one stuck


func _ready() -> void:
	_player = get_parent() as Player
	_mat = StandardMaterial3D.new()
	_mat.albedo_color = SporeWeb.POD_ALBEDO
	_mat.emission_enabled = true
	_mat.emission = SporeWeb.COLOR


## About where the weapon is in the world, for spores flying to and from it.
func hand() -> Vector3:
	return _player.camera.global_transform * Vector3(0.38, -0.28, -0.75)


## A dodged attack leaves n spores, flying from where it was.
func catch_from(at: Vector3, n: int) -> void:
	for i in n:
		FlyingSpore.send(_player.get_parent(), at + Vector3(randf_range(-0.5, 0.5), randf_range(-0.3, 0.4), randf_range(-0.5, 0.5)), hand,
				FLY, 0.07 * i, _stick)


func _stick() -> void:
	if not _player.alive or boss == null or not is_instance_valid(boss) or boss.is_dead:
		return
	count += 1
	left = FUSE
	if count > MOST:
		_burst()
		return
	_pop.append(0.0)
	Sfx.play("spore_stick", 0.0, pow(2.0, float(count - 1) / 12.0))
	_player.viewmodel.kick(0.35)


## All of them off the weapon; how many there were.
func take() -> int:
	var n := count
	drop()
	return n


func drop() -> void:
	count = 0
	left = 0.0
	_pop.clear()
	_clear_pods()


func _burst() -> void:
	var n := count
	drop()
	var p := _player
	for i in 3:
		FX.puffs(p.get_parent(), hand() + Vector3(randf_range(-0.5, 0.5), randf_range(-0.2, 0.3), randf_range(-0.5, 0.5)), SporeWeb.COLOR, 8 + n, 2.6, 0.12, -1.0, 0.7)
	Sfx.play("spore_overripe")
	var hp := p.health_component.health
	Enemy.strike_player(p, damage, boss, 0.0, [])
	if p.alive and p.health_component.health < hp:
		p.ensnare()
	burst.emit()


func _exit_tree() -> void:
	_clear_pods()


func _clear_pods() -> void:
	for q in _pods:
		if is_instance_valid(q):
			q.queue_free()
	_pods.clear()


func _process(delta: float) -> void:
	_t += delta
	if count == 0:
		return
	if not _player.alive:
		drop()
		return
	left -= delta
	if left <= 0.0:
		_burst()
		return
	for i in _pop.size():
		_pop[i] += delta
	_tick_down(delta)
	_draw(delta)


## The last seconds: a tick that quickens, and every pod throbbing with it.
func _tick_down(delta: float) -> void:
	if left > WARN:
		_phase = 0.0
		_tick = 0.0
		return
	var rate := lerpf(9.0, 2.2, left / WARN)
	_phase += delta * rate
	if _phase >= _tick:
		_tick = floorf(_phase) + 1.0
		Sfx.play("spore_tick", lerpf(0.0, -7.0, left / WARN), lerpf(1.5, 0.9, left / WARN))


## How hard they strain to get off your weapon: 0 far from her, more the closer she is, all the way as you swing at her.
func _looseness() -> float:
	if not is_instance_valid(boss):
		return 0.0
	var off := boss.global_position - _player.global_position
	off.y = 0.0
	var near := 1.0 - clampf((off.length() - 2.6) / 3.0, 0.0, 1.0)
	return near * (1.0 if _player.melee.phase in ["wind", "active"] else 0.6)


func _draw(delta: float) -> void:
	var w: Weapon3D = _player.viewmodel._w3d
	if w == null or w._model == null or not is_instance_valid(w._model) or w._blade_a == null or w._blade_b == null:
		return
	if w._model != _model:
		_model = w._model
		_clear_pods()
	while _pods.size() < count:
		_pods.append(_make_pod(_pods.size()))
	_loose = lerpf(_loose, _looseness(), 1.0 - exp(-delta * 12.0))
	var ripe := 1.0 - clampf(left / WARN, 0.0, 1.0)
	var beat := 0.5 + 0.5 * cos(TAU * _phase) if left <= WARN else 0.0
	_mat.emission = SporeWeb.COLOR.lerp(RIPE, ripe * (0.45 + 0.55 * beat))
	_mat.emission_energy_multiplier = 0.5 + 0.5 * _loose + 1.6 * ripe * beat
	var inv := _model.global_transform.affine_inverse()
	var a := inv * w._blade_a.global_position
	var b := inv * w._blade_b.global_position
	var mid := (a + b) * 0.5
	for i in _pods.size():
		# round the head and the top of the haft, the first ones by the edge; a strike slings them out along the blade
		var ang := i * 2.4
		var h := 0.035 - 0.016 * i
		var home := Vector3(0.0, h, 0.0) + Vector3(cos(ang), 0.0, sin(ang)) * 0.026
		if i % 3 == 0:
			var edge := a.lerp(b, 0.2 + 0.15 * (i / 3))
			home = edge + Vector3(edge.x, 0.0, edge.z).normalized() * 0.008 + Vector3(0, 0, 0.012 if i % 2 == 0 else -0.012)
		var out := (mid - Vector3(0, -0.1, 0)).normalized()
		var strain := _loose * _loose
		var at := home + out * 0.03 * strain * (0.6 + 0.4 * sin(_t * 31.0 + i * 1.7))
		var grow := 1.0 + 0.45 * exp(-_pop[i] * 9.0) * cos(_pop[i] * 26.0) if i < _pop.size() else 1.0
		var sz := (0.82 + 0.3 * absf(sin(i * 5.1))) * grow * (1.0 + 0.3 * ripe + 0.3 * ripe * beat + 0.05 * sin(_t * 5.0 + i))
		_pods[i].position = at
		_pods[i].scale = Vector3(sz, sz * (1.0 + 0.5 * strain), sz)


func _make_pod(i: int) -> Node3D:
	if _pod_mesh == null:
		_pod_mesh = FlyingSpore.pod_mesh(POD, SporeWeb.POD_ALBEDO, 1.0)
	var pod := MeshInstance3D.new()
	pod.mesh = _pod_mesh
	pod.set_surface_override_material(0, _mat)
	pod.rotation = Vector3(i * 1.1, i * 2.3, 0.0)
	_model.add_child(pod)
	return pod
