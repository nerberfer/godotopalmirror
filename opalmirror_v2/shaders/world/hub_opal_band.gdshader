shader_type spatial;
render_mode unshaded;
// The band of opal round the pedestal of a boss that every class has beaten (HubSeals), its colours running along it.
void fragment() {
	vec3 p = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float t = floor((p.x + p.z + p.y * 0.6) * 26.0) / 26.0;
	ALBEDO = 0.55 + 0.45 * cos(6.2832 * (t * 0.9 - TIME * 0.1 + vec3(0.0, 0.33, 0.62)));
}
