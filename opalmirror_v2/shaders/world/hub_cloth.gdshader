shader_type spatial;
render_mode cull_disabled;
// The hall's banners and rugs (HubDecor): old dyed cloth with a border and one sign, frayed along the bottom.
// UV 0..1, `size` in m. `sign`: 0 the opal, 1 shield, 2 hook, 3 star. `sway` m at the bottom, 0 for a rug.
uniform vec3 dye : source_color = vec3(0.45, 0.08, 0.07);
uniform vec3 thread : source_color = vec3(0.85, 0.6, 0.22);
uniform vec2 size = vec2(1.0, 2.6);
uniform int sign = 0;
uniform float sway = 0.05;
uniform float seed = 0.0;
const float PX = 32.0;

float h1(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float vn(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h1(i), h1(i + vec2(1, 0)), f.x), mix(h1(i + vec2(0, 1)), h1(i + vec2(1, 1)), f.x), f.y); }

float seg(vec2 p, vec2 a, vec2 b) { vec2 d = b - a; return length(p - a - d * clamp(dot(p - a, d) / dot(d, d), 0.0, 1.0)); }

// Below 0 inside the sign, p from its middle with y up, about 1 across.
float mark(vec2 p) {
	if (sign == 1) {
		float side = abs(p.x) - 0.36 * sqrt(clamp((p.y + 0.5) / 0.55, 0.0, 1.0));
		float body = max(side, p.y - 0.42);
		return max(body, -max(abs(p.x) - 0.04, abs(p.y) - 0.3));
	}
	if (sign == 2) {
		float shaft = seg(p, vec2(0.0, 0.5), vec2(0.0, -0.2)) - 0.055;
		float claw = abs(length(p - vec2(0.0, -0.12)) - 0.33) - 0.055;
		claw = max(claw, p.y + 0.12);
		float tips = min(seg(p, vec2(-0.33, -0.12), vec2(-0.2, 0.04)), seg(p, vec2(0.33, -0.12), vec2(0.2, 0.04))) - 0.05;
		return min(min(shaft, claw), min(tips, abs(length(p - vec2(0.0, 0.42)) - 0.1) - 0.03));
	}
	if (sign == 3) {
		vec2 q = abs(p);
		float star = min(q.x * 3.2 + q.y, q.x + q.y * 3.2) - 0.48;
		return min(star, abs(length(p) - 0.4) - 0.03);
	}
	vec2 q = abs(p);
	float gem = q.x * 1.45 + q.y - 0.5;
	return max(gem, -(abs(gem + 0.14) - 0.035));
}

void vertex() {
	float down = UV.y * UV.y;
	VERTEX.z += sway * down * (sin(TIME * 0.9 + seed * 7.0 + UV.y * 2.5) + 0.4 * sin(TIME * 2.1 + seed * 3.0 + UV.x * 2.0));
}

void fragment() {
	vec2 px = floor(UV * size * PX) + 0.5;
	vec2 m = px / PX;
	vec2 e = min(m, size - m);
	float torn = sway > 0.0 ? 0.05 + 0.32 * vn(vec2(m.x * 5.0 + seed * 9.0, 2.0)) * vn(vec2(m.x * 13.0, seed)) * 2.0 : 0.02 + 0.06 * vn(m * 7.0);
	if ((sway > 0.0 && size.y - m.y < torn) || (sway <= 0.0 && min(e.x, e.y) < torn)) discard;
	float side = sway > 0.0 ? min(e.x, m.y) : min(e.x, e.y);
	vec3 col = dye;
	if (side > 0.09 && side < 0.15) col = thread;
	float w = min(size.x * 0.72, 1.3);
	vec2 at = (m - vec2(size.x * 0.5, sway > 0.0 ? min(size.y * 0.42, 1.1) : size.y * 0.5)) / w;
	if (mark(vec2(at.x, -at.y)) < 0.0) col = thread;
	if (sway <= 0.0 && side > 0.22 && side < 0.36 && mod(px.x + px.y, 8.0) < 4.0) col = mix(dye, thread, 0.55);
	float weave = 0.88 + 0.12 * mod(px.x + px.y, 2.0);
	float old = vn(m * 3.0 + seed * 5.0);
	col *= weave * mix(0.62, 1.05, old);
	if (sway > 0.0) col *= 0.82 + 0.18 * sin(m.x / size.x * 18.85 + seed * 4.0);         // folds
	ALBEDO = col;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
