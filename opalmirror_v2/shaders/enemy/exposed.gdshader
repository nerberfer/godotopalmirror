// An Exposed enemy (Drayton, Dec 23 2026: the gold outline traced every inner part of a model; he picked red light on
// its edges with a gentle pulse, clear on red enemies too). Light catches the body's edges, most from above; on a red
// body the rest darkens under it and the edge runs hotter, or red on red wouldn't show. It also marks every pixel of
// the body in the stencil, so exposed_line.gdshader draws round the outside only. Driven by EnemyLooks and LimbGold.
shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, shadows_disabled;
stencil_mode write, compare_always, 7;

uniform float strength = 1.0;      // 0 off .. 1, fading as the exposure ends
uniform float beat = 1.0;          // the pulse, 0 low .. 1 high
uniform bool red_body = false;     // the Sentry and Burrower

void vertex() {
	vec4 v = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	v.xyz *= 1.0 - 0.006 / max(-v.z, 0.1);          // a hair toward the eye, off the skin itself
	POSITION = PROJECTION_MATRIX * v;
}

void fragment() {
	float rim = 1.0 - abs(dot(NORMAL, VIEW));
	float up = dot(NORMAL, normalize((VIEW_MATRIX * vec4(0.35, 0.85, 0.0, 0.0)).xyz));
	float r = pow(rim, 1.45) * (0.74 + 0.40 * clamp(up + 0.2, 0.0, 1.0)) * (0.92 + 0.16 * beat);
	float k = mix(0.45, 1.0, beat);
	vec3 c = vec3(0.0);
	float a = 0.0;
	if (r > 0.60) {
		c = red_body ? mix(vec3(1.0, 0.36, 0.30), vec3(1.0, 0.72, 0.64), beat) : mix(vec3(1.0, 0.24, 0.16), vec3(1.0, 0.36, 0.26), beat);
		a = 0.92 * k;
	} else if (r > 0.45) {
		c = vec3(1.0, 0.12, 0.08);
		a = 0.68 * k;
	} else if (r > 0.32) {
		c = vec3(0.85, 0.04, 0.04);
		a = 0.34 * k;
	} else if (red_body) {
		c = vec3(0.05, 0.0, 0.01);
		a = mix(0.25, 0.50, beat);
	}
	ALBEDO = c;
	ALPHA = a * strength;                           // never discard: the stencil needs the whole body
}
