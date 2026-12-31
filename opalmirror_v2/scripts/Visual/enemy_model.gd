extends Node3D
class_name EnemyModel
## Shows an enemy as a 3D model (a .glb with its own animations) in place of its billboard sprite.
##
## The enemy keeps its Sprite node, so all the code that drives it (frames, tints, hit flashes,
## lunges, the death squash, abilities that hang effects off it) still works. This node hides the
## sprite's quad and copies what happens to the sprite onto the model:
##   - the enemy's current animation -> the model's clip (anim_map renames; "State:anim" keys pick
##     a clip by the state machine's current state, for anims that two abilities share)
##   - attack timing: a clip's strike_at second lands when the sprite's impact frame would
##   - the sprite's tint (modulate), hit flash, glow, scale and position nudges
## and it turns the model to face the player.
##
## It also gives the body its own reactions (Drayton, Dec 20 2026, from the 3D enemy review: the models never
## flinched, showed nothing when held, and died by the sprite's squash):
##   - hit(): a recoil, the body tipping away from the blow on a spring (overshoot and settle), sized by the grade
##   - held by a combo: leaning back, and its clip slowed (no shake: it read as a glitch)
##   - break_free(): a shrug (rears back and squashes, then springs at you) before its attack
##   - death: it leaves the enemy node and plays its own death clip ("die"; a finisher or Flawless kill plays
##     death_heavy_clip if it has one and is knocked along the blow), dropping or drifting to the floor, its glow
##     guttering out and dust thrown up as it lands. Then it goes in its own way (death_end): it pales and crumbles,
##     crumbles to sand, pops into spores or blood, or the sand swallows it. No bodies are left.

@export var scene: PackedScene
## game anim name (or "StateName:anim") -> clip name in the model
@export var anim_map: Dictionary = {}
## clip name -> seconds into the clip where the attack lands (these clips play once and hold)
@export var strike_at: Dictionary = {}
## other clips that play once and hold their last pose (everything else loops)
@export var one_shots: Array[String] = []
## One-shot clips that play to their end when the game goes back to the idle (Vine Lasher `rip`: the attack is over once
## the heads are free, but the vines still have to fall back into their coils). Any other animation cuts them short.
@export var finish_first: Array[String] = []
## the model's own front, in its local space (turned to face the player)
@export var forward := Vector3(0, 0, 1)
@export var model_scale := 1.0
@export var model_offset := Vector3.ZERO
## Meshes (names, "Prefix*" or "*") to outline that the model's builder left without one (Outline.apply).
@export var outline_add: Array[String] = []
## Its skin is already red (the Sentry, the Burrower): EnemyLooks draws the red looks with more contrast.
@export var red_body := false
@export var turn_speed := 5.0
## Top turning speed in rad/s (0: none), for heavy enemies you can circle round (the Geodeback).
@export var max_turn := 0.0
## A part whose +Y is where the mouth points (the Burrower's `Maw`): while one of `aim_clips` plays, the model
## turns so that it points straight at you, not just its front (Drayton, Dec 20 2026: the Burrower's head sits off
## to one side of its middle, so facing you with its front left the mouth looking past you).
@export var aim_part := ""
@export var aim_clips: Array[String] = []
var _aim: Node3D = null
## Seconds to blend from one clip into the next.
@export var blend_time := 0.12
## Clips to swap while the enemy is travelling, e.g. {"idle": "slither"}: the game plays one anim ("walk") whether
## it stands or moves, so the model picks its moving clip from the enemy's speed.
@export var move_map: Dictionary = {}
## Ground speed (m/s) at which a moving clip plays at normal speed.
@export var move_ref_speed := 3.0
## The model's own direction of travel in its moving clips (e.g. a worm crawls along its length), if it differs
## from `forward`. Zero: use `forward`.
@export var move_forward := Vector3.ZERO
## Turn toward the direction of travel while moving (worms, beetles). Off: keep facing the player while it
## moves, for enemies that strafe round you (the toad).
@export var face_travel := true
## Footfalls on a travel clip: clip -> [[phase 0..1 of the clip, Sfx name], ...] (the Opalbuster's feet and fists).
@export var step_sounds: Dictionary = {}
## The limbs that walk (Footwork): what touches the floor -> [upper bone, lower bone, where it touches in its own
## frame, when in the walk's cycle it comes down (0..1), and if not as at
## rest, the way it bends]. Set, its one walk clip is bent to fit whichever way it travels or turns, and feet that are down stay put.
@export var gait: Dictionary = {}
@export var gait_down := 0.5      # how much of the walk's cycle each is on the floor
@export var gait_stride := 0.6    # m each can be carried back under the body before it must step
@export var gait_side := 1.0      # times that when it goes sideways
@export var gait_clear := 0.0     # how far outside its hip a foot in the air keeps (model units; a frog's folded legs)
@export var gait_loose := false    # its walk swings elbows round freely, so keep them as the clip has them
## Degrees you can walk round it before it turns its body to follow, with small steps; its head follows on its own
## (0: the body follows you at once). Off while it attacks.
@export var turn_slack := 0.0
## With face_travel: this near you (m) it faces you even so, and walks sideways or backwards.
@export var face_near := 0.0
## The joints that turn to look at you between attacks -> their share of the turn, and the most degrees to a side and
## up or down.
@export var look: Dictionary = {}
@export var look_most := Vector2(50.0, 30.0)
@export var look_rate := 9.0      # per s; a heavy one's head comes round slower
## Bone name prefix of hanging chains that trail behind the model as it moves and turns (TentacleDrag,
## bones "<prefix><i>_<k>"). Empty: none.
@export var drag_prefix := ""
## Seconds each joint of those chains follows the one above it (TentacleDrag.follow).
@export var drag_follow := 0.0
## Death (Drayton, Dec 20 2026: one topple for every enemy and sinking through the floor looked arcadey and silly):
## the model's own clip, played once and held. A finisher or Flawless kill plays the heavy clip if there is one.
@export var death_clip := "die"
## Bones or nodes a hit snaps, and the most degrees a Solid hit turns each (HitFlinch); the jaw drops open by
## flinch_jaw_deg (negative: it opens the other way). flinch_chain: bone name prefix of a body without parents.
@export var flinch := {}
@export var flinch_jaw := ""
@export var flinch_jaw_deg := 16.0
## The clip it reels in while a stagger stops it (Enemy.is_stunned); "" = none, it idles.
@export var stagger_clip := ""
## Only out of these clips (empty: any): a stagger mustn't pull it out of the ground, its shell or the air.
@export var stagger_from: Array[String] = []
## Joints that roll round while staggered, and how far, for a model without such a clip.
@export var flinch_reel := {}
@export var flinch_chain := ""
@export var death_heavy_clip := ""
## How it reaches the floor if it died above it: "drop" (falls) or "drift" (sinks gently over DRIFT_TIME, in step
## with its clip).
@export var death_fall := "drop"
## Share of the way to the floor a drift covers (the Spore Puffer only sags a little before it bursts).
@export var death_sink := 1.0
## How far a heavy kill knocks the body along the blow (m); an ordinary kill moves it a little.
@export var death_knock := 0.6
## The most degrees a sideways cut spins the body round as it goes down (a rooted one, "swallow": how far round it
## comes down toward the way of the cut). 0: only its joints are thrown.
@export var death_spin := 0.0
## A rooted body whose heavy clip bursts backward: it is turned so that this goes the way of the blow.
@export var death_aim := false
## Seconds into the death clip when the body hits the floor (dust kicked up), and the same in the heavy clip.
@export var death_thud := 0.5
@export var death_thud_heavy := -1.0
## The colour of its dust: thrown up as it lands and what it crumbles into.
@export var death_dust := Color(0.78, 0.67, 0.5)
## A puff of this dust from its middle as it dies (the Spore Puffer's last spores).
@export var death_puff := false
## How the body goes (Drayton, Dec 20 2026: "each enemy should also disappear as part of their animation in a way
## unique to them"):
##   "dry": it pales to death_dust, then crumbles a piece at a time into falling flakes (Scarab)
##   "sand": it crumbles a piece at a time into pouring sand that heaps up and sinks away (Sentry)
##   "spores": it bursts at death_pop s into its clip, leaving its spore cloud (Spore Puffer; pop_damage)
##   "blood": it bursts at death_pop (a few blobs fly, GoopSplat), and the body itself sags, spreads and melts
##            into a pool of goop that seeps into the floor (MELT_SHADER) (Toad)
##   "swallow": the sand churns and pulls it under the floor (Burrower)
##   "shatter": its crystals flare and it trembles, then it bursts apart, every piece flying out, tumbling and
##              shrinking away in crystal chips (the Prism Wisp boss)
##   "collapse": its light goes out and it turns to dead stone by death_break, then that breaks up (GolemCollapse; both Opalbusters)
@export var death_end := "dry"
## Seconds into the death clip when a "spores" or "blood" body bursts.
@export var death_pop := -1.0
## Seconds into the death clip when a "collapse" body comes apart, and the same in the heavy clip.
@export var death_break := 1.0
@export var death_break_heavy := 0.3
## A sound played death_cue_at s into the death (the Spore Puffer's swelling before it bursts, so you know to get away).
@export var death_cue := ""
@export var death_cue_at := -1.0
## Seconds it lies still before it goes (not for bursts).
@export var death_linger := 0.5
## Damage a tick of the "spores" burst's cloud does (set by the enemy's spore ability as it dies; 0: no cloud).
var pop_damage := 0.0
## Parts that belong to the ground, not the body (the Burrower's `Hump` heap): they keep still while the body
## recoils, squashes and shakes, following only its facing, its clip and, slowly, its lunges (Drayton,
## Dec 20 2026: the heap "flinches with it and looks attached to it rather than actually part of the ground").
## A copy outside this node draws each one; the original comes back at death.
@export var ground_parts: Array[String] = []
## Those parts don't turn with it either: they lie as they were when it appeared (the Sentry's fallen stones. Drayton,
## Dec 21 2026: "the crumbling ground at the bottom turns when it turns in a way it shouldn't").
@export var ground_rooted := false
var _ground_home := Transform3D.IDENTITY
var _ground: Array = []          # [original, copy]
## Parts that are loose sand (the Burrower's heap and craters): drawn with LiveSand, so the grain stays put in the
## world while the sand slides off as the body works in it, and a low track (SandTrail) settles behind it as it goes.
@export var live_sand: Array[String] = []
var _sand: ShaderMaterial
var _sand_work := 0.0
var _sand_slide := 0.0
var _sand_push := Vector2.ZERO
var _sand_maw := Vector3.INF
var _track: SandTrail
var _ground_nudge := Vector3.ZERO
var _mound_size := Vector2.ONE   # "swallow": the heap's half-length and half-width over the body (m)
var _old_heaps: Array = []       # ground parts kept through the death clip, shrunk away under the swallow heap

