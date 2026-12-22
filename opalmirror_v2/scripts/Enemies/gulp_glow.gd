extends Node
class_name GulpGlow
## The Gulping Mossback lighting up as it reels you in (AbGulp). Drayton, Dec 22 2026: "the toad should light up as yellow as it pulls
## you in so the player understands they should hit it". `set_k` 0..1: a coal deep in its throat to the whole body; at 1 it blazes, and
## a swing begun then lands in time. Nothing else it does glows yellow.
const SHADER := preload("res://shaders/enemy/gulp_glow.gdshader")
const YELLOW := Color(1.0, 0.8, 0.2)
const REACH := 4.6               # m from the throat to its furthest toe

var k := 0.0
var _mat := ShaderMaterial.new()
var _light := OmniLight3D.new()
var _parts: Array[GeometryInstance3D] = []
var _t := 0.0
var _flash := 0.0


func _init() -> void:
	name = "GulpGlow"
	_mat.shader = SHADER
	_light.light_color = YELLOW
	_light.light_energy = 0.0
	_light.omni_range = 7.0
	_light.top_level = true
	add_child(_light)


## Lay it over every part of the model (not over the outlines).
func cover(model: Node) -> void:
	for n in model.find_children("*", "MeshInstance3D", true, false):
		if n.name != Outline.NODE_NAME:
			_parts.append(n as GeometryInstance3D)


func set_k(to: float, throat: Vector3) -> void:
	if to > 0.0 and k <= 0.0:
		for p in _parts:
			p.material_overlay = _mat
	elif to <= 0.0 and k > 0.0:
		_off()
	if to >= 1.0 and k < 1.0:
		_flash = 1.0
	k = maxf(to, 0.0)
	_mat.set_shader_parameter("throat", throat)
	_light.global_position = throat


func _off() -> void:
	for p in _parts:
		if is_instance_valid(p):
			p.material_overlay = null
	_light.light_energy = 0.0


func _process(delta: float) -> void:
	if k <= 0.0:
		return
	_t += delta
	_flash = maxf(_flash - delta * 5.0, 0.0)
	var full := k >= 1.0
	_mat.set_shader_parameter("spread", 0.35 + (REACH - 0.35) * k)
	_mat.set_shader_parameter("strength", (1.25 + 0.25 * sin(_t * 40.0) + 0.9 * _flash) if full else 0.75 + 0.35 * k)
	_light.light_energy = (3.2 + 2.0 * _flash) if full else 0.3 + 1.9 * k
