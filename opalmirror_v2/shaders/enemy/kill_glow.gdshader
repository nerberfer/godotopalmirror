// One layer of the light round an enemy your next hit will kill (EnemyLooks draws a few, each wider and fainter): the
// body's hull pushed out by some pixels, drawn only outside the shape kill_glow_body.gdshader marked. The skin itself
// stays as it is, since that is where the statuses show.
shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never, shadows_disabled;
stencil_mode read, compare_not_equal, 9;

uniform float reach_px = 4.0;
uniform vec3 light : source_color = vec3(1.0, 0.2, 0.15);
uniform float alpha = 0.3;
uniform float strength = 0.0;      // 0 off .. 1
uniform float flare = 0.0;         // 1 as it catches, gone in a quarter of a second

uniform float spread = 0.0;        // the burst as it dies

void vertex() {
	vec4 clip = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0));
	vec2 d = (PROJECTION_MATRIX * vec4(mat3(MODELVIEW_MATRIX) * NORMAL, 0.0)).xy * VIEWPORT_SIZE;
	float l = length(d);
	if (l > 1e-6) {
		float px = reach_px * (1.0 + 0.14 * sin(TIME * 5.2) + 0.4 * flare + spread) * clamp(3.2 / max(clip.w, 0.1), 0.6, 1.5);
		clip.xy += d / l * px * 2.0 / VIEWPORT_SIZE * clip.w;
	}
	POSITION = clip;
}

void fragment() {
	ALBEDO = mix(light, vec3(1.0, 0.80, 0.72), 0.35 * flare);
	ALPHA = min(alpha * strength * (0.9 + 0.1 * sin(TIME * 5.2) + 0.6 * flare), 1.0);
}
