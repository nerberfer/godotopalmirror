shader_type spatial;
render_mode cull_disabled;
// The dune bowl's floor: the room's own ground, sliding in to the middle at the speed that carries you (SandPull.speed).
// UV = metres from the middle. Two copies of the ground flow half a cycle apart and fade over each other, so neither
// ever stretches far; ripples and runnels travel with it.
uniform sampler2D ground : source_color, filter_nearest_mipmap_anisotropic, repeat_enable;
uniform sampler2D ground_n : hint_normal, filter_nearest_mipmap_anisotropic, repeat_enable;
uniform float repeat_m = 4.0;
uniform float shade = 0.95;
uniform float pull = 1.6;
uniform float hole = 2.2;
uniform float lip = 0.6;
uniform float full = 5.0;
uniform float reach = 16.0;
uniform float ease = 1.8;
const float CYCLE = 2.4;          // s
const float PX = 32.0;            // the ripples' pixels a metre

float h1(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float vn(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h1(i), h1(i + vec2(1, 0)), f.x), mix(h1(i + vec2(0, 1)), h1(i + vec2(1, 1)), f.x), f.y); }

// how lit the sand is at q: short soft ripples across the flow, in patches, and thin runnels along it
float relief(vec2 q) {
	q = floor(q * PX) / PX;
	float l = length(q);
	float s = fract((l + (vn(q * 0.45) - 0.5) * 1.5 + (vn(q * 1.6 + 9.0) - 0.5) * 0.4) / 0.62);
	float crest = smoothstep(0.0, 0.65, s) - smoothstep(0.72, 1.0, s) - 0.55;
	float run = vn(q / max(l, 0.01) * 26.0 + vec2(l * 0.22)) + vn(q / max(l, 0.01) * 61.0 - vec2(l * 0.35)) - 1.0;
	return crest * smoothstep(0.35, 0.75, vn(q * 0.38 + 31.0)) * 0.55 + run * 0.4 * smoothstep(0.5, 4.0, l);
}

void vertex() {
	TANGENT = vec3(1.0, 0.0, 0.0);
	BINORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	float r = length(UV);
	vec2 in_ = -UV / max(r, 0.01);
	float v = pull * mix(lip, 1.0, smoothstep(hole, full, r)) * (1.0 - smoothstep(reach - ease, reach, r));
	vec3 col = vec3(0.0);
	vec3 nrm = vec3(0.0);
	float rip = 0.0;
	for (int k = 0; k < 2; k++) {
		float p = fract(TIME / CYCLE + 0.5 * float(k));
		float w = 1.0 - abs(p * 2.0 - 1.0);
		vec2 q = UV - in_ * v * CYCLE * (p - 0.5);
		vec2 at = q + vec2(7.3, 3.1) * float(k);
		col += texture(ground, at / repeat_m).rgb * w;
		nrm += texture(ground_n, at / repeat_m).rgb * w;
		rip += relief(q) * w;
	}
	float strong = 0.25 + 0.75 * v / pull;
	ALBEDO = col * shade * (1.0 + 0.6 * strong * rip);
	NORMAL_MAP = nrm;
	NORMAL_MAP_DEPTH = 0.6;
	ROUGHNESS = 0.95;
}
