extends RefCounted
class_name WeaponMovesets
## Every weapon's attacks, as data. Read by MeleeCombo (scripts/Player/melee_combo.gd).
## Tune here: timings, damage, poses, effects. First draft, meant for playtesting.
##
## A moveset has "tempo" (how fast its swings play, x attack speed; MeleeCombo.TEMPO if absent),
## "beat" (seconds between timed hits at base attack speed, hit-stop on top; the weapon's average
## natural gap if absent), a "chain" (the click / hold combo) and optional special steps:
##   "dash"  - attack during a dash or just after one
##   "slide" - attack while sliding
##   "air"   - attack while airborne
##   "down"  - attack while airborne and looking well down (Meteor Strike wins if you have it
##             and are high enough)
## A special step replaces whichever chain step you're on (and can be the finisher); the
## chain carries on from the next step.
##
## Step fields (timings are seconds at the head's base swing speed; faster hafts/boons speed
## them up):
##   shape                       key into SHAPES
##   wind active follow hold ret phases (see MeleeCombo)
##   dmg knock                   multipliers (negative knock pulls the enemy toward you)
##   stop                        hit-stop on contact (s)
##   blood                       blood amount
##   lunge                       forward push at the strike (m/s)
##   heavy                       heavy hit sound, a bit of screen shake
##   pierce                      no damage falloff on extra targets
##   stagger slow                seconds of stagger / slow amount (0..1) applied on hit
##   weakspot                    hits on the top of the body (head) always crit
##   shield_break                strips enemy shields before the hit lands
##   expose                      leaves the enemy exposed: the next hit is a heavy crit
##   pogo                        a hit while airborne bounces you up and gives back an air dash
##   vault                       [up, forward]: launches you at the strike (jump multiple, m/s)
##   hang                        airborne: holds you up briefly (air combos)
##   shockwave                   [radius m, damage mult]: ground shockwave in front at the end
## Moveset field charge: holding attack through a wind-up charges the step (MeleeCombo.CHARGE_*).
##   whoosh                      whoosh sound name (default by shape)
## Moveset fields: air_hang (every step holds you up in the air, not just openers);
## flip_specials (dash/slide/air/down swings are mirrored to start on the side of the screen
## the blade is on, so they flow from any step).
## Step fields (besides timing and damage): knock < 0 pulls the enemy in; ring: n pale slash
## rings round you during the strike (spins); sfx / pitch: this step's swing sound; launch: m/s
## upward kick to the enemy hit (knock-up); shockwave: [radius, damage, all round you?].

