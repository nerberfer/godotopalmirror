extends RefCounted
## The look shared by the title screen and the in-game menus (pause, end of a run, merchant, settings): torch-gold
## lettering, amber highlight bars and the game itself, darkened and tinted, as the backdrop instead of a box.
## No class_name on purpose: the menus preload it.

const C_TEXT := Color8(237, 230, 214)
const C_DIM := Color8(158, 153, 168)
const C_INK := Color8(8, 6, 14)
const C_GOLD := Color8(240, 196, 110)
const C_BAR := Color8(200, 130, 50)
const C_MARK := Color8(255, 210, 120)
const C_NO := Color8(226, 96, 84)

## Lettering ramps, light to dark: the title's torch gold, and blood for a death.
const GOLD := [Color(1.0, 0.925, 0.706), Color(0.941, 0.769, 0.431), Color(0.839, 0.588, 0.275)]
const BLOOD := [Color(1.0, 0.62, 0.5), Color(0.86, 0.27, 0.22), Color(0.58, 0.1, 0.12)]

## A gradient across the label; dark pixels (the shadow) keep their colour.
const LETTER_SHADER := """
shader_type canvas_item;
uniform float width = 100.0;
uniform float sheen = 0.0;
uniform vec3 hi = vec3(1.0, 0.925, 0.706);
uniform vec3 mid = vec3(0.941, 0.769, 0.431);
uniform vec3 lo = vec3(0.839, 0.588, 0.275);
varying float vx;
void vertex() { vx = VERTEX.x; }
vec3 ramp(float t) {
	t = clamp(t, 0.0, 1.0) * 4.0;
	if (t < 1.0) return mix(hi, mid, t);
	if (t < 2.0) return mix(mid, lo, t - 1.0);
	if (t < 3.0) return mix(lo, mid, t - 2.0);
	return mix(mid, hi, t - 3.0);
}
void fragment() {
	vec4 t = texture(TEXTURE, UV) * COLOR;
	float lum = dot(COLOR.rgb, vec3(0.33));
	if (lum > 0.5) {
		float u = vx / max(width, 1.0);
		vec3 g = ramp(u);
		float s = sheen > 0.0 ? smoothstep(0.12, 0.0, abs(u - sheen)) * 0.25 : 0.0;
		t.rgb = g * (t.rgb / max(COLOR.rgb, vec3(0.001))) + s;
	}
	COLOR = t;
}
"""
## What's behind the menu, drained and tinted, with a shade over the side the text is on.
const BACKDROP_SHADER := """
shader_type canvas_item;
uniform sampler2D screen : hint_screen_texture, filter_nearest, repeat_disable;
uniform float amount = 1.0;                 // 0 the plain game .. 1 the menu's look
uniform float saturation = 1.0;
uniform vec3 tint = vec3(1.0);
uniform float left = 0.8;                   // how dark each edge gets, and how far in the shade reaches
uniform float left_reach = 0.6;
uniform float right = 0.0;
uniform float right_reach = 0.5;
void fragment() {
	vec3 c = textureLod(screen, SCREEN_UV, 0.0).rgb;
	vec3 o = mix(vec3(dot(c, vec3(0.3, 0.59, 0.11))), c, saturation) * tint;
	o *= 1.0 - left * (1.0 - smoothstep(0.0, left_reach, UV.x));
	o *= 1.0 - right * (1.0 - smoothstep(0.0, right_reach, 1.0 - UV.x));
	o *= 1.0 - 0.5 * smoothstep(0.55, 1.0, abs(UV.y * 2.0 - 1.0));
	COLOR = vec4(mix(c, o, amount), 1.0);
}
"""

static var _letters: Shader
static var _back: Shader


