// Wake: the light that runs off the heels and stays a while. UV.x: how far behind, UV.y: across the ribbon.
shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, shadows_disabled;

float h2(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float n2(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h2(i), h2(i + vec2(1, 0)), f.x), mix(h2(i + vec2(0, 1)), h2(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	VERTEX.y += 0.010 * UV.x * sin(UV.x * 9.0 - TIME * 3.2);
}

void fragment() {
	float across = 1.0 - abs(UV.y * 2.0 - 1.0);
	float run = UV.x * 5.0 - TIME * 1.1;                       // it streams away from the heel
	float strands = n2(vec2(run * 0.55, UV.y * 9.0)) * 0.6 + n2(vec2(run * 1.3 + 7.0, UV.y * 17.0)) * 0.4;
	float a = smoothstep(0.0, 0.35, across) * smoothstep(0.30 + 0.32 * UV.x, 0.72, strands + 0.22 * across);
	a *= smoothstep(0.0, 0.10, UV.x) * pow(1.0 - UV.x, 0.8);
	vec3 c = mix(vec3(0.10, 0.52, 0.56), vec3(0.62, 0.97, 0.90), smoothstep(0.35, 0.85, strands + 0.25 * across));
	ALBEDO = mix(c, vec3(0.55, 0.45, 0.95), smoothstep(0.35, 1.0, UV.x) * 0.65);     // opal: from green to violet as it fades
	ALPHA = clamp(a * 1.15, 0.0, 0.92);
}
