// What's in a flask (scripts/World/flask_model.gd): the inside of the glass, cut off at a level that stays level whichever way
// the flask is held. The cut's far wall, seen from above through the opening, is painted as the surface.
shader_type spatial;
render_mode cull_disabled, specular_schlick_ggx;

#include "wear.gdshaderinc"

uniform vec3 dark : source_color = vec3(0.2, 0.01, 0.02);
uniform vec3 mid : source_color = vec3(0.6, 0.04, 0.06);
uniform vec3 bright : source_color = vec3(1.0, 0.35, 0.25);
uniform vec3 tint : source_color = vec3(1.0);
uniform float level = -0.15;          // height of the surface in the flask, m
uniform float still = 0.0;            // 1: the surface follows the flask (a picture of it, tipped to show its top)
uniform vec3 slosh = vec3(0.0);       // leans the surface
uniform float glow = 0.0;

varying vec3 at;

void vertex() {
	vec3 up = normalize(mix(vec3(0.0, 1.0, 0.0), normalize(MODEL_MATRIX[1].xyz), still) + slosh);
	vec3 rel = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - (MODEL_MATRIX * vec4(0.0, level, 0.0, 1.0)).xyz;
	at = vec3(dot(rel, up) / length(MODEL_MATRIX[1].xyz), VERTEX.x, VERTEX.z);      // height over the surface, in the flask's own metres
}

void fragment() {
	if (at.x > 0.0) {
		discard;
	}
	vec3 n = normalize(NORMAL);
	vec3 q = vec3(at.y, at.x, at.z);
	if (FRONT_FACING) {
		// thick stuff: near black through the middle, its colour only where it is thin or the light comes up through it
		float ndv = clamp(dot(n, normalize(VIEW)), 0.0, 1.0);
		float murk = layers(q * vec3(38.0, 60.0, 38.0) + 11.0);
		vec3 c = mix(dark, mid, 0.5 + 0.3 * smoothstep(0.2, 0.8, murk));
		c = mix(c, mid, 0.6 * smoothstep(-0.035, -0.002, at.x));
		c = mix(c, bright, 0.38 * smoothstep(0.5, 1.0, dot(n, normalize(vec3(0.5, -0.35, 0.75)))) * (0.8 + 0.4 * murk));
		c = mix(dark, c, smoothstep(0.05, 0.5, ndv));
		c = mix(c, bright * 0.8, 0.5 * smoothstep(-0.0028, -0.0016, at.x));           // a thin bright ring where it meets the glass
		ALBEDO = c * tint;
		EMISSION = c * tint * (0.12 + glow * 3.0);
	} else {
		float scum = smoothstep(0.5, 0.72, layers(vec3(at.y, 0.3, at.z) * 70.0 + 3.0));
		vec3 c = mix(mix(dark, mid, 0.7), bright * 0.6, scum * 0.12);
		ALBEDO = c * tint;
		EMISSION = c * tint * (0.05 + glow);
		NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	}
	ROUGHNESS = 0.45;
	SPECULAR = 0.2;
}
