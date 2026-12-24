shader_type spatial;
render_mode cull_disabled;
// rough wet stone with moss on what faces up; mapped in the world. INSTANCE_CUSTOM unused; COLOR.r shade
uniform sampler2D stone : source_color, filter_nearest_mipmap_anisotropic, repeat_enable;
uniform sampler2D stone_n : hint_normal, filter_nearest_mipmap_anisotropic, repeat_enable;
uniform sampler2D moss_t : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D noise : filter_linear, repeat_enable;
uniform vec3 tint = vec3(1.0);
uniform float rep = 3.0;
uniform float bump = 1.0;
uniform float moss = 0.55;            // on what faces up
uniform float moss_wall = 0.12;       // and on the sides
uniform vec3 moss_c = vec3(0.42, 0.52, 0.28);
uniform float wet = 0.6;
uniform float water = -1000.0;
varying vec3 wp; varying vec3 wn;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; wn = MODEL_NORMAL_MATRIX * NORMAL; }
void fragment() {
	vec3 n = normalize(wn); if (!FRONT_FACING) n = -n;
	vec3 w = pow(abs(n), vec3(6.0)); w /= w.x + w.y + w.z;
	vec2 px = vec2(wp.z, -wp.y), py = wp.xz, pz = vec2(wp.x, -wp.y);
	vec3 c = texture(stone, px / rep).rgb * w.x + texture(stone, py / rep).rgb * w.y + texture(stone, pz / rep).rgb * w.z;
	vec2 nx = texture(stone_n, px / rep).xy * 2.0 - 1.0, ny = texture(stone_n, py / rep).xy * 2.0 - 1.0, nz = texture(stone_n, pz / rep).xy * 2.0 - 1.0;
	vec3 b = vec3(0.0, nx.y, nx.x) * w.x + vec3(ny.x, 0.0, -ny.y) * w.y + vec3(nz.x, nz.y, 0.0) * w.z;
	float l = dot(c, vec3(0.33));
	vec2 q = (floor((w.y > 0.5 ? py : (w.x > w.z ? px : pz)) * 48.0) + 0.5) / 48.0;
	vec4 a = texture(noise, q / 7.0), f = texture(noise, q / 4.3), g = texture(noise, q / 3.1 + 0.4);
	c = mix(vec3(l), c, 0.4) * tint * (0.45 + 1.1 * a.r) * (0.75 + 0.5 * f.g);
	c = mix(c, c * vec3(1.5, 0.85, 0.55), smoothstep(0.62, 0.75, texture(noise, q / 3.7 + 0.21).r) * 0.7);      // rust runs down it
	float ro = mix(0.85, 0.3, wet * smoothstep(0.35, 0.6, a.g + f.r * 0.3));
	b += (vec3(f.g, g.g, texture(noise, q / 4.3 + 0.5).g) - 0.5) * 0.9;
	float up = clamp(n.y + (f.g - 0.5) * 0.3, 0.0, 1.0);
	float m = mix(moss_wall, moss, smoothstep(0.3, 0.75, up)) + texture(noise, q / 4.1 + 0.6).r * 0.75 + g.g * 0.3 - 0.95;
	if (m > 0.0) {
		vec3 mt = texture(moss_t, q / 1.6).rgb;
		c = mt * moss_c * 0.85 * (0.45 + 1.0 * texture(noise, q / 2.7).r) * mix(0.55, 1.0, smoothstep(0.0, 0.08, m));
		ro = 0.8; b = (vec3(g.g, f.g, texture(noise, q / 3.1).g) - 0.5) * 1.6;
	}
	float hi = wp.y - water;
	if (hi < 0.6) { c *= mix(0.4, 1.0, smoothstep(0.0, 0.6, hi)); ro = min(ro, 0.35); }
	ALBEDO = c * COLOR.rgb; ROUGHNESS = ro; SPECULAR = 0.55;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(n + b * bump * 0.55), 0.0)).xyz);
}
