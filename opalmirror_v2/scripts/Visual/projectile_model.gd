extends Node3D
class_name ProjectileModel
## Shows a projectile as a 3D model (a .glb, looping its first animation) in place of its billboard sprite.
## Put it under the projectile next to its Sprite. The model's -Z points along the flight, and it takes on the
## sprite's tint (a reflected shot turns cyan).

@export var scene: PackedScene
@export var model_scale := 1.0
## Embers shed along its way (transparent: none).
@export var trail := Color(0, 0, 0, 0)

var _shot: Node3D
var _sprite: GeometryInstance3D
var _model: Node3D
var _embers: CPUParticles3D
var _mats: Array = []          # [material, base albedo, base emission]


func _ready() -> void:
	_shot = get_parent()
	_sprite = _shot.get_node_or_null("Sprite") as GeometryInstance3D
	if _sprite:
		_sprite.layers = 0                       # no camera draws the quad
		_sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if scene == null:
		return
	_model = scene.instantiate()
	_model.scale = Vector3.ONE * model_scale
	add_child(_model)
	var ap := _model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if ap and ap.get_animation_list().size() > 0:
		var clip: String = ap.get_animation_list()[0]
		ap.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
		ap.play(clip)
	for mi in _model.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		for i in m.mesh.get_surface_count():
			var mat := m.mesh.surface_get_material(i) as StandardMaterial3D
			if mat:
				mat = mat.duplicate()
				m.set_surface_override_material(i, mat)
				_mats.append([mat, mat.albedo_color, mat.emission])
	Outline.apply(_model)
	if trail.a > 0.0:
		_embers = CPUParticles3D.new()
		FX.shape(_embers, FX.STREAK, 0.09)
		_embers.amount = 22
		_embers.lifetime = 0.45
		_embers.local_coords = false
		_embers.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		_embers.emission_sphere_radius = 0.13
		_embers.spread = 180.0
		_embers.gravity = Vector3(0, -3.0, 0)
		_embers.initial_velocity_min = 0.2
		_embers.initial_velocity_max = 0.9
		_embers.color = trail
		add_child(_embers)


func _process(_delta: float) -> void:
	var v = _shot.get("velocity")
	if v is Vector3 and (v as Vector3).length() > 0.01:
		var d := (v as Vector3).normalized()
		var up := Vector3.UP if absf(d.y) < 0.95 else Vector3.RIGHT
		global_basis = Basis.looking_at(d, up).scaled(Vector3.ONE * model_scale)
	if _sprite:
		var tint: Color = _sprite.get("modulate") if _sprite.get("modulate") != null else Color.WHITE
		for e in _mats:
			var mat: StandardMaterial3D = e[0]
			mat.albedo_color = (e[1] as Color) * tint
			mat.emission = (e[2] as Color) * tint
		if _embers:
			_embers.color = trail if tint == Color.WHITE else tint
