// The game's one outline (Drayton, Dec 20 2026: same thin line everywhere): the back faces of a model,
// pushed out on screen by a fixed number of pixels of the viewport it renders in (the world and the
// viewmodel both draw at 960x540), so the line has the same width near or far. Built by Outline.apply.
shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled;

uniform vec4 line_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float width_px = 1.0;
uniform float near_clip = 0.0;                              // m from the camera within which no hull is drawn

void vertex() {
	vec4 clip = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0));
	vec3 vn = mat3(MODELVIEW_MATRIX) * NORMAL;              // the welded, smoothed normal (no cracks at corners)
	vec2 d = (PROJECTION_MATRIX * vec4(vn, 0.0)).xy * VIEWPORT_SIZE;   // its screen direction, in pixels
	float l = length(d);
	if (l > 1e-6) {
		clip.xy += d / l * width_px * 2.0 / VIEWPORT_SIZE * clip.w;
	}
	POSITION = clip;
}

void fragment() {
	if (length(VERTEX) < near_clip) {
		discard;
	}
	ALBEDO = line_color.rgb;
}
