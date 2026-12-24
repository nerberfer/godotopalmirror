// A skill that is ready or running, on what you hold and on your hands (Drayton, Dec 23 2026: skills should be seen, not
// read off the HUD). SkillLooks lays it over the hands', weapon's, shield's and staff's own materials (material_overlay)
// and takes it off again when nothing is on. Each uniform is 0 (off) .. 1; each skill keeps to its own part.
shader_type spatial;
render_mode cull_back, depth_draw_never, shadows_disabled;

uniform vec3 size = vec3(1.0);      // the part's own scale, so patterns aren't stretched with it
uniform int part = 0;               // SkillLooks.ARM, HEAD, HAFT, SHIELD, STAFF

uniform float current = 0.0;        // Live Current: sparks over your hands
uniform float frenzy = 0.0;         // Blood Frenzy: veins climbing your arm
uniform float grit = 0.0;           // Grit: stone
uniform float hearth = 0.0;         // Hearthside: firelight on your hands
uniform vec3 siphon_color = vec3(1.0, 0.37, 0.77);   // EnemyStatus.C_SIPHON

uniform float edge = 0.0;           // Killer Instinct: the cutting edge
uniform vec3 edge_a;
uniform vec3 edge_b;
uniform float edge_out = 0.0;
uniform bool edge_all = false;     // a mace or spear has no long edge: seams of light over the whole head
uniform float riptide = 0.0;        // Riptide: water
uniform float polish = 0.0;         // Full Strength: clean steel
uniform float spellblade = 0.0;     // Spellblade: the spell's colour
uniform vec3 spell_color = vec3(0.75, 0.6, 1.0);

uniform float aegis = 0.0;          // Aegis Strike: the shield's rim lit
uniform float bastion = 0.0;        // Bastion: the rim fills from the bottom
uniform float iron = 0.0;           // Iron Colossus: plates
uniform float charge = 0.0;         // Open Channel, Grand Finale: the staff's head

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
	v_at = VERTEX * size;
	vec4 v = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	v.xyz *= 0.998;
	POSITION = PROJECTION_MATRIX * v;
}