static func label(text: String, size: int, color: Color = C_TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", Game.font_px(size))
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("shadow_offset_x", 1)
	l.add_theme_constant_override("shadow_offset_y", 1)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## A big heading in gradient lettering, like the title's.
static func title(text: String, size: int, ramp: Array = GOLD) -> Label:
	var l := label(text, size)
	l.add_theme_constant_override("shadow_offset_x", 2)
	l.add_theme_constant_override("shadow_offset_y", 2)
	l.add_theme_constant_override("outline_size", 3)
	l.add_theme_color_override("font_outline_color", Color(C_INK, 0.85))
	l.material = letter_mat(l, ramp)
	return l


## The gradient material for a label, spread over its own width.
static func letter_mat(l: Label, ramp: Array = GOLD) -> ShaderMaterial:
	if _letters == null:
		_letters = Shader.new()
		_letters.code = LETTER_SHADER
	l.add_theme_color_override("font_color", Color.WHITE)
	var m := ShaderMaterial.new()
	m.shader = _letters
	set_ramp(m, ramp)
	m.set_shader_parameter("width", maxf(l.get_minimum_size().x, 20.0))
	l.resized.connect(func(): m.set_shader_parameter("width", maxf(l.size.x, 20.0)))
	return m


static func set_ramp(m: ShaderMaterial, ramp: Array) -> void:
	for i in 3:
		var c: Color = ramp[i]
		m.set_shader_parameter(["hi", "mid", "lo"][i], Vector3(c.r, c.g, c.b))


## The amber highlight behind a selected row: bright at its left edge, fading right.
static func bar(size: Vector2) -> TextureRect:
	var g := Gradient.new()
	g.set_color(0, Color(C_BAR, 0.55))
	g.set_color(1, Color(C_BAR, 0.0))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.width = 64
	gt.height = 4
	var r := TextureRect.new()
	r.texture = gt
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.size = size
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var edge := ColorRect.new()
	edge.color = C_GOLD
	edge.size = Vector2(1, size.y)
	edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.add_child(edge)
	return r


## Full screen and mouse-blocking (the controller's menu selection takes it as the top menu). `look` sets
## BACKDROP_SHADER's parameters.
static func backdrop(look: Dictionary) -> ColorRect:
	if _back == null:
		_back = Shader.new()
		_back.code = BACKDROP_SHADER
	var r := ColorRect.new()
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_STOP
	var m := ShaderMaterial.new()
	m.shader = _back
	r.material = m
	set_look(r, look)
	return r


static func set_look(r: ColorRect, look: Dictionary) -> void:
	for k: String in look:
		var v = look[k]
		(r.material as ShaderMaterial).set_shader_parameter(k, Vector3(v.r, v.g, v.b) if v is Color else v)


## An invisible button: its art is drawn by its children.
static func flat_button(min_size: Vector2) -> Button:
	var b := Button.new()
	b.custom_minimum_size = min_size
	b.size = min_size
	for s in ["normal", "hover", "pressed", "focus", "disabled"]:
		b.add_theme_stylebox_override(s, StyleBoxEmpty.new())
	return b


## A small plain-text button (the title screen's Settings and Quit, the developer run row).
static func text_button(text: String, size: int, color: Color) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", size)
	b.add_theme_color_override("font_color", color)
	b.add_theme_color_override("font_hover_color", C_MARK)
	b.add_theme_color_override("font_pressed_color", C_MARK)
	b.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	b.add_theme_constant_override("shadow_offset_x", 1)
	b.add_theme_constant_override("shadow_offset_y", 1)
	for s in ["normal", "hover", "pressed", "focus"]:
		var sb := StyleBoxEmpty.new()
		sb.content_margin_left = 2
		sb.content_margin_right = 2
		b.add_theme_stylebox_override(s, sb)
	return b


## The dark, thinly gold-edged box behind longer text.
static func box(margin: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.055, 0.04, 0.035, 0.88)
	sb.border_color = C_GOLD.darkened(0.25)
	sb.set_border_width_all(1)
	sb.set_content_margin_all(margin)
	return sb
