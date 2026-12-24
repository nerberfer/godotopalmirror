shader_type spatial;
render_mode cull_disabled;
// The crystal clusters in the Amethyst Caverns (RuinCrystals): pink light at the root fading to violet, like the crystal on
// the enemies there. UV: across the face and along the crystal, in metres. COLOR.r: how far to the tip, COLOR.g: this face's shade.
uniform sampler2D split : filter_nearest, repeat_enable;

const vec3 ROOT = vec3(0.75, 0.16, 0.55);
const vec3 BODY = vec3(0.24, 0.09, 0.46);
const vec3 TIP = vec3(0.78, 0.56, 1.0);

void fragment() {
	vec2 q = (floor(UV * 64.0) + 0.5) / 64.0;
	float grain = texture(split, vec2(q.x * 0.9, q.y * 0.12)).g;     // streaks along its length
	float t = clamp(COLOR.r + (grain - 0.5) * 0.25, 0.0, 1.0);
	t = floor(t * 7.0 + 0.5) / 7.0;
	vec3 c = t < 0.35 ? mix(ROOT, BODY, t / 0.35) : mix(BODY, TIP, (t - 0.35) / 0.65);
	c *= COLOR.g * mix(0.85, 1.12, step(0.62, grain));
	ALBEDO = c;
	EMISSION = ROOT * (1.0 - smoothstep(0.0, 0.4, t)) * 0.9 + c * 0.38;
	ROUGHNESS = 0.4;
}