void fragment() {
	vec3 p = floor(v_at / 0.0035) * 0.0035;
	float rim = 1.0 - abs(dot(NORMAL, VIEW));
	vec3 al = vec3(0.0);
	vec3 em = vec3(0.0);
	float a = 0.0;

	if (part == 0) {
		float up_arm = clamp(length(p) / 0.75, 0.0, 1.0);        // 0 at the fist, 1 where the arm leaves the screen
		if (grit > 0.01) {
			float n = vn(p * 34.0) * 0.6 + vn(p * 90.0) * 0.4;
			float crack = abs(vn(p * 21.0 + 7.0) - 0.5);
			if (up_arm < grit * 1.1) {                           // it sets from the fist up
				lay(al, em, a, crack < 0.022 ? vec3(0.12, 0.10, 0.09) : vec3(0.52, 0.47, 0.42) * (0.65 + 0.6 * n), 0.05, 0.93);
			}
		}
		if (hearth > 0.01) {
			float flick = 0.75 + 0.25 * vn(vec3(TIME * 7.0, 1.0, 2.0));
			lay(al, em, a, vec3(1.0, 0.50, 0.14), 0.9, smoothstep(0.35, 0.95, rim) * 0.75 * flick * hearth);
			float ember = vn(p * 60.0 - vec3(0.0, TIME * 1.6, 0.0));
			if (ember > 0.83) {
				lay(al, em, a, vec3(1.2, 0.72, 0.25), 1.0, 0.8 * hearth);
			}
		}
		if (frenzy > 0.01 && up_arm < frenzy * 1.05) {
			float r = abs(vn(p * vec3(46.0, 46.0, 28.0) + 5.0) - 0.5);
			float beat = 0.55 + 0.45 * sin(TIME * 9.0 - up_arm * 14.0);
			if (r < 0.026) {
				lay(al, em, a, siphon_color * mix(0.7, 1.35, beat), 1.0, 0.95);
			} else if (r < 0.055) {
				lay(al, em, a, siphon_color * 0.30, 0.8, 0.65);
			}
		}
		if (current > 0.01) {
			float tick = floor(TIME * 14.0);
			vec3 q = p * 26.0 + vec3(tick * 0.61, tick * 0.37, 0.0);
			float r = abs(vn(q) - 0.5) + abs(vn(q * 2.3 + 9.0) - 0.5) * 0.35;
			if (vn(p * 14.0 + tick * 1.7) > 0.42) {
				if (r < 0.045) {
					lay(al, em, a, vec3(1.3, 1.25, 0.85), 1.0, 0.95 * current);
				} else if (r < 0.09) {
					lay(al, em, a, vec3(0.95, 0.68, 0.15), 1.0, 0.6 * current);
				}
			}
		}
	}

	if (part == 1 || part == 2) {
		if (polish > 0.01) {
			float sweep = fract(TIME * 0.38) * 5.0 - 1.0;        // a glint runs over it every 2.6 s
			float line = abs((p.y + p.x * 0.6) / 0.22 - sweep);
			lay(al, em, a, vec3(0.92, 0.95, 1.0), 0.55, (part == 1 ? 0.20 + 0.30 * smoothstep(0.4, 0.9, rim) : 0.07) * polish);
			if (line < 0.16) {
				lay(al, em, a, vec3(1.0, 1.0, 1.0), 0.9, (line < 0.06 ? 0.85 : 0.45) * polish);
			}
		}
		if (spellblade > 0.01) {
			float flow = vn(p * vec3(30.0, 18.0, 30.0) - vec3(0.0, TIME * 2.4, 0.0));
			float k = part == 1 ? 1.0 : 0.6;
			lay(al, em, a, spell_color * 0.75, 1.0, (0.38 + 0.5 * smoothstep(0.3, 0.9, rim)) * k * spellblade);
			if (abs(flow - 0.5) < 0.022) {
				lay(al, em, a, mix(spell_color, vec3(1.0), 0.35), 1.0, 0.9 * k * spellblade);
			}
		}
		if (riptide > 0.01) {
			float wave = p.y * 95.0 - TIME * 9.0 + 5.0 * vn(p * 22.0 + vec3(0.0, 0.0, TIME * 1.5));
			float s = sin(wave);
			lay(al, em, a, vec3(0.12, 0.42, 0.55), 0.6, 0.45 * riptide);
			if (s > 0.80) {
				lay(al, em, a, vec3(0.80, 1.0, 1.05), 1.0, 0.9 * riptide);
			} else if (s > 0.35) {
				lay(al, em, a, vec3(0.34, 0.80, 0.95), 0.9, 0.6 * riptide);
			}
		}
	}
	if (part == 1 && edge > 0.01 && edge_all) {
		float seam = abs(vn(p * 38.0) - 0.5);
		if (seam < 0.012 + 0.022 * edge) {
			lay(al, em, a, vec3(1.25, 1.2, 1.05), 1.0, 0.5 + 0.5 * edge);
		} else if (seam < 0.035 + 0.045 * edge) {
			lay(al, em, a, vec3(1.0, 0.84, 0.50), 1.0, 0.25 + 0.45 * edge);
		}
	} else if (part == 1 && edge > 0.01) {
		vec3 ab = edge_b - edge_a;
		float d = length(p - edge_a - ab * clamp(dot(p - edge_a, ab) / max(dot(ab, ab), 0.000001), 0.0, 1.0)) - edge_out;
		if (d < 0.003 + 0.011 * edge) {
			lay(al, em, a, vec3(1.25, 1.2, 1.05), 1.0, 0.5 + 0.5 * edge);
		} else if (d < 0.008 + 0.040 * edge) {
			lay(al, em, a, vec3(1.0, 0.84, 0.50), 1.0, (0.25 + 0.45 * edge) * (vn(p * 70.0 + TIME * 3.0) > 0.35 ? 1.0 : 0.5));
		}
	}

	if (part == 3) {
		// the heater's own outline: straight sides, down to a point
		float half_w = 0.215 * sqrt(clamp((p.y + 0.332) / 0.30, 0.0, 1.0));
		bool brim = abs(p.x - 0.004) > half_w - 0.024 || p.y > 0.188;
		if (iron > 0.01) {
			vec2 q = vec2(abs(p.x - 0.004), p.y + 0.02);
			bool seam = abs(q.y) < 0.004 || (abs(q.x - 0.105) < 0.004) || q.x < 0.0025;
			vec2 r = vec2(mod(q.x + 0.018, 0.0525), mod(q.y + 0.018, 0.0525)) - 0.026;
			bool by_seam = abs(q.y) < 0.030 || abs(q.x - 0.105) < 0.030 || q.x < 0.028;
			float n = vn(p * 60.0) * 0.6 + vn(p * vec3(14.0, 130.0, 14.0)) * 0.4;
			lay(al, em, a, seam ? vec3(0.03) : vec3(0.40, 0.41, 0.45) * (0.65 + 0.65 * n), 0.12, 0.96 * iron);
			if (!seam && by_seam && length(r) < 0.0085) {
				lay(al, em, a, r.y > 0.0 ? vec3(0.78, 0.78, 0.82) : vec3(0.22), 0.25, iron);
			}
		}
		if (brim && bastion > 0.01) {
			float fill = (p.y + 0.332) / 0.555;
			if (bastion > 0.99) {
				lay(al, em, a, vec3(0.75, 1.0, 1.1) * (0.9 + 0.2 * sin(TIME * 8.0)), 1.0, 0.95);
			} else if (fill < bastion) {
				lay(al, em, a, bastion - fill < 0.05 ? vec3(1.1, 1.2, 1.2) : vec3(0.42, 0.72, 0.85), 1.0, 0.85);
			}
		}
		if (brim && aegis > 0.01) {
			lay(al, em, a, vec3(1.15, 0.86, 0.38) * (0.85 + 0.2 * sin(TIME * 5.0)), 1.0, 0.95 * aegis);
		}
	}

	if (part == 4 && charge > 0.01) {
		float up = smoothstep(0.10, 0.55, p.y);                  // most at its head
		float flow = abs(vn(p * vec3(40.0, 16.0, 40.0) - vec3(0.0, TIME * 3.5, 0.0)) - 0.5);
		lay(al, em, a, spell_color, 1.0, up * (0.20 + 0.5 * smoothstep(0.3, 0.9, rim)) * charge);
		if (flow < 0.045 && p.y > -0.05) {
			lay(al, em, a, mix(spell_color, vec3(1.1), 0.5), 1.0, (0.35 + 0.6 * up) * charge);
		}
	}

	if (a < 0.03) {
		discard;
	}
	ALBEDO = al;
	EMISSION = em;
	ROUGHNESS = 0.6;
	ALPHA = a;
}
