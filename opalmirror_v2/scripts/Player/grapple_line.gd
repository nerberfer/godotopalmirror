extends Node3D
class_name GrappleLine
## The grapple's chain and hook in the world: a thin stretched box from your hand
## to the hook, plus the hook as a small billboard. Player.draw()s it each frame.

const CHAIN_COLORS := {"rope": Color(0.62, 0.5, 0.32), "iron": Color(0.42, 0.44, 0.5),
	"long": Color(0.3, 0.3, 0.36), "spring": Color(0.85, 0.68, 0.3)}

var _chain: MeshInstance3D
var _mat: StandardMaterial3D
var _hook: Sprite3D
var _hook_type := ""


func _ready() -> void:
	top_level = true
	_mat = StandardMaterial3D.new()
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.albedo_color = CHAIN_COLORS.iron
	var bm := BoxMesh.new()
	bm.size = Vector3(0.035, 0.035, 1.0)
	_chain = MeshInstance3D.new()
	_chain.mesh = bm
	_chain.material_override = _mat
	_chain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_chain)
	_hook = Sprite3D.new()
	_hook.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_hook.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_hook.pixel_size = 0.018
	_hook.shaded = false
	add_child(_hook)
	visible = false


func draw(from: Vector3, to: Vector3, hook_type: String) -> void:
	if hook_type != _hook_type:
		_hook_type = hook_type
		_hook.texture = load("res://assets/weapons/icons/hook_%s.png" % hook_type)
	var chain_type := ""
	var ch = Game.equipped.get("chain")
	if ch != null:
		chain_type = ch.type
	_mat.albedo_color = CHAIN_COLORS.get(chain_type, CHAIN_COLORS.rope)
	var d := to - from
	var len := maxf(d.length(), 0.01)
	_chain.global_position = from + d * 0.5
	if len > 0.05:
		_chain.look_at(to, Vector3.UP if absf(d.normalized().y) < 0.99 else Vector3.RIGHT)
	_chain.scale = Vector3(1, 1, len)       # after look_at (it resets the basis)
	_hook.global_position = to
