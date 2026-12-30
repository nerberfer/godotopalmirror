// The lamp behind Curtain Call's velvet (tools/weapon_models/parts/pommels.py): a flame as tall as the stage. The light
// comes up in ten steps, as its damage does, holds, and goes down like house lights. UV: u round it, v from its top to its foot.
shader_type spatial;
render_mode specular_schlick_ggx;

float hash(vec2 q) {
	return fract(sin(dot(q, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 q) {
	vec2 i = floor(q);
	vec2 f = smoothstep(0.0, 1.0, fract(q));
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	float t = mod(TIME, 9.0);
	float up = clamp(t / 6.0, 0.0, 1.0) * 10.0;
	float house = (floor(up) + smoothstep(0.0, 0.35, fract(up))) / 10.0 * (1.0 - smoothstep(7.4, 8.8, t));
	float facing = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float murk = noise(vec2(UV.x * 9.0, UV.y * 5.0 - TIME * 0.35)) * 0.6 + noise(vec2(UV.x * 21.0, UV.y * 12.0 - TIME * 0.6)) * 0.4;
	float core = pow(facing, 1.6) * smoothstep(0.05, 0.7, UV.y) * (0.75 + 0.45 * murk);      // white in its belly, orange at its tip and sides
	vec3 glow = mix(vec3(0.72, 0.20, 0.03), vec3(1.0, 0.86, 0.52), smoothstep(0.10, 0.70, core));
	ALBEDO = vec3(0.12, 0.05, 0.015);
	EMISSION = glow * (0.55 + 0.25 * core + house * (0.30 + 0.75 * core)) * (0.94 + 0.06 * sin(TIME * 7.0 + murk * 4.0));
	ROUGHNESS = 0.2;
	SPECULAR = 0.6;
}
