// A Shielded elite's glass (Drayton, Dec 21 2026: a thin glass shell, clearly not the freeze or chill ice): clear,
// pearly and warm, never blue; only its edge and a passing glint show, and straight cracks spread with each blow
// it takes. Drawn by EnemyLooks on the same copy of the body as looks.gdshader, pushed out along the welded normals.
shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, shadows_disabled;

uniform float grow = 0.035;        // metres
uniform float fine = 1.0;
uniform float cracks = 0.0;        // 0 whole .. 1 about to go
uniform float hit = 0.0;           // 1 as a blow lands, fading
uniform float alpha = 1.0;
uniform float height = 2.0;
uniform float foot = 0.0;

varying vec3 v_rest;

float hash(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}

vec2 cells(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	float a = 9.0;
	float b = 9.0;
	float id = 0.0;
	for (int x = -1; x <= 1; x++) {
		for (int y = -1; y <= 1; y++) {
			for (int z = -1; z <= 1; z++) {
				vec3 g = vec3(float(x), float(y), float(z));
				vec3 o = vec3(hash(i + g), hash(i + g + 17.0), hash(i + g + 41.0));
				float d = length(g + o - f);
				if (d < a) {
					b = a;
					a = d;
					id = hash(i + g + 73.0);
				} else if (d < b) {
					b = d;
				}
			}
		}
	}
	return vec2(b - a, id);
}

void vertex() {
	v_rest = CUSTOM0.xyz;
	vec4 v = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	v.xyz += normalize(MODELVIEW_NORMAL_MATRIX * NORMAL) * grow;
	POSITION = PROJECTION_MATRIX * v;
}

void fragment() {
	vec3 p = floor(v_rest * fine / 0.028) * 0.028;
	float y = clamp((v_rest.y - foot) / height, 0.0, 1.0);
	float rim = 1.0 - abs(dot(NORMAL, VIEW));
	float e = pow(rim, 2.6);
	// mother-of-pearl: rose to cream as the surface turns
	vec3 pearl = mix(vec3(0.95, 0.80, 0.80), vec3(1.0, 0.96, 0.84), 0.5 + 0.5 * sin(p.y * 4.0 + rim * 5.0));
	vec3 c = pearl;
	float a = 0.03 + 0.62 * e + 0.35 * hit;
	// a glint sliding up across it every few seconds
	float sweep = fract(TIME * 0.24) * 2.6 - 0.8;
	float d = abs(y + (p.x + p.z) * 0.35 - sweep);
	if (d < 0.035) {
		a += 0.42;
	} else if (d > 0.055 && d < 0.07) {
		a += 0.22;
	}
	if (cracks > 0.01) {
		// straight fracture lines about a pixel wide at any distance, a finer web near the end
		vec2 v = cells(v_rest * fine * 1.9 + 1.0);
		vec2 u = cells(v_rest * fine * 4.2 + 5.0);
		if ((v.x < 0.95 * fwidth(v.x) && v.y < cracks * 1.2) || (u.x < 0.8 * fwidth(u.x) && u.y < cracks - 0.4)) {
			c = vec3(1.0, 0.97, 0.92);
			a = 0.55;
		}
	}
	a *= alpha;
	if (a < 0.03) {
		discard;
	}
	ALBEDO = c;
	ALPHA = min(a, 0.95);
}
