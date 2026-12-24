// The hub's signs on its banners and rugs: 0 the opal, 1 shield (Guardian), 2 claw (Grappler), 3 star (Arcanist).
float seg(vec2 p, vec2 a, vec2 b) { vec2 d = b - a; return length(p - a - d * clamp(dot(p - a, d) / dot(d, d), 0.0, 1.0)); }

// Below 0 inside the sign, p from its middle with y up, about 1 across.
float mark(int sign, vec2 p) {
	if (sign == 1) {
		float side = abs(p.x) - 0.36 * sqrt(clamp((p.y + 0.5) / 0.55, 0.0, 1.0));
		float body = max(side, p.y - 0.42);
		return max(body, -max(abs(p.x) - 0.04, abs(p.y) - 0.3));
	}
	if (sign == 2) {
		vec2 q = vec2(abs(p.x), p.y);
		float cap = max(q.x * 0.35 + q.y - 0.46, max(q.x - 0.27, 0.16 - q.y));
		float mid = max(q.x - 0.115 * clamp((q.y + 0.5) / 0.5, 0.0, 1.0), q.y - 0.12);
		vec2 o = q - vec2(0.1, 0.0);                     // the outer claw: a crescent, thick at the top
		float claw = max(length(o * vec2(1.0, 0.85)) - 0.36, 0.27 - length((o + vec2(0.06, 0.03)) * vec2(1.0, 0.85)));
		claw = max(claw, max(-o.x + 0.06, -0.44 - q.y));
		return min(cap, min(mid, claw));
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
