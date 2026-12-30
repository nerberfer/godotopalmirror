// Phantom: the pale fire where the legs should be, and the places the boots have just left.
// UV.x under 2: a ghost of the boot (x: back to toe, y: how high, + 10 for each one further behind); from 2: fire (y: root to tip).
shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, shadows_disabled;
varying vec3 at;

float h3(vec3 p) { p = fract(p * vec3(0.1031, 0.1030, 0.0973)); p += dot(p, p.yxz + 33.33); return fract((p.x + p.y) * p.z); }
float n3(vec3 p) {
	vec3 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h3(i), h3(i + vec3(1, 0, 0)), f.x), mix(h3(i + vec3(0, 1, 0)), h3(i + vec3(1, 1, 0)), f.x), f.y),
			mix(mix(h3(i + vec3(0, 0, 1)), h3(i + vec3(1, 0, 1)), f.x), mix(h3(i + vec3(0, 1, 1)), h3(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	at = VERTEX;
	if (UV.x >= 2.0) {
		VERTEX.x += 0.012 * UV.y * sin(TIME * 4.1 + UV.x * 23.0 - UV.y * 5.0);
		VERTEX.z += 0.010 * UV.y * sin(TIME * 3.3 + UV.x * 31.0 - UV.y * 4.0);
		VERTEX.y += 0.016 * UV.y * sin(TIME * 5.3 + UV.x * 41.0);
	}
}

void fragment() {
	float rim = 1.0 - abs(dot(NORMAL, VIEW));
	if (UV.x >= 2.0) {
		float lick = n3(at * vec3(60.0, 34.0, 60.0) - vec3(0.0, TIME * 2.4, 0.0));
		float hot = clamp((1.0 - UV.y) * 0.9 + (lick - 0.5) * 0.9 + (1.0 - rim) * 0.25, 0.0, 1.0);
		ALBEDO = mix(vec3(0.12, 0.50, 0.52), vec3(0.80, 1.0, 0.94), hot);
		ALPHA = clamp((0.95 - UV.y * 0.75) * smoothstep(0.02, 0.35, hot), 0.0, 0.9);
	} else {
		float back = floor(UV.y / 9.0);                          // 1 the nearer ghost, 2 the further
		float wisp = n3(at * 42.0 + vec3(0.0, -TIME * 0.5, TIME * 0.7));
		float a = (0.16 + 0.80 * rim * rim) / (0.35 + 0.65 * back);
		a *= smoothstep(0.18 + 0.12 * back, 0.55 + 0.10 * back, wisp + 0.35 * rim + 0.10);
		ALBEDO = mix(vec3(0.24, 0.70, 0.70), vec3(0.78, 1.0, 0.95), rim) * mix(vec3(1.0), vec3(0.78, 0.76, 1.25), back - 1.0);
		ALPHA = clamp(a, 0.0, 0.85);
	}
}
