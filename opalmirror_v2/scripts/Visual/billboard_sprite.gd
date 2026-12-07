@tool
extends MeshInstance3D
class_name BillboardSprite
## A camera-facing sprite that, unlike Sprite3D, supports a normal map (so torches
## and the player's lantern light it like a 3D object) and an emission map (eyes
## and crystals glow in the dark). Frames are laid out in a grid like Sprite3D.

@export var texture: Texture2D:
	set(v):
		texture = v
		_rebuild()
@export var normal_map: Texture2D:
	set(v):
		normal_map = v
		_rebuild()
@export var emission_map: Texture2D:
	set(v):
		emission_map = v
		_rebuild()
@export var hframes: int = 1:
	set(v):
		hframes = maxi(v, 1)
		_rebuild()
@export var vframes: int = 1:
	set(v):
		vframes = maxi(v, 1)
		_rebuild()
@export var frame: int = 0:
	set(v):
		frame = v
		_apply_frame()
@export var pixel_size: float = 0.03:
	set(v):
		pixel_size = v
		_rebuild()
@export var emission_strength: float = 2.0:
	set(v):
		emission_strength = v
		_apply_glow()
## Always rotate to face the camera around the Y axis only (true) or fully (false).
@export var fixed_y: bool = true:
	set(v):
		fixed_y = v
		_rebuild()
@export var unshaded: bool = false:
	set(v):
		unshaded = v
		_rebuild()

## Colour multiplier (tween-able), like Sprite3D.modulate.
var modulate: Color = Color.WHITE:
	set(v):
		modulate = v
		if _mat and _flash_t <= 0.0:
			_mat.albedo_color = v
## Multiplier on emission (tween-able) - crank it up to make eyes/crystals flare.
var glow: float = 1.0:
	set(v):
		glow = v
		_apply_glow()

var _mat: StandardMaterial3D
var _flash_t := 0.0


func _ready() -> void:
	_rebuild()


func _process(delta: float) -> void:
	if _flash_t > 0.0:
		_flash_t -= delta
		if _flash_t <= 0.0 and _mat:
			_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED if unshaded else BaseMaterial3D.SHADING_MODE_PER_PIXEL
			_mat.albedo_color = modulate


## Bright white hit-flash for a moment.
func flash(time: float = 0.09) -> void:
	if _mat == null:
		return
	_flash_t = time
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.albedo_color = Color(2.6, 2.4, 2.4)


func frame_count() -> int:
	return hframes * vframes


func _rebuild() -> void:
	if not is_inside_tree() and not Engine.is_editor_hint():
		return
	if texture == null:
		return
	var fw := float(texture.get_width()) / hframes
	var fh := float(texture.get_height()) / vframes
	var quad := QuadMesh.new()
	quad.size = Vector2(fw * pixel_size, fh * pixel_size)
	mesh = quad
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	_mat = StandardMaterial3D.new()
	_mat.albedo_texture = texture
	_mat.albedo_color = modulate
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	_mat.alpha_scissor_threshold = 0.5
	_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_mat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y if fixed_y else BaseMaterial3D.BILLBOARD_ENABLED
	_mat.billboard_keep_scale = true
	_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mat.roughness = 0.85
	_mat.metallic_specular = 0.25
	if unshaded:
		_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if normal_map:
		_mat.normal_enabled = true
		_mat.normal_texture = normal_map
		_mat.normal_scale = 1.0
	if emission_map:
		_mat.emission_enabled = true
		_mat.emission = Color.WHITE
		_mat.emission_texture = emission_map
		# MULTIPLY: glow = colour x map. (The default ADD makes every pixel glow white.)
		_mat.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	_mat.uv1_scale = Vector3(1.0 / hframes, 1.0 / vframes, 1.0)
	material_override = _mat
	_apply_frame()
	_apply_glow()


func _apply_frame() -> void:
	if _mat == null:
		return
	var f := clampi(frame, 0, frame_count() - 1)
	_mat.uv1_offset = Vector3(float(f % hframes) / hframes, float(f / hframes) / vframes, 0.0)


func _apply_glow() -> void:
	if _mat and emission_map:
		_mat.emission_energy_multiplier = emission_strength * glow
