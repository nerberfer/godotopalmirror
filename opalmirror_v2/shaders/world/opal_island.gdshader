shader_type spatial;
// The island beyond the last mirror (boss_island.gd): dark, quiet stone glass in great plates. Nothing on it shines or has a colour of
// its own until an attack lights it, or the live floor (LiveFloor) can't be read (Drayton, Dec 23 2026: "a little less wild looking").
// `warn` lights the seams of a ring that is about to break off.
#include "res://shaders/world/opal_sky.gdshaderinc"
uniform float warn = 0.0;
uniform vec3 seams = vec3(9.5, 13.0, 17.0);      // where its rings part (BossIsland.RINGS)
varying vec3 at;
varying vec3 wn;
const float TEXELS = 22.0;
vec2 h2(vec2 p) { return vec2(os_h(p + 2.3), os_h(p + 17.7)); }

void vertex() {
	at = VERTEX;
	wn = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
}

void fragment() {
	vec3 p = (floor(at * TEXELS) + 0.5) / TEXELS;
	vec2 px = floor(at.xz * TEXELS);
	vec3 n = normalize(wn);
	bool top = n.y > 0.8;
	vec2 q = top ? p.xz : vec2(atan(p.z, p.x) * 9.0, p.y);
	// great plates, a few metres across
	vec2 u = q * (top ? 0.36 : 0.8), g = floor(u), f = fract(u);
	float a = 9.0, b = 9.0;
	vec2 id = g;
	for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
		vec2 o = vec2(float(x), float(y));
		float d = length(o + h2(g + o) - f);
		if (d < a) { b = a; a = d; id = g + o; } else if (d < b) { b = d; }
	}
	float seam = b - a;
	float dith = os_dith(px);
	float shade = os_h(id + 5.0);
	vec3 c = mix(vec3(0.082, 0.076, 0.110), vec3(0.106, 0.098, 0.138), floor(shade * 3.0) / 2.0);
	vec3 v = normalize(INV_VIEW_MATRIX[3].xyz - (MODEL_MATRIX * vec4(p, 1.0)).xyz);
	vec3 tilt = normalize(n + (vec3(h2(id + 9.0), os_h(id)) - 0.5) * (top ? 0.12 : 0.5));
	float graze = pow(1.0 - clamp(dot(v, tilt), 0.0, 1.0), 2.0);
	// a sheen of the sky's own violet far off, where you look along it: no picture of the clouds
	c += vec3(0.17, 0.15, 0.25) * floor(graze * 5.0 + dith * 0.8) / 5.0 * (top ? 0.45 : 0.6);
	float line = 1.0 - step(0.04, seam);
	c = mix(c, vec3(0.040, 0.036, 0.060), line * 0.75);                    // its seams are dark: bright lines are his
	vec3 e = vec3(0.0);
	if (top) {
		// where its rings part: a double line, faint until it goes
		float r = length(p.xz) + 0.35 * (os_h(floor(vec2(atan(p.z, p.x) * 14.0, 3.0))) - 0.5);
		float d = min(abs(r - seams.x), abs(r - seams.y));
		float cut = 1.0 - step(0.07, d);
		c = mix(c, vec3(0.015, 0.01, 0.03), cut);
		c += vec3(0.07, 0.06, 0.10) * step(0.07, d) * (1.0 - step(0.13, d));
		c += vec3(0.30, 0.27, 0.42) * step(seams.z - 0.35, length(p.xz)) * step(0.4, os_h(px * 0.13));        // the rim catches light
		float hot = max(cut, max(line, (1.0 - smoothstep(0.0, 0.16, seam)) * 0.5));
		e = mix(vec3(0.9, 0.25, 0.6), vec3(1.0, 0.85, 0.95), hot) * floor(hot * warn * 5.0 + dith) / 5.0 * 1.05;
	} else {
		c *= mix(1.0, 0.35, smoothstep(0.0, 5.0, -p.y));
		e = vec3(0.9, 0.25, 0.6) * line * warn;
	}
	if (!OUTPUT_IS_SRGB) { c = pow(max(c, 0.0), vec3(2.0)); e = pow(max(e, 0.0), vec3(2.0)); }
	ALBEDO = c * 0.8;
	EMISSION = c * 0.55 + max(e, 0.0);
	ROUGHNESS = 0.55;
	SPECULAR = 0.25;
}
