shader_type spatial;
render_mode cull_disabled;
// The Grotto's stone (RuinBuilder._green_mat): the ruins' own stone, mapped in world space as everywhere else, with moss
// lying on it and creepers up its walls. The growth is textures too (tools/textures/growth.py), so it costs a few samples
// a pixel and no noise is worked out here.

uniform sampler2D stone : source_color, filter_nearest_mipmap_anisotropic, repeat_enable;
uniform sampler2D stone_n : hint_normal, filter_nearest_mipmap_anisotropic, repeat_enable;
uniform sampler2D moss : source_color, filter_nearest_mipmap_anisotropic, repeat_enable;
uniform sampler2D creeper : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D patches : filter_linear, repeat_enable;     // R moss patches, G their edge, B where creepers grow
uniform vec3 tint = vec3(1.0);
uniform float sat = 1.0;
uniform bool carried = false;      // it moves: the stone is mapped on the piece itself (RuinBuilder.carried)
uniform bool shaded = false;       // the mesh's own baked shading (kit pieces, blocks)
// how much of the stone moss covers (0..1): what faces up, a wall at its foot, a wall above that
uniform float moss_up = 0.5;
uniform float moss_foot = 0.5;
uniform float moss_wall = 0.05;
uniform float moss_rise = 4.0;     // metres from the foot to the thin part
uniform float floor_y = 0.0;
uniform float creep = 0.0;         // how much of the walls creepers reach (0 none)

const float REPEAT_M = 4.0;
const float PX = 64.0;             // the stone's pixels in a metre

varying vec3 wp;
varying vec3 wn;

void vertex() {
	wp = carried ? VERTEX : (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = carried ? NORMAL : MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	vec3 n = normalize(wn);
	vec3 w = pow(abs(n), vec3(8.0));
	w /= w.x + w.y + w.z;
	vec2 px = vec2(wp.z, -wp.y), py = wp.xz, pz = vec2(wp.x, -wp.y);
	vec3 c = texture(stone, px / REPEAT_M).rgb * w.x + texture(stone, py / REPEAT_M).rgb * w.y + texture(stone, pz / REPEAT_M).rgb * w.z;
	vec2 nx = texture(stone_n, px / REPEAT_M).xy * 2.0 - 1.0;
	vec2 ny = texture(stone_n, py / REPEAT_M).xy * 2.0 - 1.0;
	vec2 nz = texture(stone_n, pz / REPEAT_M).xy * 2.0 - 1.0;
	vec3 bump = vec3(0.0, nx.y, nx.x) * w.x + vec3(ny.x, 0.0, -ny.y) * w.y + vec3(nz.x, nz.y, 0.0) * w.z;
	float lum = dot(c, vec3(0.3, 0.59, 0.11));
	c = mix(vec3(lum), c, sat) * tint;

	// the growth lies on whichever way the stone mostly faces
	vec3 a = abs(n);
	bool level = a.y > max(a.x, a.z);
	vec2 q = level ? py : (a.x > a.z ? px : pz);
	vec2 dx = dFdx(q), dy = dFdy(q);
	if (max(dot(dx, dx), dot(dy, dy)) > 4.0) {     // (two ways meet inside this pixel block)
		dx = vec2(0.02, 0.0);
		dy = vec2(0.0, 0.02);
	}
	vec2 s = (floor(q * PX) + 0.5) / PX;
	vec3 where = textureLod(patches, s / 16.0, 0.0).rgb;
	float ragged = textureLod(patches, s / 5.3, 0.0).g;
	float up = clamp(n.y, 0.0, 1.0);
	float rise = clamp(1.0 - (wp.y - floor_y) / moss_rise, 0.0, 1.0);
	float cover = mix(mix(moss_wall, moss_foot, rise * rise), moss_up, smoothstep(0.35, 0.8, up));
	cover *= step(-0.5, n.y);                       // (nothing on what faces down)
	// it starts in the dark joints
	float m = where.r * 0.6 + ragged * 0.4 + (lum - 0.16) * 0.7;
	float on = step(m, 0.12 + cover * 0.76) * step(0.001, cover);
	float edge = on * step(0.085 + cover * 0.76, m);
	vec3 mc = textureGrad(moss, q / REPEAT_M, dx / REPEAT_M, dy / REPEAT_M).rgb;
	c = mix(c, mc * mix(1.0, 0.62, edge), on);
	vec3 nn = normalize(n + bump * mix(0.6, 0.12, on));

	if (creep > 0.0 && !level) {
		vec4 cr = textureGrad(creeper, q / 8.0, dx / 8.0, dy / 8.0);
		float thick = clamp((creep - where.b) * 3.0 + 0.4, 0.0, 1.0);
		if (cr.a > 0.08 && cr.a < thick) {
			c = cr.rgb;
			nn = n;
		}
	}
	if (shaded) {
		c *= COLOR.rgb;
	}
	ALBEDO = c;
	ROUGHNESS = 0.95;
	if (carried) {
		nn = MODEL_NORMAL_MATRIX * nn;
	}
	NORMAL = normalize((VIEW_MATRIX * vec4(nn, 0.0)).xyz);
}
