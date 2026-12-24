shader_type spatial;
render_mode cull_disabled;
// Sand pouring over the edge of the dune bowl's hole (RuinSandstone._sand_fall). UV = metres round the edge, metres
// fallen. It starts at the speed the floor slides (flowing_sand) and speeds up as it falls, so it draws out into
// streaks, thins, and is gone `deep` m down. COLOR.r: 1 on the outer, thinner sheet.
uniform sampler2D ground : source_color, filter_nearest_mipmap, repeat_enable;
uniform float repeat_m = 4.0;
uniform float shade = 0.95;
uniform float speed = 1.0;
uniform float deep = 16.0;
const float G = 7.0;              // m/s2 (a little lighter than a stone)
const float PX = 32.0;            // pixels a metre

float h1(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float vn(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h1(i), h1(i + vec2(1, 0)), f.x), mix(h1(i + vec2(0, 1)), h1(i + vec2(1, 1)), f.x), f.y); }

void fragment() {
	vec2 q = floor(UV * PX) / PX;
	float y = max(q.y, 0.0);
	float left = mod(TIME, 600.0) - (sqrt(speed * speed + 2.0 * G * y) - speed) / G;      // when this sand left the edge (s)
	float x = q.x + COLOR.r * 5.3;
	float grain = vn(vec2(x * 11.0, left * 9.0)) * 0.6 + vn(vec2(x * 3.1, left * 2.3 + 7.0)) * 0.4;
	float t = clamp(y / deep, 0.0, 1.0);
	float gone = mix(0.0, 0.42, COLOR.r) + smoothstep(0.0, 1.0, t) * 0.9 + smoothstep(0.0, 0.12, t) * 0.18;
	if (grain < gone) {
		discard;
	}
	vec3 col = texture(ground, vec2(x, left * 1.2) / repeat_m).rgb;
	ALBEDO = col * shade * (0.65 + 0.45 * grain) * (1.0 - 0.8 * smoothstep(0.03, 0.75, t));
	ROUGHNESS = 0.95;
}