## Recoil spring: tip in radians (world x/z), stiffness and damping (about 0.35 of critical: one overshoot, then it settles).
const SPRING_K := 180.0
const SPRING_C := 9.5
const HIT_KICK := 3.0          # rad/s of tip per unit of hit strength (a Solid hit peaks near 10 degrees)
const TIP_MAX := 0.5
const SQUASH_K := 260.0
const SQUASH_C := 12.0
## Held by a combo: lean back this far (radians), and play its clip this fast.
const HOLD_LEAN := 0.1
const HELD_SPEED := 0.55
## Breaking free: rear back for SHRUG_REAR s of the enemy's BREAK_SHRUG, then spring at the player.
const SHRUG_REAR := 0.2
## Death: fall gravity, the drift's length and start, the knock's length, the glow's fade, how many bodies stay.
const DEATH_FALL := 18.0
const DRIFT_TIME := 2.0
const DRIFT_FROM := 0.3
const KNOCK_TIME := 0.45
const ORDINARY_KNOCK := 0.15
## How each weapon's killing blow leaves the body (Drayton approved the animation review, Dec 29 2026), on top of its
## own death clip: carry = how far it goes along the blow, spin = how much a sideways cut turns it, crush = how far a
## downward one flattens it, throw = how far its head and limbs go (times a Solid hit's flinch).
const DEATH_BLOWS := {
	"sickle": {"carry": 0.8, "spin": 1.2, "crush": 0.3, "throw": 1.5},
	"hatchet": {"carry": 1.0, "spin": 1.0, "crush": 0.6, "throw": 1.6},
	"pick": {"carry": 0.8, "spin": 0.6, "crush": 0.6, "throw": 1.7},
	"spear": {"carry": 1.5, "spin": 0.5, "crush": 0.3, "throw": 1.4},
	"maul": {"carry": 1.5, "spin": 0.8, "crush": 1.3, "throw": 2.0},
	"": {"carry": 1.0, "spin": 0.4, "crush": 0.0, "throw": 1.1},      # a spell, a bash, a burn
}
const KILL_KNOCK := 0.32        # m an ordinary kill carries the body, times the weapon's carry
const BLOW_FRESH := 0.3         # s: a death later than this wasn't the blow's (poison, a burn)
const HOP := 2.4                # m/s a rising cut lifts a light body
const SWAY_TIME := 1.0          # s a rooted body takes to come round as it falls
const AIM_MOST := 1.05          # rad (death_aim)
const GLOW_FADE := 1.2
const DRY_TIME := 0.9            # "dry": paling to dust before it crumbles
const PIECE_TIME := 0.45         # each piece crumbling away
const CRUMBLE_SPREAD := 1.1      # the pieces start over this long, the deepest (legs, shards) first
const MOUND_TIME := 1.1          # "sand": the heap sinking away after the last piece
const SWALLOW_TIME := 1.8        # "swallow": pulled under
const MELT_TIME := 3.6          # "blood": the burst body slumping into a pool of goop (Drayton: a little slower than 2.4)
const MELT_SEEP := 2.2           # then the pool seeping down into the floor
const CHUNK := 0.6               # "shatter": how big the pieces of a one-piece body are, in the model's own metres
const SHATTER_FLARE := 0.45      # "shatter": the crystals flare and the body trembles before it bursts
const SHATTER_SPREAD := 0.12     # every piece bursts within this
const SHATTER_FLY := 0.55        # each piece flying out and shrinking away
const SHATTER_COL := Color(1.0, 0.45, 0.72)
const SPORE_CLOUD := preload("res://scripts/World/spore_cloud.gd")

var enemy: Node3D
var sprite: Node3D
var ap: AnimationPlayer
const HitFlinch := preload("res://scripts/Visual/hit_flinch.gd")
var _flinch: HitFlinch
const Footwork := preload("res://scripts/Visual/footwork.gd")
var _feet: Footwork
const EYES := 0.6                # m: your eyes over your middle
const STEP_ROUND := 3.2          # rad/s: how fast it comes round on its feet
var _spin := 0.0                 # rad/s its body is turning at
var _stepping := false           # turning on the spot, on its feet
var _turning := false            # you've gone past turn_slack: it comes round
var _cut_clip := ""              # the clip a stagger broke into, and where, to go on from there
var _cut_at := 0.0
var _model: Node3D
var _clip := ""
## clip name -> seconds into it that it starts from (AbDuel: a shorter wind-up of the same blow).
var start_at := {}
var _game_anim := ""
var _last_t := 0.0
var _mats: Array = []          # [material, base albedo, base emission energy, emission on?, base emission colour]
## Lifts the body, not its ground parts (m): how far a counter has hauled the Elder Burrower out of its heap.
var raise := 0.0
## Set by abilities that take the enemy out of sight (the Burrower underground): the model stays hidden.
var hidden := false
var _home := Vector3.INF
## The enemy's size next to its normal self (Enemy.size: a Splitting elite's copies, Bulwark), kept through its death.
var _size := 1.0
var _tint := Color.WHITE
var _flashing := false
var _glow := 1.0
## An attack's own colour on the glowing parts, alpha = how far (the Wrecker's breaker red; EnemyAbility.BREAKER_COLOR).
var glow_tint := Color(0, 0, 0, 0)
var _glow_tint := Color(0, 0, 0, 0)
var _tip := Vector2.ZERO        # the recoil/lean tip (world x, z), radians
var _tip_v := Vector2.ZERO
var _sq := 0.0                  # + stretched up, - squashed
var _sq_v := 0.0
var _blow := Vector3.ZERO       # direction of the last hit (for the death)
var _blow_at := Vector3.INF     # where it landed,
var _blow_way := Vector3.ZERO   # the way it really went, up and down too (ZERO: not a melee hit)
var _blow_t := 0.0              # and when (s, this node's clock)
var _clock := 0.0
var _turn := 0.0                # rad the killing blow turns the body, over _turn_time
var _turn_time := 0.5
var _hop_v := 0.0               # m/s up from a rising cut
var _way := {}                  # what the weapon that killed it does to a body (DEATH_BLOWS)
var _shrug := -1.0              # s into a break-free shrug (< 0: none)
var _box := AABB()              # the model's bounds in this node's space
var _heavy := false             # the last hit was a finisher or Flawless
var _dozing := false
var _dead := false
var _death_t := 0.0
var _death_base := Vector3.ZERO  # where this node was when it died
var _death_len := 1.0            # the death clip's length
var _thud := -1.0                # seconds in when it hits the floor (< 0: done)
var _knock := Vector3.ZERO       # where the blow carries it, in all
var hurled := Vector3.ZERO       # ...instead, when it is thrown (Domino, Reflections)
var _fall := 0.0
var _fall_v := 0.0
var _fallen := 0.0
var _end := -1.0                 # s into going away (< 0: not yet)
var _floor_y := 0.0
var _whole: Array = []           # "shatter": the skinned body, until its chunks take over
var _pieces: Array = []          # crumbling: [MeshInstance3D, base transform, start s, centre (local), burst done]
var _mound: MeshInstance3D       # "sand": the heap the pieces pour into
var _dust_t := 0.0
var _sounded := false
var _collapse: GolemCollapse     # "collapse": its stones
var _breaks_at := 1.0            # "collapse": s into the death
var _pale: ImageTexture           # "collapse": how far it has turned to stone (GolemCollapse.pale)
var _cracks := 0                 # "collapse": sounds of it giving way so far
var _melt_mats: Array = []       # "blood": the body's melt materials (MELT_SHADER)
var _melt_drip := 0.0

## "blood": the body sags and spreads into a lumpy pool on the floor, the high parts falling furthest and
## unevenly, then the pool sinks into the floor. Drawn in world space from the held last pose (skinned too).
const MELT_SHADER := """
shader_type spatial;
render_mode skip_vertex_transform, cull_disabled;
uniform sampler2D tex : source_color, filter_nearest;
uniform vec4 goop : source_color = vec4(0.4, 0.09, 0.06, 1.0);
uniform float melt = 0.0;          // 0 body .. 1 pool
uniform float seep = 0.0;          // 0 pool .. 1 gone into the floor
uniform float floor_y = 0.0;
uniform vec3 mid = vec3(0.0);
uniform float height = 1.0;
uniform float spread = 0.45;
uniform float size = 1.0;          // next to a normal one: the lumps and the pool's depth follow it
varying float v_e;
void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float h = max(w.y - floor_y, 0.0);
	float hn = clamp(h / height, 0.0, 1.0);
	vec2 r = w.xz - mid.xz;
	vec3 q = w / size;
	float lump = sin(q.x * 5.3 + 1.7) * sin(q.z * 4.1 - 0.6) + 0.5 * sin((q.x - q.z) * 8.0);
	// the top goes first and everything slumps unevenly
	float e = clamp(melt * 1.35 - 0.35 * (1.0 - hn) + 0.18 * lump * melt * (1.0 - melt), 0.0, 1.0);
	e = e * e * (3.0 - 2.0 * e);
	float pool_h = (0.03 + 0.11 * hn * (0.8 + 0.25 * lump)) * size;
	float nh = mix(h, pool_h, e);
	float give = e * (1.0 - e) * 4.0;                // 1 halfway through its slump
	nh += 0.035 * size * sin(TIME * 9.0 + q.x * 7.0 + q.z * 5.0) * give;   // quivering as it gives way
	// it malforms on the way down: lumps bulge out and others sag in, sliding off to one side
	vec2 side = vec2(sin(q.y * 6.0 + q.x * 3.0), cos(q.y * 5.0 - q.z * 3.0));
	vec2 nr = r * (1.0 + e * spread * (1.15 - 0.6 * hn) * (1.0 + 0.3 * lump) + 0.25 * lump * give);
	nr += side * 0.12 * size * give * hn;
	nr *= 1.0 - 0.35 * seep;
	nh -= seep * (0.3 + 0.1 * hn);
	vec3 wn = vec3(mid.x + nr.x, floor_y + nh, mid.z + nr.y);
	vec3 up = normalize(mix(n, vec3(0.0, 1.0, 0.0), e * 0.85));
	v_e = e;
	VERTEX = (VIEW_MATRIX * vec4(wn, 1.0)).xyz;
	NORMAL = normalize((VIEW_MATRIX * vec4(up, 0.0)).xyz);
}
void fragment() {
	vec3 c = texture(tex, UV).rgb;
	vec3 wet = mix(c * vec3(0.75, 0.6, 0.5), goop.rgb, 0.45);     // its own skin, darkened and bloodied
	ALBEDO = mix(c, wet, v_e);
	ROUGHNESS = mix(0.9, 0.12, v_e);
	SPECULAR = mix(0.5, 0.9, v_e);
}
"""


