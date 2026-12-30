// Refrain's three crescents (tools/weapon_models/parts/shafts.py), turning round the shaft one behind another. A strike's light
// comes back three times, each a little later: teal for a dash, gold for a jump, violet for a slide.
// UV: x is the crescent (a third each) and how far along it, y 0 at its outer edge to 1 at its inner.
shader_type spatial;
render_mode specular_schlick_ggx, cull_disabled;

const float BAR = 2.6;                  // s for all three to ring once
varying float which;

void vertex() {
	which = floor(UV.x * 3.0);
	float a = -TIME * 1.3 - which * TAU / 3.0 - 0.5;
	mat2 turn = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a)));
	VERTEX.xz = turn * VERTEX.xz;
	NORMAL.xz = turn * NORMAL.xz;
}

void fragment() {
	float n = floor(UV.x * 3.0);
	float u = fract(UV.x * 3.0);
	float t = fract(TIME / BAR - n / 3.0) * BAR;
	float lit = exp(-t * 1.7);                                   // rung, and dying away
	float run = smoothstep(0.22, 0.0, abs(u - t * 2.2));
	vec3 c = n < 0.5 ? vec3(0.16, 0.78, 0.76) : n < 1.5 ? vec3(0.96, 0.68, 0.26) : vec3(0.60, 0.40, 0.98);
	float edge = 1.0 - smoothstep(0.02, 0.34, UV.y);             // its cutting edge, outward
	float vein = pow(0.5 + 0.5 * sin(u * 46.0 + UV.y * 9.0 + n * 2.0), 6.0) * (1.0 - edge);
	vec3 deep = c * c * 0.22;
	ALBEDO = mix(deep, c * 0.5, edge);
	EMISSION = deep + c * (0.70 * edge + 0.10 * vein + 0.55 * lit * (0.3 + 0.7 * edge)) + vec3(1.0, 0.97, 0.90) * (run * 0.55 + edge * (0.10 + 0.5 * lit));
	ROUGHNESS = 0.15;
}
