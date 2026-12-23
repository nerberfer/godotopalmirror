shader_type spatial;
// The Opalbuster boss's crystal (opal_pillar.gd): dark amethyst you can see into, lit from its root like the crystals on his back.
// Drawn from its UVs (tools/models/opal_pillar.py): u = 4 x face + metres across it, v = metres up, u 2 off = a bevelled edge,
// v under -5 = a broken face. When it is about to fire, light climbs its veins to the height of the shot and burns there.
uniform float charge = 0.0;          // 0 .. 1: it fires
uniform float band = 1.7;            // m up: where the light goes ...
uniform float tall = 0.17;           // ... and how far it spreads each way
uniform float heat = 0.0;            // all of it glowing (it has just come up, or broken)
uniform float worn = 0.0;            // kicked: it has split along its veins
uniform vec3 pink : source_color = vec3(1.0, 0.42, 0.76);

const float TEXELS = 26.0;           // a metre
const vec3 SHADES[7] = {vec3(0.035, 0.012, 0.065), vec3(0.075, 0.025, 0.125), vec3(0.14, 0.05, 0.215), vec3(0.24, 0.095, 0.33),
		vec3(0.38, 0.18, 0.49), vec3(0.58, 0.36, 0.70), vec3(0.86, 0.70, 0.94)};

varying vec3 mn;
varying vec3 to_eye;

float h1(float x) { return fract(sin(x * 127.1 + 3.7) * 43758.5453); }
vec2 h2(vec2 p) { return fract(sin(vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)))) * 43758.5453); }

float bayer(vec2 p) {
	ivec2 i = ivec2(mod(p, 4.0));
	const float B[16] = {0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0};
	return B[i.y * 4 + i.x] / 16.0 - 0.47;
}

// Slanting planes inside it: each darkens or pales one side of a line.
float planes(vec2 p, float id) {
	float s = 0.0;
	for (int i = 0; i < 4; i++) {
		float k = id * 7.0 + float(i);
		float slope = mix(-1.7, 1.7, h1(k));
		float every = mix(1.6, 3.4, h1(k + 40.0));
		float d = fract((p.y - slope * p.x) / every + h1(k + 80.0));
		s += step(d, mix(0.12, 0.42, h1(k + 120.0))) * (h1(k + 160.0) < 0.5 ? -0.8 : 0.9);
	}
	return s;
}

// The nearest border between cells, long ones up the crystal: its veins.
float vein(vec2 p) {
	p *= vec2(2.3, 1.15);
	vec2 g = floor(p), f = fract(p);
	float a = 9.0, b = 9.0;
	for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
		vec2 o = vec2(float(x), float(y));
		float d = length(o + h2(g + o) - f);
		if (d < a) { b = a; a = d; } else if (d < b) { b = d; }
	}
	return b - a;
}

void vertex() {
	mn = NORMAL;
	to_eye = (inverse(MODEL_MATRIX) * vec4(INV_VIEW_MATRIX[3].xyz, 1.0)).xyz - VERTEX;
}

void fragment() {
	bool broken = UV.y < -5.0;
	float face = floor(UV.x / 4.0 + 0.5);
	float across = UV.x - 4.0 * face;
	bool edge = !broken && abs(across) > 1.4;
	vec2 at = (floor(vec2(across, UV.y) * TEXELS) + 0.5) / TEXELS;
	vec2 px = floor(vec2(across, UV.y) * TEXELS);
	// how the inside slides as you walk past
	vec3 n = normalize(mn);
	vec3 t = normalize(cross(vec3(0.0, 1.0, 0.001), n));
	vec3 b = cross(n, t);
	vec3 v = normalize(to_eye);
	vec2 slip = -vec2(dot(v, t), dot(v, b)) / max(dot(v, n), 0.45);
	vec2 in1 = (floor((at + slip * 0.22) * TEXELS) + 0.5) / TEXELS;
	vec2 in2 = (floor((at + slip * 0.65) * TEXELS) + 0.5) / TEXELS;
	float dith = bayer(px);
	float up = at.y;

	float level = 2.5 + 0.5 * h1(face + 9.0) + 0.6 * planes(in1, face) + 0.45 * planes(in2 * 0.8, face + 31.0);
	level += (h1(floor(across * TEXELS / 2.0) + face * 50.0) < 0.16 ? 0.55 : 0.0);        // growth lines
	level += 1.3 * smoothstep(3.6, 6.8, up);                                             // paler to the tip
	level += 0.7 * dith;
	if (edge) {
		level = 4.6 + 1.2 * h1(floor(up * 7.0) + face) - 0.8 * h1(floor(up * 23.0)) + dith;
	}
	if (broken) {
		level = 3.3 + 1.1 * planes(at * 1.6, 77.0) + 0.9 * dith;
	}
	vec3 c = SHADES[int(clamp(floor(level + 0.5), 0.0, 6.0))];

	// light: from its root, and up its veins when it charges
	float crack = vein(in1 + vec2(face * 13.0, 0.0));
	float ragged = 0.35 * h1(floor(across * 9.0) + face * 11.0) + 0.2 * h1(floor(across * TEXELS) + face);
	float root = 1.0 - (up + ragged) / 1.15;
	float glow = root * 0.95;
	float line = 1.0 - smoothstep(0.03, 0.10, crack);
	glow = max(glow, line * smoothstep(2.6, 0.2, up) * 0.62);
	float run = smoothstep(0.0, 0.7, charge);
	float reach = mix(0.0, band + tall, run);                           // how high the light has climbed
	glow = max(glow, line * run * (1.0 - smoothstep(reach - 0.25, reach + 0.1, up)) * 1.15);
	float off = abs(up - band) - tall;                                  // the height it will fire from
	float here = 1.0 - smoothstep(-0.03, 0.26 * (0.5 + ragged), off);
	float gather = smoothstep(0.3, 1.0, charge);
	glow = max(glow, here * gather * (0.55 + 0.6 * line + 0.55 * gather * step(off, 0.0)));
	glow = max(glow, heat * (0.3 + 0.9 * line));
	if (worn > 0.01) {                                                  // wide open splits, white at their heart
		glow = max(glow, (1.0 - smoothstep(0.0, 0.05 + 0.22 * worn, crack)) * 1.25);
	}
	if (broken) {
		glow = heat * (0.45 + 0.16 * planes(at * 1.6, 77.0));
	}
	if (edge) {
		glow *= 0.8;
	}
	glow = floor(clamp(glow + dith * 0.22, 0.0, 1.6) * 6.0) / 6.0;
	vec3 lit = mix(mix(vec3(0.28, 0.03, 0.22), pink, smoothstep(0.15, 0.75, glow)), vec3(1.0, 0.93, 0.98), smoothstep(0.8, 1.3, glow));
	float g = clamp(glow * 1.7, 0.0, 1.0);
	// a clear stone's rim catches light
	float rim = pow(1.0 - clamp(dot(v, n), 0.0, 1.0), 3.0);
	c += vec3(0.10, 0.045, 0.14) * floor(rim * 4.0) / 4.0;
	ALBEDO = mix(c, lit * 0.6, g);
	EMISSION = mix(c * 0.5, lit * (0.55 + 0.75 * glow), g);
	ROUGHNESS = 0.8;
	SPECULAR = 0.1;                        // (a torch laid a brown sheen over a whole face)
}
