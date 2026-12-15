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
		"track": {"cock": 0.24, "strike": 0.74, "hit": 0.68},
		"track3d": [   # authored in tools/models/swings/swings.py: camera-space grip, haft, edge, elbow
			{"t": 0.00, "grip": Vector3(0.416, -0.323, -1.350), "axis": Vector3(-0.208, 0.928, -0.309), "edge": Vector3(-0.940, -0.102, 0.325), "elbow": Vector3(1.098, -0.800, -0.945)},
			{"t": 0.04, "grip": Vector3(0.413, -0.303, -1.349), "axis": Vector3(-0.162, 0.939, -0.303), "edge": Vector3(-0.966, -0.089, 0.243), "elbow": Vector3(1.097, -0.780, -0.942)},
			{"t": 0.08, "grip": Vector3(0.406, -0.252, -1.346), "axis": Vector3(-0.048, 0.966, -0.252), "edge": Vector3(-0.999, -0.043, 0.028), "elbow": Vector3(1.094, -0.728, -0.931)},
			{"t": 0.12, "grip": Vector3(0.399, -0.180, -1.340), "axis": Vector3(0.084, 0.991, -0.109), "edge": Vector3(-0.967, 0.054, -0.249), "elbow": Vector3(1.088, -0.657, -0.913)},
			{"t": 0.16, "grip": Vector3(0.393, -0.102, -1.330), "axis": Vector3(0.168, 0.979, 0.116), "edge": Vector3(-0.848, 0.203, -0.490), "elbow": Vector3(1.077, -0.582, -0.890)},
			{"t": 0.20, "grip": Vector3(0.387, -0.030, -1.317), "axis": Vector3(0.178, 0.924, 0.338), "edge": Vector3(-0.691, 0.362, -0.625), "elbow": Vector3(1.061, -0.514, -0.866)},
			{"t": 0.24, "grip": Vector3(0.378, 0.020, -1.310), "axis": Vector3(0.147, 0.871, 0.469), "edge": Vector3(-0.577, 0.460, -0.674), "elbow": Vector3(1.042, -0.466, -0.847)},
			{"t": 0.28, "grip": Vector3(0.364, 0.052, -1.315), "axis": Vector3(0.104, 0.863, 0.494), "edge": Vector3(-0.555, 0.462, -0.691), "elbow": Vector3(1.017, -0.432, -0.835)},
			{"t": 0.32, "grip": Vector3(0.349, 0.080, -1.328), "axis": Vector3(0.087, 0.876, 0.475), "edge": Vector3(-0.527, 0.445, -0.724), "elbow": Vector3(0.985, -0.403, -0.824)},
			{"t": 0.36, "grip": Vector3(0.333, 0.101, -1.345), "axis": Vector3(0.073, 0.908, 0.413), "edge": Vector3(-0.527, 0.387, -0.757), "elbow": Vector3(0.951, -0.379, -0.816)},
			{"t": 0.40, "grip": Vector3(0.316, 0.111, -1.363), "axis": Vector3(0.054, 0.946, 0.318), "edge": Vector3(-0.550, 0.294, -0.782), "elbow": Vector3(0.917, -0.364, -0.811)},
			{"t": 0.44, "grip": Vector3(0.299, 0.107, -1.383), "axis": Vector3(0.029, 0.978, 0.206), "edge": Vector3(-0.576, 0.185, -0.796), "elbow": Vector3(0.888, -0.359, -0.811)},
			{"t": 0.48, "grip": Vector3(0.281, 0.084, -1.404), "axis": Vector3(-0.002, 0.996, 0.091), "edge": Vector3(-0.594, 0.072, -0.801), "elbow": Vector3(0.865, -0.367, -0.817)},
			{"t": 0.52, "grip": Vector3(0.255, 0.023, -1.428), "axis": Vector3(-0.045, 0.997, -0.061), "edge": Vector3(-0.620, -0.076, -0.781), "elbow": Vector3(0.853, -0.402, -0.839)},
			{"t": 0.56, "grip": Vector3(0.219, -0.091, -1.458), "axis": Vector3(-0.131, 0.957, -0.257), "edge": Vector3(-0.634, -0.280, -0.721), "elbow": Vector3(0.849, -0.466, -0.874)},
			{"t": 0.60, "grip": Vector3(0.185, -0.222, -1.481), "axis": Vector3(-0.230, 0.869, -0.438), "edge": Vector3(-0.616, -0.478, -0.625), "elbow": Vector3(0.848, -0.543, -0.908)},
			{"t": 0.64, "grip": Vector3(0.158, -0.335, -1.493), "axis": Vector3(-0.305, 0.769, -0.562), "edge": Vector3(-0.584, -0.617, -0.528), "elbow": Vector3(0.848, -0.611, -0.934)},
			{"t": 0.66, "grip": Vector3(0.149, -0.374, -1.497), "axis": Vector3(-0.324, 0.733, -0.598), "edge": Vector3(-0.573, -0.655, -0.492), "elbow": Vector3(0.846, -0.636, -0.942)},
			{"t": 0.68, "grip": Vector3(0.142, -0.404, -1.500), "axis": Vector3(-0.340, 0.719, -0.606), "edge": Vector3(-0.575, -0.669, -0.471), "elbow": Vector3(0.845, -0.656, -0.949)},
			{"t": 0.72, "grip": Vector3(0.128, -0.465, -1.507), "axis": Vector3(-0.361, 0.692, -0.625), "edge": Vector3(-0.582, -0.691, -0.429), "elbow": Vector3(0.840, -0.697, -0.960)},
			{"t": 0.76, "grip": Vector3(0.114, -0.524, -1.513), "axis": Vector3(-0.370, 0.667, -0.647), "edge": Vector3(-0.593, -0.705, -0.389), "elbow": Vector3(0.836, -0.737, -0.970)},
			{"t": 0.80, "grip": Vector3(0.103, -0.579, -1.518), "axis": Vector3(-0.370, 0.644, -0.669), "edge": Vector3(-0.607, -0.713, -0.351), "elbow": Vector3(0.832, -0.775, -0.978)},
			{"t": 0.84, "grip": Vector3(0.093, -0.628, -1.522), "axis": Vector3(-0.364, 0.623, -0.692), "edge": Vector3(-0.621, -0.716, -0.319), "elbow": Vector3(0.828, -0.809, -0.984)},
			{"t": 0.88, "grip": Vector3(0.085, -0.670, -1.524), "axis": Vector3(-0.354, 0.605, -0.713), "edge": Vector3(-0.635, -0.716, -0.292), "elbow": Vector3(0.824, -0.838, -0.989)},
			{"t": 0.92, "grip": Vector3(0.079, -0.702, -1.526), "axis": Vector3(-0.344, 0.590, -0.731), "edge": Vector3(-0.646, -0.713, -0.272), "elbow": Vector3(0.821, -0.861, -0.992)},
			{"t": 0.96, "grip": Vector3(0.075, -0.722, -1.527), "axis": Vector3(-0.335, 0.579, -0.743), "edge": Vector3(-0.654, -0.711, -0.259), "elbow": Vector3(0.820, -0.875, -0.993)},
			{"t": 1.00, "grip": Vector3(0.073, -0.730, -1.527), "axis": Vector3(-0.332, 0.576, -0.747), "edge": Vector3(-0.657, -0.710, -0.255), "elbow": Vector3(0.819, -0.880, -0.994)},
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
			{"t": 0.00, "grip": Vector3(0.073, -0.730, -1.527), "axis": Vector3(-0.332, 0.576, -0.747), "edge": Vector3(-0.657, -0.710, -0.255), "elbow": Vector3(0.819, -0.880, -0.994)},
			{"t": 0.04, "grip": Vector3(0.070, -0.689, -1.511), "axis": Vector3(-0.292, 0.648, -0.703), "edge": Vector3(-0.700, -0.646, -0.304), "elbow": Vector3(0.819, -0.887, -0.995)},
			{"t": 0.08, "grip": Vector3(0.081, -0.580, -1.471), "axis": Vector3(-0.156, 0.805, -0.572), "edge": Vector3(-0.787, -0.451, -0.421), "elbow": Vector3(0.818, -0.904, -0.996)},
			{"t": 0.12, "grip": Vector3(0.138, -0.435, -1.418), "axis": Vector3(0.087, 0.928, -0.361), "edge": Vector3(-0.823, -0.137, -0.551), "elbow": Vector3(0.816, -0.927, -0.998)},
			{"t": 0.16, "grip": Vector3(0.248, -0.295, -1.367), "axis": Vector3(0.368, 0.924, -0.108), "edge": Vector3(-0.733, 0.216, -0.645), "elbow": Vector3(0.814, -0.950, -0.999)},
			{"t": 0.20, "grip": Vector3(0.381, -0.198, -1.328), "axis": Vector3(0.578, 0.808, 0.116), "edge": Vector3(-0.542, 0.486, -0.685), "elbow": Vector3(0.811, -0.969, -1.000)},
			{"t": 0.24, "grip": Vector3(0.476, -0.153, -1.309), "axis": Vector3(0.680, 0.694, 0.237), "edge": Vector3(-0.379, 0.609, -0.697), "elbow": Vector3(0.806, -0.979, -1.000)},
			{"t": 0.28, "grip": Vector3(0.506, -0.146, -1.319), "axis": Vector3(0.719, 0.667, 0.194), "edge": Vector3(-0.365, 0.601, -0.711), "elbow": Vector3(0.800, -0.982, -1.000)},
			{"t": 0.32, "grip": Vector3(0.495, -0.160, -1.351), "axis": Vector3(0.734, 0.674, 0.091), "edge": Vector3(-0.397, 0.532, -0.748), "elbow": Vector3(0.793, -0.981, -1.000)},
			{"t": 0.36, "grip": Vector3(0.454, -0.185, -1.390), "axis": Vector3(0.721, 0.692, -0.040), "edge": Vector3(-0.452, 0.425, -0.785), "elbow": Vector3(0.784, -0.973, -1.000)},
			{"t": 0.40, "grip": Vector3(0.393, -0.213, -1.425), "axis": Vector3(0.688, 0.701, -0.188), "edge": Vector3(-0.522, 0.298, -0.799), "elbow": Vector3(0.776, -0.958, -0.999)},
			{"t": 0.44, "grip": Vector3(0.324, -0.237, -1.445), "axis": Vector3(0.639, 0.691, -0.336), "edge": Vector3(-0.601, 0.177, -0.779), "elbow": Vector3(0.769, -0.931, -0.998)},
			{"t": 0.45, "grip": Vector3(0.307, -0.240, -1.447), "axis": Vector3(0.621, 0.692, -0.369), "edge": Vector3(-0.622, 0.149, -0.768), "elbow": Vector3(0.767, -0.922, -0.997)},
			{"t": 0.48, "grip": Vector3(0.241, -0.250, -1.444), "axis": Vector3(0.532, 0.711, -0.461), "edge": Vector3(-0.697, 0.058, -0.714), "elbow": Vector3(0.766, -0.883, -0.994)},
			{"t": 0.52, "grip": Vector3(0.142, -0.275, -1.433), "axis": Vector3(0.354, 0.715, -0.603), "edge": Vector3(-0.795, -0.109, -0.596), "elbow": Vector3(0.769, -0.806, -0.984)},
			{"t": 0.56, "grip": Vector3(0.068, -0.315, -1.430), "axis": Vector3(0.169, 0.666, -0.727), "edge": Vector3(-0.839, -0.290, -0.461), "elbow": Vector3(0.772, -0.722, -0.967)},
			{"t": 0.60, "grip": Vector3(0.030, -0.353, -1.437), "axis": Vector3(0.031, 0.598, -0.801), "edge": Vector3(-0.834, -0.427, -0.350), "elbow": Vector3(0.767, -0.656, -0.949)},
			{"t": 0.62, "grip": Vector3(0.018, -0.366, -1.441), "axis": Vector3(-0.021, 0.577, -0.816), "edge": Vector3(-0.824, -0.472, -0.313), "elbow": Vector3(0.760, -0.636, -0.943)},
			{"t": 0.64, "grip": Vector3(0.008, -0.350, -1.435), "axis": Vector3(-0.058, 0.572, -0.818), "edge": Vector3(-0.834, -0.478, -0.275), "elbow": Vector3(0.749, -0.627, -0.939)},
			{"t": 0.68, "grip": Vector3(-0.027, -0.349, -1.429), "axis": Vector3(-0.151, 0.590, -0.793), "edge": Vector3(-0.825, -0.517, -0.227), "elbow": Vector3(0.715, -0.627, -0.937)},
			{"t": 0.72, "grip": Vector3(-0.072, -0.373, -1.424), "axis": Vector3(-0.260, 0.619, -0.741), "edge": Vector3(-0.786, -0.581, -0.210), "elbow": Vector3(0.673, -0.642, -0.938)},
			{"t": 0.76, "grip": Vector3(-0.117, -0.401, -1.417), "axis": Vector3(-0.375, 0.636, -0.675), "edge": Vector3(-0.727, -0.653, -0.212), "elbow": Vector3(0.635, -0.660, -0.939)},
			{"t": 0.80, "grip": Vector3(-0.147, -0.414, -1.403), "axis": Vector3(-0.477, 0.633, -0.610), "edge": Vector3(-0.668, -0.712, -0.217), "elbow": Vector3(0.610, -0.667, -0.937)},
			{"t": 0.84, "grip": Vector3(-0.163, -0.404, -1.379), "axis": Vector3(-0.576, 0.617, -0.537), "edge": Vector3(-0.606, -0.763, -0.227), "elbow": Vector3(0.604, -0.657, -0.933)},
			{"t": 0.88, "grip": Vector3(-0.169, -0.385, -1.348), "axis": Vector3(-0.676, 0.583, -0.449), "edge": Vector3(-0.529, -0.810, -0.255), "elbow": Vector3(0.608, -0.641, -0.929)},
			{"t": 0.92, "grip": Vector3(-0.170, -0.365, -1.316), "axis": Vector3(-0.759, 0.536, -0.369), "edge": Vector3(-0.451, -0.842, -0.295), "elbow": Vector3(0.617, -0.622, -0.924)},
			{"t": 0.96, "grip": Vector3(-0.169, -0.349, -1.291), "axis": Vector3(-0.813, 0.491, -0.313), "edge": Vector3(-0.391, -0.859, -0.331), "elbow": Vector3(0.627, -0.607, -0.921)},
			{"t": 1.00, "grip": Vector3(-0.167, -0.342, -1.281), "axis": Vector3(-0.832, 0.471, -0.292), "edge": Vector3(-0.367, -0.863, -0.347), "elbow": Vector3(0.631, -0.601, -0.919)},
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
		"track": {"cock": 0.20, "strike": 0.70, "hit": 0.61},
		"track3d": [   # authored in tools/models/swings/swings.py: camera-space grip, haft, edge, elbow
			{"t": 0.00, "grip": Vector3(0.416, -0.323, -1.350), "axis": Vector3(-0.208, 0.928, -0.309), "edge": Vector3(-0.429, -0.370, -0.824), "elbow": Vector3(1.098, -0.800, -0.945)},
			{"t": 0.04, "grip": Vector3(0.401, -0.302, -1.323), "axis": Vector3(-0.232, 0.947, -0.222), "edge": Vector3(-0.455, -0.307, -0.836), "elbow": Vector3(1.085, -0.797, -0.948)},
			{"t": 0.08, "grip": Vector3(0.369, -0.252, -1.259), "axis": Vector3(-0.278, 0.961, -0.008), "edge": Vector3(-0.515, -0.156, -0.843), "elbow": Vector3(1.053, -0.787, -0.954)},
			{"t": 0.12, "grip": Vector3(0.340, -0.191, -1.180), "axis": Vector3(-0.312, 0.918, 0.245), "edge": Vector3(-0.577, 0.022, -0.816), "elbow": Vector3(1.010, -0.773, -0.960)},
			{"t": 0.16, "grip": Vector3(0.321, -0.133, -1.113), "axis": Vector3(-0.327, 0.835, 0.443), "edge": Vector3(-0.612, 0.170, -0.772), "elbow": Vector3(0.965, -0.758, -0.964)},
			{"t": 0.20, "grip": Vector3(0.310, -0.088, -1.081), "axis": Vector3(-0.328, 0.783, 0.528), "edge": Vector3(-0.608, 0.253, -0.753), "elbow": Vector3(0.929, -0.744, -0.965)},
			{"t": 0.24, "grip": Vector3(0.305, -0.051, -1.086), "axis": Vector3(-0.309, 0.797, 0.518), "edge": Vector3(-0.563, 0.286, -0.775), "elbow": Vector3(0.899, -0.729, -0.965)},
			{"t": 0.28, "grip": Vector3(0.303, -0.013, -1.112), "axis": Vector3(-0.268, 0.845, 0.463), "edge": Vector3(-0.491, 0.294, -0.820), "elbow": Vector3(0.866, -0.715, -0.964)},
			{"t": 0.32, "grip": Vector3(0.301, 0.019, -1.151), "axis": Vector3(-0.208, 0.904, 0.375), "edge": Vector3(-0.407, 0.268, -0.873), "elbow": Vector3(0.836, -0.699, -0.961)},
			{"t": 0.36, "grip": Vector3(0.297, 0.043, -1.194), "axis": Vector3(-0.139, 0.954, 0.266), "edge": Vector3(-0.326, 0.210, -0.922), "elbow": Vector3(0.809, -0.683, -0.957)},
			{"t": 0.40, "grip": Vector3(0.289, 0.057, -1.233), "axis": Vector3(-0.074, 0.985, 0.155), "edge": Vector3(-0.262, 0.130, -0.956), "elbow": Vector3(0.788, -0.667, -0.953)},
			{"t": 0.44, "grip": Vector3(0.275, 0.061, -1.259), "axis": Vector3(-0.034, 0.998, 0.058), "edge": Vector3(-0.225, 0.049, -0.973), "elbow": Vector3(0.777, -0.650, -0.948)},
			{"t": 0.45, "grip": Vector3(0.270, 0.061, -1.263), "axis": Vector3(-0.030, 0.999, 0.038), "edge": Vector3(-0.221, 0.030, -0.975), "elbow": Vector3(0.776, -0.646, -0.946)},
			{"t": 0.48, "grip": Vector3(0.247, 0.052, -1.266), "axis": Vector3(-0.045, 0.999, -0.023), "edge": Vector3(-0.225, -0.032, -0.974), "elbow": Vector3(0.783, -0.630, -0.941)},
			{"t": 0.52, "grip": Vector3(0.206, 0.014, -1.263), "axis": Vector3(-0.124, 0.985, -0.116), "edge": Vector3(-0.251, -0.145, -0.957), "elbow": Vector3(0.813, -0.604, -0.933)},
			{"t": 0.56, "grip": Vector3(0.170, -0.053, -1.267), "axis": Vector3(-0.229, 0.947, -0.225), "edge": Vector3(-0.264, -0.283, -0.922), "elbow": Vector3(0.852, -0.579, -0.923)},
			{"t": 0.60, "grip": Vector3(0.152, -0.126, -1.279), "axis": Vector3(-0.314, 0.891, -0.328), "edge": Vector3(-0.254, -0.411, -0.876), "elbow": Vector3(0.884, -0.566, -0.915)},
			{"t": 0.62, "grip": Vector3(0.149, -0.154, -1.286), "axis": Vector3(-0.336, 0.869, -0.364), "edge": Vector3(-0.248, -0.454, -0.856), "elbow": Vector3(0.893, -0.565, -0.915)},
			{"t": 0.64, "grip": Vector3(0.146, -0.176, -1.292), "axis": Vector3(-0.348, 0.851, -0.393), "edge": Vector3(-0.244, -0.487, -0.839), "elbow": Vector3(0.898, -0.568, -0.915)},
			{"t": 0.68, "grip": Vector3(0.142, -0.224, -1.305), "axis": Vector3(-0.368, 0.815, -0.447), "edge": Vector3(-0.240, -0.548, -0.801), "elbow": Vector3(0.908, -0.580, -0.919)},
			{"t": 0.72, "grip": Vector3(0.139, -0.273, -1.316), "axis": Vector3(-0.385, 0.778, -0.497), "edge": Vector3(-0.240, -0.604, -0.760), "elbow": Vector3(0.916, -0.596, -0.924)},
			{"t": 0.76, "grip": Vector3(0.136, -0.321, -1.326), "axis": Vector3(-0.398, 0.742, -0.540), "edge": Vector3(-0.242, -0.652, -0.718), "elbow": Vector3(0.922, -0.616, -0.930)},
			{"t": 0.80, "grip": Vector3(0.133, -0.367, -1.333), "axis": Vector3(-0.408, 0.708, -0.576), "edge": Vector3(-0.247, -0.694, -0.677), "elbow": Vector3(0.927, -0.638, -0.937)},
			{"t": 0.84, "grip": Vector3(0.130, -0.408, -1.339), "axis": Vector3(-0.417, 0.678, -0.606), "edge": Vector3(-0.254, -0.727, -0.638), "elbow": Vector3(0.931, -0.660, -0.943)},
			{"t": 0.88, "grip": Vector3(0.127, -0.442, -1.342), "axis": Vector3(-0.424, 0.652, -0.629), "edge": Vector3(-0.261, -0.752, -0.605), "elbow": Vector3(0.934, -0.680, -0.949)},
			{"t": 0.92, "grip": Vector3(0.125, -0.469, -1.344), "axis": Vector3(-0.428, 0.633, -0.645), "edge": Vector3(-0.268, -0.770, -0.579), "elbow": Vector3(0.936, -0.697, -0.953)},
			{"t": 0.96, "grip": Vector3(0.123, -0.486, -1.345), "axis": Vector3(-0.431, 0.621, -0.654), "edge": Vector3(-0.273, -0.781, -0.562), "elbow": Vector3(0.937, -0.708, -0.956)},
			{"t": 1.00, "grip": Vector3(0.122, -0.492, -1.345), "axis": Vector3(-0.432, 0.617, -0.657), "edge": Vector3(-0.275, -0.785, -0.556), "elbow": Vector3(0.937, -0.712, -0.957)},
		],
	},
	"cross": {  # raised high left, spiked down across onto the crosshair (pick step 2)
		"from": Vector2(-14, 45), "to": Vector2(2, -40), "width": 10.0,
		"wind": [Vector2(-200, -100), -20.0, 1.1, 1.0, 10.0, 0.0, 1.0],
		"strike": [Vector2(-130, 40), -70.0, 1.02, 1.0, 38.0, 0.0, 1.0],
		"follow": [Vector2(-125, 66), -78.0, 0.98, 1.0, 38.0, 0.0, 1.0],
		"mirror": "", "whoosh": "whoosh_heavy",
		"track": {"cock": 0.28, "strike": 0.72, "hit": 0.56, "back": 1},
		"track3d": [   # authored in tools/models/swings/swings.py: camera-space grip, haft, edge, elbow
			{"t": 0.00, "grip": Vector3(0.122, -0.492, -1.345), "axis": Vector3(-0.432, 0.617, -0.657), "edge": Vector3(-0.275, -0.785, -0.556), "elbow": Vector3(0.937, -0.712, -0.957)},
			{"t": 0.04, "grip": Vector3(0.095, -0.470, -1.335), "axis": Vector3(-0.435, 0.607, -0.665), "edge": Vector3(-0.273, -0.793, -0.545), "elbow": Vector3(0.912, -0.696, -0.956)},
			{"t": 0.08, "grip": Vector3(0.034, -0.414, -1.307), "axis": Vector3(-0.449, 0.593, -0.668), "edge": Vector3(-0.282, -0.804, -0.523), "elbow": Vector3(0.856, -0.657, -0.949)},
			{"t": 0.12, "grip": Vector3(-0.028, -0.342, -1.265), "axis": Vector3(-0.485, 0.600, -0.636), "edge": Vector3(-0.324, -0.799, -0.507), "elbow": Vector3(0.797, -0.607, -0.934)},
			{"t": 0.14, "grip": Vector3(-0.050, -0.306, -1.242), "axis": Vector3(-0.511, 0.619, -0.596), "edge": Vector3(-0.362, -0.784, -0.504), "elbow": Vector3(0.776, -0.582, -0.924)},
			{"t": 0.16, "grip": Vector3(-0.066, -0.266, -1.214), "axis": Vector3(-0.545, 0.657, -0.521), "edge": Vector3(-0.423, -0.752, -0.505), "elbow": Vector3(0.759, -0.553, -0.913)},
			{"t": 0.20, "grip": Vector3(-0.088, -0.170, -1.138), "axis": Vector3(-0.603, 0.752, -0.265), "edge": Vector3(-0.594, -0.646, -0.480), "elbow": Vector3(0.733, -0.480, -0.880)},
			{"t": 0.24, "grip": Vector3(-0.100, -0.079, -1.062), "axis": Vector3(-0.586, 0.810, 0.014), "edge": Vector3(-0.752, -0.538, -0.381), "elbow": Vector3(0.712, -0.413, -0.843)},
			{"t": 0.28, "grip": Vector3(-0.108, -0.017, -1.022), "axis": Vector3(-0.524, 0.839, 0.146), "edge": Vector3(-0.837, -0.475, -0.274), "elbow": Vector3(0.691, -0.376, -0.819)},
			{"t": 0.32, "grip": Vector3(-0.115, 0.014, -1.034), "axis": Vector3(-0.490, 0.867, 0.087), "edge": Vector3(-0.857, -0.461, -0.232), "elbow": Vector3(0.667, -0.369, -0.812)},
			{"t": 0.36, "grip": Vector3(-0.121, 0.027, -1.077), "axis": Vector3(-0.476, 0.876, -0.074), "edge": Vector3(-0.849, -0.480, -0.220), "elbow": Vector3(0.641, -0.377, -0.813)},
			{"t": 0.40, "grip": Vector3(-0.125, 0.024, -1.131), "axis": Vector3(-0.454, 0.850, -0.269), "edge": Vector3(-0.840, -0.509, -0.191), "elbow": Vector3(0.614, -0.400, -0.823)},
			{"t": 0.44, "grip": Vector3(-0.131, 0.005, -1.176), "axis": Vector3(-0.418, 0.800, -0.431), "edge": Vector3(-0.851, -0.511, -0.123), "elbow": Vector3(0.587, -0.442, -0.841)},
			{"t": 0.46, "grip": Vector3(-0.136, -0.009, -1.190), "axis": Vector3(-0.395, 0.780, -0.484), "edge": Vector3(-0.869, -0.488, -0.077), "elbow": Vector3(0.573, -0.471, -0.853)},
			{"t": 0.48, "grip": Vector3(-0.139, -0.028, -1.200), "axis": Vector3(-0.363, 0.770, -0.525), "edge": Vector3(-0.899, -0.438, -0.022), "elbow": Vector3(0.560, -0.511, -0.869)},
			{"t": 0.52, "grip": Vector3(-0.123, -0.082, -1.222), "axis": Vector3(-0.257, 0.752, -0.607), "edge": Vector3(-0.963, -0.253, 0.094), "elbow": Vector3(0.537, -0.634, -0.912)},
			{"t": 0.56, "grip": Vector3(-0.062, -0.141, -1.253), "axis": Vector3(-0.109, 0.713, -0.692), "edge": Vector3(-0.988, 0.001, 0.157), "elbow": Vector3(0.517, -0.779, -0.945)},
			{"t": 0.60, "grip": Vector3(0.017, -0.193, -1.285), "axis": Vector3(0.032, 0.651, -0.758), "edge": Vector3(-0.963, 0.223, 0.151), "elbow": Vector3(0.495, -0.901, -0.956)},
			{"t": 0.62, "grip": Vector3(0.043, -0.210, -1.293), "axis": Vector3(0.079, 0.628, -0.775), "edge": Vector3(-0.947, 0.290, 0.139), "elbow": Vector3(0.482, -0.939, -0.956)},
			{"t": 0.64, "grip": Vector3(0.059, -0.220, -1.295), "axis": Vector3(0.112, 0.611, -0.783), "edge": Vector3(-0.933, 0.335, 0.129), "elbow": Vector3(0.466, -0.966, -0.952)},
			{"t": 0.68, "grip": Vector3(0.089, -0.240, -1.295), "axis": Vector3(0.179, 0.580, -0.795), "edge": Vector3(-0.903, 0.417, 0.101), "elbow": Vector3(0.430, -1.015, -0.941)},
			{"t": 0.72, "grip": Vector3(0.117, -0.261, -1.292), "axis": Vector3(0.247, 0.548, -0.799), "edge": Vector3(-0.872, 0.486, 0.064), "elbow": Vector3(0.388, -1.057, -0.926)},
			{"t": 0.76, "grip": Vector3(0.142, -0.285, -1.288), "axis": Vector3(0.314, 0.515, -0.798), "edge": Vector3(-0.840, 0.543, 0.019), "elbow": Vector3(0.346, -1.094, -0.907)},
			{"t": 0.80, "grip": Vector3(0.165, -0.310, -1.285), "axis": Vector3(0.378, 0.479, -0.792), "edge": Vector3(-0.809, 0.587, -0.031), "elbow": Vector3(0.303, -1.124, -0.885)},
			{"t": 0.84, "grip": Vector3(0.183, -0.335, -1.281), "axis": Vector3(0.435, 0.444, -0.783), "edge": Vector3(-0.781, 0.618, -0.083), "elbow": Vector3(0.265, -1.149, -0.864)},
			{"t": 0.88, "grip": Vector3(0.196, -0.360, -1.278), "axis": Vector3(0.482, 0.413, -0.773), "edge": Vector3(-0.758, 0.639, -0.131), "elbow": Vector3(0.231, -1.168, -0.843)},
			{"t": 0.92, "grip": Vector3(0.206, -0.380, -1.275), "axis": Vector3(0.517, 0.387, -0.764), "edge": Vector3(-0.740, 0.651, -0.171), "elbow": Vector3(0.205, -1.182, -0.826)},
			{"t": 0.96, "grip": Vector3(0.211, -0.393, -1.273), "axis": Vector3(0.539, 0.370, -0.756), "edge": Vector3(-0.728, 0.656, -0.198), "elbow": Vector3(0.188, -1.190, -0.814)},
			{"t": 1.00, "grip": Vector3(0.212, -0.398, -1.272), "axis": Vector3(0.547, 0.365, -0.754), "edge": Vector3(-0.724, 0.657, -0.208), "elbow": Vector3(0.181, -1.192, -0.810)},
		],
	},
	"pry": {    # pick finisher: drawn back, then a spear-style stab straight out with the top spike
		"from": Vector2(-10, -30), "to": Vector2(20, 40), "width": 14.0,
		"wind": [Vector2(-120, 30), -40.0, 1.04, 1.0],
		"strike": [Vector2(0, -80), 50.0, 1.04, 1.0],
		"follow": [Vector2(20, -90), 60.0, 1.0, 1.0],
		"mirror": "", "whoosh": "whoosh_lr",
		"track": {"cock": 0.30, "strike": 0.70, "hit": 0.62, "top": 1},
		"track3d": [   # authored in tools/models/swings/swings.py: camera-space grip, haft, edge, elbow
			{"t": 0.00, "grip": Vector3(0.212, -0.398, -1.272), "axis": Vector3(0.547, 0.365, -0.754), "edge": Vector3(-0.724, 0.657, -0.208), "elbow": Vector3(0.181, -1.192, -0.810)},
			{"t": 0.04, "grip": Vector3(0.206, -0.396, -1.256), "axis": Vector3(0.532, 0.365, -0.764), "edge": Vector3(-0.732, 0.652, -0.199), "elbow": Vector3(0.172, -1.197, -0.804)},
			{"t": 0.08, "grip": Vector3(0.191, -0.392, -1.213), "axis": Vector3(0.492, 0.365, -0.790), "edge": Vector3(-0.751, 0.638, -0.173), "elbow": Vector3(0.148, -1.209, -0.786)},
			{"t": 0.12, "grip": Vector3(0.172, -0.388, -1.151), "axis": Vector3(0.432, 0.367, -0.824), "edge": Vector3(-0.776, 0.616, -0.133), "elbow": Vector3(0.115, -1.224, -0.759)},
			{"t": 0.16, "grip": Vector3(0.155, -0.385, -1.080), "axis": Vector3(0.358, 0.368, -0.858), "edge": Vector3(-0.803, 0.590, -0.082), "elbow": Vector3(0.077, -1.241, -0.727)},
			{"t": 0.20, "grip": Vector3(0.141, -0.383, -1.008), "axis": Vector3(0.278, 0.369, -0.887), "edge": Vector3(-0.826, 0.563, -0.025), "elbow": Vector3(0.040, -1.255, -0.693)},
			{"t": 0.24, "grip": Vector3(0.131, -0.383, -0.947), "axis": Vector3(0.203, 0.368, -0.908), "edge": Vector3(-0.842, 0.538, 0.030), "elbow": Vector3(0.007, -1.264, -0.661)},
			{"t": 0.28, "grip": Vector3(0.126, -0.380, -0.906), "axis": Vector3(0.142, 0.364, -0.921), "edge": Vector3(-0.850, 0.521, 0.075), "elbow": Vector3(-0.019, -1.264, -0.636)},
			{"t": 0.30, "grip": Vector3(0.124, -0.376, -0.897), "axis": Vector3(0.120, 0.360, -0.925), "edge": Vector3(-0.851, 0.517, 0.091), "elbow": Vector3(-0.028, -1.261, -0.628)},
			{"t": 0.32, "grip": Vector3(0.130, -0.371, -0.900), "axis": Vector3(0.111, 0.355, -0.928), "edge": Vector3(-0.850, 0.518, 0.097), "elbow": Vector3(-0.029, -1.254, -0.629)},
			{"t": 0.36, "grip": Vector3(0.140, -0.356, -0.920), "axis": Vector3(0.101, 0.339, -0.935), "edge": Vector3(-0.841, 0.531, 0.102), "elbow": Vector3(-0.033, -1.231, -0.633)},
			{"t": 0.40, "grip": Vector3(0.143, -0.337, -0.954), "axis": Vector3(0.096, 0.319, -0.943), "edge": Vector3(-0.825, 0.555, 0.104), "elbow": Vector3(-0.037, -1.200, -0.637)},
			{"t": 0.44, "grip": Vector3(0.140, -0.314, -0.996), "axis": Vector3(0.091, 0.294, -0.951), "edge": Vector3(-0.804, 0.585, 0.104), "elbow": Vector3(-0.041, -1.161, -0.641)},
			{"t": 0.48, "grip": Vector3(0.130, -0.291, -1.042), "axis": Vector3(0.083, 0.269, -0.960), "edge": Vector3(-0.781, 0.615, 0.105), "elbow": Vector3(-0.044, -1.119, -0.644)},
			{"t": 0.52, "grip": Vector3(0.112, -0.267, -1.085), "axis": Vector3(0.067, 0.244, -0.968), "edge": Vector3(-0.760, 0.641, 0.109), "elbow": Vector3(-0.047, -1.076, -0.647)},
			{"t": 0.55, "grip": Vector3(0.095, -0.249, -1.115), "axis": Vector3(0.047, 0.228, -0.973), "edge": Vector3(-0.747, 0.655, 0.117), "elbow": Vector3(-0.048, -1.044, -0.648)},
			{"t": 0.56, "grip": Vector3(0.093, -0.243, -1.128), "axis": Vector3(0.043, 0.222, -0.974), "edge": Vector3(-0.744, 0.658, 0.117), "elbow": Vector3(-0.045, -1.033, -0.652)},
			{"t": 0.60, "grip": Vector3(0.085, -0.216, -1.200), "axis": Vector3(0.026, 0.190, -0.981), "edge": Vector3(-0.730, 0.674, 0.111), "elbow": Vector3(-0.020, -0.978, -0.676)},
			{"t": 0.64, "grip": Vector3(0.079, -0.188, -1.279), "axis": Vector3(0.010, 0.158, -0.987), "edge": Vector3(-0.723, 0.684, 0.102), "elbow": Vector3(0.018, -0.918, -0.707)},
			{"t": 0.68, "grip": Vector3(0.075, -0.163, -1.336), "axis": Vector3(-0.004, 0.142, -0.990), "edge": Vector3(-0.729, 0.677, 0.100), "elbow": Vector3(0.061, -0.871, -0.737)},
			{"t": 0.70, "grip": Vector3(0.074, -0.151, -1.351), "axis": Vector3(-0.009, 0.144, -0.989), "edge": Vector3(-0.740, 0.664, 0.104), "elbow": Vector3(0.081, -0.858, -0.750)},
			{"t": 0.72, "grip": Vector3(0.073, -0.140, -1.360), "axis": Vector3(-0.012, 0.153, -0.988), "edge": Vector3(-0.756, 0.645, 0.109), "elbow": Vector3(0.100, -0.850, -0.763)},
			{"t": 0.76, "grip": Vector3(0.071, -0.121, -1.374), "axis": Vector3(-0.017, 0.174, -0.985), "edge": Vector3(-0.800, 0.589, 0.118), "elbow": Vector3(0.146, -0.841, -0.793)},
			{"t": 0.80, "grip": Vector3(0.068, -0.111, -1.388), "axis": Vector3(-0.021, 0.194, -0.981), "edge": Vector3(-0.849, 0.514, 0.120), "elbow": Vector3(0.196, -0.837, -0.824)},
			{"t": 0.84, "grip": Vector3(0.065, -0.113, -1.404), "axis": Vector3(-0.022, 0.209, -0.978), "edge": Vector3(-0.897, 0.428, 0.112), "elbow": Vector3(0.248, -0.838, -0.853)},
			{"t": 0.88, "grip": Vector3(0.063, -0.125, -1.421), "axis": Vector3(-0.022, 0.216, -0.976), "edge": Vector3(-0.935, 0.340, 0.097), "elbow": Vector3(0.297, -0.841, -0.878)},
			{"t": 0.92, "grip": Vector3(0.062, -0.143, -1.438), "axis": Vector3(-0.021, 0.216, -0.976), "edge": Vector3(-0.962, 0.263, 0.079), "elbow": Vector3(0.338, -0.845, -0.897)},
			{"t": 0.96, "grip": Vector3(0.062, -0.159, -1.451), "axis": Vector3(-0.019, 0.214, -0.977), "edge": Vector3(-0.976, 0.207, 0.065), "elbow": Vector3(0.367, -0.849, -0.909)},
			{"t": 1.00, "grip": Vector3(0.062, -0.166, -1.456), "axis": Vector3(-0.018, 0.213, -0.977), "edge": Vector3(-0.981, 0.186, 0.059), "elbow": Vector3(0.377, -0.851, -0.913)},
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
			{"t": 0.00, "grip": Vector3(-0.167, -0.342, -1.281), "axis": Vector3(-0.832, 0.471, -0.292), "edge": Vector3(-0.367, -0.863, -0.347), "elbow": Vector3(0.631, -0.601, -0.919)},
			{"t": 0.04, "grip": Vector3(-0.152, -0.315, -1.282), "axis": Vector3(-0.796, 0.536, -0.282), "edge": Vector3(-0.420, -0.824, -0.381), "elbow": Vector3(0.642, -0.590, -0.917)},
			{"t": 0.08, "grip": Vector3(-0.112, -0.243, -1.281), "axis": Vector3(-0.686, 0.687, -0.240), "edge": Vector3(-0.538, -0.702, -0.467), "elbow": Vector3(0.670, -0.560, -0.909)},
			{"t": 0.12, "grip": Vector3(-0.056, -0.145, -1.276), "axis": Vector3(-0.509, 0.847, -0.151), "edge": Vector3(-0.650, -0.493, -0.577), "elbow": Vector3(0.705, -0.518, -0.895)},
			{"t": 0.16, "grip": Vector3(0.008, -0.037, -1.262), "axis": Vector3(-0.300, 0.954, -0.016), "edge": Vector3(-0.700, -0.232, -0.675), "elbow": Vector3(0.741, -0.473, -0.877)},
			{"t": 0.20, "grip": Vector3(0.067, 0.061, -1.244), "axis": Vector3(-0.114, 0.985, 0.128), "edge": Vector3(-0.678, 0.017, -0.735), "elbow": Vector3(0.768, -0.431, -0.856)},
			{"t": 0.24, "grip": Vector3(0.109, 0.135, -1.229), "axis": Vector3(0.009, 0.973, 0.232), "edge": Vector3(-0.623, 0.187, -0.759), "elbow": Vector3(0.779, -0.398, -0.838)},
			{"t": 0.25, "grip": Vector3(0.115, 0.148, -1.227), "axis": Vector3(0.027, 0.969, 0.247), "edge": Vector3(-0.611, 0.211, -0.763), "elbow": Vector3(0.779, -0.391, -0.834)},
			{"t": 0.28, "grip": Vector3(0.124, 0.184, -1.225), "axis": Vector3(0.058, 0.961, 0.270), "edge": Vector3(-0.584, 0.252, -0.772), "elbow": Vector3(0.769, -0.373, -0.823)},
			{"t": 0.32, "grip": Vector3(0.121, 0.228, -1.226), "axis": Vector3(0.060, 0.962, 0.265), "edge": Vector3(-0.564, 0.252, -0.787), "elbow": Vector3(0.737, -0.347, -0.805)},
			{"t": 0.36, "grip": Vector3(0.108, 0.261, -1.231), "axis": Vector3(0.039, 0.974, 0.222), "edge": Vector3(-0.560, 0.206, -0.803), "elbow": Vector3(0.695, -0.325, -0.786)},
			{"t": 0.40, "grip": Vector3(0.091, 0.277, -1.243), "axis": Vector3(0.012, 0.989, 0.149), "edge": Vector3(-0.567, 0.129, -0.814), "elbow": Vector3(0.653, -0.311, -0.771)},
			{"t": 0.44, "grip": Vector3(0.075, 0.269, -1.264), "axis": Vector3(-0.006, 0.999, 0.054), "edge": Vector3(-0.581, 0.040, -0.813), "elbow": Vector3(0.621, -0.311, -0.766)},
			{"t": 0.47, "grip": Vector3(0.065, 0.243, -1.288), "axis": Vector3(-0.005, 1.000, -0.026), "edge": Vector3(-0.596, -0.024, -0.803), "elbow": Vector3(0.608, -0.322, -0.771)},
			{"t": 0.48, "grip": Vector3(0.062, 0.228, -1.299), "axis": Vector3(-0.001, 0.998, -0.056), "edge": Vector3(-0.602, -0.046, -0.797), "elbow": Vector3(0.606, -0.330, -0.776)},
			{"t": 0.52, "grip": Vector3(0.048, 0.123, -1.363), "axis": Vector3(0.013, 0.974, -0.226), "edge": Vector3(-0.641, -0.166, -0.750), "elbow": Vector3(0.610, -0.385, -0.813)},
			{"t": 0.56, "grip": Vector3(0.036, -0.033, -1.439), "axis": Vector3(0.021, 0.898, -0.439), "edge": Vector3(-0.689, -0.305, -0.657), "elbow": Vector3(0.628, -0.468, -0.862)},
			{"t": 0.60, "grip": Vector3(0.032, -0.202, -1.501), "axis": Vector3(0.020, 0.769, -0.639), "edge": Vector3(-0.737, -0.421, -0.529), "elbow": Vector3(0.658, -0.559, -0.907)},
			{"t": 0.64, "grip": Vector3(0.032, -0.343, -1.533), "axis": Vector3(0.016, 0.625, -0.781), "edge": Vector3(-0.777, -0.483, -0.403), "elbow": Vector3(0.688, -0.636, -0.938)},
			{"t": 0.66, "grip": Vector3(0.032, -0.388, -1.537), "axis": Vector3(0.017, 0.569, -0.822), "edge": Vector3(-0.794, -0.493, -0.357), "elbow": Vector3(0.701, -0.660, -0.947)},
			{"t": 0.68, "grip": Vector3(0.032, -0.416, -1.536), "axis": Vector3(0.021, 0.532, -0.846), "edge": Vector3(-0.812, -0.484, -0.325), "elbow": Vector3(0.712, -0.678, -0.953)},
			{"t": 0.72, "grip": Vector3(0.032, -0.466, -1.524), "axis": Vector3(0.031, 0.454, -0.891), "edge": Vector3(-0.847, -0.461, -0.264), "elbow": Vector3(0.737, -0.709, -0.963)},
			{"t": 0.76, "grip": Vector3(0.031, -0.506, -1.504), "axis": Vector3(0.040, 0.370, -0.928), "edge": Vector3(-0.877, -0.433, -0.210), "elbow": Vector3(0.764, -0.735, -0.970)},
			{"t": 0.80, "grip": Vector3(0.032, -0.539, -1.478), "axis": Vector3(0.047, 0.284, -0.958), "edge": Vector3(-0.899, -0.405, -0.164), "elbow": Vector3(0.791, -0.755, -0.975)},
			{"t": 0.84, "grip": Vector3(0.034, -0.564, -1.449), "axis": Vector3(0.050, 0.200, -0.978), "edge": Vector3(-0.915, -0.383, -0.125), "elbow": Vector3(0.817, -0.771, -0.978)},
			{"t": 0.88, "grip": Vector3(0.037, -0.583, -1.420), "axis": Vector3(0.051, 0.125, -0.991), "edge": Vector3(-0.926, -0.366, -0.094), "elbow": Vector3(0.840, -0.782, -0.979)},
			{"t": 0.92, "grip": Vector3(0.040, -0.596, -1.395), "axis": Vector3(0.051, 0.065, -0.997), "edge": Vector3(-0.932, -0.355, -0.071), "elbow": Vector3(0.858, -0.790, -0.980)},
			{"t": 0.96, "grip": Vector3(0.042, -0.604, -1.377), "axis": Vector3(0.051, 0.025, -0.998), "edge": Vector3(-0.935, -0.350, -0.056), "elbow": Vector3(0.870, -0.794, -0.980)},
			{"t": 1.00, "grip": Vector3(0.043, -0.607, -1.371), "axis": Vector3(0.051, 0.011, -0.999), "edge": Vector3(-0.936, -0.348, -0.051), "elbow": Vector3(0.874, -0.795, -0.980)},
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
