// Conflagration's molten heart, turning over under its crust.
shader_type spatial;
render_mode specular_schlick_ggx;

#include "gem_glow.gdshaderinc"

void fragment() {
	float a = layers(p * 4.5 + vec3(0.0, -TIME * 0.35, TIME * 0.15));
	float k = smoothstep(0.25, 0.75, a) * (0.85 + 0.15 * sin(TIME * 2.1));
	ALBEDO = vec3(0.1, 0.02, 0.0);
	EMISSION = mix(vec3(0.7, 0.07, 0.01), vec3(1.0, 0.72, 0.28), k) * 1.3;
	ROUGHNESS = 0.8;
}
