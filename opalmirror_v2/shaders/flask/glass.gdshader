// Blown glass over the liquid (scripts/World/flask_model.gd): clear in the middle, thicker and darker to the sides, with a
// window's light bent round the shoulder. The black line is drawn in the glass's own edge: the outline's hull (Outline) would
// show through it as a black back wall.
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, specular_schlick_ggx;

uniform vec3 glass : source_color = vec3(0.68, 0.82, 0.8);
uniform vec3 tint : source_color = vec3(1.0);
uniform float body = 0.14;            // how much there is to see where it is clear
uniform float glow = 0.0;
uniform float line_px = 1.0;

float box(float x, float lo, float hi, float soft) {
	return smoothstep(lo - soft, lo + soft, x) * (1.0 - smoothstep(hi - soft, hi + soft, x));
}

void fragment() {
	vec3 n = normalize(NORMAL);
	float ndv = clamp(dot(n, normalize(VIEW)), 0.0, 1.0);
	float rim = pow(1.0 - ndv, 2.2);
	// a tall window at the upper left, one bar across it, and its faint twin on the far side
	float shine = box(n.x, -0.7, -0.5, 0.035) * box(n.y, -0.3, 0.62, 0.05) * (1.0 - 0.8 * box(n.y, 0.16, 0.22, 0.02));
	shine = max(shine * 0.8, 0.28 * box(n.x, 0.66, 0.78, 0.04) * box(n.y, -0.55, 0.2, 0.08));
	float edge = 1.0 - smoothstep(line_px - 0.35, line_px + 0.35, 0.5 * ndv / max(fwidth(ndv), 1e-5));
	vec3 col = mix(glass * mix(0.8, 1.0, rim), vec3(1.0, 0.98, 0.93), shine) * tint;
	ALBEDO = col * (1.0 - edge);
	ALPHA = max(max(body + 0.6 * rim, shine), edge);
	EMISSION = col * (glow * 0.6 + shine * 0.12) * (1.0 - edge);
	ROUGHNESS = 0.08;
	SPECULAR = 0.6 * (1.0 - edge);
}
