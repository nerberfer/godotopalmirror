// Old blown glass over the liquid (scripts/World/flask_model.gd): thick and smoky to the sides, uneven, with seeds of air in it and
// dirt settled at its foot and shoulder. The black line is drawn in the glass's own edge: the outline's hull (Outline) would
// show through it as a black back wall.
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, specular_schlick_ggx;

#include "wear.gdshaderinc"

uniform vec3 glass : source_color = vec3(0.16, 0.2, 0.15);
uniform vec3 dirt : source_color = vec3(0.1, 0.075, 0.05);
uniform vec3 tint : source_color = vec3(1.0);
uniform vec2 ends = vec2(-0.25, -0.05);   // its foot and its lip
uniform float body = 0.15;                 // how much there is to see where it is clear
uniform float glow = 0.0;
uniform float line_px = 1.0;

varying vec3 p;

void vertex() {
	p = VERTEX;
}

void fragment() {
	vec3 v = normalize(VIEW);
	float ndv = clamp(dot(normalize(NORMAL), v), 0.0, 1.0);
	// it was blown by hand: the reflections swim
	vec3 q = p * 55.0 + 31.0;
	vec3 w = vec3(noise(q), noise(q + 17.0), noise(q + 41.0)) - 0.5;
	vec3 n = normalize(normalize(NORMAL) + w * 0.24);
	NORMAL = n;
	float rim = pow(1.0 - ndv, 1.7);
	float h = (p.y - ends.x) / (ends.y - ends.x);
	float grime = layers(p * 75.0 + 5.0);
	grime = smoothstep(0.42, 0.75, grime + 0.32 * (1.0 - smoothstep(0.0, 0.22, h)) + 0.16 * smoothstep(0.6, 0.8, h));
	float seed = smoothstep(0.86, 0.93, noise(p * 330.0)) * 0.35;
	// what little light there is, dull and broken along the shoulder
	float shine = smoothstep(0.06, 0.0, abs(n.x + 0.56 + 0.12 * n.y)) * smoothstep(-0.25, 0.3, n.y) * (1.0 - smoothstep(0.5, 0.75, n.y));
	shine *= 0.42 * (1.0 - grime) * smoothstep(0.25, 0.6, noise(p * 120.0 + 3.0));
	float edge = 1.0 - smoothstep(line_px - 0.35, line_px + 0.35, 0.5 * ndv / max(fwidth(ndv), 1e-5));
	vec3 col = mix(glass * mix(0.8, 1.9, smoothstep(0.35, 0.85, rim)), dirt, grime * 0.8);    // the thick sides gather light
	col = mix(col, vec3(0.75, 0.73, 0.66), clamp(shine + seed * 0.4, 0.0, 1.0)) * tint;
	ALBEDO = col * (1.0 - edge);
	ALPHA = max(clamp(body + 0.62 * rim + grime * 0.38 + shine + seed * 0.3, 0.0, 0.94), edge);
	EMISSION = col * glow * 0.6 * (1.0 - edge);
	ROUGHNESS = mix(0.13, 0.75, grime);
	SPECULAR = mix(0.5, 0.15, grime) * (1.0 - edge);
}
