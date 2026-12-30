shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, shadows_disabled;
// Still Life's blades that hang behind the real one (tools/weapon_models/parts/heads.py): dusk-coloured glass, its rim lit,
// see-through in the middle. A pale line passes from the newest to the oldest now and then, as the strike did.
varying vec3 at;
varying vec3 lean;

float hash(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float noise(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y); }

void vertex() { at = VERTEX; lean = NORMAL; }

void fragment() {
	float face = clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0);
	float r = length(at.xy);
	float along = smoothstep(0.03, 0.22, r);
	float grain = noise(vec2(r * 150.0, atan(at.y, at.x) * 9.0));            // drawn out along the swing
	float pass = smoothstep(0.90, 0.985, 1.0 - abs(fract(TIME * 0.22 - r * 1.6) - 0.5) * 2.0);
	float rim = clamp(1.0 - abs(normalize(lean).z), 0.0, 1.0);                // its ground edges lean away from its flat
	rim = max(smoothstep(0.02, 0.12, rim), pow(1.0 - face, 1.4));
	vec3 c = mix(vec3(0.34, 0.24, 0.74), vec3(0.95, 0.50, 0.62), along);      // violet at the root to rose at the point: a sky after sunset
	c = mix(c, vec3(1.0, 0.84, 0.76), clamp(rim * 0.45 + pass * 0.8, 0.0, 1.0));
	ALBEDO = c * (0.85 + 0.35 * grain);
	ALPHA = clamp(0.50 + 0.15 * grain + 0.35 * rim + 0.4 * pass, 0.0, 0.95);
}
