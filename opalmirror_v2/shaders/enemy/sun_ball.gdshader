shader_type spatial;
render_mode specular_disabled;
// The Scarab Queen's ball: packed sand, split by glowing cracks. `heat` rises with every exchange of the rally until it is
// more fire than sand.
uniform float heat : hint_range(0.0, 1.0) = 0.0;
varying vec3 at;

float hash(vec3 p) {
	return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453);
}

// distance to the nearest cell border (3D Voronoi), and the cell's own number
vec2 cells(vec3 p) {
	vec3 b = floor(p);
	float d1 = 9.0;
	float d2 = 9.0;
	float id = 0.0;
	for (int x = -1; x <= 1; x++) for (int y = -1; y <= 1; y++) for (int z = -1; z <= 1; z++) {
		vec3 c = b + vec3(float(x), float(y), float(z));
		vec3 o = c + 0.15 + 0.7 * vec3(hash(c), hash(c + 17.3), hash(c + 41.9));
		float d = distance(p, o);
		if (d < d1) {
			d2 = d1;
			d1 = d;
			id = hash(c + 5.0);
		} else if (d < d2) {
			d2 = d;
		}
	}
	return vec2(d2 - d1, id);
}

void vertex() {
	at = VERTEX;
}

void fragment() {
	vec3 p = (floor(at * 26.0) + 0.5) / 26.0;       // flat pixels
	vec2 c = cells(p * 2.6);
	float grain = hash(floor(at * 26.0));
	vec3 sand = mix(vec3(0.30, 0.17, 0.07), vec3(0.78, 0.54, 0.25), clamp(0.25 + 0.5 * c.y + 0.35 * grain, 0.0, 1.0));
	float t = floor(TIME * 12.0) / 12.0;
	float wide = mix(0.05, 0.27, heat) * (0.85 + 0.3 * sin(t * 9.0 + c.y * 20.0));
	float crack = 1.0 - smoothstep(wide * 0.6, wide, c.x);
	crack = floor(crack * 3.0 + 0.5) / 3.0;
	ALBEDO = mix(sand * mix(1.0, 0.75, heat), vec3(0.2, 0.05, 0.0), crack);
	EMISSION = (mix(vec3(1.0, 0.34, 0.04), vec3(1.0, 0.85, 0.42), crack * (0.35 + 0.65 * heat)) * crack * mix(1.0, 1.5, heat)
			+ vec3(0.9, 0.28, 0.03) * heat * 0.22);
	ROUGHNESS = 1.0;
}
