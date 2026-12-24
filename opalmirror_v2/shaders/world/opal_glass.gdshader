shader_type spatial;
render_mode unshaded, shadows_disabled;
// The Opal Mirror's glass (exit_portal.gd). UV = metres from the glass's centre. Cells of fire set at different depths
// and tilts, so each one lights and changes colour as you move. The colours are picked as seen on screen.
uniform float awake = 1.0;        // 0 = asleep: dark, almost grey; between, it lights up from the middle out
uniform float cracks = 0.0;       // 1 = broken: cracks run out from a blow, the light gone violet (the hub's sandbox mirror)
uniform vec2 half_size = vec2(0.66, 1.08);
varying vec3 lpos;
varying vec3 lcam;
const float PX = 52.0;

float h1(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
vec2 h2(vec2 p) { return vec2(h1(p), h1(p + 17.7)); }
float vn(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h1(i), h1(i + vec2(1, 0)), f.x), mix(h1(i + vec2(0, 1)), h1(i + vec2(1, 1)), f.x), f.y); }

vec3 fire(float t) {
	t = fract(t) * 6.0;
	if (t < 1.0) return vec3(0.35, 0.92, 1.0);
	if (t < 2.0) return vec3(0.45, 1.0, 0.78);
	if (t < 3.0) return vec3(0.42, 0.55, 1.0);
	if (t < 4.0) return vec3(0.72, 0.50, 1.0);
	if (t < 5.0) return vec3(1.0, 0.58, 0.86);
	return vec3(0.72, 0.96, 0.92);
}

// x: how brightly the cell under q burns seen along v, yzw its colour
vec4 cells(vec2 q, float s, vec2 v, float seed) {
	q = q * s + seed; vec2 b = floor(q); float d = 9.0; vec2 id = b;
	for (int j = -1; j <= 1; j++) for (int i = -1; i <= 1; i++) {
		vec2 c = b + vec2(float(i), float(j)); float e = length(c + h2(c) - q); if (e < d) { d = e; id = c; }
	}
	vec2 tilt = (h2(id + 3.1) - 0.5) * 2.0;
	float r = h1(id + 9.4);
	float ph = dot(v, tilt) * 2.2 + r * 6.28 + TIME * 0.35;
	float lit = pow(max(cos(ph), 0.0), 3.0);
	return vec4(floor(lit * 4.0 + 0.5) / 4.0, fire(r * 3.0 + dot(v, tilt) * 0.5 + TIME * 0.015));
}

void vertex() { lpos = VERTEX; lcam = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz; }

void fragment() {
	vec2 p = (floor(UV * PX) + 0.5) / PX;
	// how awake this spot is, with a bright front running out to the rim
	float r = length(p / half_size) + (vn(p * 6.0) - 0.5) * 0.25;
	float lit = smoothstep(r - 0.05, r + 0.25, awake * 1.45 - 0.1);
	float front = lit * (1.0 - lit) * 4.0 * step(0.001, awake) * step(awake, 0.999);
	lit = floor(lit * 4.0 + 0.5) / 4.0;
	front = floor(front * 3.0 + 0.5) / 3.0;
	vec3 v3 = normalize(lcam - lpos);
	vec2 v = v3.xy / max(abs(v3.z), 0.25);
	vec2 q1 = p - v * 0.10, q2 = p - v * 0.38 + 3.0;
	float t = TIME * 0.05;
	float n = vn(q2 * 2.2 + vec2(t, -t * 1.7)) * 0.6 + vn(q2 * 5.0 - t * 2.0) * 0.4;
	float band = floor(n * 7.0) / 7.0;
	vec3 deep = mix(vec3(0.02, 0.07, 0.15), vec3(0.10, 0.36, 0.52), smoothstep(0.1, 0.65, band));
	deep = mix(deep, vec3(0.36, 0.74, 0.82), smoothstep(0.62, 0.85, band));
	// the fire lies in slanting flakes, bent by the clouds round it
	vec2 w = (vec2(vn(p * 3.0), vn(p * 3.0 + 9.0)) - 0.5) * 0.35;
	mat2 sl = mat2(vec2(0.82, -0.57), vec2(0.57 * 0.45, 0.82 * 0.45));
	vec4 a = cells(sl * (q2 + w), 3.6, v, 0.0), b = cells(sl * (q1 + w), 6.5, v, 7.0);
	vec3 c = deep;
	c = mix(c, mix(a.yzw, vec3(0.45, 0.9, 1.0), 0.25) * 0.75, a.x * 0.6);
	c = mix(c, b.yzw * 1.05, b.x * 0.55);
	// light from far behind the glass, brightest at eye height
	vec2 far = (p - v * 0.7) / half_size;
	float core = smoothstep(1.0, 0.0, length(far * vec2(1.1, 0.9)));
	c += vec3(0.55, 0.85, 0.95) * floor(core * core * 5.0) / 5.0 * 0.55 * lit;
	// the polish: slanting reflections that slide as you walk past
	float g = p.x * 0.8 + p.y * 0.55 - v.x * 0.9;
	float sh = step(0.86, sin(g * 5.0)) * 0.20 + step(0.97, sin(g * 5.0 + 0.9)) * 0.25;
	c += sh * vec3(0.8, 0.95, 1.0) * mix(0.45, 1.0, lit);
	float rim = smoothstep(0.80, 1.02, length(p / half_size));
	c *= 1.0 - 0.45 * rim;
	float l = dot(c, vec3(0.3, 0.6, 0.1));
	vec3 sleep = mix(vec3(l), c, 0.35) * vec3(0.23, 0.24, 0.33);
	if (cracks > 0.0) {
		vec2 d = p - vec2(0.14, 0.22);
		float rr = length(d), a = (atan(d.y, d.x) + (vn(p * 4.0) - 0.5) * 0.9) / 6.2832 * 11.0;
		float spoke = abs(fract(a + h1(vec2(floor(a), 2.0)) * 0.5) - 0.5) * rr * 0.571;
		float seg = floor(a);
		float web = abs(rr - 0.18 - 0.62 * h1(vec2(seg, 5.0)) - 0.05 * fract(a));
		float line = step(min(spoke, web), 0.011);
		float glint = step(min(abs(spoke - 0.02), abs(web - 0.02)), 0.009);
		c = mix(c, vec3(dot(c, vec3(0.4, 0.4, 0.2))) * vec3(0.95, 0.55, 1.25), 0.75 * cracks);
		c = mix(c + glint * vec3(0.35, 0.2, 0.45), vec3(0.03, 0.01, 0.05), line * cracks);
	}
	vec3 o = mix(sleep, c, lit) + vec3(0.6, 0.9, 1.0) * front * 0.8;
	if (!OUTPUT_IS_SRGB) o = pow(max(o, 0.0), vec3(2.0));   // Forward+ wants linear colours
	ALBEDO = o;
}
