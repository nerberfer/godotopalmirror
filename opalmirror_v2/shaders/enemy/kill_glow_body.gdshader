// Marks an enemy's body and the gaps in it (between teeth, spikes, legs) in the stencil and shows nothing, so
// kill_glow.gdshader lights only the outside of its shape.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
stencil_mode write, compare_always, 9;

const float FILL_PX = 1.5;

void vertex() {
	vec4 clip = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0));
	vec2 d = (PROJECTION_MATRIX * vec4(mat3(MODELVIEW_MATRIX) * NORMAL, 0.0)).xy * VIEWPORT_SIZE;
	float l = length(d);
	if (l > 1e-6) {
		clip.xy += d / l * FILL_PX * 2.0 / VIEWPORT_SIZE * clip.w;
	}
	POSITION = clip;
}

void fragment() {
	ALBEDO = vec3(0.0);
	ALPHA = 0.004;                                  // (nothing you can see, but a pixel at 0 would skip the stencil)
}
