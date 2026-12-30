// The star of white opal in Standing Ovation (tools/weapon_models/parts/pommels.py): milk-white with opal fire that shifts as it
// turns, and light that bursts from point to point like applause, rising to a peak and falling. UV: x is the point (a twentieth
// each), y runs root to tip.
shader_type spatial;
render_mode specular_schlick_ggx;

varying vec3 p;

float hash(float n) {
	return fract(sin(n * 91.7) * 43758.5453);
}

void vertex() {
	p = VERTEX * 60.0;
}

void fragment() {
	float n = floor(UV.x * 20.0);
	vec3 v = normalize(VIEW);
	vec3 nm = normalize(NORMAL);
	float swell = 0.5 + 0.5 * sin(TIME * 1.05);                                     // the applause rises and falls
	float clap = pow(max(sin(TIME * (3.2 + 2.4 * hash(n)) + 6.28 * hash(n + 7.0)), 0.0), 6.0) * (0.35 + 0.65 * swell);
	float play = dot(nm, vec3(0.6, 0.5, 0.4)) * 0.9 + dot(p, vec3(0.30, 0.45, 0.2)) + n * 0.37 + TIME * 0.12;
	vec3 fire = 0.5 + 0.5 * cos(6.28318 * (play + vec3(0.02, 0.35, 0.62)));         // pink, green and blue in it
	fire = mix(vec3(dot(fire, vec3(0.33))), fire, 0.6);
	float rim = pow(1.0 - clamp(dot(nm, v), 0.0, 1.0), 2.0);
	vec3 milk = vec3(0.93, 0.88, 0.80);
	ALBEDO = mix(milk * 0.5, fire * 0.7, 0.4);
	EMISSION = mix(milk, fire, 0.45) * (0.26 + 0.22 * swell) + vec3(1.0, 0.93, 0.78) * (clap * (0.25 + 0.75 * UV.y) + 0.25 * rim);
	ROUGHNESS = 0.16;
	SPECULAR = 0.7;
}
