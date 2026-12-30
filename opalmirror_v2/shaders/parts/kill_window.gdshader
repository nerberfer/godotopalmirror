// Kill Window's one bright second.
shader_type spatial;
render_mode specular_schlick_ggx;

#include "gem_glow.gdshaderinc"

void fragment() {
	vec3 paint = texture(albedo_tex, UV).rgb;
	float k = 0.70 + 0.45 * pow(1.0 - fract(TIME), 2.0);
	float run = smoothstep(0.16, 0.0, abs(length(p.xy) - fract(TIME) * 1.5));
	ALBEDO = paint * 0.4;
	EMISSION = paint * k + vec3(0.45, 0.25, 0.6) * run;
	ROUGHNESS = 0.15;
}
