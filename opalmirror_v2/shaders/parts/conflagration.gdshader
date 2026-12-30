// Conflagration's wheel of flames: heat running out along each one, flickering.
shader_type spatial;
render_mode specular_schlick_ggx;

#include "gem_glow.gdshaderinc"

void fragment() {
	vec3 paint = texture(albedo_tex, UV).rgb;
	float r = length(p.xy);
	float heat = layers(vec3(p.xy * 3.2 - normalize(p.xy + 0.001) * TIME * 1.1, p.z * 3.0 + TIME * 0.5));
	float k = clamp(1.25 - r * 0.85 + (heat - 0.5) * 1.5, 0.0, 1.0);
	vec3 fire = mix(vec3(0.16, 0.006, 0.004), mix(vec3(0.75, 0.09, 0.01), vec3(1.0, 0.55, 0.13), smoothstep(0.45, 1.0, k)), smoothstep(0.0, 0.5, k));
	ALBEDO = paint * 0.4;
	EMISSION = mix(fire, paint, 0.25) * 1.15;
	ROUGHNESS = 0.5;
}
