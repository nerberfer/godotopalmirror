// The star in Absolute Zero: colder than white, breathing slowly.
shader_type spatial;
render_mode specular_schlick_ggx;

#include "gem_glow.gdshaderinc"

void fragment() {
	vec3 paint = texture(albedo_tex, UV).rgb;
	float k = 0.8 + 0.2 * sin(TIME * 1.3);
	float glint = pow(max(1.0 - abs(fract(dot(p, vec3(0.6, 0.9, 0.4)) * 0.5 - TIME * 0.16) - 0.5) * 9.0, 0.0), 2.0);
	ALBEDO = paint * 0.5;
	EMISSION = paint * k + glint * vec3(0.5, 0.7, 0.8);
	ROUGHNESS = 0.08;
}