## Shapes: the blade's path in view angles (x = degrees right of the crosshair, y = degrees
## up), its half-width, and poses for the on-screen weapon.
## Pose = [grip offset (480x270 px), rotation (deg, added to idle), scale, facing]
## facing 1 = as drawn, -1 = mirrored; it's blended, so the weapon turns in the hand.
## kind: "arc" (default), "thrust" (stabs straight out; reach grows from reach_from to
## reach_to times your reach, and it pierces), "spin" (goes all the way round you: walls
## never stop it). keys: optional [u, pose] list for the strike instead of wind -> strike;
## two keys at the same u make the weapon jump (off one side of the screen, back on the other).
## mirror: a shape to swap to if this one's path is blocked by a close wall.
const SHAPES := {
	"fore": {   # forehand: high right -> low left
		"from": Vector2(58, 24), "to": Vector2(-58, -14), "width": 16.0,
		"wind": [Vector2(30, -44), 50.0, 1.06, 1.0, -20.0, 0.0, 0.8],
		"strike": [Vector2(-150, -18), -32.0, 1.0, 1.0, 30.0, 0.0, 1.08],
		"follow": [Vector2(-160, -30), -28.0, 0.97, 1.0, 5.0, -20.0, 0.95],
		"path": {
			"wind": [[Vector2(40, -10), 20.0, 1.0, 1.0, -10.0, 0.0, 0.84]],
			"strike": [[Vector2(-30, -56), 10.0, 1.0, 1.0, 35.0, 0.0, 1.16], [Vector2(-95, -40), -20.0, 1.0, 1.0, 55.0, 0.0, 1.32]],
			"follow": [[Vector2(-164, -26), -32.0, 0.97, 1.0, -20.0, -20.0, 0.9]],
		},
		"mirror": "back", "whoosh": "whoosh_rl",
	},
	"back": {  # sickle step 2: swept back to the right, then hooked across to high left (edge leading)
		"from": Vector2(58, -10), "to": Vector2(-58, 18), "width": 16.0,
		"wind": [Vector2(-121, -30), 63.0, 1.04, 1.0, 28.0, -10.0, 0.87],
		"strike": [Vector2(-198, -44), -7.0, 1.0, 1.0, -10.0, -20.0, 1.08],
		"follow": [Vector2(-199, -36), -17.0, 0.97, 1.0, -8.0, -10.0, 0.92],
		"path": {
			"wind": [[Vector2(-124, 2), 71.0, 1.0, 1.0, 32.0, -10.0, 0.84]],
			"strike": [[Vector2(-162, -36), 59.0, 1.0, 1.0, 45.0, -20.0, 1.24], [Vector2(-188, -56), 44.0, 1.0, 1.0, 35.0, -20.0, 1.32]],
			"follow": [[Vector2(-200, -46), 1.0, 0.97, 1.0, -20.0, -10.0, 0.87]],
		},
		"mirror": "fore", "whoosh": "whoosh_rl",
	},
	"over": {   # overhead: straight down through the crosshair
		"from": Vector2(4, 50), "to": Vector2(-4, -45), "width": 22.0,
		"wind": [Vector2(-104, -118), 22.0, 1.14, 1.0],
		"strike": [Vector2(-128, 46), -30.0, 1.02, 1.0],
		"follow": [Vector2(-132, 84), -40.0, 0.98, 1.0],
		"mirror": "", "whoosh": "whoosh_heavy",
	},
	"spike": {  # narrow overhead (War Pick): you have to aim it
		"from": Vector2(2, 45), "to": Vector2(-2, -40), "width": 10.0,
		"wind": [Vector2(-96, -112), 18.0, 1.12, 1.0],
		"strike": [Vector2(-122, 40), -26.0, 1.02, 1.0],
		"follow": [Vector2(-126, 76), -34.0, 0.98, 1.0],
		"mirror": "", "whoosh": "whoosh_heavy",
	},
	"slam": {   # maul overhead: big, heavy
		"from": Vector2(4, 55), "to": Vector2(-4, -55), "width": 24.0,
		"wind": [Vector2(-96, -128), 26.0, 1.18, 1.0],
		"strike": [Vector2(-130, 62), -34.0, 1.04, 1.0],
		"follow": [Vector2(-134, 96), -44.0, 1.0, 1.0],
		"mirror": "", "whoosh": "whoosh_heavy",
		"track": {"cock": 0.24, "strike": 0.74, "hit": 0.67},
		"track3d": [   # authored in tools/models/swings/swings.py: camera-space grip, haft, edge, elbow
			{"t": 0.00, "grip": Vector3(0.282, -0.158, -1.299), "axis": Vector3(-0.025, 0.987, 0.156), "edge": Vector3(-0.957, 0.022, -0.289), "elbow": Vector3(0.896, -0.787, -0.977)},
			{"t": 0.04, "grip": Vector3(0.288, -0.147, -1.298), "axis": Vector3(-0.004, 0.984, 0.178), "edge": Vector3(-0.950, 0.052, -0.308), "elbow": Vector3(0.895, -0.783, -0.976)},
			{"t": 0.08, "grip": Vector3(0.303, -0.119, -1.295), "axis": Vector3(0.046, 0.971, 0.235), "edge": Vector3(-0.927, 0.129, -0.352), "elbow": Vector3(0.894, -0.773, -0.975)},
			{"t": 0.12, "grip": Vector3(0.323, -0.081, -1.291), "axis": Vector3(0.102, 0.945, 0.311), "edge": Vector3(-0.887, 0.228, -0.402), "elbow": Vector3(0.892, -0.757, -0.972)},
			{"t": 0.16, "grip": Vector3(0.344, -0.040, -1.287), "axis": Vector3(0.149, 0.909, 0.388), "edge": Vector3(-0.835, 0.326, -0.444), "elbow": Vector3(0.888, -0.739, -0.968)},
			{"t": 0.20, "grip": Vector3(0.360, -0.004, -1.285), "axis": Vector3(0.178, 0.877, 0.446), "edge": Vector3(-0.786, 0.399, -0.472), "elbow": Vector3(0.882, -0.720, -0.964)},
			{"t": 0.24, "grip": Vector3(0.365, 0.021, -1.287), "axis": Vector3(0.188, 0.866, 0.462), "edge": Vector3(-0.762, 0.426, -0.487), "elbow": Vector3(0.874, -0.701, -0.960)},
			{"t": 0.28, "grip": Vector3(0.360, 0.042, -1.296), "axis": Vector3(0.178, 0.880, 0.440), "edge": Vector3(-0.769, 0.404, -0.496), "elbow": Vector3(0.861, -0.679, -0.955)},
			{"t": 0.32, "grip": Vector3(0.349, 0.062, -1.309), "axis": Vector3(0.152, 0.906, 0.394), "edge": Vector3(-0.792, 0.350, -0.500), "elbow": Vector3(0.843, -0.653, -0.948)},
			{"t": 0.36, "grip": Vector3(0.333, 0.080, -1.323), "axis": Vector3(0.116, 0.938, 0.327), "edge": Vector3(-0.824, 0.275, -0.496), "elbow": Vector3(0.823, -0.625, -0.940)},
			{"t": 0.40, "grip": Vector3(0.316, 0.091, -1.337), "axis": Vector3(0.076, 0.967, 0.243), "edge": Vector3(-0.858, 0.188, -0.478), "elbow": Vector3(0.805, -0.600, -0.931)},
			{"t": 0.44, "grip": Vector3(0.299, 0.092, -1.348), "axis": Vector3(0.040, 0.989, 0.144), "edge": Vector3(-0.890, 0.101, -0.444), "elbow": Vector3(0.792, -0.582, -0.925)},
			{"t": 0.48, "grip": Vector3(0.280, 0.079, -1.355), "axis": Vector3(0.013, 0.999, 0.034), "edge": Vector3(-0.918, 0.025, -0.395), "elbow": Vector3(0.787, -0.575, -0.922)},
			{"t": 0.52, "grip": Vector3(0.255, 0.036, -1.359), "axis": Vector3(-0.013, 0.992, -0.129), "edge": Vector3(-0.950, -0.052, -0.309), "elbow": Vector3(0.797, -0.587, -0.927)},
			{"t": 0.56, "grip": Vector3(0.222, -0.044, -1.360), "axis": Vector3(-0.071, 0.934, -0.350), "edge": Vector3(-0.976, -0.137, -0.170), "elbow": Vector3(0.821, -0.618, -0.937)},
			{"t": 0.60, "grip": Vector3(0.192, -0.142, -1.359), "axis": Vector3(-0.167, 0.809, -0.563), "edge": Vector3(-0.979, -0.204, -0.003), "elbow": Vector3(0.850, -0.655, -0.948)},
			{"t": 0.64, "grip": Vector3(0.171, -0.231, -1.357), "axis": Vector3(-0.265, 0.656, -0.707), "edge": Vector3(-0.962, -0.232, 0.145), "elbow": Vector3(0.874, -0.687, -0.956)},
			{"t": 0.66, "grip": Vector3(0.165, -0.262, -1.357), "axis": Vector3(-0.298, 0.597, -0.745), "edge": Vector3(-0.953, -0.234, 0.193), "elbow": Vector3(0.881, -0.697, -0.958)},
			{"t": 0.68, "grip": Vector3(0.160, -0.285, -1.358), "axis": Vector3(-0.321, 0.551, -0.770), "edge": Vector3(-0.946, -0.232, 0.228), "elbow": Vector3(0.886, -0.704, -0.960)},
			{"t": 0.72, "grip": Vector3(0.153, -0.328, -1.363), "axis": Vector3(-0.357, 0.465, -0.810), "edge": Vector3(-0.933, -0.220, 0.285), "elbow": Vector3(0.895, -0.717, -0.962)},
			{"t": 0.76, "grip": Vector3(0.148, -0.368, -1.368), "axis": Vector3(-0.383, 0.388, -0.838), "edge": Vector3(-0.923, -0.202, 0.328), "elbow": Vector3(0.902, -0.728, -0.964)},
			{"t": 0.80, "grip": Vector3(0.144, -0.403, -1.374), "axis": Vector3(-0.398, 0.323, -0.858), "edge": Vector3(-0.916, -0.181, 0.357), "elbow": Vector3(0.907, -0.738, -0.966)},
			{"t": 0.84, "grip": Vector3(0.141, -0.433, -1.381), "axis": Vector3(-0.406, 0.270, -0.873), "edge": Vector3(-0.913, -0.161, 0.375), "elbow": Vector3(0.911, -0.747, -0.968)},
			{"t": 0.88, "grip": Vector3(0.140, -0.457, -1.387), "axis": Vector3(-0.408, 0.230, -0.883), "edge": Vector3(-0.912, -0.144, 0.384), "elbow": Vector3(0.914, -0.753, -0.969)},
			{"t": 0.92, "grip": Vector3(0.139, -0.475, -1.392), "axis": Vector3(-0.407, 0.202, -0.891), "edge": Vector3(-0.913, -0.130, 0.388), "elbow": Vector3(0.916, -0.758, -0.970)},
			{"t": 0.96, "grip": Vector3(0.138, -0.486, -1.395), "axis": Vector3(-0.405, 0.185, -0.895), "edge": Vector3(-0.914, -0.122, 0.388), "elbow": Vector3(0.917, -0.761, -0.970)},
			{"t": 1.00, "grip": Vector3(0.138, -0.490, -1.397), "axis": Vector3(-0.404, 0.180, -0.897), "edge": Vector3(-0.914, -0.119, 0.388), "elbow": Vector3(0.917, -0.762, -0.970)},
		],
	},
	"wide": {   # a very wide forehand (maul haymaker, sickle crescent, spear shaft sweep)
		"from": Vector2(85, 12), "to": Vector2(-85, -8), "width": 18.0,
		"wind": [Vector2(40, -24), 70.0, 1.06, 1.0, 8.0, -20.0, 1.0],
		"strike": [Vector2(-180, -10), -72.0, 1.0, 1.0, 18.0, 0.0, 1.0],
		"follow": [Vector2(-205, 14), -74.0, 0.97, 1.0, 18.0, -10.0, 1.0],
		"mirror": "", "whoosh": "whoosh_rl",
		"track": {"cock": 0.24, "strike": 0.70, "hit": 0.63},
		"track3d": [   # authored in tools/models/swings/swings.py: camera-space grip, haft, edge, elbow
			{"t": 0.00, "grip": Vector3(0.138, -0.490, -1.397), "axis": Vector3(-0.404, 0.180, -0.897), "edge": Vector3(-0.914, -0.119, 0.388), "elbow": Vector3(0.917, -0.762, -0.970)},
			{"t": 0.04, "grip": Vector3(0.135, -0.460, -1.380), "axis": Vector3(-0.345, 0.273, -0.898), "edge": Vector3(-0.938, -0.122, 0.323), "elbow": Vector3(0.912, -0.770, -0.972)},
			{"t": 0.08, "grip": Vector3(0.140, -0.381, -1.339), "axis": Vector3(-0.163, 0.505, -0.848), "edge": Vector3(-0.987, -0.077, 0.144), "elbow": Vector3(0.899, -0.792, -0.978)},
			{"t": 0.12, "grip": Vector3(0.177, -0.271, -1.286), "axis": Vector3(0.142, 0.742, -0.656), "edge": Vector3(-0.990, 0.100, -0.101), "elbow": Vector3(0.877, -0.822, -0.984)},
			{"t": 0.16, "grip": Vector3(0.257, -0.160, -1.236), "axis": Vector3(0.485, 0.814, -0.320), "edge": Vector3(-0.865, 0.393, -0.312), "elbow": Vector3(0.847, -0.853, -0.990)},
			{"t": 0.20, "grip": Vector3(0.360, -0.077, -1.200), "axis": Vector3(0.718, 0.695, 0.029), "edge": Vector3(-0.622, 0.661, -0.420), "elbow": Vector3(0.812, -0.880, -0.994)},
			{"t": 0.24, "grip": Vector3(0.441, -0.032, -1.185), "axis": Vector3(0.809, 0.538, 0.238), "edge": Vector3(-0.400, 0.800, -0.448), "elbow": Vector3(0.772, -0.896, -0.995)},
			{"t": 0.28, "grip": Vector3(0.473, -0.011, -1.192), "axis": Vector3(0.850, 0.455, 0.265), "edge": Vector3(-0.309, 0.839, -0.448), "elbow": Vector3(0.722, -0.900, -0.993)},
			{"t": 0.32, "grip": Vector3(0.468, -0.000, -1.213), "axis": Vector3(0.902, 0.397, 0.168), "edge": Vector3(-0.280, 0.837, -0.470), "elbow": Vector3(0.659, -0.897, -0.987)},
			{"t": 0.36, "grip": Vector3(0.435, 0.005, -1.241), "axis": Vector3(0.936, 0.353, -0.014), "edge": Vector3(-0.315, 0.817, -0.482), "elbow": Vector3(0.591, -0.888, -0.976)},
			{"t": 0.40, "grip": Vector3(0.387, 0.005, -1.270), "axis": Vector3(0.921, 0.310, -0.236), "edge": Vector3(-0.387, 0.801, -0.457), "elbow": Vector3(0.524, -0.877, -0.961)},
			{"t": 0.44, "grip": Vector3(0.340, 0.001, -1.297), "axis": Vector3(0.859, 0.257, -0.442), "edge": Vector3(-0.447, 0.797, -0.405), "elbow": Vector3(0.465, -0.866, -0.944)},
			{"t": 0.45, "grip": Vector3(0.330, -0.000, -1.304), "axis": Vector3(0.839, 0.243, -0.486), "edge": Vector3(-0.458, 0.799, -0.391), "elbow": Vector3(0.452, -0.863, -0.940)},
			{"t": 0.48, "grip": Vector3(0.299, -0.006, -1.326), "axis": Vector3(0.754, 0.208, -0.622), "edge": Vector3(-0.492, 0.808, -0.326), "elbow": Vector3(0.418, -0.853, -0.928)},
			{"t": 0.52, "grip": Vector3(0.250, -0.017, -1.359), "axis": Vector3(0.574, 0.181, -0.799), "edge": Vector3(-0.522, 0.832, -0.187), "elbow": Vector3(0.381, -0.836, -0.913)},
			{"t": 0.56, "grip": Vector3(0.202, -0.028, -1.384), "axis": Vector3(0.356, 0.164, -0.920), "edge": Vector3(-0.493, 0.869, -0.036), "elbow": Vector3(0.349, -0.819, -0.897)},
			{"t": 0.60, "grip": Vector3(0.160, -0.037, -1.397), "axis": Vector3(0.158, 0.144, -0.977), "edge": Vector3(-0.410, 0.910, 0.068), "elbow": Vector3(0.316, -0.804, -0.880)},
			{"t": 0.62, "grip": Vector3(0.143, -0.040, -1.397), "axis": Vector3(0.079, 0.126, -0.989), "edge": Vector3(-0.362, 0.928, 0.089), "elbow": Vector3(0.298, -0.800, -0.871)},
			{"t": 0.64, "grip": Vector3(0.128, -0.041, -1.394), "axis": Vector3(0.005, 0.102, -0.995), "edge": Vector3(-0.313, 0.945, 0.095), "elbow": Vector3(0.278, -0.797, -0.861)},
			{"t": 0.68, "grip": Vector3(0.096, -0.043, -1.385), "axis": Vector3(-0.155, 0.055, -0.986), "edge": Vector3(-0.206, 0.975, 0.086), "elbow": Vector3(0.234, -0.791, -0.837)},
			{"t": 0.72, "grip": Vector3(0.063, -0.047, -1.372), "axis": Vector3(-0.326, 0.017, -0.945), "edge": Vector3(-0.096, 0.994, 0.051), "elbow": Vector3(0.187, -0.786, -0.809)},
			{"t": 0.76, "grip": Vector3(0.031, -0.053, -1.358), "axis": Vector3(-0.493, -0.000, -0.870), "edge": Vector3(0.005, 1.000, -0.003), "elbow": Vector3(0.139, -0.783, -0.778)},
			{"t": 0.80, "grip": Vector3(0.001, -0.062, -1.343), "axis": Vector3(-0.642, 0.005, -0.767), "edge": Vector3(0.089, 0.994, -0.067), "elbow": Vector3(0.093, -0.779, -0.744)},
			{"t": 0.84, "grip": Vector3(-0.027, -0.074, -1.330), "axis": Vector3(-0.760, 0.031, -0.649), "edge": Vector3(0.153, 0.979, -0.133), "elbow": Vector3(0.052, -0.777, -0.711)},
			{"t": 0.88, "grip": Vector3(-0.052, -0.088, -1.318), "axis": Vector3(-0.844, 0.068, -0.532), "edge": Vector3(0.198, 0.961, -0.191), "elbow": Vector3(0.017, -0.775, -0.681)},
			{"t": 0.92, "grip": Vector3(-0.071, -0.100, -1.308), "axis": Vector3(-0.895, 0.106, -0.434), "edge": Vector3(0.227, 0.945, -0.236), "elbow": Vector3(-0.010, -0.774, -0.656)},
			{"t": 0.96, "grip": Vector3(-0.084, -0.109, -1.302), "axis": Vector3(-0.920, 0.135, -0.367), "edge": Vector3(0.242, 0.933, -0.265), "elbow": Vector3(-0.027, -0.773, -0.639)},
			{"t": 1.00, "grip": Vector3(-0.089, -0.112, -1.300), "axis": Vector3(-0.928, 0.146, -0.343), "edge": Vector3(0.247, 0.929, -0.275), "elbow": Vector3(-0.033, -0.773, -0.633)},
		],
	},
	"cleave": {  # hatchet step 1: raised high right, chopped diagonally down to low left
		"from": Vector2(52, 42), "to": Vector2(-48, -36), "width": 15.0,
		"wind": [Vector2(36, -60), 12.0, 1.07, 1.0, -15.0, 0.0, 0.82],
		"strike": [Vector2(-138, 34), -34.0, 1.0, 1.0, 25.0, -10.0, 1.05],
		"follow": [Vector2(-166, 72), -40.0, 0.97, 1.0, 8.0, -10.0, 0.92],
		"path": {
			"wind": [[Vector2(40, -20), 15.0, 1.02, 1.0, 5.0, 0.0, 0.9]],
			"strike": [[Vector2(-20, -50), -5.0, 1.02, 1.0, 40.0, -10.0, 1.12], [Vector2(-80, -10), -35.0, 1.0, 1.0, 40.0, -10.0, 1.25]],
			"follow": [[Vector2(-176, 84), -38.0, 0.97, 1.0, 5.0, -10.0, 0.9]],
		},
		"mirror": "riser", "whoosh": "whoosh_rl",
	},
	"riser": {  # hatchet step 2: laid back to the right, then a flat cut across at chest height (edge leading)
		"from": Vector2(55, 8), "to": Vector2(-55, -4), "width": 15.0,
		"wind": [Vector2(46, -14), 35.0, 1.04, 1.0, 10.0, 0.0, 0.88],
		"strike": [Vector2(-140, -30), -20.0, 1.0, 1.0, 20.0, -10.0, 1.08],
		"follow": [Vector2(-172, -12), -26.0, 0.97, 1.0, 5.0, -10.0, 0.92],
		"path": {
			"wind": [[Vector2(20, 10), 40.0, 1.02, 1.0, 5.0, 0.0, 0.9]],
			"strike": [[Vector2(-15, -32), 20.0, 1.02, 1.0, 40.0, -10.0, 1.18], [Vector2(-80, -38), 0.0, 1.0, 1.0, 45.0, -10.0, 1.28]],
			"follow": [[Vector2(-182, -6), -20.0, 0.97, 1.0, 0.0, -10.0, 0.9]],
		},
		"mirror": "cleave", "whoosh": "whoosh_rl",
	},
	"splitter": {  # hatchet finisher: raised high, then chopped straight down in front with the haft upright
		"from": Vector2(2, 58), "to": Vector2(-2, -52), "width": 12.0,
		"wind": [Vector2(-58, -170), -5.0, 1.12, 1.0, -10.0, -60.0, 0.85],
		"strike": [Vector2(-80, -50), 15.0, 1.04, 1.0, 25.0, -60.0, 1.15],
		"follow": [Vector2(-82, -20), 15.0, 1.0, 1.0, 35.0, -50.0, 1.0],
		"path": {
			"wind": [[Vector2(-40, -105), 5.0, 1.06, 1.0, 0.0, -50.0, 0.9]],
			"strike": [[Vector2(-66, -150), 5.0, 1.1, 1.0, 0.0, -60.0, 1.1], [Vector2(-74, -100), 5.0, 1.08, 1.0, 15.0, -60.0, 1.3]],
			"follow": [[Vector2(-83, -10), 15.0, 1.0, 1.0, 35.0, -50.0, 1.0]],
		},
		"mirror": "", "whoosh": "whoosh_heavy",
		"track": {"cock": 0.22, "strike": 0.72, "hit": 0.68},
		"track3d": [   # authored in tools/models/swings/swings.py: camera-space grip, haft, edge, elbow
			{"t": 0.00, "grip": Vector3(0.275, -0.129, -1.215), "axis": Vector3(-0.049, 0.985, 0.168), "edge": Vector3(-0.645, 0.097, -0.758), "elbow": Vector3(1.075, -0.439, -0.824)},
			{"t": 0.04, "grip": Vector3(0.279, -0.120, -1.211), "axis": Vector3(-0.082, 0.965, 0.248), "edge": Vector3(-0.637, 0.141, -0.758), "elbow": Vector3(1.078, -0.432, -0.820)},
			{"t": 0.08, "grip": Vector3(0.288, -0.097, -1.201), "axis": Vector3(-0.169, 0.886, 0.432), "edge": Vector3(-0.623, 0.244, -0.743), "elbow": Vector3(1.085, -0.415, -0.808)},
			{"t": 0.12, "grip": Vector3(0.299, -0.067, -1.187), "axis": Vector3(-0.281, 0.728, 0.625), "edge": Vector3(-0.620, 0.360, -0.697), "elbow": Vector3(1.092, -0.393, -0.793)},
			{"t": 0.16, "grip": Vector3(0.307, -0.035, -1.174), "axis": Vector3(-0.379, 0.535, 0.755), "edge": Vector3(-0.630, 0.449, -0.634), "elbow": Vector3(1.096, -0.372, -0.779)},
			{"t": 0.20, "grip": Vector3(0.311, -0.008, -1.166), "axis": Vector3(-0.434, 0.397, 0.809), "edge": Vector3(-0.638, 0.499, -0.587), "elbow": Vector3(1.094, -0.358, -0.770)},
			{"t": 0.22, "grip": Vector3(0.311, 0.004, -1.166), "axis": Vector3(-0.439, 0.379, 0.814), "edge": Vector3(-0.635, 0.510, -0.580), "elbow": Vector3(1.090, -0.355, -0.770)},
			{"t": 0.24, "grip": Vector3(0.310, 0.015, -1.169), "axis": Vector3(-0.437, 0.397, 0.807), "edge": Vector3(-0.629, 0.506, -0.590), "elbow": Vector3(1.083, -0.354, -0.771)},
			{"t": 0.28, "grip": Vector3(0.307, 0.039, -1.181), "axis": Vector3(-0.407, 0.490, 0.771), "edge": Vector3(-0.609, 0.483, -0.629), "elbow": Vector3(1.064, -0.358, -0.779)},
			{"t": 0.32, "grip": Vector3(0.302, 0.062, -1.200), "axis": Vector3(-0.340, 0.631, 0.697), "edge": Vector3(-0.590, 0.434, -0.681), "elbow": Vector3(1.038, -0.365, -0.790)},
			{"t": 0.36, "grip": Vector3(0.296, 0.079, -1.221), "axis": Vector3(-0.244, 0.779, 0.577), "edge": Vector3(-0.585, 0.356, -0.729), "elbow": Vector3(1.010, -0.375, -0.803)},
			{"t": 0.40, "grip": Vector3(0.287, 0.089, -1.241), "axis": Vector3(-0.141, 0.899, 0.416), "edge": Vector3(-0.605, 0.254, -0.755), "elbow": Vector3(0.982, -0.386, -0.815)},
			{"t": 0.44, "grip": Vector3(0.276, 0.090, -1.258), "axis": Vector3(-0.057, 0.970, 0.236), "edge": Vector3(-0.646, 0.145, -0.750), "elbow": Vector3(0.958, -0.395, -0.825)},
			{"t": 0.48, "grip": Vector3(0.261, 0.082, -1.266), "axis": Vector3(-0.017, 0.997, 0.072), "edge": Vector3(-0.695, 0.040, -0.718), "elbow": Vector3(0.941, -0.401, -0.830)},
			{"t": 0.52, "grip": Vector3(0.239, 0.059, -1.258), "axis": Vector3(-0.046, 0.996, -0.079), "edge": Vector3(-0.748, -0.086, -0.658), "elbow": Vector3(0.938, -0.399, -0.829)},
			{"t": 0.56, "grip": Vector3(0.211, 0.016, -1.238), "axis": Vector3(-0.137, 0.965, -0.225), "edge": Vector3(-0.786, -0.245, -0.568), "elbow": Vector3(0.948, -0.391, -0.823)},
			{"t": 0.60, "grip": Vector3(0.189, -0.040, -1.218), "axis": Vector3(-0.250, 0.903, -0.350), "edge": Vector3(-0.791, -0.399, -0.464), "elbow": Vector3(0.961, -0.385, -0.818)},
			{"t": 0.64, "grip": Vector3(0.177, -0.092, -1.210), "axis": Vector3(-0.334, 0.834, -0.440), "edge": Vector3(-0.778, -0.507, -0.370), "elbow": Vector3(0.971, -0.389, -0.818)},
			{"t": 0.65, "grip": Vector3(0.175, -0.103, -1.211), "axis": Vector3(-0.346, 0.820, -0.456), "edge": Vector3(-0.776, -0.523, -0.352), "elbow": Vector3(0.972, -0.392, -0.820)},
			{"t": 0.68, "grip": Vector3(0.172, -0.126, -1.214), "axis": Vector3(-0.368, 0.786, -0.497), "edge": Vector3(-0.778, -0.553, -0.298), "elbow": Vector3(0.973, -0.407, -0.829)},
			{"t": 0.72, "grip": Vector3(0.169, -0.164, -1.226), "axis": Vector3(-0.395, 0.739, -0.546), "edge": Vector3(-0.779, -0.584, -0.227), "elbow": Vector3(0.973, -0.434, -0.844)},
			{"t": 0.76, "grip": Vector3(0.166, -0.207, -1.242), "axis": Vector3(-0.418, 0.691, -0.589), "edge": Vector3(-0.779, -0.607, -0.160), "elbow": Vector3(0.973, -0.466, -0.861)},
			{"t": 0.80, "grip": Vector3(0.163, -0.253, -1.261), "axis": Vector3(-0.437, 0.646, -0.626), "edge": Vector3(-0.778, -0.621, -0.099), "elbow": Vector3(0.972, -0.502, -0.878)},
			{"t": 0.84, "grip": Vector3(0.160, -0.298, -1.281), "axis": Vector3(-0.452, 0.604, -0.656), "edge": Vector3(-0.776, -0.629, -0.045), "elbow": Vector3(0.969, -0.538, -0.895)},
			{"t": 0.88, "grip": Vector3(0.158, -0.339, -1.298), "axis": Vector3(-0.463, 0.568, -0.680), "edge": Vector3(-0.775, -0.632, -0.000), "elbow": Vector3(0.967, -0.572, -0.909)},
			{"t": 0.92, "grip": Vector3(0.156, -0.373, -1.312), "axis": Vector3(-0.471, 0.541, -0.697), "edge": Vector3(-0.774, -0.632, 0.033), "elbow": Vector3(0.964, -0.600, -0.919)},
			{"t": 0.96, "grip": Vector3(0.155, -0.397, -1.322), "axis": Vector3(-0.476, 0.523, -0.707), "edge": Vector3(-0.774, -0.631, 0.054), "elbow": Vector3(0.963, -0.619, -0.926)},
			{"t": 1.00, "grip": Vector3(0.154, -0.405, -1.325), "axis": Vector3(-0.477, 0.516, -0.711), "edge": Vector3(-0.774, -0.630, 0.062), "elbow": Vector3(0.962, -0.626, -0.929)},
		],
	},
	"running_cut": {  # hatchet dash: a flat chop at chest height, right to left as you pass
		"from": Vector2(84, 4), "to": Vector2(-84, 0), "width": 17.0,
		"wind": [Vector2(52, -44), 24.0, 1.05, 1.0, 20.0, 0.0, 0.85],
		"strike": [Vector2(-186, -28), -26.0, 1.0, 1.0, 0.0, -10.0, 0.95],
		"follow": [Vector2(-212, -4), -36.0, 0.97, 1.0, -2.0, -10.0, 0.9],
		"path": {
			"strike": [[Vector2(-20, -40), 10.0, 1.02, 1.0, 55.0, -10.0, 1.2], [Vector2(-100, -34), -10.0, 1.0, 1.0, 45.0, -10.0, 1.2]],
			"follow": [[Vector2(-222, -8), -32.0, 0.97, 1.0, -5.0, -10.0, 0.88]],
		},
		"mirror": "", "whoosh": "whoosh_rl",
	},
	"hock": {    # hatchet slide: a low hooked chop down at the legs
		"from": Vector2(62, -18), "to": Vector2(-56, -42), "width": 15.0,
		"wind": [Vector2(40, 6), 22.0, 1.02, 1.0, 20.0, 0.0, 0.88],
		"strike": [Vector2(-150, 74), -32.0, 1.0, 1.0, 15.0, -10.0, 0.95],
		"follow": [Vector2(-172, 100), -42.0, 0.97, 1.0, 2.0, -10.0, 0.9],
		"path": {
			"strike": [[Vector2(-20, 20), 0.0, 1.0, 1.0, 55.0, -10.0, 1.2], [Vector2(-90, 50), -20.0, 1.0, 1.0, 45.0, -10.0, 1.15]],
			"follow": [[Vector2(-180, 108), -38.0, 0.97, 1.0, 0.0, -10.0, 0.88]],
		},
		"mirror": "", "whoosh": "whoosh_rl",
	},
	"felling": {  # hatchet air: raised far back overhead, one heavy chop driven down past the crosshair
		"from": Vector2(0, 52), "to": Vector2(0, -64), "width": 16.0,
		"wind": [Vector2(-84, -116), -6.0, 1.2, 1.0, -20.0, 0.0, 0.85],
		"strike": [Vector2(-104, 84), -50.0, 1.06, 1.0, 30.0, -20.0, 1.0],
		"follow": [Vector2(-108, 124), -60.0, 1.02, 1.0, 22.0, -10.0, 0.88],
		"path": {
			"strike": [[Vector2(-92, -60), -30.0, 1.15, 1.0, 35.0, -30.0, 1.15], [Vector2(-100, 10), -35.0, 1.1, 1.0, 45.0, -30.0, 1.3]],
			"follow": [[Vector2(-110, 134), -54.0, 1.02, 1.0, 20.0, -10.0, 0.85]],
		},
		"mirror": "", "whoosh": "whoosh_heavy",
	},
	"low": {    # low sweep at the legs (slide attacks)
		"from": Vector2(70, -26), "to": Vector2(-70, -34), "width": 16.0,
		"wind": [Vector2(40, 30), 70.0, 1.0, 1.0],
		"strike": [Vector2(-160, 40), -95.0, 1.0, 1.0],
		"follow": [Vector2(-185, 60), -100.0, 0.97, 1.0],
		"mirror": "", "whoosh": "whoosh_rl",
	},
	"rise": {   # upswing: low centre -> high
		"from": Vector2(-6, -42), "to": Vector2(6, 42), "width": 20.0,
		"wind": [Vector2(-80, 92), -25.0, 1.0, 1.0],
		"strike": [Vector2(-110, -110), 18.0, 1.1, 1.0],
		"follow": [Vector2(-110, -130), 24.0, 1.1, 1.0],
		"mirror": "", "whoosh": "whoosh_heavy",
	},
	"hook": {   # rising backhand hook (War Pick finisher)
		"from": Vector2(-50, -20), "to": Vector2(40, 30), "width": 14.0,
		"wind": [Vector2(-170, 10), -80.0, 1.04, -1.0],
		"strike": [Vector2(20, -56), 60.0, 1.02, -1.0],
		"follow": [Vector2(46, -40), 74.0, 0.98, -1.0],
		"mirror": "", "whoosh": "whoosh_lr",
	},
	"thrust": { # straight stab at the crosshair; pierces
		"kind": "thrust", "from": Vector2(0, -1), "to": Vector2(0, -1), "width": 7.0,
		"reach_from": 0.45, "reach_to": 1.15,
		"wind": [Vector2(14, 26), 3.0, 0.9, 1.0],
		"strike": [Vector2(-46, -44), -5.0, 1.3, 1.0],
		"follow": [Vector2(-40, -36), -5.0, 1.25, 1.0],
		"mirror": "", "whoosh": "whoosh_c",
	},
	"lunge": {  # long thrust (spear dash attack)
		"kind": "thrust", "from": Vector2(0, -1), "to": Vector2(0, -1), "width": 8.0,
		"reach_from": 0.5, "reach_to": 1.4,
		"wind": [Vector2(160, 80), -20.0, 0.95, 1.0, 32.0, 0.0, 0.65],
		"strike": [Vector2(-30, -52), -26.0, 1.35, 1.0, 35.0, 0.0, 1.6],
		"follow": [Vector2(-32, -54), -26.0, 1.32, 1.0, 35.0, 0.0, 1.6],
		"path": {
			"strike": [[Vector2(40, 0), -24.0, 1.2, 1.0, 34.0, 0.0, 1.0]],
			"follow": [[Vector2(-38, -58), -26.0, 1.35, 1.0, 35.0, 0.0, 1.7]],
		},
		"mirror": "", "whoosh": "whoosh_c",
	},
	"ram": {    # short, wide shove with the haft (maul dash attack)
		"kind": "thrust", "from": Vector2(0, -6), "to": Vector2(0, -6), "width": 20.0,
		"reach_from": 0.3, "reach_to": 0.8,
		"wind": [Vector2(10, 40), -60.0, 0.95, 1.0],
		"strike": [Vector2(-70, -10), -80.0, 1.15, 1.0],
		"follow": [Vector2(-64, -4), -80.0, 1.1, 1.0],
		"mirror": "", "whoosh": "whoosh_heavy",
	},
	"stab_down": {  # spear down: raised steeply, driven straight down out of view (pogo); aimed at the crosshair
		"kind": "thrust", "from": Vector2(0, 0), "to": Vector2(0, 0), "width": 12.0,
		"reach_from": 0.4, "reach_to": 1.1,
		"wind": [Vector2(30, -60), 10.0, 1.0, 1.0],
		"strike": [Vector2(60, 100), -45.0, 1.2, 1.0],
		"follow": [Vector2(60, 110), -45.0, 1.18, 1.0],
		"mirror": "", "whoosh": "whoosh_c",
	},
	# ---- sickle (reaping: hooks pull in, the finisher and air attack cut all round you) ----
	"reap": {   # sickle step 3: blade laid out to the right, hooked and dragged across low, pulled in to the left
		"from": Vector2(55, -6), "to": Vector2(-45, -14), "width": 20.0,
		"wind": [Vector2(60, 20), 55.0, 0.95, 1.0, 30.0, -10.0, 1.2],
		"strike": [Vector2(-159, 35), -10.0, 1.05, 1.0, 10.0, -20.0, 0.95],
		"follow": [Vector2(-168, 22), -10.0, 1.05, 1.0, -10.0, -20.0, 0.92],
		"path": {
			"wind": [[Vector2(20, 10), 50.0, 0.95, 1.0, 20.0, 0.0, 1.1]],
			"strike": [[Vector2(-20, 10), 40.0, 1.0, 1.0, 40.0, -20.0, 1.3], [Vector2(-90, 20), 20.0, 1.0, 1.0, 35.0, -20.0, 1.15]],
			"follow": [[Vector2(-172, 18), -25.0, 1.05, 1.0, -15.0, -20.0, 0.9]],
		},
		"mirror": "", "whoosh": "whoosh_rl",
	},
	"crescent": {   # sickle finisher: flat to the right, one big arc over and off to the left; hits all round you
		"kind": "spin", "from": Vector2(100, 0), "to": Vector2(-260, -4), "width": 26.0,
		"wind": [Vector2(-60, -10), 60.0, 1.06, 1.0, 38.0, -10.0, 0.87],
		"strike": [Vector2(-188, -62), -20.0, 1.0, 1.0, -5.0, -10.0, 1.0],
		"follow": [Vector2(-190, -56), -30.0, 0.97, 1.0, -5.0, -20.0, 0.98],
		"path": {
			"wind": [[Vector2(-40, 10), 55.0, 1.0, 1.0, 30.0, -10.0, 0.87]],
			"strike": [[Vector2(-150, -30), 20.0, 1.0, 1.0, 50.0, -10.0, 1.32], [Vector2(-180, -62), 0.0, 1.0, 1.0, 10.0, -10.0, 1.16]],
			"follow": [[Vector2(-190, -50), -38.0, 0.97, 1.0, -5.0, -20.0, 0.96]],
		},
		"mirror": "", "whoosh": "whoosh_rl",
	},
	"passing": {  # sickle dash: raised on the right, dragged across and left trailing out to the left
		"from": Vector2(35, -4), "to": Vector2(-100, -2), "width": 18.0,
		"wind": [Vector2(-59, -10), 39.0, 1.0, 1.0, -15.0, 0.0, 0.8],
		"strike": [Vector2(-176, -10), -11.0, 1.0, 1.0, 15.0, -10.0, 1.0],
		"follow": [Vector2(-184, -14), -11.0, 0.97, 1.0, -8.0, -10.0, 0.92],
		"path": {
			"strike": [[Vector2(-108, -20), 9.0, 1.0, 1.0, 50.0, 0.0, 1.32], [Vector2(-162, 0), -21.0, 1.0, 1.0, 45.0, 0.0, 1.16]],
			"follow": [[Vector2(-186, -10), -9.0, 0.97, 1.0, -20.0, -10.0, 0.9]],
		},
		"mirror": "", "whoosh": "whoosh_rl",
	},
	"hamstring": {  # sickle slide: out low to the right, hooked behind the legs and yanked in close
		"from": Vector2(60, -30), "to": Vector2(2, -36), "width": 18.0,
		"wind": [Vector2(-80, 30), 60.0, 0.95, 1.0, 55.0, -30.0, 1.32],
		"strike": [Vector2(-160, 36), -20.0, 1.18, 1.0, -2.0, -20.0, 0.84],
		"follow": [Vector2(-170, 44), -28.0, 1.18, 1.0, -8.0, -20.0, 0.81],
		"path": {
			"strike": [[Vector2(-110, 36), 40.0, 1.0, 1.0, 60.0, -30.0, 1.32], [Vector2(-150, 36), 10.0, 1.1, 1.0, 30.0, -20.0, 1.0]],
			"follow": [[Vector2(-176, 50), -36.0, 1.18, 1.0, -12.0, -20.0, 0.8]],
		},
		"mirror": "", "whoosh": "whoosh_rl",
	},
	"fall_reap": {  # sickle air: blade lifted high overhead, hooked steeply down in front and pulled in
		"from": Vector2(6, 50), "to": Vector2(-4, -30), "width": 20.0,
		"wind": [Vector2(-20, -55), 0.0, 1.0, 1.0, -8.0, 0.0, 0.9],
		"strike": [Vector2(-35, 15), -30.0, 1.1, 1.0, 5.0, -20.0, 0.9],
		"follow": [Vector2(-38, 30), -25.0, 1.08, 1.0, -8.0, -20.0, 0.85],
		"path": {
			"strike": [[Vector2(-30, -55), -10.0, 1.05, 1.0, 30.0, -20.0, 1.2], [Vector2(-34, -20), -20.0, 1.08, 1.0, 50.0, -20.0, 1.28]],
			"follow": [[Vector2(-40, 34), -22.0, 1.08, 1.0, -10.0, -20.0, 0.85]],
		},
		"mirror": "", "whoosh": "whoosh_heavy",
	},
	# ---- war pick (precision: a point that punctures, a hook that pries; works up and down) ----
	"peck": {   # raised high right, a quick narrow spike down onto the crosshair (pick step 1)
		"from": Vector2(14, 45), "to": Vector2(-2, -40), "width": 10.0,
		"wind": [Vector2(0, -80), 40.0, 1.1, 1.0],
		"strike": [Vector2(-110, 40), -30.0, 1.02, 1.0],
		"follow": [Vector2(-115, 70), -38.0, 0.98, 1.0],
		"mirror": "", "whoosh": "whoosh_heavy",
		"track": {"cock": 0.20, "strike": 0.70, "hit": 0.60},
		"track3d": [   # authored in tools/models/swings/swings.py: camera-space grip, haft, edge, elbow
			{"t": 0.00, "grip": Vector3(0.272, -0.138, -1.201), "axis": Vector3(-0.024, 0.986, 0.165), "edge": Vector3(-0.056, 0.163, -0.985), "elbow": Vector3(0.887, -0.778, -0.976)},
			{"t": 0.04, "grip": Vector3(0.275, -0.126, -1.198), "axis": Vector3(-0.041, 0.970, 0.238), "edge": Vector3(-0.013, 0.238, -0.971), "elbow": Vector3(0.897, -0.760, -0.972)},
			{"t": 0.08, "grip": Vector3(0.283, -0.097, -1.191), "axis": Vector3(-0.101, 0.907, 0.408), "edge": Vector3(0.070, 0.416, -0.907), "elbow": Vector3(0.921, -0.717, -0.960)},
			{"t": 0.12, "grip": Vector3(0.292, -0.061, -1.182), "axis": Vector3(-0.199, 0.786, 0.586), "edge": Vector3(0.132, 0.614, -0.778), "elbow": Vector3(0.946, -0.663, -0.942)},
			{"t": 0.16, "grip": Vector3(0.300, -0.028, -1.175), "axis": Vector3(-0.294, 0.649, 0.701), "edge": Vector3(0.146, 0.756, -0.638), "elbow": Vector3(0.964, -0.615, -0.925)},
			{"t": 0.20, "grip": Vector3(0.302, -0.001, -1.174), "axis": Vector3(-0.335, 0.590, 0.735), "edge": Vector3(0.142, 0.802, -0.580), "elbow": Vector3(0.966, -0.587, -0.914)},
			{"t": 0.24, "grip": Vector3(0.302, 0.021, -1.181), "axis": Vector3(-0.312, 0.634, 0.708), "edge": Vector3(0.147, 0.768, -0.623), "elbow": Vector3(0.949, -0.580, -0.914)},
			{"t": 0.28, "grip": Vector3(0.300, 0.044, -1.193), "axis": Vector3(-0.251, 0.723, 0.643), "edge": Vector3(0.147, 0.685, -0.714), "elbow": Vector3(0.920, -0.582, -0.918)},
			{"t": 0.32, "grip": Vector3(0.295, 0.060, -1.210), "axis": Vector3(-0.168, 0.826, 0.538), "edge": Vector3(0.120, 0.558, -0.821), "elbow": Vector3(0.884, -0.591, -0.925)},
			{"t": 0.36, "grip": Vector3(0.288, 0.068, -1.229), "axis": Vector3(-0.082, 0.914, 0.397), "edge": Vector3(0.055, 0.402, -0.914), "elbow": Vector3(0.848, -0.603, -0.931)},
			{"t": 0.40, "grip": Vector3(0.276, 0.067, -1.245), "axis": Vector3(-0.016, 0.971, 0.238), "edge": Vector3(-0.040, 0.237, -0.971), "elbow": Vector3(0.815, -0.615, -0.936)},
			{"t": 0.44, "grip": Vector3(0.260, 0.060, -1.255), "axis": Vector3(0.015, 0.996, 0.085), "edge": Vector3(-0.145, 0.087, -0.986), "elbow": Vector3(0.793, -0.622, -0.939)},
			{"t": 0.45, "grip": Vector3(0.256, 0.057, -1.256), "axis": Vector3(0.016, 0.999, 0.051), "edge": Vector3(-0.169, 0.053, -0.984), "elbow": Vector3(0.790, -0.623, -0.939)},
			{"t": 0.48, "grip": Vector3(0.239, 0.044, -1.252), "axis": Vector3(0.001, 0.998, -0.062), "edge": Vector3(-0.241, -0.060, -0.969), "elbow": Vector3(0.789, -0.623, -0.939)},
			{"t": 0.52, "grip": Vector3(0.210, 0.010, -1.235), "axis": Vector3(-0.070, 0.970, -0.233), "edge": Vector3(-0.329, -0.243, -0.912), "elbow": Vector3(0.804, -0.619, -0.938)},
			{"t": 0.56, "grip": Vector3(0.181, -0.037, -1.216), "axis": Vector3(-0.179, 0.901, -0.396), "edge": Vector3(-0.379, -0.434, -0.817), "elbow": Vector3(0.829, -0.614, -0.936)},
			{"t": 0.60, "grip": Vector3(0.161, -0.088, -1.205), "axis": Vector3(-0.281, 0.810, -0.515), "edge": Vector3(-0.388, -0.586, -0.711), "elbow": Vector3(0.850, -0.613, -0.935)},
			{"t": 0.62, "grip": Vector3(0.155, -0.108, -1.205), "axis": Vector3(-0.313, 0.774, -0.551), "edge": Vector3(-0.386, -0.633, -0.671), "elbow": Vector3(0.857, -0.615, -0.935)},
			{"t": 0.64, "grip": Vector3(0.151, -0.126, -1.207), "axis": Vector3(-0.335, 0.744, -0.577), "edge": Vector3(-0.383, -0.668, -0.638), "elbow": Vector3(0.862, -0.618, -0.936)},
			{"t": 0.68, "grip": Vector3(0.144, -0.165, -1.216), "axis": Vector3(-0.374, 0.686, -0.624), "edge": Vector3(-0.373, -0.728, -0.576), "elbow": Vector3(0.871, -0.628, -0.939)},
			{"t": 0.72, "grip": Vector3(0.140, -0.207, -1.228), "axis": Vector3(-0.405, 0.628, -0.664), "edge": Vector3(-0.359, -0.777, -0.517), "elbow": Vector3(0.880, -0.639, -0.942)},
			{"t": 0.76, "grip": Vector3(0.137, -0.248, -1.241), "axis": Vector3(-0.428, 0.575, -0.697), "edge": Vector3(-0.342, -0.817, -0.464), "elbow": Vector3(0.888, -0.652, -0.945)},
			{"t": 0.80, "grip": Vector3(0.136, -0.289, -1.255), "axis": Vector3(-0.444, 0.527, -0.725), "edge": Vector3(-0.326, -0.849, -0.417), "elbow": Vector3(0.896, -0.666, -0.949)},
			{"t": 0.84, "grip": Vector3(0.135, -0.326, -1.269), "axis": Vector3(-0.455, 0.485, -0.747), "edge": Vector3(-0.311, -0.872, -0.377), "elbow": Vector3(0.903, -0.679, -0.952)},
			{"t": 0.88, "grip": Vector3(0.136, -0.359, -1.281), "axis": Vector3(-0.461, 0.452, -0.764), "edge": Vector3(-0.298, -0.890, -0.346), "elbow": Vector3(0.909, -0.691, -0.954)},
			{"t": 0.92, "grip": Vector3(0.137, -0.385, -1.290), "axis": Vector3(-0.463, 0.427, -0.776), "edge": Vector3(-0.288, -0.901, -0.323), "elbow": Vector3(0.913, -0.701, -0.956)},
			{"t": 0.96, "grip": Vector3(0.138, -0.401, -1.296), "axis": Vector3(-0.464, 0.412, -0.784), "edge": Vector3(-0.282, -0.908, -0.310), "elbow": Vector3(0.916, -0.707, -0.958)},
			{"t": 1.00, "grip": Vector3(0.138, -0.407, -1.299), "axis": Vector3(-0.464, 0.407, -0.787), "edge": Vector3(-0.280, -0.910, -0.305), "elbow": Vector3(0.917, -0.709, -0.958)},
		],
	},
	"cross": {  # raised high left, spiked down across onto the crosshair (pick step 2)
		"from": Vector2(-14, 45), "to": Vector2(2, -40), "width": 10.0,
		"wind": [Vector2(-200, -100), -20.0, 1.1, 1.0, 10.0, 0.0, 1.0],
		"strike": [Vector2(-130, 40), -70.0, 1.02, 1.0, 38.0, 0.0, 1.0],
		"follow": [Vector2(-125, 66), -78.0, 0.98, 1.0, 38.0, 0.0, 1.0],
		"mirror": "", "whoosh": "whoosh_heavy",
		"track": {"cock": 0.24, "strike": 0.72, "hit": 0.54, "back": 1},
		"track3d": [   # authored in tools/models/swings/swings.py: camera-space grip, haft, edge, elbow
			{"t": 0.00, "grip": Vector3(0.138, -0.407, -1.299), "axis": Vector3(-0.464, 0.407, -0.787), "edge": Vector3(-0.280, -0.910, -0.305), "elbow": Vector3(0.917, -0.709, -0.958)},
			{"t": 0.04, "grip": Vector3(0.116, -0.393, -1.293), "axis": Vector3(-0.520, 0.458, -0.721), "edge": Vector3(-0.292, -0.889, -0.353), "elbow": Vector3(0.902, -0.687, -0.954)},
			{"t": 0.08, "grip": Vector3(0.062, -0.353, -1.277), "axis": Vector3(-0.647, 0.550, -0.528), "edge": Vector3(-0.333, -0.827, -0.453), "elbow": Vector3(0.862, -0.631, -0.940)},
			{"t": 0.12, "grip": Vector3(-0.006, -0.292, -1.249), "axis": Vector3(-0.774, 0.589, -0.234), "edge": Vector3(-0.403, -0.743, -0.535), "elbow": Vector3(0.807, -0.559, -0.916)},
			{"t": 0.16, "grip": Vector3(-0.073, -0.206, -1.203), "axis": Vector3(-0.827, 0.556, 0.082), "edge": Vector3(-0.500, -0.660, -0.560), "elbow": Vector3(0.747, -0.489, -0.884)},
			{"t": 0.20, "grip": Vector3(-0.128, -0.116, -1.152), "axis": Vector3(-0.801, 0.506, 0.320), "edge": Vector3(-0.594, -0.603, -0.532), "elbow": Vector3(0.691, -0.435, -0.853)},
			{"t": 0.24, "grip": Vector3(-0.170, -0.069, -1.125), "axis": Vector3(-0.764, 0.505, 0.402), "edge": Vector3(-0.645, -0.589, -0.487), "elbow": Vector3(0.642, -0.412, -0.834)},
			{"t": 0.28, "grip": Vector3(-0.190, -0.012, -1.105), "axis": Vector3(-0.683, 0.666, 0.301), "edge": Vector3(-0.727, -0.575, -0.375), "elbow": Vector3(0.592, -0.429, -0.835)},
			{"t": 0.32, "grip": Vector3(-0.190, 0.027, -1.109), "axis": Vector3(-0.580, 0.814, -0.002), "edge": Vector3(-0.804, -0.573, -0.160), "elbow": Vector3(0.534, -0.479, -0.848)},
			{"t": 0.36, "grip": Vector3(-0.173, 0.034, -1.144), "axis": Vector3(-0.549, 0.749, -0.371), "edge": Vector3(-0.833, -0.525, 0.173), "elbow": Vector3(0.474, -0.545, -0.862)},
			{"t": 0.40, "grip": Vector3(-0.148, 0.010, -1.200), "axis": Vector3(-0.628, 0.513, -0.586), "edge": Vector3(-0.777, -0.362, 0.515), "elbow": Vector3(0.421, -0.611, -0.870)},
			{"t": 0.44, "grip": Vector3(-0.125, -0.027, -1.258), "axis": Vector3(-0.733, 0.305, -0.608), "edge": Vector3(-0.670, -0.171, 0.723), "elbow": Vector3(0.383, -0.660, -0.873)},
			{"t": 0.45, "grip": Vector3(-0.121, -0.035, -1.271), "axis": Vector3(-0.750, 0.275, -0.601), "edge": Vector3(-0.649, -0.135, 0.748), "elbow": Vector3(0.377, -0.668, -0.873)},
			{"t": 0.48, "grip": Vector3(-0.106, -0.050, -1.307), "axis": Vector3(-0.736, 0.203, -0.645), "edge": Vector3(-0.667, -0.060, 0.743), "elbow": Vector3(0.371, -0.674, -0.872)},
			{"t": 0.52, "grip": Vector3(-0.078, -0.053, -1.355), "axis": Vector3(-0.600, 0.147, -0.786), "edge": Vector3(-0.798, -0.038, 0.602), "elbow": Vector3(0.386, -0.660, -0.874)},
			{"t": 0.56, "grip": Vector3(-0.041, -0.044, -1.395), "axis": Vector3(-0.366, 0.147, -0.919), "edge": Vector3(-0.930, -0.066, 0.361), "elbow": Vector3(0.413, -0.636, -0.876)},
			{"t": 0.60, "grip": Vector3(-0.009, -0.033, -1.419), "axis": Vector3(-0.141, 0.191, -0.971), "edge": Vector3(-0.988, -0.087, 0.126), "elbow": Vector3(0.434, -0.624, -0.879)},
			{"t": 0.62, "grip": Vector3(-0.002, -0.032, -1.421), "axis": Vector3(-0.069, 0.210, -0.975), "edge": Vector3(-0.995, -0.089, 0.051), "elbow": Vector3(0.437, -0.629, -0.882)},
			{"t": 0.64, "grip": Vector3(0.001, -0.033, -1.419), "axis": Vector3(-0.017, 0.227, -0.974), "edge": Vector3(-0.996, -0.087, -0.003), "elbow": Vector3(0.435, -0.640, -0.885)},
			{"t": 0.68, "grip": Vector3(0.010, -0.035, -1.409), "axis": Vector3(0.091, 0.269, -0.959), "edge": Vector3(-0.991, -0.071, -0.114), "elbow": Vector3(0.430, -0.670, -0.893)},
			{"t": 0.72, "grip": Vector3(0.025, -0.037, -1.393), "axis": Vector3(0.206, 0.316, -0.926), "edge": Vector3(-0.973, -0.037, -0.229), "elbow": Vector3(0.421, -0.707, -0.900)},
			{"t": 0.76, "grip": Vector3(0.051, -0.040, -1.375), "axis": Vector3(0.330, 0.358, -0.873), "edge": Vector3(-0.938, 0.018, -0.347), "elbow": Vector3(0.410, -0.750, -0.907)},
			{"t": 0.80, "grip": Vector3(0.088, -0.045, -1.356), "axis": Vector3(0.457, 0.385, -0.802), "edge": Vector3(-0.883, 0.088, -0.461), "elbow": Vector3(0.399, -0.794, -0.912)},
			{"t": 0.84, "grip": Vector3(0.134, -0.055, -1.339), "axis": Vector3(0.577, 0.391, -0.717), "edge": Vector3(-0.810, 0.162, -0.563), "elbow": Vector3(0.388, -0.838, -0.915)},
			{"t": 0.88, "grip": Vector3(0.183, -0.068, -1.324), "axis": Vector3(0.680, 0.379, -0.627), "edge": Vector3(-0.726, 0.230, -0.648), "elbow": Vector3(0.379, -0.877, -0.917)},
			{"t": 0.92, "grip": Vector3(0.227, -0.083, -1.312), "axis": Vector3(0.758, 0.358, -0.545), "edge": Vector3(-0.644, 0.282, -0.711), "elbow": Vector3(0.371, -0.909, -0.917)},
			{"t": 0.96, "grip": Vector3(0.258, -0.095, -1.304), "axis": Vector3(0.806, 0.338, -0.486), "edge": Vector3(-0.584, 0.314, -0.749), "elbow": Vector3(0.366, -0.930, -0.917)},
			{"t": 1.00, "grip": Vector3(0.270, -0.100, -1.301), "axis": Vector3(0.822, 0.330, -0.464), "edge": Vector3(-0.560, 0.325, -0.762), "elbow": Vector3(0.364, -0.938, -0.916)},
		],
	},
	"pry": {    # pick finisher: in low and straight on up and back, ripping toward you (one motion)
		"from": Vector2(-10, -30), "to": Vector2(20, 40), "width": 14.0,
		"wind": [Vector2(-120, 30), -40.0, 1.04, 1.0],
		"strike": [Vector2(0, -80), 50.0, 1.04, 1.0],
		"follow": [Vector2(20, -90), 60.0, 1.0, 1.0],
		"mirror": "", "whoosh": "whoosh_lr",
		"track": {"cock": 0.24, "strike": 0.72, "hit": 0.39},
		"track3d": [   # authored in tools/models/swings/swings.py: camera-space grip, haft, edge, elbow
			{"t": 0.00, "grip": Vector3(0.270, -0.100, -1.301), "axis": Vector3(0.822, 0.330, -0.464), "edge": Vector3(-0.560, 0.325, -0.762), "elbow": Vector3(0.364, -0.938, -0.916)},
			{"t": 0.04, "grip": Vector3(0.266, -0.106, -1.298), "axis": Vector3(0.817, 0.271, -0.508), "edge": Vector3(-0.574, 0.305, -0.760), "elbow": Vector3(0.335, -0.941, -0.904)},
			{"t": 0.08, "grip": Vector3(0.252, -0.128, -1.294), "axis": Vector3(0.782, 0.119, -0.612), "edge": Vector3(-0.620, 0.255, -0.742), "elbow": Vector3(0.261, -0.948, -0.871)},
			{"t": 0.12, "grip": Vector3(0.227, -0.174, -1.295), "axis": Vector3(0.682, -0.086, -0.726), "edge": Vector3(-0.703, 0.196, -0.684), "elbow": Vector3(0.166, -0.955, -0.818)},
			{"t": 0.16, "grip": Vector3(0.188, -0.240, -1.300), "axis": Vector3(0.519, -0.291, -0.804), "edge": Vector3(-0.801, 0.162, -0.576), "elbow": Vector3(0.072, -0.960, -0.753)},
			{"t": 0.20, "grip": Vector3(0.139, -0.308, -1.306), "axis": Vector3(0.329, -0.442, -0.834), "edge": Vector3(-0.879, 0.178, -0.442), "elbow": Vector3(-0.004, -0.959, -0.690)},
			{"t": 0.24, "grip": Vector3(0.096, -0.350, -1.312), "axis": Vector3(0.169, -0.502, -0.848), "edge": Vector3(-0.912, 0.248, -0.328), "elbow": Vector3(-0.048, -0.949, -0.648)},
			{"t": 0.28, "grip": Vector3(0.091, -0.349, -1.336), "axis": Vector3(0.076, -0.465, -0.882), "edge": Vector3(-0.890, 0.367, -0.270), "elbow": Vector3(-0.047, -0.926, -0.647)},
			{"t": 0.32, "grip": Vector3(0.061, -0.316, -1.348), "axis": Vector3(0.011, -0.356, -0.934), "edge": Vector3(-0.830, 0.518, -0.208), "elbow": Vector3(-0.045, -0.891, -0.645)},
			{"t": 0.36, "grip": Vector3(0.052, -0.263, -1.364), "axis": Vector3(0.006, -0.209, -0.978), "edge": Vector3(-0.735, 0.662, -0.146), "elbow": Vector3(-0.024, -0.850, -0.659)},
			{"t": 0.40, "grip": Vector3(0.055, -0.207, -1.377), "axis": Vector3(0.042, -0.058, -0.997), "edge": Vector3(-0.628, 0.775, -0.072), "elbow": Vector3(0.006, -0.810, -0.679)},
			{"t": 0.44, "grip": Vector3(0.058, -0.159, -1.383), "axis": Vector3(0.081, 0.070, -0.994), "edge": Vector3(-0.538, 0.843, 0.016), "elbow": Vector3(0.032, -0.777, -0.695)},
			{"t": 0.45, "grip": Vector3(0.058, -0.149, -1.382), "axis": Vector3(0.086, 0.098, -0.991), "edge": Vector3(-0.520, 0.853, 0.039), "elbow": Vector3(0.037, -0.771, -0.697)},
			{"t": 0.48, "grip": Vector3(0.055, -0.123, -1.377), "axis": Vector3(0.079, 0.186, -0.979), "edge": Vector3(-0.477, 0.870, 0.127), "elbow": Vector3(0.048, -0.756, -0.703)},
			{"t": 0.52, "grip": Vector3(0.050, -0.091, -1.363), "axis": Vector3(0.041, 0.320, -0.946), "edge": Vector3(-0.434, 0.859, 0.272), "elbow": Vector3(0.062, -0.741, -0.710)},
			{"t": 0.56, "grip": Vector3(0.049, -0.062, -1.345), "axis": Vector3(-0.000, 0.453, -0.892), "edge": Vector3(-0.402, 0.817, 0.415), "elbow": Vector3(0.076, -0.733, -0.719)},
			{"t": 0.60, "grip": Vector3(0.055, -0.035, -1.326), "axis": Vector3(-0.019, 0.558, -0.829), "edge": Vector3(-0.393, 0.759, 0.520), "elbow": Vector3(0.093, -0.728, -0.730)},
			{"t": 0.62, "grip": Vector3(0.062, -0.022, -1.318), "axis": Vector3(-0.012, 0.596, -0.803), "edge": Vector3(-0.404, 0.732, 0.549), "elbow": Vector3(0.103, -0.727, -0.738)},
			{"t": 0.64, "grip": Vector3(0.072, -0.008, -1.310), "axis": Vector3(0.003, 0.626, -0.779), "edge": Vector3(-0.425, 0.707, 0.566), "elbow": Vector3(0.114, -0.726, -0.746)},
			{"t": 0.68, "grip": Vector3(0.092, 0.022, -1.289), "axis": Vector3(0.036, 0.688, -0.725), "edge": Vector3(-0.484, 0.647, 0.590), "elbow": Vector3(0.142, -0.725, -0.765)},
			{"t": 0.72, "grip": Vector3(0.111, 0.051, -1.265), "axis": Vector3(0.067, 0.747, -0.661), "edge": Vector3(-0.557, 0.578, 0.596), "elbow": Vector3(0.174, -0.725, -0.786)},
			{"t": 0.76, "grip": Vector3(0.126, 0.076, -1.238), "axis": Vector3(0.091, 0.803, -0.589), "edge": Vector3(-0.636, 0.502, 0.586), "elbow": Vector3(0.208, -0.727, -0.807)},
			{"t": 0.80, "grip": Vector3(0.134, 0.096, -1.211), "axis": Vector3(0.104, 0.850, -0.516), "edge": Vector3(-0.710, 0.427, 0.560), "elbow": Vector3(0.243, -0.729, -0.828)},
			{"t": 0.84, "grip": Vector3(0.136, 0.108, -1.185), "axis": Vector3(0.107, 0.891, -0.441), "edge": Vector3(-0.775, 0.353, 0.525), "elbow": Vector3(0.277, -0.731, -0.846)},
			{"t": 0.88, "grip": Vector3(0.134, 0.115, -1.162), "axis": Vector3(0.099, 0.923, -0.371), "edge": Vector3(-0.826, 0.284, 0.487), "elbow": Vector3(0.307, -0.733, -0.861)},
			{"t": 0.92, "grip": Vector3(0.129, 0.117, -1.145), "axis": Vector3(0.088, 0.945, -0.314), "edge": Vector3(-0.862, 0.230, 0.452), "elbow": Vector3(0.332, -0.735, -0.873)},
			{"t": 0.96, "grip": Vector3(0.125, 0.116, -1.135), "axis": Vector3(0.078, 0.958, -0.277), "edge": Vector3(-0.883, 0.196, 0.426), "elbow": Vector3(0.348, -0.737, -0.880)},
			{"t": 1.00, "grip": Vector3(0.124, 0.116, -1.131), "axis": Vector3(0.074, 0.962, -0.264), "edge": Vector3(-0.890, 0.183, 0.417), "elbow": Vector3(0.354, -0.737, -0.883)},
		],
	},
	"puncture": {   # pick dash: a running jab, spike first, held short like a punch-dagger; pierces
		"kind": "thrust", "from": Vector2(0, -1), "to": Vector2(0, -1), "width": 8.0,
		"reach_from": 0.5, "reach_to": 1.1,
		"wind": [Vector2(-40, 20), 60.0, 0.95, 1.0, 18.0, 0.0, 1.0],
		"strike": [Vector2(-120, -30), 20.0, 1.25, 1.0, 6.0, 0.0, 1.0],
		"follow": [Vector2(-115, -20), 18.0, 1.2, 1.0, 7.2, 0.0, 1.0],
		"mirror": "", "whoosh": "whoosh_c",
	},
	"ankle": {  # pick slide: the back hook low behind the legs, yanked up toward you
		"from": Vector2(40, -30), "to": Vector2(0, -36), "width": 16.0,
		"wind": [Vector2(-40, 20), -60.0, 1.0, 1.0, 54.0, 0.0, 1.0],
		"strike": [Vector2(-150, 40), 20.0, 1.1, 1.0, 6.0, 0.0, 1.0],
		"follow": [Vector2(-155, 50), 28.0, 1.08, 1.0, 11.2, 0.0, 1.0],
		"mirror": "", "whoosh": "whoosh_rl",
	},
	"crown": {  # pick air: lifted high overhead, plunged steeply down
		"from": Vector2(0, 55), "to": Vector2(0, -50), "width": 12.0,
		"wind": [Vector2(-100, -110), 20.0, 1.15, 1.0, 6.0, 0.0, 1.0],
		"strike": [Vector2(-125, 50), -50.0, 1.0, 1.0, 28.0, 0.0, 1.0],
		"follow": [Vector2(-128, 80), -58.0, 0.98, 1.0, 32.8, 0.0, 1.0],
		"mirror": "", "whoosh": "whoosh_heavy",
	},
	"piton": {  # pick down: raised, spike chopped straight down out of view (pogo); aimed at the crosshair
		"kind": "thrust", "from": Vector2(0, 0), "to": Vector2(0, 0), "width": 12.0,
		"reach_from": 0.4, "reach_to": 1.1,
		"wind": [Vector2(0, -80), 30.0, 1.05, 1.0],
		"strike": [Vector2(-60, 110), -60.0, 1.15, 1.0],
		"follow": [Vector2(-60, 118), -60.0, 1.12, 1.0],
		"mirror": "", "whoosh": "whoosh_c",
	},
	# ---- spear (reach: keep them at the tip; variety from where it's held) ----
	"jab": {    # spear step 1: quick underhand stab from the hip, slightly rising; pierces
		"kind": "thrust", "from": Vector2(0, -1), "to": Vector2(0, -1), "width": 7.0,
		"reach_from": 0.45, "reach_to": 1.15,
		"wind": [Vector2(150, 70), -20.0, 1.0, 1.0, 32.0, 0.0, 0.7],
		"strike": [Vector2(-12, -47), -28.0, 1.25, 1.0, 35.0, 0.0, 1.45],
		"follow": [Vector2(-15, -49), -28.0, 1.22, 1.0, 35.0, 0.0, 1.45],
		"path": {
			"wind": [[Vector2(110, 40), -22.0, 1.0, 1.0, 33.0, 0.0, 0.85]],
			"strike": [[Vector2(31, -6), -26.0, 1.15, 1.0, 34.0, 0.0, 1.05]],
			"follow": [[Vector2(-22, -54), -28.0, 1.25, 1.0, 35.0, 0.0, 1.55]],
		},
		"mirror": "", "whoosh": "whoosh_c",
	},
	"overhand": {   # spear step 2: drawn up and back to the shoulder, driven down onto the crosshair
		"kind": "thrust", "from": Vector2(0, 2), "to": Vector2(0, 2), "width": 7.0,
		"reach_from": 0.45, "reach_to": 1.15,
		"wind": [Vector2(150, -50), -10.0, 0.9, 1.0, 25.0, 0.0, 0.7],
		"strike": [Vector2(-12, -50), -25.0, 1.3, 1.0, 38.0, 0.0, 1.45],
		"follow": [Vector2(-15, -52), -25.0, 1.27, 1.0, 38.0, 0.0, 1.45],
		"path": {
			"wind": [[Vector2(130, -10), -16.0, 0.9, 1.0, 28.0, 0.0, 0.8]],
			"strike": [[Vector2(40, -36), -18.0, 1.15, 1.0, 33.0, 0.0, 1.05]],
			"follow": [[Vector2(-22, -56), -25.0, 1.3, 1.0, 38.0, 0.0, 1.55]],
		},
		"mirror": "", "whoosh": "whoosh_c",
	},
	"spear_cut": {  # spear finisher: the head leads a wide slash at full reach, right to left
		"from": Vector2(40, 8), "to": Vector2(-40, -6), "width": 14.0,
		"wind": [Vector2(20, -20), 60.0, 1.04, 1.0, -2.0, 0.0, 1.0],
		"strike": [Vector2(-200, -10), -60.0, 1.0, 1.0, 14.0, -10.0, 1.0],
		"follow": [Vector2(-230, 0), -70.0, 0.97, 1.0, 18.0, -20.0, 1.0],
		"mirror": "", "whoosh": "whoosh_rl",
	},
	"vault_stab": {     # spear slide: a low stab at the legs as the spear is planted to vault
		"kind": "thrust", "from": Vector2(0, -22), "to": Vector2(0, -22), "width": 9.0,
		"reach_from": 0.5, "reach_to": 1.2,
		"wind": [Vector2(170, 90), -28.0, 0.95, 1.0, 30.0, 0.0, 0.7],
		"strike": [Vector2(9, -9), -35.0, 1.25, 1.0, 33.0, 0.0, 1.4],
		"follow": [Vector2(6, -12), -35.0, 1.22, 1.0, 33.0, 0.0, 1.4],
		"path": {
			"strike": [[Vector2(100, 45), -32.0, 1.1, 1.0, 31.0, 0.0, 1.0]],
			"follow": [[Vector2(4, -14), -35.0, 1.25, 1.0, 33.0, 0.0, 1.5]],
		},
		"mirror": "", "whoosh": "whoosh_c",
	},
	"fall_thrust": {    # spear air: a vertical swipe, top to bottom: raised overhead, the head chopped
		# straight down the centre past the crosshair (a level thrust missed what was below you)
		"from": Vector2(0, 48), "to": Vector2(0, -46), "width": 14.0, "reach_mult": 1.2,
		"wind": [Vector2(24, -122), 22.0, 1.2, 1.0],
		"strike": [Vector2(44, 58), -24.0, 1.28, 1.0],
		"follow": [Vector2(46, 84), -26.0, 1.24, 1.0],
		"mirror": "", "whoosh": "whoosh_c",
	},

	# ---- mace (impact: crush and scatter groups; big arcs that carry into each other) ----
	"earthshaker": {    # mace finisher: heaved up overhead from the left, slammed down (+ ring all round)
		"from": Vector2(4, 58), "to": Vector2(-4, -58), "width": 26.0,
		"wind": [Vector2(-96, -142), 30.0, 1.22, 1.0],
		"strike": [Vector2(-130, 64), -36.0, 1.05, 1.0],
		"follow": [Vector2(-134, 100), -46.0, 1.0, 1.0],
		"mirror": "", "whoosh": "whoosh_heavy",
		"track": {"cock": 0.25, "strike": 0.74, "hit": 0.62},
		"track3d": [   # authored in tools/models/swings/swings.py: camera-space grip, haft, edge, elbow
			{"t": 0.00, "grip": Vector3(-0.089, -0.112, -1.300), "axis": Vector3(-0.928, 0.146, -0.343), "edge": Vector3(0.247, 0.929, -0.275), "elbow": Vector3(-0.033, -0.773, -0.633)},
			{"t": 0.04, "grip": Vector3(-0.069, -0.094, -1.306), "axis": Vector3(-0.932, 0.204, -0.300), "edge": Vector3(0.295, 0.908, -0.297), "elbow": Vector3(-0.029, -0.745, -0.629)},
			{"t": 0.08, "grip": Vector3(-0.022, -0.049, -1.318), "axis": Vector3(-0.913, 0.363, -0.189), "edge": Vector3(0.408, 0.840, -0.358), "elbow": Vector3(-0.017, -0.675, -0.617)},
			{"t": 0.12, "grip": Vector3(0.031, 0.008, -1.326), "axis": Vector3(-0.815, 0.578, -0.045), "edge": Vector3(0.533, 0.715, -0.452), "elbow": Vector3(0.005, -0.580, -0.595)},
			{"t": 0.16, "grip": Vector3(0.074, 0.070, -1.324), "axis": Vector3(-0.618, 0.781, 0.085), "edge": Vector3(0.615, 0.548, -0.567), "elbow": Vector3(0.035, -0.480, -0.565)},
			{"t": 0.20, "grip": Vector3(0.100, 0.130, -1.310), "axis": Vector3(-0.370, 0.916, 0.155), "edge": Vector3(0.631, 0.370, -0.682), "elbow": Vector3(0.069, -0.390, -0.531)},
			{"t": 0.24, "grip": Vector3(0.111, 0.180, -1.291), "axis": Vector3(-0.164, 0.970, 0.180), "edge": Vector3(0.596, 0.242, -0.765), "elbow": Vector3(0.098, -0.326, -0.502)},
			{"t": 0.25, "grip": Vector3(0.112, 0.190, -1.287), "axis": Vector3(-0.129, 0.975, 0.182), "edge": Vector3(0.586, 0.223, -0.779), "elbow": Vector3(0.103, -0.316, -0.497)},
			{"t": 0.28, "grip": Vector3(0.118, 0.231, -1.263), "axis": Vector3(-0.118, 0.975, 0.189), "edge": Vector3(0.578, 0.222, -0.785), "elbow": Vector3(0.115, -0.291, -0.485)},
			{"t": 0.32, "grip": Vector3(0.119, 0.269, -1.240), "axis": Vector3(-0.112, 0.976, 0.187), "edge": Vector3(0.565, 0.217, -0.796), "elbow": Vector3(0.127, -0.270, -0.473)},
			{"t": 0.36, "grip": Vector3(0.113, 0.288, -1.228), "axis": Vector3(-0.113, 0.980, 0.162), "edge": Vector3(0.552, 0.198, -0.810), "elbow": Vector3(0.132, -0.259, -0.468)},
			{"t": 0.40, "grip": Vector3(0.102, 0.288, -1.227), "axis": Vector3(-0.123, 0.987, 0.106), "edge": Vector3(0.542, 0.157, -0.825), "elbow": Vector3(0.132, -0.260, -0.468)},
			{"t": 0.44, "grip": Vector3(0.089, 0.269, -1.237), "axis": Vector3(-0.140, 0.990, 0.010), "edge": Vector3(0.538, 0.084, -0.839), "elbow": Vector3(0.127, -0.270, -0.473)},
			{"t": 0.47, "grip": Vector3(0.080, 0.243, -1.251), "axis": Vector3(-0.154, 0.984, -0.094), "edge": Vector3(0.540, 0.005, -0.842), "elbow": Vector3(0.119, -0.283, -0.481)},
			{"t": 0.48, "grip": Vector3(0.078, 0.233, -1.256), "axis": Vector3(-0.173, 0.975, -0.136), "edge": Vector3(0.550, -0.019, -0.835), "elbow": Vector3(0.116, -0.290, -0.484)},
			{"t": 0.52, "grip": Vector3(0.069, 0.161, -1.291), "axis": Vector3(-0.262, 0.887, -0.381), "edge": Vector3(0.626, -0.144, -0.766), "elbow": Vector3(0.094, -0.335, -0.506)},
			{"t": 0.56, "grip": Vector3(0.063, 0.061, -1.333), "axis": Vector3(-0.296, 0.685, -0.666), "edge": Vector3(0.748, -0.267, -0.607), "elbow": Vector3(0.065, -0.400, -0.535)},
			{"t": 0.60, "grip": Vector3(0.062, -0.042, -1.367), "axis": Vector3(-0.228, 0.417, -0.880), "edge": Vector3(0.863, -0.332, -0.381), "elbow": Vector3(0.038, -0.473, -0.562)},
			{"t": 0.64, "grip": Vector3(0.063, -0.127, -1.389), "axis": Vector3(-0.110, 0.186, -0.976), "edge": Vector3(0.926, -0.338, -0.169), "elbow": Vector3(0.018, -0.536, -0.582)},
			{"t": 0.66, "grip": Vector3(0.064, -0.156, -1.396), "axis": Vector3(-0.067, 0.111, -0.992), "edge": Vector3(0.938, -0.333, -0.100), "elbow": Vector3(0.011, -0.558, -0.589)},
			{"t": 0.68, "grip": Vector3(0.064, -0.180, -1.402), "axis": Vector3(-0.037, 0.055, -0.998), "edge": Vector3(0.943, -0.327, -0.053), "elbow": Vector3(0.006, -0.577, -0.594)},
			{"t": 0.72, "grip": Vector3(0.065, -0.226, -1.412), "axis": Vector3(0.008, -0.042, -0.999), "edge": Vector3(0.948, -0.317, 0.021), "elbow": Vector3(-0.003, -0.612, -0.603)},
			{"t": 0.76, "grip": Vector3(0.066, -0.269, -1.422), "axis": Vector3(0.036, -0.120, -0.992), "edge": Vector3(0.948, -0.309, 0.071), "elbow": Vector3(-0.011, -0.646, -0.611)},
			{"t": 0.80, "grip": Vector3(0.068, -0.308, -1.430), "axis": Vector3(0.048, -0.182, -0.982), "edge": Vector3(0.947, -0.305, 0.103), "elbow": Vector3(-0.017, -0.677, -0.617)},
			{"t": 0.84, "grip": Vector3(0.071, -0.342, -1.437), "axis": Vector3(0.048, -0.230, -0.972), "edge": Vector3(0.945, -0.305, 0.118), "elbow": Vector3(-0.022, -0.704, -0.622)},
			{"t": 0.88, "grip": Vector3(0.073, -0.370, -1.443), "axis": Vector3(0.039, -0.265, -0.963), "edge": Vector3(0.943, -0.308, 0.123), "elbow": Vector3(-0.026, -0.726, -0.626)},
			{"t": 0.92, "grip": Vector3(0.075, -0.392, -1.447), "axis": Vector3(0.028, -0.289, -0.957), "edge": Vector3(0.942, -0.312, 0.122), "elbow": Vector3(-0.029, -0.743, -0.629)},
			{"t": 0.96, "grip": Vector3(0.076, -0.406, -1.450), "axis": Vector3(0.017, -0.303, -0.953), "edge": Vector3(0.942, -0.316, 0.117), "elbow": Vector3(-0.031, -0.754, -0.631)},
			{"t": 1.00, "grip": Vector3(0.077, -0.410, -1.451), "axis": Vector3(0.013, -0.307, -0.952), "edge": Vector3(0.941, -0.317, 0.115), "elbow": Vector3(-0.031, -0.758, -0.631)},
		],
	},
	"battering": {  # mace dash: thrust out head first, spikes leading
		"kind": "thrust", "from": Vector2(0, -6), "to": Vector2(0, -6), "width": 20.0,
		"reach_from": 0.3, "reach_to": 0.9,
		"wind": [Vector2(60, 50), -20.0, 0.9, 1.0],
		"strike": [Vector2(-40, -30), -25.0, 1.3, 1.0],
		"follow": [Vector2(-36, -24), -25.0, 1.26, 1.0],
		"mirror": "", "whoosh": "whoosh_heavy",
	},
	"meteor_drop": {    # mace air: lifted straight overhead, plunged straight down
		"from": Vector2(0, 60), "to": Vector2(0, -60), "width": 24.0,
		"wind": [Vector2(-110, -150), 10.0, 1.25, 1.0],
		"strike": [Vector2(-120, 80), -40.0, 1.05, 1.0],
		"follow": [Vector2(-122, 110), -48.0, 1.0, 1.0],
		"mirror": "", "whoosh": "whoosh_heavy",
	},
	"spin": {   # all the way round you
		"kind": "spin", "from": Vector2(100, 0), "to": Vector2(-260, -4), "width": 26.0,
		"wind": [Vector2(40, -20), 64.0, 1.06, 1.0],
		"keys": [[0.0, [Vector2(40, -20), 64.0, 1.06, 1.0]], [0.4, [Vector2(-320, 0), -100.0, 1.0, 1.0]],
			[0.4, [Vector2(220, 0), 100.0, 1.0, 1.0]], [1.0, [Vector2(-150, -10), -80.0, 1.0, 1.0]]],
		"strike": [Vector2(-150, -10), -80.0, 1.0, 1.0],
		"follow": [Vector2(-180, 10), -92.0, 0.97, 1.0],
		"mirror": "", "whoosh": "whoosh_heavy",
	},
	"cyclone": {    # two full turns (sickle air attack); everything around is hit once per turn
		"kind": "spin", "from": Vector2(100, 0), "to": Vector2(-620, 0), "width": 28.0, "rehit": 360.0,
		"wind": [Vector2(40, -20), 64.0, 1.06, 1.0],
		"keys": [[0.0, [Vector2(40, -20), 64.0, 1.06, 1.0]], [0.2, [Vector2(-320, 0), -100.0, 1.0, 1.0]],
			[0.2, [Vector2(220, 0), 100.0, 1.0, 1.0]], [0.6, [Vector2(-320, 0), -100.0, 1.0, 1.0]],
			[0.6, [Vector2(220, 0), 100.0, 1.0, 1.0]], [1.0, [Vector2(-150, -10), -80.0, 1.0, 1.0]]],
		"strike": [Vector2(-150, -10), -80.0, 1.0, 1.0],
		"follow": [Vector2(-180, 10), -92.0, 0.97, 1.0],
		"mirror": "", "whoosh": "whoosh_rl",
	},
}

