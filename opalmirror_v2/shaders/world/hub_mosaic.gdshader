shader_type spatial;
render_mode cull_back;
// The hall's floor picture (HubDecor): the opal mirror's eye in a sun of twelve rays, laid in small stones in rings, many
// worn away to the sand under them. UV 0..1 across a square `wide` m on a side.
uniform float wide = 17.0;
const float PX = 32.0;            // pixels a metre

float h1(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float vn(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h1(i), h1(i + vec2(1, 0)), f.x), mix(h1(i + vec2(0, 1)), h1(i + vec2(1, 1)), f.x), f.y); }

void fragment() {
	vec2 p = (floor((UV - 0.5) * wide * PX) + 0.5) / PX;
	float r = length(p);
	float ring = floor(r / 0.17);
	float many = max(6.0, floor(6.2832 * (ring + 0.5)));
	float a = atan(p.x, -p.y) / 6.2832 + 0.5 + mod(ring, 2.0) * 0.5 / many;
	float cell = floor(a * many);
	vec2 id = vec2(ring, mod(cell, many));
	vec2 in_cell = vec2(fract(r / 0.17) * 0.17, fract(a * many) * 0.17);
	if (r > wide * 0.5) discard;
	// each small stone takes one colour, from where its middle lies
	float mr = (ring + 0.5) * 0.17;
	float ma = (cell + 0.5) / many - mod(ring, 2.0) * 0.5 / many;
	float ray = abs(fract(ma * 12.0 + 0.5) - 0.5) * 2.0;       // 0 on a ray's line, 1 between two
	vec3 sand = vec3(0.60, 0.44, 0.29);
	vec3 dark = vec3(0.17, 0.12, 0.14);
	vec3 red = vec3(0.46, 0.15, 0.11);
	vec3 gold = vec3(0.80, 0.55, 0.20);
	vec3 teal = vec3(0.13, 0.42, 0.45);
	vec3 ice = vec3(0.50, 0.74, 0.76);
	vec3 col = sand;
	if (mr < 0.7) col = dark;
	else if (mr < 1.5) col = mix(teal, ice, step(0.5, h1(id + 3.0)));
	else if (mr < 1.75) col = gold;
	else if (mr < 2.1) col = dark;
	else if (mr < 6.0) {
		float w = 1.0 - (mr - 2.1) / 3.9;                      // the rays narrow outward
		col = ray < w * 0.8 ? (ray < w * 0.36 ? gold : red) : sand;
	}
	else if (mr < 6.25) col = dark;
	else if (mr < 7.3) {
		float zig = abs(fract(ma * 36.0) - 0.5) * 2.0;
		col = zig > (mr - 6.25) / 1.05 ? teal : sand;
	}
	else if (mr < 7.55) col = dark;
	else if (mr < 8.1) col = mod(cell, 4.0) < 2.0 ? red : gold;
	col *= 0.78 + 0.4 * h1(id + 11.0);
	// worn: whole stones gone in patches, more toward the edge and where feet go
	float wear = vn(p * 0.7 + 4.0) * 0.65 + vn(p * 2.3) * 0.35;
	if (wear + h1(id) * 0.22 > 0.80 - 0.10 * smoothstep(5.0, 8.4, mr)) discard;
	float gap = min(min(in_cell.x, 0.17 - in_cell.x), min(in_cell.y, 0.17 - in_cell.y));
	if (gap < 0.014) col = vec3(0.24, 0.17, 0.12);
	col = mix(col, vec3(0.62, 0.43, 0.26), 0.45 * smoothstep(0.35, 0.75, wear));      // sand over it
	ALBEDO = pow(col, vec3(1.25));
	ROUGHNESS = mix(0.55, 0.95, wear);
	SPECULAR = 0.25;
}
