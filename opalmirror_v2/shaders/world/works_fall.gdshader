shader_type spatial;
render_mode cull_disabled, shadows_disabled, ambient_light_disabled;
// Falling water (RuinWorks.pour): threads with gaps between them. UV: 0 to 1 across, metres down. UV2.x: how wide. COLOR: its light.
uniform sampler2D noise : filter_nearest, repeat_enable;

void fragment() {
	vec2 q = floor(vec2(UV.x * UV2.x, UV.y) * vec2(44.0, 14.0)) / vec2(44.0, 14.0);
	float a = texture(noise, vec2(q.x / 3.2, q.y / 90.0 - TIME * 0.12)).g, b = texture(noise, vec2(q.x / 0.6 + 0.3, q.y / 26.0 - TIME * 0.34)).r;
	float e = texture(noise, vec2(q.x / 0.45 + 0.7, q.y / 4.0 - TIME * 2.2)).g;
	float side = smoothstep(0.0, 0.22, min(UV.x, 1.0 - UV.x) + (a - 0.5) * 0.3);
	float d = a * 0.4 + b * 0.5 + e * 0.25;
	if (d * side < 0.44 + min(q.y * 0.02, 0.12)) discard;
	ALBEDO = vec3(0.012, 0.02, 0.017);
	EMISSION = COLOR.rgb * (0.12 + 1.1 * pow(smoothstep(0.5, 1.05, d), 2.0));
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
