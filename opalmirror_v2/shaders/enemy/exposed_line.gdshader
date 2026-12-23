// The line round an Exposed enemy's outer shape, just outside its black one: outline.gdshader's hull, drawn only where
// exposed.gdshader hasn't marked the body, so nothing inside the shape (teeth, brows, stones) gets a line.
shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never, shadows_disabled;
stencil_mode read, compare_not_equal, 7;

uniform float strength = 1.0;
uniform float beat = 1.0;
uniform bool red_body = false;
uniform float width_px = 2.0;

void vertex() {
	vec4 clip = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0));
	vec3 vn = mat3(MODELVIEW_MATRIX) * NORMAL;
	vec2 d = (PROJECTION_MATRIX * vec4(vn, 0.0)).xy * VIEWPORT_SIZE;
	float l = length(d);
	if (l > 1e-6) {
		clip.xy += d / l * width_px * 2.0 / VIEWPORT_SIZE * clip.w;
	}
	POSITION = clip;
}

void fragment() {
	ALBEDO = mix(vec3(1.0, 0.16, 0.10), red_body ? vec3(1.0, 0.46, 0.36) : vec3(1.0, 0.28, 0.20), beat);
	ALPHA = mix(0.45, 1.0, beat) * strength;
}
