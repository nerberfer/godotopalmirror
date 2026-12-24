// What a skill does to the floor at its moment (SkillMoments): the ground cracking out to the skill's real reach, a ring
// rolling out, or the sweep of a slide strike. UV runs -1..1 over the skill's reach.
shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled, shadows_disabled;

uniform int kind = 0;               // 0 cracks, 1 a ring, 2 a sweep (UV.x across it, UV.y outward)
uniform float reach = 3.0;          // metres
uniform float grow = 1.0;           // 0..1 how far it has got
uniform float alpha = 1.0;
uniform vec3 dark = vec3(0.03, 0.02, 0.02);
uniform vec3 hot = vec3(0.55, 0.85, 1.0);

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
	vec3 c = dark;
	float a = 0.0;
	if (kind == 2) {
		float x = floor(UV.x * 60.0) / 60.0;
		float behind = grow * 2.6 - 1.0 - x;                   // it sweeps from one side to the other
		if (behind > 0.0 && behind < 1.3) {
			float body = smoothstep(0.0, 0.55, UV.y) * step(UV.y, 0.94 - 0.18 * behind * h(vec2(x, 3.0)));
			a = body * (1.0 - behind / 1.3) * 0.85;
			c = mix(hot * 0.55, vec3(1.0), smoothstep(0.55, 1.0, UV.y) * (1.0 - behind));
		}
	} else {
		vec2 m = floor(UV * reach / 0.03) * 0.03;
		float d = length(m);
		float ang = atan(m.y, m.x);
		if (kind == 0) {
			for (int i = 0; i < 13; i++) {
				float fi = float(i);
				float bend = fi * 0.4833 + h(vec2(fi, 1.0)) * 0.34 - 3.14159
						+ (abs(fract(d * 1.7 + fi * 0.37) - 0.5) * 0.42 + abs(fract(d * 4.1 + fi * 0.71) - 0.5) * 0.16 - 0.14) * min(1.0, 1.2 / max(d, 0.1));
				float da = abs(mod(ang - bend + 3.14159, 6.28318) - 3.14159) * d;
				float len = reach * (0.70 + 0.30 * h(vec2(fi, 7.0)));
				float w = 0.10 * (1.0 - d / len) + 0.014;
				if (d < len * grow && da < w) {
					a = 0.95;
					if (da < w * 0.42) {
						c = hot * (1.1 - d / len * 0.7) * alpha;
					}
				}
			}
			float ring = abs(d - reach * 0.97 * grow);             // where it reaches
			if (ring < 0.05 && h(floor(m * 9.0)) > 0.35 && a < 0.5) {
				a = 0.55;
				c = hot * 0.8;
			}
		} else {
			float back = reach * grow - d;
			float n = n2(m * 5.0 + vec2(0.0, TIME * 1.5));
			if (back > 0.0 && back < 0.25 + 0.75 * n) {
				float k = 1.0 - back / (0.25 + 0.75 * n);
				a = 0.10 + 0.50 * k * k;
				c = mix(dark, hot, k);
			}
		}
	}
	a *= alpha;
	if (a < 0.02) {
		discard;
	}
	ALBEDO = c;
	ALPHA = a;
}
