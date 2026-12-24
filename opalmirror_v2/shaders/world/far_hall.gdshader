shader_type spatial;
render_mode unshaded, shadows_disabled;
// A great window onto a hall far bigger than the room you stand in (RuinHeights.window): pointed arches one behind another, piers with a
// fire at each foot, light hanging in the dust. Worked out per pixel from the way you look, like ruin_sky, so it takes no space on the floor plan
// and there is nothing to climb into: iron bars across it say so. The mesh lies on the wall: x along it, y up from the sill, z out of the room.
uniform vec3 haze = vec3(0.62, 0.66, 0.6);           // the light in there
uniform vec3 flame = vec3(1.0, 0.47, 0.15);
uniform float fire = 0.0;                            // 0: a shaft of daylight falls into it. 1: something burns at its far end
uniform float bright = 1.0;
uniform vec3 stone_tint = vec3(1.0);
uniform sampler2D stone : source_color, filter_nearest_mipmap, repeat_enable;
instance uniform vec4 shape = vec4(4.0, 12.0, -1.0, 0.0);        // half its width, up to where it starts to close, the far floor from its sill, which hall
varying vec3 at;
varying flat vec3 cam;

const float HALF = 9.5;          // the far hall: half its width
const float SPRING = 19.0;       // its piers' height
const float BAY = 8.0;
const int BAYS = 9;
const float WALL = 1.9;          // how thick the wall between is
const float RIB = 1.1;

// how far q is outside a pointed opening, `half_w` to each side, closing from `up`
float arch(vec2 q, float half_w, float up) {
	if (q.y < up) return abs(q.x) - half_w;
	return length(vec2(abs(q.x) + half_w * 0.5, q.y - up)) - half_w * 1.5;
}

vec3 masonry(vec2 uv, float t, float facing) {
	float texel = 4.0 / float(textureSize(stone, 0).x);
	return textureLod(stone, uv / 4.0, clamp(log2(t * 0.0026 / max(facing, 0.08) / texel), 0.0, 5.0)).rgb * stone_tint;
}

// the light hanging at p (y from the far hall's floor)
float glow(vec3 p) {
	float side = shape.w > 0.5 ? -1.0 : 1.0;
	vec3 axis = vec3(side * mix(-1.0, 5.0, p.y / 34.0), p.y, 34.0 + p.y * 0.25);
	float beam = exp(-dot(p - axis, p - axis) / 18.0) * 2.0 + 0.05 + 0.5 * exp(-(74.0 - p.z) / 14.0) * exp(-abs(p.x) / 6.0);
	float burn = exp(-max(72.0 - p.z, 0.0) / 19.0) * exp(-max(p.y - 5.0, 0.0) / 13.0) * 1.5 + 0.05;
	return mix(beam, burn, fire);
}

// what the fires at the piers' feet throw on p
float fires(vec3 p) {
	vec3 q = vec3(abs(p.x) - (HALF - 2.1), p.y - 1.5, (fract((p.z - WALL) / BAY) - 0.5) * BAY);
	return 1.0 / (0.7 + dot(q, q) * 0.55);
}

