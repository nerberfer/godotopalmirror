// Overcharge's arcs: white-hot, shivering.
shader_type spatial;
render_mode specular_schlick_ggx;

#include "gem_glow.gdshaderinc"

void fragment() {
	float k = 0.75 + 0.25 * sin(TIME * 61.0 + p.y * 23.0) * noise(vec3(TIME * 9.0, p.xy * 6.0));
	float rim = pow(1.0 - max(dot(normalize(NORMAL), VIEW), 0.0), 1.5);
	ALBEDO = vec3(0.0);
	EMISSION = mix(vec3(1.0, 0.95, 0.72), vec3(1.0, 0.62, 0.10), rim) * k * 1.5;
}
