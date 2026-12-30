shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
// A cut in the air (scripts/Player/cut.gd): a bright edge with torn streaks behind it. UV.y 1 at the edge, 0 behind.
uniform vec4 tint : source_color = vec4(0.72, 0.88, 1.0, 1.0);
uniform float fade = 1.0;
uniform bool ring = false;
uniform float radius = 1.0;
uniform float still = 0.0;               // 1: it hangs (Still Life). Only its edge, thin and faint, so what stands behind it shows
varying float along;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	along = UV.x * 2.6;
	if (ring) {
		float band = min(0.5, radius * 0.6);
		float flat_part = abs(VERTEX.y) < 0.001 ? 1.0 : 0.0;
		VERTEX.xz *= radius - (1.0 - UV.y) * band * flat_part;
		along = UV.x * 6.2832 * radius;
	}
}

void fragment() {
	float x = floor(along / 0.05);
	float y = (floor(UV.y * 12.0) + 0.5) / 12.0;
	float t = floor(TIME * mix(20.0, 4.0, still));
	float torn = hash(vec2(x, 3.0)) * 0.75 + hash(vec2(x, t)) * 0.2;
	if (y < max(torn, still * 0.62)) {
		discard;
	}
	float edge = step(0.8, y);
	ALBEDO = mix(tint.rgb * (0.55 + 0.6 * y), vec3(1.0), edge * 0.75);
	ALPHA = fade * mix(mix(0.4 * y, 0.9, edge), mix(0.12, 0.42, edge), still);
}