vec3 beyond(vec3 ro, vec3 rd) {                              // (ro.y from the far floor)
	float t0 = (WALL - ro.z) / rd.z;
	float t_floor = rd.y < -1e-4 ? -ro.y / rd.y : 1e5;
	float t_side = abs(rd.x) > 1e-4 ? (HALF * sign(rd.x) - ro.x) / rd.x : 1e5;
	float t_end = (WALL + BAY * float(BAYS) - ro.z) / rd.z;
	float t = min(t_end, min(t_floor, t_side));
	vec3 spark = vec3(0.0);
	vec3 surf = vec3(0.0);
	vec3 own = vec3(0.0);
	bool hit = false;
	for (int k = 0; k < BAYS; k++) {                         // the ribs, one behind another, with a pier's shaft down each side
		float tk = (WALL + (float(k) + 0.5) * BAY - RIB * 0.5 - ro.z) / rd.z;
		if (tk > t) break;
		vec3 q = ro + rd * tk;
		float d = arch(q.xy, HALF, SPRING);
		if (d > -RIB) {
			t = tk;
			surf = masonry(d > 0.0 ? q.xz : q.xy, tk, 0.7) * (d > 0.0 ? 0.35 : (d > -RIB * 0.45 ? 1.0 : 2.0)) * (0.75 + 0.25 * step(0.1, abs(d + RIB * 0.45)));
			hit = true;
			break;
		}
		float te = tk + RIB / rd.z;
		q = ro + rd * te;
		if (te < t && arch(q.xy, HALF, SPRING) > -RIB) {
			t = te;
			surf = masonry(q.yz, te, 0.4) * 0.55;
			hit = true;
			break;
		}
		vec2 c = vec2(abs(q.x) - (HALF - 2.1), q.y - 1.5) / vec2(1.0, 1.5);
		spark += flame * (step(length(c), 0.13) * 9.0 + 0.05 / (0.06 + dot(c, c)) * step(length(c), 2.4) * (1.0 - length(c) / 2.4)) * exp(-tk * 0.012);
	}
	vec3 p = ro + rd * t;
	if (!hit) {
		if (t == t_floor) {
			surf = masonry(p.xz, t, -rd.y) * 1.1;
			own = haze * 0.35 * glow(vec3(p.x, 6.0, p.z)) * exp(-abs(p.x) / 3.0);              // (wet)
		} else if (t == t_side) {
			float u = (fract((p.z - WALL) / BAY + 0.5 - 0.5) - 0.0) * BAY;
			u = u > BAY * 0.5 ? u - BAY : u;                    // from the middle between two piers
			float low = arch(vec2(u, p.y), 2.5, 7.0);
			float v = mod(u + 1.15, 2.3) - 1.15;
			float mid = abs(u) < 2.9 ? arch(vec2(v, p.y - 13.0), 0.72, 1.9) : 1.0;
			float top = arch(vec2(u, p.y - 18.0), 1.2, 3.2);
			if (p.y > 13.0 && mid < 0.0 || low < 0.0) {              // into the aisle, or the gallery over it
				float ta = t + 4.5 / max(abs(rd.x), 0.05);
				vec3 a = ro + rd * ta;
				surf = masonry(a.zy * vec2(1.0, -1.0), ta, abs(rd.x)) * 0.3 * smoothstep(-0.1, -1.6, low);
			} else if (p.y > 18.0 && top < 0.0) {
				own = haze * mix(0.6, 0.1, fire) * step(0.07, abs(u));
			} else {
				surf = masonry(vec2(p.z, -p.y), t, abs(rd.x)) * (min(abs(low), p.y > 12.8 ? min(abs(mid), 9.0) : 9.0) < 0.35 ? 1.5 : 0.9);
				surf *= abs(p.y - 12.2) < 0.25 ? 1.8 : 1.0;           // a string course
			}
		} else {                                               // the far end: tall lights over a door
			float v = mod(p.x + 2.6, 5.2) - 2.6;
			float w = abs(p.x) < 7.8 ? arch(vec2(v, p.y - 9.0), 1.5, abs(p.x) < 2.6 ? 11.0 : 8.0) : 1.0;
			surf = masonry(vec2(p.x, -p.y), t, 1.0);
			if (p.y > 9.0 && w < 0.0 && abs(v) > 0.09) own = haze * mix(1.3, 0.0, fire);
			if (arch(p.xy, 3.2, 5.0) < 0.0) own += flame * fire * 3.0;
		}
	}
	vec3 lit = surf * (haze * (0.05 + glow(p) * 1.6 + 0.35 * fire * exp(-p.z / 40.0)) + flame * fires(p) * 2.6) * bright;
	vec3 c = lit + own * bright;
	float seen = max(t - t0, 0.0);
	float air = 0.0;
	for (int k = 0; k < 10; k++) {
		float s = (float(k) + 0.5) / 10.0;
		air += glow(ro + rd * (t0 + seen * s)) * exp(-seen * s * 0.014);
	}
	return c * exp(-seen * 0.02) + haze * bright * air * seen / 10.0 * mix(0.022, 0.017, fire) + spark * bright;
}

void vertex() {
	at = VERTEX;
	cam = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
}

void fragment() {
	float half_w = shape.x;
	if (arch(at.xy, half_w, shape.y) > 0.0) discard;
	vec3 rd = normalize(at - cam);
	if (rd.z < 0.001) discard;
	vec3 c;
	vec3 q = at + rd * (0.55 / rd.z);                         // the wall's thickness: two steps in, the inner one catching the light beyond
	vec3 r = at + rd * (WALL / rd.z);
	float d = max(arch(q.xy, half_w, shape.y), -q.y);
	float e = max(arch(r.xy, half_w - 0.4, shape.y), 0.25 - r.y);
	vec3 bar = at + rd * (1.0 / rd.z);
	float near = length(at - cam);
	vec2 g = vec2(abs(fract(bar.x / 0.8 + 0.5) - 0.5) * 0.8, abs(fract(bar.y / 3.2) - 0.5) * 3.2);
	if (d > 0.0) {
		c = masonry(vec2(q.z + at.x, -q.y), near, 0.5) * haze * 0.05 * bright;
	} else if (d > -0.4) {
		c = masonry(vec2(q.x, -q.y), near, 1.0) * haze * 0.09 * bright;
	} else if (e > 0.0) {
		float along = clamp((r.z - 0.55) / 1.3, 0.0, 1.0);
		vec3 s = r;
		c = masonry(vec2(s.z * 0.6 + s.x, -s.y), near, 0.5) * mix(haze, flame, fire * 0.6) * bright * (0.35 + 0.65 * smoothstep(0.7, 0.0, e));
	} else {
		c = beyond(vec3(r.x, r.y - shape.z, r.z) - rd * 0.01, rd);
	}
	if (d <= -0.4 && (g.x < 0.032 || g.y < 0.045) && e < 1.4) {
		c = stone_tint * haze * bright * (g.x < 0.012 ? 0.05 : 0.012);
	}
	ALBEDO = c;
}
