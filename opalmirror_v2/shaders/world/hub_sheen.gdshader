shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled;
// Laid over a boss's figure that every class has beaten (HubSeals): the opal's colours running along its edges.
void fragment() {
	float rim = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 1.8);
	vec3 at = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float t = dot(at, vec3(0.7, 1.1, 0.7)) - TIME * 0.22;
	float band = floor(t * 14.0) / 14.0;
	vec3 opal = 0.55 + 0.45 * cos(6.2832 * (band + vec3(0.0, 0.33, 0.62)));
	float sweep = smoothstep(0.90, 1.0, sin(at.y * 3.0 + at.x * 1.3 - TIME * 1.1));
	ALBEDO = opal * (rim * 0.55 + sweep * 0.22);
}
