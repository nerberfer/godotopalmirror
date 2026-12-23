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
// the learned Fusion of the two showing, 0 .. 1 (WeaponLooks.FUSED; the ones without a line here change arcs or motes)
uniform float steam_burst = 0.0;    // embers glow under the ice and steam pours off instead of flames
uniform float toxic_flare = 0.0;    // the slime burns: green flames
uniform float melting_point = 0.0;  // molten seams through the head
uniform float boiling_blood = 0.0;  // the veins run hot and bubble
uniform float numbing_venom = 0.0;  // the slime is frozen
uniform float weak_point = 0.0;     // slime glows out of the sharp edge
uniform float leech = 0.0;          // thick veins pump the slime down to your hand, and the drips turn to blood
uniform float superconductor = 0.0; // deep blue ice, a net of light running through it
uniform float faultline = 0.0;      // violet cracks through the ice
uniform float winter_heart = 0.0;   // the veins glow through frost
uniform float open_vein = 0.0;      // the edge bleeds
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
			vec3 ice = mix(vec3(0.36, 0.55, 0.75), vec3(0.80, 0.93, 1.0), smoothstep(0.0, 0.22, cov));
			ice = mix(ice, mix(vec3(0.03, 0.12, 0.42), vec3(0.10, 0.36, 0.85), smoothstep(0.0, 0.30, cov)), superconductor);
			lay(c, a, ice, cov > 0.10 ? 0.85 : 0.5);
			float split = abs(vn(p * 34.0 + 11.0) - 0.5);
			if (faultline > 0.0 && split < 0.05 * faultline) {
				lay(c, a, split < 0.022 * faultline ? vec3(0.92, 0.74, 1.0) : vec3(0.52, 0.20, 0.95), 0.95);
			}
			if (superconductor > 0.0 && split < 0.085 * superconductor) {
				float run = smoothstep(0.55, 1.0, fract(TIME * 1.6 - p.y * 5.0));
				lay(c, a, split < 0.040 * superconductor ? mix(vec3(0.35, 0.85, 1.0), vec3(1.0), run) : vec3(0.08, 0.45, 1.0), 0.95);
			}
		}
	}
	if (blood > 0.0 && coat) {
		float r = abs(vn(p * vec3(42.0, 26.0, 42.0) + 5.0) - 0.5);
		float reach = haft ? blood * 1.5 - (1.0 - y) + 0.1 + leech : blood * 1.3 + 0.5 - vn(p * 17.0) - d * 1.5;   // from the edge, down to your hand
		if (reach > 0.0) {
			float beat = 0.55 + 0.45 * sin(TIME * 5.0 - p.y * 60.0);
			if (r < 0.006 + 0.030 * blood + 0.040 * leech) {
				vec3 vein = siphon_color * mix(0.65, 1.3, beat);
				vein = mix(vein, mix(vec3(1.0, 0.16, 0.06), vec3(1.0, 0.74, 0.30), beat), boiling_blood);
				vein = mix(vein, mix(siphon_color, vec3(0.60, 1.0, 0.20), step(fract(TIME * 0.9 + p.y * 9.0), 0.45)), leech);
				vein = mix(vein, mix(vec3(1.0, 0.55, 0.85), vec3(1.0, 0.92, 1.0), beat), winter_heart);
				lay(c, a, vein, 0.95);
			} else if (r < 0.016 + 0.044 * blood + 0.055 * leech) {
				lay(c, a, mix(siphon_color * 0.32, vec3(0.62, 0.80, 0.95), winter_heart), 0.6);
			}
			if (boiling_blood > 0.0) {                       // bubbles that swell and burst
				vec3 g = floor(p * 60.0);
				float life = fract(TIME * 1.1 + hash(g));
				if (hash(g + 9.0) > 0.74 && r < 0.12 && length(fract(p * 60.0) - 0.5) < 0.5 * life * boiling_blood) {
					lay(c, a, life > 0.8 ? vec3(1.0, 0.86, 0.72) : vec3(1.0, 0.30, 0.22), 0.95);
				}
			}
		}
	}
	if (melting_point > 0.0 && coat) {
		float seam = abs(vn(p * 32.0 + vn(p * 60.0) * 0.7) - 0.5) + (haft ? (1.0 - y) * 0.35 : 0.0);
		float heat = 0.75 + 0.25 * sin(TIME * 2.4 + p.y * 30.0);
		if (seam < 0.030 * melting_point) {
			lay(c, a, vec3(1.0, 0.88, 0.45) * heat, 1.0);
		} else if (seam < 0.075 * melting_point) {
			lay(c, a, vec3(1.0, 0.36, 0.05) * heat, 0.95);
		} else if (seam < 0.13 * melting_point) {
			lay(c, a, vec3(0.20, 0.05, 0.03), 0.75);
		}
	}
	if (crit > 0.0 && coat && !haft) {
		vec3 lip = mix(vec3(0.97, 0.86, 1.0), vec3(1.0, 0.90, 0.55), melting_point);
		vec3 glow = mix(vec3(0.70, 0.42, 1.0), vec3(1.0, 0.45, 0.08), melting_point);
		lip = mix(lip, vec3(0.90, 1.0, 0.55), weak_point);
		glow = mix(glow, vec3(0.48, 0.88, 0.14), weak_point);
		lip = mix(lip, vec3(1.0, 0.82, 0.92), open_vein);
		glow = mix(glow, vec3(1.0, 0.16, 0.45), open_vein);
		vec3 q = floor(p * 48.0 + vn(p * 30.0) * 1.6);
		if (hash(q) > 1.0 - 0.32 * max(crit - 0.15, 0.0)) {
			vec3 facet = mix(vec3(0.42, 0.25, 0.68), vec3(0.86, 0.66, 1.0), hash(q + 3.0));
			facet = mix(facet, mix(vec3(0.45, 0.10, 0.03), vec3(1.0, 0.55, 0.16), hash(q + 3.0)), melting_point);
			facet = mix(facet, mix(vec3(0.20, 0.40, 0.08), vec3(0.66, 0.92, 0.36), hash(q + 3.0)), weak_point);
			facet = mix(facet, mix(vec3(0.48, 0.06, 0.24), vec3(1.0, 0.45, 0.66), hash(q + 3.0)), open_vein);
			lay(c, a, facet, 0.8);
		}
		if (d < 0.0015 + 0.0085 * crit) {
			lay(c, a, lip, 0.55 + 0.4 * crit);
		} else if (d < 0.005 + 0.017 * crit + open_vein * 0.05 * smoothstep(0.45, 0.85, vn(vec3(p.x * 90.0, p.y * 14.0 + TIME * 0.6, p.z * 90.0)))) {
			lay(c, a, glow, 0.4 + 0.4 * crit);
		}
	}
	if (poison > 0.0) {
		float run = vn(vec3(p.x * 230.0 + p.y * 40.0, p.z * 20.0, 3.0));
		if (coat) {
			float s = vn(p * vec3(60.0, 30.0, 60.0) + vec3(0.0, numbing_venom > 0.0 ? 0.0 : TIME * 0.7, 0.0));
			float cov = run * 0.62 + s * 0.38 + 0.44 * poison - 1.03 + 0.34 * exp(-d * 34.0) - (haft ? 0.10 : 0.0);
			if (cov > 0.0) {
				lay(c, a, cov < 0.03 ? vec3(0.66, 0.95, 0.30) : mix(mix(vec3(0.16, 0.38, 0.08), vec3(0.45, 0.78, 0.18), s), mix(vec3(0.10, 0.42, 0.36), vec3(0.66, 1.0, 0.82), s * s * 1.4), numbing_venom) * (1.0 - 0.45 * leech), 0.92);
			}
		} else if (rise < 0.0 && d < 0.006 + 0.034 * poison && run > 0.84 - 0.26 * poison + layer * 0.030) {
			lay(c, a, mix(mix(vec3(0.45, 0.78, 0.18), vec3(0.68, 0.98, 0.32), layer / 8.0), mix(vec3(0.30, 0.74, 0.58), vec3(0.85, 1.0, 0.94), layer / 8.0), numbing_venom), 0.9);
			if (leech > 0.0 && layer > 1.6) {
				lay(c, a, mix(siphon_color, vec3(1.0, 0.72, 0.90), layer / 8.0), leech);
			}
		}
	}
	if (burn > 0.0) {
		vec3 hot = mix(vec3(1.0, 0.84, 0.40), vec3(0.86, 1.0, 0.45), toxic_flare);
		vec3 warm = mix(vec3(1.0, 0.44, 0.09), vec3(0.34, 0.88, 0.10), toxic_flare);
		vec3 deep = mix(vec3(0.55, 0.11, 0.03), vec3(0.07, 0.36, 0.05), toxic_flare);
		float n = vn(p * vec3(62.0, 34.0, 62.0) - vec3(0.0, TIME * 3.2, layer * 0.05)) * 0.65
				+ vn(p * vec3(140.0, 80.0, 140.0) - vec3(0.0, TIME * 6.0, 0.0)) * 0.35;
		if (coat && steam_burst > 0.0) {
			float seam = abs(vn(p * 30.0 + 3.0) - 0.5) + (haft ? 0.05 + (1.0 - y) * 0.4 : 0.0);
			float heat = 0.7 + 0.3 * sin(TIME * 3.0 + p.y * 40.0);
			if (seam < 0.035 + 0.025 * burn) {
				lay(c, a, mix(vec3(1.0, 0.34, 0.06), vec3(1.0, 0.86, 0.42), 1.0 - seam * 20.0) * heat, 0.95);
			} else if (seam < 0.075 + 0.035 * burn) {
				lay(c, a, vec3(0.42, 0.10, 0.05), 0.7);
			}
		} else if (steam_burst > 0.0) {
			// wide soft billows, thinner and paler the higher they get
			float s = vn(p * vec3(34.0, 17.0, 34.0) - vec3(0.0, TIME * 1.5, layer * 0.12)) * 0.75 + vn(p * vec3(80.0, 50.0, 80.0) - vec3(0.0, TIME * 2.4, 0.0)) * 0.25;
			float h = s - layer * 0.022 - 0.16 * (1.0 - burn);
			// solid pixels, fewer toward its edges: see-through ones come out dark over the weapon's own view
			if (h > 0.42 && smoothstep(0.40, 0.56, h) > hash(floor(p / 0.007) + floor(TIME * 9.0)) * 0.9) {
				lay(c, a, mix(vec3(0.58, 0.67, 0.78), vec3(0.97, 0.99, 1.0), smoothstep(0.42, 0.60, h)), 0.95);
			}
		} else if (coat) {
			float h = n + 0.30 * burn - (haft ? 0.38 : 0.16) - smoothstep(0.0, 0.09, d) * mix(0.42, 0.32, burn);
			if (h > 0.62) {
				lay(c, a, mix(hot, vec3(1.0), white), 0.95);
			} else if (h > 0.50) {
				lay(c, a, mix(warm, vec3(0.88, 0.93, 1.0), white), 0.88);
			} else if (h > 0.42) {
				lay(c, a, mix(deep, vec3(0.45, 0.58, 0.85), white), 0.7);
			}
		} else if (rise > 0.0) {
			float h = n - layer * 0.036 / (0.45 + 0.45 * burn) - 0.28 * (1.0 - burn) - smoothstep(0.02, 0.12, d) * 0.22;
			if (h > 0.50) {
				lay(c, a, mix(hot, vec3(1.0), white), 0.85);
			} else if (h > 0.41) {
				lay(c, a, mix(warm, vec3(0.85, 0.92, 1.0), white), 0.75);
			} else if (h > 0.37) {
				lay(c, a, mix(deep, vec3(0.45, 0.58, 0.85), white), 0.45);
			}
		}
	}
	if (a < 0.03) {
		discard;
	}
	ALBEDO = c;
	ALPHA = a;
}
