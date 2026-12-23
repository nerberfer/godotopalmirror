// What the skill tree does to the weapon in your hand (Drayton, Dec 23 2026): each status you learn skills in shows on
// it, quiet at the first node and stronger with every one after. WeaponLooks draws it on copies of the weapon's meshes,
// a thin coat over the metal, plus copies pushed up (flames) or down (drips) for what stands off it (`layer`).
// Each status uniform is 0 (none) .. 1 (its whole cluster). Shapes match the enemies' (shaders/enemy/looks.gdshader).
shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, shadows_disabled;

uniform float burn = 0.0;
uniform float white = 0.0;          // White Heat: its flames burn white
uniform float poison = 0.0;
uniform float chill = 0.0;
uniform float blood = 0.0;
uniform float crit = 0.0;
uniform vec3 siphon_color = vec3(1.0, 0.37, 0.77);   // EnemyStatus.C_SIPHON

uniform vec3 size = vec3(1.0);      // the part's own scale, so patterns aren't stretched with it
uniform vec3 edge_a;                // the cutting edge's two ends (part space x size)
uniform vec3 edge_b;
uniform float edge_out = 0.0;       // how far the metal starts from that line
uniform bool all_over = false;      // no long edge to follow (mace, spear): patches over the whole head
uniform bool haft = false;
uniform float low = 0.0;            // the part's lowest and highest point
uniform float high = 1.0;
uniform float layer = 0.0;          // 0 the coat, up to 8 for the copy standing furthest off it
uniform float rise = 1.0;           // metres it stands off per 1 of that: up, or down when negative

varying vec3 v_at;

float hash(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}

