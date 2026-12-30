// The bottom of Bottomless that is not there: rings falling away for ever.
shader_type spatial;
render_mode specular_schlick_ggx;

#include "gem_glow.gdshaderinc"

void fragment() {
	vec3 v = normalize((vec4(VIEW, 0.0) * VIEW_MATRIX * MODEL_MATRIX).xyz);
	vec3 c = vec3(0.0);
	for (int i = 0; i < 7; i++) {                       // rings of light, each deeper than the last
		float d = (float(i) + fract(TIME * 0.35)) / 7.0;
		vec2 q = p.xy - v.xy / max(abs(v.z), 0.35) * d * 0.55;
		float r = length(q);
		float ring = 0.47 * (1.0 - d * 0.88);
		float t = atan(q.y, q.x) + d * 5.0 + TIME * 0.6;
		float line = smoothstep(0.045, 0.0, abs(r - ring - 0.018 * sin(t * 5.0))) * (0.65 + 0.35 * sin(t * 2.0));
		c += mix(vec3(0.45, 0.95, 0.30), vec3(0.02, 0.22, 0.12), d) * max(line, 0.0) * smoothstep(0.0, 0.2, d) * (1.0 - d);
	}
	ALBEDO = vec3(0.0);
	SPECULAR = 0.0;
	ROUGHNESS = 1.0;
	EMISSION = c * 1.6;
}
