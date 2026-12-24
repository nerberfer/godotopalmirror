shader_type spatial;
render_mode cull_disabled, shadows_disabled;
// falling water: UV.x across 0..1, UV.y down in metres; COLOR.rgb its light
uniform sampler2D noise : filter_nearest, repeat_enable;
void fragment() {
	vec2 q = vec2(UV.x * UV2.x, UV.y); q = floor(q * vec2(44.0, 14.0) / max(UV2.y, 1.0)) / vec2(44.0, 14.0) * max(UV2.y, 1.0);
	float a = texture(noise, vec2(q.x / 3.2, q.y / 90.0 - TIME * 0.12)).g, b = texture(noise, vec2(q.x / 1.3 + 0.3, q.y / 40.0 - TIME * 0.2)).r;
	float side = smoothstep(0.0, 0.22, min(UV.x, 1.0 - UV.x) + (a - 0.5) * 0.3);
	float d = a * 0.65 + b * 0.5;
	if (d * side < 0.34 + 0.05 * sin(q.x * 9.0)) discard;
	ALBEDO = vec3(0.0);
	EMISSION = COLOR.rgb * (0.1 + 1.0 * pow(smoothstep(0.38, 0.9, d), 2.0));
	ROUGHNESS = 1.0;
}
