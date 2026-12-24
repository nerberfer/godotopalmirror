shader_type spatial;
uniform sampler2D noise : filter_linear, repeat_enable;
uniform vec3 body = vec3(0.004, 0.012, 0.011);
uniform float wave = 0.05;
uniform float ripple = 1.0;
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 p = wp.xz; float far = length(wp - CAMERA_POSITION_WORLD);
	vec2 s = vec2(texture(noise, p / 5.0).r - texture(noise, p / 5.0 + 0.02).r, texture(noise, p / 5.0 + 0.5).r - texture(noise, p / 5.0 + 0.52).r) * 6.0 * wave * ripple;
	s += (vec2(texture(noise, p / 1.6).g, texture(noise, p / 1.6 + 0.3).g) - 0.5) * wave * smoothstep(60.0, 5.0, far);
	ALBEDO = body; ROUGHNESS = 0.05; SPECULAR = 0.9; METALLIC = 0.0;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(vec3(s.x, 1.0, s.y)), 0.0)).xyz);
}
