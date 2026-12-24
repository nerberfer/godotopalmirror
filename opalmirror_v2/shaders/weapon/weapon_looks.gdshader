// The statuses on your gear show on the weapon in your hand (Drayton, Dec 23 2026), quiet at 1 and stronger with
// every one after. WeaponLooks draws it on copies of the weapon's meshes,
// a thin coat over the metal, plus copies pushed up (flames) or down (drips) for what stands off it (`layer`).
// Each status uniform is 0 (none) .. 1 (WeaponLooks.FULL). Shapes match the enemies' (shaders/enemy/looks.gdshader).
shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, shadows_disabled;

const int RIM_STEPS = 48;                  // WeaponLooks.RIM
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
uniform bool shield = false;         // the look follows its rim:
uniform vec2 rim_mid;                // the shield's middle, and how far its rim is from there each way round
uniform float rim[RIM_STEPS];
uniform vec4 near = vec4(0.0);       // a staff or launcher: only round this point, this far, ragged at the end
uniform bool haft = false;
uniform float low = 0.0;            // the part's lowest and highest point
uniform float high = 1.0;
uniform float layer = 0.0;          // 0 the coat, up to 8 for the copy standing furthest off it
uniform float rise = 1.0;           // metres it stands off per 1 of that: along `lean`, or against it when negative
// WeaponLooks moves these every frame, in part space x size:
uniform vec3 lean = vec3(0.0, 1.0, 0.0);    // which way flames stand: the room's up, blown back by a swing
uniform vec3 flow;                  // how far the fire's pattern has travelled that way (never TIME x lean: the weapon turns)
uniform vec3 run_down;              // the same for slime, downward

varying vec3 v_at;                  // the point on the metal
varying vec3 v_out;                 // where the copy of it stands: every copy reads one fire there, so tongues hold together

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

// `p` stretched along `lean`: tongues are taller than wide.
vec3 tall(vec3 p, float wide, float high_k) {
	vec3 u = normalize(lean);
	float h = dot(p, u);
	return (p - u * h) * wide + u * h * high_k;
}

