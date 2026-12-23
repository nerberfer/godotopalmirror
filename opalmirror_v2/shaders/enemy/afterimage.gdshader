// A Swift elite's afterimage: the body as it is posed now, faint and teal, left behind along its path (EnemyLooks).
// Phantom's blur on an enemy you dash through is the same, in opal.
shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, shadows_disabled;

uniform vec3 lag = vec3(0.0);      // world offset
uniform float alpha = 0.0;
uniform vec3 color = vec3(0.35, 0.82, 0.72);

void vertex() {
	vec4 w = MODEL_MATRIX * vec4(VERTEX, 1.0);
	POSITION = PROJECTION_MATRIX * (VIEW_MATRIX * (w + vec4(lag, 0.0)));
}

void fragment() {
	ALBEDO = color;
	ALPHA = alpha;
}
