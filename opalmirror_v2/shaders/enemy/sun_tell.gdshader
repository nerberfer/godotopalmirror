shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
// Where the Sunroller's next attack goes (SunTell), in flat pixels of glowing sand.
//   0  the ram's lane on the floor: chevrons running the way it will come (UV.y 0 at the beetle, 1 at the far end)
//   1  the high pass's blade: a level bar at head height, sand pouring off its lower edge (UV.y 0 top, 1 bottom)
//   2  the slam's ring on the floor
uniform int kind = 0;
uniform vec2 metres = vec2(3.0, 12.0);     // the quad's size, so its pixels stay square
uniform float k : hint_range(0.0, 1.0) = 0.0;   // the wind-up so far
uniform vec4 cold : source_color = vec4(0.72, 0.34, 0.08, 1.0);
uniform vec4 hot : source_color = vec4(1.0, 0.86, 0.45, 1.0);

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	vec2 cell = floor(UV * metres / 0.05);
	vec2 p = (cell + 0.5) * 0.05;               // metres into the quad
	float a = 0.0;
	float heat = k;
	float t = floor(TIME * 20.0) / 20.0;
	if (kind == 0) {
		float x = abs(p.x - metres.x * 0.5) / (metres.x * 0.5);
		float edge = step(0.93, x);
		float run = fract((p.y + x * 0.9 - t * mix(3.0, 9.0, k)) / 1.5);
		float chevron = step(run, 0.30) * step(0.12, x) * step(x, 0.80);
		a = max(edge * 0.9, chevron * 0.75);
		a *= step(p.y / metres.y, k * 2.2) * smoothstep(0.0, 0.08, UV.y) * smoothstep(1.0, 0.85, UV.y);
		a *= step(hash(cell + floor(t * 8.0)), 0.9);
	} else if (kind == 1) {
		float x = abs(UV.x - 0.5) * 2.0;
		float y = p.y;
		float core = step(y, 0.16);
		float drip = step(0.16, y) * step(hash(vec2(cell.x, 3.0) + floor(t * 10.0 - y * 6.0)), 0.42 * (1.0 - y / metres.y));
		a = max(core, drip * 0.8) * step(x, smoothstep(0.0, 0.45, k));
		heat = mix(k, 1.0, core * 0.6);
	} else {
		float r = length(p - metres * 0.5);
		float ring = metres.x * 0.5;
		float at = ring * 0.72;
		a = step(abs(r - at), 0.10 + 0.10 * k);
		// and arcs running out of it, the way the ring will go
		float run = fract((r - at - t * 2.4) / 0.7);
		a = max(a, step(at, r) * step(run, 0.22) * 0.55 * smoothstep(ring, at, r));
		a *= step(hash(cell + floor(t * 8.0)), 0.92);
	}
	if (a < 0.02) {
		discard;
	}
	ALBEDO = mix(cold.rgb, hot.rgb, clamp(heat + 0.25 * step(0.8, hash(cell + floor(t * 6.0))), 0.0, 1.0)) * 1.25;
	ALPHA = a * (0.45 + 0.5 * k);
}
