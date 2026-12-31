// Hangman's Rope: cold light running along between the strands, and the ghost of a flame the noose holds.
shader_type spatial;

uniform vec3 deep : source_color = vec3(0.20, 0.34, 0.56);
uniform vec3 pale : source_color = vec3(0.84, 0.96, 1.0);

varying vec3 at;

float hash(vec2 p) { return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	at = VERTEX;
}

void fragment() {
	vec2 p = vec2(at.x + at.z * 0.7, at.y);
	float n = 0.6 * noise(p * vec2(75.0, 42.0) - vec2(0.0, TIME * 1.9)) + 0.4 * noise(p * vec2(150.0, 90.0) - vec2(TIME * 0.4, TIME * 3.1));
	float face = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float k = smoothstep(0.30, 0.95, 0.55 * n + 0.6 * face);
	ALBEDO = vec3(0.02);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	EMISSION = mix(deep, pale, k) * (0.45 + 0.85 * k);
}
