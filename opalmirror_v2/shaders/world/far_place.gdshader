shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// A place far bigger than the floor, seen through a broken wall or roof (RuinMine): a painted picture of it with its depth, looked up along
// the way you look, so near things slide over far ones as you move. Nothing is there to climb into. UV and UV2 as ruin_sky's: the
// opening's middle and the way out of the room there. The pictures are made by the scripts in tools/textures/far (their README says how).
uniform sampler2D picture : source_color, filter_linear, repeat_disable;
uniform sampler2D deep : filter_nearest, repeat_disable;       // log2(metres / 2) / 8
uniform float tilt = 0.0;            // how far up the picture was taken, in radians
uniform vec3 stood = vec3(0.0);      // where, from the opening's middle: right, up, out
uniform float bright = 1.0;
uniform float edge = 2.75;           // the picture's half width a metre away
uniform vec3 haze = vec3(0.05);      // what it fades into past its edges (you can look further up or aside than was painted)
varying vec3 at;
varying flat vec3 hole;
varying flat float turn;
varying flat float shade;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	hole = vec3(UV.x, UV2.x, UV.y);
	turn = UV2.y;
	shade = COLOR.r;
}

vec2 on(vec3 q, float tall) {
	return 0.5 + vec2(q.x, -q.y * tall) / (max(q.z, 0.05) * 2.0 * edge);
}

float metres(vec2 uv) {
	return exp2(textureLod(deep, uv, 0.0).r * 8.0) * 2.0;
}

void fragment() {
	vec3 out_ = vec3(sin(turn), 0.0, cos(turn)), right = vec3(-out_.z, 0.0, out_.x);
	vec3 a = at - hole, b = normalize(at - CAMERA_POSITION_WORLD);
	vec3 p = vec3(dot(a, right), a.y, dot(a, out_)) - stood, d = vec3(dot(b, right), b.y, dot(b, out_));
	float c = cos(tilt), s = sin(tilt);
	p.yz = vec2(p.y * c - p.z * s, p.y * s + p.z * c);
	d.yz = vec2(d.y * c - d.z * s, d.y * s + d.z * c);
	d.z = max(d.z, 0.04);
	vec2 size = vec2(textureSize(picture, 0));
	float tall = size.x / size.y;
	// step out along the look, evenly in 1 / distance, until the picture is nearer than the step
	float near = max(p.z, 0.0) + 1.2, was = 1.0 / near, now = was;
	for (int i = 1; i <= 16; i++) {
		now = mix(1.0 / near, 1.0 / 420.0, sqrt(float(i) / 16.0));
		float z = 1.0 / now;
		if (metres(on(p + d * ((z - p.z) / d.z), tall)) <= z) break;
		was = now;
	}
	for (int i = 0; i < 5; i++) {
		float m = (was + now) * 0.5, z = 1.0 / m;
		if (metres(on(p + d * ((z - p.z) / d.z), tall)) <= z) now = m; else was = m;
	}
	float z = 1.0 / now;
	vec2 uv = on(p + d * ((z - p.z) / d.z), tall);
	vec3 col = textureLod(picture, uv, 0.0).rgb;
	float lamp = smoothstep(0.5, 0.9, col.r - col.b);              // (the lamps out there burn, and waver)
	col *= 1.0 + lamp * (2.2 + 0.7 * sin(TIME * 5.0 + floor(uv.x * 60.0) * 2.4 + floor(uv.y * 40.0) * 1.7));
	vec2 off = abs(uv - 0.5) * 2.0;
	col = mix(col, haze, smoothstep(0.8, 1.0, max(off.x, off.y)));
	ALBEDO = col * bright * shade;
}
