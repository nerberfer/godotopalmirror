shader_type spatial;
render_mode cull_disabled, ambient_light_disabled;
// Dark water in the waterworks' channels and pools (RuinWorks.pool): black where you look down into it, the room's green light lying on it
// further off, drifting slowly along. UV: metres along and across.
uniform sampler2D noise : filter_linear, repeat_enable;
uniform vec3 body = vec3(0.006, 0.016, 0.013);
uniform vec3 air = vec3(0.022, 0.055, 0.043);      // what it mirrors

void fragment() {
	vec2 p = floor(UV * 40.0) / 40.0;
	vec2 a = p / vec2(3.4, 1.7) - vec2(TIME * 0.05, 0.0), b = p / 1.1 + vec2(-TIME * 0.08, TIME * 0.02);
	vec2 s = (vec2(texture(noise, a).g, texture(noise, a + 0.37).g) - 0.5) * 0.22 + (vec2(texture(noise, b).r, texture(noise, b + 0.61).r) - 0.5) * 0.13;
	vec3 n = normalize(vec3(s.x, 1.0, s.y));
	vec3 v = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	float glance = pow(1.0 - clamp(dot(n, v), 0.0, 1.0), 3.0);
	ALBEDO = body;
	EMISSION = air * glance * (0.35 + 0.9 * texture(noise, p / 6.0 - vec2(TIME * 0.015, 0.0)).g);
	ROUGHNESS = 0.08;
	SPECULAR = 0.8;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
}
