shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
// The Sand Sentry's arc (sand_arc.gd): one mesh, COLOR.r says which layer a face is, COLOR.a how solid.
//   0.0  the core, exactly as thick as what hits you: UV.y 1 (middle) to 0 (rim)
//   0.4  flames licking up off it          UV.y 0 at the core to 1 at the tips
//   0.7  the wake it drags along behind    UV.y 0 at the core to 1 at the end
//   1.0  the rays from the eye that let it go
uniform sampler2D bands : source_color, filter_nearest, repeat_disable;
uniform float metres = 1.6;         // the arc's length now, so its pixels stay the same size as it grows

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	float px = max(metres / 0.03, 1.0);
	float x = (floor(UV.x * px) + 0.5) / px;
	float t = floor(TIME * 15.0) / 15.0;
	float heat = UV.y;
	float a = COLOR.a;
	if (COLOR.r < 0.2) {
		heat = clamp(UV.y + 0.25 * (noise(vec2(x * 60.0, t * 9.0)) - 0.5) * UV.y, 0.02, 0.98);
	} else if (COLOR.r < 0.55) {
		float y = (floor(UV.y * 12.0) + 0.5) / 12.0;
		// narrow tongues, each a point: every one flickers to its own height, on a slower swell along the arc
		float at = x * 38.0;
		float id = floor(at);
		float point = 1.0 - abs(fract(at) * 2.0 - 1.0);
		float tall = point * (0.25 + 0.9 * noise(vec2(id * 1.7, t * 4.0))) * (0.55 + 0.6 * noise(vec2(x * 9.0 - t * 1.5, 7.0))) + 0.09;
		if (y > tall) {
			discard;
		}
		heat = 0.92 - 0.75 * y / tall;
	} else if (COLOR.r < 0.85) {
		float y = (floor(UV.y * 22.0) + 0.5) / 22.0;
		float far = 0.25 + 0.75 * noise(vec2(x * 30.0, t * 2.0));
		if (y > far || noise(vec2(x * 110.0, y * 2.5 - t * 5.0)) < 0.25 + 0.6 * y / far) {
			discard;
		}
		heat = 0.8 * (1.0 - y / far) + 0.2;
	} else {
		if (noise(vec2(x * 34.0, 3.0)) < 0.5) {
			discard;
		}
		heat = 0.45 + 0.5 * UV.y;
	}
	ALBEDO = texture(bands, vec2(0.5, clamp(heat, 0.02, 0.98))).rgb;
	if (COLOR.r > 0.2) {
		a *= smoothstep(0.4, 1.6, -VERTEX.z);          // thins out as it passes your face; the core never does
	}
	ALPHA = a;
}
