// Ground fog, drawn as a stack of thin translucent sheets over each room's floor (vertex
// COLOR.r = the sheet's height in the stack, 0 bottom .. 1 top). Its density comes from the
// simulation round the player (fog_sim.gdshader) and drifting noise further off. It has no
// light of its own: it takes its colour from the torches and braziers near it, and where
// none reach it fades away, so it glows in their pools and vanishes in the dark between.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform sampler2D sim : filter_linear, repeat_disable;
uniform sampler2D noise : filter_linear, repeat_enable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;   // the solid scene behind (fade where a sheet meets it)
uniform float soft = 0.35;           // metres over which a sheet fades out as it nears a wall, floor or step
uniform sampler2D mask : filter_linear, repeat_disable;     // the open floor from above (1 open, 0 solid)
uniform vec2 mask_origin;
uniform float mask_size = 1.0;
uniform float wall_fade = 0.7;       // metres over which it thins toward a wall
uniform vec2 sim_origin;
uniform float sim_size = 25.6;
uniform float height = 0.9;          // the fog's top above the floor (m)
uniform float thickness = 0.0765;      // opacity of one sheet at full density, in full light (wispy: it builds up only where it pools)
uniform vec3 tint = vec3(0.86, 0.84, 0.80);
uniform float drift_speed = 0.06;
uniform int n_lights = 0;
uniform vec4 light_pr[12];           // world position, range
uniform vec4 light_ce[12];           // colour x energy
uniform float glow = 0.9;            // how strongly light makes the fog visible
// the aura's rim: where the fog has drawn back from the player its heaped edge holds a faint
// cold opal light of its own, even in the dark
uniform vec4 aura;                   // player x, z, ring radius, strength 0..1
uniform float rim_glow = 0.02;       // opacity of one sheet's rim light
uniform vec3 opal = vec3(0.80, 0.86, 0.92);

varying vec3 wp;
varying float layer;