const FOE_LAYER := 1 << 10       # enemies' models are also on this one, so a light can be for them alone (RuinLook._foe_light)


func _ready() -> void:
	enemy = get_parent() as Node3D
	if "model" in enemy:
		enemy.set("model", self)
	sprite = enemy.get_node_or_null("Sprite") as Node3D
	_model = scene.instantiate() as Node3D
	Outline.apply(_model, outline_add, Outline.NEAR_ENEMY)
	for mi in _model.find_children("Shell*", "MeshInstance3D", true, false):
		Outline.outline_only(mi as MeshInstance3D)      # a shard block's outline, as one block (sand_sentry)
	for mi in _model.find_children("Bit*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).visible = false          # what its blocks break into, swapped in at death (sentry_rig.py)
	add_child(_model)
	_model.position = model_offset
	_model.scale = Vector3.ONE * model_scale
	var aps := _model.find_children("*", "AnimationPlayer", true, false)
	ap = aps[0] if aps.size() else null
	if drag_prefix != "":
		for sk in _model.find_children("*", "Skeleton3D", true, false):
			var drag := TentacleDrag.new()
			drag.prefix = drag_prefix
			drag.follow = drag_follow
			sk.add_child(drag)
	if not flinch.is_empty():
		var sks := _model.find_children("*", "Skeleton3D", true, false)
		if sks.size():
			_flinch = HitFlinch.new()
			_flinch.parts = flinch
			_flinch.jaw = flinch_jaw
			_flinch.jaw_deg = flinch_jaw_deg
			_flinch.chain = flinch_chain
			_flinch.reel = flinch_reel
			_flinch.model = _model
			_flinch.look = look
			_flinch.look_most = Vector2(deg_to_rad(look_most.x), deg_to_rad(look_most.y))
			_flinch.look_rate = look_rate
			_flinch.forward = forward
			sks[0].add_child(_flinch)
			_flinch.setup(ap)
	if not gait.is_empty() and ap and not move_map.is_empty():
		_feet = Footwork.new()
		_feet.clip = move_map.values()[0]
		_feet.limbs = gait
		_feet.down = gait_down
		_feet.stride_most = gait_stride
		_feet.side_most = gait_side
		_feet.clear = gait_clear
		_feet.loose = gait_loose
		_feet.pace = move_ref_speed
		var body := _model.find_children("*", "Skeleton3D", true, false)[0]
		body.add_child(_feet)
		body.move_child(_feet, 0)                      # before a hit bends it
		_feet.setup(ap, scene.resource_path)
	if ap:
		for nm in ap.get_animation_list():
			var a := ap.get_animation(nm)
			a.loop_mode = Animation.LOOP_NONE if (strike_at.has(nm) or one_shots.has(nm)) else Animation.LOOP_LINEAR
	if live_sand.size():
		_sand = LiveSand.material(death_dust)           # one for all of it; set before the body's materials are gathered,
		for nm in live_sand:                            # so hits don't flash it and nothing outlines it
			var part := _model.find_child(nm, true, false) as MeshInstance3D
			if part:
				part.material_override = _sand
				part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for mi in _model.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		m.layers |= FOE_LAYER
		for s in m.mesh.get_surface_count():
			var mat := m.get_active_material(s)
			if mat is StandardMaterial3D:
				var own := (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
				if own.texture_filter == BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS:
					own.albedo_texture = _mipped(own.albedo_texture)
				m.set_surface_override_material(s, own)
				_mats.append([own, own.albedo_color, own.emission_energy_multiplier, own.emission_enabled, own.emission])
	if sprite:
		_home = sprite.position
		(sprite as VisualInstance3D).layers = 0                 # no camera draws the quad; its children (effects) still show
		(sprite as GeometryInstance3D).transparency = 1.0
		(sprite as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if aim_part != "":
		_aim = _model.find_child(aim_part, true, false) as Node3D
	_face(true, 0.0)
	if death_end == "collapse":
		GolemCollapse.prepare(_model)
		GolemCollapse.pale(_mats, 0.0, null)
	_box = _bounds()
	_ground_home = _model.transform
	for nm in ground_parts:
		var src := _model.find_child(nm, true, false) as MeshInstance3D
		if src == null:
			continue
		var copy := MeshInstance3D.new()
		copy.name = "Ground" + nm
		copy.mesh = src.mesh
		for i in src.mesh.get_surface_count():
			copy.set_surface_override_material(i, src.get_active_material(i))
		copy.material_override = src.material_override
		copy.cast_shadow = src.cast_shadow
		copy.layers = src.layers
		var line := src.get_node_or_null(Outline.NODE_NAME)
		if line:
			copy.add_child(line.duplicate())            # its outline goes with it (the Sentry's rubble)
		enemy.add_child.call_deferred(copy)
		src.visible = false
		_ground.append([src, copy])


## The texture with smaller copies of itself for when it is far away. A model that asks for them (glb_kit's `mip`) comes
## out of the importer without any, and its fine detail would flicker at a distance.
static var _mips := {}


static func _mipped(tex: Texture2D) -> Texture2D:
	if tex == null or _mips.has(tex):
		return _mips.get(tex)
	var img := tex.get_image()
	var out := tex
	if img and not img.has_mipmaps() and not img.is_compressed():
		img.generate_mipmaps()
		out = ImageTexture.create_from_image(img)
	_mips[tex] = out
	return out


func _process(delta: float) -> void:
	_clock += delta
	if _end >= 0.0:
		_end_step(delta)
		return
	if _dead:
		if _flinch:
			_flinch.watch(delta, Vector3.ZERO, false)
			_flinch.step(delta, false, false)       # the blow that killed it springs back as it falls
		_die_step(delta)
		return
	if sprite == null or not is_instance_valid(sprite):
		return
	if enemy.get("is_dead"):
		_start_death()
		return
	var held: bool = enemy.has_method("body_held") and enemy.body_held()
	if _flinch:
		_flinch.step(delta, held, enemy.has_method("is_stunned") and enemy.is_stunned()
				and (stagger_from.is_empty() or _clip in stagger_from))
	if not _dozing:
		_play()
		if held and ap:
			ap.speed_scale = 0.0         # a hit's freeze or ice stops its clip as well (_play sets it going again)
		if not held:
			var yaw := _model.rotation.y
			_face(false, delta)
			_spin = angle_difference(yaw, _model.rotation.y) / maxf(delta, 0.0001)
		if _feet:
			_walk_step(delta, held)
		if _flinch and not held:
			var you := enemy.get("player") as Node3D
			_flinch.watch(delta, you.global_position + Vector3.UP * EYES if you else Vector3.ZERO, you != null and _watching())
	_react(delta)
	_paint()
	_work_sand(delta)


## Eyes shut, dark and dead still, like a statue (Enemy.doze); then they open and it stirs. The lids' shut pose is read off the
## idle clip's own blinks.
func doze(on: bool) -> void:
	_dozing = on
	if sprite is BillboardSprite:
		if on:
			(sprite as BillboardSprite).glow = 0.0
		else:
			create_tween().tween_property(sprite, "glow", 1.0, 0.35).from(3.0)
	if ap == null:
		return
	if not on:
		_clip = ""
		return
	var clip := _clip_for(String(enemy.get("idle_anim")))
	ap.play(clip)
	ap.pause()
	var lids: Array = _model.find_children("Lid*", "Node3D", true, false)
	var shut: Array = lids.map(func(l) -> Quaternion: return l.quaternion)
	var far: Array = lids.map(func(_l) -> float: return 0.0)
	var n := 150
	for k in n:
		ap.seek(ap.current_animation_length * k / n, true)
		for i in lids.size():
			var a: float = lids[i].quaternion.angle_to(Quaternion.IDENTITY)
			if a > far[i]:
				far[i] = a
				shut[i] = lids[i].quaternion
	ap.seek(0.0, true)
	ap.stop(true)
	for i in lids.size():
		lids[i].quaternion = shut[i]


## A landed hit: the body tips away along `dir` (world, flattened), `strength` about 1 for a Solid hit.
## Heavier enemies tip less; one that is running out of poise tips more, so the hold visibly wears it down.
## `heavy`: a finisher or a Flawless hit (if it kills, the heavy death).
## `at` and `blow`: where the blow landed and the way it really went (up and down too), for the part that flinches.
func hit(dir: Vector3, strength: float, heavy: bool = false, at := Vector3.INF, blow := Vector3.ZERO) -> void:
	if _flinch and not _dead:
		if at == Vector3.INF:
			at = enemy.call("center") if enemy.has_method("center") else enemy.global_position
		_flinch.strike(at, blow if blow != Vector3.ZERO else dir, strength, float(enemy.get("winding")) > 0.0)
	dir.y = 0.0
	if dir.length() < 0.01 or _dead:
		return
	dir = dir.normalized()
	_blow = dir
	_heavy = heavy
	_blow_at = at
	_blow_way = blow
	_blow_t = _clock
	var resist: float = 1.0 - 0.4 * float(enemy.get("knockback_resist"))
	var worn: float = 1.0 + 0.5 * (1.0 - float(enemy.call("poise_frac"))) if enemy.has_method("poise_frac") else 1.0
	_tip_v += Vector2(dir.x, dir.z) * HIT_KICK * strength * resist * worn
	_sq_v -= 2.5 * strength * resist


## Out of poise: a shrug before its attack (Enemy.BREAK_SHRUG).
## Bear down: a quick squash that springs back (the Elder Geodeback driving its crystal wall up, AbShellPhase).
func press(v: float) -> void:
	_sq_v -= v


func break_free() -> void:
	_shrug = 0.0


## Springs, hold lean and shrug; then this node's transform (the sprite's nudges and
## scale, times the tip and squash).
func _react(delta: float) -> void:
	var away := Vector3.ZERO
	if enemy.has_method("direction_to_player"):
		away = -(enemy.direction_to_player() as Vector3)
		away.y = 0.0
		away = away.normalized() if away.length() > 0.01 else Vector3.ZERO
	var held: bool = enemy.has_method("is_held") and enemy.is_held()
	var pf: float = enemy.poise_frac() if enemy.has_method("poise_frac") else 1.0
	var tip_to := Vector2.ZERO
	var sq_to := 0.0
	if held:
		var lean := HOLD_LEAN * (0.6 + 0.4 * (1.0 - pf))
		tip_to = Vector2(away.x, away.z) * lean
	if _shrug >= 0.0:
		var was := _shrug
		_shrug += delta
		if _shrug < SHRUG_REAR:
			tip_to = Vector2(away.x, away.z) * 0.14            # rears back, gathering itself
			sq_to = -0.12
		elif was < SHRUG_REAR:
			_tip_v -= Vector2(away.x, away.z) * HIT_KICK * 1.4  # ...and throws itself at you
			_sq_v += 4.0
		if _shrug > 0.6:
			_shrug = -1.0
	# the springs, in small steps so a slow frame can't blow them up
	var left := minf(delta, 0.1)
	while left > 0.0:
		var dt := minf(left, 1.0 / 120.0)
		left -= dt
		_tip_v += (-SPRING_K * (_tip - tip_to) - SPRING_C * _tip_v) * dt
		_tip += _tip_v * dt
		_sq_v += (-SQUASH_K * (_sq - sq_to) - SQUASH_C * _sq_v) * dt
		_sq += _sq_v * dt
	if _tip.length() > TIP_MAX:
		_tip = _tip.normalized() * TIP_MAX
	_sq = clampf(_sq, -0.3, 0.3)
	# held: the clip slows (strike_in is 99 when nothing is coming), but not while a committed wind-up plays:
	# its strike is timed to the clip
	var si: float = float(enemy.get("strike_in")) if "strike_in" in enemy else 99.0
	if ap and held and float(enemy.get("winding")) <= 0.0 and si >= 50.0:
		ap.speed_scale *= HELD_SPEED
	# nudges the code gives the sprite (lunges, hit shake) and its scale (blink); the death squash is ours now
	_size = _enemy_size()
	position = sprite.position - _rest_spot() + Vector3.UP * raise
	visible = sprite.visible and not hidden
	var sc: Vector3 = sprite.scale
	var stretch := Vector3(sc.x * (1.0 - 0.5 * _sq), sc.y * (1.0 + _sq), sc.z * (1.0 - 0.5 * _sq))
	var axis := Vector3(_tip.y, 0.0, -_tip.x)       # UP x tip direction: tips the top toward the tip
	var b := Basis.from_scale(stretch)
	if axis.length() > 0.0001:
		b = Basis(enemy.global_basis.inverse() * axis.normalized(), _tip.length()).orthonormalized() * b
	transform.basis = b
	_ground_step(delta)


func _enemy_size() -> float:
	return float(enemy.get("size")) if "size" in enemy else 1.0


## Where the sprite rests at this size (Enemy._resize moves it up or down; the model's feet stay on the ground).
func _rest_spot() -> Vector3:
	return Vector3(_home.x, _home.y * _size, _home.z)


## The ground parts' copies: where the clip puts them in the model, without this node's recoil and shake.
func _ground_step(delta: float) -> void:
	if _ground.is_empty():
		return
	var nudge := sprite.position - _rest_spot()
	nudge.y = 0.0
	_ground_nudge = _ground_nudge.lerp(nudge, minf(delta * 6.0, 1.0))
	var rest := Transform3D(Basis.from_scale(Vector3.ONE * _size), _ground_nudge) * (_ground_home if ground_rooted else _model.transform)
	var inv := _model.global_transform.affine_inverse()
	for g in _ground:
		var src := g[0] as MeshInstance3D
		var copy := g[1] as MeshInstance3D
		copy.visible = visible
		copy.transform = rest * (inv * src.global_transform)


## The model's bounds in this node's space (for the death: how far it falls, how deep it sinks).
func _bounds() -> AABB:
	var box := AABB()
	var first := true
	var inv := global_transform.affine_inverse()
	for mi in _model.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		var bb: AABB = (inv * m.global_transform) * m.get_aabb()
		box = bb if first else box.merge(bb)
		first = false
	return box


func _start_death() -> void:
	_dead = true
	_size = _enemy_size()
	for g in _ground:
		(g[0] as Node3D).visible = true             # the heap goes with the body now
		if ground_rooted and (g[1] as Node3D).is_inside_tree():
			(g[0] as Node3D).global_transform = (g[1] as Node3D).global_transform
		(g[1] as Node).queue_free()
		if death_end == "swallow":
			_old_heaps.append(g[0])
	_ground.clear()
	# the floor below it, so one killed in mid-leap falls instead of dying in the air
	var floor_y: float = float(enemy.call("floor_below")) if enemy.has_method("floor_below") else enemy.global_position.y
	var dir := _blow
	if dir == Vector3.ZERO and enemy.has_method("direction_to_player"):
		dir = -(enemy.direction_to_player() as Vector3)
	if HitFlinch.on and _clock - _blow_t < BLOW_FRESH and Vector2(_blow_way.x, _blow_way.z).length() > 0.05:
		dir = _blow_way                  # the way it really went: a chop drives it away from you, not to the side
	dir.y = 0.0
	dir = dir.normalized() if dir.length() > 0.01 else Vector3.BACK
	# outlive the enemy node (it frees itself 0.4 s after dying): carry on in the level
	var lvl := enemy.get_parent()
	if lvl:
		reparent(lvl, true)
	for mi in _model.find_children("Shell*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).visible = false         # the block breaks up: its one outline goes
	for mi in _model.find_children("Bit*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).visible = true          # each block gives way to its pieces, which are cut from it
		var whole := part("Block" + String(mi.name).trim_prefix("Bit").rstrip("0123456789"))
		if whole:
			whole.visible = false
	_paint(true)
	_death_base = global_position
	# the model's own origin is its feet (or, for a floater, where its feet hang): bring that down to the floor
	_floor_y = floor_y
	_fall = maxf(_model.global_position.y - floor_y, 0.0)
	if death_fall == "drift":
		_fall *= death_sink
	var fresh := _clock - _blow_t < BLOW_FRESH
	var heavy := _heavy and _blow != Vector3.ZERO and (fresh or not HitFlinch.on)
	var clip := death_clip
	if heavy and death_heavy_clip != "" and ap and ap.has_animation(death_heavy_clip):
		clip = death_heavy_clip
	_breaks_at = death_break_heavy if clip == death_heavy_clip else death_break
	_thud = death_thud_heavy if clip == death_heavy_clip and death_thud_heavy >= 0.0 else death_thud
	if ap and ap.has_animation(clip):
		var a := ap.get_animation(clip)
		a.loop_mode = Animation.LOOP_NONE
		_death_len = a.length
		ap.speed_scale = 1.0
		ap.play(clip, 0.08)
	else:
		_death_len = 0.6
		if ap:
			ap.speed_scale = 0.0                       # no death clip: it freezes where it was
	# the blow carries the body a little (a heavy kill throws it), never through a wall
	var dist := death_knock if heavy else minf(ORDINARY_KNOCK, death_knock)
	if HitFlinch.on:
		dist = _felled(dir, dist, heavy, fresh, clip == death_heavy_clip)
	if dist > 0.0:
		var from := Vector3(_death_base.x, floor_y + 0.5, _death_base.z)
		var q := PhysicsRayQueryParameters3D.create(from, from + dir * (dist + 0.5), 1)
		var hitw := get_world_3d().direct_space_state.intersect_ray(q)
		if hitw:
			dist = clampf(from.distance_to(hitw.position) - 0.5, 0.0, dist)
	_knock = hurled if hurled != Vector3.ZERO else dir * dist
	if death_puff:
		FX.puffs(get_parent(), enemy.call("center") if enemy.has_method("center") else global_position,
				death_dust, 30 if heavy else 20, 2.2, 0.22, -0.6, 1.2)


## The killing blow's own mark on the death: which way and how far the body is carried, spun, flattened or lifted and
## its head and limbs thrown. The clip, its landing and anything that bursts keep their times. Returns the distance.
func _felled(dir: Vector3, dist: float, heavy: bool, fresh: bool, bursts: bool) -> float:
	var melee := fresh and _blow_way != Vector3.ZERO
	var w = Game.equipped.get("head")
	_way = DEATH_BLOWS.get(str(w.type) if melee and w != null else "", DEATH_BLOWS[""])
	var light := 1.0 - 0.6 * float(enemy.get("knockback_resist"))
	var way := _blow_way.normalized() if melee else dir
	if _flinch and fresh:
		var mid: Vector3 = enemy.call("center") if enemy.has_method("center") else global_position
		_flinch.last(_blow_at if _blow_at != Vector3.INF else mid, way, float(_way.throw) * (1.15 if heavy else 1.0))
	if not melee:
		return dist
	if death_spin > 0.0:
		# a cut across the near side drags that side with it; one through the middle, or straight at it, doesn't turn it
		var arm := _blow_at - global_position
		arm.y = 0.0
		var pull := arm.normalized().cross(way).y if arm.length() > 0.05 else 0.0
		_turn = deg_to_rad(death_spin) * clampf(pull * 1.3, -1.0, 1.0) * float(_way.spin) * (1.0 if heavy else 0.7)
		_turn_time = SWAY_TIME if death_end == "swallow" else 0.6
		if way.y > 0.35:
			_hop_v = HOP * light * way.y
	elif death_aim and bursts:
		var back := -(global_basis * _model.basis * forward)
		_turn = clampf(angle_difference(atan2(back.x, back.z), atan2(dir.x, dir.z)), -AIM_MOST, AIM_MOST)
		_turn_time = 0.12
	if way.y < -0.3:
		_sq_v -= 9.0 * float(_way.crush) * -way.y * light
	return minf((death_knock if heavy else KILL_KNOCK) * float(_way.carry), death_knock * 1.5)


func _die_step(delta: float) -> void:
	_death_t += delta
	# the fall: dropped like a stone, or (a floater) sinking over DRIFT_TIME in step with its clip
	if death_fall == "drift":
		var span := DRIFT_TIME if death_pop < 0.0 else minf(DRIFT_TIME, death_pop - DRIFT_FROM)
		var u := clampf((_death_t - DRIFT_FROM) / maxf(span, 0.1), 0.0, 1.0)
		_fallen = _fall * u * u * (3.0 - 2.0 * u)
	elif _fallen < _fall:
		_fall_v += DEATH_FALL * delta
		_fallen = minf(_fallen + _fall_v * delta, _fall)
		if _fallen >= _fall and _fall > 0.3:
			_thud = minf(_thud, _death_t)              # hit the floor before the clip's own thud
	var k := clampf(_death_t / KNOCK_TIME, 0.0, 1.0)
	var hop := maxf(_hop_v * _death_t - 0.5 * DEATH_FALL * _death_t * _death_t, 0.0)
	global_position = _death_base + _knock * (1.0 - (1.0 - k) * (1.0 - k)) + Vector3.UP * (hop - _fallen)
	# the recoil tip and squash settle out
	_tip = _tip.lerp(Vector2.ZERO, minf(delta * 8.0, 1.0))
	_sq = lerpf(_sq, 0.0, minf(delta * 8.0, 1.0))
	var axis := Vector3(_tip.y, 0.0, -_tip.x)
	var b := Basis.from_scale(Vector3(1.0 - 0.5 * _sq, 1.0 + _sq, 1.0 - 0.5 * _sq) * _size)
	if axis.length() > 0.0001:
		b = Basis(axis.normalized(), _tip.length()).orthonormalized() * b
	if _turn != 0.0:
		var u := clampf(_death_t / _turn_time, 0.0, 1.0)
		b = b * Basis(Vector3.UP, _turn * (smoothstep(0.0, 1.0, u) if death_end == "swallow" else 1.0 - pow(1.0 - u, 3.0)))
	transform.basis = b
	# dust where it lands
	if _thud >= 0.0 and _death_t >= _thud:
		_thud = -1.0
		var at := global_position
		var r := 0.5 * maxf(_box.size.x, _box.size.z) * global_basis.get_scale().x
		FX.puffs(get_parent(), at + Vector3.UP * 0.15, death_dust, 22 if _knock.length() > ORDINARY_KNOCK + 0.01 else 14,
				2.4, 0.2, -5.0, 0.9)
		FX.dust_ring(get_parent(), at, clampf(r * 0.8, 0.5 * _size, 1.6))
	if death_end == "collapse":
		_petrify()
		if _death_t >= _breaks_at:
			_begin_end()
		return
	# the glow gutters out: a flicker as it fades
	var g := clampf(_death_t / GLOW_FADE, 0.0, 1.0)
	var flick := 0.75 + 0.25 * sin(_death_t * 47.0)
	for e in _mats:
		if e[3]:
			(e[0] as StandardMaterial3D).emission_energy_multiplier = float(e[2]) * (1.0 - g) * (flick if g < 1.0 else 1.0)
	if death_cue != "" and death_cue_at >= 0.0 and _death_t >= death_cue_at:
		death_cue_at = -1.0
		Sfx.play_at(death_cue, global_position + Vector3.UP * 0.5, 2.0)
	if death_pop >= 0.0 and (death_end == "spores" or death_end == "blood"):
		if _death_t >= death_pop:
			_burst()
		return
	if _death_t > maxf(_death_len, DRIFT_FROM + DRIFT_TIME if death_fall == "drift" else 0.0) + death_linger \
			and _fallen >= _fall - 0.001 and k >= 1.0 and g >= 1.0:
		_begin_end()


## "collapse": the light gutters out of it as it goes down, then it turns to dead stone, cracking.
func _petrify() -> void:
	if _pale == null:
		_pale = ImageTexture.create_from_image(Image.create(1, 1, false, Image.FORMAT_L8))
	var heavy := _breaks_at == death_break_heavy
	var out := smoothstep(0.1, 0.5 if heavy else 0.62, _death_t / _breaks_at)
	var stone := smoothstep(0.3 if heavy else 0.55, 0.95, _death_t / _breaks_at)
	if stone > 0.0:
		GolemCollapse.pale(_mats, stone, _pale)
		for e in _mats:
			(e[0] as StandardMaterial3D).emission_energy_multiplier = 0.0
	else:
		for e in _mats:
			if e[3]:
				(e[0] as StandardMaterial3D).emission_energy_multiplier = float(e[2]) * (1.0 - out) \
						* (1.0 + 0.45 * out * sin(_death_t * 47.0) * sin(_death_t * 19.0))
	if stone > 0.25 + 0.18 * _cracks and _cracks < 4:
		_cracks += 1
		var at := part_point("Torso", global_position + Vector3.UP * 0.8) + Vector3(randf_range(-0.6, 0.6), randf_range(-0.1, 0.4), randf_range(-0.6, 0.6)) * _size
		FX.debris(get_parent(), at, death_dust.darkened(0.3), 4 + 2 * _cracks, 2.2, 0.08, -10.0, 0.6)
		FX.puffs(get_parent(), at, death_dust, 2, 0.8, 0.14, -0.4, 0.6)
		Sfx.play_at("crumble_block", at, -9.0 + 1.5 * _cracks, 1.5 - 0.12 * _cracks)

# ---------------------------------------------------------------- going away

func _begin_end() -> void:
	if is_instance_valid(enemy) and enemy is Enemy and (enemy as Enemy).looks:
		(enemy as Enemy).looks.drop_glow()
	_end = 0.0
	if ap:
		ap.pause()                                     # hold the last pose; the pieces are ours now
	if death_end == "shatter":
		_shatter_begin()
	elif death_end == "collapse":
		_collapse = GolemCollapse.begin(self, _knock * (4.5 if _breaks_at == death_break_heavy else 0.0))   # (hides the body when its stones are cut)
	elif death_end == "dry" or death_end == "sand":
		_pieces.clear()
		var deep := 0
		var found: Array = []
		for mi in _model.find_children("*", "MeshInstance3D", true, false):
			var m := mi as MeshInstance3D
			if m.name == Outline.NODE_NAME or not m.is_visible_in_tree():   # a part's outline goes with its part
				continue
			var d := 0
			var n: Node = m
			while n and n != _model:
				d += 1
				n = n.get_parent()
			deep = maxi(deep, d)
			found.append([m, d])
		for f in found:
			var m: MeshInstance3D = f[0]
			# the deepest parts (legs, shards) go first, the trunk last, with some scatter
			var start := CRUMBLE_SPREAD * (0.65 * float(deep - int(f[1])) / maxf(float(deep - 1), 1.0) + 0.35 * randf())
			if death_end == "dry":
				start += DRY_TIME
			var mid := m.get_aabb().get_center()
			if death_end == "sand" and m.skin != null:
				mid.y = m.get_aabb().position.y            # its box is the standing pose's: it shrinks into the floor, not the air
			_pieces.append([m, m.transform, start, mid, false])
		if death_end == "sand":
			_mound = _make_mound()
			get_parent().add_child(_mound)
			_mound.global_position = Vector3(global_position.x, _floor_y, global_position.z)
			_mound.scale = Vector3(0.01, 0.01, 0.01)
	elif death_end == "swallow":
		Sfx.play_at("burrow", global_position)
		# no dust (Drayton, Dec 20 2026: the burrow's particles and rings should go): a heap of sand churns
		# over the hole as it's pulled under, then settles flat
		# it covers the whole body lying on the floor, not just its base (Drayton, Dec 21 2026)
		_mound = _make_mound()
		get_parent().add_child(_mound)
		var fp := _footprint()
		_mound.global_position = Vector3(fp[0].x, _floor_y - 0.02, fp[0].y)
		_mound.rotation.y = fp[1]
		_mound_size = fp[2]
		_mound.scale = Vector3(0.01, 0.01, 0.01)


func _radius() -> float:
	return 0.5 * maxf(_box.size.x, _box.size.z) * global_basis.get_scale().x


func _end_step(delta: float) -> void:
	_end += delta
	match death_end:
		"dry", "sand":
			_crumble_step()
		"shatter":
			_shatter_step(delta)
		"collapse":
			if not is_instance_valid(_collapse):
				queue_free()
		"swallow":
			_swallow_step(delta)
		"blood":
			_melt_step(delta)
		_:
			queue_free()


## Each piece shrinks into its own middle and drops a little, shedding flakes or sand as it goes.
func _crumble_step() -> void:
	if death_end == "dry":
		_dry(clampf(_end / DRY_TIME, 0.0, 1.0))
	else:
		_dry(clampf(_end / (CRUMBLE_SPREAD + PIECE_TIME), 0.0, 1.0) * 0.6)   # the flesh goes the colour of the sand
	var left := 0
	var gone := 0.0
	var size := 0.0
	for p in _pieces:
		var m: MeshInstance3D = p[0]
		if not is_instance_valid(m):
			continue
		var u := clampf((_end - float(p[2])) / PIECE_TIME, 0.0, 1.0)
		var vol := m.get_aabb().size.length()
		size += vol
		gone += vol * u
		if u >= 1.0:
			m.visible = false
			continue
		left += 1
		if u <= 0.0:
			continue
		if not p[4]:
			p[4] = true
			if not _sounded:
				_sounded = true
				Sfx.play_at("crumble_block", global_position, -2.0 if death_end == "sand" else -6.0,
						0.9 if death_end == "sand" else 1.3)
			var at := m.global_transform * (p[3] as Vector3)
			var r := m.get_aabb().size.length() * m.global_basis.get_scale().x
			if death_end == "dry":       # light flakes drifting down
				FX.debris(get_parent(), at, death_dust, clampi(int(r * 18.0), 3, 14), 0.8, 0.07, -2.5, 1.0)
			else:                        # sand pouring out
				FX.debris(get_parent(), at, death_dust, clampi(int(r * 26.0), 4, 18), 0.6, 0.08, -9.0, 0.8)
		var sc := 1.0 - u * u
		var c: Vector3 = p[3]
		var drop := (m.global_basis.inverse() * Vector3.DOWN) * (0.15 * u * u)
		m.transform = (p[1] as Transform3D) * Transform3D(Basis.from_scale(Vector3.ONE * maxf(sc, 0.001)), c * (1.0 - sc) + drop)
	if death_end == "sand" and _mound:
		# the sand heaps up as the pieces pour into it, then sinks away into the floor
		var heap := gone / maxf(size, 0.001)
		var r := clampf(_radius() * 0.7, 0.4 * _size, 0.9 * _size)
		var t_after := _end - CRUMBLE_SPREAD - 0.5 * PIECE_TIME
		var sink := clampf(t_after / MOUND_TIME, 0.0, 1.0)
		var h := 0.45 * r * sqrt(heap)
		_mound.scale = Vector3(r * (0.6 + 0.4 * sqrt(heap)), maxf(h, 0.001), r * (0.6 + 0.4 * sqrt(heap)))
		_mound.global_position.y = _floor_y - 0.02 - (h + 0.05) * sink * sink
		_dust_t -= get_process_delta_time()
		if sink > 0.0 and sink < 0.9 and _dust_t <= 0.0:
			_dust_t = 0.25
			FX.debris(get_parent(), _mound.global_position + Vector3.UP * h, death_dust, 6, 0.7, 0.08, -6.0, 0.5)
		if sink >= 1.0:
			_mound.queue_free()
			queue_free()
		return
	if left == 0:
		queue_free()


## "shatter" (the Prism Wisp boss): its crystals flare up again and the body trembles, then it bursts apart, every
## plate and crystal flying outward and tumbling as it shrinks away in a spray of crystal chips. A body that is one
## bending skin is cut into chunks where it lies (_chunks), which take its place as it bursts.
func _shatter_begin() -> void:
	_pieces.clear()
	_whole.clear()
	for mi in _model.find_children("*", "MeshInstance3D", true, false):
		if (mi as MeshInstance3D).skin != null and mi.name != Outline.NODE_NAME:
			_whole.append(mi)
			_chunks(mi as MeshInstance3D)
	var mid := global_transform * _box.get_center()
	for mi in _model.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.name == Outline.NODE_NAME or m.skin != null:
			continue
		var c := m.get_aabb().get_center()
		var out := m.global_transform * c - mid
		out.y = maxf(out.y, 0.0) + 0.6
		var axis := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)).normalized()
		_pieces.append([m, m.transform, SHATTER_FLARE + SHATTER_SPREAD * randf(), c, false,
				out.normalized() * randf_range(1.2, 2.2), axis if axis.length() > 0.1 else Vector3.UP])
	Sfx.play_at("hit_crystal", global_position + Vector3.UP, -3.0, 0.6)


## Cuts a skinned mesh, as it is posed now, into rigid chunks about CHUNK metres across, hidden until the burst.
func _chunks(body: MeshInstance3D) -> void:
	if DisplayServer.get_name() == "headless":          # nothing is skinned without a renderer (the tests)
		return
	var posed := body.bake_mesh_from_current_skeleton_pose()
	for s in posed.get_surface_count():
		var a := posed.surface_get_arrays(s)
		if a[Mesh.ARRAY_TEX_UV] == null:    # the outline hull baked into the .glb
			continue
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
		var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		var cells := {}                     # which chunk -> its corners; every other row is shifted, like brickwork
		for t in range(0, idx.size() - 2, 3):
			var c := (v[idx[t]] + v[idx[t + 1]] + v[idx[t + 2]]) / (3.0 * CHUNK)
			var y := floori(c.y)
			var key := Vector3i(floori(c.x + 0.5 * (y & 1)), y, floori(c.z + 0.5 * (y & 1)))
			if not cells.has(key):
				cells[key] = PackedInt32Array()
			cells[key].append_array(idx.slice(t, t + 3))
		var mat := body.get_active_material(s)
		if mat is BaseMaterial3D:           # the chunks are hollow: their insides show too
			mat = mat.duplicate()
			(mat as BaseMaterial3D).cull_mode = BaseMaterial3D.CULL_DISABLED
			(mat as BaseMaterial3D).next_pass = null
		for key in cells:
			var out := []
			out.resize(Mesh.ARRAY_MAX)
			var pv := PackedVector3Array()
			var pn := PackedVector3Array()
			var pu := PackedVector2Array()
			for i in cells[key]:
				pv.append(v[i])
				pn.append(n[i])
				pu.append(uv[i])
			out[Mesh.ARRAY_VERTEX] = pv
			out[Mesh.ARRAY_NORMAL] = pn
			out[Mesh.ARRAY_TEX_UV] = pu
			var chunk := ArrayMesh.new()
			chunk.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out)
			var mi := MeshInstance3D.new()
			mi.mesh = chunk
			mi.material_override = mat
			mi.visible = false
			mi.set_meta("quiet", body.get_parent().get_child_count() % 3 != 0)     # one chunk in three throws the dust
			body.get_parent().add_child(mi)
			mi.transform = body.transform


func _shatter_step(_delta: float) -> void:
	# the flare: glowing parts light up again, and everything trembles harder as it builds
	var f := clampf(_end / SHATTER_FLARE, 0.0, 1.0)
	for e in _mats:
		if e[3]:
			(e[0] as StandardMaterial3D).emission_energy_multiplier = float(e[2]) * 3.0 * f * f
	if _end < SHATTER_FLARE:
		var k := 0.03 * f
		_model.position = model_offset + Vector3(randf_range(-k, k), randf_range(-k, k) * 0.5, randf_range(-k, k))
		return
	_model.position = model_offset
	if not _whole.is_empty():
		for m in _whole:
			m.visible = false
		_whole.clear()
		for p in _pieces:
			(p[0] as MeshInstance3D).visible = true
	var left := 0
	for p in _pieces:
		var m: MeshInstance3D = p[0]
		if not is_instance_valid(m):
			continue
		var u := clampf((_end - float(p[2])) / SHATTER_FLY, 0.0, 1.0)
		if u >= 1.0:
			m.visible = false
			continue
		left += 1
		if u <= 0.0:
			continue
		if not p[4]:
			p[4] = true
			if not _sounded:
				_sounded = true
				Sfx.play_at("ward_shatter", global_position + Vector3.UP, 2.0, 0.55)
				Sfx.play_at("crumble_block", global_position, -4.0, 1.4)
			if m.get_meta("quiet", false):
				continue
			var at := m.global_transform * (p[3] as Vector3)
			var r := m.get_aabb().size.length() * m.global_basis.get_scale().x
			FX.debris(get_parent(), at, SHATTER_COL, clampi(int(r * 14.0), 3, 10), 3.5, 0.07, -9.0, 0.6)   # crystal chips
			FX.burst(get_parent(), at, SHATTER_COL.lightened(0.4), clampi(int(r * 5.0), 1, 4), 4.5, 0.1, -2.0, 0.3)   # glints
			FX.puffs(get_parent(), at, death_dust, clampi(int(r * 6.0), 2, 6), 1.2, 0.14, -0.6, 0.9)
		# fly out along its own line and fall, tumbling and shrinking into its own middle
		var t := u * SHATTER_FLY
		var travel: Vector3 = (p[5] as Vector3) * t + Vector3.DOWN * 4.0 * t * t
		var parent_basis := (m.get_parent() as Node3D).global_basis
		var local_move := parent_basis.inverse() * travel
		var sc := maxf(1.0 - u * u, 0.001)
		var c: Vector3 = p[3]
		var spin := Basis((p[6] as Vector3), u * 4.0)
		var piece := Transform3D(spin.scaled(Vector3.ONE * sc), c - spin.scaled(Vector3.ONE * sc) * c)
		var base: Transform3D = p[1]
		m.transform = Transform3D(Basis.IDENTITY, local_move) * base * piece
	if left == 0:
		queue_free()


## A heap of sand (unit radius and height, base at its origin): uneven, lumpy, spilling out (SandHeap).
func _make_mound() -> MeshInstance3D:
	var mi := SandHeap.make(death_dust)
	mi.rotation.y = randf() * TAU
	return mi


## Pale toward death_dust (0..1): the textures dim and the dust colour shows through.
func _dry(d: float) -> void:
	for e in _mats:
		var mat: StandardMaterial3D = e[0]
		var base: Color = e[1]
		mat.albedo_color = Color(base.r * (1.0 - 0.75 * d), base.g * (1.0 - 0.75 * d), base.b * (1.0 - 0.75 * d), base.a)
		mat.emission_enabled = true
		mat.emission = death_dust * 0.7
		mat.emission_energy_multiplier = d
		mat.emission_texture = null


## Pulled down into the floor while the sand churns round it.
func _swallow_step(delta: float) -> void:
	var u := clampf(_end / SWALLOW_TIME, 0.0, 1.0)
	var depth := _box.size.y * global_basis.get_scale().y + 0.3
	var base := Vector3(_death_base.x, _floor_y, _death_base.z) + _knock
	global_position = base + Vector3.DOWN * depth * u * u
	var shake := 0.03 * (1.0 - u)
	position += Vector3(randf_range(-shake, shake), 0.0, randf_range(-shake, shake))
	if _mound:
		var grow := clampf(u / 0.15, 0.0, 1.0)            # up round the body before it sinks far
		var flat := clampf((u - 0.6) / 0.4, 0.0, 1.0)
		# the sand drains in toward the hole (ripples running inward), then settles flat
		SandHeap.set_churn(_mound, grow * (1.0 - flat))
		# its own sand heap gives way to the new one (Drayton, Dec 21 2026: both showed at once)
		for h in _old_heaps:
			if is_instance_valid(h):
				(h as Node3D).scale = Vector3.ONE * maxf(1.0 - grow, 0.001)
				(h as Node3D).visible = grow < 1.0
		var h := 0.4 * clampf(_mound_size.y, 0.6 * _size, 1.3 * _size)
		_mound.scale = Vector3(_mound_size.x * (0.6 + 0.4 * grow), maxf(h * grow * (1.0 - flat * flat), 0.001),
				_mound_size.y * (0.6 + 0.4 * grow))
	if u >= 1.0:
		if _mound:
			_mound.queue_free()
		queue_free()


## Where the body lies on the floor, seen from above: [centre (x, z), yaw that turns the heap's x along its
## length, Vector2(half-length, half-width) with a margin]. From the skeleton's bones (a skinned mesh's own
## box is its rest pose) and rigid meshes' boxes, only what's near the floor (the Burrower's buried stub doesn't count).
func _footprint() -> Array:
	var pts: Array[Vector2] = []
	var lo := _floor_y - 0.4
	var hi := _floor_y + 1.6
	for sk in find_children("*", "Skeleton3D", true, false):
		var k := sk as Skeleton3D
		for i in k.get_bone_count():
			var w := k.global_transform * k.get_bone_global_pose(i).origin
			if w.y > lo and w.y < hi:
				pts.append(Vector2(w.x, w.z))
	for m in find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		if not mi.is_visible_in_tree() or mi.skin != null or mi.mesh == null or mi in _old_heaps \
				or mi.get_parent() in _old_heaps:
			continue
		var b := mi.global_transform * mi.get_aabb()
		for c in 8:
			var w := b.get_endpoint(c)
			if w.y > lo and w.y < hi:
				pts.append(Vector2(w.x, w.z))
	var here := Vector2(global_position.x, global_position.z)
	if pts.size() < 3:
		var r := clampf(_radius() * 0.6, 0.6 * _size, 1.3 * _size)
		return [here, 0.0, Vector2(r, r)]
	var mid := Vector2.ZERO
	for q in pts:
		mid += q
	mid /= pts.size()
	# the long way along the body: the main axis of the points' spread
	var sxx := 0.0
	var szz := 0.0
	var sxz := 0.0
	for q in pts:
		var d := q - mid
		sxx += d.x * d.x
		szz += d.y * d.y
		sxz += d.x * d.y
	var ang := 0.5 * atan2(2.0 * sxz, sxx - szz)
	var ax := Vector2(cos(ang), sin(ang))
	var ay := Vector2(-ax.y, ax.x)
	var a0 := INF
	var a1 := -INF
	var b0 := INF
	var b1 := -INF
	for q in pts:
		var d := q - mid
		a0 = minf(a0, d.dot(ax))
		a1 = maxf(a1, d.dot(ax))
		b0 = minf(b0, d.dot(ay))
		b1 = maxf(b1, d.dot(ay))
	var centre := mid + ax * (a0 + a1) * 0.5 + ay * (b0 + b1) * 0.5
	var size := Vector2((a1 - a0) * 0.5 + 0.35 * _size, (b1 - b0) * 0.5 + 0.35 * _size)
	size.y = clampf(size.y, 0.6 * _size, maxf(size.x, 0.6 * _size))
	# world x along ax: a yaw of -ang turns local +x onto (cos ang, 0, sin ang)
	return [centre, -ang, size]


## "spores" and "blood": the swollen body bursts.
func _burst() -> void:
	_end = 0.0
	var at := global_position + Vector3.UP * maxf(_box.get_center().y * global_basis.get_scale().y, 0.3)
	var lvl := get_parent()
	if death_end == "spores":
		FX.puffs(lvl, at, death_dust, 40, 4.0, 0.3, -1.0, 1.3)
		FX.burst(lvl, at, Color(0.85, 1.0, 0.6), 14, 6.0, 0.12, -4.0, 0.5)
		Sfx.play_at("spore_puff", at, 3.0, 0.8)
		if pop_damage > 0.0:
			var cloud = SPORE_CLOUD.new()
			lvl.add_child(cloud)
			var to := Vector3(at.x, _floor_y, at.z)
			cloud.setup(to, to, 0.0, pop_damage)
	else:
		# the skin splits: a little goop flies, and the body itself melts down into a pool (_melt_step)
		GoopSplat.spawn(lvl, at, _floor_y, clampf(_radius(), 0.6 * _size, 1.4 * _size), 9, false)
		Sfx.play_at("hit_flesh", at, 4.0, 0.6)
		_start_melt()
		return
	queue_free()


## "blood": every surface of the body gets the melt shader, from its last (bloated) pose.
func _start_melt() -> void:
	if ap:
		ap.pause()
	var sh := Shader.new()
	sh.code = MELT_SHADER
	var mid := global_position
	var height := maxf(_box.end.y * global_basis.get_scale().y, 0.3)
	for mi in _model.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.name == Outline.NODE_NAME:
			m.visible = false                          # the line goes; a pool has no outline
			continue
		for i in m.mesh.get_surface_count():
			var cur := m.get_active_material(i)
			if not (cur is StandardMaterial3D) or (cur as StandardMaterial3D).shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
				continue                               # the hidden baked hull stays hidden
			var sm := ShaderMaterial.new()
			sm.shader = sh
			sm.set_shader_parameter("tex", (cur as StandardMaterial3D).albedo_texture)
			sm.set_shader_parameter("floor_y", _floor_y)
			sm.set_shader_parameter("mid", mid)
			sm.set_shader_parameter("height", height)
			sm.set_shader_parameter("size", _size)
			m.set_surface_override_material(i, sm)
			_melt_mats.append(sm)
		m.extra_cull_margin = 2.0                      # it spreads past its own bounds
	_end = 0.0
	_melt_drip = 0.12


func _melt_step(delta: float) -> void:
	var u := clampf(_end / MELT_TIME, 0.0, 1.0)
	var melt := u * u * (3.0 - 2.0 * u)              # sags slowly, gives way, then settles
	var seep := clampf((_end - MELT_TIME - 0.3) / MELT_SEEP, 0.0, 1.0)
	seep = seep * seep
	for sm in _melt_mats:
		(sm as ShaderMaterial).set_shader_parameter("melt", melt)
		(sm as ShaderMaterial).set_shader_parameter("seep", seep)
	_melt_drip -= delta
	if _melt_drip <= 0.0 and u < 0.8:
		_melt_drip = 0.18
		Sfx.play_at("hit_flesh", global_position, -10.0, randf_range(0.45, 0.6))
	if seep >= 1.0:
		queue_free()


func _clip_for(game_anim: String) -> String:
	var sm = enemy.get_node_or_null("StateMachine")
	if sm and sm.get("current_state"):
		var key := "%s:%s" % [String(sm.current_state.name), game_anim]
		if anim_map.has(key):
			return anim_map[key]
	return anim_map.get(game_anim, game_anim)


func _play() -> void:
	if ap == null:
		return
	var game_anim: String = enemy.get("_anim")
	var t: float = enemy.get("_anim_t")
	var speed: float = enemy.get("_anim_speed")
	var clip := _clip_for(game_anim)
	var ground := _ground_speed()
	var moving := move_map.has(clip) and ground > 0.3
	if _feet and HitFlinch.on and move_map.has(clip) and not moving:
		_stepping = absf(_spin) > (0.25 if _stepping else 0.5)        # round on the spot: on its feet, not like a turntable
		moving = _stepping
	if moving:
		clip = move_map[clip]
	var reel: bool = stagger_clip != "" and HitFlinch.on and enemy.has_method("is_stunned") and enemy.is_stunned() \
			and (_clip == stagger_clip or stagger_from.is_empty() or _clip in stagger_from)
	if reel:
		moving = false
		clip = stagger_clip
	if not ap.has_animation(clip):
		return
	if finish_first.has(_clip) and game_anim == enemy.get("idle_anim") and not moving \
			and ap.current_animation == _clip and ap.is_playing():
		return
	# restart on a new clip, or when the same game anim starts over (another bite)
	if reel and _clip != stagger_clip and _clip != "":
		_cut_clip = _clip
		_cut_at = ap.current_animation_position if ap.current_animation == _clip else ap.get_animation(_clip).length
	var restart := clip != _clip or (game_anim == _game_anim and t < _last_t)
	_game_anim = game_anim
	_last_t = t
	if restart:
		if clip != _clip:
			# ease from one clip into the next instead of popping (slower into and out of travelling)
			var moving_change := move_map.values().has(clip) or move_map.values().has(_clip)
			ap.play(clip, blend_time * (2.5 if moving_change else 1.0))
		else:
			ap.play(clip)
			ap.seek(0.0, true)
		if start_at.has(clip):
			ap.seek(float(start_at[clip]), true)
		elif clip != _clip and (_clip == "" or moving) and ap.get_animation(clip).loop_mode != Animation.LOOP_NONE:
			ap.seek(_phase.randf() * ap.current_animation_length, true)   # a pack doesn't breathe and step as one
			_step_p = -1.0
		if clip == _cut_clip and _clip == stagger_clip and game_anim == _was_game and t >= _was_t:
			ap.seek(_cut_at, true)       # a stagger's over: on from where it broke in, not the whole move again
		_clip = clip
	if not reel:
		_was_game = game_anim
		_was_t = t
	if moving and _feet and HitFlinch.on:
		ap.speed_scale = _feet.rate(_travel(), _spin)
	elif moving:
		ap.speed_scale = clampf(ground / move_ref_speed, 0.6, 1.8)
	elif strike_at.has(clip):
		# play_attack_anim: speed = impact_frame / windup (impact frame 2), so windup = 2 / speed
		ap.speed_scale = _strike_rate(float(strike_at[clip]), 2.0 / maxf(speed, 0.01), t / maxf(speed, 0.01))
	else:
		ap.speed_scale = speed
	if step_sounds.has(clip) and (moving or not move_map.values().has(clip)):
		_footfalls(step_sounds[clip])
	else:
		_step_p = -1.0


const LAST := 0.4                # s before a blow that look the same however long its wind-up is

## How fast an attack's clip plays, `at` s into a wind-up of `windup` s, to reach its strike at the end. With a wind-up the clip was
## made for (EnemyAbility.clip_windup), the last moment and everything after the blow keep that one's pace, and only the start
## stretches or hurries: it never stops moving.
func _strike_rate(strike: float, windup: float, at: float) -> float:
	var made_for: float = enemy.get("_anim_made_for") if enemy.get("_anim_made_for") != null else 0.0
	if made_for <= 0.0 or is_equal_approx(made_for, windup):
		return strike / windup
	var pace := strike / made_for
	var last := minf(LAST, windup * 0.5)
	return pace if at >= windup - last else (strike - pace * last) / (windup - last)


var _step_p := -1.0
var _was_game := ""
var _was_t := 0.0
var _phase := RandomNumberGenerator.new()     # its own, so it can't shift anything else that is seeded


func _footfalls(steps: Array) -> void:
	var ln := ap.current_animation_length
	if String(ap.current_animation) != _clip:
		return
	var pl = enemy.get("player")
	if ln <= 0.0 or pl == null:                       # no player: the title screen's enemy walks quietly
		return
	if (pl as Node3D).global_position.distance_squared_to(enemy.global_position) > 30.0 * 30.0:
		_step_p = -1.0
		return
	var p := fposmod(ap.current_animation_position / ln, 1.0)
	if _step_p >= 0.0:
		for st in steps:
			var at: float = st[0]
			if (p >= _step_p and at > _step_p and at <= p) or (p < _step_p and (at > _step_p or at <= p)):
				Sfx.play_at(st[1], enemy.global_position + Vector3.UP * 0.2)
	_step_p = p


## Another colour for its loose sand (the title screen's floor is redder than its light makes the sand).
func tint_sand(c: Color) -> void:
	death_dust = c
	if _sand:
		_sand.set_shader_parameter("dust", c)


## The loose sand round it: how hard the body works in it (its speed, and how fast its head swings about), which
## way it is pushed, and the track behind it.
func _work_sand(delta: float) -> void:
	if _sand == null or delta <= 0.0:
		return
	var floor_at: Vector3 = enemy.floor_point() if enemy.has_method("floor_point") else enemy.global_position
	var above: bool = enemy.collision_layer != 0 and not hidden
	var v: Vector3 = enemy.get("velocity") if above else Vector3.ZERO
	var swing := 0.0
	if _aim:
		if _sand_maw != Vector3.INF:
			swing = minf(((_aim.global_position - _sand_maw) / delta - v).length(), 12.0)
		_sand_maw = _aim.global_position
	var work := clampf(0.08 + 0.45 * Vector2(v.x, v.z).length() + 0.09 * swing, 0.0, 1.0)
	_sand_work = lerpf(_sand_work, work, 1.0 - exp(-delta * (10.0 if work > _sand_work else 3.0)))
	_sand_slide = fmod(_sand_slide + delta * (1.0 + 9.0 * _sand_work), TAU)
	_sand_push = _sand_push.lerp((Vector2(v.x, v.z) / 2.4).limit_length(1.0), 1.0 - exp(-delta * 5.0))
	_sand.set_shader_parameter("work", _sand_work)
	_sand.set_shader_parameter("slide", _sand_slide)
	_sand.set_shader_parameter("push", _sand_push)
	_sand.set_shader_parameter("floor_y", floor_at.y)
	if _ground.size() and enemy.get("_shadow"):          # its shadow lies under the heap, and goes down with it
		var heap := _ground[0][1] as MeshInstance3D
		var c := heap.global_transform * heap.get_aabb().get_center()
		var sunk := heap.global_position.y < floor_at.y - 0.15
		(enemy.get("_shadow") as Node3D).global_position = Vector3(c.x, floor_at.y + (-0.5 if sunk else 0.03), c.z)
	if above and Vector2(v.x, v.z).length() > 0.3:
		if not is_instance_valid(_track):
			_track = SandTrail.make(enemy.get_parent(), death_dust, false)
		_track.go(floor_at)
	elif not above and is_instance_valid(_track):
		_track.release()
		_track = null


func _exit_tree() -> void:
	if is_instance_valid(_track):
		_track.release()


func _ground_speed() -> float:
	# thrown back by a hit isn't travelling: it would walk off that way and turn its back on you
	if HitFlinch.on and enemy.has_method("is_stunned") and float(enemy.get("_stun")) > 0.0 and (enemy.get("_knock") as Vector3).length() > 0.3:
		return 0.0
	var v = enemy.get("velocity")
	return Vector2(v.x, v.z).length() if v is Vector3 else 0.0


## Its speed over the ground as its own body sees it (+z ahead).
func _travel() -> Vector3:
	if _ground_speed() <= 0.0:
		return Vector3.ZERO
	var v: Vector3 = enemy.get("velocity")
	if enemy is CharacterBody3D and enemy.get("player") != null:
		v = (enemy as CharacterBody3D).get_real_velocity()               # against a wall it isn't getting anywhere
	return _model.global_basis.orthonormalized().inverse() * Vector3(v.x, 0.0, v.z)


func _walk_step(delta: float, held: bool) -> void:
	var walking := HitFlinch.on and _clip == _feet.clip and String(ap.current_animation) == _clip
	_feet.step(delta, walking, held, _travel(), clampf(_spin, -8.0, 8.0), maxf(ap.speed_scale, 0.1),
			ap.current_animation_position / ap.current_animation_length if walking else 0.0)


## It has seen you and isn't busy: its head follows you.
func _watching() -> bool:
	if float(enemy.get("winding")) > 0.0 or (enemy.has_method("is_stunned") and enemy.is_stunned()):
		return false
	var sm = enemy.get_node_or_null("StateMachine")
	if sm and sm.get("current_state") and String(sm.current_state.name) == "EnemyWander":
		return false
	return _game_anim == String(enemy.get("idle_anim")) or _game_anim in ["walk", "float", "fly"]


## Between attacks, on its feet: its body may lag behind you (turn_slack).
func _at_ease() -> bool:
	return turn_slack > 0.0 and HitFlinch.on and float(enemy.get("winding")) <= 0.0 \
			and (move_map.has(_clip) or move_map.values().has(_clip))


func _face(snap: bool, delta: float) -> void:
	if not enemy.has_method("direction_to_player") or enemy.get("player") == null:
		return
	var d: Vector3 = enemy.direction_to_player()
	var fwd := forward
	var lock = enemy.get("face_lock")
	if lock is Vector3 and lock != Vector3.ZERO:
		d = lock                         # an attack has locked its aim: show where it will really hit
	elif flinch_chain != "" and _flinch and _flinch.bent() and float(enemy.get("winding")) <= 0.0 and not snap:
		return                           # a worm knocked off line: don't swing the whole body round after its mouth
	elif face_travel and not move_map.is_empty() and _ground_speed() > 0.3 and enemy.collision_layer != 0 \
			and not (face_near > 0.0 and HitFlinch.on and enemy.distance_to_player() < face_near):
		d = enemy.velocity               # travelling (and above ground): head the way it goes
		if move_forward != Vector3.ZERO:
			fwd = move_forward
	var aiming := false
	if _aim and fwd == forward and ap and aim_clips.has(String(ap.current_animation)):
		aiming = true
	d.y = 0.0
	if d.length() < 0.01:
		return
	# (a boss is put in its pit already turned to a way in: the model turns within the body)
	var want := atan2(d.x, d.z) - atan2(fwd.x, fwd.z) - enemy.global_rotation.y
	if aiming:
		var at := (enemy.get("player") as Node3D).global_position
		if lock is Vector3 and lock != Vector3.ZERO:       # the mouth keeps to the locked line too, so it doesn't swing off it
			var gap := at - enemy.global_position
			at = enemy.global_position + d.normalized() * maxf(Vector2(gap.x, gap.z).length(), 1.5)
		want = _aim_yaw(want, at)
	var r := _model.rotation
	if snap:
		r.y = want
	else:
		var most := max_turn
		if d != enemy.get("velocity") and _at_ease():
			var gap := absf(angle_difference(r.y, want))
			_turning = gap > deg_to_rad(turn_slack if not _turning else 4.0)
			if not _turning:
				return
			most = STEP_ROUND
		else:
			_turning = false
		var to := lerp_angle(r.y, want, clampf(turn_speed * delta, 0.0, 1.0))
		if most > 0.0:
			to = r.y + clampf(angle_difference(r.y, to), -most * delta, most * delta)
		r.y = to
	_model.rotation = r


## The model yaw that points the aim part's mouth at `at`, from `want` (its front that way): the part's place and
## heading in the model as this frame of the clip has them, turned until its line runs through that point.
func _aim_yaw(want: float, at: Vector3) -> float:
	var local := _model.transform.affine_inverse() * (global_transform.affine_inverse() * _aim.global_transform)
	var h := local.origin * _model.scale.x + _model.position
	var m := local.basis.y
	m.y = 0.0
	if m.length() < 0.05:
		return want
	var p := enemy.global_transform.affine_inverse() * at
	var yaw := want
	for i in 3:
		var b := Basis(Vector3.UP, yaw)
		var to := p - b * h
		var mr := b * m
		yaw += angle_difference(atan2(mr.x, mr.z), atan2(to.x, to.z))
	return want + clampf(angle_difference(want, yaw), -1.2, 1.2)


func _paint(force: bool = false) -> void:
	var bs: BillboardSprite = null
	if sprite and is_instance_valid(sprite):
		bs = sprite as BillboardSprite
	var tint: Color = bs.modulate if bs else Color.WHITE
	var flashing: bool = bs != null and bs.get("_flash_t") > 0.0
	var glow: float = bs.glow if bs else 1.0
	if _dead:
		tint = Color.WHITE
		flashing = false
		glow = 1.0
	if not force and tint == _tint and flashing == _flashing and is_equal_approx(glow, _glow) and glow_tint == _glow_tint:
		return
	_tint = tint; _flashing = flashing; _glow = glow; _glow_tint = glow_tint
	var gt := Color(glow_tint.r, glow_tint.g, glow_tint.b) if not _dead else Color.BLACK
	var gk := glow_tint.a if not _dead else 0.0
	for e in _mats:
		var mat: StandardMaterial3D = e[0]
		var base: Color = e[1]
		mat.albedo_color = Color(base.r * tint.r, base.g * tint.g, base.b * tint.b, base.a * tint.a)
		if flashing:                                   # the hit flash: lit white, like the sprite's
			mat.emission_enabled = true
			mat.emission = Color(1.0, 0.95, 0.95)
			mat.emission_energy_multiplier = 1.6
		else:
			mat.emission_enabled = e[3]
			mat.emission = (e[4] as Color).lerp(gt, gk) if e[3] else e[4]
			mat.emission_energy_multiplier = float(e[2]) * glow


## A named node of the model (a part an ability shows, hides or fires: the Crystal Wisp's rings and shards), or null.
## Where one of the model's bones is now, in the world (`or_else` when it has no such bone).
func bone_point(bone_name: String, or_else: Vector3) -> Vector3:
	if _model == null:
		return or_else
	for sk in _model.find_children("*", "Skeleton3D", true, false):
		var b := (sk as Skeleton3D).find_bone(bone_name)
		if b >= 0:
			return ((sk as Skeleton3D).global_transform * (sk as Skeleton3D).get_bone_global_pose(b)).origin
	return or_else


## Where a named part is now, in the world (`or_else` when there is none): the Sentry's top eye fires its shots.
func part_point(part_name: String, or_else: Vector3) -> Vector3:
	var n := part(part_name)
	return n.global_position if n else or_else


func part(part_name: String) -> Node3D:
	return _model.find_child(part_name, true, false) as Node3D if _model else null


## A copy of a model part flown on its own (the Crystal Wisp's thrown ring and fired shards): give it materials of its
## own, and leave the Exposed look behind (it is on the enemy, not on what it threw).
static func detach_copy(n: Node) -> void:
	var meshes := n.find_children("*", "MeshInstance3D", true, false)
	if n is MeshInstance3D:
		meshes.append(n)
	for m in meshes:
		var mi := m as MeshInstance3D
		if String(mi.name).begins_with(EnemyLooks.EXPOSED_NAME):
			mi.free()
			continue
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(i) as StandardMaterial3D
			if mat != null:
				mi.set_surface_override_material(i, mat.duplicate())
