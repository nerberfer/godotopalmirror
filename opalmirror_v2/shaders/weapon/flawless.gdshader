// A Flawless hit's opal flash running over the weapon's head (Weapon3D.flash): only Flawless hits wear it.
shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, shadows_disabled, blend_mix;
uniform float k = 0.0;             // 1 -> 0
varying vec3 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 0.0)).xyz;
	vec4 v = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	v.xyz *= 1.0 - 0.0015 / max(-v.z, 0.05);
	POSITION = PROJECTION_MATRIX * v;
}

vec3 opal(float t) {
	t = fract(t) * 4.0;
	if (t < 1.0) return mix(vec3(0.18, 0.78, 1.0), vec3(0.55, 0.38, 1.0), t);
	if (t < 2.0) return mix(vec3(0.55, 0.38, 1.0), vec3(1.0, 0.32, 0.74), t - 1.0);
	if (t < 3.0) return mix(vec3(1.0, 0.32, 0.74), vec3(0.2, 0.95, 0.7), t - 2.0);
	return mix(vec3(0.2, 0.95, 0.7), vec3(0.18, 0.78, 1.0), t - 3.0);
}

void fragment() {
	float rim = 1.0 - abs(dot(NORMAL, VIEW));
	ALBEDO = mix(opal(dot(at, vec3(7.0, 9.0, 3.0)) + k * 0.8), vec3(1.0), clamp(k * k * 0.75 + rim * 0.2, 0.0, 1.0));
	ALPHA = clamp(k * (0.75 + rim * 0.5), 0.0, 1.0);
}
