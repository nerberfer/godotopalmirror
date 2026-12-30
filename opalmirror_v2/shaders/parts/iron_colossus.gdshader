// The light in Iron Colossus's knuckles and seams: metal still molten inside, brightening and dimming like slow breath.
shader_type spatial;

uniform vec3 deep : source_color = vec3(0.62, 0.24, 0.05);
uniform vec3 hot : source_color = vec3(1.0, 0.80, 0.42);

float hash(vec2 p) { return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	vec2 p = UV * 2.2;
	float n = 0.6 * noise(p + vec2(0.0, TIME * 0.35)) + 0.4 * noise(p * 2.7 - vec2(TIME * 0.2, 0.0));
	float breath = 0.5 + 0.5 * sin(TIME * 1.3);
	float k = smoothstep(0.25, 0.8, n + 0.22 * breath);
	ALBEDO = vec3(0.05);
	ROUGHNESS = 0.7;
	EMISSION = mix(deep, hot, k) * (0.50 + 0.40 * breath);
}
