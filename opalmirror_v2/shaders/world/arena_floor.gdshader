shader_type spatial;
render_mode cull_back;
// The practice arena's floor picture (ArenaDecor): three rings laid in worn stone round a trampled middle, the inner ones
// closing on it as the combo's ring closes on its circle, and blades between them. UV 0..1 across a square `wide` m on a side.
uniform float wide = 25.0;
const float PX = 32.0;            // pixels a metre

float h1(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float vn(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h1(i), h1(i + vec2(1, 0)), f.x), mix(h1(i + vec2(0, 1)), h1(i + vec2(1, 1)), f.x), f.y); }

void fragment() {
	vec2 p = (floor((UV - 0.5) * wide * PX) + 0.5) / PX;
	float r = length(p);
	if (r > 12.2) discard;
	const float ROW = 0.3;
	float ring = floor(r / ROW);
	float many = max(12.0, floor(6.2832 * r / 0.52 / 12.0) * 12.0);
	many = max(12.0, floor(6.2832 * (ring + 0.5) * ROW / 0.52 / 12.0) * 12.0);
	float turn = atan(p.x, -p.y) / 6.2832 + 0.5;
	float a = turn + mod(ring, 2.0) * 0.5 / many;
	float cell = floor(a * many);
	vec2 id = vec2(ring, mod(cell, many));
	float mr = (ring + 0.5) * ROW;
	float ma = (cell + 0.5) / many - mod(ring, 2.0) * 0.5 / many;
	vec3 red = vec3(0.43, 0.12, 0.09);
	vec3 dark = vec3(0.20, 0.15, 0.15);
	vec3 bone = vec3(0.70, 0.60, 0.46);
	vec3 gold = vec3(0.76, 0.52, 0.20);
	vec3 col = vec3(0.0);
	float laid = 0.0;
	if (mr > 11.1) { laid = 1.0; col = mod(cell, 6.0) < 1.0 ? gold : dark; }
	else if (mr > 10.5) { laid = 1.0; col = red; }
	else if (mr > 6.9) {                                       // twelve blades pointing in
		float ray = abs(fract(ma * 12.0) - 0.5) * 2.0;           // 0 on a blade's spine
		float w = (mr - 6.9) / 3.6 * 0.34;
		if (ray < w) { laid = 1.0; col = ray < w * 0.4 ? bone : red; }
	}
	else if (mr > 6.0) { laid = 1.0; col = mr > 6.3 && mr < 6.6 ? gold : dark; }
	else if (mr > 2.7 && mr < 3.3) { laid = 1.0; col = bone; }
	if (laid < 0.5) discard;
	col *= 0.72 + 0.42 * h1(id + 11.0);
	// worn: whole stones gone in patches, the sand of the fights lying over the rest
	float wear = vn(p * 0.55 + 7.0) * 0.6 + vn(p * 2.1) * 0.4;
	if (wear + h1(id) * 0.24 > 0.84) discard;
	vec2 in_cell = vec2(fract(r / ROW) * ROW, fract(a * many) * 6.2832 * mr / many);
	float gap = min(min(in_cell.x, ROW - in_cell.x), min(in_cell.y, 6.2832 * mr / many - in_cell.y));
	if (gap < 0.018) col = vec3(0.20, 0.14, 0.10);
	col = mix(col, vec3(0.55, 0.38, 0.23), 0.6 * smoothstep(0.38, 0.72, wear));
	float blood = smoothstep(0.66, 0.74, vn(p * 0.9 + 31.0)) * step(r, 10.0);
	col = mix(col, vec3(0.20, 0.03, 0.03), 0.55 * blood);
	ALBEDO = pow(col, vec3(1.25));
	ROUGHNESS = 0.9;
	SPECULAR = 0.2;
}
