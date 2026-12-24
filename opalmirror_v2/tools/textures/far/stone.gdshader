shader_type spatial;
render_mode cull_disabled;
// mock stone: triplanar, moss on what faces up, wet near a waterline, ripples of light thrown up from water
uniform sampler2D stone : source_color, filter_nearest_mipmap_anisotropic, repeat_enable;
uniform sampler2D stone_n : hint_normal, filter_nearest_mipmap_anisotropic, repeat_enable;
uniform sampler2D moss_t : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D noise : filter_linear, repeat_enable;
uniform vec3 tint = vec3(1.0);
uniform float sat = 1.0;
uniform float rep = 4.0;
uniform float bump = 0.7;
uniform float rough = 0.9;
uniform float moss = 0.0;
uniform vec3 moss_c = vec3(0.5, 0.7, 0.3);
uniform float water = -1000.0;
uniform vec3 caustic = vec3(0.0);
uniform float crust = 0.0;            // crystal showing through
uniform vec3 crust_c = vec3(0.5, 0.25, 0.9);
varying vec3 wp; varying vec3 wn;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; wn = MODEL_NORMAL_MATRIX * NORMAL; }
void fragment() {
	vec3 n = normalize(wn); if (!FRONT_FACING) n = -n;
	vec3 w = pow(abs(n), vec3(8.0)); w /= w.x + w.y + w.z;
	vec2 px = vec2(wp.z, -wp.y), py = wp.xz, pz = vec2(wp.x, -wp.y);
	vec3 c = texture(stone, px / rep).rgb * w.x + texture(stone, py / rep).rgb * w.y + texture(stone, pz / rep).rgb * w.z;
	vec2 nx = texture(stone_n, px / rep).xy * 2.0 - 1.0, ny = texture(stone_n, py / rep).xy * 2.0 - 1.0, nz = texture(stone_n, pz / rep).xy * 2.0 - 1.0;
	vec3 b = vec3(0.0, nx.y, nx.x) * w.x + vec3(ny.x, 0.0, -ny.y) * w.y + vec3(nz.x, nz.y, 0.0) * w.z;
	c = mix(vec3(dot(c, vec3(0.3, 0.59, 0.11))), c, sat) * tint * COLOR.rgb;
	float ro = rough;
	vec2 q = (floor((w.y > 0.5 ? py : (w.x > w.z ? px : pz)) * 32.0) + 0.5) / 32.0;
	float s = texture(noise, q / 11.0).r * 0.6 + texture(noise, q / 2.3).g * 0.4;
	if (moss > 0.0) {
		float m = moss * (0.35 + 0.8 * max(n.y, 0.0)) + s - 1.0;
		if (m > 0.0) { c = texture(moss_t, q / 2.0).rgb * moss_c * (0.6 + 0.8 * texture(noise, q / 1.7).g); ro = 0.95; }
	}
	float up = wp.y - water;
	if (up < 1.2) { float k = smoothstep(1.2 , 0.1, up + s * 0.8); c *= mix(1.0, 0.45, k); ro = mix(ro, 0.25, k); }
	vec3 e = vec3(0.0);
	if (crust > 0.0) {
		float k = crust + texture(noise, q / 23.0).r - 1.0;
		if (k > 0.0) { float f = texture(noise, q / 1.9).g; c = crust_c * (0.15 + f * f); e = crust_c * f * f * 0.12; ro = 0.35; }
	}
	if (dot(caustic, caustic) > 0.0) {
		vec2 p = wp.xz + n.xz * wp.y * 0.7 + vec2(0.0, wp.y * 0.6);
		p = (floor(p * 24.0) + 0.5) / 24.0;
		float a = texture(noise, p / 5.0).r, d = texture(noise, p / 3.9 + 0.4).r, a2 = texture(noise, p / 3.1 + 0.7).r;
		float l = (1.0 - smoothstep(0.0, 0.09, abs(a - d))) * 0.7 + (1.0 - smoothstep(0.0, 0.07, abs(a - a2))) * 0.5;
		e += c * caustic * l * smoothstep(9.0, 0.5, up) * (0.4 + 0.6 * max(-n.y, 0.0));
	}
	ALBEDO = c; EMISSION = e; ROUGHNESS = ro; SPECULAR = 0.4;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(n + b * bump), 0.0)).xyz);
}
