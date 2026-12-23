// The opal light beyond the last mirror: what the sky dome shows (opal_sky.gdshader) and the island's glass throws back.
float os_h(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float os_n(vec3 p) {
	vec3 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	vec2 a = i.xy + i.z * vec2(37.0, 17.0), b = a + vec2(37.0, 17.0);
	return mix(mix(mix(os_h(a), os_h(a + vec2(1, 0)), f.x), mix(os_h(a + vec2(0, 1)), os_h(a + vec2(1, 1)), f.x), f.y),
			mix(mix(os_h(b), os_h(b + vec2(1, 0)), f.x), mix(os_h(b + vec2(0, 1)), os_h(b + vec2(1, 1)), f.x), f.y), f.z);
}
float os_dith(vec2 p) {
	ivec2 i = ivec2(mod(p, 4.0));
	const float B[16] = {0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0};
	return B[i.y * 4 + i.x] / 16.0 - 0.47;
}
vec3 os_fire(float t) {
	const vec3 C[6] = {vec3(0.30, 0.72, 0.82), vec3(0.36, 0.52, 0.90), vec3(0.58, 0.42, 0.88), vec3(0.88, 0.46, 0.76),
			vec3(0.92, 0.66, 0.72), vec3(0.46, 0.80, 0.72)};
	t = fract(t) * 6.0;
	int i = int(t);
	return mix(C[i], C[(i + 1) % 6], smoothstep(0.55, 1.0, fract(t)));
}
// Colour as seen on screen, along d. Clouds of milk with fire in their folds, darkest straight down.
vec3 opal_sky(vec3 d, float time, vec2 px) {
	float dith = os_dith(px);
	vec3 q = d * vec3(1.6, 3.2, 1.6) + vec3(time * 0.012, 0.0, time * 0.008);
	float w = os_n(q * 1.3 + 4.0);
	float n = os_n(q + 1.8 * w) * 0.62 + os_n(q * 2.7 + 2.4 * w + 9.0) * 0.38;
	float milk = floor(clamp(n * 1.25 - 0.1, 0.0, 1.0) * 9.0 + dith) / 9.0;
	vec3 c = mix(vec3(0.075, 0.055, 0.17), vec3(0.25, 0.20, 0.42), milk);
	c = mix(c, vec3(0.50, 0.46, 0.68), smoothstep(0.62, 0.95, milk));
	float fold = 1.0 - abs(os_n(q * 1.7 + 3.0 * w + 21.0) * 2.0 - 1.0);
	fold = floor(smoothstep(0.62, 1.0, fold) * 5.0 + dith) / 5.0;
	c = mix(c, os_fire(w * 1.7 + d.y * 0.5 + time * 0.006), clamp(fold, 0.0, 1.0) * 0.5);
	float down = smoothstep(0.1, -0.85, d.y);
	return c * mix(1.0, 0.28, down);
}
