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
		"track3d": [   # authored in tools/models/swings/swings.py: camera-space grip, haft, edge, elbow; joints (ArmRig)
			{"t": 0.00, "grip": Vector3(0.416, -0.323, -1.350), "axis": Vector3(-0.208, 0.928, -0.309), "edge": Vector3(-0.940, -0.102, 0.325), "elbow": Vector3(1.098, -0.800, -0.945), "q": [-14.59, 9.57, 59.33, 69.16, 0.00, 0.00, 0.00]},
			{"t": 0.04, "grip": Vector3(0.413, -0.303, -1.349), "axis": Vector3(-0.162, 0.939, -0.303), "edge": Vector3(-0.966, -0.089, 0.243), "elbow": Vector3(1.097, -0.780, -0.942), "q": [-14.60, 10.56, 59.74, 68.76, 1.91, -3.93, -1.81]},
			{"t": 0.08, "grip": Vector3(0.406, -0.252, -1.346), "axis": Vector3(-0.048, 0.966, -0.252), "edge": Vector3(-0.999, -0.043, 0.028), "elbow": Vector3(1.094, -0.728, -0.931), "q": [-14.59, 13.11, 60.86, 67.67, 6.79, -13.90, -6.34]},
			{"t": 0.12, "grip": Vector3(0.399, -0.180, -1.340), "axis": Vector3(0.084, 0.991, -0.109), "edge": Vector3(-0.967, 0.054, -0.249), "elbow": Vector3(1.088, -0.657, -0.913), "q": [-14.49, 16.60, 62.46, 66.04, 13.36, -27.20, -12.26]},
			{"t": 0.16, "grip": Vector3(0.393, -0.102, -1.330), "axis": Vector3(0.168, 0.979, 0.116), "edge": Vector3(-0.848, 0.203, -0.490), "elbow": Vector3(1.077, -0.582, -0.890), "q": [-14.24, 20.40, 64.35, 64.02, 20.37, -41.13, -18.24]},
			{"t": 0.20, "grip": Vector3(0.387, -0.030, -1.317), "axis": Vector3(0.178, 0.924, 0.338), "edge": Vector3(-0.691, 0.362, -0.625), "elbow": Vector3(1.061, -0.514, -0.866), "q": [-13.78, 23.88, 66.33, 61.79, 26.53, -52.96, -22.93]},
			{"t": 0.24, "grip": Vector3(0.378, 0.020, -1.310), "axis": Vector3(0.147, 0.871, 0.469), "edge": Vector3(-0.577, 0.460, -0.674), "elbow": Vector3(1.042, -0.466, -0.847), "q": [-13.03, 26.42, 68.18, 59.49, 30.58, -60.00, -25.00]},
			{"t": 0.28, "grip": Vector3(0.364, 0.052, -1.315), "axis": Vector3(0.104, 0.863, 0.494), "edge": Vector3(-0.555, 0.462, -0.691), "elbow": Vector3(1.017, -0.432, -0.835), "q": [-11.85, 28.22, 70.09, 56.71, 32.27, -60.00, -24.38]},
			{"t": 0.32, "grip": Vector3(0.349, 0.080, -1.328), "axis": Vector3(0.087, 0.876, 0.475), "edge": Vector3(-0.527, 0.445, -0.724), "elbow": Vector3(0.985, -0.403, -0.824), "q": [-10.25, 29.84, 72.27, 53.24, 32.57, -60.00, -22.12]},
			{"t": 0.36, "grip": Vector3(0.333, 0.101, -1.345), "axis": Vector3(0.073, 0.908, 0.413), "edge": Vector3(-0.527, 0.387, -0.757), "elbow": Vector3(0.951, -0.379, -0.816), "q": [-8.44, 31.15, 74.54, 49.55, 32.02, -57.62, -18.58]},
			{"t": 0.40, "grip": Vector3(0.316, 0.111, -1.363), "axis": Vector3(0.054, 0.946, 0.318), "edge": Vector3(-0.550, 0.294, -0.782), "elbow": Vector3(0.917, -0.364, -0.811), "q": [-6.61, 32.00, 76.70, 46.11, 31.18, -53.26, -14.11]},
			{"t": 0.44, "grip": Vector3(0.299, 0.107, -1.383), "axis": Vector3(0.029, 0.978, 0.206), "edge": Vector3(-0.576, 0.185, -0.796), "elbow": Vector3(0.888, -0.359, -0.811), "q": [-4.96, 32.28, 78.58, 43.38, 30.62, -48.68, -9.08]},
			{"t": 0.48, "grip": Vector3(0.281, 0.084, -1.404), "axis": Vector3(-0.002, 0.996, 0.091), "edge": Vector3(-0.594, 0.072, -0.801), "elbow": Vector3(0.865, -0.367, -0.817), "q": [-3.68, 31.84, 80.00, 41.83, 30.87, -44.78, -3.83]},
			{"t": 0.52, "grip": Vector3(0.255, 0.023, -1.428), "axis": Vector3(-0.045, 0.997, -0.061), "edge": Vector3(-0.620, -0.076, -0.781), "elbow": Vector3(0.853, -0.402, -0.839), "q": [-2.93, 29.90, 80.00, 42.34, 32.45, -40.68, 3.16]},
			{"t": 0.56, "grip": Vector3(0.219, -0.091, -1.458), "axis": Vector3(-0.131, 0.957, -0.257), "edge": Vector3(-0.634, -0.280, -0.721), "elbow": Vector3(0.849, -0.466, -0.874), "q": [-2.59, 26.41, 80.00, 44.70, 34.92, -35.59, 12.23]},
			{"t": 0.60, "grip": Vector3(0.185, -0.222, -1.481), "axis": Vector3(-0.230, 0.869, -0.438), "edge": Vector3(-0.616, -0.478, -0.625), "elbow": Vector3(0.848, -0.543, -0.908), "q": [-2.48, 22.40, 80.00, 47.75, 37.46, -30.65, 21.24]},
			{"t": 0.64, "grip": Vector3(0.158, -0.335, -1.493), "axis": Vector3(-0.305, 0.769, -0.562), "edge": Vector3(-0.584, -0.617, -0.528), "elbow": Vector3(0.848, -0.611, -0.934), "q": [-2.41, 18.90, 80.00, 50.32, 39.23, -27.00, 28.07]},
			{"t": 0.66, "grip": Vector3(0.149, -0.374, -1.497), "axis": Vector3(-0.324, 0.733, -0.598), "edge": Vector3(-0.573, -0.655, -0.492), "elbow": Vector3(0.846, -0.636, -0.942), "q": [-2.33, 17.66, 80.00, 51.06, 39.58, -26.00, 30.00]},
			{"t": 0.68, "grip": Vector3(0.142, -0.404, -1.500), "axis": Vector3(-0.340, 0.719, -0.606), "edge": Vector3(-0.575, -0.669, -0.471), "elbow": Vector3(0.845, -0.656, -0.949), "q": [-2.22, 16.65, 80.00, 51.52, 39.61, -25.44, 30.00]},
			{"t": 0.72, "grip": Vector3(0.128, -0.465, -1.507), "axis": Vector3(-0.361, 0.692, -0.625), "edge": Vector3(-0.582, -0.691, -0.429), "elbow": Vector3(0.840, -0.697, -0.960), "q": [-2.00, 14.63, 80.00, 52.33, 39.31, -24.83, 30.00]},
			{"t": 0.76, "grip": Vector3(0.114, -0.524, -1.513), "axis": Vector3(-0.370, 0.667, -0.647), "edge": Vector3(-0.593, -0.705, -0.389), "elbow": Vector3(0.836, -0.737, -0.970), "q": [-1.77, 12.67, 80.00, 52.98, 38.62, -24.78, 30.00]},
			{"t": 0.80, "grip": Vector3(0.103, -0.579, -1.518), "axis": Vector3(-0.370, 0.644, -0.669), "edge": Vector3(-0.607, -0.713, -0.351), "elbow": Vector3(0.832, -0.775, -0.978), "q": [-1.55, 10.82, 80.00, 53.50, 37.67, -25.13, 30.00]},
			{"t": 0.84, "grip": Vector3(0.093, -0.628, -1.522), "axis": Vector3(-0.364, 0.623, -0.692), "edge": Vector3(-0.621, -0.716, -0.319), "elbow": Vector3(0.828, -0.809, -0.984), "q": [-1.34, 9.16, 80.00, 53.89, 36.59, -25.74, 30.00]},
			{"t": 0.88, "grip": Vector3(0.085, -0.670, -1.524), "axis": Vector3(-0.354, 0.605, -0.713), "edge": Vector3(-0.635, -0.716, -0.292), "elbow": Vector3(0.824, -0.838, -0.989), "q": [-1.17, 7.76, 80.00, 54.17, 35.53, -26.47, 30.00]},
			{"t": 0.92, "grip": Vector3(0.079, -0.702, -1.526), "axis": Vector3(-0.344, 0.590, -0.731), "edge": Vector3(-0.646, -0.713, -0.272), "elbow": Vector3(0.821, -0.861, -0.992), "q": [-1.03, 6.67, 80.00, 54.35, 34.60, -27.17, 30.00]},
			{"t": 0.96, "grip": Vector3(0.075, -0.722, -1.527), "axis": Vector3(-0.335, 0.579, -0.743), "edge": Vector3(-0.654, -0.711, -0.259), "elbow": Vector3(0.820, -0.875, -0.993), "q": [-0.94, 5.97, 80.00, 54.45, 33.95, -27.69, 30.00]},
			{"t": 1.00, "grip": Vector3(0.073, -0.730, -1.527), "axis": Vector3(-0.332, 0.576, -0.747), "edge": Vector3(-0.657, -0.710, -0.255), "elbow": Vector3(0.819, -0.880, -0.994), "q": [-0.91, 5.72, 80.00, 54.48, 33.70, -27.90, 30.00]},
		],
	},
	"wide": {   # a very wide forehand (maul haymaker, sickle crescent, spear shaft sweep)
		"from": Vector2(85, 12), "to": Vector2(-85, -8), "width": 18.0,
		"wind": [Vector2(40, -24), 70.0, 1.06, 1.0, 8.0, -20.0, 1.0],
		"strike": [Vector2(-180, -10), -72.0, 1.0, 1.0, 18.0, 0.0, 1.0],
		"follow": [Vector2(-205, 14), -74.0, 0.97, 1.0, 18.0, -10.0, 1.0],
		"mirror": "", "whoosh": "whoosh_rl",
		"track": {"cock": 0.24, "strike": 0.70, "hit": 0.58},
		"track3d": [   # authored in tools/models/swings/swings.py: camera-space grip, haft, edge, elbow; joints (ArmRig)
			{"t": 0.00, "grip": Vector3(0.073, -0.730, -1.527), "axis": Vector3(-0.332, 0.576, -0.747), "edge": Vector3(-0.657, -0.710, -0.255), "elbow": Vector3(0.819, -0.880, -0.994), "q": [-0.91, 5.72, 80.00, 54.48, 33.70, -27.90, 30.00]},
			{"t": 0.04, "grip": Vector3(0.070, -0.689, -1.511), "axis": Vector3(-0.292, 0.648, -0.703), "edge": Vector3(-0.700, -0.646, -0.304), "elbow": Vector3(0.819, -0.887, -0.995), "q": [-0.89, 5.40, 76.27, 55.66, 36.35, -29.88, 28.06]},
			{"t": 0.08, "grip": Vector3(0.081, -0.580, -1.471), "axis": Vector3(-0.156, 0.805, -0.572), "edge": Vector3(-0.787, -0.451, -0.421), "elbow": Vector3(0.818, -0.904, -0.996), "q": [-0.85, 4.58, 66.79, 58.61, 43.11, -34.96, 23.22]},
			{"t": 0.12, "grip": Vector3(0.138, -0.435, -1.418), "axis": Vector3(0.087, 0.928, -0.361), "edge": Vector3(-0.823, -0.137, -0.551), "elbow": Vector3(0.816, -0.927, -0.998), "q": [-0.77, 3.49, 54.07, 62.48, 52.16, -41.83, 16.92]},
			{"t": 0.16, "grip": Vector3(0.248, -0.295, -1.367), "axis": Vector3(0.368, 0.924, -0.108), "edge": Vector3(-0.733, 0.216, -0.645), "elbow": Vector3(0.814, -0.950, -0.999), "q": [-0.66, 2.38, 40.67, 66.42, 61.69, -49.16, 10.61]},
			{"t": 0.20, "grip": Vector3(0.381, -0.198, -1.328), "axis": Vector3(0.578, 0.808, 0.116), "edge": Vector3(-0.542, 0.486, -0.685), "elbow": Vector3(0.811, -0.969, -1.000), "q": [-0.50, 1.47, 29.11, 69.55, 69.91, -55.66, 5.75]},
			{"t": 0.24, "grip": Vector3(0.476, -0.153, -1.309), "axis": Vector3(0.680, 0.694, 0.237), "edge": Vector3(-0.379, 0.609, -0.697), "elbow": Vector3(0.806, -0.979, -1.000), "q": [-0.31, 0.99, 21.94, 71.04, 75.00, -60.00, 3.77]},
			{"t": 0.28, "grip": Vector3(0.506, -0.146, -1.319), "axis": Vector3(0.719, 0.667, 0.194), "edge": Vector3(-0.365, 0.601, -0.711), "elbow": Vector3(0.800, -0.982, -1.000), "q": [-0.02, 0.87, 19.38, 70.42, 75.00, -60.00, 5.77]},
			{"t": 0.32, "grip": Vector3(0.495, -0.160, -1.351), "axis": Vector3(0.734, 0.674, 0.091), "edge": Vector3(-0.397, 0.532, -0.748), "elbow": Vector3(0.793, -0.981, -1.000), "q": [0.35, 0.92, 19.63, 68.28, 75.00, -60.00, 10.80]},
			{"t": 0.36, "grip": Vector3(0.454, -0.185, -1.390), "axis": Vector3(0.721, 0.692, -0.040), "edge": Vector3(-0.452, 0.425, -0.785), "elbow": Vector3(0.784, -0.973, -1.000), "q": [0.77, 1.27, 22.16, 65.26, 75.00, -60.00, 17.34]},
			{"t": 0.40, "grip": Vector3(0.393, -0.213, -1.425), "axis": Vector3(0.688, 0.701, -0.188), "edge": Vector3(-0.522, 0.298, -0.799), "elbow": Vector3(0.776, -0.958, -0.999), "q": [1.17, 2.03, 26.45, 62.01, 73.21, -60.00, 23.83]},
			{"t": 0.44, "grip": Vector3(0.324, -0.237, -1.445), "axis": Vector3(0.639, 0.691, -0.336), "edge": Vector3(-0.601, 0.177, -0.779), "elbow": Vector3(0.769, -0.931, -0.998), "q": [1.49, 3.31, 31.96, 59.17, 68.16, -60.00, 28.73]},
			{"t": 0.45, "grip": Vector3(0.307, -0.240, -1.447), "axis": Vector3(0.621, 0.692, -0.369), "edge": Vector3(-0.622, 0.149, -0.768), "elbow": Vector3(0.767, -0.922, -0.997), "q": [1.56, 3.73, 33.47, 58.61, 66.58, -59.71, 29.53]},
			{"t": 0.48, "grip": Vector3(0.241, -0.250, -1.444), "axis": Vector3(0.532, 0.711, -0.461), "edge": Vector3(-0.697, 0.058, -0.714), "elbow": Vector3(0.766, -0.883, -0.994), "q": [1.62, 5.61, 39.84, 57.04, 59.22, -57.87, 30.00]},
			{"t": 0.52, "grip": Vector3(0.142, -0.275, -1.433), "axis": Vector3(0.354, 0.715, -0.603), "edge": Vector3(-0.795, -0.109, -0.596), "elbow": Vector3(0.769, -0.806, -0.984), "q": [1.48, 9.32, 52.09, 55.07, 44.36, -54.27, 30.00]},
			{"t": 0.56, "grip": Vector3(0.068, -0.315, -1.430), "axis": Vector3(0.169, 0.666, -0.727), "edge": Vector3(-0.839, -0.290, -0.461), "elbow": Vector3(0.772, -0.722, -0.967), "q": [1.38, 13.37, 65.46, 53.25, 28.26, -49.81, 30.00]},
			{"t": 0.60, "grip": Vector3(0.030, -0.353, -1.437), "axis": Vector3(0.031, 0.598, -0.801), "edge": Vector3(-0.834, -0.427, -0.350), "elbow": Vector3(0.767, -0.656, -0.949), "q": [1.63, 16.64, 76.47, 51.62, 15.87, -44.99, 30.00]},
			{"t": 0.62, "grip": Vector3(0.018, -0.366, -1.441), "axis": Vector3(-0.021, 0.577, -0.816), "edge": Vector3(-0.824, -0.472, -0.313), "elbow": Vector3(0.760, -0.636, -0.943), "q": [1.98, 17.64, 80.00, 50.88, 12.62, -42.60, 30.00]},
			{"t": 0.64, "grip": Vector3(0.008, -0.350, -1.435), "axis": Vector3(-0.058, 0.572, -0.818), "edge": Vector3(-0.834, -0.478, -0.275), "elbow": Vector3(0.749, -0.627, -0.939), "q": [2.56, 18.13, 80.00, 50.14, 11.54, -40.16, 30.00]},
			{"t": 0.68, "grip": Vector3(-0.027, -0.349, -1.429), "axis": Vector3(-0.151, 0.590, -0.793), "edge": Vector3(-0.825, -0.517, -0.227), "elbow": Vector3(0.715, -0.627, -0.937), "q": [4.29, 18.13, 80.00, 48.62, 13.72, -34.83, 30.00]},
			{"t": 0.72, "grip": Vector3(-0.072, -0.373, -1.424), "axis": Vector3(-0.260, 0.619, -0.741), "edge": Vector3(-0.786, -0.581, -0.210), "elbow": Vector3(0.673, -0.642, -0.938), "q": [6.36, 17.34, 80.00, 47.26, 19.58, -29.22, 30.00]},
			{"t": 0.76, "grip": Vector3(-0.117, -0.401, -1.417), "axis": Vector3(-0.375, 0.636, -0.675), "edge": Vector3(-0.727, -0.653, -0.212), "elbow": Vector3(0.635, -0.660, -0.939), "q": [8.26, 16.45, 80.00, 46.35, 26.59, -23.72, 30.00]},
			{"t": 0.80, "grip": Vector3(-0.147, -0.414, -1.403), "axis": Vector3(-0.477, 0.633, -0.610), "edge": Vector3(-0.668, -0.712, -0.217), "elbow": Vector3(0.610, -0.667, -0.937), "q": [9.47, 16.12, 80.00, 46.20, 32.23, -18.71, 30.00]},
			{"t": 0.84, "grip": Vector3(-0.163, -0.404, -1.379), "axis": Vector3(-0.576, 0.617, -0.537), "edge": Vector3(-0.606, -0.763, -0.227), "elbow": Vector3(0.604, -0.657, -0.933), "q": [9.82, 16.59, 80.00, 47.20, 36.87, -13.67, 30.00]},
			{"t": 0.88, "grip": Vector3(-0.169, -0.385, -1.348), "axis": Vector3(-0.676, 0.583, -0.449), "edge": Vector3(-0.529, -0.810, -0.255), "elbow": Vector3(0.608, -0.641, -0.929), "q": [9.66, 17.42, 80.00, 49.13, 41.99, -8.33, 30.00]},
			{"t": 0.92, "grip": Vector3(-0.170, -0.365, -1.316), "axis": Vector3(-0.759, 0.536, -0.369), "edge": Vector3(-0.451, -0.842, -0.295), "elbow": Vector3(0.617, -0.622, -0.924), "q": [9.24, 18.34, 80.00, 51.32, 46.74, -3.51, 30.00]},
			{"t": 0.96, "grip": Vector3(-0.169, -0.349, -1.291), "axis": Vector3(-0.813, 0.491, -0.313), "edge": Vector3(-0.391, -0.859, -0.331), "elbow": Vector3(0.627, -0.607, -0.921), "q": [8.80, 19.10, 80.00, 53.13, 50.23, -0.02, 30.00]},
			{"t": 1.00, "grip": Vector3(-0.167, -0.342, -1.281), "axis": Vector3(-0.832, 0.471, -0.292), "edge": Vector3(-0.367, -0.863, -0.347), "elbow": Vector3(0.631, -0.601, -0.919), "q": [8.60, 19.41, 80.00, 53.87, 51.58, 1.33, 30.00]},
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
		"track3d": [   # authored in tools/models/swings/swings.py: camera-space grip, haft, edge, elbow; joints (ArmRig)
			{"t": 0.00, "grip": Vector3(0.279, -0.140, -1.175), "axis": Vector3(-0.041, 0.996, 0.077), "edge": Vector3(-0.938, -0.065, 0.339), "elbow": Vector3(0.947, -0.747, -0.964), "q": [-7.21, 12.16, 49.26, 72.44, 16.17, -0.07, -8.88]},
			{"t": 0.04, "grip": Vector3(0.281, -0.131, -1.180), "axis": Vector3(-0.070, 0.990, 0.124), "edge": Vector3(-0.921, -0.112, 0.373), "elbow": Vector3(0.940, -0.741, -0.963), "q": [-6.89, 12.48, 48.88, 71.34, 17.01, 4.54, -8.90]},
			{"t": 0.08, "grip": Vector3(0.286, -0.107, -1.194), "axis": Vector3(-0.136, 0.961, 0.239), "edge": Vector3(-0.868, -0.232, 0.439), "elbow": Vector3(0.924, -0.724, -0.961), "q": [-6.07, 13.31, 47.93, 68.57, 19.12, 15.80, -8.93]},
			{"t": 0.12, "grip": Vector3(0.295, -0.077, -1.214), "axis": Vector3(-0.210, 0.902, 0.378), "edge": Vector3(-0.780, -0.387, 0.491), "elbow": Vector3(0.902, -0.701, -0.958), "q": [-5.01, 14.44, 46.74, 64.91, 21.88, 29.81, -8.92]},
			{"t": 0.16, "grip": Vector3(0.304, -0.048, -1.233), "axis": Vector3(-0.269, 0.824, 0.498), "edge": Vector3(-0.681, -0.528, 0.507), "elbow": Vector3(0.879, -0.676, -0.953), "q": [-3.93, 15.67, 45.63, 61.16, 24.68, 42.70, -8.84]},
			{"t": 0.20, "grip": Vector3(0.310, -0.022, -1.249), "axis": Vector3(-0.308, 0.767, 0.564), "edge": Vector3(-0.616, -0.612, 0.497), "elbow": Vector3(0.862, -0.654, -0.947), "q": [-3.07, 16.77, 44.93, 58.11, 26.91, 50.59, -8.64]},
			{"t": 0.22, "grip": Vector3(0.311, -0.012, -1.253), "axis": Vector3(-0.320, 0.758, 0.568), "edge": Vector3(-0.613, -0.623, 0.486), "elbow": Vector3(0.856, -0.645, -0.945), "q": [-2.80, 17.22, 44.84, 57.08, 27.62, 51.45, -8.47]},
			{"t": 0.24, "grip": Vector3(0.309, -0.004, -1.256), "axis": Vector3(-0.327, 0.765, 0.555), "edge": Vector3(-0.632, -0.613, 0.473), "elbow": Vector3(0.852, -0.637, -0.943), "q": [-2.59, 17.61, 44.83, 56.31, 28.14, 50.31, -8.34]},
			{"t": 0.28, "grip": Vector3(0.305, 0.016, -1.261), "axis": Vector3(-0.321, 0.807, 0.496), "edge": Vector3(-0.712, -0.551, 0.435), "elbow": Vector3(0.844, -0.623, -0.938), "q": [-2.23, 18.33, 44.78, 54.95, 29.01, 44.27, -8.27]},
			{"t": 0.32, "grip": Vector3(0.300, 0.036, -1.265), "axis": Vector3(-0.285, 0.869, 0.405), "edge": Vector3(-0.818, -0.441, 0.370), "elbow": Vector3(0.838, -0.609, -0.934), "q": [-1.94, 19.01, 44.83, 53.88, 29.63, 34.51, -8.29]},
			{"t": 0.36, "grip": Vector3(0.293, 0.055, -1.268), "axis": Vector3(-0.219, 0.928, 0.300), "edge": Vector3(-0.914, -0.303, 0.270), "elbow": Vector3(0.835, -0.596, -0.930), "q": [-1.77, 19.66, 45.16, 53.13, 29.99, 22.63, -8.15]},
			{"t": 0.40, "grip": Vector3(0.286, 0.070, -1.270), "axis": Vector3(-0.136, 0.971, 0.198), "edge": Vector3(-0.976, -0.165, 0.144), "elbow": Vector3(0.834, -0.583, -0.925), "q": [-1.74, 20.31, 45.92, 52.73, 30.03, 10.20, -7.62]},
			{"t": 0.44, "grip": Vector3(0.277, 0.081, -1.269), "axis": Vector3(-0.058, 0.992, 0.109), "edge": Vector3(-0.998, -0.060, 0.013), "elbow": Vector3(0.837, -0.570, -0.920), "q": [-1.88, 20.98, 47.30, 52.71, 29.72, -1.19, -6.47]},
			{"t": 0.48, "grip": Vector3(0.265, 0.083, -1.267), "axis": Vector3(-0.014, 0.999, 0.035), "edge": Vector3(-0.995, -0.011, -0.097), "elbow": Vector3(0.844, -0.556, -0.914), "q": [-2.24, 21.70, 49.46, 53.13, 29.03, -9.96, -4.46]},
			{"t": 0.52, "grip": Vector3(0.242, 0.067, -1.255), "axis": Vector3(-0.051, 0.997, -0.049), "edge": Vector3(-0.983, -0.059, -0.175), "elbow": Vector3(0.862, -0.537, -0.905), "q": [-3.22, 22.72, 53.84, 54.84, 27.25, -15.76, -0.10]},
			{"t": 0.56, "grip": Vector3(0.211, 0.023, -1.241), "axis": Vector3(-0.156, 0.974, -0.163), "edge": Vector3(-0.956, -0.191, -0.223), "elbow": Vector3(0.892, -0.512, -0.893), "q": [-4.84, 23.97, 60.42, 57.93, 24.30, -19.59, 6.51]},
			{"t": 0.60, "grip": Vector3(0.188, -0.043, -1.236), "axis": Vector3(-0.271, 0.918, -0.289), "edge": Vector3(-0.907, -0.344, -0.242), "elbow": Vector3(0.923, -0.493, -0.881), "q": [-6.52, 25.00, 67.19, 61.24, 21.07, -21.85, 13.24]},
			{"t": 0.64, "grip": Vector3(0.178, -0.107, -1.242), "axis": Vector3(-0.347, 0.853, -0.390), "edge": Vector3(-0.858, -0.457, -0.235), "elbow": Vector3(0.945, -0.486, -0.875), "q": [-7.68, 25.34, 72.15, 63.59, 18.44, -22.96, 17.95]},
			{"t": 0.65, "grip": Vector3(0.177, -0.120, -1.246), "axis": Vector3(-0.356, 0.841, -0.406), "edge": Vector3(-0.851, -0.472, -0.231), "elbow": Vector3(0.948, -0.488, -0.875), "q": [-7.82, 25.27, 72.87, 63.90, 17.98, -23.11, 18.57]},
			{"t": 0.68, "grip": Vector3(0.174, -0.155, -1.257), "axis": Vector3(-0.375, 0.812, -0.447), "edge": Vector3(-0.836, -0.505, -0.215), "elbow": Vector3(0.953, -0.497, -0.879), "q": [-8.07, 24.79, 74.49, 64.51, 16.74, -23.30, 19.78]},
			{"t": 0.72, "grip": Vector3(0.172, -0.205, -1.276), "axis": Vector3(-0.399, 0.774, -0.493), "edge": Vector3(-0.822, -0.540, -0.183), "elbow": Vector3(0.958, -0.516, -0.887), "q": [-8.26, 23.77, 76.24, 65.08, 15.09, -23.02, 20.84]},
			{"t": 0.76, "grip": Vector3(0.170, -0.257, -1.297), "axis": Vector3(-0.421, 0.737, -0.529), "edge": Vector3(-0.813, -0.565, -0.141), "elbow": Vector3(0.960, -0.542, -0.897), "q": [-8.30, 22.45, 77.57, 65.41, 13.48, -22.27, 21.37]},
			{"t": 0.80, "grip": Vector3(0.168, -0.307, -1.317), "axis": Vector3(-0.441, 0.704, -0.557), "edge": Vector3(-0.808, -0.582, -0.096), "elbow": Vector3(0.961, -0.570, -0.909), "q": [-8.24, 20.97, 78.55, 65.55, 11.97, -21.20, 21.49]},
			{"t": 0.84, "grip": Vector3(0.166, -0.354, -1.335), "axis": Vector3(-0.459, 0.676, -0.576), "edge": Vector3(-0.806, -0.590, -0.050), "elbow": Vector3(0.960, -0.600, -0.920), "q": [-8.11, 19.46, 79.22, 65.56, 10.61, -19.98, 21.31]},
			{"t": 0.88, "grip": Vector3(0.163, -0.395, -1.350), "axis": Vector3(-0.474, 0.655, -0.589), "edge": Vector3(-0.806, -0.591, -0.008), "elbow": Vector3(0.958, -0.628, -0.930), "q": [-7.94, 18.05, 79.65, 65.48, 9.46, -18.76, 20.97]},
			{"t": 0.92, "grip": Vector3(0.161, -0.428, -1.362), "axis": Vector3(-0.486, 0.639, -0.596), "edge": Vector3(-0.808, -0.589, 0.027), "elbow": Vector3(0.955, -0.652, -0.938), "q": [-7.77, 16.87, 79.88, 65.36, 8.57, -17.70, 20.57]},
			{"t": 0.96, "grip": Vector3(0.159, -0.449, -1.370), "axis": Vector3(-0.493, 0.631, -0.599), "edge": Vector3(-0.809, -0.585, 0.050), "elbow": Vector3(0.953, -0.668, -0.943), "q": [-7.65, 16.07, 79.98, 65.25, 7.99, -16.95, 20.25]},
			{"t": 1.00, "grip": Vector3(0.159, -0.457, -1.372), "axis": Vector3(-0.496, 0.628, -0.600), "edge": Vector3(-0.810, -0.584, 0.059), "elbow": Vector3(0.953, -0.674, -0.945), "q": [-7.60, 15.77, 80.00, 65.21, 7.79, -16.66, 20.11]},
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
		"track": {"cock": 0.20, "strike": 0.70, "hit": 0.62},
		"track3d": [   # authored in tools/models/swings/swings.py: camera-space grip, haft, edge, elbow; joints (ArmRig)
			{"t": 0.00, "grip": Vector3(0.416, -0.323, -1.350), "axis": Vector3(-0.208, 0.928, -0.309), "edge": Vector3(-0.429, -0.370, -0.824), "elbow": Vector3(1.098, -0.800, -0.945), "q": [-14.59, 9.57, 59.33, 69.16, 0.00, 0.00, 0.00]},
			{"t": 0.04, "grip": Vector3(0.401, -0.305, -1.320), "axis": Vector3(-0.228, 0.944, -0.237), "edge": Vector3(-0.430, -0.316, -0.846), "elbow": Vector3(1.090, -0.796, -0.947), "q": [-14.18, 9.79, 58.18, 70.60, 3.73, 0.84, -0.18]},
			{"t": 0.08, "grip": Vector3(0.368, -0.261, -1.249), "axis": Vector3(-0.269, 0.961, -0.057), "edge": Vector3(-0.433, -0.174, -0.884), "elbow": Vector3(1.068, -0.784, -0.950), "q": [-13.11, 10.36, 55.33, 73.95, 12.83, 2.83, -0.60]},
			{"t": 0.12, "grip": Vector3(0.336, -0.206, -1.160), "axis": Vector3(-0.302, 0.940, 0.162), "edge": Vector3(-0.432, 0.016, -0.902), "elbow": Vector3(1.037, -0.768, -0.953), "q": [-11.63, 11.15, 51.67, 77.75, 24.17, 5.20, -1.09]},
			{"t": 0.16, "grip": Vector3(0.315, -0.153, -1.082), "axis": Vector3(-0.316, 0.884, 0.343), "edge": Vector3(-0.417, 0.195, -0.888), "elbow": Vector3(1.004, -0.751, -0.956), "q": [-10.01, 12.00, 48.09, 80.55, 34.64, 7.15, -1.51]},
			{"t": 0.20, "grip": Vector3(0.304, -0.109, -1.045), "axis": Vector3(-0.313, 0.847, 0.430), "edge": Vector3(-0.387, 0.300, -0.872), "elbow": Vector3(0.973, -0.735, -0.957), "q": [-8.49, 12.77, 45.47, 80.91, 41.10, 7.91, -1.68]},
			{"t": 0.24, "grip": Vector3(0.299, -0.066, -1.053), "axis": Vector3(-0.288, 0.854, 0.433), "edge": Vector3(-0.341, 0.331, -0.880), "elbow": Vector3(0.941, -0.721, -0.959), "q": [-6.92, 13.45, 43.34, 78.40, 43.92, 7.36, -1.59]},
			{"t": 0.28, "grip": Vector3(0.301, -0.021, -1.085), "axis": Vector3(-0.243, 0.885, 0.396), "edge": Vector3(-0.283, 0.326, -0.902), "elbow": Vector3(0.903, -0.707, -0.959), "q": [-5.08, 14.11, 40.95, 74.09, 45.53, 6.09, -1.38]},
			{"t": 0.32, "grip": Vector3(0.303, 0.018, -1.133), "axis": Vector3(-0.186, 0.926, 0.329), "edge": Vector3(-0.226, 0.286, -0.931), "elbow": Vector3(0.864, -0.694, -0.958), "q": [-3.18, 14.79, 38.76, 68.77, 45.91, 4.37, -1.08]},
			{"t": 0.36, "grip": Vector3(0.303, 0.045, -1.186), "axis": Vector3(-0.127, 0.962, 0.244), "edge": Vector3(-0.184, 0.219, -0.958), "elbow": Vector3(0.829, -0.679, -0.956), "q": [-1.43, 15.50, 37.24, 63.22, 45.04, 2.47, -0.72]},
			{"t": 0.40, "grip": Vector3(0.297, 0.059, -1.234), "axis": Vector3(-0.077, 0.985, 0.153), "edge": Vector3(-0.162, 0.139, -0.977), "elbow": Vector3(0.801, -0.664, -0.952), "q": [-0.03, 16.28, 36.84, 58.24, 42.91, 0.65, -0.34]},
			{"t": 0.44, "grip": Vector3(0.282, 0.063, -1.266), "axis": Vector3(-0.051, 0.996, 0.074), "edge": Vector3(-0.163, 0.065, -0.984), "elbow": Vector3(0.783, -0.646, -0.947), "q": [0.83, 17.15, 38.02, 54.61, 39.50, -0.81, 0.03]},
			{"t": 0.45, "grip": Vector3(0.276, 0.063, -1.271), "axis": Vector3(-0.050, 0.997, 0.058), "edge": Vector3(-0.167, 0.049, -0.985), "elbow": Vector3(0.781, -0.642, -0.945), "q": [0.93, 17.38, 38.62, 54.01, 38.44, -1.09, 0.11]},
			{"t": 0.48, "grip": Vector3(0.251, 0.054, -1.275), "axis": Vector3(-0.071, 0.997, 0.009), "edge": Vector3(-0.195, -0.005, -0.981), "elbow": Vector3(0.787, -0.622, -0.939), "q": [0.65, 18.35, 42.51, 53.21, 33.13, -1.74, 0.40]},
			{"t": 0.52, "grip": Vector3(0.206, 0.016, -1.272), "axis": Vector3(-0.152, 0.986, -0.070), "edge": Vector3(-0.252, -0.107, -0.962), "elbow": Vector3(0.818, -0.588, -0.927), "q": [-0.90, 20.09, 51.80, 54.03, 21.72, -2.30, 0.86]},
			{"t": 0.56, "grip": Vector3(0.170, -0.053, -1.278), "axis": Vector3(-0.255, 0.951, -0.173), "edge": Vector3(-0.290, -0.245, -0.925), "elbow": Vector3(0.858, -0.555, -0.913), "q": [-2.97, 21.76, 62.49, 55.99, 8.82, -2.61, 1.32]},
			{"t": 0.60, "grip": Vector3(0.156, -0.130, -1.295), "axis": Vector3(-0.332, 0.902, -0.276), "edge": Vector3(-0.296, -0.378, -0.877), "elbow": Vector3(0.891, -0.536, -0.903), "q": [-4.69, 22.74, 71.05, 57.93, -1.76, -2.82, 1.68]},
			{"t": 0.62, "grip": Vector3(0.154, -0.159, -1.304), "axis": Vector3(-0.350, 0.883, -0.314), "edge": Vector3(-0.297, -0.422, -0.857), "elbow": Vector3(0.899, -0.536, -0.902), "q": [-5.14, 22.77, 73.41, 58.55, -5.00, -2.93, 1.79]},
			{"t": 0.64, "grip": Vector3(0.152, -0.183, -1.311), "axis": Vector3(-0.359, 0.868, -0.343), "edge": Vector3(-0.300, -0.455, -0.838), "elbow": Vector3(0.904, -0.540, -0.903), "q": [-5.37, 22.54, 74.82, 58.98, -7.23, -3.04, 1.87]},
			{"t": 0.68, "grip": Vector3(0.149, -0.233, -1.325), "axis": Vector3(-0.373, 0.838, -0.398), "edge": Vector3(-0.309, -0.517, -0.798), "elbow": Vector3(0.911, -0.555, -0.909), "q": [-5.74, 21.75, 77.06, 59.92, -11.27, -3.27, 2.00]},
			{"t": 0.72, "grip": Vector3(0.145, -0.284, -1.336), "axis": Vector3(-0.383, 0.808, -0.449), "edge": Vector3(-0.324, -0.572, -0.754), "elbow": Vector3(0.917, -0.578, -0.917), "q": [-5.98, 20.61, 78.63, 60.91, -14.74, -3.48, 2.11]},
			{"t": 0.76, "grip": Vector3(0.140, -0.335, -1.345), "axis": Vector3(-0.390, 0.778, -0.493), "edge": Vector3(-0.341, -0.619, -0.707), "elbow": Vector3(0.921, -0.605, -0.926), "q": [-6.13, 19.24, 79.64, 61.91, -17.66, -3.67, 2.19]},
			{"t": 0.80, "grip": Vector3(0.134, -0.379, -1.351), "axis": Vector3(-0.393, 0.751, -0.530), "edge": Vector3(-0.363, -0.657, -0.661), "elbow": Vector3(0.923, -0.634, -0.936), "q": [-6.19, 17.76, 80.00, 62.87, -20.07, -3.85, 2.25]},
			{"t": 0.84, "grip": Vector3(0.129, -0.419, -1.354), "axis": Vector3(-0.395, 0.728, -0.561), "edge": Vector3(-0.386, -0.685, -0.618), "elbow": Vector3(0.924, -0.663, -0.945), "q": [-6.19, 16.29, 80.00, 63.76, -21.98, -4.00, 2.29]},
			{"t": 0.88, "grip": Vector3(0.124, -0.455, -1.356), "axis": Vector3(-0.398, 0.707, -0.585), "edge": Vector3(-0.403, -0.707, -0.580), "elbow": Vector3(0.924, -0.691, -0.953), "q": [-6.16, 14.94, 80.00, 64.52, -23.42, -4.12, 2.32]},
			{"t": 0.92, "grip": Vector3(0.119, -0.485, -1.357), "axis": Vector3(-0.401, 0.690, -0.603), "edge": Vector3(-0.416, -0.723, -0.551), "elbow": Vector3(0.924, -0.713, -0.959), "q": [-6.11, 13.83, 80.00, 65.12, -24.43, -4.22, 2.34]},
			{"t": 0.96, "grip": Vector3(0.115, -0.504, -1.358), "axis": Vector3(-0.404, 0.679, -0.613), "edge": Vector3(-0.424, -0.733, -0.532), "elbow": Vector3(0.924, -0.728, -0.962), "q": [-6.07, 13.08, 80.00, 65.51, -25.01, -4.27, 2.35]},
			{"t": 1.00, "grip": Vector3(0.114, -0.512, -1.358), "axis": Vector3(-0.405, 0.675, -0.617), "edge": Vector3(-0.427, -0.736, -0.525), "elbow": Vector3(0.923, -0.734, -0.964), "q": [-6.05, 12.80, 80.00, 65.65, -25.20, -4.30, 2.35]},
		],
	},
	"cross": {  # raised high left, spiked down across onto the crosshair (pick step 2)
		"from": Vector2(-14, 45), "to": Vector2(2, -40), "width": 10.0,
		"wind": [Vector2(-200, -100), -20.0, 1.1, 1.0, 10.0, 0.0, 1.0],
		"strike": [Vector2(-130, 40), -70.0, 1.02, 1.0, 38.0, 0.0, 1.0],
		"follow": [Vector2(-125, 66), -78.0, 0.98, 1.0, 38.0, 0.0, 1.0],
		"mirror": "", "whoosh": "whoosh_heavy",
		"track": {"cock": 0.28, "strike": 0.72, "hit": 0.56, "back": 1},
		"track3d": [   # authored in tools/models/swings/swings.py: camera-space grip, haft, edge, elbow; joints (ArmRig)
			{"t": 0.00, "grip": Vector3(0.114, -0.512, -1.358), "axis": Vector3(-0.405, 0.675, -0.617), "edge": Vector3(-0.427, -0.736, -0.525), "elbow": Vector3(0.923, -0.734, -0.964), "q": [-6.05, 12.80, 80.00, 65.65, -25.20, -4.30, 2.35]},
			{"t": 0.04, "grip": Vector3(0.085, -0.489, -1.347), "axis": Vector3(-0.404, 0.668, -0.625), "edge": Vector3(-0.440, -0.741, -0.508), "elbow": Vector3(0.897, -0.718, -0.962), "q": [-4.77, 13.59, 80.00, 64.85, -26.86, -4.72, 2.58]},
			{"t": 0.08, "grip": Vector3(0.021, -0.431, -1.315), "axis": Vector3(-0.408, 0.659, -0.632), "edge": Vector3(-0.473, -0.745, -0.471), "elbow": Vector3(0.839, -0.678, -0.955), "q": [-1.94, 15.56, 80.00, 63.17, -30.34, -5.28, 3.05]},
			{"t": 0.12, "grip": Vector3(-0.044, -0.359, -1.267), "axis": Vector3(-0.424, 0.665, -0.615), "edge": Vector3(-0.514, -0.735, -0.441), "elbow": Vector3(0.781, -0.627, -0.940), "q": [0.96, 18.09, 80.00, 61.74, -33.41, -4.87, 3.42]},
			{"t": 0.14, "grip": Vector3(-0.067, -0.325, -1.240), "axis": Vector3(-0.436, 0.680, -0.590), "edge": Vector3(-0.535, -0.723, -0.438), "elbow": Vector3(0.761, -0.602, -0.931), "q": [1.97, 19.39, 80.00, 61.46, -34.09, -3.97, 3.45]},
			{"t": 0.16, "grip": Vector3(-0.083, -0.282, -1.205), "axis": Vector3(-0.451, 0.710, -0.541), "edge": Vector3(-0.563, -0.696, -0.445), "elbow": Vector3(0.749, -0.572, -0.920), "q": [2.62, 20.89, 79.55, 61.71, -33.87, -2.26, 3.34]},
			{"t": 0.20, "grip": Vector3(-0.102, -0.179, -1.108), "axis": Vector3(-0.485, 0.790, -0.374), "edge": Vector3(-0.636, -0.613, -0.470), "elbow": Vector3(0.735, -0.499, -0.888), "q": [3.40, 24.70, 78.16, 63.37, -31.56, 3.21, 2.80]},
			{"t": 0.24, "grip": Vector3(-0.110, -0.085, -1.008), "axis": Vector3(-0.500, 0.845, -0.189), "edge": Vector3(-0.707, -0.524, -0.474), "elbow": Vector3(0.728, -0.429, -0.853), "q": [3.94, 28.40, 76.59, 65.01, -28.98, 9.07, 2.18]},
			{"t": 0.28, "grip": Vector3(-0.117, -0.024, -0.954), "axis": Vector3(-0.487, 0.868, -0.099), "edge": Vector3(-0.756, -0.475, -0.451), "elbow": Vector3(0.714, -0.390, -0.830), "q": [4.79, 30.55, 75.46, 64.74, -28.76, 12.54, 1.87]},
			{"t": 0.32, "grip": Vector3(-0.128, 0.005, -0.970), "axis": Vector3(-0.462, 0.874, -0.148), "edge": Vector3(-0.770, -0.479, -0.423), "elbow": Vector3(0.690, -0.379, -0.821), "q": [6.13, 31.15, 75.96, 61.48, -32.26, 12.79, 2.10]},
			{"t": 0.36, "grip": Vector3(-0.138, 0.017, -1.025), "axis": Vector3(-0.430, 0.862, -0.269), "edge": Vector3(-0.768, -0.506, -0.393), "elbow": Vector3(0.663, -0.381, -0.819), "q": [7.67, 31.07, 77.61, 56.47, -37.86, 11.44, 2.65]},
			{"t": 0.40, "grip": Vector3(-0.143, 0.014, -1.092), "axis": Vector3(-0.383, 0.829, -0.407), "edge": Vector3(-0.774, -0.528, -0.348), "elbow": Vector3(0.633, -0.398, -0.825), "q": [9.28, 30.08, 78.51, 51.29, -43.69, 9.37, 3.19]},
			{"t": 0.44, "grip": Vector3(-0.150, -0.001, -1.145), "axis": Vector3(-0.331, 0.786, -0.521), "edge": Vector3(-0.805, -0.524, -0.279), "elbow": Vector3(0.601, -0.437, -0.841), "q": [10.83, 28.00, 76.76, 47.52, -47.92, 7.44, 3.42]},
			{"t": 0.46, "grip": Vector3(-0.155, -0.012, -1.160), "axis": Vector3(-0.309, 0.768, -0.561), "edge": Vector3(-0.831, -0.505, -0.234), "elbow": Vector3(0.585, -0.465, -0.852), "q": [11.54, 26.49, 74.30, 46.66, -48.86, 6.81, 3.32]},
			{"t": 0.48, "grip": Vector3(-0.157, -0.028, -1.169), "axis": Vector3(-0.285, 0.753, -0.593), "edge": Vector3(-0.866, -0.467, -0.177), "elbow": Vector3(0.569, -0.506, -0.869), "q": [12.18, 24.29, 70.09, 46.70, -48.84, 6.38, 3.00]},
			{"t": 0.52, "grip": Vector3(-0.137, -0.074, -1.191), "axis": Vector3(-0.215, 0.720, -0.659), "edge": Vector3(-0.946, -0.322, -0.043), "elbow": Vector3(0.537, -0.636, -0.913), "q": [13.29, 17.66, 56.82, 48.93, -46.62, 5.69, 1.78]},
			{"t": 0.56, "grip": Vector3(-0.067, -0.128, -1.231), "axis": Vector3(-0.110, 0.675, -0.729), "edge": Vector3(-0.993, -0.110, 0.049), "elbow": Vector3(0.507, -0.791, -0.945), "q": [14.37, 10.03, 40.98, 52.68, -42.59, 5.18, 0.26]},
			{"t": 0.60, "grip": Vector3(0.024, -0.185, -1.275), "axis": Vector3(0.004, 0.621, -0.784), "edge": Vector3(-0.994, 0.086, 0.063), "elbow": Vector3(0.478, -0.921, -0.953), "q": [15.62, 3.78, 27.22, 56.32, -38.05, 4.80, -0.97]},
			{"t": 0.62, "grip": Vector3(0.053, -0.204, -1.286), "axis": Vector3(0.045, 0.602, -0.797), "edge": Vector3(-0.987, 0.148, 0.056), "elbow": Vector3(0.462, -0.960, -0.951), "q": [16.39, 1.91, 22.58, 57.60, -36.01, 4.64, -1.30]},
			{"t": 0.64, "grip": Vector3(0.071, -0.215, -1.289), "axis": Vector3(0.077, 0.590, -0.804), "edge": Vector3(-0.980, 0.192, 0.048), "elbow": Vector3(0.444, -0.986, -0.946), "q": [17.27, 0.65, 18.99, 58.61, -34.01, 4.48, -1.47]},
			{"t": 0.68, "grip": Vector3(0.103, -0.238, -1.292), "axis": Vector3(0.144, 0.566, -0.812), "edge": Vector3(-0.962, 0.273, 0.020), "elbow": Vector3(0.403, -1.033, -0.932), "q": [19.31, -1.59, 11.88, 60.75, -29.45, 4.16, -1.74]},
			{"t": 0.72, "grip": Vector3(0.132, -0.261, -1.291), "axis": Vector3(0.213, 0.540, -0.814), "edge": Vector3(-0.939, 0.344, -0.018), "elbow": Vector3(0.359, -1.073, -0.914), "q": [21.62, -3.47, 5.02, 62.98, -24.37, 3.86, -1.90]},
			{"t": 0.76, "grip": Vector3(0.158, -0.285, -1.288), "axis": Vector3(0.283, 0.510, -0.812), "edge": Vector3(-0.913, 0.402, -0.066), "elbow": Vector3(0.313, -1.105, -0.892), "q": [24.06, -5.03, -1.44, 65.20, -19.05, 3.56, -1.99]},
			{"t": 0.80, "grip": Vector3(0.179, -0.311, -1.283), "axis": Vector3(0.349, 0.477, -0.807), "edge": Vector3(-0.886, 0.447, -0.120), "elbow": Vector3(0.268, -1.131, -0.868), "q": [26.49, -6.28, -7.33, 67.32, -13.77, 3.29, -2.01]},
			{"t": 0.84, "grip": Vector3(0.195, -0.337, -1.279), "axis": Vector3(0.408, 0.443, -0.798), "edge": Vector3(-0.860, 0.480, -0.174), "elbow": Vector3(0.227, -1.151, -0.843), "q": [28.78, -7.24, -12.51, 69.26, -8.82, 3.05, -1.99]},
			{"t": 0.88, "grip": Vector3(0.207, -0.361, -1.274), "axis": Vector3(0.457, 0.411, -0.788), "edge": Vector3(-0.836, 0.501, -0.224), "elbow": Vector3(0.192, -1.166, -0.821), "q": [30.79, -7.95, -16.82, 70.92, -4.48, 2.85, -1.94]},
			{"t": 0.92, "grip": Vector3(0.214, -0.381, -1.270), "axis": Vector3(0.494, 0.385, -0.779), "edge": Vector3(-0.817, 0.512, -0.265), "elbow": Vector3(0.164, -1.176, -0.802), "q": [32.40, -8.43, -20.08, 72.22, -1.03, 2.70, -1.89]},
			{"t": 0.96, "grip": Vector3(0.218, -0.393, -1.266), "axis": Vector3(0.517, 0.368, -0.772), "edge": Vector3(-0.804, 0.517, -0.292), "elbow": Vector3(0.146, -1.182, -0.790), "q": [33.46, -8.70, -22.16, 73.06, 1.25, 2.60, -1.84]},
			{"t": 1.00, "grip": Vector3(0.219, -0.398, -1.265), "axis": Vector3(0.526, 0.362, -0.770), "edge": Vector3(-0.800, 0.518, -0.302), "elbow": Vector3(0.140, -1.183, -0.785), "q": [33.84, -8.79, -22.89, 73.37, 2.07, 2.57, -1.82]},
		],
	},
	"pry": {    # pick finisher: drawn back, then a spear-style stab straight out with the top spike
		"from": Vector2(-10, -30), "to": Vector2(20, 40), "width": 14.0,
		"wind": [Vector2(-120, 30), -40.0, 1.04, 1.0],
		"strike": [Vector2(0, -80), 50.0, 1.04, 1.0],
		"follow": [Vector2(20, -90), 60.0, 1.0, 1.0],
		"mirror": "", "whoosh": "whoosh_lr",
		"track": {"cock": 0.30, "strike": 0.70, "hit": 0.62, "top": 1},
		"track3d": [   # authored in tools/models/swings/swings.py: camera-space grip, haft, edge, elbow; joints (ArmRig)
			{"t": 0.00, "grip": Vector3(0.219, -0.398, -1.265), "axis": Vector3(0.526, 0.362, -0.770), "edge": Vector3(-0.800, 0.518, -0.302), "elbow": Vector3(0.140, -1.183, -0.785), "q": [33.84, -8.79, -22.89, 73.37, 2.07, 2.57, -1.82]},
			{"t": 0.04, "grip": Vector3(0.255, -0.325, -1.230), "axis": Vector3(0.514, 0.426, -0.745), "edge": Vector3(-0.811, 0.524, -0.260), "elbow": Vector3(0.182, -1.149, -0.818), "q": [31.26, -7.13, -18.75, 74.64, -0.81, 1.58, -1.71]},
			{"t": 0.08, "grip": Vector3(0.325, -0.160, -1.121), "axis": Vector3(0.457, 0.592, -0.664), "edge": Vector3(-0.858, 0.491, -0.152), "elbow": Vector3(0.304, -1.057, -0.891), "q": [24.44, -2.74, -7.77, 77.98, -8.45, -1.06, -1.43]},
			{"t": 0.12, "grip": Vector3(0.363, -0.008, -0.951), "axis": Vector3(0.299, 0.796, -0.527), "edge": Vector3(-0.945, 0.324, -0.046), "elbow": Vector3(0.496, -0.927, -0.958), "q": [14.72, 3.51, 7.94, 82.66, -19.33, -4.82, -1.02]},
			{"t": 0.16, "grip": Vector3(0.330, 0.045, -0.795), "axis": Vector3(0.005, 0.915, -0.403), "edge": Vector3(-0.999, -0.012, -0.038), "elbow": Vector3(0.728, -0.776, -0.977), "q": [3.49, 10.74, 26.24, 87.98, -31.96, -9.22, -0.54]},
			{"t": 0.20, "grip": Vector3(0.274, -0.023, -0.738), "axis": Vector3(-0.336, 0.846, -0.413), "edge": Vector3(-0.898, -0.419, -0.130), "elbow": Vector3(0.957, -0.628, -0.930), "q": [-7.90, 18.07, 45.01, 93.20, -44.81, -13.74, -0.01]},
			{"t": 0.24, "grip": Vector3(0.270, -0.160, -0.782), "axis": Vector3(-0.537, 0.615, -0.577), "edge": Vector3(-0.639, -0.744, -0.198), "elbow": Vector3(1.139, -0.500, -0.837), "q": [-18.09, 24.65, 62.12, 97.60, -56.40, -17.88, 0.49]},
			{"t": 0.28, "grip": Vector3(0.333, -0.290, -0.862), "axis": Vector3(-0.536, 0.362, -0.762), "edge": Vector3(-0.372, -0.912, -0.172), "elbow": Vector3(1.253, -0.408, -0.740), "q": [-25.71, 29.58, 75.43, 100.47, -65.19, -21.12, 0.94]},
			{"t": 0.30, "grip": Vector3(0.369, -0.335, -0.896), "axis": Vector3(-0.496, 0.271, -0.825), "edge": Vector3(-0.281, -0.949, -0.142), "elbow": Vector3(1.284, -0.379, -0.706), "q": [-28.13, 31.16, 80.00, 101.11, -68.08, -22.25, 1.12]},
			{"t": 0.32, "grip": Vector3(0.391, -0.323, -0.896), "axis": Vector3(-0.472, 0.248, -0.846), "edge": Vector3(-0.267, -0.955, -0.131), "elbow": Vector3(1.302, -0.362, -0.684), "q": [-29.60, 32.12, 80.00, 101.20, -69.94, -23.06, 1.28]},
			{"t": 0.36, "grip": Vector3(0.408, -0.305, -0.911), "axis": Vector3(-0.437, 0.230, -0.869), "edge": Vector3(-0.262, -0.957, -0.122), "elbow": Vector3(1.312, -0.352, -0.671), "q": [-30.47, 32.66, 80.00, 100.11, -71.45, -23.99, 1.55]},
			{"t": 0.40, "grip": Vector3(0.398, -0.295, -0.943), "axis": Vector3(-0.419, 0.241, -0.875), "edge": Vector3(-0.281, -0.951, -0.127), "elbow": Vector3(1.297, -0.368, -0.691), "q": [-29.17, 31.80, 80.00, 97.65, -70.67, -24.23, 1.79]},
			{"t": 0.44, "grip": Vector3(0.369, -0.292, -0.988), "axis": Vector3(-0.408, 0.268, -0.873), "edge": Vector3(-0.313, -0.939, -0.142), "elbow": Vector3(1.263, -0.399, -0.730), "q": [-26.44, 30.05, 80.00, 94.16, -68.37, -24.02, 2.02]},
			{"t": 0.48, "grip": Vector3(0.328, -0.293, -1.039), "axis": Vector3(-0.397, 0.300, -0.868), "edge": Vector3(-0.348, -0.924, -0.160), "elbow": Vector3(1.215, -0.438, -0.776), "q": [-23.02, 27.94, 80.00, 90.01, -65.36, -23.60, 2.26]},
			{"t": 0.52, "grip": Vector3(0.286, -0.296, -1.092), "axis": Vector3(-0.378, 0.327, -0.866), "edge": Vector3(-0.377, -0.909, -0.178), "elbow": Vector3(1.163, -0.474, -0.816), "q": [-19.64, 25.99, 80.00, 85.58, -62.41, -23.22, 2.52]},
			{"t": 0.55, "grip": Vector3(0.263, -0.294, -1.131), "axis": Vector3(-0.356, 0.340, -0.870), "edge": Vector3(-0.393, -0.899, -0.191), "elbow": Vector3(1.129, -0.494, -0.837), "q": [-17.58, 24.94, 80.00, 82.27, -60.72, -23.10, 2.75]},
			{"t": 0.56, "grip": Vector3(0.256, -0.292, -1.144), "axis": Vector3(-0.346, 0.344, -0.873), "edge": Vector3(-0.398, -0.896, -0.196), "elbow": Vector3(1.118, -0.499, -0.843), "q": [-16.94, 24.67, 80.00, 81.08, -60.23, -23.09, 2.84]},
			{"t": 0.60, "grip": Vector3(0.221, -0.279, -1.214), "axis": Vector3(-0.293, 0.365, -0.884), "edge": Vector3(-0.418, -0.880, -0.225), "elbow": Vector3(1.057, -0.523, -0.871), "q": [-13.48, 23.44, 80.00, 74.53, -57.53, -22.95, 3.30]},
			{"t": 0.64, "grip": Vector3(0.181, -0.269, -1.290), "axis": Vector3(-0.229, 0.384, -0.894), "edge": Vector3(-0.432, -0.863, -0.260), "elbow": Vector3(0.983, -0.547, -0.896), "q": [-9.46, 22.16, 80.00, 66.83, -54.28, -22.67, 3.82]},
			{"t": 0.68, "grip": Vector3(0.148, -0.268, -1.353), "axis": Vector3(-0.174, 0.396, -0.901), "edge": Vector3(-0.435, -0.852, -0.291), "elbow": Vector3(0.918, -0.568, -0.913), "q": [-6.04, 21.13, 80.00, 60.23, -51.36, -22.35, 4.26]},
			{"t": 0.70, "grip": Vector3(0.138, -0.269, -1.372), "axis": Vector3(-0.156, 0.401, -0.903), "edge": Vector3(-0.434, -0.849, -0.302), "elbow": Vector3(0.896, -0.574, -0.918), "q": [-4.92, 20.78, 80.00, 58.04, -50.28, -22.20, 4.42]},
			{"t": 0.72, "grip": Vector3(0.131, -0.271, -1.387), "axis": Vector3(-0.143, 0.405, -0.903), "edge": Vector3(-0.432, -0.847, -0.311), "elbow": Vector3(0.880, -0.579, -0.921), "q": [-4.09, 20.52, 80.00, 56.40, -49.37, -22.04, 4.54]},
			{"t": 0.76, "grip": Vector3(0.118, -0.275, -1.413), "axis": Vector3(-0.119, 0.414, -0.902), "edge": Vector3(-0.425, -0.843, -0.330), "elbow": Vector3(0.851, -0.589, -0.926), "q": [-2.59, 20.05, 80.00, 53.41, -47.53, -21.66, 4.77]},
			{"t": 0.80, "grip": Vector3(0.107, -0.279, -1.436), "axis": Vector3(-0.100, 0.425, -0.900), "edge": Vector3(-0.416, -0.839, -0.350), "elbow": Vector3(0.826, -0.596, -0.930), "q": [-1.32, 19.67, 80.00, 50.80, -45.73, -21.23, 4.98]},
			{"t": 0.84, "grip": Vector3(0.099, -0.283, -1.454), "axis": Vector3(-0.084, 0.435, -0.896), "edge": Vector3(-0.407, -0.836, -0.368), "elbow": Vector3(0.805, -0.602, -0.932), "q": [-0.26, 19.35, 80.00, 48.60, -44.07, -20.80, 5.17]},
			{"t": 0.88, "grip": Vector3(0.093, -0.286, -1.468), "axis": Vector3(-0.072, 0.445, -0.893), "edge": Vector3(-0.397, -0.834, -0.384), "elbow": Vector3(0.789, -0.607, -0.934), "q": [0.57, 19.12, 80.00, 46.85, -42.63, -20.40, 5.32]},
			{"t": 0.92, "grip": Vector3(0.089, -0.289, -1.478), "axis": Vector3(-0.064, 0.453, -0.889), "edge": Vector3(-0.389, -0.832, -0.396), "elbow": Vector3(0.777, -0.610, -0.935), "q": [1.17, 18.95, 80.00, 45.56, -41.49, -20.07, 5.44]},
			{"t": 0.96, "grip": Vector3(0.086, -0.290, -1.485), "axis": Vector3(-0.059, 0.459, -0.887), "edge": Vector3(-0.383, -0.830, -0.404), "elbow": Vector3(0.770, -0.612, -0.935), "q": [1.53, 18.85, 80.00, 44.77, -40.74, -19.84, 5.51]},
			{"t": 1.00, "grip": Vector3(0.086, -0.291, -1.487), "axis": Vector3(-0.057, 0.461, -0.886), "edge": Vector3(-0.381, -0.830, -0.407), "elbow": Vector3(0.767, -0.613, -0.935), "q": [1.66, 18.82, 80.00, 44.50, -40.47, -19.76, 5.54]},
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
		"track3d": [   # authored in tools/models/swings/swings.py: camera-space grip, haft, edge, elbow; joints (ArmRig)
			{"t": 0.00, "grip": Vector3(-0.167, -0.342, -1.281), "axis": Vector3(-0.832, 0.471, -0.292), "edge": Vector3(-0.367, -0.863, -0.347), "elbow": Vector3(0.631, -0.601, -0.919), "q": [8.60, 19.41, 80.00, 53.87, 51.58, 1.33, 30.00]},
			{"t": 0.04, "grip": Vector3(-0.152, -0.315, -1.282), "axis": Vector3(-0.796, 0.536, -0.282), "edge": Vector3(-0.420, -0.824, -0.381), "elbow": Vector3(0.642, -0.590, -0.917), "q": [8.06, 20.00, 79.23, 53.84, 51.81, -1.73, 28.54]},
			{"t": 0.08, "grip": Vector3(-0.112, -0.243, -1.281), "axis": Vector3(-0.686, 0.687, -0.240), "edge": Vector3(-0.538, -0.702, -0.467), "elbow": Vector3(0.670, -0.560, -0.909), "q": [6.70, 21.53, 77.25, 53.66, 52.40, -9.56, 24.79]},
			{"t": 0.12, "grip": Vector3(-0.056, -0.145, -1.276), "axis": Vector3(-0.509, 0.847, -0.151), "edge": Vector3(-0.650, -0.493, -0.577), "elbow": Vector3(0.705, -0.518, -0.895), "q": [4.94, 23.66, 74.57, 53.25, 53.16, -20.16, 19.72]},
			{"t": 0.16, "grip": Vector3(0.008, -0.037, -1.262), "axis": Vector3(-0.300, 0.954, -0.016), "edge": Vector3(-0.700, -0.232, -0.675), "elbow": Vector3(0.741, -0.473, -0.877), "q": [3.16, 26.03, 71.72, 52.52, 53.94, -31.53, 14.28]},
			{"t": 0.20, "grip": Vector3(0.067, 0.061, -1.244), "axis": Vector3(-0.114, 0.985, 0.128), "edge": Vector3(-0.678, 0.017, -0.735), "elbow": Vector3(0.768, -0.431, -0.856), "q": [1.76, 28.30, 69.19, 51.35, 54.57, -41.65, 9.43]},
			{"t": 0.24, "grip": Vector3(0.109, 0.135, -1.229), "axis": Vector3(0.009, 0.973, 0.232), "edge": Vector3(-0.623, 0.187, -0.759), "elbow": Vector3(0.779, -0.398, -0.838), "q": [1.15, 30.13, 67.50, 49.67, 54.89, -48.54, 6.13]},
			{"t": 0.25, "grip": Vector3(0.115, 0.148, -1.227), "axis": Vector3(0.027, 0.969, 0.247), "edge": Vector3(-0.611, 0.211, -0.763), "elbow": Vector3(0.779, -0.391, -0.834), "q": [1.16, 30.47, 67.26, 49.16, 54.89, -49.52, 5.66]},
			{"t": 0.28, "grip": Vector3(0.124, 0.184, -1.225), "axis": Vector3(0.058, 0.961, 0.270), "edge": Vector3(-0.584, 0.252, -0.772), "elbow": Vector3(0.769, -0.373, -0.823), "q": [1.76, 31.51, 66.94, 47.01, 55.03, -50.76, 4.89]},
			{"t": 0.32, "grip": Vector3(0.121, 0.228, -1.226), "axis": Vector3(0.060, 0.962, 0.265), "edge": Vector3(-0.564, 0.252, -0.787), "elbow": Vector3(0.737, -0.347, -0.805), "q": [3.60, 32.97, 67.13, 42.87, 55.45, -49.45, 4.95]},
			{"t": 0.36, "grip": Vector3(0.108, 0.261, -1.231), "axis": Vector3(0.039, 0.974, 0.222), "edge": Vector3(-0.560, 0.206, -0.803), "elbow": Vector3(0.695, -0.325, -0.786), "q": [6.08, 34.25, 67.87, 38.09, 55.67, -45.99, 6.00]},
			{"t": 0.40, "grip": Vector3(0.091, 0.277, -1.243), "axis": Vector3(0.012, 0.989, 0.149), "edge": Vector3(-0.567, 0.129, -0.814), "elbow": Vector3(0.653, -0.311, -0.771), "q": [8.58, 35.05, 68.98, 33.55, 55.21, -41.75, 7.76]},
			{"t": 0.44, "grip": Vector3(0.075, 0.269, -1.264), "axis": Vector3(-0.006, 0.999, 0.054), "edge": Vector3(-0.581, 0.040, -0.813), "elbow": Vector3(0.621, -0.311, -0.766), "q": [10.51, 35.07, 70.26, 30.13, 53.56, -38.08, 9.97]},
			{"t": 0.47, "grip": Vector3(0.065, 0.243, -1.288), "axis": Vector3(-0.005, 1.000, -0.026), "edge": Vector3(-0.596, -0.024, -0.803), "elbow": Vector3(0.608, -0.322, -0.771), "q": [11.20, 34.39, 71.22, 28.84, 51.25, -36.52, 11.74]},
			{"t": 0.48, "grip": Vector3(0.062, 0.228, -1.299), "axis": Vector3(-0.001, 0.998, -0.056), "edge": Vector3(-0.602, -0.046, -0.797), "elbow": Vector3(0.606, -0.330, -0.776), "q": [11.25, 33.96, 71.56, 28.72, 50.17, -36.26, 12.41]},
			{"t": 0.52, "grip": Vector3(0.048, 0.123, -1.363), "axis": Vector3(0.013, 0.974, -0.226), "edge": Vector3(-0.641, -0.166, -0.750), "elbow": Vector3(0.610, -0.385, -0.813), "q": [10.65, 30.84, 73.41, 29.68, 43.87, -35.62, 16.15]},
			{"t": 0.56, "grip": Vector3(0.036, -0.033, -1.439), "axis": Vector3(0.021, 0.898, -0.439), "edge": Vector3(-0.689, -0.305, -0.657), "elbow": Vector3(0.628, -0.468, -0.862), "q": [9.18, 26.31, 75.67, 32.32, 35.51, -35.59, 20.86]},
			{"t": 0.60, "grip": Vector3(0.032, -0.202, -1.501), "axis": Vector3(0.020, 0.769, -0.639), "edge": Vector3(-0.737, -0.421, -0.529), "elbow": Vector3(0.658, -0.559, -0.907), "q": [7.32, 21.55, 77.86, 35.82, 26.65, -36.17, 25.49]},
			{"t": 0.64, "grip": Vector3(0.032, -0.343, -1.533), "axis": Vector3(0.016, 0.625, -0.781), "edge": Vector3(-0.777, -0.483, -0.403), "elbow": Vector3(0.688, -0.636, -0.938), "q": [5.60, 17.68, 79.52, 39.38, 18.85, -37.34, 29.00]},
			{"t": 0.66, "grip": Vector3(0.032, -0.388, -1.537), "axis": Vector3(0.017, 0.569, -0.822), "edge": Vector3(-0.794, -0.493, -0.357), "elbow": Vector3(0.701, -0.660, -0.947), "q": [4.94, 16.45, 80.00, 40.92, 15.82, -38.15, 30.00]},
			{"t": 0.68, "grip": Vector3(0.032, -0.416, -1.536), "axis": Vector3(0.021, 0.532, -0.846), "edge": Vector3(-0.812, -0.484, -0.325), "elbow": Vector3(0.712, -0.678, -0.953), "q": [4.36, 15.56, 80.00, 42.42, 13.15, -39.15, 30.00]},
			{"t": 0.72, "grip": Vector3(0.032, -0.466, -1.524), "axis": Vector3(0.031, 0.454, -0.891), "edge": Vector3(-0.847, -0.461, -0.264), "elbow": Vector3(0.737, -0.709, -0.963), "q": [3.10, 14.02, 80.00, 45.88, 7.64, -41.73, 30.00]},
			{"t": 0.76, "grip": Vector3(0.031, -0.506, -1.504), "axis": Vector3(0.040, 0.370, -0.928), "edge": Vector3(-0.877, -0.433, -0.210), "elbow": Vector3(0.764, -0.735, -0.970), "q": [1.77, 12.76, 80.00, 49.72, 2.11, -44.87, 30.00]},
			{"t": 0.80, "grip": Vector3(0.032, -0.539, -1.478), "axis": Vector3(0.047, 0.284, -0.958), "edge": Vector3(-0.899, -0.405, -0.164), "elbow": Vector3(0.791, -0.755, -0.975), "q": [0.44, 11.76, 80.00, 53.68, -3.21, -48.29, 30.00]},
			{"t": 0.84, "grip": Vector3(0.034, -0.564, -1.449), "axis": Vector3(0.050, 0.200, -0.978), "edge": Vector3(-0.915, -0.383, -0.125), "elbow": Vector3(0.817, -0.771, -0.978), "q": [-0.82, 11.00, 80.00, 57.51, -8.08, -51.71, 30.00]},
			{"t": 0.88, "grip": Vector3(0.037, -0.583, -1.420), "axis": Vector3(0.051, 0.125, -0.991), "edge": Vector3(-0.926, -0.366, -0.094), "elbow": Vector3(0.840, -0.782, -0.979), "q": [-1.93, 10.45, 80.00, 60.94, -12.28, -54.85, 30.00]},
			{"t": 0.92, "grip": Vector3(0.040, -0.596, -1.395), "axis": Vector3(0.051, 0.065, -0.997), "edge": Vector3(-0.932, -0.355, -0.071), "elbow": Vector3(0.858, -0.790, -0.980), "q": [-2.81, 10.09, 80.00, 63.71, -15.57, -57.44, 30.00]},
			{"t": 0.96, "grip": Vector3(0.042, -0.604, -1.377), "axis": Vector3(0.051, 0.025, -0.998), "edge": Vector3(-0.935, -0.350, -0.056), "elbow": Vector3(0.870, -0.794, -0.980), "q": [-3.39, 9.89, 80.00, 65.56, -17.71, -59.20, 30.00]},
			{"t": 1.00, "grip": Vector3(0.043, -0.607, -1.371), "axis": Vector3(0.051, 0.011, -0.999), "edge": Vector3(-0.936, -0.348, -0.051), "elbow": Vector3(0.874, -0.795, -0.980), "q": [-3.60, 9.82, 80.00, 66.24, -18.48, -59.85, 30.00]},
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
