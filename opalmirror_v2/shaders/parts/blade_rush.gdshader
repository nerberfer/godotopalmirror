// Blade Rush's five crystal blades (tools/weapon_models/parts/shafts.py): deep crystal, and a light that runs up them one after
// the other, each brighter than the last, as its dash strikes do. UV: x is the blade (a fifth each), y runs root to point.
shader_type spatial;
render_mode specular_schlick_ggx;

const float EVERY = 3.2;                // s from one run to the next
const float STEP = 0.17;                // s from blade to blade

float hash(vec2 q) {
	return fract(sin(dot(q, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 q) {
	vec2 i = floor(q);
	vec2 f = smoothstep(0.0, 1.0, fract(q));
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	float n = min(floor(UV.x * 5.0), 4.0);
	float side = abs(fract(UV.x * 5.0) - 0.5) * 2.0;                       // 0 on its ridge, 1 at its edge
	float rise = (n + 1.0) / 5.0;
	float t = mod(TIME, EVERY) - n * STEP;
	float lit = smoothstep(0.0, 0.07, t) * exp(-max(t, 0.0) * 2.3) * (0.35 + 0.65 * rise);
	float head = exp(-pow((UV.y - t * 5.5) * 3.2, 2.0)) * step(0.0, t);     // the light itself, from root to point
	vec3 deep = mix(vec3(0.05, 0.14, 0.27), vec3(0.17, 0.10, 0.36), rise);
	vec3 glow = mix(vec3(0.16, 0.62, 0.86), vec3(0.62, 0.42, 0.98), smoothstep(0.2, 1.0, rise));
	vec2 c = vec2(UV.x * 16.0 + UV.y * 1.5 + n * 7.3, UV.y * 1.8);
	float vein = 1.0 - smoothstep(0.0, 0.10, abs(noise(c) + 0.5 * noise(c * 2.3 + 4.0) - 0.75));       // flaws inside it
	float edge = smoothstep(0.70, 1.0, side);
	ALBEDO = mix(deep * (1.0 + 0.8 * vein), glow * 0.55, edge * 0.7 + UV.y * 0.25);
	EMISSION = glow * (0.16 + 0.34 * edge + 0.16 * vein + (0.75 * lit + 1.1 * head * rise) * (0.35 + 0.65 * max(edge, vein)));
	ROUGHNESS = 0.18;
	SPECULAR = 0.7;
}
