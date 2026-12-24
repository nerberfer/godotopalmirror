shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
// Daylight falling through the hole in the hall's dome (HubDecor). UV.y 0 at the top.
uniform vec3 light : source_color = vec3(0.6, 0.78, 0.9);
uniform float strength = 0.16;

void fragment() {
	float edge = pow(abs(dot(normalize(NORMAL), normalize(VIEW))), 1.6);
	float streak = 0.75 + 0.25 * sin(floor(UV.x * 48.0) * 2.4 + TIME * 0.15);
	ALBEDO = light * strength * edge * streak * (1.0 - smoothstep(0.35, 1.0, UV.y));
}
