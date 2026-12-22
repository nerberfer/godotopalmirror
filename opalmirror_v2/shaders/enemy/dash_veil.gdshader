shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
// The look of every attack you dash through (DashVeil). UV: x metres along it, y 0 at the floor to 1 at its top.
uniform vec3 dark : source_color = vec3(0.30, 0.04, 0.08);
uniform vec3 hot : source_color = vec3(1.0, 0.36, 0.26);
uniform vec3 opal : source_color = vec3(0.62, 0.93, 1.0);
uniform float tall = 2.6;            // metres
uniform float you = 0.0;             // where you are along it, metres
uniform float near = 0.0;            // 0 far .. 1 dash now
uniform float torn = 0.0;            // 0 whole .. 1: the hole your dash left, at torn_at
uniform float torn_at = 0.0;
uniform float solid = 1.0;
uniform float body = 1.0;            // 0: only the cracks show (the Spore Puffer's net has threads of its own)
uniform float along = 1.0;           // under 1 the cracks run further along it: one that sweeps in from the side shows them early
uniform float ends = 99.0;           // metres each way to its ragged ends

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

// How far it is to the nearest border between a pane's shards (cells round a scatter of points). The difference of
// the two distances alone fills whole patches where two points lie close together.
float shard_edge(vec2 p) {
	vec2 g = floor(p);
	float a = 9.0;
	float b = 9.0;
	vec2 pa = p;
	vec2 pb = p;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 o = g + vec2(float(x), float(y));
			vec2 c = o + vec2(hash(o), hash(o + 17.3));
			float d = length(c - p);
			if (d < a) {
				b = a;
				pb = pa;
				a = d;
				pa = c;
			} else if (d < b) {
				b = d;
				pb = c;
			}
		}
	}
	return (b * b - a * a) / max(2.0 * length(pb - pa), 0.001);
}

void fragment() {
	float px = mix(0.02, 0.04, body);          // the net's cracks are as fine as its threads
	vec2 at = (floor(vec2(UV.x, UV.y * tall) / px) + 0.5) * px;
	float t = floor(TIME * 15.0) / 15.0;
	float dx = at.x - you;
	float up = at.y / tall;
	if (abs(at.x) > ends - 0.22 * noise(vec2(at.y * 3.0 - t * 1.5, sign(at.x) * 5.0))) {
		discard;
	}
	float s = at.x;
	float sway = 0.10 * sin(at.y * 2.2 + t * 3.0 + s * 0.7);
	float strand = noise(vec2((s + sway) * 7.0, at.y * 0.35 - t * 0.8));
	float fine = noise(vec2((s + sway) * 19.0, at.y * 0.6 - t * 2.2));
	if (up > 0.93 + 0.07 * fine) {
		discard;
	}
	float edge = smoothstep(0.90, 1.0, up + 0.06 * fine) + smoothstep(0.05, 0.0, up);
	float line = step(0.62, strand);
	float thread = step(0.80, fine);
	vec3 c = mix(dark, hot, clamp(0.35 * line + 0.8 * thread + edge, 0.0, 1.0));
	float a = 0.62 + 0.25 * line + 0.3 * thread + 0.5 * edge;
	// closed, but cracking: opal cracks spread from your chest until it is about to reach you
	a *= body;
	vec2 q0 = vec2(dx * along, (at.y - 1.25) * 0.8);
	float far = length(q0);
	float reach = 1.25 * near;
	if (near > 0.0 && far < reach + 0.3) {
		float ang = atan(q0.y, q0.x) + 0.35 * noise(at * 3.0);
		float spoke = abs(fract(ang / 6.2832 * 7.0) - 0.5) * 6.2832 / 7.0 * far;      // metres from the nearest ray
		float crack = max(step(shard_edge(vec2(s, at.y) * 2.6), mix(0.03, 0.06, body)), body * step(0.5 * 6.2832 / 7.0 * far - spoke, 0.045));
		float in_reach = step(far + 0.35 * noise(at * 5.0), reach);
		float heart = (1.0 - smoothstep(0.0, 0.55, far)) * near;
		c = mix(c, opal * 0.55, 0.55 * in_reach * near);
		a = mix(a, 0.88 * body, in_reach);
		c = mix(c, opal, clamp(crack * in_reach + heart * 0.9, 0.0, 1.0));
		a = mix(a, 1.0, max(crack * in_reach, heart * heart * 0.6));
	}
	if (torn > 0.0) {
		vec2 q = vec2((at.x - torn_at) / 0.75, (at.y - 1.1) / 1.25);
		float r = length(q) + 0.18 * noise(at * 9.0);
		if (r < torn) {
			discard;
		}
		c = mix(c, opal, smoothstep(torn + 0.25, torn, r));
		a = mix(a, 1.0, smoothstep(torn + 0.2, torn, r));
	}
	ALBEDO = c;
	ALPHA = clamp(a, 0.0, 1.0) * solid;
}
