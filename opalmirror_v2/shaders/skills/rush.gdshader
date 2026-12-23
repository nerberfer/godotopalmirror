// The world as you rush through it: the room smears outward (Phantom) and thin lines run in from the screen's edges
// (Momentum Edge, Swing Weight). Under the weapon and the HUD; the middle of the screen stays clear.
shader_type canvas_item;
render_mode unshaded;
uniform sampler2D screen : hint_screen_texture, filter_nearest, repeat_disable;
uniform float smear = 0.0;
uniform float lines = 0.0;
uniform float aspect = 1.78;

float hash(float n) {
	return fract(sin(n * 127.1) * 43758.5453);
}

void fragment() {
	vec2 from = SCREEN_UV - 0.5;
	float r = length(from * vec2(aspect, 1.0));
	vec3 c = textureLod(screen, SCREEN_UV, 0.0).rgb;
	if (smear > 0.0) {
		float k = smear * smoothstep(0.30, 0.95, r) * 0.10;       // light, and only at the sides: every dash does it
		vec3 s = c;
		for (int i = 1; i < 8; i++) {
			s += textureLod(screen, 0.5 + from * (1.0 - k * float(i) / 7.0), 0.0).rgb;
		}
		c = mix(c, s / 8.0 * vec3(0.95, 1.01, 1.04), smoothstep(0.28, 0.60, r));
	}
	if (lines > 0.0) {
		float ang = atan(from.y, from.x * aspect) / 6.28318 + 0.5;
		float n = 150.0;
		float id = floor(ang * n);
		float t = floor(TIME * 16.0);
		float on = step(1.0 - 0.38 * lines, hash(id + t * 3.7));
		float start = mix(0.80, 0.36, lines * hash(id + t * 1.3 + 9.0));     // how far in it reaches
		float thin = step(abs(fract(ang * n) - 0.5), 0.10 + 0.10 * lines);
		c = mix(c, vec3(0.86, 0.97, 1.0), on * thin * smoothstep(start, start + 0.25, r) * (0.25 + 0.30 * lines));
	}
	COLOR = vec4(c, 1.0);
}
