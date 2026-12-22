// A Swift elite's afterimage: the body as it is posed now, faint and teal, left behind along its path (EnemyLooks).
shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, shadows_disabled;

uniform vec3 lag = vec3(0.0);      // world offset
uniform float alpha = 0.0;

void vertex() {
	vec4 w = MODEL_MATRIX * vec4(VERTEX, 1.0);
	POSITION = PROJECTION_MATRIX * (VIEW_MATRIX * (w + vec4(lag, 0.0)));
}

void fragment() {
	ALBEDO = vec3(0.35, 0.82, 0.72);
	ALPHA = alpha;
}
