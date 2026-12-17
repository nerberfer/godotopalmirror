// Ground fog simulation: one step of a small 2D fluid on a grid that follows the player
// (after Stam, "Real-Time Fluid Dynamics for Games", and Harris, GPU Gems ch. 38).
// Each texel: R,G = air velocity (m/s, x and z), B = fog density (1 = full), A = pressure.
// Runs in a SubViewport that renders into an HDR (float) target, reading the previous step.
//   - advection: semi-Lagrangian, density and velocity carried back along the velocity
//   - pressure: one Jacobi iteration per step, the pressure kept from step to step
//   - vorticity confinement (Fedkiw, Stam & Jensen 2001) keeps the swirls a coarse grid loses
//   - stirs: whatever moves through the fog drags the air with it, pushes it aside and thins it
//   - the fog flows back in where it was cleared; walls and piers hold it still
shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform sampler2D prev : filter_linear, repeat_disable;
uniform sampler2D mask : filter_linear, repeat_disable;     // 1 = open floor, 0 = solid
uniform vec2 mask_origin;          // world xz of the mask's corner
uniform float mask_size = 1.0;     // world metres the mask covers
uniform vec2 origin;               // world xz of this step's grid corner
uniform vec2 prev_origin;          // ... and of the previous step's (the grid moves with the player)
uniform float size = 25.6;         // world metres the grid covers
uniform float cell = 0.2;
uniform float dt = 0.016;
uniform float refill = 0.06;       // how fast cleared fog flows back (per second, toward full): slow, so you leave a trail
uniform float drag = 1.4;          // how fast the air settles (per second)
uniform float vort = 1.6;          // vorticity confinement strength
uniform bool reset = false;        // (the first step: still air, full fog)
uniform int n_stirs = 0;
uniform vec4 stir_pv[32];          // world x, z, velocity x, z
uniform vec4 stir_rs[32];          // radius, drag (carry the air along), push (shove it aside), carve (thin the fog)
// the aura: the fog draws back from the moving player in a ring, as if it knew they were there
uniform vec4 aura_pv;              // centre x, z (a little ahead of the player), heading x, z
uniform vec4 aura_rs;              // radius (grows with speed), strength 0..1, spin (+1/-1), -
uniform float time = 0.0;
uniform float aura_push = 7.0;     // m/s^2 outward at the rim
uniform float aura_swirl = 3.2;    // m/s^2 round the rim (the edge curls round you)
uniform float aura_carve = 2.6;    // how fast the inside thins (per second)

vec4 at(vec2 w) {
	vec2 uv = (w - prev_origin) / size;
	if (uv.x < 0.0 || uv.y < 0.0 || uv.x > 1.0 || uv.y > 1.0)
		return vec4(0.0, 0.0, 1.0, 0.0);                       // new ground at the edge: still, full fog
	return texture(prev, uv);
}

float curl(vec2 w) {
	return ((at(w + vec2(cell, 0.0)).g - at(w - vec2(cell, 0.0)).g)
		- (at(w + vec2(0.0, cell)).r - at(w - vec2(0.0, cell)).r)) / (2.0 * cell);
}

void fragment() {
	if (reset) {
		COLOR = vec4(0.0, 0.0, 1.0, 0.0);
	} else {
	vec2 w = origin + UV * size;
	vec4 here = at(w);
	// advect: what's here now came from upstream
	vec4 st = at(w - here.rg * dt);
	vec2 vel = st.rg;
	float dens = st.b;
	// pressure: one Jacobi step toward a divergence-free flow (kept between steps, so it converges)
	vec4 l = at(w - vec2(cell, 0.0)), r = at(w + vec2(cell, 0.0));
	vec4 d = at(w - vec2(0.0, cell)), u = at(w + vec2(0.0, cell));
	float div = ((r.r - l.r) + (u.g - d.g)) / (2.0 * cell);
	float p = (l.a + r.a + d.a + u.a - div * cell * cell) * 0.25;
	vel -= vec2(r.a - l.a, u.a - d.a) / (2.0 * cell);
	// vorticity confinement: push along the curls so they don't smear away
	float c = curl(w);
	vec2 grad = vec2(abs(curl(w + vec2(cell, 0.0))) - abs(curl(w - vec2(cell, 0.0))),
		abs(curl(w + vec2(0.0, cell))) - abs(curl(w - vec2(0.0, cell))));
	if (length(grad) > 1e-4) {
		vec2 n = normalize(grad);
		vel += vort * vec2(n.y, -n.x) * c * cell * dt;
	}
	// stirs
	for (int i = 0; i < n_stirs; i++) {
		vec2 sp = stir_pv[i].xy;
		vec2 sv = stir_pv[i].zw;
		float rad = stir_rs[i].x;
		vec2 off = w - sp;
		float dist = length(off);
		if (dist >= rad) continue;
		float k = 1.0 - dist / rad;
		k = k * k * (3.0 - 2.0 * k);
		vel += (sv - vel) * clamp(k * stir_rs[i].y * dt, 0.0, 1.0);
		if (dist > 1e-3) vel += off / dist * k * stir_rs[i].z * dt;
		dens *= 1.0 - clamp(k * stir_rs[i].w * dt, 0.0, 1.0);
	}
	// the aura: a ring that breathes (and is lobed, slowly turning, so it never looks drawn
	// with a compass); inside it the fog thins, at its edge it's shoved out and turned round you
	float ar = aura_rs.x;
	if (ar > 0.05 && aura_rs.y > 0.01) {
		vec2 off = w - aura_pv.xy;
		float dist = length(off);
		float ang = atan(off.y, off.x);
		float rr = ar * (1.0 + 0.11 * sin(time * 1.3) + 0.07 * sin(ang * 3.0 + time * 0.7 * aura_rs.z)
			+ 0.04 * sin(ang * 5.0 - time * 1.1));
		if (dist < rr * 1.6 && dist > 1e-3) {
			vec2 dir = off / dist;
			float inside = 1.0 - smoothstep(rr * 0.35, rr * 1.15, dist);
			float x = (dist - rr) / (rr * 0.3);
			float rim = exp(-x * x);
			// more push out ahead (where you're going) than behind
			float ahead = 0.55 + 0.45 * dot(dir, aura_pv.zw);
			float s = aura_rs.y;
			vel += dir * aura_push * s * ahead * (rim + inside * 0.4) * dt;
			vel += vec2(-dir.y, dir.x) * aura_rs.z * aura_swirl * s * rim * dt;
			dens *= 1.0 - clamp(inside * aura_carve * s * dt, 0.0, 1.0);
		}
	}
	// settle, flow back, and hold still against solid stone
	vel *= exp(-drag * dt);
	dens += (1.0 - dens) * (1.0 - exp(-refill * dt));
	float open = texture(mask, (w - mask_origin) / mask_size).r;
	vel *= smoothstep(0.2, 0.8, open);
	dens = mix(1.0, dens, smoothstep(0.2, 0.8, open));
	if (length(vel) > 14.0) vel = normalize(vel) * 14.0;
	COLOR = vec4(vel, clamp(dens, 0.0, 1.0), p);
	}
}
