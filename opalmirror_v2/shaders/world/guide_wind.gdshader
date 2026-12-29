// A gust of the wind that leads to the nearest enemies (guide_wind.gd): thin strands along the way there, each lit only where the gust
// is passing. A vertex carries its strand: NORMAL the way it runs, UV (m along it, side), UV2 (its delay in m, the gust's length on it).
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, blend_mix;
uniform vec3 tint : source_color = vec3(1.0);
uniform float gone = 0.0;          // m the gust has blown
uniform float strength = 1.0;
varying float lit;
varying float across;

void vertex() {
	float behind = gone - UV2.x - UV.x;                                  // m since the front passed here
	float k = clamp(behind / UV2.y, 0.0, 1.0);
	lit = behind > 0.0 ? sin(3.14159 * pow(k, 0.55)) : 0.0;              // quick to rise, long to trail off
	lit *= smoothstep(0.0, 1.5, UV.x) * COLOR.a;
	across = UV.y;
	vec3 eye = (INV_VIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float far = distance(eye, at);
	lit *= smoothstep(0.7, 1.8, far);                                    // (nothing across your eyes)
	vec3 side = normalize(cross(NORMAL, eye - at) + vec3(0.0, 1e-4, 0.0));
	float wide = max(COLOR.r * 0.05 * (0.35 + 0.65 * lit), far * 0.0011);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(at + side * UV.y * wide, 1.0);
}

void fragment() {
	ALBEDO = tint;
	ALPHA = lit * strength * (1.0 - across * across * 0.6);
}
