shader_type spatial;
render_mode cull_disabled;
// The Amethyst Caverns' stone (RuinBuilder._geode_mat): the ruins' own stone in dark plum, split open to the violet crystal
// inside, with the pale agate rings of a geode round each opening. Fight height stays mostly whole stone, so a dark enemy
// isn't lost against the crystal. Textures: tools/textures/geode.py.

uniform sampler2D stone : source_color, filter_nearest_mipmap_anisotropic, repeat_enable;
uniform sampler2D stone_n : hint_normal, filter_nearest_mipmap_anisotropic, repeat_enable;
uniform sampler2D crust : filter_nearest_mipmap, repeat_enable;
uniform sampler2D split : filter_linear, repeat_enable;
uniform vec3 tint = vec3(1.0);
uniform float sat = 0.25;
uniform bool carried = false;      // it moves: the stone is mapped on the piece itself (RuinBuilder.carried)
uniform bool shaded = false;       // the mesh's own baked shading (kit pieces, blocks)
uniform float open = 0.0;          // how much of the walls is split open (0..1)
uniform float floor_y = -1000.0;
uniform vec2 calm = vec2(0.9, 3.8);     // over the floor: whole below the first, fully as open as `open` from the second

const float REPEAT_M = 4.0;
const float PX = 64.0;             // the stone's pixels in a metre
const float RINGS = 0.1;           // how far out the agate reaches
const vec3 DEEP = vec3(0.09, 0.03, 0.2);
const vec3 BRIGHT = vec3(0.74, 0.46, 1.0);
const vec3 GLOW = vec3(0.95, 0.25, 0.85);
const vec3 AGATE[7] = {vec3(0.55, 0.42, 0.6), vec3(0.16, 0.07, 0.2), vec3(0.75, 0.62, 0.72), vec3(0.16, 0.07, 0.2),
	vec3(0.36, 0.16, 0.42), vec3(0.75, 0.62, 0.72), vec3(0.55, 0.42, 0.6)};

varying vec3 wp;
varying vec3 wn;

void vertex() {
	wp = carried ? VERTEX : (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = carried ? NORMAL : MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	vec3 n = normalize(wn);
	vec3 a = abs(n);
	vec3 w = pow(a, vec3(8.0));
	w /= w.x + w.y + w.z;
	vec2 px = vec2(wp.z, -wp.y), py = wp.xz, pz = vec2(wp.x, -wp.y);
	vec3 c = texture(stone, px / REPEAT_M).rgb * w.x + texture(stone, py / REPEAT_M).rgb * w.y + texture(stone, pz / REPEAT_M).rgb * w.z;
	vec2 nx = texture(stone_n, px / REPEAT_M).xy * 2.0 - 1.0;
	vec2 ny = texture(stone_n, py / REPEAT_M).xy * 2.0 - 1.0;
	vec2 nz = texture(stone_n, pz / REPEAT_M).xy * 2.0 - 1.0;
	vec3 bump = vec3(0.0, nx.y, nx.x) * w.x + vec3(ny.x, 0.0, -ny.y) * w.y + vec3(nz.x, nz.y, 0.0) * w.z;
	c = mix(vec3(dot(c, vec3(0.3, 0.59, 0.11))), c, sat) * tint;
	vec3 glow = vec3(0.0);
	float rough = 0.95;
	float k = 0.6;

	if (open > 0.0) {
		// the openings follow the wall round its corners: all three ways are mixed, not the nearest one picked
		vec3 s = (floor(wp * PX) + 0.5) / PX;
		vec3 r = a * a;
		float at = dot(r, vec3(textureLod(split, vec2(s.z, -s.y) / 16.0, 0.0).r, textureLod(split, s.xz / 16.0 + 0.37, 0.0).r,
				textureLod(split, vec2(s.x, -s.y) / 16.0 + 0.71, 0.0).r));
		vec2 q = a.y > max(a.x, a.z) ? py : (a.x > a.z ? px : pz);
		vec2 dx = dFdx(q), dy = dFdy(q);
		if (max(dot(dx, dx), dot(dy, dy)) > 4.0) {     // (two ways meet inside this pixel block)
			dx = vec2(0.02, 0.0);
			dy = vec2(0.0, 0.02);
		}
		float grain = textureLod(split, (floor(q * PX) + 0.5) / PX / 5.0, 0.0).g;
		float here = open * smoothstep(calm.x, calm.y, wp.y - floor_y);
		float m = here > 0.0 ? at * 0.975 + grain * 0.025 - (1.0 - here) : -1.0;
		if (m > 0.0) {
			vec2 cr = textureGrad(crust, q / REPEAT_M, dx / REPEAT_M, dy / REPEAT_M).rg;
			c = mix(DEEP, BRIGHT, cr.r * cr.r) * mix(1.25, 0.75, clamp(m * 4.0, 0.0, 1.0));
			glow = BRIGHT * cr.r * cr.r * 0.07 + GLOW * cr.g * cr.g * 0.6 * (0.35 + 0.65 * clamp(m * 5.0, 0.0, 1.0));
			rough = 0.45;
			k = 0.0;
		} else if (m > -RINGS) {
			c = AGATE[clamp(int((m + RINGS) / RINGS * 7.0), 0, 6)];
			rough = 0.6;
			k = 0.1;
		}
	}
	if (shaded) {
		c *= COLOR.rgb;
	}
	ALBEDO = c;
	EMISSION = glow;
	ROUGHNESS = rough;
	vec3 nn = normalize(n + bump * k);
	if (carried) {
		nn = MODEL_NORMAL_MATRIX * nn;
	}
	NORMAL = normalize((VIEW_MATRIX * vec4(nn, 0.0)).xyz);
}
