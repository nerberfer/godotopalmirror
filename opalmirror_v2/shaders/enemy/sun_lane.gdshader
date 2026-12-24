shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, cull_disabled;
// The Scarab Queen's ram lane (SunTell LANE): the floor cracked open, in GeodeRing's pixels. The cracks belong to the floor, so they
// stand still while the lane swings after you; molten light runs down them in arrowheads, the way she will come.
uniform vec3 tint : source_color = vec3(1.0, 0.56, 0.14);
uniform vec2 metres = vec2(4.2, 12.0);   // the quad's size
uniform float half_width = 1.5;
uniform float front = 0.0;               // metres of it broken so far
uniform float gone = -1.0;               // metres she has come along it
uniform float flow = 0.0;                // metres the light has run
uniform float power = 1.0;
varying vec3 world;

vec2 h2(vec2 p) {
	return fract(sin(vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)))) * 43758.5453);
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = (floor(world.xz * 20.0) + 0.5) / 20.0;
	vec2 g = floor(p * 1.7);
	vec2 f = fract(p * 1.7);
	float a = 9.0;
	float b = 9.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 o = vec2(float(x), float(y));
			float d = length(o + h2(g + o) - f);
			if (d < a) {
				b = a;
				a = d;
			} else if (d < b) {
				b = d;
			}
		}
	}
	vec2 l = vec2(abs(UV.x - 0.5), UV.y) * metres;           // across from the middle, along from her
	l = (floor(l * 20.0) + 0.5) / 20.0;
	float ahead = front - l.y + (h2(g).x - 0.5) * 1.2;       // it runs on along some stones first
	float broken = step(0.0, ahead) * smoothstep(0.3, 1.4, l.y) * (1.0 - smoothstep(metres.y - 1.6, metres.y, l.y));
	float lit = gone < 0.0 ? 1.0 : 1.0 - smoothstep(0.0, 4.5, gone - l.y);
	float inside = 1.0 - smoothstep(half_width - 0.05, half_width + 0.35, l.x);
	float run = fract((l.y + l.x * 0.9 - flow) / 2.4);        // 1 at an arrowhead's edge, trailing off behind it
	float pulse = smoothstep(0.45, 1.0, run);
	float seam = 1.0 - step(0.035 + 0.07 * pulse, b - a);
	float edge = 1.0 - smoothstep(0.0, 0.4, abs(l.x - half_width));
	float tear = 1.0 - smoothstep(0.0, 0.9, ahead);
	float v = seam * inside * (0.35 + 0.65 * pulse) + inside * pulse * 0.16 + edge * (0.14 + 0.5 * seam) + tear * (0.2 + 0.6 * seam) * inside;
	v = floor(v * lit * broken * 5.0 + 0.5) / 5.0;
	ALBEDO = mix(tint * vec3(1.0, 0.62, 0.4), vec3(1.0, 0.86, 0.5), clamp(v * 2.0 - 1.4, 0.0, 0.7));
	ALPHA = clamp(v * power, 0.0, 1.0);
}
