// Last Stand: the heart of gold fire inside the broken breastplate. It beats, and its own fire turns slowly on it.
shader_type spatial;
render_mode unshaded, shadows_disabled;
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
	VERTEX += NORMAL * 0.007 * (n3(VERTEX * 70.0 + vec3(0.0, -TIME * 0.9, 0.0)) - 0.3);
}

void fragment() {
	float f = n3(at * 85.0 + vec3(0.0, -TIME * 0.8, TIME * 0.2)) * 0.65 + n3(at * 190.0 + vec3(0.0, -TIME * 1.6, 0.0)) * 0.35;
	float face = abs(dot(NORMAL, VIEW));
	float beat = pow(max(sin(TIME * TAU), 0.0), 6.0) + 0.6 * pow(max(sin(TIME * TAU - 0.9), 0.0), 6.0);
	float hot = clamp(face * 0.75 + (f - 0.5) * 1.5 + 0.12 + beat * 0.2, 0.0, 1.0);
	vec3 c = mix(vec3(0.50, 0.17, 0.02), vec3(1.0, 0.56, 0.12), smoothstep(0.05, 0.5, hot));
	ALBEDO = mix(c, vec3(1.0, 0.92, 0.66), smoothstep(0.55, 1.0, hot)) * (1.0 + 0.35 * beat);
}
