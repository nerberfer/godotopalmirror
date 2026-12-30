// Absolute Zero's halo of ice: a gleam that goes round it.
shader_type spatial;
render_mode specular_schlick_ggx;

#include "gem_glow.gdshaderinc"

void fragment() {
	vec3 paint = texture(albedo_tex, UV).rgb;
	float a = atan(p.y, p.x) / TAU;
	float gleam = pow(max(1.0 - abs(fract(a * 2.0 - TIME * 0.22) - 0.5) * 3.2, 0.0), 2.0);
	ALBEDO = paint * 0.5;
	EMISSION = paint * (0.35 + 0.75 * gleam);
	ROUGHNESS = 0.1;
}