void vertex() {
	layer = COLOR.r;
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 xz = wp.xz;
	float t = TIME * drift_speed;
	// slow drifting body of the fog, two octaves sliding past each other
	float n1 = texture(noise, xz * 0.045 + vec2(t, t * 0.6)).r;
	float n2 = texture(noise, xz * 0.11 - vec2(t * 1.3, -t * 0.4) + layer * 0.37).r;
	// each sheet has its own wisps (offset noise), so the stack never reads as solid slices
	float n3 = texture(noise, xz * 0.21 + vec2(layer * 3.7, t * 2.1)).r;
	float body = smoothstep(0.35, 0.9, n1 * 0.55 + n2 * 0.35 + n3 * 0.3);
	// the top is ragged: higher sheets only where the noise lifts it
	float top = mix(0.6, 1.0, n2);
	float hm = layer * height;                                 // this sheet's height above the floor (m)
	float profile = (1.0 - smoothstep(top - 0.4, top, layer)) * mix(1.0, 0.3, smoothstep(0.35, 0.8, hm));   // thick to the knee, wisps above
	// thin toward the walls (the floor map, softened over wall_fade)
	vec2 mu = (xz - mask_origin) / mask_size;
	float f = wall_fade / mask_size;
	float open = (texture(mask, mu).r + texture(mask, mu + vec2(f, 0.0)).r + texture(mask, mu - vec2(f, 0.0)).r
		+ texture(mask, mu + vec2(0.0, f)).r + texture(mask, mu - vec2(0.0, f)).r) * 0.2;
	profile *= smoothstep(0.35, 0.95, open);
	// ... and pools round the feet of piers, columns and fallen stone
	float pool = texture(mask, mu).g;
	profile *= 1.0 + pool * 3.5 * (1.0 - smoothstep(0.15, 0.7, hm));
	// what the simulation has done to it near the player (full fog outside the grid)
	vec2 suv = (xz - sim_origin) / sim_size;
	float dens = 1.0;
	if (suv.x > 0.0 && suv.y > 0.0 && suv.x < 1.0 && suv.y < 1.0) {
		float edge = smoothstep(0.0, 0.08, min(min(suv.x, suv.y), min(1.0 - suv.x, 1.0 - suv.y)));
		// feather the cleared edge: sample the sim through a slow wispy warp and blur it over
		// about half a metre, so the fog thins into the clearing instead of ending in a line
		vec2 wv = vec2(texture(noise, xz * 0.35 + vec2(t * 1.7, layer * 0.5)).r,
			texture(noise, xz * 0.35 + vec2(5.3 - t * 1.2, 2.1 + layer * 0.5)).r) - 0.5;
		vec2 su = suv + wv * (0.9 / sim_size);
		float b = 0.55 / sim_size;
		float sd = texture(sim, su).b * 0.28
			+ (texture(sim, su + vec2(b, 0.0)).b + texture(sim, su - vec2(b, 0.0)).b
			+ texture(sim, su + vec2(0.0, b)).b + texture(sim, su - vec2(0.0, b)).b) * 0.12
			+ (texture(sim, su + vec2(b, b) * 1.6).b + texture(sim, su - vec2(b, b) * 1.6).b
			+ texture(sim, su + vec2(b, -b) * 1.6).b + texture(sim, su - vec2(b, -b) * 1.6).b) * 0.06;
		dens = mix(1.0, sd * sd * (3.0 - 2.0 * sd) * 0.6 + sd * 0.4, edge);
	}
	// light from the nearest torches and braziers
	vec3 lit = vec3(0.0);
	for (int i = 0; i < n_lights; i++) {
		vec3 d = light_pr[i].xyz - wp;
		float k = clamp(1.0 - length(d) / light_pr[i].w, 0.0, 1.0);
		lit += light_ce[i].rgb * k * k;
	}
	float lum = dot(lit, vec3(0.3, 0.55, 0.15));
	float a = thickness * body * profile * dens * clamp(lum * glow, 0.0, 1.0);
	// the rim light: where the sim's fog changes fastest (the edge of what's been cleared), near you
	float ga = 0.0;
	vec3 gc = opal;
	if (aura.w > 0.01 && aura.z > 0.05) {
		float da = length(xz - aura.xy);
		float by = aura.w * (1.0 - smoothstep(aura.z * 1.3, aura.z * 1.9 + 0.6, da));
		if (by > 0.0) {
			float e = 0.3 / sim_size;
			float gx = texture(sim, suv + vec2(e, 0.0)).b - texture(sim, suv - vec2(e, 0.0)).b;
			float gz = texture(sim, suv + vec2(0.0, e)).b - texture(sim, suv - vec2(0.0, e)).b;
			float edge = smoothstep(0.06, 0.45, length(vec2(gx, gz)));
			float low = 1.0 - smoothstep(0.15, 0.6, hm);
			ga = rim_glow * edge * by * low * (0.4 + 0.6 * body) * smoothstep(0.35, 0.95, open);
			// opal: milky, cold, only a breath of colour shifting through it
			float hue = n2 * 1.7 + layer * 0.3 + TIME * 0.05;
			vec3 fire = 0.5 + 0.5 * cos(6.2832 * (hue + vec3(0.0, 0.33, 0.67)));
			gc = mix(opal, fire, 0.05);
		}
	}
	// thin out only where a sheet meets the eye, so it never fills the screen, but the fog
	// round your feet stays (you see it part as you move)
	float near = smoothstep(0.1, 0.6, CAMERA_POSITION_WORLD.y - wp.y) * smoothstep(0.2, 0.9, length(wp - CAMERA_POSITION_WORLD));
	// fade out where the sheet nears the solid scene behind it (walls, steps, raised floor),
	// so no sheet ever ends in a hard line
	float depth = texture(depth_tex, SCREEN_UV).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 ndc = vec3(SCREEN_UV, depth) * 2.0 - 1.0;
#else
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, depth);
#endif
	vec4 view = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	vec3 scene_w = (INV_VIEW_MATRIX * vec4(view.xyz / view.w, 1.0)).xyz;
	// only surfaces at or above the sheet (walls, steps, a raised floor) fade it: the floor it
	// lies over doesn't, or the thick low sheets would all but vanish
	float rising = smoothstep(-0.04, 0.04, scene_w.y - wp.y);
	near *= mix(1.0, smoothstep(0.0, soft, length(scene_w - wp)), rising);
	vec3 torch = tint * lit / max(lum, 1e-3) * min(lum, 1.6) * 0.63;
	ALBEDO = (torch * a + gc * ga) / max(a + ga, 1e-4);
	ALPHA = (a + ga) * near;
}
