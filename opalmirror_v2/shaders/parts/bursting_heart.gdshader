// The heart in Bursting Heart: dark blood, lit from inside (the beat is in the model).
shader_type spatial;
render_mode specular_schlick_ggx;

#include "gem_glow.gdshaderinc"

void fragment() {
	vec3 paint = texture(albedo_tex, UV).rgb;
	float vein = smoothstep(0.09, 0.0, abs(layers(p * 3.4 + vec3(0.0, -TIME * 0.12, 0.0)) - 0.5));
	float face = max(dot(normalize(NORMAL), VIEW), 0.0);
	ALBEDO = paint * 0.7;
	EMISSION = paint * (0.25 + 0.35 * face) + vec3(0.75, 0.16, 0.08) * vein * 0.55;
	ROUGHNESS = 0.2;
}
