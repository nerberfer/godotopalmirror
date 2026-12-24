shader_type spatial;
render_mode cull_disabled;
// The new look's ground (RuinLook.ground), mapped in world space on a flat floor: worn stones with real depth between them, under what
// has settled there. Sandstone: sand that fills the joints and buries stretches of the paving, rippled by the wind and pocked. The
// Grotto: moss in the joints and pools standing in the low places. The stones' height comes from a picture (tools/textures/paving.py),
// your eye's line is followed down to it, and each light is followed back out, so a low fire throws the stones' and ripples' shadows
// across the floor. Dunes (RuinLook._drifts, how deep they lie in the vertex colour) and slopes are all sand.

uniform sampler2D paving : filter_nearest_mipmap, repeat_enable;       // R height, G a number for each stone, B wear; 16 m
uniform sampler2D sand : source_color, filter_nearest_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise : filter_linear, repeat_enable;                // R slow, G fine
uniform sampler2D moss : source_color, filter_nearest_mipmap_anisotropic, repeat_enable;
uniform bool green = false;                                            // the Grotto's
uniform float deep = 0.11;                                             // floor level to the bottom of a joint (m)
uniform float buried = 0.4;                                            // how much of the paving lies under sand: 0 to 1
uniform vec3 stone_dark = vec3(0.1, 0.085, 0.068);
uniform vec3 stone_pale = vec3(0.25, 0.222, 0.182);
uniform vec3 sand_dark = vec3(0.31, 0.235, 0.15);
uniform vec3 sand_pale = vec3(0.47, 0.38, 0.255);
uniform vec3 moss_dark = vec3(0.3, 0.42, 0.24);
uniform vec3 moss_pale = vec3(0.62, 0.78, 0.4);
instance uniform float heap = 0.0;

const float PX = 64.0;           // pixels in a metre
const float TILE = 16.0;

varying vec3 wp;
varying vec3 wn;
varying vec2 at;                 // where the eye's line meets the ground
varying float down;              // and how far under the floor's level
varying float relief;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = MODEL_NORMAL_MATRIX * NORMAL;
}

float h1(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }

float slow(vec2 p) { return textureLod(noise, p, 0.0).r; }

float ripples(vec2 p) {
	vec2 bend = vec2(slow(p / 13.0), slow(p / 13.0 + 0.4)) - 0.5;
	float along = p.x * 0.4 + p.y * 0.92 + bend.x * 1.3 + (slow(p / vec2(4.3, 2.1)) - 0.5) * 0.22;
	float strong = smoothstep(0.3, 0.75, slow(p / 11.0 + 0.2)) * smoothstep(0.2, 0.55, slow(p / vec2(3.7, 1.6) + 0.33));
	float w = 1.0 - abs(sin(along * 12.0));
	return w * w * 0.036 * strong - smoothstep(0.56, 0.8, slow(p / 3.1 + 0.7)) * 0.022;
}

// how high what has settled lies here, from the floor's level (m)
float settled(vec2 p) {
	float n = slow(p / 27.0 + 0.13) * 0.62 + slow(p / vec2(9.0, 7.0) + 0.4) * 0.38;
	if (green) return min((n - 1.0 + buried) * 0.3, 0.02) - 0.03 + (slow(p / 1.7) - 0.5) * 0.03;
	return min((n - 1.0 + buried) * 0.42, 0.0) - 0.034 + ripples(p);
}

// how high water stands (the Grotto)
float pool(vec2 p) { return green ? min((slow(p / 21.0 + 0.57) * 0.75 + slow(p / 7.0 + 0.21) * 0.25 - 0.66) * 0.35, 0.012) - 0.045 : -1.0; }

float stones(vec2 p, float lod) { return (textureLod(paving, p / TILE, lod).r - 1.0) * deep; }

float ground(vec2 p, float lod) { return max(max(stones(p, lod), settled(p)), pool(p)); }

