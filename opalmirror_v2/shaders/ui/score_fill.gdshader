shader_type canvas_item;
// The combo score as a vessel (style_panel.gd): what is left of the combo timer fills its digits. `heat` is how long a full timer is
// (0 at 5 s, 1 at 15 s): gold, then molten, then opal. The dark outline and shadow keep their colour.
uniform float top = 0.0;           // the digits' own top and foot, in the label
uniform float foot = 17.0;
uniform float wide = 40.0;
uniform float level = 1.0;
uniform float heat = 0.0;
uniform float slosh = 0.0;         // 1 -> 0 after a hit
uniform float gift = 0.0;          // 1 -> 0 after a Flawless hit: a band of opal rises through what is left
uniform float low = 0.0;           // 0..1, a heartbeat in the last seconds
uniform float clock = 0.0;
varying vec2 at;

void vertex() { at = VERTEX; }

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
vec3 opal_ramp(float t) {                                                // pearl with aqua, rose and a little gold in it
	t = fract(t) * 4.0;
	if (t < 1.0) return mix(vec3(0.62, 0.95, 0.93), vec3(0.72, 0.8, 1.0), t);
	if (t < 2.0) return mix(vec3(0.72, 0.8, 1.0), vec3(1.0, 0.72, 0.88), t - 1.0);
	if (t < 3.0) return mix(vec3(1.0, 0.72, 0.88), vec3(1.0, 0.92, 0.72), t - 2.0);
	return mix(vec3(1.0, 0.92, 0.72), vec3(0.62, 0.95, 0.93), t - 3.0);
}

void fragment() {
	vec4 t = texture(TEXTURE, UV) * COLOR;
	if (dot(COLOR.rgb, vec3(0.33)) > 0.5) {
		vec2 p = floor(at * 2.0) * 0.5;                                  // (the UI's half pixels)
		float d = (p.y - top) / (foot - top);                            // 0 at the top of the digits, 1 at their foot
		float wave = (0.018 + 0.03 * heat + 0.13 * slosh) * sin(p.x * 0.42 + clock * (3.0 + 5.0 * heat))
				+ (0.012 + 0.02 * heat) * sin(p.x * 0.9 - clock * 4.3);
		float under = d - (1.0 - level) - (level > 0.985 && slosh < 0.02 ? -0.2 : wave * step(0.001, level));
		vec3 gold = mix(vec3(1.0, 0.925, 0.706), vec3(0.88, 0.62, 0.3), clamp(d, 0.0, 1.0));
		float n = noise(vec2(p.x * 0.22, p.y * 0.3 + clock * 1.6)) * 0.65 + noise(vec2(p.x * 0.5 + 9.0, p.y * 0.55 + clock * 2.6)) * 0.35;
		vec3 molten = mix(vec3(0.93, 0.33, 0.1), vec3(1.0, 0.72, 0.24), smoothstep(0.25, 0.55, n));
		molten = mix(molten, vec3(1.0, 0.97, 0.8), smoothstep(0.55, 0.78, n));
		vec3 opal = opal_ramp(n * 1.2 + p.x / max(wide, 20.0) * 0.8 - clock * 0.18);
		opal = mix(opal, vec3(1.0), smoothstep(0.66, 0.8, n));
		vec3 c = mix(gold, molten, smoothstep(0.2, 0.5, heat));
		c = mix(c, opal, smoothstep(0.7, 1.0, heat));
		c = mix(c, vec3(1.0, 0.98, 0.92), smoothstep(0.16, 0.0, under) * step(level, 0.985) * 0.9);     // its bright surface
		c = mix(c, vec3(1.0, 0.24, 0.16), low * 0.75);
		float band = smoothstep(0.45, 0.0, abs((1.0 - d) - (1.5 - 2.0 * gift))) * step(0.001, gift);
		c = mix(c, mix(opal_ramp(d * 0.8 + p.x / max(wide, 20.0)), vec3(1.0), 0.15), band);
		c += slosh * 0.25 * (1.0 - band);
		vec3 dry = mix(vec3(0.33, 0.25, 0.2), vec3(0.3, 0.3, 0.42), smoothstep(0.7, 1.0, heat));
		t.rgb = under >= 0.0 ? c : dry;
	}
	COLOR = t;
}
