shader_type spatial;
// The still water of the hall's basin (HubDecor), with the opal's colours moving under it. UV 0..1.
const float PX = 80.0;
float h1(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float vn(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h1(i), h1(i + vec2(1, 0)), f.x), mix(h1(i + vec2(0, 1)), h1(i + vec2(1, 1)), f.x), f.y); }

void fragment() {
	vec2 p = (floor(UV * PX) + 0.5) / PX * 6.0;
	float t = TIME * 0.18;
	float a = vn(p + vec2(t, -t * 0.7));
	float b = vn(p * 1.9 + vec2(-t * 1.3, t) + a * 1.5);
	vec3 deep = mix(vec3(0.02, 0.10, 0.14), vec3(0.05, 0.27, 0.32), a);
	vec3 col = mix(deep, vec3(0.30, 0.22, 0.42), smoothstep(0.55, 0.8, b) * 0.6);
	float line = smoothstep(0.045, 0.0, abs(b - 0.5));
	ALBEDO = col;
	EMISSION = col * 0.55 + vec3(0.35, 0.8, 0.85) * line * 0.45;
	ROUGHNESS = 0.12;
	SPECULAR = 0.6;
}