float vn(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
			mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void lay(inout vec3 c, inout float a, vec3 n, float k) {
	c = mix(c, n, k);
	a = max(a, k);
}

void vertex() {
	v_at = VERTEX * size;
	vec4 v = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	v.xyz += (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz * layer * rise;      // always the room's up, however it's swung
	v.xyz += normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz) * 0.0012;
	v.xyz *= 0.998;
	POSITION = PROJECTION_MATRIX * v;
}

void fragment() {
	vec3 p = floor(v_at / 0.0035) * 0.0035;
	vec3 ab = edge_b - edge_a;
	float d = length(p - edge_a - ab * clamp(dot(p - edge_a, ab) / max(dot(ab, ab), 0.000001), 0.0, 1.0));
	d = max(d - edge_out, 0.0);                          // metres from the edge
	if (all_over) {
		d = max(0.13 * vn(p * 24.0 + 4.0) - 0.035, 0.0);
	}
	float y = clamp((p.y - low) / (high - low), 0.0, 1.0);
	bool coat = layer < 0.5;
	vec3 c = vec3(0.0);
	float a = 0.0;

	if (chill > 0.0 && coat) {
		float n = vn(p * 70.0) * 0.55 + vn(p * 170.0) * 0.45;
		float cov = n + 0.46 * chill - 0.80 + 0.24 * exp(-d * 22.0) - (haft ? 0.02 + (1.0 - y) * 0.6 : 0.0);
		if (cov > 0.0) {
			lay(c, a, mix(vec3(0.36, 0.55, 0.75), vec3(0.80, 0.93, 1.0), smoothstep(0.0, 0.22, cov)), cov > 0.10 ? 0.85 : 0.5);
		}
	}
	if (blood > 0.0 && coat) {
		float r = abs(vn(p * vec3(42.0, 26.0, 42.0) + 5.0) - 0.5);
		float reach = haft ? blood * 1.5 - (1.0 - y) + 0.1 : blood * 1.3 + 0.5 - vn(p * 17.0) - d * 1.5;   // from the edge, down to your hand
		if (reach > 0.0) {
			float beat = 0.55 + 0.45 * sin(TIME * 5.0 - p.y * 60.0);
			if (r < 0.006 + 0.030 * blood) {
				lay(c, a, siphon_color * mix(0.65, 1.3, beat), 0.95);
			} else if (r < 0.016 + 0.044 * blood) {
				lay(c, a, siphon_color * 0.32, 0.6);
			}
		}
	}
	if (crit > 0.0 && coat && !haft) {
		vec3 q = floor(p * 48.0 + vn(p * 30.0) * 1.6);
		if (hash(q) > 1.0 - 0.32 * max(crit - 0.15, 0.0)) {
			lay(c, a, mix(vec3(0.42, 0.25, 0.68), vec3(0.86, 0.66, 1.0), hash(q + 3.0)), 0.8);
		}
		if (d < 0.0015 + 0.0085 * crit) {
			lay(c, a, vec3(0.97, 0.86, 1.0), 0.55 + 0.4 * crit);
		} else if (d < 0.005 + 0.017 * crit) {
			lay(c, a, vec3(0.70, 0.42, 1.0), 0.4 + 0.4 * crit);
		}
	}
	if (poison > 0.0) {
		float run = vn(vec3(p.x * 230.0 + p.y * 40.0, p.z * 20.0, 3.0));
		if (coat) {
			float s = vn(p * vec3(60.0, 30.0, 60.0) + vec3(0.0, TIME * 0.7, 0.0));
			float cov = run * 0.62 + s * 0.38 + 0.44 * poison - 1.03 + 0.34 * exp(-d * 34.0) - (haft ? 0.10 : 0.0);
			if (cov > 0.0) {
				lay(c, a, cov < 0.03 ? vec3(0.66, 0.95, 0.30) : mix(vec3(0.16, 0.38, 0.08), vec3(0.45, 0.78, 0.18), s), 0.92);
			}
		} else if (rise < 0.0 && d < 0.006 + 0.034 * poison && run > 0.84 - 0.26 * poison + layer * 0.030) {
			lay(c, a, mix(vec3(0.45, 0.78, 0.18), vec3(0.68, 0.98, 0.32), layer / 8.0), 0.9);
		}
	}
	if (burn > 0.0) {
		float n = vn(p * vec3(62.0, 34.0, 62.0) - vec3(0.0, TIME * 3.2, layer * 0.05)) * 0.65
				+ vn(p * vec3(140.0, 80.0, 140.0) - vec3(0.0, TIME * 6.0, 0.0)) * 0.35;
		if (coat) {
			float h = n + 0.30 * burn - (haft ? 0.38 : 0.16) - smoothstep(0.0, 0.09, d) * mix(0.42, 0.32, burn);
			if (h > 0.62) {
				lay(c, a, mix(vec3(1.0, 0.86, 0.42), vec3(1.0), white), 0.95);
			} else if (h > 0.50) {
				lay(c, a, mix(vec3(1.0, 0.45, 0.10), vec3(0.88, 0.93, 1.0), white), 0.88);
			} else if (h > 0.42) {
				lay(c, a, mix(vec3(0.50, 0.10, 0.03), vec3(0.45, 0.58, 0.85), white), 0.7);
			}
		} else if (rise > 0.0) {
			float h = n - layer * 0.036 / (0.45 + 0.45 * burn) - 0.28 * (1.0 - burn) - smoothstep(0.02, 0.12, d) * 0.22;
			if (h > 0.50) {
				lay(c, a, mix(vec3(1.0, 0.82, 0.36), vec3(1.0), white), 0.85);
			} else if (h > 0.41) {
				lay(c, a, mix(vec3(1.0, 0.42, 0.08), vec3(0.85, 0.92, 1.0), white), 0.75);
			} else if (h > 0.37) {
				lay(c, a, mix(vec3(0.6, 0.12, 0.03), vec3(0.45, 0.58, 0.85), white), 0.45);
			}
		}
	}
	if (a < 0.03) {
		discard;
	}
	ALBEDO = c;
	ALPHA = a;
}
