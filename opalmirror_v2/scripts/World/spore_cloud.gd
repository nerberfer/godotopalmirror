extends Node3D
## Spore Puffer's spore pod: arcs to a spot, then bursts into a lingering poison cloud
## that hurts anyone standing in it. Call setup() right after adding it to the tree.

const RADIUS := 2.3
const LIFE := 4.5
const TICK := 0.5
const COLOR := Color(0.55, 0.85, 0.35)
const PUDDLE_TEX := preload("res://assets/sprites/spore_puddle.png")
const PUDDLE_COL := Color(0.45, 1.0, 0.2, 0.85)

var _from := Vector3.ZERO
var _to := Vector3.ZERO
var _flight := 0.0
var _t := 0.0
var _dmg := 4.0
var _pod: MeshInstance3D
var _light: OmniLight3D
var _cloud := false
var _tick := 0.0
var _puff := 0.0
var source_name := "Spore Puffer's spores"
var _puddle: MeshInstance3D

## flight 0 = burst into a cloud on the spot.
func setup(from: Vector3, to: Vector3, flight: float, dmg_per_tick: float) -> void:
	_from = from
	_to = to
	_flight = flight
	_dmg = dmg_per_tick
	global_position = from
	_light = OmniLight3D.new()
	_light.light_color = COLOR
	_light.light_energy = 0.8
	_light.omni_range = 3.0
	add_child(_light)
	if flight <= 0.0:
		_burst()
		return
	_pod = MeshInstance3D.new()
	var m := SphereMesh.new()
	m.radius = 0.22
	m.height = 0.44
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.35, 0.5, 0.25)
	mat.emission_enabled = true
	mat.emission = COLOR
	mat.emission_energy_multiplier = 1.5
	m.material = mat
	_pod.mesh = m
	add_child(_pod)

func _process(delta: float) -> void:
	_t += delta
	if not _cloud:
		var k := clampf(_t / _flight, 0.0, 1.0)
		global_position = _from.lerp(_to, k) + Vector3.UP * (4.0 * k * (1.0 - k) * 3.0)
		if k >= 1.0:
			_burst()
		return
	_puff -= delta
	if _puff <= 0.0:
		_puff = 0.18
		var off := Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).normalized() * randf() * RADIUS
		FX.burst(get_parent(), global_position + off + Vector3.UP * 0.4, COLOR, 4, 0.6)
	_tick -= delta
	if _tick <= 0.0:
		_tick = TICK
		var p := get_tree().get_first_node_in_group("Player") as Player
		if p and p.alive:
			var d := p.global_position - global_position
			if Vector2(d.x, d.z).length() < RADIUS and d.y > -0.5 and d.y < 2.8:
				p.health_component.damage(Attack.new(_dmg, self, 0.0))
	var fade := clampf((LIFE - _t) / 0.8, 0.0, 1.0)
	_light.light_energy = 1.6 * fade
	if _puddle:
		var m := _puddle.mesh.surface_get_material(0) as StandardMaterial3D
		m.albedo_color.a = PUDDLE_COL.a * fade * (0.85 + 0.15 * sin(_t * 6.0))
	if _t >= LIFE:
		queue_free()

func _burst() -> void:
	_cloud = true
	_t = 0.0
	if _pod:
		_pod.queue_free()
	# settle on the floor
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 0.5, global_position + Vector3.DOWN * 6.0, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		global_position = hit.position
	FX.burst(get_parent(), global_position + Vector3.UP * 0.5, COLOR, 30, 3.0)
	# bright toxic puddle marking exactly where it hurts
	_puddle = FX.floor_decal(self, global_position, PUDDLE_TEX, RADIUS * 2.15, PUDDLE_COL)
	_light.light_energy = 1.6
	_light.omni_range = RADIUS * 2.0
