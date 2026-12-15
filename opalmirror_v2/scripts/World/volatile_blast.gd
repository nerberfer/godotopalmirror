extends Node3D
## Delayed explosion left behind by a Volatile elite: a red rune flares on the
## floor, then it blows. Get out of the circle.

const RUNE := preload("res://assets/sprites/rune_circle.png")

var radius := 3.0
var damage := 20.0
var delay := 0.8
var _t := 0.0
var _rune: MeshInstance3D
var _done := false

func setup(pos: Vector3, p_radius: float, dmg: float, p_delay: float) -> void:
	global_position = pos
	radius = p_radius
	damage = dmg
	delay = p_delay

func _ready() -> void:
	_rune = FX.floor_decal(self, global_position, RUNE, 2.0, Color(1.0, 0.45, 0.15, 0.5))

func _process(delta: float) -> void:
	if _done:
		return
	_t += delta
	var k := clampf(_t / delay, 0.0, 1.0)
	_rune.scale = Vector3.ONE * lerpf(0.4, radius, k)
	_rune.rotation.y += delta * 6.0
	var mat := _rune.mesh.surface_get_material(0) as StandardMaterial3D
	mat.albedo_color.a = 0.4 + 0.5 * absf(sin(_t * 18.0))
	if _t >= delay:
		_explode()

func _explode() -> void:
	_done = true
	FX.burst(get_parent(), global_position + Vector3.UP * 0.8, Color(1.0, 0.55, 0.2), 40, 6.0, 0.24)
	FX.dust_ring(get_parent(), global_position, radius * 0.8)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.55, 0.2)
	light.light_energy = 4.0
	light.omni_range = radius * 3.0
	light.position = Vector3.UP * 1.0
	add_child(light)
	var p := get_tree().get_first_node_in_group("Player") as Player
	if p and p.alive:
		var flat := Vector3(p.global_position.x - global_position.x, 0, p.global_position.z - global_position.z)
		var feet := p.global_position.y - 1.0 - global_position.y
		# the blast fills the circle up to well over a jump's height, but not another level's floor
		if flat.length() < radius and feet > -1.2 and feet < 2.5:
			p.health_component.damage(Attack.new(damage, self, 9.0))
		if flat.length() < radius * 4.0:
			p.add_shake(0.6)
	_rune.visible = false
	var tw := create_tween()
	tw.tween_property(light, "light_energy", 0.0, 0.4)
	tw.tween_callback(queue_free)
