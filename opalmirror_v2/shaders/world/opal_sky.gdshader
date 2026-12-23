shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never, shadows_disabled, fog_disabled;
// The sky beyond the last mirror (boss_island.gd): the inside of a great opal, on a dome round the island.
#include "res://shaders/world/opal_sky.gdshaderinc"
varying vec3 dir;
void vertex() { dir = VERTEX; }
void fragment() {
	vec3 d = normalize(dir);
	vec3 c = opal_sky(d, TIME, FRAGCOORD.xy);
	// sparks deep in it
	vec2 g = vec2(atan(d.z, d.x) * 26.0, d.y * 30.0);
	float s = os_h(floor(g));
	vec2 f = abs(fract(g) - 0.5);
	c += step(0.985, s) * step(f.x + f.y, 0.09) * (0.35 + 0.35 * sin(TIME * (0.6 + s) + s * 900.0)) * vec3(0.9, 0.95, 1.0);
	if (!OUTPUT_IS_SRGB) c = pow(max(c, 0.0), vec3(2.0));
	ALBEDO = c;
}
