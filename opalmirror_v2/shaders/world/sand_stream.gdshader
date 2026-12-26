shader_type spatial;
render_mode cull_disabled, shadows_disabled, specular_disabled, diffuse_lambert_wrap;
// Sand falling from a broken roof (RuinLook._sand_stream), turned to face you. UV: across -1 to 1, metres under the hole.
#include "sand_thread.gdshaderinc"
uniform vec3 colour : source_color = vec3(0.95, 0.77, 0.5);

void vertex() {
	vec3 to = CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz;
	VERTEX = normalize(vec3(to.z, 0.0, -to.x) + vec3(1e-4, 0.0, 0.0)) * VERTEX.x + vec3(0.0, VERTEX.y, 0.0);
	NORMAL = vec3(0.0, 1.0, 0.0);
}

void fragment() {
	float grain = thread(UV.x, UV.y);
	if (grain == 0.0) discard;
	ALBEDO = colour * grain;
	EMISSION = colour * 0.05;
	ROUGHNESS = 1.0;
}
