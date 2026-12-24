shader_type spatial;
render_mode cull_disabled;
// Vines hanging off the Grotto's walls (RuinGrowth): held at the top, their ends stirring a little.
uniform sampler2D tex : source_color, filter_nearest_mipmap, repeat_disable;

void vertex() {
	vec3 at = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float t = TIME * 0.7 + at.x * 1.7 + at.z * 2.3 + UV.x * 5.0;
	float free = UV.y * UV.y;
	VERTEX.x += sin(t) * 0.05 * free;
	VERTEX.z += (sin(t * 0.8 + 1.0) * 0.5 + 0.5) * 0.06 * free;
}

void fragment() {
	vec4 c = texture(tex, UV);
	ALBEDO = c.rgb * mix(0.75, 1.5, UV.y);      // (dark where they leave the wall, their ends catch the light)
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = 0.4;
	ROUGHNESS = 0.95;
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
}
