// A low wall of fire, ice or blood light standing on the floor: a ring rolling out from an Encore, a death or a freeze, or
// a line of fire crawling to the next enemy (SkillMoments). UV.x metres along it, UV.y 0 at the floor to 1 at the top.
shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled, shadows_disabled;

uniform int kind = 0;               // 0 fire, 1 ice, 2 blood
uniform float reached = 1000.0;     // metres along it that it has got to
uniform float tail = 100000.0;        // ... and how long it burns behind that
uniform float alpha = 1.0;
uniform float tall = 0.5;           // metres
uniform vec3 siphon_color = vec3(1.0, 0.37, 0.77);

float h(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float n2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	vec2 p = floor(vec2(UV.x, UV.y * tall) / 0.022) * 0.022;
	float y = p.y / tall;
	float back = reached - p.x;
	if (back < 0.0 || back > tail) {
		discard;
	}
	float k = min(back / 0.25, 1.0) * (1.0 - smoothstep(tail * 0.5, tail, back));
	vec3 c;
	float a = 0.0;
	if (kind == 0) {
		float n = n2(vec2(p.x * 7.0, p.y * 5.0 - TIME * 4.5)) * 0.65 + n2(vec2(p.x * 15.0, p.y * 11.0 - TIME * 8.0)) * 0.35;
		float v = n + 0.42 * k - y * 0.80;
		if (v > 0.60) {
			c = vec3(1.2, 0.86, 0.36);
			a = 0.95;
		} else if (v > 0.44) {
			c = vec3(1.1, 0.42, 0.08);
			a = 0.85;
		} else if (v > 0.36) {
			c = vec3(0.5, 0.10, 0.03);
			a = 0.6;
		}
	} else if (kind == 1) {
		float cell = p.x * 5.5;
		float id = floor(cell);
		float spike = (0.35 + 0.65 * h(vec2(id, 2.0))) * k;
		float lean = (h(vec2(id, 5.0)) - 0.5) * 0.5 * y;
		float half_w = 0.5 * (1.0 - y / max(spike, 0.01));
		float off = abs(fract(cell) - 0.5 + lean);
		if (y < spike && off < half_w) {
			c = off > half_w - 0.09 ? vec3(0.92, 1.0, 1.1) : mix(vec3(0.34, 0.55, 0.78), vec3(0.72, 0.90, 1.05), step(fract(cell) + lean, 0.5));
			a = 0.85;
		}
	} else {
		float n = n2(vec2(p.x * 4.0 + TIME * 1.2, p.y * 6.0 - TIME * 2.0));
		float r = abs(n - 0.5);
		float up = 1.0 - y;
		if (r < 0.05 && y < 0.95 * k) {
			c = siphon_color * 1.25;
			a = 0.9;
		} else if (y < (0.35 + 0.5 * n) * k) {
			c = siphon_color * (0.35 + 0.35 * up);
			a = 0.5 * up + 0.15;
		}
	}
	a *= alpha;
	if (a < 0.02) {
		discard;
	}
	ALBEDO = c;
	ALPHA = a;
}
