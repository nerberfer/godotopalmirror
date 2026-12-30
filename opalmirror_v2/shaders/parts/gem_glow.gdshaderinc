// What the glowing pieces of the named gems share (tools/weapon_models/parts/gems.py): noise through the stone, and its painted look.
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;

varying vec3 p;         // where in the stone, its radius about 1, facing +Z

float hash(vec3 q) {
	q = fract(q * 0.3183099 + 0.1);
	q *= 17.0;
	return fract(q.x * q.y * q.z * (q.x + q.y + q.z));
}

float noise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
			mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

float layers(vec3 x) {
	return noise(x) * 0.55 + noise(x * 2.1 + 7.0) * 0.3 + noise(x * 4.3 + 13.0) * 0.15;
}

void vertex() {
	p = VERTEX;
}
