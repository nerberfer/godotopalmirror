// A ghost of your weapon (Afterimage, Blade Rush): see-through, brightest along its outline, in movement's opal.
shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, shadows_disabled;
uniform vec3 color = vec3(0.55, 0.90, 1.0);
uniform float alpha = 0.5;
void fragment() {
	float rim = 1.0 - abs(dot(NORMAL, VIEW));
	ALBEDO = color * (0.55 + 0.6 * rim);
	ALPHA = alpha * (0.45 + 0.55 * rim);
}
