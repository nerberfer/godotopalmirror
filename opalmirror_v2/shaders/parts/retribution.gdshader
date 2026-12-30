// The light Retribution's shards hang in: what it has taken gathers in the middle, then goes back out in a wave.
shader_type spatial;

uniform vec3 deep : source_color = vec3(0.10, 0.50, 0.38);
uniform vec3 hot : source_color = vec3(0.62, 1.0, 0.84);

void fragment() {
	vec2 p = (UV - vec2(0.5, 0.52)) * vec2(0.5, 0.6);       // metres from the middle of the shield
	float r = length(p) / 0.30;
	float t = fract(TIME / 4.0);
	float gather = smoothstep(0.0, 0.55, t) * (1.0 - smoothstep(0.55, 0.7, t)) * exp(-r * r * 9.0);
	float out_at = (t - 0.55) / 0.45 * 1.25;
	float ring = t > 0.55 ? exp(-pow((r - out_at) * 6.0, 2.0)) * (1.0 - 0.6 * out_at) : 0.0;
	float k = 0.50 + 0.8 * gather + 0.9 * ring;
	ALBEDO = vec3(0.03);
	ROUGHNESS = 0.6;
	EMISSION = mix(deep, hot, clamp(k, 0.0, 1.0)) * (0.75 + 0.6 * k);
}
