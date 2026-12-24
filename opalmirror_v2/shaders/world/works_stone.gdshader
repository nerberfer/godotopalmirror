shader_type spatial;
render_mode cull_disabled;
// The waterworks' rough wet stone (RuinWorks), with moss on what faces up; mapped in the world. COLOR.r: how light a stone is; a: 0 for one
// laid by itself (RuinWorks.commit), dark round its edges where it meets the next.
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
uniform bool carried = false;          // mapped on the piece: it moves
varying vec3 wp;
varying vec3 wn;
varying vec3 facing;
varying vec3 on;                       // where on its own stone (1 m each way)

void vertex() {
	mat3 m = mat3(MODEL_MATRIX);        // (stones are stretched to their size: a normal goes by the stretch's inverse)
	facing = m * (NORMAL / vec3(dot(m[0], m[0]), dot(m[1], m[1]), dot(m[2], m[2])));
	on = VERTEX;
	wp = carried ? VERTEX : (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = carried ? NORMAL : facing;
}

void fragment() {
	vec3 n = normalize(wn) * (FRONT_FACING ? 1.0 : -1.0);
	vec3 w = pow(abs(n), vec3(6.0));
	w /= w.x + w.y + w.z;
	vec2 px = vec2(wp.z, -wp.y), py = wp.xz, pz = vec2(wp.x, -wp.y);
	vec3 c = texture(stone, px / rep).rgb * w.x + texture(stone, py / rep).rgb * w.y + texture(stone, pz / rep).rgb * w.z;
	vec2 nx = texture(stone_n, px / rep).xy * 2.0 - 1.0, ny = texture(stone_n, py / rep).xy * 2.0 - 1.0, nz = texture(stone_n, pz / rep).xy * 2.0 - 1.0;
	vec3 b = vec3(0.0, nx.y, nx.x) * w.x + vec3(ny.x, 0.0, -ny.y) * w.y + vec3(nz.x, nz.y, 0.0) * w.z;
	float l = dot(c, vec3(0.33));
	vec2 q = (floor((w.y > 0.5 ? py : (w.x > w.z ? px : pz)) * 48.0) + 0.5) / 48.0;
	vec4 a = texture(noise, q / 7.0), f = texture(noise, q / 4.3), g = texture(noise, q / 3.1 + 0.4);
	c = mix(vec3(l), c, 0.22) * tint * (0.45 + 1.1 * a.r) * (0.75 + 0.5 * f.g);
	c = mix(c, c * vec3(1.5, 0.85, 0.55), smoothstep(0.72, 0.85, texture(noise, q / 3.7 + 0.21).r) * 0.7);      // rust runs down it
	float ro = mix(0.85, 0.3, wet * smoothstep(0.35, 0.6, a.g + f.r * 0.3));
	b += (vec3(f.g, g.g, texture(noise, q / 4.3 + 0.5).g) - 0.5) * 0.9;
	float up = clamp(n.y + (f.g - 0.5) * 0.3, 0.0, 1.0);
	float m = mix(moss_wall, moss, smoothstep(0.3, 0.75, up)) + texture(noise, q / 4.1 + 0.6).r * 0.75 + g.g * 0.3 - 0.95;
	if (m > 0.0) {
		vec3 mt = texture(moss_t, q / 1.6).rgb;
		c = mt * moss_c * 0.85 * (0.45 + 1.0 * texture(noise, q / 2.7).r) * mix(0.55, 1.0, smoothstep(0.0, 0.08, m));
		ro = 0.8;
		b = (vec3(g.g, f.g, texture(noise, q / 3.1).g) - 0.5) * 1.6;
	}
	if (COLOR.a < 0.5) {
		vec3 e = abs(on) * 2.0;
		float mid = e.x + e.y + e.z - max(e.x, max(e.y, e.z)) - min(e.x, min(e.y, e.z));      // (1 on any edge)
		float gap = smoothstep(0.8, 1.02, mid + (f.g - 0.5) * 0.1);
		c *= 1.0 - 0.8 * gap;
		ro = mix(ro, 0.95, gap);
	}
	ALBEDO = c * COLOR.rgb;
	ROUGHNESS = ro;
	SPECULAR = 0.55;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(normalize(facing) * (FRONT_FACING ? 1.0 : -1.0) + b * bump * 0.55), 0.0)).xyz);
}
