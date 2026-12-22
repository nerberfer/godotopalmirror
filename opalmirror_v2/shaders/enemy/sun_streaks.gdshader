shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
// The light between the rays of the Scarab Queen's high pass (SunTell BLADE): streaks whipping both ways along a level line.
uniform vec3 tint : source_color = vec3(1.0, 0.56, 0.14);
uniform vec2 metres = vec2(5.2, 0.4);
uniform float flow = 0.0;
uniform float power = 1.0;

float rnd(float x) {
	return fract(sin(x * 91.7) * 4375.5);
}

void fragment() {
	float row = floor(UV.y * 13.0);
	float mid = 1.0 - abs(row - 6.0) / 6.5;
	float x = floor(UV.x * metres.x * 14.0) / (metres.x * 14.0);
	float way = mod(row, 2.0) * 2.0 - 1.0;
	float s = fract(way * x * (1.0 + floor(rnd(row) * 2.0)) - flow * (0.35 + 0.3 * rnd(row + 5.0)) + rnd(row + 2.0));
	float core = step(5.5, row) * step(row, 6.5);
	float ends = 1.0 - smoothstep(0.75, 1.0, abs(UV.x - 0.5) * 2.0);
	float v = floor((smoothstep(0.35, 1.0, s) * mid + 0.9 * core) * ends * 5.0) / 5.0;
	ALBEDO = mix(tint, vec3(1.0, 0.9, 0.65), core * 0.5);
	ALPHA = clamp(v * power, 0.0, 1.0);
}
