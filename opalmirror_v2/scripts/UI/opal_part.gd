extends TextureRect
## A named part's picture as the opal pool shows it: a dark shape edged in its rarity's colour until you have it, which fills in when
## it is won (`shown` 0..1). No class_name on purpose: its users preload it.

const PartFX := preload("res://scripts/Items/part_fx.gd")
const SHADER := """
shader_type canvas_item;
uniform vec3 rim = vec3(1.0);
uniform float shown = 0.0;
uniform float glow = 0.0;
void fragment() {
	vec4 t = texture(TEXTURE, UV);
	float least = 1.0;
	for (int i = 0; i < 8; i++) {
		float a = float(i) * 0.7854;
		vec2 at = UV + vec2(cos(a), sin(a)) * 0.028;
		least = min(least, any(notEqual(at, clamp(at, vec2(0.0), vec2(1.0)))) ? 0.0 : texture(TEXTURE, at).a);
	}
	vec3 dark = mix(rim * 0.13, rim, 0.85 * (1.0 - smoothstep(0.2, 0.9, least)));
	COLOR = vec4(mix(dark, t.rgb, shown) + rim * glow, t.a * COLOR.a);
}
"""
static var _shader: Shader

var id := ""
var shown := 0.0:
	set(v):
		shown = v
		(material as ShaderMaterial).set_shader_parameter("shown", v)
var glow := 0.0:
	set(v):
		glow = v
		(material as ShaderMaterial).set_shader_parameter("glow", v)


func _init(part: String, px: float) -> void:
	id = part
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER
	var m := ShaderMaterial.new()
	m.shader = _shader
	var c := color_of(part)
	m.set_shader_parameter("rim", Vector3(c.r, c.g, c.b))
	material = m
	texture = ItemDB.icon(PartFX.make(part, 1))
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	size = Vector2.ONE * px
	mouse_filter = Control.MOUSE_FILTER_IGNORE


static func rarity(part: String) -> int:
	return PartFX.PARTS[part][2]


static func color_of(part: String) -> Color:
	return ItemDB.RARITIES[rarity(part)].color
