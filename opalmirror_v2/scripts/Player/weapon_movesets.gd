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
		"track": {"cock": 0.24, "strike": 0.74, "hit": 0.66},
		"track3d": [   # authored in tools/models/swings/swings.py: camera-space grip, haft, edge, elbow
			{"t": 0.00, "grip": Vector3(0.416, -0.323, -1.350), "axis": Vector3(-0.208, 0.928, -0.309), "edge": Vector3(-0.940, -0.102, 0.325), "elbow": Vector3(1.098, -0.800, -0.945)},
			{"t": 0.04, "grip": Vector3(0.411, -0.302, -1.342), "axis": Vector3(-0.173, 0.948, -0.266), "edge": Vector3(-0.950, -0.090, 0.299), "elbow": Vector3(1.087, -0.796, -0.947)},
			{"t": 0.08, "grip": Vector3(0.398, -0.249, -1.324), "axis": Vector3(-0.087, 0.985, -0.151), "edge": Vector3(-0.971, -0.049, 0.235), "elbow": Vector3(1.058, -0.785, -0.952)},
			{"t": 0.12, "grip": Vector3(0.384, -0.179, -1.299), "axis": Vector3(0.024, 1.000, 0.015), "edge": Vector3(-0.987, 0.021, 0.158), "elbow": Vector3(1.017, -0.769, -0.957)},
			{"t": 0.16, "grip": Vector3(0.373, -0.107, -1.274), "axis": Vector3(0.126, 0.973, 0.193), "edge": Vector3(-0.990, 0.111, 0.088), "elbow": Vector3(0.972, -0.749, -0.961)},
			{"t": 0.20, "grip": Vector3(0.365, -0.044, -1.255), "axis": Vector3(0.193, 0.921, 0.339), "edge": Vector3(-0.981, 0.193, 0.034), "elbow": Vector3(0.929, -0.728, -0.961)},
			{"t": 0.24, "grip": Vector3(0.355, -0.001, -1.250), "axis": Vector3(0.216, 0.884, 0.414), "edge": Vector3(-0.971, 0.239, -0.005), "elbow": Vector3(0.895, -0.706, -0.960)},
			{"t": 0.28, "grip": Vector3(0.344, 0.029, -1.261), "axis": Vector3(0.210, 0.882, 0.423), "edge": Vector3(-0.968, 0.249, -0.038), "elbow": Vector3(0.867, -0.682, -0.955)},
			{"t": 0.32, "grip": Vector3(0.331, 0.056, -1.283), "axis": Vector3(0.191, 0.900, 0.391), "edge": Vector3(-0.969, 0.237, -0.072), "elbow": Vector3(0.839, -0.652, -0.948)},
			{"t": 0.36, "grip": Vector3(0.317, 0.077, -1.309), "axis": Vector3(0.162, 0.931, 0.328), "edge": Vector3(-0.973, 0.206, -0.105), "elbow": Vector3(0.813, -0.621, -0.939)},
			{"t": 0.40, "grip": Vector3(0.303, 0.089, -1.336), "axis": Vector3(0.123, 0.963, 0.242), "edge": Vector3(-0.978, 0.159, -0.136), "elbow": Vector3(0.793, -0.593, -0.929)},
			{"t": 0.44, "grip": Vector3(0.290, 0.091, -1.358), "axis": Vector3(0.072, 0.987, 0.143), "edge": Vector3(-0.982, 0.096, -0.164), "elbow": Vector3(0.779, -0.570, -0.920)},
			{"t": 0.48, "grip": Vector3(0.275, 0.080, -1.374), "axis": Vector3(0.011, 0.999, 0.041), "edge": Vector3(-0.981, 0.019, -0.191), "elbow": Vector3(0.776, -0.555, -0.914)},
			{"t": 0.52, "grip": Vector3(0.252, 0.038, -1.384), "axis": Vector3(-0.090, 0.991, -0.097), "edge": Vector3(-0.970, -0.110, -0.219), "elbow": Vector3(0.793, -0.554, -0.914)},
			{"t": 0.56, "grip": Vector3(0.225, -0.048, -1.397), "axis": Vector3(-0.226, 0.931, -0.288), "edge": Vector3(-0.928, -0.295, -0.227), "elbow": Vector3(0.829, -0.566, -0.918)},
			{"t": 0.60, "grip": Vector3(0.206, -0.164, -1.412), "axis": Vector3(-0.339, 0.804, -0.488), "edge": Vector3(-0.856, -0.480, -0.195), "elbow": Vector3(0.872, -0.584, -0.923)},
			{"t": 0.64, "grip": Vector3(0.199, -0.275, -1.424), "axis": Vector3(-0.399, 0.656, -0.640), "edge": Vector3(-0.785, -0.605, -0.130), "elbow": Vector3(0.906, -0.604, -0.928)},
			{"t": 0.66, "grip": Vector3(0.196, -0.314, -1.428), "axis": Vector3(-0.410, 0.603, -0.685), "edge": Vector3(-0.767, -0.634, -0.100), "elbow": Vector3(0.915, -0.614, -0.930)},
			{"t": 0.68, "grip": Vector3(0.193, -0.343, -1.431), "axis": Vector3(-0.412, 0.582, -0.701), "edge": Vector3(-0.766, -0.638, -0.080), "elbow": Vector3(0.920, -0.623, -0.933)},
			{"t": 0.72, "grip": Vector3(0.186, -0.399, -1.435), "axis": Vector3(-0.413, 0.539, -0.734), "edge": Vector3(-0.772, -0.635, -0.033), "elbow": Vector3(0.927, -0.647, -0.940)},
			{"t": 0.76, "grip": Vector3(0.177, -0.443, -1.434), "axis": Vector3(-0.409, 0.501, -0.763), "edge": Vector3(-0.790, -0.613, 0.021), "elbow": Vector3(0.930, -0.673, -0.947)},
			{"t": 0.80, "grip": Vector3(0.167, -0.482, -1.431), "axis": Vector3(-0.405, 0.462, -0.789), "edge": Vector3(-0.810, -0.582, 0.074), "elbow": Vector3(0.930, -0.701, -0.955)},
			{"t": 0.84, "grip": Vector3(0.156, -0.519, -1.428), "axis": Vector3(-0.403, 0.422, -0.812), "edge": Vector3(-0.826, -0.550, 0.124), "elbow": Vector3(0.929, -0.728, -0.962)},
			{"t": 0.88, "grip": Vector3(0.145, -0.552, -1.425), "axis": Vector3(-0.403, 0.385, -0.830), "edge": Vector3(-0.838, -0.521, 0.165), "elbow": Vector3(0.926, -0.753, -0.968)},
			{"t": 0.92, "grip": Vector3(0.136, -0.579, -1.423), "axis": Vector3(-0.405, 0.354, -0.843), "edge": Vector3(-0.846, -0.495, 0.198), "elbow": Vector3(0.922, -0.774, -0.972)},
			{"t": 0.96, "grip": Vector3(0.129, -0.597, -1.421), "axis": Vector3(-0.406, 0.333, -0.851), "edge": Vector3(-0.851, -0.478, 0.219), "elbow": Vector3(0.920, -0.787, -0.975)},
			{"t": 1.00, "grip": Vector3(0.127, -0.603, -1.421), "axis": Vector3(-0.407, 0.325, -0.854), "edge": Vector3(-0.852, -0.472, 0.226), "elbow": Vector3(0.918, -0.792, -0.976)},
		],
	},
	"wide": {   # a very wide forehand (maul haymaker, sickle crescent, spear shaft sweep)
		"from": Vector2(85, 12), "to": Vector2(-85, -8), "width": 18.0,
		"wind": [Vector2(40, -24), 70.0, 1.06, 1.0, 8.0, -20.0, 1.0],
		"strike": [Vector2(-180, -10), -72.0, 1.0, 1.0, 18.0, 0.0, 1.0],
		"follow": [Vector2(-205, 14), -74.0, 0.97, 1.0, 18.0, -10.0, 1.0],
		"mirror": "", "whoosh": "whoosh_rl",
		"track": {"cock": 0.24, "strike": 0.70, "hit": 0.58},
		"track3d": [   # authored in tools/models/swings/swings.py: camera-space grip, haft, edge, elbow
			{"t": 0.00, "grip": Vector3(0.127, -0.603, -1.421), "axis": Vector3(-0.407, 0.325, -0.854), "edge": Vector3(-0.852, -0.472, 0.226), "elbow": Vector3(0.918, -0.792, -0.976)},
			{"t": 0.04, "grip": Vector3(0.105, -0.562, -1.390), "axis": Vector3(-0.395, 0.429, -0.812), "edge": Vector3(-0.883, -0.422, 0.207), "elbow": Vector3(0.901, -0.808, -0.980)},
			{"t": 0.08, "grip": Vector3(0.077, -0.455, -1.317), "axis": Vector3(-0.298, 0.667, -0.683), "edge": Vector3(-0.952, -0.259, 0.162), "elbow": Vector3(0.855, -0.849, -0.989)},
			{"t": 0.12, "grip": Vector3(0.103, -0.316, -1.232), "axis": Vector3(-0.029, 0.878, -0.478), "edge": Vector3(-0.993, 0.028, 0.113), "elbow": Vector3(0.791, -0.904, -0.996)},
			{"t": 0.16, "grip": Vector3(0.201, -0.199, -1.173), "axis": Vector3(0.349, 0.903, -0.250), "edge": Vector3(-0.925, 0.375, 0.066), "elbow": Vector3(0.720, -0.961, -0.997)},
			{"t": 0.20, "grip": Vector3(0.332, -0.141, -1.154), "axis": Vector3(0.657, 0.751, -0.055), "edge": Vector3(-0.752, 0.659, 0.014), "elbow": Vector3(0.652, -1.010, -0.991)},
			{"t": 0.24, "grip": Vector3(0.428, -0.132, -1.167), "axis": Vector3(0.808, 0.587, 0.055), "edge": Vector3(-0.586, 0.810, -0.042), "elbow": Vector3(0.599, -1.040, -0.982)},
			{"t": 0.28, "grip": Vector3(0.459, -0.135, -1.197), "axis": Vector3(0.861, 0.505, 0.057), "edge": Vector3(-0.497, 0.861, -0.106), "elbow": Vector3(0.560, -1.045, -0.975)},
			{"t": 0.32, "grip": Vector3(0.444, -0.134, -1.238), "axis": Vector3(0.880, 0.475, -0.022), "edge": Vector3(-0.471, 0.864, -0.178), "elbow": Vector3(0.525, -1.034, -0.967)},
			{"t": 0.36, "grip": Vector3(0.397, -0.132, -1.280), "axis": Vector3(0.868, 0.472, -0.157), "edge": Vector3(-0.497, 0.834, -0.242), "elbow": Vector3(0.495, -1.014, -0.960)},
			{"t": 0.40, "grip": Vector3(0.335, -0.132, -1.317), "axis": Vector3(0.823, 0.473, -0.315), "edge": Vector3(-0.556, 0.782, -0.282), "elbow": Vector3(0.470, -0.991, -0.954)},
			{"t": 0.44, "grip": Vector3(0.274, -0.138, -1.344), "axis": Vector3(0.753, 0.468, -0.463), "edge": Vector3(-0.627, 0.723, -0.289), "elbow": Vector3(0.452, -0.974, -0.948)},
			{"t": 0.45, "grip": Vector3(0.260, -0.141, -1.350), "axis": Vector3(0.733, 0.466, -0.495), "edge": Vector3(-0.645, 0.709, -0.286), "elbow": Vector3(0.448, -0.971, -0.947)},
			{"t": 0.48, "grip": Vector3(0.216, -0.157, -1.363), "axis": Vector3(0.646, 0.466, -0.605), "edge": Vector3(-0.711, 0.656, -0.254), "elbow": Vector3(0.443, -0.969, -0.945)},
			{"t": 0.52, "grip": Vector3(0.148, -0.194, -1.377), "axis": Vector3(0.457, 0.458, -0.762), "edge": Vector3(-0.817, 0.556, -0.156), "elbow": Vector3(0.450, -0.973, -0.947)},
			{"t": 0.56, "grip": Vector3(0.083, -0.238, -1.386), "axis": Vector3(0.233, 0.428, -0.873), "edge": Vector3(-0.896, 0.444, -0.021), "elbow": Vector3(0.461, -0.976, -0.951)},
			{"t": 0.60, "grip": Vector3(0.030, -0.268, -1.391), "axis": Vector3(0.048, 0.399, -0.916), "edge": Vector3(-0.931, 0.349, 0.103), "elbow": Vector3(0.466, -0.967, -0.952)},
			{"t": 0.62, "grip": Vector3(0.010, -0.269, -1.390), "axis": Vector3(-0.009, 0.401, -0.916), "edge": Vector3(-0.938, 0.314, 0.146), "elbow": Vector3(0.463, -0.954, -0.951)},
			{"t": 0.64, "grip": Vector3(-0.009, -0.261, -1.388), "axis": Vector3(-0.049, 0.417, -0.907), "edge": Vector3(-0.942, 0.282, 0.180), "elbow": Vector3(0.458, -0.936, -0.948)},
			{"t": 0.68, "grip": Vector3(-0.045, -0.235, -1.381), "axis": Vector3(-0.106, 0.476, -0.873), "edge": Vector3(-0.947, 0.218, 0.235), "elbow": Vector3(0.442, -0.891, -0.940)},
			{"t": 0.72, "grip": Vector3(-0.080, -0.198, -1.369), "axis": Vector3(-0.163, 0.547, -0.821), "edge": Vector3(-0.948, 0.144, 0.284), "elbow": Vector3(0.424, -0.837, -0.928)},
			{"t": 0.76, "grip": Vector3(-0.110, -0.154, -1.353), "axis": Vector3(-0.223, 0.616, -0.756), "edge": Vector3(-0.943, 0.060, 0.327), "elbow": Vector3(0.405, -0.779, -0.911)},
			{"t": 0.80, "grip": Vector3(-0.135, -0.105, -1.334), "axis": Vector3(-0.284, 0.675, -0.681), "edge": Vector3(-0.933, -0.030, 0.359), "elbow": Vector3(0.386, -0.719, -0.891)},
			{"t": 0.84, "grip": Vector3(-0.152, -0.057, -1.314), "axis": Vector3(-0.342, 0.720, -0.604), "edge": Vector3(-0.918, -0.118, 0.380), "elbow": Vector3(0.370, -0.663, -0.869)},
			{"t": 0.88, "grip": Vector3(-0.164, -0.012, -1.293), "axis": Vector3(-0.395, 0.749, -0.532), "edge": Vector3(-0.899, -0.197, 0.390), "elbow": Vector3(0.357, -0.614, -0.846)},
			{"t": 0.92, "grip": Vector3(-0.171, 0.024, -1.276), "axis": Vector3(-0.437, 0.765, -0.473), "edge": Vector3(-0.882, -0.261, 0.393), "elbow": Vector3(0.348, -0.574, -0.827)},
			{"t": 0.96, "grip": Vector3(-0.174, 0.049, -1.263), "axis": Vector3(-0.466, 0.771, -0.434), "edge": Vector3(-0.868, -0.304, 0.392), "elbow": Vector3(0.342, -0.548, -0.813)},
			{"t": 1.00, "grip": Vector3(-0.174, 0.058, -1.258), "axis": Vector3(-0.476, 0.773, -0.419), "edge": Vector3(-0.863, -0.319, 0.391), "elbow": Vector3(0.340, -0.539, -0.808)},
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
			{"t": 0.00, "grip": Vector3(0.279, -0.140, -1.175), "axis": Vector3(-0.041, 0.996, 0.077), "edge": Vector3(-0.938, -0.065, 0.339), "elbow": Vector3(0.947, -0.747, -0.964)},
			{"t": 0.04, "grip": Vector3(0.281, -0.131, -1.180), "axis": Vector3(-0.070, 0.990, 0.124), "edge": Vector3(-0.921, -0.112, 0.373), "elbow": Vector3(0.940, -0.741, -0.963)},
			{"t": 0.08, "grip": Vector3(0.286, -0.107, -1.194), "axis": Vector3(-0.136, 0.961, 0.239), "edge": Vector3(-0.868, -0.232, 0.439), "elbow": Vector3(0.924, -0.724, -0.961)},
			{"t": 0.12, "grip": Vector3(0.295, -0.077, -1.214), "axis": Vector3(-0.210, 0.902, 0.378), "edge": Vector3(-0.780, -0.387, 0.491), "elbow": Vector3(0.902, -0.701, -0.958)},
			{"t": 0.16, "grip": Vector3(0.304, -0.048, -1.233), "axis": Vector3(-0.269, 0.824, 0.498), "edge": Vector3(-0.681, -0.528, 0.507), "elbow": Vector3(0.879, -0.676, -0.953)},
			{"t": 0.20, "grip": Vector3(0.310, -0.022, -1.249), "axis": Vector3(-0.308, 0.767, 0.564), "edge": Vector3(-0.616, -0.612, 0.497), "elbow": Vector3(0.862, -0.654, -0.947)},
			{"t": 0.22, "grip": Vector3(0.311, -0.012, -1.253), "axis": Vector3(-0.320, 0.758, 0.568), "edge": Vector3(-0.613, -0.623, 0.486), "elbow": Vector3(0.856, -0.645, -0.945)},
			{"t": 0.24, "grip": Vector3(0.309, -0.004, -1.256), "axis": Vector3(-0.327, 0.765, 0.555), "edge": Vector3(-0.632, -0.613, 0.473), "elbow": Vector3(0.852, -0.637, -0.943)},
			{"t": 0.28, "grip": Vector3(0.305, 0.016, -1.261), "axis": Vector3(-0.321, 0.807, 0.496), "edge": Vector3(-0.712, -0.551, 0.435), "elbow": Vector3(0.844, -0.623, -0.938)},
			{"t": 0.32, "grip": Vector3(0.300, 0.036, -1.265), "axis": Vector3(-0.285, 0.869, 0.405), "edge": Vector3(-0.818, -0.441, 0.370), "elbow": Vector3(0.838, -0.609, -0.934)},
			{"t": 0.36, "grip": Vector3(0.293, 0.055, -1.268), "axis": Vector3(-0.219, 0.928, 0.300), "edge": Vector3(-0.914, -0.303, 0.270), "elbow": Vector3(0.835, -0.596, -0.930)},
			{"t": 0.40, "grip": Vector3(0.286, 0.070, -1.270), "axis": Vector3(-0.136, 0.971, 0.198), "edge": Vector3(-0.976, -0.165, 0.144), "elbow": Vector3(0.834, -0.583, -0.925)},
			{"t": 0.44, "grip": Vector3(0.277, 0.081, -1.269), "axis": Vector3(-0.058, 0.992, 0.109), "edge": Vector3(-0.998, -0.060, 0.013), "elbow": Vector3(0.837, -0.570, -0.920)},
			{"t": 0.48, "grip": Vector3(0.265, 0.083, -1.267), "axis": Vector3(-0.014, 0.999, 0.035), "edge": Vector3(-0.995, -0.011, -0.097), "elbow": Vector3(0.844, -0.556, -0.914)},
			{"t": 0.52, "grip": Vector3(0.242, 0.067, -1.255), "axis": Vector3(-0.051, 0.997, -0.049), "edge": Vector3(-0.983, -0.059, -0.175), "elbow": Vector3(0.862, -0.537, -0.905)},
			{"t": 0.56, "grip": Vector3(0.211, 0.023, -1.241), "axis": Vector3(-0.156, 0.974, -0.163), "edge": Vector3(-0.956, -0.191, -0.223), "elbow": Vector3(0.892, -0.512, -0.893)},
			{"t": 0.60, "grip": Vector3(0.188, -0.043, -1.236), "axis": Vector3(-0.271, 0.918, -0.289), "edge": Vector3(-0.907, -0.344, -0.242), "elbow": Vector3(0.923, -0.493, -0.881)},
			{"t": 0.64, "grip": Vector3(0.178, -0.107, -1.242), "axis": Vector3(-0.347, 0.853, -0.390), "edge": Vector3(-0.858, -0.457, -0.235), "elbow": Vector3(0.945, -0.486, -0.875)},
			{"t": 0.65, "grip": Vector3(0.177, -0.120, -1.246), "axis": Vector3(-0.356, 0.841, -0.406), "edge": Vector3(-0.851, -0.472, -0.231), "elbow": Vector3(0.948, -0.488, -0.875)},
			{"t": 0.68, "grip": Vector3(0.174, -0.155, -1.257), "axis": Vector3(-0.375, 0.812, -0.447), "edge": Vector3(-0.836, -0.505, -0.215), "elbow": Vector3(0.953, -0.497, -0.879)},
			{"t": 0.72, "grip": Vector3(0.172, -0.205, -1.276), "axis": Vector3(-0.399, 0.774, -0.493), "edge": Vector3(-0.822, -0.540, -0.183), "elbow": Vector3(0.958, -0.516, -0.887)},
			{"t": 0.76, "grip": Vector3(0.170, -0.257, -1.297), "axis": Vector3(-0.421, 0.737, -0.529), "edge": Vector3(-0.813, -0.565, -0.141), "elbow": Vector3(0.960, -0.542, -0.897)},
			{"t": 0.80, "grip": Vector3(0.168, -0.307, -1.317), "axis": Vector3(-0.441, 0.704, -0.557), "edge": Vector3(-0.808, -0.582, -0.096), "elbow": Vector3(0.961, -0.570, -0.909)},
			{"t": 0.84, "grip": Vector3(0.166, -0.354, -1.335), "axis": Vector3(-0.459, 0.676, -0.576), "edge": Vector3(-0.806, -0.590, -0.050), "elbow": Vector3(0.960, -0.600, -0.920)},
			{"t": 0.88, "grip": Vector3(0.163, -0.395, -1.350), "axis": Vector3(-0.474, 0.655, -0.589), "edge": Vector3(-0.806, -0.591, -0.008), "elbow": Vector3(0.958, -0.628, -0.930)},
			{"t": 0.92, "grip": Vector3(0.161, -0.428, -1.362), "axis": Vector3(-0.486, 0.639, -0.596), "edge": Vector3(-0.808, -0.589, 0.027), "elbow": Vector3(0.955, -0.652, -0.938)},
			{"t": 0.96, "grip": Vector3(0.159, -0.449, -1.370), "axis": Vector3(-0.493, 0.631, -0.599), "edge": Vector3(-0.809, -0.585, 0.050), "elbow": Vector3(0.953, -0.668, -0.943)},
			{"t": 1.00, "grip": Vector3(0.159, -0.457, -1.372), "axis": Vector3(-0.496, 0.628, -0.600), "edge": Vector3(-0.810, -0.584, 0.059), "elbow": Vector3(0.953, -0.674, -0.945)},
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
			{"t": 0.00, "grip": Vector3(0.445, -0.335, -1.405), "axis": Vector3(-0.207, 0.928, -0.309), "edge": Vector3(-0.429, -0.370, -0.824), "elbow": Vector3(1.098, -0.800, -0.945)},
			{"t": 0.04, "grip": Vector3(0.428, -0.307, -1.385), "axis": Vector3(-0.251, 0.947, -0.203), "edge": Vector3(-0.492, -0.305, -0.816), "elbow": Vector3(1.084, -0.794, -0.948)},
			{"t": 0.08, "grip": Vector3(0.391, -0.238, -1.331), "axis": Vector3(-0.324, 0.944, 0.065), "edge": Vector3(-0.631, -0.165, -0.758), "elbow": Vector3(1.049, -0.779, -0.953)},
			{"t": 0.12, "grip": Vector3(0.353, -0.157, -1.260), "axis": Vector3(-0.360, 0.852, 0.381), "edge": Vector3(-0.771, -0.042, -0.635), "elbow": Vector3(1.003, -0.760, -0.958)},
			{"t": 0.16, "grip": Vector3(0.327, -0.084, -1.193), "axis": Vector3(-0.349, 0.704, 0.619), "edge": Vector3(-0.860, 0.021, -0.510), "elbow": Vector3(0.956, -0.740, -0.961)},
			{"t": 0.20, "grip": Vector3(0.313, -0.035, -1.156), "axis": Vector3(-0.332, 0.617, 0.713), "edge": Vector3(-0.887, 0.054, -0.459), "elbow": Vector3(0.917, -0.724, -0.962)},
			{"t": 0.24, "grip": Vector3(0.306, -0.001, -1.153), "axis": Vector3(-0.319, 0.641, 0.698), "edge": Vector3(-0.867, 0.100, -0.488), "elbow": Vector3(0.886, -0.711, -0.962)},
			{"t": 0.28, "grip": Vector3(0.302, 0.029, -1.168), "axis": Vector3(-0.292, 0.722, 0.627), "edge": Vector3(-0.816, 0.154, -0.557), "elbow": Vector3(0.854, -0.700, -0.961)},
			{"t": 0.32, "grip": Vector3(0.299, 0.052, -1.192), "axis": Vector3(-0.241, 0.825, 0.510), "edge": Vector3(-0.734, 0.189, -0.652), "elbow": Vector3(0.824, -0.688, -0.959)},
			{"t": 0.36, "grip": Vector3(0.295, 0.065, -1.221), "axis": Vector3(-0.169, 0.916, 0.363), "edge": Vector3(-0.632, 0.182, -0.754), "elbow": Vector3(0.797, -0.678, -0.956)},
			{"t": 0.40, "grip": Vector3(0.288, 0.068, -1.246), "axis": Vector3(-0.093, 0.974, 0.207), "edge": Vector3(-0.528, 0.128, -0.839), "elbow": Vector3(0.774, -0.670, -0.953)},
			{"t": 0.44, "grip": Vector3(0.275, 0.064, -1.262), "axis": Vector3(-0.038, 0.997, 0.067), "edge": Vector3(-0.445, 0.044, -0.895), "elbow": Vector3(0.759, -0.663, -0.951)},
			{"t": 0.45, "grip": Vector3(0.270, 0.062, -1.264), "axis": Vector3(-0.031, 0.999, 0.038), "edge": Vector3(-0.429, 0.021, -0.903), "elbow": Vector3(0.756, -0.661, -0.950)},
			{"t": 0.48, "grip": Vector3(0.252, 0.047, -1.265), "axis": Vector3(-0.042, 0.998, -0.056), "edge": Vector3(-0.391, -0.068, -0.918), "elbow": Vector3(0.755, -0.659, -0.950)},
			{"t": 0.52, "grip": Vector3(0.217, 0.007, -1.257), "axis": Vector3(-0.118, 0.973, -0.198), "edge": Vector3(-0.346, -0.227, -0.910), "elbow": Vector3(0.767, -0.659, -0.950)},
			{"t": 0.56, "grip": Vector3(0.181, -0.050, -1.248), "axis": Vector3(-0.224, 0.914, -0.338), "edge": Vector3(-0.292, -0.394, -0.871), "elbow": Vector3(0.787, -0.661, -0.951)},
			{"t": 0.60, "grip": Vector3(0.155, -0.108, -1.244), "axis": Vector3(-0.313, 0.837, -0.449), "edge": Vector3(-0.232, -0.525, -0.819), "elbow": Vector3(0.807, -0.666, -0.952)},
			{"t": 0.62, "grip": Vector3(0.148, -0.131, -1.245), "axis": Vector3(-0.338, 0.807, -0.485), "edge": Vector3(-0.208, -0.567, -0.797), "elbow": Vector3(0.814, -0.668, -0.953)},
			{"t": 0.64, "grip": Vector3(0.143, -0.150, -1.248), "axis": Vector3(-0.355, 0.782, -0.513), "edge": Vector3(-0.189, -0.597, -0.780), "elbow": Vector3(0.819, -0.670, -0.954)},
			{"t": 0.68, "grip": Vector3(0.135, -0.190, -1.256), "axis": Vector3(-0.385, 0.731, -0.563), "edge": Vector3(-0.150, -0.652, -0.744), "elbow": Vector3(0.832, -0.675, -0.955)},
			{"t": 0.72, "grip": Vector3(0.129, -0.233, -1.265), "axis": Vector3(-0.411, 0.680, -0.607), "edge": Vector3(-0.112, -0.698, -0.707), "elbow": Vector3(0.845, -0.682, -0.956)},
			{"t": 0.76, "grip": Vector3(0.127, -0.276, -1.276), "axis": Vector3(-0.433, 0.630, -0.644), "edge": Vector3(-0.075, -0.738, -0.671), "elbow": Vector3(0.858, -0.689, -0.957)},
			{"t": 0.80, "grip": Vector3(0.127, -0.317, -1.287), "axis": Vector3(-0.451, 0.584, -0.675), "edge": Vector3(-0.042, -0.770, -0.637), "elbow": Vector3(0.871, -0.696, -0.959)},
			{"t": 0.84, "grip": Vector3(0.128, -0.356, -1.298), "axis": Vector3(-0.465, 0.542, -0.700), "edge": Vector3(-0.012, -0.795, -0.607), "elbow": Vector3(0.883, -0.703, -0.960)},
			{"t": 0.88, "grip": Vector3(0.131, -0.389, -1.307), "axis": Vector3(-0.475, 0.507, -0.719), "edge": Vector3(0.012, -0.814, -0.581), "elbow": Vector3(0.894, -0.709, -0.960)},
			{"t": 0.92, "grip": Vector3(0.134, -0.415, -1.314), "axis": Vector3(-0.482, 0.480, -0.733), "edge": Vector3(0.030, -0.827, -0.562), "elbow": Vector3(0.902, -0.714, -0.961)},
			{"t": 0.96, "grip": Vector3(0.136, -0.432, -1.319), "axis": Vector3(-0.486, 0.464, -0.741), "edge": Vector3(0.041, -0.835, -0.549), "elbow": Vector3(0.907, -0.717, -0.961)},
			{"t": 1.00, "grip": Vector3(0.137, -0.438, -1.321), "axis": Vector3(-0.488, 0.458, -0.743), "edge": Vector3(0.045, -0.837, -0.545), "elbow": Vector3(0.909, -0.718, -0.961)},
		],
	},
	"cross": {  # raised high left, spiked down across onto the crosshair (pick step 2)
		"from": Vector2(-14, 45), "to": Vector2(2, -40), "width": 10.0,
		"wind": [Vector2(-200, -100), -20.0, 1.1, 1.0, 10.0, 0.0, 1.0],
		"strike": [Vector2(-130, 40), -70.0, 1.02, 1.0, 38.0, 0.0, 1.0],
		"follow": [Vector2(-125, 66), -78.0, 0.98, 1.0, 38.0, 0.0, 1.0],
		"mirror": "", "whoosh": "whoosh_heavy",
		"track": {"cock": 0.26, "strike": 0.72, "hit": 0.54, "back": 1},
		"track3d": [   # authored in tools/models/swings/swings.py: camera-space grip, haft, edge, elbow
			{"t": 0.00, "grip": Vector3(0.137, -0.438, -1.321), "axis": Vector3(-0.488, 0.458, -0.743), "edge": Vector3(0.045, -0.837, -0.545), "elbow": Vector3(0.909, -0.718, -0.961)},
			{"t": 0.04, "grip": Vector3(0.111, -0.417, -1.313), "axis": Vector3(-0.470, 0.449, -0.760), "edge": Vector3(0.065, -0.841, -0.537), "elbow": Vector3(0.886, -0.688, -0.956)},
			{"t": 0.08, "grip": Vector3(0.054, -0.366, -1.292), "axis": Vector3(-0.457, 0.436, -0.775), "edge": Vector3(0.086, -0.846, -0.526), "elbow": Vector3(0.835, -0.623, -0.939)},
			{"t": 0.12, "grip": Vector3(-0.003, -0.307, -1.262), "axis": Vector3(-0.519, 0.430, -0.739), "edge": Vector3(0.057, -0.845, -0.532), "elbow": Vector3(0.784, -0.558, -0.916)},
			{"t": 0.13, "grip": Vector3(-0.015, -0.294, -1.255), "axis": Vector3(-0.553, 0.431, -0.713), "edge": Vector3(0.036, -0.843, -0.537), "elbow": Vector3(0.775, -0.546, -0.911)},
			{"t": 0.16, "grip": Vector3(-0.049, -0.244, -1.220), "axis": Vector3(-0.723, 0.450, -0.524), "edge": Vector3(-0.106, -0.822, -0.559), "elbow": Vector3(0.753, -0.510, -0.894)},
			{"t": 0.20, "grip": Vector3(-0.095, -0.180, -1.159), "axis": Vector3(-0.879, 0.475, -0.045), "edge": Vector3(-0.390, -0.768, -0.508), "elbow": Vector3(0.729, -0.462, -0.870)},
			{"t": 0.24, "grip": Vector3(-0.137, -0.138, -1.111), "axis": Vector3(-0.795, 0.502, 0.341), "edge": Vector3(-0.602, -0.722, -0.341), "elbow": Vector3(0.701, -0.435, -0.854)},
			{"t": 0.26, "grip": Vector3(-0.156, -0.132, -1.105), "axis": Vector3(-0.756, 0.533, 0.380), "edge": Vector3(-0.643, -0.715, -0.275), "elbow": Vector3(0.681, -0.435, -0.852)},
			{"t": 0.28, "grip": Vector3(-0.167, -0.095, -1.092), "axis": Vector3(-0.712, 0.618, 0.333), "edge": Vector3(-0.695, -0.688, -0.209), "elbow": Vector3(0.655, -0.445, -0.854)},
			{"t": 0.32, "grip": Vector3(-0.174, -0.023, -1.085), "axis": Vector3(-0.645, 0.762, 0.053), "edge": Vector3(-0.764, -0.642, -0.059), "elbow": Vector3(0.590, -0.485, -0.863)},
			{"t": 0.36, "grip": Vector3(-0.161, 0.020, -1.111), "axis": Vector3(-0.616, 0.709, -0.345), "edge": Vector3(-0.782, -0.603, 0.159), "elbow": Vector3(0.517, -0.541, -0.872)},
			{"t": 0.40, "grip": Vector3(-0.140, 0.019, -1.165), "axis": Vector3(-0.658, 0.435, -0.615), "edge": Vector3(-0.741, -0.518, 0.426), "elbow": Vector3(0.449, -0.598, -0.875)},
			{"t": 0.44, "grip": Vector3(-0.121, -0.007, -1.225), "axis": Vector3(-0.726, 0.167, -0.667), "edge": Vector3(-0.671, -0.384, 0.634), "elbow": Vector3(0.400, -0.643, -0.874)},
			{"t": 0.45, "grip": Vector3(-0.116, -0.014, -1.238), "axis": Vector3(-0.738, 0.129, -0.663), "edge": Vector3(-0.659, -0.351, 0.665), "elbow": Vector3(0.392, -0.651, -0.873)},
			{"t": 0.48, "grip": Vector3(-0.100, -0.030, -1.280), "axis": Vector3(-0.706, 0.067, -0.706), "edge": Vector3(-0.695, -0.263, 0.670), "elbow": Vector3(0.383, -0.663, -0.873)},
			{"t": 0.52, "grip": Vector3(-0.065, -0.042, -1.339), "axis": Vector3(-0.566, 0.060, -0.822), "edge": Vector3(-0.817, -0.180, 0.548), "elbow": Vector3(0.396, -0.661, -0.878)},
			{"t": 0.56, "grip": Vector3(-0.023, -0.044, -1.390), "axis": Vector3(-0.354, 0.111, -0.929), "edge": Vector3(-0.933, -0.102, 0.344), "elbow": Vector3(0.421, -0.654, -0.885)},
			{"t": 0.60, "grip": Vector3(0.011, -0.043, -1.421), "axis": Vector3(-0.158, 0.186, -0.970), "edge": Vector3(-0.987, -0.002, 0.161), "elbow": Vector3(0.441, -0.655, -0.892)},
			{"t": 0.62, "grip": Vector3(0.019, -0.044, -1.426), "axis": Vector3(-0.097, 0.223, -0.970), "edge": Vector3(-0.992, 0.053, 0.112), "elbow": Vector3(0.442, -0.664, -0.895)},
			{"t": 0.64, "grip": Vector3(0.023, -0.047, -1.425), "axis": Vector3(-0.053, 0.261, -0.964), "edge": Vector3(-0.990, 0.112, 0.085), "elbow": Vector3(0.440, -0.678, -0.898)},
			{"t": 0.68, "grip": Vector3(0.033, -0.051, -1.417), "axis": Vector3(0.044, 0.347, -0.937), "edge": Vector3(-0.966, 0.253, 0.049), "elbow": Vector3(0.432, -0.712, -0.905)},
			{"t": 0.72, "grip": Vector3(0.049, -0.056, -1.402), "axis": Vector3(0.157, 0.431, -0.888), "edge": Vector3(-0.911, 0.412, 0.039), "elbow": Vector3(0.421, -0.754, -0.912)},
			{"t": 0.76, "grip": Vector3(0.075, -0.062, -1.382), "axis": Vector3(0.288, 0.494, -0.821), "edge": Vector3(-0.820, 0.570, 0.055), "elbow": Vector3(0.409, -0.801, -0.917)},
			{"t": 0.80, "grip": Vector3(0.112, -0.072, -1.360), "axis": Vector3(0.428, 0.523, -0.737), "edge": Vector3(-0.701, 0.707, 0.094), "elbow": Vector3(0.396, -0.849, -0.920)},
			{"t": 0.84, "grip": Vector3(0.155, -0.086, -1.338), "axis": Vector3(0.562, 0.516, -0.646), "edge": Vector3(-0.569, 0.808, 0.150), "elbow": Vector3(0.383, -0.895, -0.920)},
			{"t": 0.88, "grip": Vector3(0.200, -0.104, -1.318), "axis": Vector3(0.677, 0.481, -0.557), "edge": Vector3(-0.445, 0.871, 0.211), "elbow": Vector3(0.372, -0.936, -0.919)},
			{"t": 0.92, "grip": Vector3(0.240, -0.122, -1.301), "axis": Vector3(0.763, 0.434, -0.479), "edge": Vector3(-0.345, 0.900, 0.267), "elbow": Vector3(0.363, -0.970, -0.917)},
			{"t": 0.96, "grip": Vector3(0.268, -0.136, -1.289), "axis": Vector3(0.814, 0.395, -0.426), "edge": Vector3(-0.281, 0.909, 0.307), "elbow": Vector3(0.357, -0.992, -0.915)},
			{"t": 1.00, "grip": Vector3(0.278, -0.142, -1.284), "axis": Vector3(0.832, 0.379, -0.405), "edge": Vector3(-0.258, 0.911, 0.323), "elbow": Vector3(0.355, -1.000, -0.914)},
		],
	},
	"pry": {    # pick finisher: in low and straight on up and back, ripping toward you (one motion)
		"from": Vector2(-10, -30), "to": Vector2(20, 40), "width": 14.0,
		"wind": [Vector2(-120, 30), -40.0, 1.04, 1.0],
		"strike": [Vector2(0, -80), 50.0, 1.04, 1.0],
		"follow": [Vector2(20, -90), 60.0, 1.0, 1.0],
		"mirror": "", "whoosh": "whoosh_lr",
		"track": {"cock": 0.30, "strike": 0.70, "hit": 0.62},
		"track3d": [   # authored in tools/models/swings/swings.py: camera-space grip, haft, edge, elbow
			{"t": 0.00, "grip": Vector3(0.278, -0.142, -1.284), "axis": Vector3(0.832, 0.379, -0.405), "edge": Vector3(-0.258, 0.911, 0.323), "elbow": Vector3(0.355, -1.000, -0.914)},
			{"t": 0.04, "grip": Vector3(0.278, -0.128, -1.262), "axis": Vector3(0.809, 0.446, -0.384), "edge": Vector3(-0.339, 0.887, 0.314), "elbow": Vector3(0.374, -0.997, -0.922)},
			{"t": 0.08, "grip": Vector3(0.270, -0.102, -1.206), "axis": Vector3(0.729, 0.602, -0.326), "edge": Vector3(-0.540, 0.798, 0.266), "elbow": Vector3(0.426, -0.989, -0.940)},
			{"t": 0.12, "grip": Vector3(0.246, -0.090, -1.132), "axis": Vector3(0.582, 0.773, -0.253), "edge": Vector3(-0.769, 0.624, 0.137), "elbow": Vector3(0.501, -0.977, -0.962)},
			{"t": 0.16, "grip": Vector3(0.207, -0.114, -1.060), "axis": Vector3(0.396, 0.897, -0.197), "edge": Vector3(-0.918, 0.387, -0.083), "elbow": Vector3(0.590, -0.964, -0.981)},
			{"t": 0.20, "grip": Vector3(0.166, -0.176, -1.005), "axis": Vector3(0.225, 0.958, -0.176), "edge": Vector3(-0.925, 0.154, -0.348), "elbow": Vector3(0.681, -0.949, -0.993)},
			{"t": 0.24, "grip": Vector3(0.136, -0.260, -0.975), "axis": Vector3(0.108, 0.978, -0.179), "edge": Vector3(-0.811, -0.017, -0.584), "elbow": Vector3(0.763, -0.936, -0.998)},
			{"t": 0.28, "grip": Vector3(0.121, -0.341, -0.968), "axis": Vector3(0.047, 0.982, -0.184), "edge": Vector3(-0.659, -0.108, -0.745), "elbow": Vector3(0.826, -0.925, -0.997)},
			{"t": 0.30, "grip": Vector3(0.116, -0.371, -0.971), "axis": Vector3(0.032, 0.982, -0.185), "edge": Vector3(-0.594, -0.130, -0.794), "elbow": Vector3(0.846, -0.922, -0.997)},
			{"t": 0.32, "grip": Vector3(0.113, -0.393, -0.980), "axis": Vector3(0.023, 0.983, -0.184), "edge": Vector3(-0.543, -0.142, -0.828), "elbow": Vector3(0.858, -0.919, -0.996)},
			{"t": 0.36, "grip": Vector3(0.105, -0.417, -1.007), "axis": Vector3(0.013, 0.984, -0.179), "edge": Vector3(-0.472, -0.151, -0.868), "elbow": Vector3(0.868, -0.915, -0.995)},
			{"t": 0.40, "grip": Vector3(0.095, -0.422, -1.047), "axis": Vector3(0.009, 0.985, -0.172), "edge": Vector3(-0.437, -0.151, -0.887), "elbow": Vector3(0.861, -0.914, -0.995)},
			{"t": 0.44, "grip": Vector3(0.083, -0.415, -1.094), "axis": Vector3(0.008, 0.986, -0.166), "edge": Vector3(-0.424, -0.147, -0.894), "elbow": Vector3(0.842, -0.914, -0.996)},
			{"t": 0.48, "grip": Vector3(0.071, -0.405, -1.145), "axis": Vector3(0.008, 0.987, -0.161), "edge": Vector3(-0.420, -0.143, -0.896), "elbow": Vector3(0.818, -0.913, -0.997)},
			{"t": 0.52, "grip": Vector3(0.059, -0.397, -1.197), "axis": Vector3(0.007, 0.987, -0.158), "edge": Vector3(-0.410, -0.141, -0.901), "elbow": Vector3(0.793, -0.911, -0.997)},
			{"t": 0.55, "grip": Vector3(0.051, -0.397, -1.233), "axis": Vector3(0.004, 0.988, -0.156), "edge": Vector3(-0.390, -0.142, -0.910), "elbow": Vector3(0.777, -0.908, -0.996)},
			{"t": 0.56, "grip": Vector3(0.048, -0.397, -1.246), "axis": Vector3(0.003, 0.988, -0.155), "edge": Vector3(-0.379, -0.142, -0.914), "elbow": Vector3(0.771, -0.906, -0.996)},
			{"t": 0.60, "grip": Vector3(0.032, -0.396, -1.307), "axis": Vector3(0.004, 0.989, -0.150), "edge": Vector3(-0.328, -0.140, -0.934), "elbow": Vector3(0.738, -0.896, -0.994)},
			{"t": 0.64, "grip": Vector3(0.015, -0.395, -1.370), "axis": Vector3(0.004, 0.989, -0.147), "edge": Vector3(-0.274, -0.140, -0.952), "elbow": Vector3(0.698, -0.882, -0.990)},
			{"t": 0.68, "grip": Vector3(0.005, -0.396, -1.419), "axis": Vector3(-0.000, 0.989, -0.148), "edge": Vector3(-0.232, -0.144, -0.962), "elbow": Vector3(0.667, -0.870, -0.986)},
			{"t": 0.70, "grip": Vector3(0.003, -0.397, -1.433), "axis": Vector3(-0.004, 0.988, -0.151), "edge": Vector3(-0.221, -0.148, -0.964), "elbow": Vector3(0.660, -0.865, -0.984)},
			{"t": 0.72, "grip": Vector3(0.003, -0.399, -1.443), "axis": Vector3(-0.009, 0.988, -0.156), "edge": Vector3(-0.215, -0.154, -0.964), "elbow": Vector3(0.656, -0.862, -0.983)},
			{"t": 0.76, "grip": Vector3(0.006, -0.402, -1.459), "axis": Vector3(-0.019, 0.986, -0.167), "edge": Vector3(-0.210, -0.167, -0.963), "elbow": Vector3(0.654, -0.856, -0.982)},
			{"t": 0.80, "grip": Vector3(0.011, -0.404, -1.470), "axis": Vector3(-0.030, 0.983, -0.180), "edge": Vector3(-0.210, -0.182, -0.961), "elbow": Vector3(0.657, -0.849, -0.982)},
			{"t": 0.84, "grip": Vector3(0.017, -0.406, -1.479), "axis": Vector3(-0.040, 0.980, -0.194), "edge": Vector3(-0.213, -0.198, -0.957), "elbow": Vector3(0.662, -0.844, -0.982)},
			{"t": 0.88, "grip": Vector3(0.024, -0.408, -1.484), "axis": Vector3(-0.050, 0.977, -0.207), "edge": Vector3(-0.219, -0.213, -0.952), "elbow": Vector3(0.669, -0.839, -0.982)},
			{"t": 0.92, "grip": Vector3(0.029, -0.409, -1.487), "axis": Vector3(-0.058, 0.974, -0.218), "edge": Vector3(-0.226, -0.225, -0.948), "elbow": Vector3(0.676, -0.836, -0.982)},
			{"t": 0.96, "grip": Vector3(0.033, -0.410, -1.488), "axis": Vector3(-0.064, 0.972, -0.226), "edge": Vector3(-0.231, -0.234, -0.944), "elbow": Vector3(0.681, -0.833, -0.982)},
			{"t": 1.00, "grip": Vector3(0.035, -0.410, -1.488), "axis": Vector3(-0.066, 0.971, -0.228), "edge": Vector3(-0.233, -0.237, -0.943), "elbow": Vector3(0.683, -0.833, -0.983)},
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
		"track": {"cock": 0.25, "strike": 0.74, "hit": 0.63},
		"track3d": [   # authored in tools/models/swings/swings.py: camera-space grip, haft, edge, elbow
			{"t": 0.00, "grip": Vector3(-0.174, 0.058, -1.258), "axis": Vector3(-0.476, 0.773, -0.419), "edge": Vector3(-0.863, -0.319, 0.391), "elbow": Vector3(0.340, -0.539, -0.808)},
			{"t": 0.04, "grip": Vector3(-0.161, 0.062, -1.256), "axis": Vector3(-0.450, 0.803, -0.391), "edge": Vector3(-0.875, -0.308, 0.374), "elbow": Vector3(0.351, -0.546, -0.816)},
			{"t": 0.08, "grip": Vector3(-0.124, 0.072, -1.250), "axis": Vector3(-0.380, 0.871, -0.311), "edge": Vector3(-0.903, -0.275, 0.331), "elbow": Vector3(0.378, -0.565, -0.836)},
			{"t": 0.12, "grip": Vector3(-0.069, 0.086, -1.239), "axis": Vector3(-0.277, 0.942, -0.190), "edge": Vector3(-0.936, -0.219, 0.277), "elbow": Vector3(0.417, -0.589, -0.860)},
			{"t": 0.16, "grip": Vector3(-0.002, 0.103, -1.223), "axis": Vector3(-0.160, 0.986, -0.045), "edge": Vector3(-0.963, -0.146, 0.225), "elbow": Vector3(0.459, -0.612, -0.883)},
			{"t": 0.20, "grip": Vector3(0.063, 0.118, -1.206), "axis": Vector3(-0.056, 0.994, 0.093), "edge": Vector3(-0.980, -0.072, 0.183), "elbow": Vector3(0.498, -0.630, -0.901)},
			{"t": 0.24, "grip": Vector3(0.109, 0.133, -1.195), "axis": Vector3(0.015, 0.982, 0.188), "edge": Vector3(-0.988, -0.015, 0.154), "elbow": Vector3(0.524, -0.636, -0.910)},
			{"t": 0.25, "grip": Vector3(0.116, 0.137, -1.194), "axis": Vector3(0.025, 0.979, 0.201), "edge": Vector3(-0.989, -0.005, 0.148), "elbow": Vector3(0.528, -0.635, -0.910)},
			{"t": 0.28, "grip": Vector3(0.125, 0.154, -1.194), "axis": Vector3(0.040, 0.974, 0.221), "edge": Vector3(-0.991, 0.011, 0.130), "elbow": Vector3(0.531, -0.620, -0.906)},
			{"t": 0.32, "grip": Vector3(0.119, 0.188, -1.199), "axis": Vector3(0.033, 0.975, 0.218), "edge": Vector3(-0.995, 0.011, 0.103), "elbow": Vector3(0.525, -0.579, -0.889)},
			{"t": 0.36, "grip": Vector3(0.103, 0.223, -1.207), "axis": Vector3(0.012, 0.983, 0.181), "edge": Vector3(-0.997, -0.001, 0.073), "elbow": Vector3(0.511, -0.528, -0.865)},
			{"t": 0.40, "grip": Vector3(0.085, 0.250, -1.220), "axis": Vector3(-0.006, 0.994, 0.113), "edge": Vector3(-0.999, -0.011, 0.042), "elbow": Vector3(0.494, -0.483, -0.839)},
			{"t": 0.44, "grip": Vector3(0.069, 0.255, -1.238), "axis": Vector3(-0.005, 1.000, 0.016), "edge": Vector3(-1.000, -0.006, 0.012), "elbow": Vector3(0.478, -0.459, -0.821)},
			{"t": 0.47, "grip": Vector3(0.057, 0.240, -1.258), "axis": Vector3(0.013, 0.997, -0.074), "edge": Vector3(-1.000, 0.013, -0.007), "elbow": Vector3(0.468, -0.463, -0.820)},
			{"t": 0.48, "grip": Vector3(0.053, 0.229, -1.266), "axis": Vector3(0.024, 0.994, -0.110), "edge": Vector3(-1.000, 0.022, -0.013), "elbow": Vector3(0.464, -0.470, -0.823)},
			{"t": 0.52, "grip": Vector3(0.027, 0.150, -1.314), "axis": Vector3(0.080, 0.943, -0.323), "edge": Vector3(-0.997, 0.071, -0.038), "elbow": Vector3(0.446, -0.533, -0.847)},
			{"t": 0.56, "grip": Vector3(-0.003, 0.032, -1.369), "axis": Vector3(0.135, 0.801, -0.583), "edge": Vector3(-0.991, 0.123, -0.059), "elbow": Vector3(0.426, -0.632, -0.879)},
			{"t": 0.60, "grip": Vector3(-0.024, -0.097, -1.415), "axis": Vector3(0.159, 0.578, -0.801), "edge": Vector3(-0.982, 0.173, -0.071), "elbow": Vector3(0.412, -0.744, -0.906)},
			{"t": 0.64, "grip": Vector3(-0.031, -0.203, -1.444), "axis": Vector3(0.152, 0.356, -0.922), "edge": Vector3(-0.973, 0.217, -0.077), "elbow": Vector3(0.411, -0.840, -0.924)},
			{"t": 0.66, "grip": Vector3(-0.030, -0.239, -1.451), "axis": Vector3(0.146, 0.281, -0.948), "edge": Vector3(-0.969, 0.235, -0.079), "elbow": Vector3(0.415, -0.872, -0.930)},
			{"t": 0.68, "grip": Vector3(-0.027, -0.266, -1.455), "axis": Vector3(0.145, 0.232, -0.962), "edge": Vector3(-0.964, 0.254, -0.084), "elbow": Vector3(0.423, -0.898, -0.935)},
			{"t": 0.72, "grip": Vector3(-0.018, -0.316, -1.458), "axis": Vector3(0.129, 0.139, -0.982), "edge": Vector3(-0.955, 0.284, -0.085), "elbow": Vector3(0.446, -0.946, -0.945)},
			{"t": 0.76, "grip": Vector3(-0.006, -0.361, -1.455), "axis": Vector3(0.112, 0.066, -0.992), "edge": Vector3(-0.947, 0.310, -0.086), "elbow": Vector3(0.477, -0.990, -0.956)},
			{"t": 0.80, "grip": Vector3(0.006, -0.404, -1.448), "axis": Vector3(0.096, 0.009, -0.995), "edge": Vector3(-0.940, 0.329, -0.087), "elbow": Vector3(0.511, -1.029, -0.964)},
			{"t": 0.84, "grip": Vector3(0.017, -0.443, -1.438), "axis": Vector3(0.080, -0.037, -0.996), "edge": Vector3(-0.936, 0.340, -0.087), "elbow": Vector3(0.546, -1.062, -0.971)},
			{"t": 0.88, "grip": Vector3(0.026, -0.478, -1.426), "axis": Vector3(0.065, -0.072, -0.995), "edge": Vector3(-0.935, 0.343, -0.086), "elbow": Vector3(0.579, -1.089, -0.976)},
			{"t": 0.92, "grip": Vector3(0.033, -0.507, -1.416), "axis": Vector3(0.054, -0.099, -0.994), "edge": Vector3(-0.936, 0.342, -0.085), "elbow": Vector3(0.606, -1.110, -0.979)},
			{"t": 0.96, "grip": Vector3(0.038, -0.526, -1.408), "axis": Vector3(0.047, -0.115, -0.992), "edge": Vector3(-0.937, 0.340, -0.084), "elbow": Vector3(0.625, -1.122, -0.981)},
			{"t": 1.00, "grip": Vector3(0.039, -0.533, -1.406), "axis": Vector3(0.045, -0.121, -0.992), "edge": Vector3(-0.937, 0.339, -0.083), "elbow": Vector3(0.632, -1.127, -0.981)},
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
