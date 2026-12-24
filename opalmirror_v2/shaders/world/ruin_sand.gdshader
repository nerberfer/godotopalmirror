shader_type spatial;
render_mode cull_disabled;
// The sandstone floors (RuinLook), mapped in world space: worn flagstones with sand blown over them in patches and lying in their
// joints. The sand is the photo's colours pulled to two golds, with wind ripples worked out from two noise lookups and fading to
// flat with distance; heaps (RuinLook._drifts, their depth in the vertex colour) and slopes are all sand. The flags are laid in rows of uneven stones, each a little
// tilted, some worn smooth enough to shine.

uniform sampler2D sand : source_color, filter_nearest_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise : filter_linear, repeat_enable;      // R slow, G fine

uniform sampler2D stone : source_color, filter_nearest_mipmap_anisotropic, repeat_enable;
instance uniform float heap = 0.0;

const float PX = 64.0;          // pixels in a metre
const vec2 FLAG = vec2(1.55, 0.85);

varying vec3 wp;
varying vec3 wn;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = MODEL_NORMAL_MATRIX * NORMAL;
}

float ripple(vec2 p) {
	vec2 bend = vec2(textureLod(noise, p / 16.0, 0.0).r, textureLod(noise, p / 16.0 + 0.4, 0.0).r) - 0.5;
	float along = p.x * 0.8 + p.y * 0.45 + bend.x * 2.6;
	float strong = smoothstep(0.15, 0.7, textureLod(noise, p / 16.0 + 0.2, 0.0).r);
	return (1.0 - abs(sin(along * 19.0))) * 0.02 * strong + textureLod(noise, p / 5.0, 0.0).g * 0.012;
}

float h1(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }

// the flag at p: a number of its own, and how far its nearest edge is in metres
vec2 flag(vec2 p) {
	float row = floor(p.y / FLAG.y);
	float u = p.x / FLAG.x + h1(vec2(row, 7.0)) * 9.0;
	float i = floor(u);
	float a = i + (h1(vec2(i, row)) - 0.5) * 0.6, b = i + 1.0 + (h1(vec2(i + 1.0, row)) - 0.5) * 0.6;
	if (u < a) { b = a; i -= 1.0; a = i + (h1(vec2(i, row)) - 0.5) * 0.6; }
	else if (u > b) { a = b; i += 1.0; b = i + 1.0 + (h1(vec2(i + 1.0, row)) - 0.5) * 0.6; }
	float v = fract(p.y / FLAG.y);
	return vec2(h1(vec2(i, row) + 3.7), min(min(u - a, b - u) * FLAG.x, min(v, 1.0 - v) * FLAG.y));
}

void fragment() {
	vec2 p = (floor(wp.xz * PX) + 0.5) / PX;
	vec3 up = normalize(wn);
	up = up.y < 0.0 ? -up : up;
	float far = length(CAMERA_POSITION_WORLD - wp);
	// how deep the sand lies
	float slow = textureLod(noise, p / 26.0 + 0.13, 0.0).r, fine = textureLod(noise, p / vec2(9.0, 5.0) + 0.4, 0.0).r;
	float deep = slow * 0.65 + fine * 0.35 - 0.62 + max(heap, step(up.y, 0.99));
	vec2 f = flag(p);
	float grain = h1(p * 7.0);
	float joint = smoothstep(0.034, 0.016, f.y + (h1(floor(p * 9.0)) - 0.5) * 0.016);
	if (heap > 0.5 && COLOR.r < 0.012 + 0.05 * grain * fine) discard;
	bool sandy = deep + (grain - 0.5) * 0.05 > 0.0;
	const float STEP = 1.0 / 40.0;
	float h = ripple(p);
	vec2 slope = vec2(ripple(p + vec2(STEP, 0.0)) - h, ripple(p + vec2(0.0, STEP)) - h) / STEP;
	slope *= mix(0.35, 1.0, smoothstep(26.0, 8.0, far));
	float lum = dot(texture(sand, wp.xz / 4.0).rgb, vec3(0.33));
	if (sandy) {
		vec3 c = mix(vec3(0.5, 0.4, 0.27), vec3(0.72, 0.61, 0.44), textureLod(noise, p / 4.0, 0.0).g);
		ALBEDO = c * (0.55 + lum * 1.1) * (1.0 - 0.25 * step(h, 0.012));     // (darker in the ripples' troughs)
		ROUGHNESS = 0.95;
	} else {
		float face = dot(texture(stone, wp.xz / 3.0 + f.x * 3.0).rgb, vec3(0.33));
		vec3 c = mix(vec3(0.095, 0.085, 0.068), vec3(0.25, 0.225, 0.18), f.x) * (0.35 + face * 1.9);
		c = mix(c, vec3(0.42, 0.31, 0.19) * (0.5 + lum * 0.7), step(0.75, grain) * smoothstep(-0.12, 0.0, deep));      // (loose grains)
		ALBEDO = mix(c, vec3(0.012, 0.009, 0.007), joint);
		slope = (vec2(h1(f.xx + 1.3), h1(f.xx + 5.1)) - 0.5) * 0.1 + (vec2(face, lum) - 0.4) * 0.12;
		ROUGHNESS = mix(mix(0.42, 0.85, h1(f.xx + 9.0)), 1.0, joint);
		SPECULAR = 0.6 * (1.0 - joint);
	}
	vec3 n = normalize(up + vec3(-slope.x, 0.0, -slope.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
}
