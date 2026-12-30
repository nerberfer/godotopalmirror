shader_type spatial;
render_mode unshaded, shadows_disabled;
// Loosed Edge: an edge with no blade behind it. Pale light, streaks of it always running toward the point.
varying vec3 v_pos;

float hash(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float noise(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y); }

void vertex() { v_pos = VERTEX; }

void fragment() {
	float along = dot(v_pos.xy, vec2(0.60, 0.80));
	float across = dot(v_pos.xy, vec2(0.80, -0.60));
	float run = noise(vec2(along * 26.0 - TIME * 2.4, across * 190.0));
	float thin = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	vec3 c = mix(vec3(0.10, 0.34, 0.44), vec3(0.50, 0.84, 0.92), smoothstep(0.2, 0.7, run));
	c = mix(c, vec3(0.94, 1.0, 1.0), smoothstep(0.62, 0.9, run + thin * 0.35));
	ALBEDO = c * (0.92 + 0.08 * sin(TIME * 2.1));
}
