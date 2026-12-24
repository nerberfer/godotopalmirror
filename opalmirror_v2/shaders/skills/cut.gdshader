// Two flat shapes drawn in the air at a skill's moment (SkillMoments): Executioner's second cut, falling through the
// enemy, and Retribution's shockwave off the shield. UV 0..1 over the quad.
shader_type spatial;
render_mode unshaded, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled;

uniform int kind = 0;               // 0 the falling cut, 1 the ring
uniform float grow = 1.0;
uniform float alpha = 1.0;
uniform vec3 hot = vec3(0.72, 0.42, 1.0);
uniform float px = 40.0;

void fragment() {
	vec2 p = (floor(UV * px) + 0.5) / px;
	float a = 0.0;
	vec3 c = hot;
	if (kind == 0) {
		float w = 0.16 * pow(max(sin(p.y * 3.14159), 0.0), 0.8);
		float off = abs(p.x - 0.5 - 0.16 * (p.y - 0.5) - 0.05 * sin(p.y * 3.14159));
		if (p.y < grow && off < w) {
			a = 1.0;
			c = off < w * 0.38 ? vec3(1.15, 1.0, 1.2) : (off < w * 0.75 ? hot * 1.15 : hot * 0.45);
		}
	} else {
		float d = length(p - 0.5) * 2.0;
		float ang = atan(p.y - 0.5, p.x - 0.5);
		float rag = 0.05 * sin(ang * 9.0) + 0.03 * sin(ang * 17.0 + 2.0);
		if (d < 0.95 + rag && d > 0.70 + rag) {
			a = d > 0.84 + rag ? 0.95 : 0.45;
			c = d > 0.84 + rag ? mix(hot, vec3(1.1), 0.5) : hot * 0.8;
		}
	}
	a *= alpha;
	if (a < 0.02) {
		discard;
	}
	ALBEDO = c;
	ALPHA = a;
}
