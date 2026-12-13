extends Node3D
## Expanding ring along the floor (Geodeback's Quake Stomp).
## Hits the player once if the ring passes under them while they're on the ground.

const THICKNESS := 0.45

var speed := 8.0
var max_radius := 9.0
var damage := 10.0
var source: Node3D = null
## Jumping over the ring is the dodge: being in the air from a jump as it passes avoids it and
## primes a counter (the jump can come a little earlier than for a strike: JUMP_WINDOW).
const JUMP_WINDOW := 0.8
var dodged_by: Array = ["jump"]
var _r := 0.3
var _hit := false
var _mesh: MeshInstance3D
var _torus: TorusMesh
var _mat: StandardMaterial3D

func setup(origin: Vector3, spd: float, rng: float, dmg: float, src: Node3D) -> void:
	global_position = origin + Vector3.UP * 0.08
	speed = spd
	max_radius = rng
	damage = dmg
	source = src

func _ready() -> void:
	_torus = TorusMesh.new()
	_torus.rings = 48
	_torus.ring_segments = 6
	_mat = StandardMaterial3D.new()
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.albedo_color = Color(0.85, 0.7, 1.0, 0.85)
	_mat.emission_enabled = true
	_mat.emission = Color(0.7, 0.45, 1.0)
	_mat.emission_energy_multiplier = 1.5
	_torus.material = _mat
	_mesh = MeshInstance3D.new()
	_mesh.mesh = _torus
	_mesh.scale = Vector3(1, 0.35, 1)
	_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mesh)
	_update_mesh()

func _physics_process(delta: float) -> void:
	_r += speed * delta
	if _r >= max_radius:
		queue_free()
		return
	_update_mesh()
	var fade := 1.0 - _r / max_radius
	_mat.albedo_color.a = 0.85 * fade
	if _hit:
		return
	var p := get_tree().get_first_node_in_group("Player") as Player
	if p == null or not p.alive:
		return
	var flat := Vector3(p.global_position.x - global_position.x, 0, p.global_position.z - global_position.z)
	var feet_height := (p.global_position.y - 1.0) - global_position.y
	if absf(flat.length() - _r) < THICKNESS + 0.35:
		if feet_height < 0.45:
			_hit = true
			Enemy.strike_player(p, damage, self, 8.0, [])   # on the ground as it passes: no dodge
		elif feet_height < 2.5:
			_hit = true                  # cleared it in the air: a counter if it was a jump just now
			p.melee.try_dodge(dodged_by, JUMP_WINDOW)

func _update_mesh() -> void:
	_torus.inner_radius = maxf(_r - THICKNESS, 0.01)
	_torus.outer_radius = _r + THICKNESS


## Recolour the ring (call after adding it to the tree).
func set_color(c: Color) -> void:
	_mat.albedo_color = Color(c.r, c.g, c.b, 0.85)
	_mat.emission = c

func time_to_contact(player: Node3D) -> float:
	var offset := player.global_position - global_position
	var dist := Vector2(offset.x, offset.z).length() - THICKNESS - 0.35
	if _hit or dist >= max_radius or dist + 2.0 * (THICKNESS + 0.35) < _r:
		return 99.0
	return maxf(0.0, dist - _r) / speed
