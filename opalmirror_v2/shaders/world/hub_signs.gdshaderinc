// The hub's signs, on its banners and over its boss figures: 0 the opal, 1 shield (Guardian), 2 hook (Grappler), 3 star (Arcanist).
float seg(vec2 p, vec2 a, vec2 b) { vec2 d = b - a; return length(p - a - d * clamp(dot(p - a, d) / dot(d, d), 0.0, 1.0)); }

// Below 0 inside the sign, p from its middle with y up, about 1 across.
float mark(int sign, vec2 p) {
	if (sign == 1) {
		float side = abs(p.x) - 0.36 * sqrt(clamp((p.y + 0.5) / 0.55, 0.0, 1.0));
		float body = max(side, p.y - 0.42);
		return max(body, -max(abs(p.x) - 0.04, abs(p.y) - 0.3));
	}
	if (sign == 2) {
		float shaft = seg(p, vec2(0.0, 0.5), vec2(0.0, -0.2)) - 0.055;
		float claw = abs(length(p - vec2(0.0, -0.12)) - 0.33) - 0.055;
		claw = max(claw, p.y + 0.12);
		float tips = min(seg(p, vec2(-0.33, -0.12), vec2(-0.2, 0.04)), seg(p, vec2(0.33, -0.12), vec2(0.2, 0.04))) - 0.05;
		return min(min(shaft, claw), min(tips, abs(length(p - vec2(0.0, 0.42)) - 0.1) - 0.03));
	}
	if (sign == 3) {
		vec2 q = abs(p);
		float star = min(q.x * 3.2 + q.y, q.x + q.y * 3.2) - 0.48;
		return min(star, abs(length(p) - 0.4) - 0.03);
	}
	vec2 q = abs(p);
	float gem = q.x * 1.45 + q.y - 0.5;
	return max(gem, -(abs(gem + 0.14) - 0.035));
}
