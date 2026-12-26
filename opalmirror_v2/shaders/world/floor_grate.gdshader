shader_type spatial;
// An iron grate let into the floor (RuinIrons.grates): one flat quad. The gaps between the bars are looked into, so the bars have
// sides and the drain under them is as deep as it looks. UV is in metres from the panel's corner.

uniform vec2 size = vec2(2.4, 2.4);

const float PX = 64.0;
const float GAP = 0.171;         // bar to bar
const float BAR = 0.047;
const float THICK = 0.05;
const float DEEP = 1.6;

varying vec3 wp;
varying flat vec3 ax;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	ax = normalize((MODEL_MATRIX * vec4(TANGENT, 0.0)).xyz);
}

float h1(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }

bool iron(vec2 p) {
	vec2 e = min(p, size - p);
	if (min(e.x, e.y) < 0.09) return true;                    // the frame
	vec2 q = mod(p - 0.09, GAP);
	if (h1(floor((p - 0.09) / GAP) + 3.0) > 0.965 && min(e.x, e.y) > 0.5) return q.x < BAR;      // (a cross bar gone here and there)
	return q.x < BAR || q.y < BAR;
}

void fragment() {
	vec3 look = normalize(wp - CAMERA_POSITION_WORLD);
	vec2 run = vec2(dot(look, ax), dot(look, cross(ax, vec3(0.0, 1.0, 0.0)))) / max(-look.y, 0.02);
	vec2 p = (floor(UV * PX) + 0.5) / PX;
	float rust = h1(floor(p * 21.0));
	vec3 metal = mix(vec3(0.075, 0.07, 0.066), vec3(0.15, 0.085, 0.045), step(0.6, rust) * 0.7) * (0.75 + 0.5 * h1(p));
	SPECULAR = 0.6;
	ROUGHNESS = 0.45 + 0.3 * rust;
	if (iron(p)) {
		vec2 q = mod(p - 0.09, GAP);
		ALBEDO = metal * 1.5;
		if (min(q.x, q.y) < 1.5 / PX) ALBEDO *= 1.7;               // (a worn edge that catches the light)
	} else {
		float d = 0.0;
		bool side = false;
		for (int k = 1; k <= 4 && !side; k++) {
			d = THICK * float(k) / 4.0;
			side = iron(floor((p + run * d) * PX) / PX);
		}
		if (side) {
			ALBEDO = metal * 0.45;
		} else {
			// the drain's far wall, falling away into black
			vec2 to = mix(p, size - p, step(0.0, run)) / max(abs(run), 0.001);
			float down = min(to.x, to.y);
			float brick = step(0.12, fract(down * 3.0)) * (0.6 + 0.4 * h1(vec2(floor(down * 3.0), floor(p.x * 2.0))));
			ALBEDO = vec3(0.05, 0.042, 0.033) * brick * smoothstep(DEEP * 0.5, 0.0, down);
		}
		SPECULAR = 0.1;
		ROUGHNESS = 1.0;
	}
}
