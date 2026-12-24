// What an enemy is (elite traits) and what you did to it (statuses), drawn over its own skin as accents
// (Drayton, Dec 21 2026: subtle, the body stays visible, elites the quieter of the two). EnemyLooks draws it on a
// copy of the model's meshes whose CUSTOM0 holds each vertex's rest position (metres, enemy at size 1) and the
// rest normal's up part, so a crack or a drip stays on the same bit of skin while the body moves.
// Every uniform below is 0 (off) .. 1; each status has its own place: frost from the feet, slime from the head,
// fire between, shock and siphon as thin lines.
shader_type spatial;
render_mode cull_back, depth_draw_never, shadows_disabled;

uniform float height = 2.0;        // the rest pose's height and lowest point
uniform float foot = 0.0;
uniform vec3 side = vec3(1.0, 0.0, 0.0);
uniform float mid = 0.0;           // its middle along `side`
uniform float fine = 1.0;          // pattern scale: small enemies get smaller patterns
uniform bool red_body = false;     // the Sentry and Burrower: reds need more contrast there

uniform float swift = 0.0;
uniform float bulwark = 0.0;
uniform float plates = 1.0;        // share of its iron plates still on
uniform float volatile_k = 0.0;
uniform float pulse = 0.0;         // phase, faster near death
uniform float splitting = 0.0;
uniform float seam = 0.0;          // how far the seam has opened
uniform float vampiric = 0.0;
uniform float frenzied = 0.0;

uniform float burn = 0.0;
uniform float white = 0.0;         // White Heat: it burns white
uniform float poison = 0.0;
uniform float poison_reach = 0.0;
uniform float poison_over = 0.0;   // Bottomless: past full stacks it covers more and more
uniform float chill = 0.0;
uniform float chill_reach = 0.0;
uniform float frozen = 0.0;
uniform float shock = 0.0;
uniform float stored = 0.0;        // Capacitor: what it has stored, brighter and over more of it
uniform float siphon = 0.0;
// Fusions at work on it (EnemyLooks.FUSED)
uniform float toxic_flare = 0.0;   // the slime itself burns: green flames
uniform float melting_point = 0.0; // the skin is a dark crust with molten seams
uniform float boiling_blood = 0.0; // hot veins that bubble
uniform float numbing_venom = 0.0; // the slime is frozen: green ice
uniform float leech = 0.0;         // the veins carry the poison to you
uniform float superconductor = 0.0;// blue-white arcs under the frost
uniform float faultline = 0.0;     // the ice splits along violet cracks
uniform float open_vein = 0.0;     // the veins stand wide open
uniform vec3 siphon_color = vec3(1.0, 0.37, 0.77);   // EnemyStatus.C_SIPHON

varying vec3 v_rest;
varying float v_up;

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

// x: distance to the seam between cells, y: the cell's own random number
vec2 cells(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	float a = 9.0;
	float b = 9.0;
	float id = 0.0;
	for (int x = -1; x <= 1; x++) {
		for (int y = -1; y <= 1; y++) {
			for (int z = -1; z <= 1; z++) {
				vec3 g = vec3(float(x), float(y), float(z));
				vec3 o = vec3(hash(i + g), hash(i + g + 17.0), hash(i + g + 41.0));
				float d = length(g + o - f);
				if (d < a) {
					b = a;
					a = d;
					id = hash(i + g + 73.0);
				} else if (d < b) {
					b = d;
				}
			}
		}
	}
	return vec2(b - a, id);
}

// lay one accent over the ones below: colour, how much of it glows by itself, opacity
void lay(inout vec3 al, inout vec3 em, inout float a, vec3 c, float glow, float k) {
	float n = k + a * (1.0 - k);
	if (n <= 0.001) {
		return;
	}
	al = (c * (1.0 - glow) * k + al * a * (1.0 - k)) / n;
	em = (c * glow * k + em * a * (1.0 - k)) / n;
	a = n;
}

