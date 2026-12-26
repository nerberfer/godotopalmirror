shader_type spatial;
render_mode cull_disabled;
// What grows in the waterworks (RuinWorks): its colour in the vertices, light coming through it from behind.
void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.5;
	SPECULAR = 0.35;
	BACKLIGHT = COLOR.rgb * 1.4;
	if (!FRONT_FACING) NORMAL = -NORMAL;
}