const MOVESETS := {
	"hatchet": {
		"tempo": 0.4, "beat": 1.0,   # balanced
		"sweet": [0.45, 0.85],   # hit grade: sweet range, x reach (MeleeCombo._grade)
		"air_hang": true,
		"charge": true,              # hold attack to charge any step (MeleeCombo.CHARGE_*)
		"flip_specials": true,
		"chain": [
			{"shape": "cleave", "wind": 0.15, "active": 0.085, "follow": 0.08, "hold": 0.2, "ret": 0.17,
				"dmg": 1.0, "knock": 0.45, "stop": 0.065, "blood": 1.0, "lunge": 1.2},
			{"shape": "riser", "wind": 0.1, "active": 0.085, "follow": 0.08, "hold": 0.2, "ret": 0.17,
				"dmg": 1.1, "knock": 0.45, "stop": 0.07, "blood": 1.0, "lunge": 1.0, "pitch": 1.08},
			{"shape": "splitter", "wind": 0.24, "active": 0.07, "follow": 0.1, "hold": 0.0, "ret": 0.24,
				"dmg": 1.5, "knock": 1.4, "stop": 0.12, "blood": 1.6, "lunge": 2.2, "heavy": true, "pitch": 0.95},
		],
		"dash": {"shape": "running_cut", "wind": 0.08, "active": 0.1, "follow": 0.1, "hold": 0.18, "ret": 0.2,
			"dmg": 1.2, "knock": 0.9, "stop": 0.08, "blood": 1.2, "heavy": true, "pitch": 1.05},
		"slide": {"shape": "hock", "wind": 0.07, "active": 0.09, "follow": 0.08, "hold": 0.18, "ret": 0.18,
			"dmg": 0.95, "knock": 0.3, "stop": 0.07, "blood": 1.0, "stagger": 0.5, "pitch": 0.92},
		"air": {"shape": "felling", "wind": 0.14, "active": 0.08, "follow": 0.1, "hold": 0.18, "ret": 0.22,
			"dmg": 1.35, "knock": 1.0, "stop": 0.1, "blood": 1.4, "heavy": true, "hang": true, "pitch": 0.85},
	},

	"maul": {   # shown as "Mace"
		"tempo": 0.5, "beat": 1.3,   # heavy, slow beat, but a snappier swing than the light weapons
		"sweet": [0.3, 0.75],   # hit grade: sweet range, x reach (MeleeCombo._grade)
		# Impact: crush and scatter groups. Smash (high right -> low centre) -> Haymaker (drawn back
		# right, flat across to far left) -> Earthshaker (heaved up and over from the left, slammed
		# down with a shockwave ring all round you; replaces the 360 spin).
		"air_hang": false,
		"chain": [
			{"shape": "slam", "wind": 0.38, "active": 0.1, "follow": 0.14, "hold": 0.25, "ret": 0.3,
				"dmg": 1.0, "knock": 0.3, "stop": 0.13, "blood": 1.4, "lunge": 1.5, "heavy": true,
				"shockwave": [2.4, 0.55], "sfx": "whoosh_heavy", "pitch": 0.9},
			{"shape": "wide", "wind": 0.26, "active": 0.14, "follow": 0.14, "hold": 0.25, "ret": 0.3,
				"dmg": 1.15, "knock": 0.9, "stop": 0.11, "blood": 1.3, "lunge": 1.2, "heavy": true, "pierce": true,
				"sfx": "whoosh_heavy", "pitch": 1.0},
			{"shape": "earthshaker", "wind": 0.26, "active": 0.12, "follow": 0.16, "hold": 0.0, "ret": 0.32,
				"dmg": 1.3, "knock": 2.0, "stop": 0.14, "blood": 1.5, "heavy": true, "pierce": true,
				"shockwave": [2.6, 1.0, true], "sfx": "whoosh_heavy", "pitch": 0.75},
		],
		"dash": {"shape": "battering", "wind": 0.06, "active": 0.1, "follow": 0.1, "hold": 0.2, "ret": 0.25,
			"dmg": 0.8, "knock": 2.6, "stop": 0.1, "blood": 0.8, "stagger": 0.8, "heavy": true,
			"sfx": "whoosh_thrust", "pitch": 0.7},
		"slide": {"shape": "rise", "wind": 0.12, "active": 0.1, "follow": 0.12, "hold": 0.2, "ret": 0.28,
			"dmg": 1.1, "knock": 0.6, "stop": 0.11, "blood": 1.2, "stagger": 0.6, "heavy": true, "launch": 5.5,
			"sfx": "whoosh_heavy", "pitch": 1.1},
		"air": {"shape": "meteor_drop", "wind": 0.2, "active": 0.1, "follow": 0.14, "hold": 0.2, "ret": 0.3,
			"dmg": 1.2, "knock": 1.2, "stop": 0.13, "blood": 1.4, "heavy": true, "shockwave": [3.0, 0.7],
			"sfx": "whoosh_heavy", "pitch": 0.7},
	},
	"sickle": {
		"tempo": 0.42, "beat": 0.85,   # the quickest beat
		"sweet": [0.6, 0.95],   # hit grade: sweet range, x reach (MeleeCombo._grade)
		# Reaping. Flow: forehand (ends low left) -> backhand (ends high right) -> hook (reaches
		# right, pulls in to centre) -> crescent (cocks right, flat sweep across, ring all round).
		# Specials flip to start on the side the blade is on, so they flow from any step. The
		# finisher is the wide one (arc + ring, all round); the air attack is vertical and single.
		"air_hang": true, "flip_specials": true,
		"chain": [
			{"shape": "fore", "wind": 0.07, "active": 0.07, "follow": 0.05, "hold": 0.16, "ret": 0.14,
				"dmg": 0.9, "knock": 0.3, "stop": 0.045, "blood": 0.8, "lunge": 0.8,
				"sfx": "whoosh_light", "pitch": 1.1},
			{"shape": "back", "wind": 0.06, "active": 0.07, "follow": 0.05, "hold": 0.16, "ret": 0.14,
				"dmg": 0.9, "knock": 0.3, "stop": 0.045, "blood": 0.8, "lunge": 0.8,
				"sfx": "whoosh_light", "pitch": 0.95},
			{"shape": "reap", "wind": 0.08, "active": 0.08, "follow": 0.06, "hold": 0.16, "ret": 0.14,
				"dmg": 1.0, "knock": -0.5, "stop": 0.06, "blood": 0.9, "lunge": 0.4,
				"sfx": "whoosh_thrust", "pitch": 1.25},
			{"shape": "crescent", "wind": 0.12, "active": 0.2, "follow": 0.1, "hold": 0.0, "ret": 0.2,
				"dmg": 1.25, "knock": 0.6, "stop": 0.07, "blood": 1.2, "pierce": true, "ring": 1,
				"sfx": "whoosh_heavy", "pitch": 1.2},
		],
		"dash": {"shape": "passing", "wind": 0.06, "active": 0.1, "follow": 0.08, "hold": 0.15, "ret": 0.16,
			"dmg": 1.1, "knock": 0.3, "stop": 0.06, "blood": 1.0, "lunge": 3.0, "slow": 0.4, "pierce": true,
			"sfx": "whoosh_light", "pitch": 0.8},
		"slide": {"shape": "hamstring", "wind": 0.05, "active": 0.08, "follow": 0.06, "hold": 0.15, "ret": 0.15,
			"dmg": 0.85, "knock": -0.5, "stop": 0.05, "blood": 0.9, "slow": 0.5, "stagger": 0.25,
			"sfx": "whoosh_thrust", "pitch": 0.9},
		"air": {"shape": "fall_reap", "wind": 0.09, "active": 0.09, "follow": 0.08, "hold": 0.12, "ret": 0.18,
			"dmg": 1.1, "knock": -0.5, "stop": 0.07, "blood": 1.0, "hang": true,
			"sfx": "whoosh_heavy", "pitch": 1.1},
	},
	"spear": {
		"tempo": 0.4, "beat": 1.05,   # steady thrusts
		"sweet": [0.7, 1.0],   # hit grade: sweet range, x reach (MeleeCombo._grade)
		# Reach: keep them at the tip. Thrusts all go to the centre, so variety comes from the
		# grip: jab (underhand, from the hip) -> overhand (from the shoulder, down from above)
		# -> cut (the head leads a wide slash at full reach, pushing them back out to the tip).
		"air_hang": true,
		"chain": [
			{"shape": "jab", "wind": 0.12, "active": 0.08, "follow": 0.08, "hold": 0.2, "ret": 0.18,
				"dmg": 1.0, "knock": 0.6, "stop": 0.06, "blood": 1.0, "lunge": 0.8, "pierce": true,
				"sfx": "whoosh_thrust", "pitch": 1.15},
			{"shape": "overhand", "wind": 0.09, "active": 0.08, "follow": 0.08, "hold": 0.2, "ret": 0.18,
				"dmg": 1.05, "knock": 0.6, "stop": 0.06, "blood": 1.0, "lunge": 0.8, "pierce": true,
				"sfx": "whoosh_thrust", "pitch": 0.95},
			{"shape": "spear_cut", "wind": 0.16, "active": 0.13, "follow": 0.12, "hold": 0.0, "ret": 0.25,
				"dmg": 0.75, "knock": 2.2, "stop": 0.08, "blood": 0.7, "pierce": true,
				"sfx": "whoosh_light", "pitch": 0.8},
		],
		"dash": {"shape": "lunge", "wind": 0.05, "active": 0.1, "follow": 0.1, "hold": 0.2, "ret": 0.22,
			"dmg": 1.4, "knock": 1.0, "stop": 0.09, "blood": 1.4, "pierce": true,
			"sfx": "whoosh_thrust", "pitch": 0.85},
		"slide": {"shape": "vault_stab", "wind": 0.06, "active": 0.08, "follow": 0.1, "hold": 0.15, "ret": 0.2,
			"dmg": 0.7, "knock": 0.3, "stop": 0.05, "blood": 0.7, "stagger": 0.4, "vault": [1.45, 2.5], "pierce": true,
			"sfx": "whoosh_thrust", "pitch": 1.05},
		"air": {"shape": "fall_thrust", "wind": 0.08, "active": 0.08, "follow": 0.08, "hold": 0.18, "ret": 0.18,
			"dmg": 1.1, "knock": 0.6, "stop": 0.06, "blood": 1.0, "hang": true, "pierce": true,
			"sfx": "whoosh_thrust", "pitch": 0.8},
		"down": {"shape": "stab_down", "wind": 0.05, "active": 0.1, "follow": 0.08, "hold": 0.15, "ret": 0.18,
			"dmg": 1.15, "knock": 0.3, "stop": 0.06, "blood": 1.1, "pogo": true, "pierce": true},
	},
	"pick": {
		"tempo": 0.4, "beat": 1.15,   # deliberate
		"sweet": [0.5, 0.85],   # hit grade: sweet range, x reach (MeleeCombo._grade)
		# Precision. Works up and down like mining: peck (high right -> low centre), cross (high
		# left -> low centre), pry (low centre -> up and back to high right, where peck starts).
		"air_hang": true,
		"chain": [
			{"shape": "peck", "wind": 0.14, "active": 0.07, "follow": 0.09, "hold": 0.2, "ret": 0.18,
				"dmg": 1.0, "knock": 0.5, "stop": 0.07, "blood": 1.0, "lunge": 1.0, "weakspot": true, "shield_break": true,
				"sfx": "whoosh_heavy", "pitch": 1.15},
			{"shape": "cross", "wind": 0.1, "active": 0.07, "follow": 0.09, "hold": 0.2, "ret": 0.18,
				"dmg": 1.05, "knock": 0.5, "stop": 0.07, "blood": 1.0, "lunge": 1.0, "weakspot": true, "shield_break": true,
				"sfx": "whoosh_heavy", "pitch": 1.0},
			{"shape": "pry", "wind": 0.14, "active": 0.09, "follow": 0.1, "hold": 0.0, "ret": 0.24,
				"dmg": 1.15, "knock": -1.2, "stop": 0.09, "blood": 1.2, "stagger": 0.5,
				"sfx": "whoosh_heavy", "pitch": 0.85},
		],
		"dash": {"shape": "puncture", "wind": 0.06, "active": 0.08, "follow": 0.1, "hold": 0.2, "ret": 0.2,
			"dmg": 1.2, "knock": 0.6, "stop": 0.08, "blood": 1.1, "expose": true,
			"weakspot": true, "shield_break": true, "sfx": "whoosh_thrust", "pitch": 0.9},
		"slide": {"shape": "ankle", "wind": 0.06, "active": 0.08, "follow": 0.08, "hold": 0.15, "ret": 0.18,
			"dmg": 0.8, "knock": -0.8, "stop": 0.06, "blood": 0.8, "stagger": 0.9,
			"sfx": "whoosh_thrust", "pitch": 1.2},
		"air": {"shape": "crown", "wind": 0.1, "active": 0.07, "follow": 0.09, "hold": 0.18, "ret": 0.18,
			"dmg": 1.1, "knock": 0.5, "stop": 0.07, "blood": 1.0, "hang": true, "weakspot": true,
			"sfx": "whoosh_heavy", "pitch": 0.75},
		"down": {"shape": "piton", "wind": 0.05, "active": 0.09, "follow": 0.08, "hold": 0.15, "ret": 0.18,
			"dmg": 1.1, "knock": 0.3, "stop": 0.07, "blood": 1.0, "pogo": true, "weakspot": true, "shield_break": true,
			"sfx": "whoosh_thrust", "pitch": 1.0},
	},
}
