// Razor's Edge: the whetted edges of its blades, in the counter's pale green. A glint runs down each to its point, one wing after another.
shader_type spatial;
render_mode unshaded, shadows_disabled;
varying vec3 at;
void vertex() { at = (MODEL_MATRIX * vec4(VERTEX, 0.0)).xyz; }
void fragment() {
	float run = fract(TIME * 0.32 + at.x * 1.3 - UV.x * 0.55);
	float glint = smoothstep(0.86, 0.97, run) * (1.0 - smoothstep(0.97, 1.0, run));
	float breath = 0.5 + 0.5 * sin(TIME * 1.25 + UV.x * 2.0);
	vec3 c = mix(vec3(0.20, 0.52, 0.38), vec3(0.50, 0.95, 0.68), 0.30 + 0.35 * breath + 0.25 * UV.x);
	ALBEDO = mix(c, vec3(0.95, 1.0, 0.97), glint);
}