void fragment() {
	vec3 up = normalize(wn);
	up = up.y < 0.0 ? -up : up;
	vec3 look = normalize(wp - CAMERA_POSITION_WORLD);
	float far = length(CAMERA_POSITION_WORLD - wp);
	float lod = clamp(log2(far * 0.0021 * PX / max(-look.y, 0.12)), 0.0, 6.0);
	bool flat_ = up.y > 0.99 && heap < 0.5;
	relief = flat_ ? smoothstep(40.0, 14.0, far) : 0.0;
	vec2 p = wp.xz;
	float h = 0.0;
	if (relief > 0.0) {                                        // down the eye's line to the first thing in its way
		vec2 run = look.xz / max(-look.y, 0.06) * deep * relief;
		float was = 0.0;
		const int STEPS = 20;
		for (int i = 1; i <= STEPS; i++) {
			float t = float(i) / float(STEPS);
			float g = ground(wp.xz + run * t, lod);
			if (g >= -deep * t || i == STEPS) {
				float a = float(i - 1) / float(STEPS), b = t;
				for (int k = 0; k < 4; k++) {
					float m = (a + b) * 0.5;
					if (ground(wp.xz + run * m, lod) >= -deep * m) b = m; else a = m;
				}
				p = wp.xz + run * b;
				break;
			}
		}
	}
	p = (floor(p * PX) + 0.5) / PX;
	vec3 t = textureLod(paving, p / TILE, lod).rgb;
	float st = (t.r - 1.0) * deep, se = flat_ ? settled(p) : ripples(p);
	float grain = h1(p * 7.0);
	if (heap > 0.5 && COLOR.r - 0.07 < st + (grain - 0.5) * 0.02) discard;      // (the paving shows through where a dune runs thin)
	bool soft = !flat_ || se + (grain - 0.5) * 0.008 > st;
	h = soft ? se : st;
	at = p;
	down = h;
	float e = max(1.0 / PX, exp2(lod) / PX);
	vec2 slope;
	if (soft && !green) slope = vec2(ripples(p + vec2(e, 0.0)) - ripples(p - vec2(e, 0.0)), ripples(p + vec2(0.0, e)) - ripples(p - vec2(0.0, e))) / (2.0 * e) * 1.5;
	else slope = vec2(ground(p + vec2(e, 0.0), lod) - ground(p - vec2(e, 0.0), lod), ground(p + vec2(0.0, e), lod) - ground(p - vec2(0.0, e), lod)) / (2.0 * e);
	slope = clamp(slope, vec2(-1.6), vec2(1.6));
	float under = clamp(1.0 + h / deep, 0.0, 1.0);
	float water = flat_ ? pool(p) : -1.0;
	bool wet = water > max(se, st);
	float lum = dot(textureLod(sand, p / 4.0, lod * 0.7).rgb, vec3(0.33));
	if (soft && !green) {
		vec3 c = mix(sand_dark, sand_pale, clamp(slow(p / 6.0) * 0.6 + grain * 0.55 - 0.1, 0.0, 1.0));
		ALBEDO = c * (0.6 + lum * 1.0) * mix(0.62, 1.0, smoothstep(-0.05, 0.0, h + 0.034));
		ROUGHNESS = 0.95;
		SPECULAR = 0.2;
	} else if (wet) {
		h = water;
		down = h;
		slope = (vec2(slow(p / 1.3 + TIME * 0.006), slow(p / 1.3 + 0.5 - TIME * 0.005)) - 0.5) * 0.07;
		ALBEDO = vec3(0.012, 0.022, 0.019) + stone_dark * 0.25 * smoothstep(-0.05, 0.0, st - water);
		ROUGHNESS = 0.14;
		SPECULAR = 0.9;
	} else if (soft) {
		vec3 c = textureLod(moss, p / 2.0, lod * 0.6).rgb;
		ALBEDO = c * mix(moss_dark, moss_pale, clamp(slow(p / 5.0) * 1.3 - 0.2, 0.0, 1.0)) * (0.75 + 0.5 * grain);
		slope *= 1.4;
		ROUGHNESS = 0.9;
		SPECULAR = 0.25;
	} else {
		vec3 c = mix(stone_dark, stone_pale, t.g * 0.75 + t.b * 0.35 - 0.05) * (0.55 + t.b * 0.9);
		float dust = step(0.72, grain) * smoothstep(-0.07, 0.0, se - st);
		c = mix(c, sand_dark * 0.9, green ? 0.0 : dust);
		ALBEDO = c * mix(0.12, 1.0, smoothstep(0.1, 0.62, under));
		ROUGHNESS = mix(0.32, 0.72, fract(t.g * 7.3 + t.b * 0.6)) * (green ? 0.7 : 1.0);
		SPECULAR = 0.65 * smoothstep(0.25, 0.7, under);
	}
	vec3 n = normalize(up + vec3(-slope.x, 0.0, -slope.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
}

void light() {
	float facing = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	float lit = 1.0;
	if (relief > 0.0 && ATTENUATION > 0.0005) {                // back out towards the light: is a stone or a ripple in the way?
		vec3 to = (INV_VIEW_MATRIX * vec4(LIGHT, 0.0)).xyz;
		float side = max(length(to.xz), 0.001);
		vec2 dir = to.xz / side;
		float climb = max(to.y / side, 0.0);
		float reach = min(0.4, (0.002 - down) / max(climb, 0.04));
		for (int i = 1; i <= 6; i++) {
			float s = reach * (float(i) - 0.35) / 6.0;
			lit = min(lit, 1.0 - clamp((ground(at + dir * s, 0.0) - down - s * climb - 0.003) / 0.008, 0.0, 1.0));
		}
		lit = mix(1.0, lit, relief);
	}
	vec3 come = LIGHT_COLOR * ATTENUATION * lit * facing;
	DIFFUSE_LIGHT += come / PI;
	vec3 mid = normalize(VIEW + LIGHT);
	float a = ROUGHNESS * ROUGHNESS;
	float c = clamp(dot(NORMAL, mid), 0.0, 1.0);
	float d = c * c * (a * a - 1.0) + 1.0;
	float edge = pow(1.0 - clamp(dot(LIGHT, mid), 0.0, 1.0), 5.0);
	float shine = a * a / (PI * d * d) * mix(0.04, 1.0, edge) / max(4.0 * mix(clamp(dot(NORMAL, VIEW), 0.0, 1.0), 1.0, a * 0.5), 0.15);
	SPECULAR_LIGHT += come * min(shine, 4.0) * SPECULAR_AMOUNT;
}
