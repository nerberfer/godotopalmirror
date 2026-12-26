shader_type spatial;
render_mode cull_disabled;
// The mine's crystal (RuinMine): a dark clear body with light and straight broken planes inside it, violet at the root and pale at the tip.
// UV: across a face 0..1, along it in metres. UV2: its length and radius. COLOR: the shade of the face, how lit, which crystal.
uniform sampler2D noise : filter_linear, repeat_enable;
uniform vec3 deep = vec3(0.05, 0.016, 0.13);
uniform vec3 body = vec3(0.32, 0.12, 0.72);
uniform vec3 tip = vec3(0.8, 0.62, 1.0);
uniform vec3 root = vec3(0.95, 0.2, 0.6);
uniform float glow = 1.0;
varying vec3 wp; varying vec3 wn;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; wn = MODEL_NORMAL_MATRIX * NORMAL; }
void fragment() {
	float len = UV2.x, r = UV2.y;
	float px = 40.0 / clamp(r * 1.5, 0.6, 12.0);
	vec2 q = vec2(UV.x * r, UV.y); q = (floor(q * px) + 0.5) / px;
	float t = clamp(UV.y / len, 0.0, 1.0);
	vec3 look = normalize(wp - CAMERA_POSITION_WORLD);
	vec3 n = normalize(wn); if (dot(n, look) > 0.0) n = -n;
	float face = abs(dot(n, look));
	vec2 s = q / r; vec2 par = vec2(look.x + look.z, look.y * 1.5);
	// straight breaks inside it, each layer deeper: brightest at the break, fading away from it
	float slant = COLOR.b * 2.0 - 1.0; float soft = textureLod(noise, s * vec2(0.05, 0.03) + COLOR.b, 0.0).r;
	float ya = s.y * 0.16 + s.x * (0.35 + 0.5 * slant) + par.x * 0.35 + soft * 0.5; float yb = s.y * 0.11 - s.x * (0.7 - 0.4 * slant) + par.y * 0.6 + COLOR.b * 5.0 + soft * 0.4;
	float fa = fract(ya), fb = fract(yb); float ha = fract(sin(floor(ya) * 91.7 + COLOR.b * 37.0) * 437.5), hb = fract(sin(floor(yb) * 57.3 + COLOR.b * 71.0) * 437.5);
	float inner = fa * fa * fa * (0.2 + 0.9 * ha) + fb * fb * fb * fb * (0.2 + 0.7 * hb) + smoothstep(0.45, 0.8, soft) * 0.35;
	float fine = textureLod(noise, vec2(s.x * 0.5, s.y * 0.02) + COLOR.b, 0.0).g;
	vec3 c = mix(body, tip, smoothstep(0.75, 1.05, t) * 0.7);
	c = mix(deep, c, clamp(0.12 + inner * 0.7 + (1.0 - face) * 0.35, 0.0, 1.0)) * COLOR.r * mix(0.9, 1.1, step(0.5, fine));
	float e = min(UV.x, 1.0 - UV.x) * r;
	float wide = min(0.012 * (1.0 + r), r * 0.07);
	float edge = 1.0 - smoothstep(wide, wide * 2.5, e);
	c = mix(c, tip * 0.9, edge * 0.5);
	float lowlight = 1.0 - smoothstep(0.0, 0.5, t);
	ALBEDO = c * 0.55;
	EMISSION = (c * (0.14 + inner * 0.4 + edge * 0.15) + root * lowlight * lowlight * (0.12 + inner * 0.7)) * glow * COLOR.g;
	ROUGHNESS = 0.2; SPECULAR = 0.7;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
}
