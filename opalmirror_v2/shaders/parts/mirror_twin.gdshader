shader_type spatial;
render_mode unshaded, shadows_disabled;
// Mirror Twin's other blade: looking-glass. A dim room slides about in it as you turn it, and now and then a glint crosses.
varying vec3 v_pos;
varying vec3 v_world;

float hash(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float noise(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y); }

void vertex() { v_pos = VERTEX; }

void fragment() {
	vec3 r = reflect(-VIEW, NORMAL);
	vec2 q = v_pos.xy * 22.0 + r.xy * 2.2;
	float room = noise(q + vec2(TIME * 0.12, 0.0)) * 0.65 + noise(q * 2.7 - vec2(0.0, TIME * 0.2)) * 0.35;
	vec3 c = mix(vec3(0.030, 0.055, 0.085), vec3(0.20, 0.31, 0.38), smoothstep(0.25, 0.75, room));
	c = mix(c, vec3(0.62, 0.76, 0.82), smoothstep(0.62, 0.86, room + r.y * 0.22));
	float along = v_pos.x * 0.8 + v_pos.y;
	float sweep = fract(TIME * 0.22 - along * 1.1);
	c += vec3(0.55, 0.72, 0.80) * smoothstep(0.90, 0.97, sweep) * (1.0 - smoothstep(0.97, 1.0, sweep));
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	c += vec3(0.45, 0.68, 0.80) * rim * 0.9;
	// silver worn off the back of the glass
	c *= 0.72 + 0.28 * smoothstep(0.22, 0.42, noise(v_pos.xy * 150.0));
	ALBEDO = c;
}
