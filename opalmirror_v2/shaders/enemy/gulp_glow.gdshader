// The Gulping Mossback's gulp (GulpGlow): yellow light that starts deep in its throat and creeps out over its whole body as you are
// reeled in. Laid over every part of the model as a material_overlay. Hard-edged steps, not a smooth fade: the game is pixel art.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled;

uniform vec3 throat = vec3(0.0);        // where it starts (world)
uniform float spread = 0.0;             // m it has crept
uniform float strength = 1.0;
uniform vec3 glow : source_color = vec3(1.0, 0.78, 0.12);
varying vec3 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 q = floor(at * 14.0) / 14.0;
	float rag = 0.16 * (sin(q.x * 9.0 + q.y * 5.0) + sin(q.z * 8.0 - q.y * 7.0));      // the light's edge is ragged, like veins filling
	float d = spread + rag * min(spread, 1.0) - distance(q, throat);
	float body = step(0.0, d) * (0.3 + 0.12 * step(0.35, d) + 0.12 * step(0.8, d));
	float rim = step(0.0, d) * (1.0 - step(0.14, d)) * 0.45;
	// its shape still shows through the light: bright where it faces you, darker toward its edges and in patches of its hide
	float facing = 0.2 + 0.95 * pow(clamp(dot(NORMAL, VIEW), 0.0, 1.0), 1.4);
	float grain = 0.8 + 0.4 * fract(sin(dot(floor(at * 22.0), vec3(12.9, 78.2, 37.7))) * 437.5);
	ALBEDO = glow * (body * grain + rim) * facing * strength;
}
