shader_type spatial;
render_mode unshaded, shadows_disabled;
// Full Moon: moonlight on the crescent's edge, breathing slowly.
void fragment() {
	float k = 0.80 + 0.20 * sin(TIME * 1.3);
	ALBEDO = mix(vec3(0.46, 0.56, 0.78), vec3(0.93, 0.95, 1.0), pow(clamp(dot(NORMAL, VIEW), 0.0, 1.0), 0.8)) * k;
}
