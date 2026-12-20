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
var _fumes: CPUParticles3D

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
	if _fumes and _t >= LIFE - 1.6:
		_fumes.emitting = false
	if _t >= LIFE:
		queue_free()

## Green fumes rising off the puddle to the cloud's hurt height (2.8 m), so it reads
## as dangerous above the floor too, not only on it.
func _add_fumes() -> void:
	_fumes = CPUParticles3D.new()
	# soft round wisp drawn in code (no texture asset): a radial falloff, not a square
	var soft := Gradient.new()
	soft.set_color(0, Color(1, 1, 1, 1))
	soft.add_point(0.45, Color(1, 1, 1, 0.55))
	soft.set_color(soft.get_point_count() - 1, Color(1, 1, 1, 0))
	var tex := GradientTexture2D.new()
	tex.gradient = soft
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 64
	tex.height = 64
	var quad := QuadMesh.new()
	quad.size = Vector2(1.1, 1.1)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.albedo_texture = tex
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	quad.material = mat
	_fumes.mesh = quad
	_fumes.amount = 36
	_fumes.lifetime = 2.2
	_fumes.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	_fumes.emission_ring_axis = Vector3.UP
	_fumes.emission_ring_radius = RADIUS * 0.85
	_fumes.emission_ring_inner_radius = 0.0
	_fumes.emission_ring_height = 0.1
	_fumes.direction = Vector3.UP
	_fumes.spread = 8.0
	_fumes.initial_velocity_min = 0.9
	_fumes.initial_velocity_max = 1.4
	_fumes.gravity = Vector3(0, 0.2, 0)
	_fumes.damping_min = 0.2
	_fumes.damping_max = 0.4
	# slow curl round the middle so the column swirls instead of shooting straight up
	_fumes.tangential_accel_min = 0.3
	_fumes.tangential_accel_max = 0.8
	_fumes.angle_min = 0.0
	_fumes.angle_max = 360.0
	_fumes.scale_amount_min = 0.7
	_fumes.scale_amount_max = 1.3
	var grow := Curve.new()
	grow.add_point(Vector2(0, 0.4))
	grow.add_point(Vector2(0.5, 1.0))
	grow.add_point(Vector2(1, 1.6))
	_fumes.scale_amount_curve = grow
	var grad := Gradient.new()
	grad.set_color(0, Color(0.45, 1.0, 0.25, 0.0))
	grad.add_point(0.15, Color(0.45, 1.0, 0.25, 0.32))
	grad.add_point(0.6, Color(0.35, 0.8, 0.2, 0.18))
	grad.set_color(grad.get_point_count() - 1, Color(0.25, 0.55, 0.15, 0.0))
	_fumes.color_ramp = grad
	_fumes.hue_variation_min = -0.03
	_fumes.hue_variation_max = 0.04
	add_child(_fumes)
	_fumes.position = Vector3.UP * 0.1
	_fumes.emitting = true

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
	_add_fumes()
	_light.light_energy = 1.6
	_light.omni_range = RADIUS * 2.0
