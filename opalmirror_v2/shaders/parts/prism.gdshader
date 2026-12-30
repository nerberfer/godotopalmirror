// Prism: white light bent through three faces and coming out as every colour. Each ray is followed to the far wall of the glass.
shader_type spatial;
render_mode specular_schlick_ggx;

#include "gem_glow.gdshaderinc"

void fragment() {
	vec3 n = normalize((vec4(NORMAL, 0.0) * VIEW_MATRIX * MODEL_MATRIX).xyz);
	vec3 v = normalize((vec4(-VIEW, 0.0) * VIEW_MATRIX * MODEL_MATRIX).xyz);
	vec3 c = vec3(0.0);
	for (int i = 0; i < 3; i++) {                       // red, green and blue bend by different amounts
		vec3 d = refract(v, n, 0.72 - float(i) * 0.035);
		float far = 9.0;                                  // the first wall ahead of it
		float wall = 0.0;
		for (int k = 0; k < 5; k++) {
			float a = PI * 0.5 + float(k) * TAU / 3.0;
			vec3 w = k < 3 ? -vec3(cos(a), sin(a), 0.0) : vec3(0.0, 0.0, k == 3 ? 1.0 : -1.0);
			float s = dot(d, w);
			float t = s > 0.001 ? ((k < 3 ? 0.54 : 0.44) - dot(p + vec3(0.0, 0.06, 0.0), w)) / s : 9.0;
			if (t < far) {
				far = t;
				wall = float(k);
			}
		}
		vec3 q = p + d * max(far, 0.0);
		float band = 0.5 + 0.5 * sin(dot(q, vec3(5.2, 7.4, 3.1)) + wall * 2.1 + TIME * 0.55 - float(i) * 2.1);
		c[i] = pow(band, 1.6) * (0.7 + 0.3 * sin(wall * 2.4 + 1.0));
	}
	c = mix(c, vec3(0.50, 0.40, 0.62) * (0.35 + 0.65 * dot(c, vec3(0.4))), 0.5);     // glass first, colour second
	float a = atan(p.y - 0.02, p.x + 0.02);                 // the ray that comes in white, and goes out in all its colours
	float fan = (a + 0.62) / 0.95;
	float in_fan = smoothstep(0.0, 0.08, fan) * smoothstep(1.0, 0.92, fan) * step(0.0, p.x + 0.02) * smoothstep(0.42, 0.44, abs(p.z));
	c = mix(c * 0.75, clamp(0.55 + 0.6 * cos(TAU * (fan * 0.8 + vec3(0.12, 0.80, 0.46))), 0.0, 1.0) * (0.85 + 0.15 * sin(TIME * 2.0 + a * 9.0)), in_fan);
	float beam = smoothstep(0.07, 0.02, abs(p.y - 0.02 - (p.x + 0.02) * 0.36)) * step(p.x, -0.02) * smoothstep(0.42, 0.44, abs(p.z));
	float rim = pow(1.0 - max(dot(normalize(NORMAL), VIEW), 0.0), 3.0);
	ALBEDO = vec3(0.10, 0.07, 0.14);
	EMISSION = c * 0.95 + vec3(0.10, 0.07, 0.15) + beam * vec3(0.8, 0.8, 0.85) + rim * vec3(0.35, 0.3, 0.45);
	ROUGHNESS = 0.04;
	SPECULAR = 0.7;
}
