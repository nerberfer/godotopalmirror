shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
// Behind a boss's figure once two or three classes have beaten it (HubHalo): a ring of light shared out between them, each
// one's sign glowing on its part, over slow rays. With every class it burns in the opal's own changing colours.
#include "res://shaders/world/hub_signs.gdshaderinc"
uniform int many = 2;
uniform int sign_a = 1;
uniform int sign_b = 2;
uniform int sign_c = 3;
uniform vec3 col_a : source_color = vec3(1.0, 0.4, 0.3);
uniform vec3 col_b : source_color = vec3(0.6, 0.9, 0.35);
uniform vec3 col_c : source_color = vec3(0.75, 0.5, 1.0);
uniform float seed = 0.0;
const float PX = 72.0;            // pixels across

vec3 opal(float t) { return 0.55 + 0.45 * cos(6.2832 * (t + vec3(0.0, 0.33, 0.62))); }

void fragment() {
	vec2 p = ((floor(UV * PX) + 0.5) / PX - 0.5) * 2.0;
	p.y = -p.y;
	float r = length(p);
	if (r > 1.0) discard;
	float a = atan(p.x, p.y);                                    // 0 straight up, clockwise
	bool full = many >= 3;
	float share = 6.2832 / float(many);
	float part = full ? floor((a + share * 0.5) / share + float(many)) : (a < 0.0 ? 0.0 : 1.0);
	int who = int(mod(part + (full ? 1.0 : 0.0), float(many)));      // left to right over the top
	vec3 mine = who == 0 ? col_a : (who == 1 ? col_b : col_c);
	vec3 shine = full ? mix(mine, opal(a / 6.2832 + r * 0.5 - TIME * 0.08 + seed), 0.65) : mine;
	vec3 col = vec3(0.0);
	// the ring, a thin one inside it
	col += shine * smoothstep(0.03, 0.022, abs(r - 0.70)) * 0.9;
	if (full) col += shine * smoothstep(0.018, 0.012, abs(r - 0.60)) * 0.6;
	// rays, turning slowly
	float n = full ? 18.0 : 10.0;
	float ray = abs(fract(a / 6.2832 * n + TIME * 0.02 * (full ? 1.6 : 1.0) + seed) - 0.5) * 2.0;
	float reach = full ? 0.97 : 0.88;
	float on = step(0.70, r) * step(r, reach) * step(1.0 - (reach - r) / (reach - 0.70) * 0.55, ray);
	col += shine * on * (0.45 + 0.2 * sin(TIME * 1.3 + part * 2.0 + seed));
	// a soft glow behind the figure
	col += shine * 0.13 * smoothstep(0.7, 0.1, r) * step(r, 0.70);
	// the signs, upright on the ring over its head
	float spread = full ? 1.0 : 0.62;
	for (int k = 0; k < many; k++) {
		float at = (float(k) - float(many - 1) * 0.5) * spread * (full ? 1.0 : 1.4);
		vec2 q = p - vec2(sin(at), cos(at)) * 0.70;
		if (length(q) < 0.215) {
			vec3 c = k == 0 ? col_a : (k == 1 ? col_b : col_c);
			col = vec3(0.0);
			if (length(q) > 0.180) col = c * 0.9;
			if (mark(k == 0 ? sign_a : (k == 1 ? sign_b : sign_c), q / 0.30) < 0.0) col = mix(c, vec3(1.0), 0.45) * (1.05 + 0.15 * sin(TIME * 2.0 + float(k)));
		}
	}
	ALBEDO = col;
}
