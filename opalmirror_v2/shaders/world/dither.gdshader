shader_type canvas_item;
// The new look's finish over the whole world view (RuinLook): brightness in a few levels with a 4x4 dither between them, and shadows
// that keep a little colour. Works on the world's own pixels (960x540), so the pattern is as big as they are.

uniform vec3 shadow = vec3(0.035, 0.022, 0.014);      // what black turns into
uniform float gain = 1.4;
uniform float levels = 11.0;

const float CRUSH = 0.02;
const float TOE = 0.22;                               // light below about this sinks towards black
const float CURVE = 0.85;                             // (levels closer together in the dark)
const float BAYER[16] = {0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0};

void fragment() {
	ivec2 p = ivec2(UV * vec2(textureSize(TEXTURE, 0)));
	vec3 c = texelFetch(TEXTURE, p, 0).rgb;
	float light = max(max(c.r, c.g), c.b);
	vec3 hue = c / max(light, 0.001);
	light = max(light - CRUSH, 0.0) * gain;
	light = pow(light * (light + TOE * 0.35) / (light + TOE), CURVE);
	light = floor(light * levels + (BAYER[(p.x % 4) + (p.y % 4) * 4] + 0.5) / 16.0) / levels;
	light = pow(light, 1.0 / CURVE);
	hue = mix(hue, floor(hue * 10.0 + 0.5) / 10.0, 0.7);
	COLOR = vec4(hue * light + shadow * (1.0 - smoothstep(0.0, 0.25, light)), 1.0);
}
