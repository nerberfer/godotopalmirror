shader_type spatial;
render_mode cull_disabled, shadows_disabled, specular_disabled, diffuse_lambert_wrap;
// A thin thread of sand falling from a broken roof (RuinLook._sand_stream). UV: across, metres down it; UV2: which strip, its length.
uniform vec3 colour : source_color = vec3(0.95, 0.77, 0.5);

float h2(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }

void vertex() { NORMAL = vec3(0.0, 1.0, 0.0); }

void fragment() {
	float x = abs(UV.x - 0.5) * 2.0;
	float wide = mix(0.3, 1.0, smoothstep(0.0, UV2.y, UV.y));             // (it spreads and thins as it falls)
	float fall = UV.y - TIME * (6.0 + 2.0 * UV2.x);
	vec2 g = floor(vec2(UV.x * 14.0 + UV2.x * 31.0, fall * 5.0));         // grains, drawn out by their speed
	float gust = 0.6 + 0.4 * sin(fall * 1.3 + sin(TIME * 0.7) * 2.0);
	if (h2(g) > (1.0 - x / wide) * mix(0.75, 0.3, UV.y / UV2.y) * gust) discard;
	ALBEDO = colour * mix(0.8, 1.2, h2(g + 7.0));
	EMISSION = colour * 0.05;
	ROUGHNESS = 1.0;
}
