shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
// Daylight falling through the hole in the hall's dome (HubDecor). UV.y 0 at the top. It has faded out well over your head,
// so nothing glows or moves between you and the training dummy.
uniform vec3 light : source_color = vec3(0.6, 0.78, 0.9);
uniform float strength = 0.13;

void fragment() {
	float edge = pow(abs(dot(normalize(NORMAL), normalize(VIEW))), 1.6);
	float streak = 0.88 + 0.12 * sin(floor(UV.x * 48.0) * 2.4);
	ALBEDO = light * strength * edge * streak * (1.0 - smoothstep(0.15, 0.68, UV.y));
}
