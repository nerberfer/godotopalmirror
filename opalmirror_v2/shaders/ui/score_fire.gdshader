shader_type canvas_item;
// The fire behind the combo score (style_panel.gd), in whole UI pixels: none for a short timer, licks of flame as it grows, opal at
// the longest. It burns down with the time left. Dark at its foot, so the digits stay the brightest thing.
uniform vec2 size = vec2(60.0, 40.0);
uniform float height = 0.0;        // px the flames reach over the digits' foot
uniform float heat = 0.0;
uniform float flare = 0.0;         // 1 -> 0 as the fire steps up
uniform float clock = 0.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
vec3 opal_ramp(float t) {                                                // teal, blue, violet, rose: an opal's cool side
	t = clamp(t, 0.0, 1.0) * 3.0;
	if (t < 1.0) return mix(vec3(0.16, 0.72, 0.7), vec3(0.24, 0.44, 0.92), t);
	if (t < 2.0) return mix(vec3(0.24, 0.44, 0.92), vec3(0.62, 0.36, 0.92), t - 1.0);
	return mix(vec3(0.62, 0.36, 0.92), vec3(1.0, 0.56, 0.74), t - 2.0);
}

void fragment() {
	vec2 p = floor(UV * size);
	float up = size.y - p.y;                                             // px over the foot
	float h = up / max(height, 0.01);
	float side = clamp(min(p.x + 1.0, size.x - p.x) / 13.0, 0.0, 1.0);
	float sway = sin(clock * 1.9 + up * 0.16) * (0.3 + up * 0.03);
	float n = noise(vec2(p.x * 0.3 + sway * 0.4, p.y * 0.1 + clock * 3.0)) * 0.62
			+ noise(vec2(p.x * 0.62 + sway * 0.3, p.y * 0.2 + clock * 5.0)) * 0.38;
	float body = n * 1.75 - 0.12 - h * 0.92 - (1.0 - side) * (0.5 + h * 1.3) - smoothstep(7.0, 0.0, up) * 0.45;
	float hot = smoothstep(0.05, 0.4, body);
	vec3 fire = mix(vec3(0.6, 0.11, 0.05), vec3(0.98, 0.45, 0.12), hot);
	fire = mix(fire, vec3(1.0, 0.8, 0.4), smoothstep(0.4, 0.62, body));
	vec3 opal = opal_ramp(h * 0.75 + 0.35 * sin(p.x * 0.09 + clock * 0.9) + 0.1);
	opal = mix(opal, vec3(0.94, 0.95, 1.0), smoothstep(0.4, 0.7, body) * 0.6);
	vec3 c = mix(fire, opal, smoothstep(0.7, 1.0, heat));
	c *= mix(0.34, 1.0, smoothstep(9.0, 19.0, up));                      // (dark behind the digits)
	c = mix(c, vec3(1.0, 0.95, 0.86), flare * 0.5 * smoothstep(8.0, 20.0, up));
	COLOR = vec4(c, step(0.06, body) * step(0.5, height) * (0.55 + 0.4 * hot) * smoothstep(0.0, 9.0, up));
}
