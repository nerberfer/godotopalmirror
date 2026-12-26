// A thin thread of falling sand, the same in the room (sand_stream) and in the floors above it (ruin_sky), so it runs on through the hole.
// x: across it, -1 to 1. down: metres under the hole it comes through (less than 0 above it).
float thread_hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

// 0 where there's no sand, else how bright the grain is
float thread(float x, float down) {
	float wide = mix(0.34, 1.0, smoothstep(0.0, 15.0, down));                 // (it spreads and thins as it falls)
	float grain = 0.0;
	for (float k = 0.0; k < 2.0; k++) {
		float fall = down - TIME * (6.0 + 2.5 * k);
		vec2 g = floor(vec2((x * 0.5 + 0.5) * 18.0 + k * 31.0, fall * 5.0));      // grains, drawn out by their speed
		float gust = 0.6 + 0.4 * sin(fall * 1.3 + sin(TIME * 0.7) * 2.0);
		if (thread_hash(g) < (1.0 - abs(x) / wide) * mix(1.0, 0.55, clamp(down / 15.0, 0.0, 1.0)) * gust) grain = mix(0.8, 1.2, thread_hash(g + 7.0));
	}
	return grain;
}
