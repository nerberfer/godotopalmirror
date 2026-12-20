extends Node3D
## One crystal spike from Geodeback's Crystal Eruption: a glowing rune telegraph on
## the floor, then a spike bursts up, launching the player if they're standing on it.

const RUNE := preload("res://assets/sprites/rune_circle.png")
const SPIKE_TEX := preload("res://assets/sprites/eruption_spike.png")
const SPIKE_N := preload("res://assets/sprites/eruption_spike_n.png")
const SPIKE_E := preload("res://assets/sprites/eruption_spike_e.png")
const RADIUS := 1.3

var delay := 0.85
var damage := 14.0
var _t := 0.0
var _rune: MeshInstance3D
var _spike: BillboardSprite
var _erupted := false
var _hit := false
## Dashing off the rune through the burst avoids it (and primes a counter) if you're still on it.
var dodged_by: Array = ["dash", "slide"]

func setup(pos: Vector3, p_delay: float, dmg: float) -> void:
	delay = p_delay
	damage = dmg
	# snap to the floor
	var q := PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 1.0, pos + Vector3.DOWN * 3.0, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	global_position = hit.position if not hit.is_empty() else pos

func _ready() -> void:
	_rune = FX.floor_decal(self, global_position, RUNE, RADIUS * 2.2, Color(0.75, 0.4, 1.0, 0.0))

func _process(delta: float) -> void:
	_t += delta
	var mat := _rune.mesh.surface_get_material(0) as StandardMaterial3D
	if not _erupted:
		# rune fades in and pulses faster as the eruption approaches
		var k := clampf(_t / delay, 0.0, 1.0)
		mat.albedo_color.a = 0.25 + 0.6 * k * (0.75 + 0.25 * sin(_t * (8.0 + 20.0 * k)))
		_rune.rotation.y += delta * (0.5 + 2.0 * k)
		if _t >= delay:
			_erupt()
	else:
		var since := _t - delay
		if _spike:
			_spike.frame = mini(int(since / 0.05), 2) if since < 0.7 else 3
		mat.albedo_color.a = maxf(0.0, 0.85 - since * 1.5)
		if since > 0.9 and _spike:
			_spike.scale.y = maxf(0.01, 1.0 - (since - 0.9) * 3.0)
		if since > 1.3:
			queue_free()

func _erupt() -> void:
	_erupted = true
	_spike = BillboardSprite.new()
	_spike.texture = SPIKE_TEX
	_spike.normal_map = SPIKE_N
	_spike.emission_map = SPIKE_E
	_spike.hframes = 4
	_spike.pixel_size = 0.035
	_spike.position = Vector3(0, 1.1, 0)   # sprite bottom sits on the floor
	add_child(_spike)
	FX.debris(self, global_position + Vector3.UP * 0.2, Color(0.8, 0.6, 1.0), 16, 4.5)
	var light := OmniLight3D.new()
	light.light_color = Color(0.75, 0.45, 1.0)
	light.light_energy = 2.5
	light.omni_range = 5.0
	light.position = Vector3(0, 1.0, 0)
	add_child(light)
	light.create_tween().tween_property(light, "light_energy", 0.4, 0.6)
	var p := get_tree().get_first_node_in_group("Player") as Player
	if p and p.alive:
		var flat := Vector3(p.global_position.x - global_position.x, 0, p.global_position.z - global_position.z)
		var feet := p.global_position.y - 1.0 - global_position.y
		if feet <= -1.2:
			pass                                 # on a level below: the spikes don't reach through the floor
		elif flat.length() < RADIUS and feet < 1.5:
			if Enemy.strike_player(p, damage, self, 3.0, dodged_by):
				p.launch(Vector3.UP * 6.5)
		elif flat.length() < RADIUS + 1.5 and feet < 1.5:
			p.melee.try_dodge(dodged_by)         # dashed off the rune in time: a counter
		if flat.length() < 14.0:
			p.add_shake(0.25)