void vertex() {
	v_rest = CUSTOM0.xyz;
	v_up = CUSTOM0.w;
	vec4 v = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	v.xyz *= 1.0 - 0.006 / max(-v.z, 0.1);          // a hair toward the eye, off the skin itself
	POSITION = PROJECTION_MATRIX * v;
}

void fragment() {
	vec3 p = floor(v_rest * fine / 0.028) * 0.028;
	float y = clamp((v_rest.y - foot) / height, 0.0, 1.0);
	float x = (dot(v_rest, side) - mid) * fine;
	float far = 1.0 + max(-VERTEX.z - 5.0, 0.0) * 0.09;     // thin lines hold their width further off
	float rim = 1.0 - abs(dot(NORMAL, VIEW));
	vec3 al = vec3(0.0);
	vec3 em = vec3(0.0);
	float a = 0.0;

	// ---- what it is
	if (vampiric > 0.01) {
		lay(al, em, a, vec3(0.56, 0.50, 0.52), 0.06, (red_body ? 0.46 : 0.30) * vampiric);
		float drip = vn(vec3(p.x * 13.0, 0.0, p.z * 13.0));
		if (drip > 0.74 && y < 0.68 + (drip - 0.74) * 0.9 && y > 0.62 - (drip - 0.72) * 2.4) {
			lay(al, em, a, red_body ? vec3(0.16, 0.0, 0.02) : vec3(0.36, 0.01, 0.03), 0.12, 0.92 * vampiric);
		}
	}
	if (frenzied > 0.01) {
		float hot = smoothstep(0.35, 1.0, y);
		lay(al, em, a, vec3(0.62, 0.05, 0.04), 0.15, (red_body ? 0.42 : 0.32) * hot * frenzied);
		float r = abs(vn(p * vec3(6.0, 3.5, 6.0)) - 0.5);
		if (r < 0.016 * far && hot > 0.12) {
			lay(al, em, a, red_body ? vec3(1.0, 0.42, 0.34) : vec3(0.75, 0.10, 0.07), 0.6 + 0.3 * sin(TIME * 13.0), 0.8 * frenzied);
		}
	}
	if (bulwark > 0.01) {
		vec2 v = cells(p * 2.7 + 3.0);
		float keep = y * 0.45 + 0.75 * v_up + (vn(p * 1.6) - 0.5) * 0.2;
		if (keep > 0.55 && v.y <= plates) {
			if (v.x > 0.09) {
				lay(al, em, a, vec3(0.46, 0.46, 0.48) * (0.8 + 0.3 * vn(p * 20.0)) * (v.x < 0.15 ? 1.5 : 1.0), 0.20, bulwark);
			} else {
				lay(al, em, a, vec3(0.02), 0.0, 0.85 * bulwark);
			}
		}
	}
	if (volatile_k > 0.01) {
		float r = abs(vn(p * vec3(3.4, 3.0, 3.4) + 7.0) - 0.5);
		float g = smoothstep(0.48, 0.66, vn(p * 1.7 + 2.0) + 0.25 * (1.0 - abs(y - 0.45) * 2.0));
		float beat = 0.72 + 0.28 * sin(pulse);
		if (g > 0.35) {
			if (r < 0.014 * far) {
				lay(al, em, a, vec3(1.35, 0.75, 0.25) * beat, 1.0, 0.95 * volatile_k);
			} else if (r < 0.034 * far) {
				lay(al, em, a, vec3(0.75, 0.22, 0.04) * beat, 0.9, 0.75 * g * volatile_k);
			} else if (r < 0.07) {
				lay(al, em, a, vec3(0.05, 0.02, 0.01), 0.0, 0.45 * g * volatile_k);
			}
		}
	}
	if (splitting > 0.01) {
		float s = abs(x + (vn(vec3(p.y * 5.0, 1.0, 2.0)) - 0.5) * 0.22);
		float w = (0.016 + 0.045 * seam) * far;
		if (s < w) {
			lay(al, em, a, vec3(0.74, 0.55, 0.96) * (0.85 + 0.15 * sin(TIME * 3.0)), 0.9, 0.88 * splitting);
		} else if (s < w * 2.8) {
			lay(al, em, a, vec3(0.28, 0.15, 0.45), 0.6, 0.45 * splitting);
		}
	}
	if (swift > 0.01) {
		float n = vn(vec3(x * 1.3 + TIME * 4.0, p.y * 17.0, dot(p, vec3(1.0) - abs(side)) * 1.5));
		if (n > 0.86) {
			lay(al, em, a, vec3(0.38, 0.66, 0.60), 0.6, 0.32 * swift);
		}
	}

	// ---- what you did to it
	if (melting_point > 0.01) {
		vec2 v = cells(p * vec3(3.6, 3.0, 3.6) + 5.0);
		float w = (0.045 + 0.02 * sin(TIME * 2.6 + v.y * 6.0)) * far;
		if (v.x < w) {
			lay(al, em, a, vec3(1.30, 0.86, 0.32), 1.0, 0.92 * melting_point);
		} else if (v.x < w * 2.1) {
			lay(al, em, a, vec3(0.92, 0.26, 0.04), 1.0, 0.85 * melting_point);
		} else {
			lay(al, em, a, vec3(0.07, 0.035, 0.03), 0.0, 0.42 * melting_point);
		}
	}
	if (poison > 0.01) {
		float drip = vn(vec3(p.x * 12.0, 0.0, p.z * 12.0));
		float bare = 0.40 - 0.30 * poison_over;
		float line = 1.0 - (0.18 + 0.82 * poison_reach) * max(drip - bare, 0.0) * (1.9 + 0.9 * poison_over);
		if (drip > bare && y > line) {
			float s = vn(p * vec3(12.0, 5.0, 12.0) + vec3(0.0, numbing_venom > 0.5 ? 0.0 : TIME * 0.8, 0.0));
			bool lip = y - line < 0.03;
			vec3 slime = lip ? vec3(0.50, 0.82, 0.22) : mix(vec3(0.16, 0.36, 0.08), vec3(0.42, 0.70, 0.16), s);
			vec3 ice = y - line < 0.05 ? vec3(0.86, 1.0, 0.94) : mix(vec3(0.10, 0.46, 0.38), vec3(0.55, 0.96, 0.76), smoothstep(0.25, 0.9, s + rim * 0.5));
			lay(al, em, a, mix(slime, ice, numbing_venom), 0.35, (lip ? 0.88 : 0.74) * poison);
		}
	}
	if (burn > 0.01) {
		float n = vn(p * vec3(8.0, 3.4, 8.0) - vec3(0.0, TIME * 2.6, 0.0)) * 0.65 + vn(p * vec3(17.0, 8.0, 17.0) - vec3(0.0, TIME * 4.5, 0.0)) * 0.35;
		float v = n - y * mix(0.62, 0.22, burn) - (1.0 - min(burn * 4.0, 1.0)) * 0.3;
		if (v > 0.585) {
			lay(al, em, a, mix(mix(vec3(1.25, 0.85, 0.28), vec3(0.90, 1.25, 0.35), toxic_flare), vec3(1.25), white), 1.0, 0.85);
		} else if (v > 0.515) {
			lay(al, em, a, mix(mix(vec3(1.05, 0.38, 0.07), vec3(0.28, 0.95, 0.08), toxic_flare), vec3(0.80, 0.90, 1.10), white), 1.0, 0.75);
		} else if (v > 0.45) {
			lay(al, em, a, mix(mix(vec3(0.50, 0.10, 0.03), vec3(0.05, 0.36, 0.04), toxic_flare), vec3(0.35, 0.48, 0.80), white), 0.9, 0.5);
		}
	}
	if (chill > 0.01) {
		float n = vn(p * 9.0) * 0.55 + vn(p * 22.0) * 0.45;
		float cov = n + 0.2 * max(v_up, 0.0) - (y / max(chill_reach, 0.05)) * 0.36;
		if (cov > 0.32) {
			lay(al, em, a, vec3(0.62, 0.78, 0.92), 0.18, (cov > 0.40 ? 0.58 : 0.3) * chill);
		}
	}
	if (frozen > 0.01) {
		float n = vn(p * 5.0);
		lay(al, em, a, mix(vec3(0.30, 0.48, 0.68), vec3(0.72, 0.88, 1.0), smoothstep(0.35, 1.0, rim * 0.8 + v_up * 0.35)), 0.25, (0.50 + 0.30 * rim) * frozen);
		if (abs(n - 0.5) < 0.018) {
			lay(al, em, a, vec3(0.78, 0.92, 1.0), 0.4, 0.7 * frozen);
		}
		if (faultline > 0.01) {
			vec2 v = cells(p * 2.6 + 8.0);
			if (v.x < 0.035 * far) {
				lay(al, em, a, vec3(1.0, 0.82, 1.25), 1.0, 0.95 * faultline);
			} else if (v.x < 0.095 * far) {
				lay(al, em, a, vec3(0.50, 0.16, 1.0), 1.0, 0.85 * faultline);
			}
		}
	}
	if (siphon > 0.01) {
		float r = abs(vn(p * vec3(4.5, 2.6, 4.5) + 5.0) - 0.5);
		if (r < (0.018 + 0.026 * open_vein + 0.012 * boiling_blood) * far) {
			float beat = 0.5 + 0.5 * sin(TIME * (7.0 + 7.0 * open_vein) + p.y * 7.0);
			vec3 vein = siphon_color * mix(red_body ? 0.65 : 0.42, red_body ? 1.2 : 1.0, beat);
			vein = mix(vein, mix(vec3(0.95, 0.12, 0.05), vec3(1.25, 0.72, 0.28), beat), boiling_blood);
			vein = mix(vein, mix(siphon_color, vec3(0.38, 1.0, 0.12), step(fract(TIME * 1.2 + p.y * 2.2), 0.55)), leech);
			lay(al, em, a, vein, 0.9, 0.82 * siphon);
		}
		if (boiling_blood > 0.01 && r < 0.13) {            // bubbles swell on the veins and burst
			vec3 g = floor(p * 9.0);
			float life = fract(TIME * 1.2 + hash(g));
			if (hash(g + 9.0) > 0.66 && length(fract(p * 9.0) - 0.5) < 0.55 * life) {
				lay(al, em, a, life > 0.82 ? vec3(1.2, 0.85, 0.65) : vec3(0.95, 0.22, 0.16), 0.8, 0.9 * boiling_blood);
			}
		}
	}
	if (shock > 0.01) {
		float tick = floor(TIME * 10.0);
		vec3 q = p * 3.6 + vec3(0.0, tick * 0.37, tick * 0.61);
		float r = abs(vn(q) - 0.5) + abs(vn(q * 2.1 + 9.0) - 0.5) * 0.4;
		if (vn(p * 2.2 + tick * 1.7) > 0.5 - 0.35 * stored) {
			if (r < (0.030 + 0.045 * stored) * far) {
				lay(al, em, a, mix(vec3(1.3, 1.25, 0.85), vec3(1.0, 1.2, 1.35), superconductor), 1.0, 0.95 * shock);
			} else if (r < (0.06 + 0.08 * stored) * far) {
				lay(al, em, a, mix(vec3(0.95, 0.72, 0.2), vec3(0.15, 0.50, 1.15), superconductor), 1.0, (0.5 + 0.3 * superconductor) * shock);
			}
		}
	}

	if (a < 0.03) {
		discard;
	}
	ALBEDO = al;
	EMISSION = em + al * 0.10;
	ROUGHNESS = 0.7;
	ALPHA = a;
}
