// The solid parts of a flask (scripts/World/flask_model.gd): cork, cord, leather, metal, wax and glazed clay, worn by noise that
// runs through the part itself, so nothing needs a texture.
shader_type spatial;
render_mode specular_schlick_ggx;

uniform vec3 low : source_color = vec3(0.2, 0.12, 0.07);
uniform vec3 high : source_color = vec3(0.5, 0.33, 0.2);
uniform vec3 grain = vec3(90.0);      // how fine the wear is along each of the part's axes
uniform float rough = 0.8;
uniform float metal = 0.0;
uniform float twist = 0.0;            // cord: strands wound round it
uniform vec3 glaze : source_color = vec3(0.1, 0.35, 0.12);
uniform float glaze_y = 9.0;          // clay: glazed above this height, running down in drips
uniform vec3 tint : source_color = vec3(1.0);
uniform float glow = 0.0;

varying vec3 p;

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

void vertex() {
	p = VERTEX;
}

void fragment() {
	vec3 q = p * grain + 20.0;
	float w = noise(q) * 0.6 + noise(q * 2.3) * 0.4;
	float k = smoothstep(0.2, 0.8, w);
	if (twist > 0.0) {
		k = mix(k, 0.5 + 0.5 * sin(UV.x * twist + UV.y * TAU), 0.75);
	}
	vec3 c = mix(low, high, k);
	float r = rough;
	float a = atan(p.x, p.z);
	float run = glaze_y - 0.02 * noise(vec3(a * 2.2 + 9.0, 3.0, 1.0)) - 0.034 * pow(noise(vec3(a * 4.5 + 30.0, 7.0, 1.0)), 2.0);
	float g = smoothstep(run - 0.0012, run + 0.0012, p.y);
	if (g > 0.0) {
		float lip = 1.0 - smoothstep(0.0, 0.009, p.y - run);                       // it pools dark at the foot of each drip
		c = mix(c, glaze * mix(0.75, 1.35, k) * mix(1.0, 0.55, lip), g);
		r = mix(r, 0.18, g);
	}
	ALBEDO = c * tint;
	EMISSION = c * tint * glow;
	ROUGHNESS = r;
	METALLIC = metal;
	SPECULAR = 0.45;
}