void vertex() {
	v_at = VERTEX * size;
	v_out = v_at + lean * layer * rise;
	vec4 v = MODELVIEW_MATRIX * vec4(v_out / size, 1.0);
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
	if (shield) {
		vec2 out_ = p.xy - rim_mid;
		float turn = fract(atan(out_.y, out_.x) / 6.28319 + 1.0) * float(RIM_STEPS);
		int i = int(turn) % RIM_STEPS;
		d = max(mix(rim[i], rim[(i + 1) % RIM_STEPS], fract(turn)) - length(out_), 0.0) * 1.5;       // (faded sooner than on a blade: the middle stays clear)
		if (layer >= 0.5 && d > 0.07) {
			discard;                              // flames and drips stand on the rim, not over what you see through
		}
	}
	if (near.w > 0.0) {
		float far = length(p - near.xyz) / near.w;
		if (far > 0.5 && vn(p * 60.0) < (far - 0.5) * 1.7) {
			discard;
		}
	}
	float y = clamp((p.y - low) / (high - low), 0.0, 1.0);
	bool coat = layer < 0.5;
	vec3 c = vec3(0.0);
	float a = 0.0;

	if (chill > 0.0 && coat) {
		float n = vn(p * 70.0) * 0.55 + vn(p * 170.0) * 0.45;
		float cov = n + 0.46 * chill - 0.80 + 0.24 * exp(-d * 22.0) - (haft ? 0.02 + (1.0 - y) * 0.6 : 0.0);
		cov -= shield ? smoothstep(0.03, 0.14, d) * 0.30 : 0.0;      // (a shield frosts over from the rim)
		if (cov > 0.0) {
			vec3 ice = mix(vec3(0.36, 0.55, 0.75), vec3(0.80, 0.93, 1.0), smoothstep(0.0, 0.22, cov));
			ice = mix(ice, mix(vec3(0.03, 0.12, 0.42), vec3(0.10, 0.36, 0.85), smoothstep(0.0, 0.30, cov)), superconductor);
			lay(c, a, ice, cov > 0.10 ? 0.85 : 0.5);
			vec3 g = floor(p / 0.0105);                      // now and then one crystal catches the light
			if (cov > 0.08 && hash(g + 2.0) > 0.90 && fract(TIME * 0.45 + hash(g + 5.0)) < 0.07) {
				lay(c, a, vec3(1.0), 1.0);
			}
			float split = abs(vn(p * 34.0 + 11.0) + 0.16 * (vn(p * 95.0) - 0.5) - 0.5);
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
		float r = abs(vn(p * vec3(42.0, 26.0, 42.0) + 5.0) + 0.14 * (vn(p * 95.0) - 0.5) - 0.5);
		float reach = haft ? blood * 1.5 - (1.0 - y) + 0.1 + leech : blood * 1.3 + 0.5 - vn(p * 17.0) - d * 1.5;   // from the edge, down to your hand
		if (reach > 0.0) {
			// a heartbeat, two thumps and a rest, running from the edge down to your hand
			float at = fract(TIME * 0.85 + (haft ? p.y - high : p.y - low) * 2.2);
			float beat = exp(-pow((at - 0.18) * 11.0, 2.0)) + 0.65 * exp(-pow((at - 0.42) * 11.0, 2.0));
			if (r < 0.012 + (0.026 + 0.014 * beat) * blood + 0.040 * leech) {
				vec3 vein = mix(siphon_color * 0.62, vec3(1.0, 0.56, 0.88), beat);
				vein = mix(vein, mix(vec3(1.0, 0.16, 0.06), vec3(1.0, 0.74, 0.30), beat), boiling_blood);
				vein = mix(vein, mix(siphon_color, vec3(0.60, 1.0, 0.20), step(fract(TIME * 0.9 + p.y * 9.0), 0.45)), leech);
				vein = mix(vein, mix(vec3(1.0, 0.55, 0.85), vec3(1.0, 0.92, 1.0), beat), winter_heart);
				lay(c, a, vein, 0.95);
			} else if (r < 0.024 + (0.040 + 0.020 * beat) * blood + 0.055 * leech) {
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
			lay(c, a, mix(facet, vec3(1.0, 0.95, 1.0), step(fract(TIME * 0.4 + hash(q + 7.0)), 0.05)), 0.9);
		}
		// a gleam that runs along the edge every couple of seconds
		float along = shield ? atan(p.y - rim_mid.y, p.x - rim_mid.x) / 6.2832 + 0.5 : all_over ? y : dot(p - edge_a, ab) / max(dot(ab, ab), 0.000001);
		float gleam = max(1.0 - abs(along + 0.4 - fract(TIME * 0.42) * 3.6) / 0.16, 0.0);
		if (d < 0.0015 + 0.0085 * crit + 0.007 * gleam) {
			lay(c, a, mix(lip, vec3(1.0), gleam), min(0.55 + 0.4 * crit + gleam, 1.0));
		} else if (d < 0.005 + 0.017 * crit + open_vein * 0.05 * smoothstep(0.45, 0.85, vn(vec3(p.x * 90.0, p.y * 14.0 + TIME * 0.6, p.z * 90.0)))) {
			lay(c, a, glow, 0.4 + 0.4 * crit);
		}
	}
	if (poison > 0.0) {
		if (coat) {
			vec3 q = tall(p, 62.0, 24.0) + run_down;         // slow runs of slime, always downhill
			float s = vn(q) * 0.7 + vn(q * 2.1 + 7.0) * 0.3;
			float cov = s + 0.44 * poison - 0.96 + 0.26 * exp(-d * 30.0) - (haft ? 0.16 : 0.0);
			if (cov > 0.0 && (weak_point <= 0.0 || haft || d > 0.0015 + 0.0085 * crit)) {       // (Weak Point's edge glows out of it)
				vec3 slime = mix(vec3(0.16, 0.38, 0.08), vec3(0.45, 0.78, 0.18), smoothstep(0.02, 0.20, cov));
				slime = mix(slime, mix(vec3(0.10, 0.42, 0.36), vec3(0.66, 1.0, 0.82), smoothstep(0.02, 0.24, cov)), numbing_venom);
				vec3 shine = mix(vec3(0.74, 1.0, 0.40), vec3(0.90, 1.0, 0.96), numbing_venom);
				lay(c, a, (cov > 0.13 && cov < 0.17 ? shine : slime) * (1.0 - 0.45 * leech), 0.95);
			}
		} else if (rise < 0.0 && d < 0.006 + 0.034 * poison) {
			// drips: each swells out of the metal, stretches, lets a drop go and draws back
			vec3 g = vec3(floor(v_at.xy / 0.013), sign(v_at.z));
			float luck = hash(g + 1.0);
			if (luck > 0.90 - 0.34 * poison) {
				vec2 mid = 0.35 + 0.3 * vec2(hash(g + 4.0), hash(g + 6.0));
				vec2 rel = (fract(v_at.xy / 0.013) - mid) * 0.013;
				vec2 down = normalize(lean.xy + 0.0001);
				float off = length(vec2(rel.x * down.y - rel.y * down.x, dot(rel, down) * 0.5));       // (long, so the copies join up)
				float t = numbing_venom > 0.0 ? 0.45 + 0.2 * luck : fract(TIME * (0.38 + 0.22 * hash(g + 8.0)) + hash(g + 3.0));
				float reach = (3.0 + 5.0 * poison) * (0.6 + 0.4 * hash(g + 2.0));
				float grown = t < 0.65 ? reach * 0.6 * t * t / 0.4225 : reach * 0.6 * (1.0 - smoothstep(0.65, 0.80, t));
				float drop = t < 0.65 ? -9.0 : reach * 0.6 + 22.0 * (t - 0.65) * (t - 0.65) / 0.35;
				float fat = layer > grown - 1.3 ? 0.0042 : 0.0026;
				if ((layer < grown && off < fat) || (abs(layer - drop) < 0.65 && off < 0.0042)) {
					vec3 slime = mix(vec3(0.45, 0.78, 0.18), vec3(0.68, 0.98, 0.32), layer / 8.0);
					slime = mix(slime, mix(vec3(0.30, 0.74, 0.58), vec3(0.85, 1.0, 0.94), layer / 8.0), numbing_venom);
					slime = mix(slime, mix(siphon_color, vec3(1.0, 0.72, 0.90), layer / 8.0), leech * step(1.6, layer));
					lay(c, a, slime, 1.0);
				}
			}
		}
	}
	if (burn > 0.0) {
		vec3 hot = mix(vec3(1.0, 0.84, 0.40), vec3(0.86, 1.0, 0.45), toxic_flare);
		vec3 warm = mix(vec3(1.0, 0.44, 0.09), vec3(0.34, 0.88, 0.10), toxic_flare);
		vec3 deep = mix(vec3(0.55, 0.11, 0.03), vec3(0.07, 0.36, 0.05), toxic_flare);
		vec3 o = floor(v_out / 0.0035) * 0.0035;
		vec3 q = tall(o, 62.0, 21.0);
		q += (vn(q * 0.6 - flow * 0.45) - 0.5) * 1.1 * min(layer * 0.25, 1.0);      // tongues sway more the higher they reach
		float n = vn(q - flow) * 0.72 + vn(q * 2.2 - flow * 2.6 + 9.0) * 0.28;
		if (coat && steam_burst > 0.0) {
			float seam = abs(vn(p * 30.0 + 3.0) - 0.5) + (haft ? 0.05 + (1.0 - y) * 0.4 : 0.0);
			float heat = 0.7 + 0.3 * sin(TIME * 3.0 + p.y * 40.0);
			if (seam < 0.035 + 0.025 * burn) {
				lay(c, a, mix(vec3(1.0, 0.34, 0.06), vec3(1.0, 0.86, 0.42), 1.0 - seam * 20.0) * heat, 0.95);
			} else if (seam < 0.075 + 0.035 * burn) {
				lay(c, a, vec3(0.42, 0.10, 0.05), 0.7);
			}
		} else if (steam_burst > 0.0) {
			// wide soft billows, thinner the higher they get; solid pixels: see-through ones come out dark in the weapon's own view
			vec3 w = tall(o, 27.0, 17.0);
			float h = vn(w - flow * 0.40) * 0.72 + vn(w * 2.3 - flow * 0.95 + 3.0) * 0.28 - layer * 0.032 - 0.12 * (1.0 - burn);
			if (h > 0.43) {
				lay(c, a, h > 0.55 ? vec3(0.96, 0.98, 1.0) : (h > 0.48 ? vec3(0.80, 0.86, 0.93) : vec3(0.62, 0.70, 0.80)), 1.0);
			}
		} else if (rise > 0.0) {
			// one fire: hottest on the edge, cooler and thinner the further it stands off the metal
			float h = n + 0.30 * burn - (haft ? 0.30 : 0.08) - smoothstep(0.0, 0.10, d) * mix(0.42, 0.30, burn)
					- layer * 0.062 / (0.40 + 0.60 * burn);
			if (h > 0.69) {
				lay(c, a, mix(hot, vec3(1.0), white), 1.0);
			} else if (h > 0.53) {
				lay(c, a, mix(warm, vec3(0.88, 0.93, 1.0), white), 1.0);
			} else if (h > 0.43) {
				lay(c, a, mix(deep, vec3(0.45, 0.58, 0.85), white), coat ? 0.8 : 1.0);
			}
		}
	}
	if (a < 0.03) {
		discard;
	}
	ALBEDO = c;
	ALPHA = a;
}
