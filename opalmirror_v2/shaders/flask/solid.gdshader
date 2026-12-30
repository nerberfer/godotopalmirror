// The solid parts of a flask (scripts/World/flask_model.gd): cork, cord, leather, metal, wax and glazed clay, worn, dented and
// stained by noise that runs through the part itself, so nothing needs a texture.
shader_type spatial;
render_mode specular_schlick_ggx;

#include "wear.gdshaderinc"

uniform vec3 low : source_color = vec3(0.2, 0.12, 0.07);
uniform vec3 high : source_color = vec3(0.5, 0.33, 0.2);
uniform vec3 grain = vec3(90.0);      // how fine the wear is along each of the part's axes
uniform float rough = 0.8;
uniform float metal = 0.0;
uniform float twist = 0.0;            // cord: strands wound round it
uniform float dent = 0.35;            // how rough its surface is to the light
uniform vec3 stain : source_color = vec3(0.05, 0.035, 0.025);
uniform float stained = 0.5;          // grime, soot or rust in patches
uniform vec3 glaze : source_color = vec3(0.1, 0.35, 0.12);
uniform float glaze_y = 9.0;          // clay: glazed above this height, running down in drips
uniform vec3 tint : source_color = vec3(1.0);
uniform float glow = 0.0;

varying vec3 p;

void vertex() {
	p = VERTEX;
}

void fragment() {
	vec3 q = p * grain + 20.0;
	float w = layers(q);
	float k = smoothstep(0.12, 0.88, w);
	vec3 bump = vec3(layers(q + vec3(0.35, 0.0, 0.0)), layers(q + vec3(0.0, 0.35, 0.0)), layers(q + vec3(0.0, 0.0, 0.35))) - w;
	if (twist > 0.0) {
		k = mix(k, 0.5 + 0.5 * sin(UV.x * twist + UV.y * TAU), 0.75);
	}
	vec3 c = mix(low, high, k);
	float r = rough;
	float a = atan(p.x, p.z);
	float run = glaze_y - 0.03 * noise(vec3(a * 1.3 + 9.0, 3.0, 1.0)) - 0.02 * pow(noise(vec3(a * 5.0 + 30.0, 7.0, 1.0)), 2.0);
	float g = smoothstep(run - 0.004, run + 0.004, p.y + 0.004 * (w - 0.5));
	c = mix(c, glaze * mix(0.5, 1.5, layers(p * vec3(60.0, 28.0, 60.0) + 3.0)), g * 0.92);
	r = mix(r, 0.42, g);
	float s = stained * smoothstep(0.35, 0.8, layers(p * 34.0 + 60.0) * 0.55 + layers(p * 190.0 + 9.0) * 0.45);
	c = mix(c, stain * mix(0.7, 1.4, w), s);
	r = mix(r, 0.95, s);
	NORMAL = normalize(NORMAL - (VIEW_MATRIX * MODEL_MATRIX * vec4(bump, 0.0)).xyz / length(MODEL_MATRIX[1].xyz) * dent * 6.0 * (1.0 - 0.6 * g));
	ALBEDO = c * tint;
	EMISSION = c * tint * glow;
	ROUGHNESS = r;
	METALLIC = metal * (1.0 - s);
	SPECULAR = 0.3;
}
