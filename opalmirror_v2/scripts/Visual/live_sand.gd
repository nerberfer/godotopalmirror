extends RefCounted
class_name LiveSand
## Loose sand that something is moving through: the heap round the Dune Burrower's neck and the craters it throws
## up (EnemyModel.live_sand). Drayton, Dec 21 2026: "how sand moves under it" needed cleaning up; the heap was a
## still, painted lump that slid over the floor with it. This keeps the grain fixed in the world, runs slow slides
## of sand outward as the body works in it, banks it up in front while the body travels, and lets the edge break
## up into grains on the floor. It uses SandHeap's look.

const SHADER := """
shader_type spatial;
render_mode cull_back;
uniform vec3 dust : source_color = vec3(0.78, 0.67, 0.5);
uniform float slide = 0.0;        // phase of the slides running outward
uniform float work = 0.0;         // 0..1: how hard the body is moving in it
uniform vec2 push = vec2(0.0);    // the way it travels (world x/z), length 0..1
uniform float floor_y = 0.0;
uniform sampler2D grain : filter_nearest, repeat_enable;
varying vec3 wpos;
varying float groove;
void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec2 out_ = w.xz - MODEL_MATRIX[3].xz;
	float r = length(out_);
	vec2 dir = out_ / max(r, 0.001);
	float h = max(w.y - floor_y, 0.0);
	float slope = smoothstep(0.02, 0.16, h);
	float wobble = sin(dir.x * 3.1 + 0.7) + sin(dir.y * 4.3 + dir.x * 1.7);
	float ripple = sin(r * 13.0 - slide + wobble * 0.9);
	groove = work * slope * ripple;
	w.y += 0.028 * groove;
	// banked up ahead of it, dragged out thin behind
	float ahead = dot(dir, push);
	w.y += h * 0.55 * ahead;
	w.xz += push * h * 0.35 - dir * min(ahead, 0.0) * 0.3 * (1.0 - slope);
	wpos = w;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(w, 1.0)).xyz;
}
void fragment() {
	float g = texture(grain, wpos.xz * 3.0).r;
	float g2 = texture(grain, wpos.xz * 0.9 + vec2(0.37, 0.61)).r;
	float h = wpos.y - floor_y;
	float lit = mix(0.76, 1.02, smoothstep(0.0, 0.3, h));
	ALBEDO = dust * lit * (0.86 + 0.18 * g) * (0.94 + 0.1 * g2) * (1.0 + 0.16 * groove);
	ALPHA = smoothstep(-0.02, 0.09, h) + (g - 0.5) * 0.7;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ROUGHNESS = 1.0;
	SPECULAR = 0.2;
}
"""

static var _shader: Shader


static func material(dust: Color) -> ShaderMaterial:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER
	var mat := ShaderMaterial.new()
	mat.shader = _shader
	mat.set_shader_parameter("dust", dust)
	mat.set_shader_parameter("grain", SandHeap.grain())
	return mat
