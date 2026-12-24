shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// Daylight through a broken vault (RuinHeights.sky): haze, palest high up, with what still stands of the upper walls as
// silhouettes against it. Drawn by the direction you look in, so it stays far off however near the skin itself is.
uniform vec3 tone = vec3(0.74, 0.8, 0.68);
varying vec3 at;

float hash(float n) { return fract(sin(n * 91.7) * 4375.5); }

void vertex() { at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }

void fragment() {
	vec3 d = normalize(at - CAMERA_POSITION_WORLD);
	float round_ = atan(d.z, d.x) * 9.0;
	float up = d.y / max(length(d.xz), 0.05);
	float c = tone.g * mix(0.5, 0.95, smoothstep(0.25, 1.5, up));
	float cell = floor(round_ * 0.7);                       // what's left of an upper wall, stepped where its stones went
	float top = 0.5 + 0.45 * hash(cell) + 0.12 * hash(floor(round_ * 2.1) + 5.0);
	bool gap = hash(cell + 40.0) > 0.45 && abs(fract(round_ * 0.7) - 0.5) < 0.16 && up > 0.36 && up < 0.62;
	if (up < top && !gap) c *= 0.62;
	ALBEDO = tone / tone.g * c * COLOR.r;
}
