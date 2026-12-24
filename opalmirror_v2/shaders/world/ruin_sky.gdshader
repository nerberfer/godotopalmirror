shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// What shows through a broken roof (RuinHeights._put_sky): the next floors up of a buried city, with arches, some lit, and floors
// broken back to ledges, and a little daylight from the very top. Never sky (Drayton, Dec 24 2026: "now it feels like you are always at
// the surface"). Worked out per pixel from the way you look, so there is depth behind the hole and nothing to climb into. UV and UV2
// carry the hole's middle and the way out of the room there; COLOR.r how light it is, and with COLOR.b a thread of sand falls past it,
// COLOR.g along the wall from its middle.
#include "sand_thread.gdshaderinc"
uniform vec3 tone = vec3(0.74, 0.8, 0.68);
uniform float day = 1.0;                     // how much daylight still gets down here (RuinLook.DEPTH)
uniform sampler2D stone : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D noise : filter_linear, repeat_enable;
varying vec3 at;
varying flat vec3 hole;
varying flat float turn;
varying flat float drip;                     // where that sand falls (100: none does)

const vec3 LO = vec3(-6.5, -2.5, -3.6);      // the shaft over the hole: along the wall, up, out
const vec3 HI = vec3(6.5, 40.0, 8.0);
const float STOREY = 8.0;

float hash(float n) { return fract(sin(n * 91.7) * 4375.5); }

// the stone's mip for a hit t away, met at cosine `facing`: one texel per pixel, or far and glancing stone shimmered as you moved
float lod(float t, float facing) {
	float texel = 4.0 / float(textureSize(stone, 0).x);
	return clamp(log2(t * 0.0026 / max(facing, 0.08) / texel), 0.0, 6.0);
}

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	hole = vec3(UV.x, UV2.x, UV.y);
	turn = UV2.y;
	drip = COLOR.b > 0.5 ? (round(COLOR.g * 255.0) - 128.0) / 16.0 : 100.0;
}

// how much of a floor is left at p on storey k: a ragged ledge round the walls
bool ledge(vec2 p, float k) {
	float wall = min(min(p.x - LO.x, HI.x - p.x), min(p.y - LO.z, HI.z - p.y));
	vec2 q = floor(p * 2.5) / 2.5;
	float n = textureLod(noise, q / 21.0 + k * 0.37 + hole.xz * 0.013, 0.0).r;
	return wall < 0.5 + n * 3.4;
}

vec3 above(vec3 ro, vec3 rd) {
	vec3 far = mix(LO, HI, step(0.0, rd));
	vec3 tt = (far - ro) / (rd + vec3(1e-5) * (step(0.0, rd) * 2.0 - 1.0));
	float t = min(tt.x, min(tt.y, tt.z));
	vec3 p = ro + rd * t;
	vec3 haze = tone * day;
	vec3 c;
	float lit = mix(0.7, 2.6, clamp(p.y / 24.0, 0.0, 1.0)) * day;
	if (t == tt.y && rd.y > 0.0) {
		c = haze * 1.6;                                     // (the light, far up)
	} else if (t == tt.y) {
		c = textureLod(stone, p.xz / 4.0, lod(t, abs(rd.y))).rgb * 0.12;
	} else {
		float u = t == tt.x ? p.z : p.x;
		c = textureLod(stone, vec2(u, -p.y) / 4.0, lod(t, t == tt.x ? abs(rd.x) : abs(rd.z))).rgb * tone * lit * 1.1;
		float bay = floor(u / 4.3);
		float k = floor(p.y / STOREY);
		vec2 q = vec2((fract(u / 4.3) - 0.5) * 4.3, p.y - k * STOREY - 1.0);
		float r = hash(bay * 7.0 + k * 3.0 + floor(hole.x));
		bool arch = abs(q.x) < 1.25 && q.y > 0.0 && (q.y < 3.0 || length(q - vec2(0.0, 3.0)) < 1.25);
		if (arch && r > 0.25 && p.y > 0.5) {
			float deep = smoothstep(-1.25, 1.25, q.x);
			c = tone * 0.012 * day + c * 0.18 * deep;
			if (r > 0.88 && abs(q.x) > 0.09 && abs(q.y - 2.4) > 0.09) c = vec3(0.75, 0.3, 0.07) * mix(0.15, 1.0, smoothstep(4.2, 0.0, q.y));      // (someone's lamp)
		} else if (abs(q.x) < 1.6 && q.y > 0.0 && q.y < 4.6 && length(vec2(q.x, max(q.y - 3.0, 0.0))) < 1.6) {
			c *= 1.9;                                      // its frame
		}
	}
	// the floors that hung across it, broken back to the walls: pale edges against the light, black undersides
	if (rd.y > 0.0) {
		for (float k = 1.0; k < 5.0; k++) {
			float s = (k * STOREY - 0.3 - ro.y) / rd.y;
			if (s > 0.0 && s < t && ledge((ro + rd * s).xz, k)) {
				t = s;
				c = tone * day * 0.05 * k * textureLod(stone, (ro + rd * s).xz / 4.0, lod(s, abs(rd.y))).r * 2.0;
				break;
			}
			s = (k * STOREY + 0.35 - ro.y) / rd.y;
			if (s > 0.0 && s < t && ledge((ro + rd * s).xz, k)) {
				t = s;
				c = tone * day * (0.5 + 0.2 * k);
				break;
			}
		}
	}
	if (drip < 99.0) {
		vec2 to = vec2(drip, -0.5) - ro.xz;
		float flat_len = length(rd.xz) + 1e-4;
		float s = dot(to, rd.xz) / (flat_len * flat_len);
		if (s > 0.0 && s < t) {
			float grain = thread((rd.x * to.y - rd.z * to.x) / flat_len / 0.24, -(ro.y + rd.y * s));
			if (grain > 0.0) {
				t = s;
				c = vec3(0.9, 0.68, 0.4) * grain * day * mix(0.5, 1.1, clamp((ro.y + rd.y * s) / 20.0, 0.0, 1.0));
			}
		}
	}
	return mix(c, haze * 0.5 * clamp(0.25 + p.y / 30.0, 0.0, 1.0), 1.0 - exp(-t * 0.022));
}

void fragment() {
	vec3 rd = normalize(at - CAMERA_POSITION_WORLD);
	vec3 ro = at - hole;
	mat2 m = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn)));      // (world to along and out)
	ro.xz = m * ro.xz;
	rd.xz = m * rd.xz;
	ALBEDO = above(clamp(ro, LO + 0.01, HI - 0.01), rd) * COLOR.r;
}
