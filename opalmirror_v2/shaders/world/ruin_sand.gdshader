shader_type spatial;
render_mode cull_disabled;
// The sandstone floors' sand (RuinLook), mapped in world space: the sand photo's colours pulled to two golds, with wind ripples
// worked out from two noise lookups and fading to flat with distance.

uniform sampler2D sand : source_color, filter_nearest_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise : filter_linear, repeat_enable;      // R slow, G fine

const float PX = 64.0;          // pixels in a metre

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

void fragment() {
	vec2 p = (floor(wp.xz * PX) + 0.5) / PX;
	const float STEP = 1.0 / 40.0;
	float h = ripple(p);
	vec2 slope = vec2(ripple(p + vec2(STEP, 0.0)) - h, ripple(p + vec2(0.0, STEP)) - h) / STEP;
	slope *= mix(0.35, 1.0, smoothstep(26.0, 8.0, length(CAMERA_POSITION_WORLD - wp)));
	vec3 n = normalize(wn);
	n = normalize((n.y < 0.0 ? -n : n) + vec3(-slope.x, 0.0, -slope.y));
	float lum = dot(texture(sand, wp.xz / 4.0).rgb, vec3(0.33));
	vec3 c = mix(vec3(0.5, 0.36, 0.21), vec3(0.72, 0.55, 0.35), textureLod(noise, p / 4.0, 0.0).g);
	ALBEDO = c * (0.55 + lum * 1.1) * (1.0 - 0.25 * step(h, 0.012));     // (darker in the ripples' troughs)
	ROUGHNESS = 0.95;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
}
