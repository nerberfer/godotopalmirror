shader_type spatial;
render_mode cull_disabled;
// anything green: its colour in the vertices, light coming through it from behind
uniform vec3 tint = vec3(1.0);
void fragment() {
	ALBEDO = COLOR.rgb * tint; ROUGHNESS = 0.5; SPECULAR = 0.35; BACKLIGHT = COLOR.rgb * tint * 1.4;
	if (!FRONT_FACING) NORMAL = -NORMAL;
}
