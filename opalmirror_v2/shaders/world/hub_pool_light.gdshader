shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// Light standing over the hub's opal pool while a chest can be opened (HubDecor.pool_light): thin strands rising, gone by head
// height and a bit. UV: x round it, y from its top to its foot.
uniform float power = 1.0;
uniform float way = 0.0;          // half the width of the stone way over the water (+z), where no light stands
varying vec3 local;
float h1(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float vn(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h1(i), h1(i + vec2(1, 0)), f.x), mix(h1(i + vec2(0, 1)), h1(i + vec2(1, 1)), f.x), f.y); }

void vertex() { local = VERTEX; }

void fragment() {
	vec2 q = vec2(floor(UV.x * 96.0) / 96.0, floor(UV.y * 64.0) / 64.0);
	float a = q.x * TAU;
	float strand = vn(vec2(sin(a) * 5.0 + 7.0, cos(a) * 5.0 + q.y * 0.5 + TIME * 0.12));
	float mote = smoothstep(0.80, 0.92, vn(vec2(q.x * 48.0, q.y * 16.0 + TIME * 1.3)));
	float foot = pow(q.y, 1.2);
	float side = pow(abs(dot(normalize(NORMAL), normalize(VIEW))), 1.5);        // no hard edge where it turns away
	vec3 c = mix(vec3(0.25, 0.75, 0.85), vec3(0.62, 0.45, 0.95), vn(vec2(sin(a) * 2.0 + 3.0, cos(a) * 2.0 + TIME * 0.2)));
	ALBEDO = c * (0.10 + 1.5 * strand * strand + 1.1 * mote) * foot * side * power
			* (local.z > 0.0 ? smoothstep(way, way + 0.35, abs(local.x)) : 1.0);
}
