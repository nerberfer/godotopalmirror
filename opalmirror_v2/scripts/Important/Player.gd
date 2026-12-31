extends CharacterBody3D
class_name Player

signal damaged(amount: float)
signal died

var speed: float
const RUN_SPEED = 6.2          # default movement speed (there's no separate sprint any more)
const JUMP_VELOCITY = 4.6

# ---- movement tech: everything keeps momentum, so moves chain into each other ----
const GROUND_ACCEL = 55.0      # m/s^2 toward the target speed
const GROUND_STOP = 40.0       # m/s^2 when there's no input
const OVERSPEED_DECAY = 14.0   # m/s^2: extra speed from dashes/slides bleeds off (was 5.5: felt slippery)
# Landing grip: shortly after you land, most speed above a run is dropped, unless you've
# chained a move (jumped again, or are sliding) - bunny hops and slide chains still flow,
# plain landings stick.
const LAND_GRIP_DELAY = 0.12   # s on the ground before the grip bites
const LAND_GRIP_KEEP = 0.25    # fraction of the extra speed you keep
# Air control: gentle to add speed or steer, strong to brake (pull back to land short),
# and letting go of the keys bleeds speed - so short hops don't overshoot.
const AIR_ACCEL = 13.5         # toward the input direction (was 9)
const AIR_BRAKE = 24.0         # against your current motion
const AIR_DRAG = 10.0          # no input: horizontal speed fades (was 5)
const AIR_STRAFE_CAP = 1.1     # air strafing: max speed added along the input direction (Source's ~30 u/s)
const AIR_STRAFE_ACCEL = 10.0  # how quickly that is applied (x run speed per second)
const AIR_SPEED_MAX = 2.4      # air strafing can build speed up to this x run speed
const AIR_TURN = 4.5           # how fast you can steer fast air momentum (after dashes) (was 3)
const JUMP_CUT = 0.5           # let go of jump while rising: keep this much upward speed (short hop)
const HIGH_JUMP_MULT = 1.12    # "Spring step": ~25% higher apex
const DASH_SPEED = 10.0        # Shift (spacing test: was 15 m/s for 0.16 s; same 2.4 m, slower so it sits
const DASH_TIME = 0.24         # closer to the swings' pace)
const DASH_CARRY = 15.0        # m/s the speed you keep afterwards is taken from (the old dash speed, so
                               # dash-jumps and air-dash carries still clear the same gaps)
const DASH_KEEP = 0.7          # fraction of DASH_CARRY you keep afterwards
const DASH_JUMP_KEEP = 0.88    # jump out of a ground dash: keep this much of DASH_CARRY into the air
## Caught by the Spore Puffer's net (Drayton, Dec 20 2026: it "should deal its damage, stop player movement, and
## apply a fading speed and swing speed slow. dashes should also have reduced effectiveness in this time"):
## held still for SNARE_HOLD, then slowed, the slow fading out over the rest of SNARE_TIME (`snare_k`).
const SNARE_TIME = 2.6         # s from the catch until it has worn off
const SNARE_HOLD = 0.45        # s held still (no moving, dashing, jumping or sliding)
const SNARE_MOVE = 0.6         # share of move speed lost at full strength
const SNARE_SWING = 0.35       # share of swing speed lost (MeleeCombo._current_speed)
const SNARE_DASH = 0.5         # share of a dash's distance and i-frames lost
const POST_DASH_GRACE = 0.2    # s after a ground dash when your extra speed doesn't fade (time to jump)
const SLIDE_BOOST = 2.0        # Ctrl / C (always available; "Long slide" boots extend it)
const SLIDE_FRICTION = 4.5
const SLIDE_MIN_SPEED = 3.5
const SLIDE_MAX_TIME = 0.5
const SLIDE_STAIR_SNAP := STEP_UP_DASH
const SLIDE_DOWNHILL_GRACE := 0.14
const SLIDE_DOWNHILL_CAP := 15.0
const SLIDE_CAP = 1.1          # a slide from a run tops out at this x run speed...
const MIRE_CAM_DROP := 0.5      # m the view sinks in quicksand
const SLIDE_BOOST_CD = 1.5     # ...and the boost only comes back after this long, so slide-spam is slower than running
const LONG_SLIDE_BOOST = 3.0
const LONG_SLIDE_FRICTION = 2.5
const LONG_SLIDE_TIME = 1.0
const LONG_SLIDE_CAP = 1.25
const AIR_OVERSPEED_DECAY = 1.0  # carried speed fades a little in the air too
const CROUCH_SPEED = 0.45      # x run speed while crouched (keep holding slide after a slide ends)
const CROUCH_CAM_DROP = 0.6
## Sliding / crouching shrinks the body so you fit under low overhangs (1.3 m instead of 2.3 m);
## you stay low (crouch speed) while there's no room to stand.
## Shield sled (Guardian): slide down a slope while blocking to surf it - gravity speeds
## you up instead of friction slowing you, the slide doesn't time out, and you take no
## fall damage until you've landed after it.
const SLED_MAX := 15.0
const SLED_GRIP := 1.0          # x the slope's pull
const STAND_H := 2.3
const LOW_H := 1.3
const SLIDE_CAM_DROP = 0.8
const SLIDE_ROLL = 0.07        # rad the camera leans while sliding sideways-ish
## Stamina: dashes, air jumps and every wall jump after the first in one airtime cost stamina.
## Jumps, bunny hops, slides, crouches, mantles and the first wall jump are free, so moving
## well (hopping, strafing) is how you save it. Max and regen come from gear (ItemDB).
const STAMINA_DELAY := 0.6       # regen pauses this long after spending
const REST_REGEN := 0.6          # bars a second when nothing is after you, whatever your gear: about one dash in each round of dash, jump,
                                 # slide, so travelling never means hopping till the dashes are back, nor dash after dash
const REST_AFTER := 1.0          # s after the last of a fight that it starts
const FIGHT_RANGE := 30.0        # m: an enemy that is after you counts as a fight this near
const COST_DASH := 1.0
const COST_DASH_QUICK := 0.7     # with the Quick dash perk
const SLIPSTREAM := 0.5          # stamina a dash dodge gives on top of the refund, with Slipstream
const COST_AIR_JUMP := 1.0
const COST_WALL_JUMP := 1.0      # wall jumps after the first one in an airtime
const DASH_GAP := 0.3            # minimum time between dashes
## Same-wall rule: no wall jump off the wall you just jumped from, nor off another side of the same thin
## platform or pillar (`_same_block`), within this distance. You have to go between walls, not climb one.
const SAME_WALL_DIST := 2.5
const WALLJUMP_UP = 4.8
## Upward kick of each wall jump in a row (x WALLJUMP_UP): the first is full, later ones
## lose most of their lift so chained wall jumps aren't a free climb. Wall runner keeps more.
const WALLJUMP_FALLOFF := [1.0, 0.75, 0.35, 0.25, 0.2]     # the 2nd kick counts (a two-kick chimney beats one kick)
const WALLJUMP_FALLOFF_GRIP := [1.0, 0.8, 0.65, 0.5, 0.4, 0.32]
const WALLJUMP_OUT = 6.0
const WALL_SLIDE_FALL = 3.4    # max fall speed while pushing into a wall
const WALL_SLIDE_FALL_GRIP = 2.4   # with "Wall runner" (was 1.4: felt sticky)
const QUICK_DASH_MULT = 1.2
const DOUBLE_JUMP_VELOCITY = 4.2   # rare "Double jump" enhancement
## The mantle (LedgeClimb; everyone has it): push at a ledge in the air and press or hold jump, and you haul yourself up.
## Never without jump (Drayton, Dec 24 2026: "player should have to hit jump to initiate a mantle", then "is there a way for
## holding jump down to also mantle?"). Drayton, Dec 23 2026: the
## best way up something too tall to jump onto was "to jump, wall jump, then barely mantle with no animation". A jump
## (1.04 m) and this reach climb 3.1 m, what the jump, the kick and the old 0.9 m reach climbed together.
const MANTLE_REACH = 2.1       # m above your feet: hands up, just over your eyes
const MANTLE_TIME := Vector2(0.26, 0.5)   # s: a low lip .. a full reach
const MANTLE_EARLY := 0.25     # s: a press this long before you get to the ledge still counts, if it did nothing else
const MANTLE_HOLD_RISE := 2.5  # m/s: with jump held from the ground, the mantle starts once your rise has slowed to this
const MANTLE_EXIT := 0.8       # x run speed as you come over the lip, if you keep pushing
## Hold slide through it and you come over the lip in a slide (Drayton: "exit the mantle with a slide that carries some
## momentum into the next movements like in deadlock"): this x run speed, or what you came in with if that is more.
const MANTLE_SLIDE := 1.35
const MANTLE_SLIDE_MAX := 11.0 # m/s
const MANTLE_LEAN := 5.0       # deg the view leans onto the hand, and nods over the lip
const MANTLE_NOD := 6.0
const CARRY_FADE := 9.0        # m/s^2: how fast the speed you hit the wall with is forgotten
const FEET = 1.0               # capsule centre -> feet
# Fall damage comes from how fast you're falling when you land, not how far you
# fell: a wall slide, air dash or double jump on the way down saves you.
# Drayton, Dec 23 2026: "a lot more forgiving"; hopping down a hallway's stairs hurt. Those drop up to 5 m and a whole
# floor about 8 m, so on foot nothing hurts; only a plunge down a shaft does.
const FALL_DAMAGE := false     # off (Drayton, Dec 23 2026: "let's just take fall damage out for now"); an abyss still costs health
const FALL_SAFE_SPEED = 14.0   # m/s: a 10 m drop from a standstill (was 8.9, 4 m)
const LAND_HEAVY_SPEED = 6.2   # m/s: a landing thuds from here (about a 2 m drop)
var _vent_safe := false      # set by vent_launch: skip fall damage on the next landing
const FALL_DMG = 0.04          # fraction of max health per m/s beyond it
const FALL_DMG_CAP = 0.3       # never more than this much in one landing (from full health)
const SLIDE_LAND_DMG = 0.3     # land holding slide (a roll into the slide): this much of the fall damage (Noah, Dec 15 2026)
const COYOTE = 0.12            # you can still jump this long after leaving a ledge
const STEP_UP = 0.3            # walk up a lip this high without jumping (stray stone, a step)
const STEP_UP_DASH = 0.45      # dashing pops you up onto a slightly higher lip
const HEAD_NUDGE = 0.35        # jumping into the corner of an arch or frame slips you past it
const JUMP_BUFFER = 0.12       # a jump pressed this early still counts on landing

var _coyote := 0.0
var _grip_t := -1.0            # landing grip countdown (-1 = not pending)
var _post_dash_t := 0.0
var _slide_dust_t := 0.0
var _jump_buffer := 0.0
var _dash_t := 0.0
var _dash_mult := 1.0           # this dash's speed and i-frames (cut while ensnared)
## Air blowing against you (the Unblinking Sentry's gust, AbEyeGust): carries you along at this speed on top of your own.
var headwind := Vector3.ZERO
var wade := 1.0                 # your running speed in water, set by WaterPool while you stand in it (1: dry)
var drift := Vector3.ZERO       # the same, from the ground: sliding sand underfoot (SandPull)
var _blown_t := 0.0             # time left thrown along by blow_away, at _blown_v
var _blown_v := Vector3.ZERO
var _fling_hang := 0.0          # s you hang at the end of a fling
var _mire_t := 0.0              # time left held by quicksand (mire)
var _reel_t := 0.0              # still on the Gulping Mossback's tongue, dragged along at _reel_v (reel)
var _reel_v := Vector3.ZERO
var _snare_t := 0.0             # time left caught in the Spore Puffer's net (ensnare)
var _dash_cd := 0.0            # time until the next dash charge comes back
var _dash_stock := 1           # (legacy, unused: dashes are limited by stamina now)
var stamina := 3.0
var _calm := 0.0               # s since the last fight (_watch_fight)
var _fight_scan := 0.0
var _stam_delay := 0.0
var _last_wall_n := Vector3.ZERO
var _last_wall_pos := Vector3.ZERO
# ---- skill-tree capstones ----
const METEOR_SPEED = 17.0      # Meteor Strike: how hard you plunge
const METEOR_RADIUS = 3.6
const METEOR_MIN_DROP = 1.2    # need at least this much air under you to start one
const METEOR_PITCH = -22.0     # look at least this far down (degrees) for an attack to become a slam
const SKY_FALL := 4.0            # m/s: the fastest you fall with Sky Dancer
const PHANTOM_SPEED := 1.5       # Phantom: twice as far, partly faster and partly longer
const PHANTOM_TIME := 4.0 / 3.0
const ENEMY_BODIES := 4          # the collision layer you pass through in a Phantom dash
var _phantom := false            # this dash is one
const MOMENTUM_MAX = 0.4       # Momentum Edge: +40% damage at dash speed
var _meteor := false
var _meteor_y := 0.0
var _dodge_t := 0.0            # the dash's i-frames: an attack landing in them is a dodge (_on_dodge)
var _dodged := false           # this dash has dodged something already (dash_dodged pays once per dash)
var _dash_paid := 0.0          # stamina this dash cost: what a dodge gives back
var _second_wind := true       # Last Stand: once per floor (a new floor makes a new player)
var _sw_t := 0.0
var _sw_rate := 0.0
var _dash_dir := Vector3.ZERO
var _surge_t := 0.0              # a combo special's surge (MeleeCombo): carried along at _surge_v
var _surge_v := Vector3.ZERO
var _air_dashes := 1
var _air_jumps := 0
var _jump_cut_ok := false      # the current rise came from a jump (so releasing Space can shorten it)
var _sliding := false
var _slide_t := 0.0
var _slide_downhill_t := 0.0
var _slide_boost_cd := 0.0
var _crouching := false
var _wall_n := Vector3.ZERO
var _wall_t := 0.0
var _walljumps := 0
var _cam_drop := 0.0
var _fov_kick := 0.0
var _was_on_floor := true
# ---- shield ----
const BASH_SPEED = 10.0
const BASH_TIME = 0.18
const BASH_CD = 1.1
const BASH_GUARD = 12.0
const BASH_RANGE = 2.6
const GUARD_DELAY = 0.8          # guard starts refilling this long after the last blocked hit
const GUARD_BREAK = 1.3          # can't block for this long after the guard runs out
var blocking := false
var guard := 0.0
var _block_t := 0.0              # time since the shield went up (perfect-block window)
var _guard_delay := 0.0
var _guard_broken := 0.0
var _bash_t := 0.0
var _bash_cd := 0.0
var _bash_dir := Vector3.ZERO
var _bash_speed := 10.0
var _sled_t := 0.0           # shield sled: >0 while sledding and just after (no fall damage)
var _low := false             # body shrunk (sliding, crouching, or stuck under something low)
@onready var _body_col: CollisionShape3D = $CollisionShape3D
# ---- grapple (Grappler off-hand) ----
const HOOK_FLY_SPEED = 75.0
const HOOK_ASSIST_DEG = 5.0      # aim assist cone for enemies
const ZIP_STOP = 1.3
const YANK_TIME = 0.7
const SNATCH_WINDOW := 1.6       # s after tearing an enemy out of its attack that a strike is still the grapple's (it takes a moment to come down)
const HOOK_HOLD := 0.18         # s: still held this long after firing, the hook drags the enemy to you; let go sooner, you fly to it
const CLING_TIME = 1.5
const CLING_STOP = 0.6          # Climber's Grip, grapple held: reel all the way in to the wall (ZIP_STOP stops short of it)
const RING_RANGE = 7.0           # vault hook rings only catch from this close
const ZIP_UP_CAP = 5.5           # most upward speed a reel can leave you with (no rocketing up walls)
const RING_LAUNCH = 0.85         # rings sling you on past them
const ZIP_DELAY = 0.07           # a beat after the hook catches before the reel bites...
const ZIP_RAMP = 0.15            # ...then it winds up to full speed over this long
var _zip_age := 0.0
var _grapple_strike_t := 0.0
var hook_charges := 0
var _hook_reload := 0.0
var _hook_state := ""            # "", "fly" (hook in the air), "taut" (caught: tap or hold?), "zip" (reeling you in), "hold" (chain on a pulled enemy), "swing" (you hang from it)
var _hook_press := 0.0           # s since the grapple was pressed...
var _hook_held := false          # ...and it hasn't been let go since
var _hook_point := Vector3.ZERO
var _hook_enemy: Enemy = null
var _hook_miss := false
var _hook_t := 0.0
var _hook_dist := 0.0
var _zip_to_enemy := false
var _hook_ring := false
var _hook_node: Node3D = null   # the ring caught (vault rings can move)
var _cling_t := 0.0
var _grapple_vis: GrappleLine
# --- swinging (Drayton, Dec 31 2026: "real rope swinging", "speed is damage"): hold on stone well above you ---
const SWING_ABOVE := 3.0         # m over your eye the hook must sit to swing under it; lower, or far off and flat, and you whirl round it
const SWING_STEEP := 0.34        # ...and how steep the rope to a wall must be (sine)
const SWING_CLEAR := 1.4         # m your feet pass over the floor at the bottom of the arc: a long rope is reeled in to that...
const SWING_REEL := 11.0         # ...at this many m/s
const SWING_MIN := 6.0           # shortest rope it is reeled in to (on less, you spin)
const SWING_FALL := 2.2          # gravity on the way down (plain gravity on the way up, so every arc gains speed)
const SWING_PUMP := 6.0          # m/s2 you add by pushing along the arc...
const SWING_BRAKE := 14.0        # ...or take off by pushing against it
const SWING_KICK := 6.0          # m/s along your look the catch gives you at the least
const SWING_MAX := 23.0          # m/s on the rope
const SWING_HOP := 3.0           # m/s up as you let go on the way up, more with a jump
const SWING_BACK := 0.35         # s on the rope before letting go gives the hook back: swing to swing
const SWING_BLOCKED := 0.25      # s with stone the rope can't bend round between you and the hook, and it slips off
const SWING_BENDS := 24          # corners it bends round at most
# whirling round a hook in a wall or pillar about your own height (Drayton, Dec 31 2026: hold to "swing around it")
const WHIRL_NEAR := 2.5          # m: closer than this, holding pulls you in as a tap does
const WHIRL_BELOW := 2.5         # m under your eye the hook may sit
const WHIRL_MIN := 4.5           # shortest rope (on less you go round too fast to aim)...
const WHIRL_TIGHT := 3.2         # ...but in a tight room
const WHIRL_LONG := 8.0          # longest it is reeled in to
const WHIRL_REEL := 7.0          # m/s
const WHIRL_KICK := 9.0          # m/s the catch gives you
const WHIRL_GAIN := 2.0          # m/s2 you pick up by yourself...
const WHIRL_PUMP := 5.0          # ...and more by pushing the way you go
const WHIRL_MAX := 17.0
const WHIRL_LIFT := 0.9          # m off the floor it carries you...
const WHIRL_TIME := 3.0          # ...sinking to it in this many s, which ends the swing
const WHIRL_BRUSH := 0.15        # s the rope still pays out after a wall
const WHIRL_STUCK := 0.12        # s wedged in a nook, and it lets go
const WHIRL_EDGE := 3.6          # m along its face from the hook, stone ends: it's something you can go round...
const WHIRL_BEHIND := 4.5        # ...with this much air past that. Else it's a wall of the room
const WHIRL_TURN := 9.0          # rad/s you are turned onto the circle at most: never a sudden change of way
const WHIRL_HEAD_ON := 0.64      # a wall met steeper than this (40 degrees off straight on) ends it
const DRAW_IN := 14.0            # m/s the rope draws you to a wall of the room...
const DRAW_STOP := 2.0           # m from the hook it lets you go
const DRAW_ACCEL := 30.0
const DRAW_SIDE := 9.0           # ...and m/s you can carry yourself to the side meanwhile
const WRAP_LOOSE := 0.35         # rad you swing back off an enemy before the rope comes off it
const WRAP_TIGHT := 2.8          # rad round it: it is wrapped up
const WRAP_HOLD := 2.0           # s it stays so once you let go
const WRAP_BUNDLE := 2.2         # m round one that is wrapped up: whoever hovers or stands that close is tied up with it
const RING_TIME := 5.0           # s round a banded pillar (RuinHookRooms): the hook's end slides round it and the rope never winds up...
const RING_LEVEL := 2.4          # ...and over a drop you stay level this long before you sink
const WHIRL_ROOM := 9.0          # m to either side it looks for walls: a tight room shortens the rope
var _swing_len := 0.0            # m of rope let out now...
var _swing_to := 0.0             # ...and what it's reeled in to
var _swing_t := 0.0
var _swing_cut := 0.0
var _whirl := false              # going round the hook, not hanging from it
var _whirl_min := WHIRL_MIN
var _ring_c := Vector3.ZERO      # the banded pillar the hook slides round, and its radius (0: none)
var _ring_r := 0.0
var _whirl_y := 0.0              # where you started
var _bends: Array = []           # what the rope lies round, from the hook on: [point, which way it turns round it, enemy or null, rad round it]
var _swing_from := Vector3.ZERO  # last place the rope ran free from
var _drawn := false              # the hook is in a wall of the room: it draws you in, until the rope catches on something
var _brush_n := Vector3.ZERO     # the wall you run along in a whirl, its way out
var _brush_t := 0.0
var _whirl_stuck := 0.0
var _swing_v := Vector3.ZERO     # speed before the last move: a wall you brush doesn't take it
var swing_aim := false           # you're aiming at stone you could swing from
var swing_strike := false        # the last grapple strike came out of a swing
var _swing_free := false         # let go of a swing and not landed yet: still a grapple strike
var _hook_n := Vector3.ZERO      # which way the stone the hook bit faces
const ROPE_DEPTH := 0.5          # how far into the world the rope starts (under the launcher's eye on screen)
# ---- staff (Arcanist off-hand) ----
const ARCANIST_WEAPON_MULT := 0.8
var spell_charges := 0
var _spell_reload := 0.0
var ward_hp := 0.0
var legend: PlayerLegends       # blood shield, trails, Cinder Step, Frostglide (legendary properties)
var skill_fx: PlayerSkills      # what the skill tree's notables and keystones do in a fight
var reflections: Reflections    # drops that change your strikes and movement (developer runs)
const PlayerSkills := preload("res://scripts/Player/player_skills.gd")
var dashed_back := false        # the last dash went backward (Backstep)
var _bastion_t := 0.0           # the shield held up since the last block (Bastion)
var _hang_t := 0.0              # Hang Time: held in the air this much longer
var _skim := false              # jumped out of a slide with Ground Skimmer
var ward_t := 0.0
var ward_max := 1.0
var _mantle_t := 0.0
var _mantle_want := 0.0        # s left for a ledge jump was pressed for, but which isn't within reach yet
var _mantle_from := Vector3.ZERO
var _mantle_to := Vector3.ZERO
var _mantle_len := 0.3          # how long this one takes
var _mantle_carry := 0.0        # the speed you came in with
var _carry_v := 0.0             # your best recent speed in the air (hitting the wall kills the real one)
var _mantle_nod := 0.0          # the mantle's nod added to camera.rotation.x last frame
var _air_feet := 0.0            # how high your feet were when you left the ground
var _fall_speed := 0.0         # downward speed on the last frame in the air
var _flask_up := false          # flask raised (Q): clicks drink instead of swinging
var _drink_t := 0.0             # drinking: time left in the swig
var _regen_t := 0.0             # slow-healing draught: time left
var _regen_rate := 0.0
var _safe_pos := Vector3.ZERO   # last spot you stood on solidly (an abyss puts you back here)
var safe_min_y := -1.5          # only spots above this count as safe (a floor sets it from its lowest room)
var _step_ease := 0.0           # camera catch-up after a step up (m still to rise)
var _land_mark: MeshInstance3D  # the faint mark where you'll land, while you're in the air
var _ground_t := 0.0            # how long you've been on the ground
const BASE_HEIGHT := 270.0   # mouse travel is measured in these pixels, whatever the window size

# bob variables
const EYE_HEIGHT := 1.0         # eye above the body centre
const BOB_FREQ = 2.4
const BOB_AMP = 0.08
var t_bob = 0.0
# ---- movement sounds ----
var _step_i := 0                 # which head-bob cycle we're on: a footstep plays each new one
var _slide_snd: AudioStreamPlayer
var _bonk_cd := 0.0
const BONK_SPEED := 8.0          # m/s into a wall (faster than running) for the body-thud
# ---- combat x movement (see MeleeCombo / WeaponMovesets) ----
var _dash_ago := 9.0             # seconds since the last dash started
var _air_hangs := 3              # air-combo hangs left before you touch the ground again
const DASH_ATTACK_WINDOW := 0.18 # an attack this soon after a dash ends is a dash attack
const AIR_HANGS := 3
const DOWN_ATTACK_PITCH := -40.0 # looking further down than this in the air: down attack

# fov variables
const BASE_FOV = 75.0
const FOV_CHANGE = 1.5

# Weapon numbers (damage, reach, arc, crit...) come from Game.stats,
# which is built from the equipped head + haft + gem.

var gravity = 9.8
var alive := true
var _shake := 0.0
var _swing_cam := Vector2.ZERO     # eased MeleeCombo.swing_cam
var _swing_roll_was := 0.0         # the swing roll added to camera.rotation.z last frame
const SWING_CAM_ROLL := 4.0        # degrees of roll at full swing (x Game.swing_cam)
const SWING_CAM_DIP := 0.035       # metres the view dips/rises with a vertical swing
var melee_beat := 0.0           # set by MeleeCombo around a timed step's hits (for the damage number)
var melee_bonus := 1.0          # ...and that step's one-hit bonus (finisher, dodge counter), shown apart
var melee_slash := {}          # set by MeleeCombo around a step's hits: how its hit mark looks (HitSlash.spawn)
var melee: MeleeCombo           # weapon combos (Hatchet for now); other heads use the single swing
var viewmodel: Viewmodel

@onready var head = $Head
@onready var camera = $Head/Camera3D
@onready var anim_player = $AnimationPlayer
@onready var health_component: HealthComponent = $HealthComponent


var held := false                # the title screen looks at the hub: you stand there and take no input

func _ready():
	add_to_group("Player")
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	get_tree().root.window_input.connect(_on_window_input)
	# Health carries over between floors via the Game autoload.
	health_component.invuln_time = 0.6
	health_component.god = Game.god
	health_component.set_max(Game.stats.max_health, Game.health)
	health_component.damage_mult = _damage_mult()
	health_component.health_changed.connect(func(cur, _mx): Game.health = cur)
	health_component.block_hook = _block_check
	legend = PlayerLegends.new(self)
	skill_fx = PlayerSkills.new(self)
	reflections = Reflections.new(self)
	health_component.heal_mult = 1.0 + float(Game.stats.get("heal_pct", 0.0))
	health_component.dodge_hook = _on_dodge
	health_component.death_hook = _on_lethal
	refill()
	_body_col.shape = _body_col.shape.duplicate()
	collision_mask |= 64            # vault grates: they stop you, but not spells, hooks or Blink    # resized when low: don't touch the scene's shared shape
	_grapple_vis = GrappleLine.new()
	add_child(_grapple_vis)
	Game.stats_changed.connect(_on_stats_changed)
	# The old 3D hatchet is replaced by a 2D pixel-art viewmodel (no wall clipping).
	$Head/Camera3D/WeaponPivot.visible = false
	viewmodel = Viewmodel.new()
	add_child(viewmodel)
	viewmodel.impact.connect(_resolve_hits)
	melee = MeleeCombo.new()
	melee.setup(self, viewmodel)
	add_child(melee)
	# Soft warm light around the player so walls nearby are readable.
	var glow := OmniLight3D.new()
	glow.light_color = Color(1.0, 0.78, 0.5)
	glow.light_energy = 0.55
	glow.omni_range = 5.5
	glow.position = Vector3.ZERO
	camera.add_child(glow)
	_make_land_mark()


## Full stamina and a full offhand bar.
func refill() -> void:
	stamina = _stamina_max()
	guard = float(Game.stats.guard_max)
	hook_charges = int(Game.stats.hook_charges)
	spell_charges = int(Game.stats.spell_charges)


func _process(delta):
	if not alive or held or get_tree().paused:
		return
	_update_shield(delta)
	_update_grapple(delta)
	_update_staff(delta)
	_update_flask(delta)
	if _sw_t > 0.0:
		var step := minf(delta, _sw_t)
		_sw_t -= step
		health_component.heal(_sw_rate * step)
	if Input.is_action_just_pressed("attack") and not _flask_up:
		if melee.is_busy():
			melee.press()                    # buffered: chains into the next step of the combo
		elif viewmodel.swinging:
			pass
		elif blocking and not melee.counter_ready():
			_bash()      # (a primed counter fires instead, so a perfect block mid-string flows on)      # every shield can bash; the Ram emblem makes it a heavy bash
		elif _try_meteor():
			pass
		elif melee.handles_current():
			melee.press()
		else:
			viewmodel.swing(Game.stats.attack_speed)
	viewmodel.set_motion(Vector2(velocity.x, velocity.z).length(), is_on_floor())
	_pad_look(delta)
	# screen shake (decays)
	if not Game.settings.screen_shake:
		_shake = 0.0
	if _shake > 0.0:
		_shake = maxf(_shake - delta * 3.0, 0.0)
		camera.h_offset = randf_range(-1, 1) * _shake * 0.06
		camera.v_offset = randf_range(-1, 1) * _shake * 0.06
	else:
		camera.h_offset = 0.0
		camera.v_offset = 0.0
	# the camera moves with a 3D swing (MeleeCombo.swing_cam: x across, y up, -1..1): the view
	# rolls with it and dips a touch, eased so it trails the weapon like a body behind the arm
	var sc: Vector2 = melee.swing_cam * Game.swing_cam_of(melee._head()) if Game.settings.screen_shake else Vector2.ZERO
	_swing_cam = _swing_cam.lerp(sc, minf(delta * 12.0, 1.0))
	camera.v_offset += _swing_cam.y * SWING_CAM_DIP
	if Game.settings.screen_shake:
		camera.v_offset += viewmodel.motion.cam_dip          # knees give as you land


## Mouse look reads straight from the main window, because the 3D world is
## drawn inside a low-res SubViewport (see game_root.tscn) and we don't want
## mouselook to depend on events being forwarded into it.
func _on_window_input(event: InputEvent) -> void:
	# the old floor leaves the tree a moment before it's freed (next floor loading)
	if not is_inside_tree() or not alive or held or get_tree().paused:
		return
	if event is InputEventMouseMotion and Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
		var motion := event as InputEventMouseMotion
		# window pixels -> base-resolution pixels, so sensitivity doesn't change with window size
		var rel := motion.relative * (BASE_HEIGHT / maxf(1.0, float(get_tree().root.size.y)))
		var sens := Game.look_sensitivity()
		head.rotate_y(-rel.x * sens)
		camera.rotate_x(-rel.y * sens * (-1.0 if Game.settings.invert_y else 1.0))
		camera.rotation.x = clamp(camera.rotation.x, deg_to_rad(-80), deg_to_rad(70))


## Right stick look (Gamepad.look_step), framed like mouse look.
func _pad_look(delta: float) -> void:
	if Game.pad == null or Input.get_mouse_mode() != Input.MOUSE_MODE_CAPTURED:
		return
	var turn: Vector2 = Game.pad.look_step(delta)
	if turn == Vector2.ZERO:
		return
	head.rotate_y(-turn.x)
	camera.rotate_x(-turn.y * (-1.0 if Game.settings.invert_y else 1.0))
	camera.rotation.x = clamp(camera.rotation.x, deg_to_rad(-80), deg_to_rad(70))


func _physics_process(delta):
	if not is_on_floor():
		velocity.y -= gravity * delta
	if _hang_t > 0.0:
		_hang_t -= delta
		velocity.y = maxf(velocity.y, 0.0) if not is_on_floor() else velocity.y

	if not alive:
		velocity.x = lerp(velocity.x, 0.0, delta * 6.0)
		velocity.z = lerp(velocity.z, 0.0, delta * 6.0)
		move_and_slide()
		return
	if held:
		velocity = Vector3(0.0, velocity.y, 0.0)
		move_and_slide()
		_was_on_floor = is_on_floor()              # (no landing when you take over)
		return
	if legend != null:
		legend.tick(delta)
		skill_fx.tick(delta)
		reflections.tick(delta)
	if velocity.y < -SKY_FALL and not _meteor and Game.perk("sky_dancer"):
		velocity.y = -SKY_FALL
	# --- on the Gulping Mossback's tongue: dragged in, free only to look, strike, block and cast ---
	if _reel_t > 0.0:
		_reel_t -= delta
		velocity.x = _reel_v.x
		velocity.z = _reel_v.z
		_jump_buffer = 0.0
		_finish_move(delta, is_on_floor(), RUN_SPEED)
		return
	# --- grapple: hanging on a wall (Climber's Grip), or being reeled in ---
	if _cling_t > 0.0:
		_cling_t -= delta
		velocity = Vector3.ZERO
		if Input.is_action_just_pressed("jump") or Input.is_action_just_pressed("slide"):
			_cling_t = 0.0      # let go: the jump below becomes a wall jump
		elif not Input.is_action_pressed("block"):
			_cling_t = 0.0      # let go of the grapple: you drop
		else:
			_fall_speed = 0.0
			_finish_move(delta, false, RUN_SPEED)
			return
	if _hook_state == "zip" and _zip_step(delta):
		_finish_move(delta, false, RUN_SPEED)
		return
	if _hook_state == "swing":
		_swing_step(delta)
		_finish_move(delta, false, RUN_SPEED)
		return
	if _swing_free and is_on_floor():
		_swing_free = false
		_grapple_strike_t = DASH_ATTACK_WINDOW         # a strike as you touch down still counts

	var on_floor := is_on_floor()
	var run_speed: float = RUN_SPEED * Game.stats.move_speed
	if blocking:
		run_speed *= float(Game.stats.block_move)
	run_speed *= melee.move_mult() * wade
	if _drink_t > 0.0:
		run_speed *= float(Game.stats.flask_slow)     # drinking: slow going, no dash
	elif _flask_up:
		run_speed *= 0.85
	# --- caught in quicksand: held still, sinking ---
	if _mire_t > 0.0:
		_mire_t = maxf(_mire_t - delta, 0.0)
		velocity.x = 0.0
		velocity.z = 0.0
		_jump_buffer = 0.0
		_finish_move(delta, on_floor, run_speed)
		return
	# --- caught in a net: held still, then slowed, fading ---
	if _snare_t > 0.0:
		_snare_t = maxf(_snare_t - delta, 0.0)
		get_tree().call_group("HUD", "set_snare", snare_k())
		run_speed *= 1.0 - SNARE_MOVE * snare_k()
		if snared_still():
			velocity.x = 0.0
			velocity.z = 0.0
			_jump_buffer = 0.0
			_finish_move(delta, on_floor, run_speed)
			return
	# --- shield bash: a short shove forward ---
	if _bash_t > 0.0:
		_bash_t -= delta
		velocity.x = _bash_dir.x * _bash_speed
		velocity.z = _bash_dir.z * _bash_speed
		for w in get_tree().get_nodes_in_group("BashBreak"):
			var to_w: Vector3 = (w as Node3D).global_position - global_position
			to_w.y = 0.0
			if to_w.length() < 2.2 and _bash_dir.dot(to_w.normalized()) > 0.4:
				w.call("bash_break")
		_finish_move(delta, on_floor, run_speed)
		return
	# --- mantle in progress: up first, then over the lip ---
	if _mantle_t > 0.0:
		_mantle_step(delta, run_speed)
		return
	# --- fall damage: from your downward speed when you hit the ground ---
	if on_floor:
		if not _was_on_floor:
			skill_fx.on_land()
			if _meteor:
				_meteor_land()
			else:
				_land_sound(_fall_speed)
				_land(_fall_speed)
			_air_hangs = AIR_HANGS
		_fall_speed = 0.0
		# a safe spot: stood on for a moment and not right at a drop (checked straight down
		# a little ahead of you, so you aren't put back on the very edge you slipped off)
		_ground_t += delta
		if _ground_t > 0.25 and global_position.y > safe_min_y:
			var ahead := Vector3(velocity.x, 0.0, velocity.z).normalized() * 0.6
			var q := PhysicsRayQueryParameters3D.create(global_position + ahead + Vector3.UP * 0.2,
				global_position + ahead + Vector3.DOWN * 1.6, 1)
			if not get_world_3d().direct_space_state.intersect_ray(q).is_empty():
				_safe_pos = global_position
	else:
		_ground_t = 0.0
		if _meteor:
			velocity.y = minf(velocity.y, -METEOR_SPEED)
		_fall_speed = maxf(-velocity.y, 0.0)
	speed = run_speed
	var input_dir := Input.get_vector("left", "right", "forward", "back")
	var direction: Vector3 = (head.global_transform.basis * Vector3(input_dir.x, 0, input_dir.y))
	direction.y = 0.0
	direction = direction.normalized()
	var hv := Vector2(velocity.x, velocity.z)
	var dir2 := Vector2(direction.x, direction.z)

	# --- timers ---
	# dash charges come back one at a time
	_dash_cd = maxf(_dash_cd - delta, 0.0)
	if is_on_floor() and _sled_t > 0.0 and not _sliding:
		_sled_t = maxf(_sled_t - delta, 0.0)      # sled fall-safety lasts until you're down
	var smax := _stamina_max()
	_watch_fight(delta)
	if _stam_delay > 0.0:
		_stam_delay -= delta
	elif stamina < smax:
		stamina = minf(stamina + stamina_rate() * delta, smax)
	stamina = minf(stamina, smax)
	get_tree().call_group("HUD", "set_stamina", stamina, smax)
	_dodge_t = maxf(_dodge_t - delta, 0.0)
	_slide_boost_cd = maxf(_slide_boost_cd - delta, 0.0)
	_jump_buffer = maxf(_jump_buffer - delta, 0.0)
	_wall_t = maxf(_wall_t - delta, 0.0)
	_fov_kick = move_toward(_fov_kick, 0.0, delta * 30.0)
	var st: Dictionary = Game.stats
	if on_floor:
		_coyote = COYOTE
		_air_dashes = _max_air_dashes(st)
		_air_jumps = _max_air_jumps(st)
		_walljumps = 0
		_last_wall_n = Vector3.ZERO
		_air_feet = global_position.y - FEET
		_carry_v = hv.length()
	else:
		_coyote = maxf(_coyote - delta, 0.0)
		_carry_v = maxf(hv.length(), _carry_v - CARRY_FADE * delta)
	if Input.is_action_just_pressed("jump"):
		_jump_buffer = JUMP_BUFFER

	# --- dash (Shift): a burst in the input direction, or where you're looking; once more in the air.
	# Only the Guardian can dash backward: for everyone else the backward part of the
	# input is dropped (back-left dashes left), and straight back doesn't dash at all.
	var dash_dir := direction if direction != Vector3.ZERO else _look_flat()
	if float(Game.boons.get("back_dash", 0.0)) <= 0.0:
		var fwd := _look_flat()
		var back := dash_dir.dot(fwd)
		if back < -0.01:
			dash_dir = dash_dir - fwd * back
			dash_dir = dash_dir.normalized() if dash_dir.length() > 0.2 else Vector3.ZERO
	var stam_before := stamina
	if Input.is_action_just_pressed("sprint") and _drink_t <= 0.0 and dash_dir != Vector3.ZERO and _dash_cd <= 0.0 and _dash_t <= 0.0 and (on_floor or _air_dashes > 0) \
			and ((legend != null and legend.on_frost()) or Game.curse("weightless") or _spend(COST_DASH_QUICK if st.quick_dash else COST_DASH)):
		_dash_dir = dash_dir
		dashed_back = dash_dir.dot(_look_flat()) < -0.5
		_dash_mult = 1.0 - SNARE_DASH * snare_k()     # ensnared: a shorter dash, shorter i-frames
		_phantom = Game.perk("phantom")
		var dash_time := DASH_TIME * (PHANTOM_TIME if _phantom else 1.0)
		_dash_t = dash_time
		_dash_cd = DASH_GAP
		_dodge_t = (dash_time + 0.05) * _dash_mult
		skill_fx.on_dash()
		reflections.on_dash()
		_dodged = false
		_dash_paid = stam_before - stamina            # (nothing on frozen ground)
		if _meteor:
			_meteor = false
			viewmodel.meteor_cancel()
		if not on_floor:
			_air_dashes -= 1
		_sliding = false
		_crouching = false
		health_component.grant_dash_invuln((dash_time + 0.05) * _dash_mult)
		_fov_kick = 10.0
		Sfx.play("dash" if on_floor else "air_dash")
		_dash_ago = 0.0
		melee.movement("dash")
		# (at your feet: at head height it covered the whole view when an enemy stopped the dash)
		FX.puffs(get_parent(), global_position + Vector3.DOWN * 0.9, Color(0.8, 0.85, 1.0), 8, 1.4)
	if _surge_t > 0.0 and _dash_t <= 0.0:
		_surge_t -= delta
		velocity = Vector3(_surge_v.x, _surge_v.y if not on_floor or _surge_v.y > 0.0 else 0.0, _surge_v.z)
		_smash_ahead(Vector2(_surge_v.x, _surge_v.z))
		if _surge_t <= 0.0:
			velocity *= 0.3                    # arrive and plant: most of the speed goes into the hit
			_post_dash_t = POST_DASH_GRACE
		_finish_move(delta, on_floor, run_speed)
		return
	if _dash_t > 0.0:
		_dash_t -= delta
		var dv: Vector3 = _dash_dir * DASH_SPEED * float(Game.stats.move_speed) * (QUICK_DASH_MULT if st.quick_dash else 1.0) * _dash_mult
		velocity = Vector3(dv.x, 0.0, dv.z) * (PHANTOM_SPEED if _phantom else 1.0)      # (what you keep after it stays the same)
		_smash_ahead(Vector2(dv.x, dv.z))
		# dash-jump: jump out of a ground dash and carry most of its speed into the air
		if _jump_buffer > 0.0 and (on_floor or _coyote > 0.0):
			_dash_t = 0.0
			velocity.x = dv.x * DASH_JUMP_KEEP * DASH_CARRY / DASH_SPEED
			velocity.z = dv.z * DASH_JUMP_KEEP * DASH_CARRY / DASH_SPEED
			velocity.y = _jump_v(st)
			_jump_cut_ok = true
			_jump_buffer = 0.0
			_coyote = 0.0
			_fov_kick = 12.0
			skill_fx.on_jump()
			Sfx.play("jump", 1.0)
			_finish_move(delta, false, run_speed_for(st))
			return
		if _dash_t <= 0.0:
			velocity.x = dv.x * DASH_KEEP * DASH_CARRY / DASH_SPEED
			velocity.z = dv.z * DASH_KEEP * DASH_CARRY / DASH_SPEED
			if on_floor:
				_post_dash_t = POST_DASH_GRACE
			# dashing into the ground while holding slide flows straight into a slide
			if on_floor and Input.is_action_pressed("slide"):
				_start_slide(Vector2(velocity.x, velocity.z))
		_finish_move(delta, on_floor, run_speed)
		return

	# --- slide (Ctrl / C); pressing it while slow just crouches ---
	var slide_press: bool = Input.is_action_just_pressed("slide") or (not _was_on_floor and Input.is_action_pressed("slide"))
	if on_floor and not _sliding and slide_press:
		if hv.length() > run_speed * 0.6:
			_start_slide(hv)
			_crouching = false
			hv = Vector2(velocity.x, velocity.z)
		elif melee.phase != "":
			# mid-swing you're slowed or stopped against the enemy, but a slide there is a combo
			# move (the slide strike), so it slides from a standstill instead of crouching
			var f := _look_flat()
			var dir := dir2 if dir2 != Vector2.ZERO else Vector2(f.x, f.z)
			_start_slide(dir * maxf(hv.length(), 0.1))
			_crouching = false
			hv = Vector2(velocity.x, velocity.z)
		else:
			_crouching = true
	if _crouching and (not Input.is_action_pressed("slide") or not on_floor):
		_crouching = false
	if _crouching:
		run_speed *= CROUCH_SPEED
	var sled := false
	if _sliding:
		_slide_downhill_t = maxf(0.0, _slide_downhill_t - delta)
		var fn := get_floor_normal() if on_floor else Vector3.UP
		var slope := Vector2(fn.x, fn.z)
		sled = blocking and on_floor and slope.length() > 0.1
		if sled:
			hv += slope.normalized() * gravity * slope.length() * SLED_GRIP * delta
			hv = hv.limit_length(SLED_MAX)
			_sled_t = 0.4
		var step_below := not on_floor and velocity.y <= 0.0 and _slide_has_step_below()
		var downhill := step_below or (on_floor and (slope.dot(hv.normalized()) > 0.01 or _slide_downhill_t > 0.0))
		var longer := 1.0 + float(st.get("slide_time", 0.0))     # skill tree
		var glide: bool = legend != null and legend.on_frost()   # Frostglide: full speed on frozen ground
		glide = glide or Game.perk("perpetual_motion")
		if not sled and not downhill and not glide:
			_slide_t += delta
		var mag := hv.length() if sled or downhill or glide else maxf(hv.length() - (LONG_SLIDE_FRICTION if st.long_slide else SLIDE_FRICTION) / longer * delta, 0.0)
		if dir2 != Vector2.ZERO and hv.length() > 0.1:
			hv = hv.normalized().slerp(dir2, minf(1.0, 1.5 * delta)) * mag
		else:
			hv = hv.normalized() * mag if hv.length() > 0.1 else Vector2.ZERO
		var max_t: float = (LONG_SLIDE_TIME if st.long_slide else SLIDE_MAX_TIME) * longer
		if not Input.is_action_pressed("slide") or (not sled and (mag < SLIDE_MIN_SPEED or _slide_t > max_t)) or (not on_floor and not step_below):
			_sliding = false
			# still holding the key: settle into a crouch instead of popping up
			if on_floor and Input.is_action_pressed("slide"):
				_crouching = true
				run_speed *= CROUCH_SPEED

	# low body: while sliding / crouching, and for as long as there's no headroom to stand
	var want_low := _sliding or _crouching
	if not want_low and _low and test_move(global_transform, Vector3.UP * (STAND_H - LOW_H)):
		want_low = true
		if on_floor:
			run_speed *= CROUCH_SPEED
	_set_low(want_low)

	if _sliding:
		_smash_ahead(hv)

	# --- jumping: normal / coyote, out of a slide (keeps all speed), off walls ---
	if _jump_buffer > 0.0:
		if on_floor or _coyote > 0.0:
			velocity.y = _jump_v(st)
			_jump_cut_ok = true
			if _sliding and Game.perk("ground_skimmer"):
				hv = (hv * 1.2).limit_length(maxf(hv.length(), run_speed_for(st) * AIR_SPEED_MAX))
				_skim = true
			_sliding = false
			_crouching = false
			_jump_buffer = 0.0
			_coyote = 0.0
			Sfx.play("jump")
			melee.movement("jump")
			skill_fx.on_jump()
		else:
			# at a ledge you can haul yourself onto, or will be able to by the top of this jump: that, not a kick
			var ledge := _ledge(dir2, maxf(_rise_left(velocity.y) - 0.05, 0.0))
			if not ledge.is_empty():
				_jump_buffer = 0.0
				if ledge.rise <= MANTLE_REACH:
					_start_mantle(ledge)
					_finish_move(delta, false, run_speed)
					return
				_mantle_want = velocity.y / gravity + 0.05
			elif dir2 != Vector2.ZERO:
				_mantle_want = MANTLE_EARLY - JUMP_BUFFER + _jump_buffer
			var n := _wall_normal() if _walljumps < int(st.wall_jumps) and ledge.is_empty() else Vector3.ZERO
			if n != Vector3.ZERO and _same_block(global_position - n * 0.5):
				n = Vector3.ZERO      # same wall as the last jump, or round its corner: no climbing one wall
			if n != Vector3.ZERO and _walljumps > 0 and not _spend(COST_WALL_JUMP):
				n = Vector3.ZERO      # out of stamina: the first wall jump is free, the rest cost
			if n != Vector3.ZERO:
				var speed_before := hv.length()
				var out := Vector2(n.x, n.z) * WALLJUMP_OUT
				# keep the speed you had along the wall, kick away from it
				var along := hv - Vector2(n.x, n.z) * hv.dot(Vector2(n.x, n.z))
				hv = along + out
				# never faster sideways than you arrived (or the kick itself): stops wall jumps
				# flinging you across rooms, especially jumping off backwards (KAN-14)
				hv = hv.limit_length(maxf(speed_before, WALLJUMP_OUT))
				var fall_off: Array = WALLJUMP_FALLOFF_GRIP if int(st.wall_jumps) > ItemDB.BASE_WALL_JUMPS else WALLJUMP_FALLOFF
				var lift: float = WALLJUMP_UP * float(fall_off[mini(_walljumps, fall_off.size() - 1)])
				velocity.y = maxf(velocity.y, lift)
				# only the first wall jump of an airtime hands back your air dash; none hand back
				# the air jump (repeat wall jumps + air jumps made climbing far too easy)
				if _walljumps == 0:
					_air_dashes = _max_air_dashes(st)
				_walljumps += 1
				_mantle_want = 0.0
				_last_wall_n = n
				_last_wall_pos = global_position
				_jump_cut_ok = false
				_jump_buffer = 0.0
				_fov_kick = 5.0
				FX.dust_ring(get_parent(), global_position + Vector3.UP * 0.8 - n * 0.3, 0.8)
				Sfx.play("wall_jump" if _walljumps <= 1 else "wall_jump_chain")
				melee.movement("jump")
				skill_fx.on_jump()
				_kicked_off(n)
			elif ledge.is_empty() and _air_jumps > 0 and _spend(COST_AIR_JUMP):
				# double jump (rare enhancement); also cuts with an early release
				_air_jumps -= 1
				_mantle_want = 0.0
				velocity.y = _jump_v(st) * (DOUBLE_JUMP_VELOCITY / JUMP_VELOCITY)
				_jump_cut_ok = true
				_jump_buffer = 0.0
				FX.puffs(get_parent(), global_position + Vector3.DOWN * 0.8, Color(0.85, 0.9, 1.0), 10, 2.0)
				Sfx.play("air_jump")
				melee.movement("jump")
				skill_fx.on_jump()

	# --- mantle: jump is held, or was pressed for this ledge a moment before it came within reach. Never without jump ---
	_mantle_want = 0.0 if on_floor else maxf(_mantle_want - delta, 0.0)
	var held: bool = not on_floor and velocity.y < MANTLE_HOLD_RISE and Input.is_action_pressed("jump")
	if _mantle_want > 0.0 or held:
		var ledge := _ledge(dir2)
		# (just held, a ledge this jump clears anyway is jumped onto)
		if not ledge.is_empty() and (_mantle_want > 0.0 or ledge.rise > _rise_left(velocity.y)):
			_start_mantle(ledge)
			_finish_move(delta, false, run_speed)
			return

	# --- running and air control ---
	_post_dash_t = maxf(_post_dash_t - delta, 0.0)
	# landing grip (see LAND_GRIP_*): armed on touchdown, cancelled by leaving the ground
	if on_floor and not _was_on_floor:
		_grip_t = LAND_GRIP_DELAY
		if _skim:                                    # Ground Skimmer: no landing grip, and the speed holds a moment
			_skim = false
			_grip_t = -1.0
			_post_dash_t = 0.5
	elif not on_floor:
		_grip_t = -1.0
	if _grip_t >= 0.0:
		_grip_t -= delta
		if _grip_t < 0.0 and not _sliding and _dash_t <= 0.0 and hv.length() > run_speed:
			hv = hv.normalized() * (run_speed + (hv.length() - run_speed) * LAND_GRIP_KEEP)
	if not _sliding:
		if on_floor:
			if hv.length() > run_speed + 0.1:
				# carried momentum: bleed it off and let input steer it (held briefly
				# right after a ground dash, so a quick jump keeps it)
				var mag := move_toward(hv.length(), run_speed, (0.0 if _post_dash_t > 0.0 else OVERSPEED_DECAY) * delta)
				var d := hv.normalized()
				if dir2 != Vector2.ZERO:
					d = d.slerp(dir2, minf(1.0, 6.0 * delta))
				else:
					mag = move_toward(hv.length(), 0.0, GROUND_STOP * delta)
				hv = d * mag
			elif dir2 != Vector2.ZERO:
				hv = hv.move_toward(dir2 * run_speed, GROUND_ACCEL * delta)
			else:
				hv = hv.move_toward(Vector2.ZERO, GROUND_STOP * delta)
		elif hv.length() > run_speed * 0.9 and dir2 != Vector2.ZERO and -hv.normalized().dot(dir2) <= 0.3:
			# Source-style air strafing: acceleration only adds speed along the input direction
			# up to a small cap, so holding a strafe key while turning the mouse the same way
			# curves you around AND gains speed. Holding forward alone just keeps your speed.
			var add := AIR_STRAFE_CAP - hv.dot(dir2)
			if add > 0.0:
				hv += dir2 * minf(add, AIR_STRAFE_ACCEL * run_speed * delta)
			hv = hv.limit_length(maxf(run_speed * AIR_SPEED_MAX, hv.length() - AIR_OVERSPEED_DECAY * delta * 0.3))
		elif dir2 == Vector2.ZERO:
			pass        # Source-style: no air friction - with no keys held you keep your speed
		elif hv.length() > run_speed:
			# pulling back against carried momentum: brake
			var against := -hv.normalized().dot(dir2)
			hv = hv.normalized() * move_toward(hv.length(), run_speed, (AIR_BRAKE * 0.7 * against if against > 0.3 else 0.0) * delta)
		elif dir2 != Vector2.ZERO:
			# gentle toward where you're pushing, strong against where you're going
			var against := clampf(-hv.normalized().dot(dir2), 0.0, 1.0) if hv.length() > 0.1 else 0.0
			hv = hv.move_toward(dir2 * run_speed, lerpf(AIR_ACCEL, AIR_BRAKE, against) * delta)

	velocity.x = hv.x
	velocity.z = hv.y
	# wall slide: pushing into a wall slows your fall
	var slide_fall: float = WALL_SLIDE_FALL_GRIP if int(st.wall_jumps) > ItemDB.BASE_WALL_JUMPS else WALL_SLIDE_FALL
	if not on_floor and velocity.y < -slide_fall and _wall_t > 0.0 and dir2.dot(-Vector2(_wall_n.x, _wall_n.z)) > 0.3:
		velocity.y = -slide_fall
	# variable jump height: let go of Space early for a short hop
	if _jump_cut_ok and not on_floor and velocity.y > 0.0 and not Input.is_action_pressed("jump"):
		# (not when that would put the ledge you're jumping at out of reach: you let go to press again for the mantle)
		var ledge := _ledge(dir2, _rise_left(velocity.y))
		if ledge.is_empty() or ledge.rise <= MANTLE_REACH + _rise_left(velocity.y * JUMP_CUT) - 0.05:
			velocity.y *= JUMP_CUT
		_jump_cut_ok = false
	if on_floor or velocity.y <= 0.0:
		_jump_cut_ok = false
	_finish_move(delta, on_floor, run_speed)


## Caught in the Spore Puffer's net (SporeWeb): held still, then slowed (SNARE_*).
func ensnare() -> void:
	_snare_t = SNARE_TIME
	velocity.x = 0.0
	velocity.z = 0.0
	_dash_t = 0.0
	_surge_t = 0.0
	_sliding = false
	get_tree().call_group("HUD", "set_snare", 1.0)


## Thrown along at `v` for up to `time` s, or until a wall: your own steering does nothing meanwhile. No damage.
func blow_away(v: Vector3, time: float, up: float = 0.0) -> void:
	_blown_v = Vector3(v.x, 0.0, v.z)
	_blown_t = time
	velocity.y = maxf(velocity.y, up)
	_fling_hang = 0.0
	_mantle_t = 0.0
	_dash_t = 0.0
	_surge_t = 0.0
	_sliding = false
	_fov_kick = 8.0


## Thrown so that you are at `to` in `time` s (RingPath), then you hang there for `hang` s. `slide`: along the floor, still sliding.
func fling(to: Vector3, time: float, hang: float = 0.0, slide: bool = false) -> void:
	var way := to - global_position
	blow_away(way / time, time)
	velocity.y = 0.0 if slide else way.y / time + gravity * time * 0.5
	_sliding = slide
	_slide_t = 0.0
	_fling_hang = hang
	_hang_t = 0.0
	_jump_cut_ok = false
	_air_dashes = maxi(_air_dashes, 1)


## Dragged along at `v` (AbGulp), called again every step for as long as it lasts: no walking, jumping, dashing or sliding meanwhile.
func reel(v: Vector3) -> void:
	if _reel_t <= 0.0:
		_dash_t = 0.0
		_surge_t = 0.0
		_sliding = false
		_blown_t = 0.0
		_mire_t = 0.0
		_cling_t = 0.0
		_hook_state = ""
	_mantle_t = 0.0
	_reel_v = Vector3(v.x, 0.0, v.z)
	_reel_t = 0.1


func let_go() -> void:
	_reel_t = 0.0


func is_blown() -> bool:
	return _blown_t > 0.0


## Caught in quicksand (Quicksand): held still for `time`. You can still strike and block.
func mire(time: float) -> void:
	_mire_t = time
	velocity.x = 0.0
	velocity.z = 0.0
	_surge_t = 0.0


## Moving too fast for quicksand to take hold.
func dashing_or_sliding() -> bool:
	return _dash_t > 0.0 or _sliding or _surge_t > 0.0


## How strongly the net still holds you: 1 while held still, then fading to 0 (eased out).
func snare_k() -> float:
	if _snare_t <= 0.0:
		return 0.0
	var since := SNARE_TIME - _snare_t
	if since < SNARE_HOLD:
		return 1.0
	var u := (since - SNARE_HOLD) / (SNARE_TIME - SNARE_HOLD)
	return (1.0 - u) * (1.0 - u)


func snared_still() -> bool:
	return _snare_t > SNARE_TIME - SNARE_HOLD


func run_speed_for(st: Dictionary) -> float:
	return RUN_SPEED * float(st.move_speed)


## Shared end of the physics step: camera feel, then move.
func _finish_move(delta: float, on_floor: bool, run_speed: float) -> void:
	# camera dips while sliding
	var drop_to: float = SLIDE_CAM_DROP if _sliding else (CROUCH_CAM_DROP if _crouching or _low else 0.0)
	if _mire_t > 0.0:
		drop_to = maxf(drop_to, MIRE_CAM_DROP)
	_cam_drop = lerpf(_cam_drop, drop_to, delta * 12.0)
	# head bob (not while sliding or dashing)
	if on_floor and not _sliding and _dash_t <= 0.0:
		t_bob += delta * Vector2(velocity.x, velocity.z).length()
		# a footstep at the bottom of each bob (one per head-bob cycle)
		var step := int(floor((t_bob * BOB_FREQ - PI * 1.5) / TAU))
		if step != _step_i:
			_step_i = step
			var spd := Vector2(velocity.x, velocity.z).length()
			if spd > 1.0:
				Sfx.play("footstep", (-5.0 if _crouching else 0.0) + clampf((spd - RUN_SPEED) * 0.6, -4.0, 3.0))
	if not _sliding and _slide_snd:
		Sfx.fade_out(_slide_snd, _slide_snd.stream)
		_slide_snd = null
	# the eye really sits 1 m up (it used to be a 1 m lens offset, which slid the view
	# forward through walls when looking down)
	_step_ease = move_toward(_step_ease, 0.0, delta * 3.0)
	camera.transform.origin = Vector3.UP * EYE_HEIGHT + _headbob(t_bob) + Vector3.DOWN * (_cam_drop + _step_ease)
	# hauling yourself up: your weight comes onto the hand, the shoulder leans in, and you nod over the lip
	var haul := 0.0
	var nod := 0.0
	if _mantle_t > 0.0 and Game.settings.screen_shake:
		var mk := 1.0 - _mantle_t / _mantle_len
		var big := inverse_lerp(MANTLE_TIME.x, MANTLE_TIME.y, _mantle_len) * 0.7 + 0.3
		haul = sin(mk * PI) * big
		nod = -deg_to_rad(MANTLE_NOD) * big * sin(clampf((mk - 0.2) / 0.8, 0.0, 1.0) * PI)
		camera.transform.origin += Vector3.DOWN * 0.09 * big * sin(clampf(mk / 0.35, 0.0, 1.0) * PI)
	if alive:
		camera.rotation.x += nod - _mantle_nod
		_mantle_nod = nod
	# sliding: lean into it, and kick up dust as you go
	var roll := 0.0
	if _sliding:
		var right: Vector3 = head.global_transform.basis.x
		var side := Vector3(velocity.x, 0.0, velocity.z).normalized().dot(right)
		roll = -SLIDE_ROLL * (0.5 + 0.5 * absf(side)) * (signf(side) if absf(side) > 0.2 else 1.0)
		_slide_dust_t -= delta
		if _slide_dust_t <= 0.0 and on_floor:
			_slide_dust_t = 0.05
			FX.puffs(get_parent(), global_position + Vector3.DOWN * 0.9, Color(0.8, 0.78, 0.72), 3, 1.4)
	elif _hook_state == "swing" and Game.settings.screen_shake:      # leaning with the rope
		roll = -SLIDE_ROLL * clampf((_swing_pivot() - _rope_at()).normalized().dot(head.global_transform.basis.x) * 1.5, -1.0, 1.0)
	if alive:
		var swing_roll := deg_to_rad(-_swing_cam.x * SWING_CAM_ROLL)   # the head tips the way the blade travels
		swing_roll += deg_to_rad(MANTLE_LEAN) * haul                  # ... or onto the hand on the ledge
		if Game.settings.screen_shake and not _sliding:
			swing_roll += deg_to_rad(viewmodel.motion.cam_lean)       # ... or into a strafe
		camera.rotation.z = lerpf(camera.rotation.z - _swing_roll_was, roll, delta * 10.0) + swing_roll
		_swing_roll_was = swing_roll
	viewmodel.set_crouch(1.0 if _sliding else (0.6 if _crouching else 0.0))
	# FOV widens with speed, plus a kick on dashes and wall jumps
	var spd := clampf(Vector2(velocity.x, velocity.z).length(), 0.5, run_speed * 2.5)
	var target_fov: float = float(Game.settings.fov) + FOV_CHANGE * spd + _fov_kick
	camera.fov = lerpf(camera.fov, target_fov, delta * 8.0)
	_was_on_floor = on_floor
	_dash_ago += delta
	if _blown_t > 0.0:
		_blown_t -= delta
		velocity.x = _blown_v.x
		velocity.z = _blown_v.z
		if _blown_t <= 0.0 and _fling_hang > 0.0:
			_hang_t = _fling_hang
			_fling_hang = 0.0
			velocity = Vector3(velocity.x * 0.15, 0.0, velocity.z * 0.15)
	var pre_move := Vector2(velocity.x, velocity.z)
	var pre_vy := velocity.y
	var sliding_down := _sliding and pre_vy <= 0.0 and (on_floor or _slide_has_step_below())
	var start_y := global_position.y
	var snap := floor_snap_length
	if sliding_down:
		floor_snap_length = maxf(snap, SLIDE_STAIR_SNAP)
	move_and_slide()
	if sliding_down:
		# Descending rounded tread corners can briefly push the capsule upward.
		if not is_on_floor():
			apply_floor_snap()
		floor_snap_length = snap
		var drop := start_y - global_position.y
		if not is_on_wall() and drop > 0.01 and (is_on_floor() or _slide_has_step_below()):
			_slide_downhill_t = SLIDE_DOWNHILL_GRACE
			# Convert the drop into speed. A snapped step adds energy once, at landing.
			# Shield sled already accelerates along ramp normals.
			if not blocking or get_floor_normal().y > 0.995:
				var speed := pre_move.length()
				var boosted := sqrt(speed * speed + 2.0 * gravity * drop)
				var horizontal := pre_move.normalized() * minf(boosted, maxf(speed, SLIDE_DOWNHILL_CAP))
				velocity.x = horizontal.x
				velocity.z = horizontal.y
	if _blown_t > 0.0 and is_on_wall() and get_wall_normal().dot(_blown_v.normalized()) < -0.5:
		_blown_t = 0.0                   # the wall stopped you
	var carried := headwind + drift
	if carried != Vector3.ZERO and _blown_t <= 0.0:
		var rest := move_and_collide(carried * delta)
		if rest:                         # along a pillar or the wall, not stuck on it
			move_and_collide(rest.get_remainder().slide(rest.get_normal()))
	_head_nudge(pre_vy, pre_move)
	_unwedge(pre_vy, start_y, delta)
	_step_up(pre_move, delta)
	_update_land_mark()
	_bonk_cd = maxf(_bonk_cd - delta, 0.0)
	if is_on_wall() and _bonk_cd <= 0.0:
		# slammed into a wall: a dull body thud, louder the harder you hit
		var wn := get_wall_normal()
		var into := -pre_move.dot(Vector2(wn.x, wn.z))
		if into > BONK_SPEED:
			_bonk_cd = 0.4
			Sfx.play("wall_bonk", clampf((into - DASH_SPEED) * 0.5, -6.0, 0.0))
	if not is_on_floor() and is_on_wall():
		_wall_n = get_wall_normal()
		_wall_t = 0.15


## Stair corners can have an unwalkable capsule normal with a tread underfoot.
## Keep the slide across that short gap only when level geometry is within a step.
func _slide_has_step_below() -> bool:
	var feet := global_position - Vector3.UP * FEET
	var query := PhysicsRayQueryParameters3D.create(feet + Vector3.UP * 0.08, feet - Vector3.UP * SLIDE_STAIR_SNAP, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return not hit.is_empty() and hit.collider is StaticBody3D and hit.normal.y >= cos(floor_max_angle)


## Walking (or dashing) into a low lip lifts you onto it instead of stopping you: try the
## same move from STEP_UP higher, then settle down onto whatever's there. Only onto level
## stone (never an enemy), and only when you were pushing into it.
func _step_up(pre_move: Vector2, delta: float) -> void:
	if not is_on_wall() or pre_move.length() < 1.0:
		return
	var dashing := _dash_t > 0.0
	if not (_was_on_floor or is_on_floor() or dashing):
		return
	var wn := get_wall_normal()
	if pre_move.normalized().dot(-Vector2(wn.x, wn.z)) < 0.4:
		return
	var rise := STEP_UP_DASH if dashing else STEP_UP
	var fwd := Vector3(pre_move.x, 0.0, pre_move.y).normalized() * maxf(pre_move.length() * delta, 0.12)
	var xf := global_transform
	if test_move(xf, Vector3.UP * rise):
		return                                   # no headroom
	xf.origin += Vector3.UP * rise
	if test_move(xf, fwd):
		return                                   # still blocked up there: a real wall
	xf.origin += fwd
	var hit := KinematicCollision3D.new()
	if not test_move(xf, Vector3.DOWN * (rise + 0.05), hit):
		return                                   # nothing to stand on (it was a gap's edge)
	if hit.get_normal().y < 0.75 or not (hit.get_collider() is StaticBody3D):
		return
	var land: Vector3 = xf.origin + hit.get_travel()
	var lift := land.y - global_position.y
	if lift < 0.03:
		return
	global_position = land
	velocity.x = pre_move.x
	velocity.z = pre_move.y
	velocity.y = minf(velocity.y, 0.0)
	_step_ease = minf(_step_ease + lift, 0.5)     # the view rises smoothly, not in a snap
	apply_floor_snap()


## Jumping into the edge of an arch, a doorframe or a low vault: if you only clipped its
## corner, slide sideways past it (up to HEAD_NUDGE) and keep rising.
func _head_nudge(pre_vy: float, pre_move: Vector2) -> void:
	if pre_vy < 1.0 or not is_on_ceiling():
		return
	for i in get_slide_collision_count():
		var c := get_slide_collision(i)
		if c.get_normal().y > -0.3:
			continue
		var off := global_position - c.get_position()
		off.y = 0.0
		if off.length() < 0.12:
			return                               # hit square on: a real ceiling
		var push := off.normalized() * clampf(0.55 - off.length(), 0.05, HEAD_NUDGE)
		if test_move(global_transform, push):
			return
		var moved := global_transform
		moved.origin += push
		if test_move(moved, Vector3.UP * 0.25):
			return                               # still blocked overhead once past
		global_position += push
		velocity.y = pre_vy
		velocity.x = pre_move.x                  # (no sideways shove from the corner itself)
		velocity.z = pre_move.y
		return


## Falling but held up in a crease too steep to stand in (the curve of an arch against a
## wall): the capsule can't slide out on its own, so nudge it off sideways, away from what
## it's resting on, and let it drop.
func _unwedge(pre_vy: float, start_y: float, delta: float) -> void:
	if is_on_floor() or pre_vy > -4.0:
		return
	if start_y - global_position.y > -pre_vy * delta * 0.25:
		return                                   # still falling freely
	var away := Vector3.ZERO
	for i in get_slide_collision_count():
		var n := get_slide_collision(i).get_normal()
		if n.y > 0.0:
			away += Vector3(n.x, 0.0, n.z)
	var dirs: Array[Vector3] = []
	if away.length() > 0.05:
		dirs.append(away.normalized())
	for k in 8:
		dirs.append(Vector3.FORWARD.rotated(Vector3.UP, k * TAU / 8.0))
	for d in dirs:
		var push: Vector3 = d * 0.2
		if test_move(global_transform, push):
			continue
		var moved := global_transform
		moved.origin += push
		if test_move(moved, Vector3.DOWN * 0.1):
			continue                             # still propped up there
		global_position += push
		velocity.x = d.x * 2.0
		velocity.z = d.z * 2.0
		return


## A soft dark spot on the ground where you're going to land, while you're airborne, so
## you can judge a jump (you can't see your own feet).
func _make_land_mark() -> void:
	var tex := GradientTexture2D.new()
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	var g := Gradient.new()
	g.set_color(0, Color(0, 0, 0, 1))
	g.set_color(1, Color(0, 0, 0, 0))
	g.add_point(0.55, Color(0, 0, 0, 0.6))
	tex.gradient = g
	tex.width = 64
	tex.height = 64
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = tex
	m.albedo_color = Color(1, 1, 1, 0.55)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.no_depth_test = false
	var q := QuadMesh.new()
	q.size = Vector2(0.9, 0.9)
	q.orientation = PlaneMesh.FACE_Y
	_land_mark = MeshInstance3D.new()
	_land_mark.mesh = q
	_land_mark.material_override = m
	_land_mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_land_mark.top_level = true
	_land_mark.visible = false
	add_child(_land_mark)


func _update_land_mark() -> void:
	if _land_mark == null:
		return
	if is_on_floor() or not alive:
		_land_mark.visible = false
		return
	# follow your arc forward (current speed, gravity; air control ignored) to where it
	# meets the ground: that's where you're looking mid-jump, unlike the spot below you
	var space := get_world_3d().direct_space_state
	var p := global_position + Vector3.DOWN * (FEET - 0.1)
	var v := velocity
	var hit := {}
	var travelled := 0.0
	for i in 40:
		var nv: Vector3 = v + Vector3.DOWN * float(gravity) * 0.05
		var np: Vector3 = p + (v + nv) * 0.5 * 0.05
		var q := PhysicsRayQueryParameters3D.create(p, np, 1)
		q.exclude = [get_rid()]
		hit = space.intersect_ray(q)
		travelled += p.distance_to(np)
		if not hit.is_empty():
			break
		p = np
		v = nv
	if hit.is_empty() or (hit.normal as Vector3).y < 0.5 or travelled < 0.35:
		_land_mark.visible = false
		return
	var n: Vector3 = hit.normal
	var side := n.cross(Vector3.FORWARD if absf(n.z) < 0.9 else Vector3.RIGHT).normalized()
	_land_mark.global_transform = Transform3D(Basis(side, n, side.cross(n)).orthonormalized(), (hit.position as Vector3) + n * 0.03)
	# fainter and a little wider the further away the landing is
	var k := clampf(travelled / 14.0, 0.0, 1.0)
	_land_mark.scale = Vector3.ONE * lerpf(0.8, 1.3, k)
	(_land_mark.material_override as StandardMaterial3D).albedo_color.a = lerpf(0.55, 0.3, k)
	_land_mark.visible = true


## The ledge you are pushing at, if you can haul yourself onto it (`more`: m your feet will still rise). A wall kick
## doesn't get you any higher up the thing you kicked off: that was the way up everything.
func _ledge(d2: Vector2, more: float = 0.0) -> Dictionary:
	if d2 == Vector2.ZERO:
		return {}
	var l := LedgeClimb.find(self, Vector3(d2.x, 0.0, d2.y), MANTLE_REACH + more)
	if l.is_empty() or _walljumps == 0 or not _same_block(l.lip):
		return l
	var v := _jump_v(Game.stats)
	return l if l.lip.y <= _air_feet + v * v / (2.0 * gravity) + MANTLE_REACH + 0.1 else {}


## How much higher (m) you still go, moving up at `v`.
func _rise_left(v: float) -> float:
	return maxf(v, 0.0) * maxf(v, 0.0) / (2.0 * gravity)


## Is this point on the wall you last kicked off, or on another side of the same thin platform or pillar? Whatever
## you can kick to and fro between stands in front of that wall; the block itself doesn't.
func _same_block(at: Vector3) -> bool:
	if _last_wall_n == Vector3.ZERO:
		return false
	var off := at - (_last_wall_pos - _last_wall_n * 0.5)
	off.y = 0.0
	return off.length() < SAME_WALL_DIST and off.dot(_last_wall_n) < 0.3


func _start_mantle(l: Dictionary) -> void:
	_mantle_from = global_position
	_mantle_to = l.to
	_mantle_len = lerpf(MANTLE_TIME.x, MANTLE_TIME.y, smoothstep(0.5, MANTLE_REACH, l.rise))
	_mantle_t = _mantle_len
	_mantle_want = 0.0
	_mantle_carry = _carry_v
	_sliding = false
	_crouching = false
	_jump_cut_ok = false
	velocity = Vector3.ZERO
	viewmodel.climb(l.lip, l.fwd, _mantle_len, l.rise)
	Sfx.play("mantle")


## Up beside the ledge, then over the lip, gathering speed. Jump on the way counts at the top.
func _mantle_step(delta: float, run_speed: float) -> void:
	_mantle_t -= delta
	_jump_buffer = JUMP_BUFFER if Input.is_action_just_pressed("jump") else maxf(_jump_buffer - delta, 0.0)
	var k := 1.0 - maxf(_mantle_t, 0.0) / _mantle_len
	var over := clampf((k - 0.5) / 0.5, 0.0, 1.0)
	over *= over
	global_position = Vector3(lerpf(_mantle_from.x, _mantle_to.x, over),
		lerpf(_mantle_from.y, _mantle_to.y, smoothstep(0.0, 0.7, k)), lerpf(_mantle_from.z, _mantle_to.z, over))
	velocity = Vector3.ZERO
	if _mantle_t > 0.0:
		_finish_move(delta, false, run_speed)
		return
	_fall_speed = 0.0
	_coyote = COYOTE                             # (your feet are on it: a jump goes from here)
	_walljumps = 0
	_last_wall_n = Vector3.ZERO
	var fwd := Vector2(_mantle_to.x - _mantle_from.x, _mantle_to.z - _mantle_from.z).normalized()
	var push := Input.get_vector("left", "right", "forward", "back")
	var want: Vector3 = head.global_transform.basis * Vector3(push.x, 0.0, push.y)
	var way := Vector2(want.x, want.z).normalized()
	if way.dot(fwd) < 0.3:
		way = fwd                                # (not back off the edge you just climbed)
	if Input.is_action_pressed("slide"):
		var run := run_speed_for(Game.stats)
		var out := way * clampf(_mantle_carry, run * MANTLE_SLIDE, maxf(run * MANTLE_SLIDE, MANTLE_SLIDE_MAX))
		velocity = Vector3(out.x, 0.0, out.y)
		_start_slide(out)
		_fov_kick = 6.0
	else:
		var out := way * run_speed * (MANTLE_EXIT if push != Vector2.ZERO else 0.3)
		# onto a plank: you stop on it rather than run off the far side
		var ahead := global_position + Vector3(way.x, 0.0, way.y) * 0.6
		if get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(ahead,
				ahead + Vector3.DOWN * (FEET + 0.5), 1, [get_rid()])).is_empty():
			out = Vector2.ZERO
		velocity = Vector3(out.x, 0.0, out.y)
	_finish_move(delta, false, run_speed)
	_wall_t = 0.0                                # (the lip you came over is no wall to kick off)


## Fell into an abyss: lose `frac` of max health (a shield or Ward can't stop it) and
## come back where you last stood solidly, with a moment of safety.
func void_out(frac: float) -> void:
	if alive:
		Sfx.play("void_fall")
	if not alive:
		return
	if _safe_pos == Vector3.ZERO:
		_safe_pos = global_position + Vector3.UP * 12.0
	global_position = _safe_pos + Vector3.UP * 0.2
	velocity = Vector3.ZERO
	_fall_speed = 0.0
	_mantle_t = 0.0
	_dash_t = 0.0
	_meteor = false
	viewmodel.meteor_cancel()
	_hook_state = ""                 # let go of any grapple
	if frac <= 0.0:                  # (the hub: no harm done)
		return
	var hook := health_component.block_hook
	health_component.block_hook = Callable()
	health_component.clear_invuln()
	var fall := Attack.new(float(Game.stats.max_health) * frac / maxf(health_component.damage_mult, 0.05), null, 0.0)
	fall.fall = true
	health_component.damage(fall)
	health_component.block_hook = hook
	health_component.grant_invuln(1.0)
	_shake = maxf(_shake, 0.5)
	get_tree().call_group("HUD", "show_message", "Fell into the abyss")
	get_tree().call_group("HUD", "flash_damage")


## Landing: long falls hurt, while FALL_DAMAGE is on (armour doesn't help). Mostly matters in the vault.
## Landing sounds, by how fast you came down: a soft double step, or a heavy thud
## from a fall that hurts.
func _land_sound(impact: float) -> void:
	_step_i = int(floor((t_bob * BOB_FREQ - PI * 1.5) / TAU))     # no footstep right on top of it
	if FALL_DAMAGE and impact >= FALL_SAFE_SPEED:
		Sfx.play("fall_damage")
	elif impact >= LAND_HEAVY_SPEED:
		Sfx.play("land_heavy")
	elif impact > 2.0:
		Sfx.play("land_light", lerpf(-10.0, 0.0, clampf((impact - 2.0) / 6.9, 0.0, 1.0)))


func _land(impact: float) -> void:
	var vented := _vent_safe or _sled_t > 0.0
	_vent_safe = false
	if not FALL_DAMAGE or impact <= FALL_SAFE_SPEED or vented:
		return
	var frac := minf((impact - FALL_SAFE_SPEED) * FALL_DMG, FALL_DMG_CAP)
	if Input.is_action_pressed("slide"):
		frac *= SLIDE_LAND_DMG                  # rolled into a slide: most of the impact goes into it
	var amount: float = float(Game.stats.max_health) * frac
	var fall := Attack.new(amount / maxf(health_component.damage_mult, 0.05), null, 0.0)
	fall.fall = true
	health_component.damage(fall)
	_shake = maxf(_shake, 0.4 + frac)
	FX.dust_ring(get_parent(), global_position + Vector3.DOWN * 0.95, 1.2)


# ---------------- skill tree moves ----------------

func _damage_mult() -> float:
	return (1.0 - float(Game.stats.damage_reduction)) * float(Game.stats.get("dmg_taken", 1.0))

func _jump_v(st: Dictionary) -> float:
	return JUMP_VELOCITY * (HIGH_JUMP_MULT if st.high_jump else 1.0) * float(st.get("jump_mult", 1.0))

func _max_air_jumps(st: Dictionary) -> int:
	return (1 if st.double_jump else 0) + (1 if Game.perk("air_jump") else 0) + (1 if Game.curse("windborne") else 0)

func _max_air_dashes(st: Dictionary) -> int:
	return int(st.air_dashes) + (1 if Game.perk("double_dash") else 0)

func _max_dashes() -> int:
	return 2 if Game.perk("double_dash") else 1

func _set_low(v: bool) -> void:
	if v == _low or _body_col == null:
		return
	_low = v
	var cap := _body_col.shape as CapsuleShape3D
	var h: float = LOW_H if v else STAND_H
	cap.height = h
	_body_col.position.y = -FEET + h * 0.5      # feet stay put

## Bars a second now: gear and skills count in a fight, REST_REGEN out of one (never slower than your own).
func stamina_rate() -> float:
	var own := float(Game.stats.get("stamina_regen", ItemDB.BASE_STAMINA_REGEN)) * skill_fx.stamina_mult()
	return own if in_fight() else maxf(own, REST_REGEN * (0.5 if Game.curse("winded") else 1.0))


func in_fight() -> bool:
	return _calm < REST_AFTER


## A fight: an enemy near that has noticed you, or your own hit landing (on_melee_landed).
func _watch_fight(delta: float) -> void:
	_calm += delta
	_fight_scan -= delta
	if _fight_scan > 0.0:
		return
	_fight_scan = 0.2
	for n in get_tree().get_nodes_in_group("Enemy"):
		var e := n as Enemy
		if e and not e.is_dead and not e.dummy and not e.asleep and not (e.state_machine.current_state is EnemyWander) \
				and e.global_position.distance_to(global_position) < FIGHT_RANGE:
			_calm = 0.0
			return


func _stamina_max() -> float:
	return float(Game.stats.get("stamina_max", ItemDB.BASE_STAMINA))

## Pay for a move; false (and a red flash on the meter) if you can't afford it.
func _spend(cost: float) -> bool:
	if Game.god:
		return true
	if stamina + 0.001 < cost:
		get_tree().call_group("HUD", "flash_stamina")
		return false
	stamina -= cost
	_stam_delay = STAMINA_DELAY
	return true

## Momentum Edge: 0% at a run, up to MOMENTUM_MAX at full dash speed.
func _momentum_mult() -> float:
	if not Game.perk("momentum_edge"):
		return 1.0
	var mv := float(Game.stats.move_speed)
	var run := RUN_SPEED * mv
	var top := DASH_CARRY * DASH_KEEP * mv
	var hs := Vector2(velocity.x, velocity.z).length()
	return 1.0 + MOMENTUM_MAX * clampf((hs - run) / maxf(top - run, 0.1), 0.0, 1.0)

## Meteor Strike: attacking in midair while looking down turns into a plunge.
func _try_meteor() -> bool:
	if not Game.perk("meteor_strike") or _meteor or is_on_floor() or _hook_state != "":
		return false
	if rad_to_deg(camera.rotation.x) > METEOR_PITCH:
		return false
	var q := PhysicsRayQueryParameters3D.create(global_position, global_position + Vector3.DOWN * (FEET + METEOR_MIN_DROP), 1)
	if not get_world_3d().direct_space_state.intersect_ray(q).is_empty():
		return false        # too close to the ground to wind up
	_meteor = true
	_hang_t = 0.0
	Sfx.play("meteor_plunge")
	_meteor_y = global_position.y
	_dash_t = 0.0
	velocity = Vector3(velocity.x * 0.35, -METEOR_SPEED, velocity.z * 0.35)
	_fov_kick = 8.0
	viewmodel.meteor_raise()
	FX.burst(get_parent(), global_position, Color(1.0, 0.6, 0.35), 10, 2.0)
	return true

## The slam: hurts everything around where you land, more the higher you started.
## No fall damage from a slam.
func _meteor_land() -> void:
	_meteor = false
	Sfx.play("meteor_land")
	var drop := maxf(_meteor_y - global_position.y, 0.0)
	var st: Dictionary = Game.stats
	var dmg: float = float(st.damage) * minf(1.0 + 0.3 * drop, 4.0)
	var feet := global_position + Vector3.DOWN * FEET
	for node in get_tree().get_nodes_in_group("Enemy"):
		var enemy := node as Enemy
		if enemy == null or enemy.is_dead:
			continue
		var to: Vector3 = enemy.global_position - feet
		if absf(to.y) > 2.2 or Vector2(to.x, to.z).length() > METEOR_RADIUS + enemy.body_radius:
			continue
		var atk := Attack.new(dmg, self, 9.0)
		enemy.take_hit(atk)
		enemy.stagger(0.5)
	_shake = maxf(_shake, 0.6 + minf(drop * 0.05, 0.4))
	FX.dust_ring(get_parent(), feet + Vector3.UP * 0.05, METEOR_RADIUS)
	FX.burst(get_parent(), feet + Vector3.UP * 0.3, Color(1.0, 0.6, 0.35), 24, 5.0)
	viewmodel.meteor_strike()

## A dash that dodges an attack gives back the stamina it cost (Drayton, Dec 23 2026: "always"), once per dash however many
## attacks it dodges. Called for every dodge by dash: MeleeCombo.try_dodge, and _on_dodge below. Slipstream heals you and adds SLIPSTREAM.
func dash_dodged() -> void:
	if _dodged:
		return
	_dodged = true
	stamina = minf(stamina + _dash_paid, _stamina_max())
	if not Game.perk("slipstream"):
		return
	stamina = minf(stamina + SLIPSTREAM, _stamina_max())
	health_component.heal(5.0)
	DamageNumber.spawn(get_parent(), global_position + fwd_point(1.2), "SLIPSTREAM", Color(0.6, 1.0, 0.7), true)
	FX.burst(get_parent(), global_position + Vector3.UP * 0.5, Color(0.6, 1.0, 0.7), 12, 3.0)

## An attack hit you and did nothing (HealthComponent.dodge_hook): mid-dash, the dash dodged it.
func _on_dodge(attack: Attack) -> void:
	Sfx.play("close_call")
	if _dodge_t <= 0.0 or _dodged or attack.attacker == null:
		return
	skill_fx.on_dodge("dash")
	dash_dodged()

## Last Stand: once per floor, a killing blow leaves you at 1 health and you heal 30% over 3 s.
func _on_lethal() -> bool:
	if not _second_wind or not Game.perk("last_stand") or Game.god:
		return false
	_second_wind = false
	_sw_t = 3.0
	_sw_rate = health_component.MaxHealth * 0.3 / 3.0
	health_component.grant_invuln(1.0)
	get_tree().call_group("HUD", "show_message", "LAST STAND")
	Sfx.play("last_stand")
	FX.burst(get_parent(), global_position + Vector3.UP * 0.6, Color(0.5, 1.0, 0.6), 24, 4.0)
	return true


## Sliding or dashing into a breakable smashes it (checked a little ahead, before the
## collider stops you).
const SMASH_REACH = 0.9
func _smash_ahead(hv: Vector2) -> void:
	if hv.length() < 1.0:
		return
	var dir := hv.normalized()
	# (duck-typed on purpose: naming the Prop class here makes a preload loop
	# Player -> Prop -> pickup scenes -> pickup.gd -> Player)
	for node in get_tree().get_nodes_in_group("Strikeable"):
		if not node.has_method("smash_radius"):
			continue
		var n3 := node as Node3D
		var to := Vector2(n3.global_position.x - global_position.x, n3.global_position.z - global_position.z)
		if absf(n3.global_position.y - (global_position.y - FEET)) > 1.2:
			continue
		if to.length() <= float(node.call("smash_radius")) + SMASH_REACH and to.dot(dir) > -0.1:
			node.call("struck")
			_shake = maxf(_shake, 0.25)
			Sfx.play_at("breakable_smash", (node as Node3D).global_position)


func _start_slide(hv: Vector2) -> void:
	_slide_snd = Sfx.play("slide")
	_sliding = true
	melee.movement("slide")
	_slide_t = 0.0
	_slide_downhill_t = 0.0
	var long: bool = Game.stats.long_slide
	var mag := hv.length()
	if _slide_boost_cd <= 0.0:
		# the boost lifts you a little past running speed, never further; faster entries
		# (dash -> slide) just carry their own momentum
		var run: float = RUN_SPEED * float(Game.stats.move_speed)
		var cap: float = run * (LONG_SLIDE_CAP if long else SLIDE_CAP)
		var boost: float = LONG_SLIDE_BOOST if long else SLIDE_BOOST
		mag = maxf(mag, minf(mag + boost, cap))
		_slide_boost_cd = SLIDE_BOOST_CD
	var boosted := hv.normalized() * mag
	velocity.x = boosted.x
	velocity.z = boosted.y
	FX.dust_ring(get_parent(), global_position + Vector3.UP * 0.05, 1.0)


## Wall you're touching (or nearly touching) while airborne; ZERO if none.
func _wall_normal() -> Vector3:
	if _wall_t > 0.0:
		return _wall_n
	var space := get_world_3d().direct_space_state
	var origin := global_position + Vector3.UP * 0.9
	var best := Vector3.ZERO
	var best_d := 0.75
	for i in 8:
		var a := TAU * i / 8.0
		var q := PhysicsRayQueryParameters3D.create(origin, origin + Vector3(cos(a), 0, sin(a)) * 0.75, 1, [get_rid()])
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			var d := origin.distance_to(hit.position)
			if d < best_d and absf(hit.normal.y) < 0.3:
				best_d = d
				best = hit.normal
	return best


## Tell what you just wall jumped off, if it cares (OpalPillar breaks after a few).
func _kicked_off(n: Vector3) -> void:
	var origin := global_position + Vector3.UP * 0.9
	for y: float in [0.0, -0.9]:
		var q := PhysicsRayQueryParameters3D.create(origin + Vector3.UP * y, origin + Vector3.UP * y - n * 1.4, 1, [get_rid()])
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		if not hit.is_empty() and hit.collider.has_method("kicked"):
			hit.collider.kicked(hit.position)
			return


func _look_flat() -> Vector3:
	var f: Vector3 = -head.global_transform.basis.z
	f.y = 0.0
	return f.normalized()


func _headbob(time) -> Vector3:
	var pos = Vector3.ZERO
	pos.y = sin(time * BOB_FREQ) * BOB_AMP
	pos.x = cos(time * BOB_FREQ / 2) * BOB_AMP
	return pos


# ---------------- combat ----------------

## Hits every enemy inside a cone in front of the camera, within reach, and not
## behind a wall. Called by the viewmodel at the impact frame of the swing.
func _resolve_hits() -> void:
	if not alive:
		return
	var st: Dictionary = Game.stats
	var eye: Vector3 = camera.global_position
	var fwd: Vector3 = -head.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var space := get_world_3d().direct_space_state
	var landed := false
	var hit_enemy := false
	for node in get_tree().get_nodes_in_group("Enemy"):
		var enemy := node as Enemy
		if enemy == null or enemy.is_dead:
			continue
		var center: Vector3 = enemy.global_position + Vector3.UP * enemy.body_height * 0.5
		var to: Vector3 = center - global_position
		to.y = 0.0
		if to.length() > st.reach + enemy.body_radius:
			continue
		if to.length() > 0.3 and rad_to_deg(fwd.angle_to(to.normalized())) > st.arc:
			continue
		var q := PhysicsRayQueryParameters3D.create(eye, center, 1)
		if not space.intersect_ray(q).is_empty():
			continue
		deal_melee_hit(enemy)
		landed = true
		hit_enemy = true
	if hit_enemy:
		on_melee_landed()
	# swat strikeable projectiles (wisp seekers) out of the air
	for node in get_tree().get_nodes_in_group("Strikeable"):
		var n3 := node as Node3D
		if n3 == null:
			continue
		var to: Vector3 = n3.global_position - global_position
		to.y = 0.0
		if to.length() <= st.reach + 0.6 and (to.length() < 0.3 or rad_to_deg(fwd.angle_to(to.normalized())) <= st.arc):
			n3.call("struck")
			landed = true
	if landed:
		_shake = maxf(_shake, 0.35)
		viewmodel.kick(0.8)


## Topaz: a hit on a charged enemy arcs to the nearest other charged enemy within ARC_RANGE
## (and on through any charged ones near that).
func _topaz_arc(from: Enemy, dmg: float) -> void:
	var best: Enemy = null
	var best_d := EnemyStatus.ARC_RANGE
	for n in get_tree().get_nodes_in_group("Enemy"):
		var o := n as Enemy
		if o == null or o == from or o.is_dead or not o.status.charged():
			continue
		var d := o.center().distance_to(from.center())
		if d <= best_d:
			best_d = d
			best = o
	if best != null:
		EnemyStatus.arc(from, best, dmg, self, {from: true})
		Sfx.play_at("chain_spark", from.center(), -8.0)
	else:
		EnemyStatus.recircuit(from, dmg * skill_fx.arc_mult(), self)


## One melee hit on one enemy: crits, gem effects, knockback and blood. Used by the
## single swing (`_resolve_hits`) and by MeleeCombo. `push` is the direction the blade
## was travelling (adds a sideways shove); `contact` is where it met the enemy.
## Everything but the swing itself that a weapon hit on `enemy` is multiplied by.
func melee_base(enemy: Enemy) -> float:
	var k := _momentum_mult() * skill_fx.hit_mult(enemy) * skill_fx.weapon_mult() * Reflections.damage_mult()
	if legend != null:
		k *= legend.crimson_mult()                      # Crimson Edge: while the blood shield is up
	if Game.player_class == "arcanist" and not Game.perk("spellblade"):
		k *= ARCANIST_WEAPON_MULT
	return k


func crit_chance(enemy: Enemy) -> float:
	if Game.curse("dull"):
		return 0.0
	return float(Game.stats.crit) + (0.1 if enemy.exposed_here() and Game.perk("cruel_angle") else 0.0)


## What a crit is worth on `enemy` on top of crit damage. count: it lands (off when only asking, melee_worth).
func crit_extra(enemy: Enemy, weak_spot: bool, count: bool = true) -> float:
	var k := skill_fx.crit_mult(enemy, count)
	if Game.has_prop("prism"):
		k *= 1.0 + 0.15 * enemy.status.count()          # Prism: +15% a status on the target
	if weak_spot:
		k *= 1.0 + float(Game.stats.combo.get("c_weak", 0.0)) / 100.0    # gem trigger: crits on exposed enemies hit harder
	return k


## What deal_melee_hit would deal with these, without dealing it.
func melee_worth(enemy: Enemy, mult: float, crit: bool) -> float:
	var dmg: float = float(Game.stats.damage) * melee_base(enemy) * mult
	var parried := enemy.has_meta("parried")
	if crit or parried:
		dmg *= float(Game.stats.crit_mult) * (1.5 if parried else 1.0) * crit_extra(enemy, enemy.exposed_here(), false)
	return dmg


const KILL_MARK := 2.2             # a glowing kill's slash mark is at least as big and gold as this multiplier's

## What your gems do to an enemy a hit for `dmg` landed on. own: your weapon's hit, so skills answer it too (a cut's don't).
func gear_statuses(enemy: Enemy, dmg: float, was_charged: bool, own: bool = false) -> void:
	var st: Dictionary = Game.stats
	if st.burn > 0.0:
		enemy.apply_burn(dmg * st.burn, 3.0)
	if own:
		skill_fx.on_hit(enemy, dmg)
	if st.slow > 0.0:
		enemy.apply_chill(st.slow, 2.0)
	if st.poison > 0.0:
		enemy.apply_poison(1, float(st.poison))
	if st.charge > 0.0 and not enemy.is_dead:
		# Topaz: a hit on an already charged enemy arcs on to the next charged one
		if was_charged:
			_topaz_arc(enemy, dmg * st.charge)
		enemy.apply_charge()
	if float(st.get("siphon", 0.0)) > 0.0:
		enemy.apply_siphon(float(st.siphon))          # Emerald


func deal_melee_hit(enemy: Enemy, mult: float = 1.0, knock_mult: float = 1.0, push: Vector3 = Vector3.ZERO,
		contact: Vector3 = Vector3.INF, blood: float = 1.0, hit_sound: String = "hit_flesh",
		sound_db: float = 0.0, force_crit: bool = false, weak_spot: bool = false, luck: float = -1.0) -> Dictionary:
	var st: Dictionary = Game.stats
	var crit: bool = force_crit or (randf() if luck < 0.0 else luck) < crit_chance(enemy)
	var dmg: float = st.damage * (st.crit_mult if crit else 1.0)
	if enemy.has_meta("parried"):
		# opened up by a Duelist-emblem parry: a guaranteed, heavier crit
		enemy.remove_meta("parried")
		crit = true
		dmg = st.damage * st.crit_mult * 1.5
	dmg *= melee_base(enemy) * mult
	if crit:
		dmg *= crit_extra(enemy, weak_spot)
	var atk := Attack.new(dmg, self, float(st.knockback) * knock_mult)
	atk.crit = crit
	atk.push_dir = push
	atk.beat = melee_beat
	atk.beat_bonus = melee_bonus
	atk.slashed = true                                  # the hit mark replaces the enemy's white flash
	var was_charged: bool = enemy.status.charged()
	var hp_was: float = enemy.health_component.health
	var due: bool = enemy.looks != null and enemy.looks.glowing()
	var wounded: bool = enemy.take_hit(atk)
	due = due and enemy.is_dead                         # the kill its glow promised
	if due:
		enemy.looks.burst = true
		KillBurst.spawn(enemy, self)
		melee_slash = melee_slash.merged({"timed": true, "finisher": true, "grade": 2,
				"mult": maxf(float(melee_slash.get("mult", 1.0)), KILL_MARK)}, true)
	skill_fx.overkill(enemy, atk.damage - hp_was)
	if not is_on_floor() and not enemy.is_dead:
		enemy.air_struck()                              # an air strike knocks a flyer down (the Crystal Wisp)
	Game.rumble(0.25 if crit else 0.15, 0.35 * minf(mult, 2.0), 0.08)     # controller: a short thud per hit
	gear_statuses(enemy, dmg, was_charged, true)
	if wounded:
		var center: Vector3 = enemy.global_position + Vector3.UP * enemy.body_height * 0.55
		var away: Vector3 = center - camera.global_position
		away.y = 0.0
		away = away.normalized()
		if contact == Vector3.INF:
			contact = center - away * enemy.body_radius * 0.7
		# a slash mark where the blade met it (replaced the white flash, Drayton Dec 15 2026),
		# and blood spraying from the cut (Drayton: keep the blood), without its own contact flash
		var cut: Vector3 = melee_slash.get("dir", push if push.length() > 0.01 else away)
		var mark := HitSlash.spawn(self, enemy, contact, cut, melee_slash)
		# the body recoils from the blow (3D models): along the swing and away from you (along the swing reads
		# best: straight away from the camera is foreshortened to almost nothing); a Glance
		# barely moves it, a Flawless rocks it (Drayton, Dec 20 2026: the 3D enemy review)
		var grade := int(melee_slash.get("grade", 1))
		var flat_cut := Vector3(cut.x, 0.0, cut.z)
		var react := (0.45 if grade == 0 else (1.6 if grade == 2 else 1.0)) * (1.2 if crit else 1.0) \
				* (1.3 if melee_slash.get("finisher", false) else 1.0) * clampf(knock_mult, 0.6, 1.6)
		enemy.react_hit(away * 0.7 + flat_cut.normalized() if flat_cut.length() > 0.01 else away, react,
				grade == 2 or melee_slash.get("finisher", false), contact, away * 0.6 + cut.normalized())
		var spray := (away * 0.8 + push * 0.9 + Vector3.UP * 0.35).normalized()
		BloodSpray.spawn(self, mark._pos if mark else contact, spray, blood * (1.4 if crit else 1.0),
				enemy.blood_color, enemy.global_position.y, false)
		if int(melee_slash.get("grade", 1)) == 0:
			# a Glance bounces off (Drayton, Dec 17 2026): a few sparks kick back against the swing
			# and the weapon recoils the other way; no extra sound
			BloodSpray.sparks(self, mark._pos if mark else contact, -away, cut.normalized(), 0.6)
			var cb: Basis = camera.global_transform.basis
			viewmodel.glance_bounce(Vector2(cut.dot(cb.x), -cut.dot(cb.y)))
		if hit_sound != "":
			# the material of what you hit (crystal, stone, flesh); heavy hits a touch lower
			var heavy := hit_sound == "hit_heavy"
			# a Glance thunks instead (Drayton, Dec 17 2026); MeleeCombo already takes 5 dB off a
			# Glance's sound_db, so give that back here
			var glanced := int(melee_slash.get("grade", 1)) == 0
			Sfx.play_at("glance_thunk" if glanced else Sfx.hit_sound(enemy), contact,
					sound_db + (5.0 if glanced else (2.0 if heavy else 0.0)), 1.0 if glanced else (0.88 if heavy else 1.0))
			if crit:
				Sfx.play_at("crit_hit", contact, sound_db)
	elif atk.stone > 0.0:
		# a shell plate took it (PlateShell): a shatter mark on the stone, coloured by the string like any hit
		# (Drayton, Dec 21 2026: hits on the Geodeback's shell didn't feel heavy or impactful enough)
		var c2: Vector3 = contact
		if c2 == Vector3.INF:
			c2 = enemy.global_position + Vector3.UP * enemy.body_height * 0.55
		var cut2: Vector3 = melee_slash.get("dir", push)
		var look := melee_slash.duplicate()
		look["style"] = "blunt"
		HitSlash.spawn(self, enemy, c2, cut2, look)
	elif hit_sound != "" and not enemy.is_dead:
		# a shield soaked it: steel on a hard surface
		Sfx.play_at("glance", enemy.global_position + Vector3.UP * enemy.body_height * 0.5, sound_db - 2.0, 1.15)
	return {"crit": crit, "damage": dmg, "wounded": wounded, "due": due}


## What you're doing when you attack, for weapon openers: "dash", "slide", "down",
## "air", or "" on foot.
func attack_context() -> String:
	if grapple_strike_ready():
		return "grapple"
	if _dash_t > 0.0 or _dash_ago < DASH_TIME + DASH_ATTACK_WINDOW:
		return "dash"
	if _sliding:
		return "slide"
	if not is_on_floor() and _mantle_t <= 0.0 and _hook_state == "":
		return "down" if rad_to_deg(camera.rotation.x) < DOWN_ATTACK_PITCH else "air"
	return ""


## Downward air attack connected: bounce off the enemy and get an air dash back.
func combo_pogo() -> void:
	velocity.y = maxf(velocity.y, _jump_v(Game.stats) * 1.15 * (sqrt(1.3) if Game.perk("high_pogo") else 1.0))
	_air_dashes = maxi(_air_dashes, 1)
	_jump_cut_ok = false
	Sfx.play("air_jump", 0.0, 1.1)


## Air combos: each airborne swing holds you up a moment (a few per jump).
## A combo special surges you `dist` metres along `dir` over `time` seconds (the wind-up), so
## you arrive as the blade lands: the way back in after a dash, slide or jump out.
func combo_surge(dir: Vector3, dist: float, time: float) -> void:
	_surge_v = dir * dist / maxf(time, 0.05)
	_surge_t = time
	_fov_kick = maxf(_fov_kick, 8.0)


func combo_hang() -> void:
	if _air_hangs <= 0 or _meteor:
		return
	_air_hangs -= 1
	velocity.y = maxf(velocity.y, 1.6)


## Hang Time: an air strike holds you where you are.
func combo_hold() -> void:
	if not _meteor:
		_hang_t = 0.3


## Any melee swing connected with an enemy.
func on_melee_landed() -> void:
	_calm = 0.0
	# Air Jump comes back when you hit something in the air
	if not is_on_floor() and Game.perk("air_jump"):
		_air_jumps = maxi(_air_jumps, _max_air_jumps(Game.stats))


## Flask: Q raises it (your weapon and off-hand go down), click drinks a dose (it takes
## a moment and you move slowly), Q again lowers it. It lowers itself after a drink.
func _update_flask(delta: float) -> void:
	var st: Dictionary = Game.stats
	if Input.is_action_just_pressed("drink"):
		if _flask_up:
			_flask_up = false
			_drink_t = 0.0                   # put away mid-swig: nothing drunk, nothing lost
		elif int(st.flask_charges) <= 0:
			get_tree().call_group("HUD", "show_message", "NO FLASK")
		elif not viewmodel.swinging:
			_flask_up = true
			blocking = false
			Sfx.play("flask_raise")
	if _flask_up and _drink_t <= 0.0 and Input.is_action_just_pressed("attack"):
		if Game.potions <= 0:
			get_tree().call_group("HUD", "show_message", "FLASK EMPTY")
		elif health_component.health >= health_component.MaxHealth and _regen_t <= 0.0:
			get_tree().call_group("HUD", "show_message", "ALREADY HEALTHY")
		else:
			_drink_t = float(st.flask_drink)
	if _drink_t > 0.0:
		_drink_t -= delta
		if _drink_t <= 0.0:
			_drink_t = 0.0
			_finish_drink()
	# heal over time (draughts)
	if _regen_t > 0.0:
		var step := minf(delta, _regen_t)
		_regen_t -= step
		health_component.heal(_regen_rate * step)
	viewmodel.set_flask(_flask_up, 1.0 - (_drink_t / maxf(float(st.flask_drink), 0.01)) if _drink_t > 0.0 else 0.0)
	var dose := next_dose() if _flask_up else Vector2.ZERO
	get_tree().call_group("HUD", "set_dose", dose.x, dose.y)


## What a slow draught already drunk still has to give (x), and what one more dose gives on top (y), as real health:
## with your healing bonuses, and nothing past full.
func next_dose() -> Vector2:
	var hc := health_component
	var room := hc.MaxHealth - hc.health
	var coming := minf(_regen_rate * maxf(_regen_t, 0.0) * hc.heal_mult, room)
	var dose := hc.MaxHealth * float(Game.stats.flask_heal) * hc.heal_mult if Game.potions > 0 else 0.0
	return Vector2(coming, minf(dose, room - coming))


func _finish_drink() -> void:
	if Game.use_potion():
		drink_draught()
	if Game.potions <= 0:
		_flask_up = false            # stays up while there's another dose in it


## A draught's heal, the way your flask gives it (at once or over time). Also a chest's draught drunk on the
## spot, when the flask is full.
func drink_draught() -> void:
	Sfx.play("flask_drink")
	Sfx.play_later("heal", 0.25)
	var st: Dictionary = Game.stats
	var amount: float = health_component.MaxHealth * float(st.flask_heal)
	var over: float = st.flask_over
	if over > 0.0:
		# a second dose mid-heal carries over what's left of the first instead of wasting it
		var left := _regen_rate * _regen_t
		_regen_rate = (amount + left) / over
		_regen_t = over
	else:
		health_component.heal(amount)
	DamageNumber.spawn(get_parent(), global_position + fwd_point(1.5), amount * health_component.heal_mult, DamageNumber.HEAL_COLOR)


func fwd_point(dist: float) -> Vector3:
	var f: Vector3 = -head.global_transform.basis.z
	f.y = 0.0
	return f.normalized() * dist + Vector3.UP * 0.6


func _on_stats_changed() -> void:
	health_component.set_max(Game.stats.max_health, Game.health)
	melee.head_changed()                 # a new weapon head ends the live string
	health_component.damage_mult = _damage_mult()
	health_component.heal_mult = 1.0 + float(Game.stats.get("heal_pct", 0.0))
	guard = minf(guard, float(Game.stats.guard_max))
	if not Game.stats.shield:
		blocking = false


# ---------------- shield ----------------

## Raise / lower the shield, refill guard, tell the HUD.
func _update_shield(delta: float) -> void:
	var st: Dictionary = Game.stats
	_bash_cd = maxf(_bash_cd - delta, 0.0)
	_guard_broken = maxf(_guard_broken - delta, 0.0)
	# Guardian: a fresh press cancels a combo swing in its wind-up or recovery (MeleeCombo.guard_cancel)
	if st.shield and viewmodel.swinging and Input.is_action_just_pressed("block") and not _flask_up \
			and _guard_broken <= 0.0 and _mantle_t <= 0.0:
		melee.guard_cancel(float(st.parry_window))
	var want: bool = st.shield and Input.is_action_pressed("block") and not _flask_up and _guard_broken <= 0.0 \
			and not viewmodel.swinging and _mantle_t <= 0.0
	if want and not blocking:
		_block_t = 0.0
	blocking = want
	_block_t += delta
	_bastion(delta)
	viewmodel.set_block(_guard_up())
	if _guard_delay > 0.0:
		_guard_delay -= delta
	elif guard < float(st.guard_max):
		guard = minf(guard + float(st.guard_regen) * delta, float(st.guard_max))
	get_tree().call_group("HUD", "set_guard", guard, float(st.guard_max), _guard_broken > 0.0, bool(st.shield))


## Bastion: held up for 1 s, the shield's next block is perfect. It glints when it's ready.
func _bastion(delta: float) -> void:
	if not blocking or not Game.perk("bastion"):
		_bastion_t = 0.0
		return
	var was := _bastion_t
	_bastion_t += delta
	if was < 1.0 and _bastion_t >= 1.0:
		viewmodel.shield_hit(true)
		Sfx.play("perfect_block", -14.0, 1.3)


## Is the shield up: held, or with Aegis Strike through a finisher's follow-through.
func _guard_up() -> bool:
	return blocking or (Game.stats.shield and _guard_broken <= 0.0 and melee.finisher_recovering() and Game.perk("aegis_strike"))


## Would a block right now be a perfect one?
func _block_perfect() -> bool:
	return blocking and (_block_t <= float(Game.stats.parry_window) or _bastion_t >= 1.0)


## Is a point within the shield's arc (horizontal, from where you're looking)?
func _in_block_arc(pos: Vector3) -> bool:
	var to := pos - global_position
	to.y = 0.0
	if to.length() < 0.05:
		return true
	return rad_to_deg(_look_flat().angle_to(to.normalized())) <= float(Game.stats.block_arc) * 0.5


## The Ward ran out or took its last hit: shatter.
func _ward_break() -> void:
	Sfx.play("ward_shatter")
	ward_hp = 0.0
	ward_t = 0.0
	FX.burst(get_parent(), global_position + Vector3.UP, Color(1.0, 0.8, 0.45), 24, 5.0, 0.16, -8.0, 0.6)
	get_tree().call_group("HUD", "ward_flash", "break")


## HealthComponent.block_hook: a Ward soaks first, then a raised shield.
func _block_check(attack: Attack):
	attack.damage *= skill_fx.taken_mult(attack)
	if ward_hp > 0.0:
		var soak := minf(ward_hp, attack.damage)
		ward_hp -= soak
		attack.damage -= soak
		if ward_hp <= 0.05:
			_ward_break()
		else:
			get_tree().call_group("HUD", "ward_flash", "hit")
		FX.burst(get_parent(), global_position + fwd_point(0.8), Color(1.0, 0.9, 0.5), 8, 2.0)
		if soak > 0.0 and attack.attacker != null and Game.perk("ward_strike"):
			melee.ward_counter()
		if attack.damage <= 0.05:
			return null
	if legend != null and legend.blood > 0.0:          # a blood shield soaks next (Blood Ward / Vein Runner)
		attack.damage = legend.soak(attack.damage)
		if attack.damage <= 0.05:
			return null
	if not _guard_up() or attack.attacker == null or not is_instance_valid(attack.attacker):
		return attack
	if not _in_block_arc(attack.attacker.global_position):
		return attack
	var st: Dictionary = Game.stats
	var raw: float = attack.damage
	var perfect := _block_perfect()
	var source: Node3D = attack.attacker
	var shot: bool = "shooter" in source            # a projectile
	var enemy := (source.get("shooter") if shot else source) as Enemy
	_on_blocked(enemy, raw, perfect, shot)
	if perfect:
		return null
	_guard_delay = GUARD_DELAY
	guard -= raw * float(st.guard_cost)
	attack.damage = raw * float(st.block_pass)
	attack.knockback *= 0.3
	attack.blocked = guard > 0.0
	if guard <= 0.0:
		# guard break: the overflow comes through, and the shield drops for a moment
		attack.damage += -guard / maxf(float(st.guard_cost), 0.01)
		guard = 0.0
		_guard_broken = GUARD_BREAK
		blocking = false
		Sfx.play("guard_break")
		viewmodel.set_block(false)
		DamageNumber.spawn(get_parent(), global_position + fwd_point(1.2), "GUARD BREAK", Color(1.0, 0.45, 0.3), true)
		_shake = 0.8
	if attack.damage <= 0.05:
		return null
	return attack


## Everything a successful block does besides soaking damage.
func _on_blocked(enemy: Enemy, raw: float, perfect: bool, shot: bool) -> void:
	var st: Dictionary = Game.stats
	viewmodel.shield_hit(perfect)
	_shake = maxf(_shake, 0.25)
	Sfx.play("perfect_block" if perfect else "block")
	_bastion_t = 0.0
	if not blocking and Game.perk("aegis_strike") and not Game.kill_blows:
		skill_fx.aegis = true
	if perfect:
		skill_fx.blood_pact()
		if Game.perk("second_wind"):
			skill_fx.give_stamina(1.0)
		melee.perfect_block()                  # the enemy's beat, blocked: primes a counter
	var pos := global_position + fwd_point(1.1)
	if perfect:
		DamageNumber.spawn(get_parent(), pos, "PERFECT", Color(0.6, 0.95, 1.0), true)
		FX.burst(get_parent(), pos, Color(0.7, 0.95, 1.0), 16, 3.5)
	else:
		DamageNumber.spawn(get_parent(), pos, "BLOCK", Color(0.75, 0.8, 0.9))
		FX.burst(get_parent(), pos, Color(0.85, 0.8, 0.7), 8, 2.0)
	if enemy == null or enemy.is_dead:
		return
	if perfect:
		if Game.perk("retribution"):
			skill_fx.retribution(enemy, raw)
			if enemy.is_dead:
				return
		if Game.perk("glacier_heart"):
			enemy.status.freeze_chilled()
		if st.emblem == "parry":
			enemy.stagger(1.6)
			enemy.set_meta("parried", true)
		elif not shot:
			enemy.stagger(0.45)
	if not shot and float(st.thorns) > 0.0:
		enemy.take_hit(Attack.new(float(st.thorns), self, 0.0))
	for g: String in st.sgems:
		match g:
			"ruby": enemy.apply_burn(raw * 0.5, 3.0)
			"sapphire": enemy.apply_chill(0.4, 2.5)
			"topaz": enemy.apply_charge()
			"malachite": enemy.apply_poison(3, ItemDB.STATUS_BASE.poison * float(st.ogem_power))
			"emerald": enemy.apply_siphon(ItemDB.STATUS_BASE.siphon * float(st.ogem_power))
			"amethyst":
				if perfect:
					enemy.expose(ItemDB.OFFHAND_EXPOSE)


## Projectiles ask this before hitting you: a Mirror emblem sends them back harder, Rampart at half damage.
func try_reflect(proj: Node3D) -> bool:
	var mirror: bool = Game.stats.emblem == "reflect"
	if not _guard_up() or not (mirror or Game.perk("rampart")) or not _in_block_arc(proj.global_position):
		return false
	var perfect := _block_perfect()
	if not perfect:
		guard -= float(proj.get("damage")) * (0.5 if mirror else 1.0) * float(Game.stats.guard_cost)
		_guard_delay = GUARD_DELAY
		if guard <= 0.0:
			return false      # guard gone: it gets through (and _block_check breaks the guard)
	_on_blocked(proj.get("shooter") as Enemy, float(proj.get("damage")), perfect, true)
	proj.call("reflect", self, (2.5 if perfect else 1.5) if mirror else 0.5)
	Sfx.play("reflect")
	return true


## Kills refill guard with an Opal in the shield; Siphon (Arcanist) restores spell charges.
func on_kill() -> void:
	var siphon := int(Game.boons.get("kill_charge", 0.0)) + (1 if Game.perk("overflow") else 0)
	if siphon > 0 and Game.stats.staff:
		spell_charges = mini(spell_charges + siphon, int(Game.stats.spell_charges))


# ---------------- staff ----------------

## Recharge, casting (right mouse), Ward timer, HUD. A cast is Arcane Bolt unless a movement picked its scroll
## (Drayton, Dec 29 2026: scrolls only through movement, no switching).
func _update_staff(delta: float) -> void:
	var st: Dictionary = Game.stats
	if ward_t > 0.0:
		ward_t -= delta
		if ward_t <= 0.0 and ward_hp > 0.0:
			_ward_break()
	get_tree().call_group("HUD", "set_ward", ward_hp / maxf(ward_max, 0.01) if ward_t > 0.0 else 0.0)
	if not st.staff:
		return
	var mx := int(st.spell_charges)
	spell_charges = mini(spell_charges, mx)
	if spell_charges < mx:
		_spell_reload += delta
		if _spell_reload >= float(st.spell_cd):
			_spell_reload = 0.0
			spell_charges += 1
	else:
		_spell_reload = 0.0
	var cast := _staff_spell(melee.staff_spell_route())
	var kind: String = cast.kind
	var info := ItemDB.spell_info(kind)
	if Input.is_action_just_pressed("block") and (spell_charges > 0 or skill_fx.free_spell) and not _flask_up:
		# Drayton, Dec 13 2026: no preview while moving (it popped up constantly while
		# bunnyhopping); the name flashes beside the reticle when a movement-primed cast fires.
		var from_move := not melee.primed_spell_slot().is_empty()
		var twin: bool = from_move and not kind in ["blink", "ward"] and Game.perk("twin_cast")
		var power := float(cast.mult) * (skill_fx.FINALE if skill_fx.finale else 1.0)
		if Spells.cast(self, kind, power):
			if from_move and Game.perk("resonant_staff"):
				melee.spell_link()
			if twin:
				get_tree().create_timer(0.14, false).timeout.connect(func():
					if is_instance_valid(self) and alive:
						Spells.cast(self, kind, power, true))
			if from_move:
				get_tree().call_group("HUD", "flash_primed_spell", String(info.spell), info.color)
			if skill_fx.free_spell:
				skill_fx.free_spell = false
			else:
				spell_charges -= 1
			skill_fx.on_cast(ItemDB.spell_info(kind).color)
			Sfx.play({"arcane": "arcane_bolt", "firebolt": "firebolt", "frost": "frost_shards",
				"spark": "chain_spark", "stone": "stone_fist", "blink": "blink", "ward": "ward_cast"}.get(kind, "arcane_bolt"))
			viewmodel.cast(ItemDB.spell_info(kind).color, "arcane" if kind in ["firebolt", "frost"] else kind)
		else:
			DamageNumber.spawn(get_parent(), global_position + fwd_point(2.0) + Vector3.UP * 0.8, "NO TARGET", Color(0.7, 0.7, 0.8))
	var shown := float(spell_charges) + (_spell_reload / maxf(float(st.spell_cd), 0.01) if spell_charges < mx else 0.0)
	get_tree().call_group("HUD", "set_guard", shown, float(mx), spell_charges == 0, true)
	viewmodel.set_spell_color(ItemDB.spell_info(_staff_spell(melee.staff_spell_route()).kind).color)


## The scroll in the socket of the movement `slot`; with no movement ("") the staff's own Arcane Bolt.
func _staff_spell(slot: String) -> Dictionary:
	return Game.stats.movement_spells.get(slot, {"kind": "arcane", "mult": 1.0})


# ---------------- grapple ----------------

## Fire on right mouse, recharge, keep the chain drawn, feed the HUD charge bar.
func _update_grapple(delta: float) -> void:
	_grapple_strike_t = maxf(0.0, _grapple_strike_t - delta)
	var st: Dictionary = Game.stats
	if not st.grapple:
		_hook_state = ""
		_grapple_vis.visible = false
		return
	var mx := int(st.hook_charges)
	hook_charges = mini(hook_charges, mx)
	if hook_charges < mx:
		_hook_reload += delta
		if _hook_reload >= float(st.hook_cd):
			_hook_reload = 0.0
			hook_charges += 1
	else:
		_hook_reload = 0.0
	if Input.is_action_just_pressed("block") and hook_charges > 0 and _hook_state == "" and _mantle_t <= 0.0 and not _flask_up:
		_fire_hook()
	_hook_press += delta
	_hook_held = _hook_held and Input.is_action_pressed("block")
	# hook flight
	if _hook_state == "taut":
		_hook_choose()
	if _hook_state == "fly":
		_hook_t -= delta
		if _hook_t <= 0.0:
			_hook_land()
	elif _hook_state == "hold":
		_hook_t -= delta
		if _hook_t <= 0.0 or _hook_enemy == null or not is_instance_valid(_hook_enemy) or _hook_enemy.is_dead:
			_hook_state = ""
	swing_aim = _aims_swing()
	get_tree().call_group("HUD", "set_swing_aim", swing_aim, _aims_catch())
	# chain + hook in the world; the rope leaves the 3D launcher's eye (same spot on screen, ROPE_DEPTH into the world)
	var hand: Vector3 = camera.global_transform * Vector3(-0.32, -0.28, -0.45)
	var eye = viewmodel.rope_eye_frac()
	if eye != null:
		hand = camera.project_position(eye * camera.get_viewport().get_visible_rect().size, ROPE_DEPTH)
	_grapple_vis.source = viewmodel
	_grapple_vis.bends = _bends if _hook_state == "swing" else []
	if _hook_state != "":
		var end := _hook_target()
		var k := 1.0
		if _hook_state == "fly":
			k = 1.0 - clampf(_hook_t / maxf(_hook_dist / HOOK_FLY_SPEED, 0.001), 0.0, 1.0)
			end = hand.lerp(end, k)
		_grapple_vis.visible = true
		_grapple_vis.draw(hand, end, String(st.hook), "zip" if _hook_state == "taut" else _hook_state, k)
	else:
		_grapple_vis.retract(hand)        # the hook reels back into the launcher, then hides
	viewmodel.set_hook_out(_hook_state != "" or _grapple_vis.visible)
	var shown := float(hook_charges) + (_hook_reload / maxf(float(st.hook_cd), 0.01) if hook_charges < mx else 0.0)
	get_tree().call_group("HUD", "set_guard", shown, float(mx), hook_charges == 0, true)


func _hook_target() -> Vector3:
	if _hook_enemy != null and is_instance_valid(_hook_enemy) and not _hook_enemy.is_dead:
		return _hook_enemy.hook_point()
	if _hook_ring and _hook_node != null and is_instance_valid(_hook_node):
		return _hook_node.global_position       # moving vault rings
	return _hook_point


func _fire_hook() -> void:
	_grapple_strike_t = 0.0
	_hook_press = 0.0
	_hook_held = true
	Sfx.play("grapple_fire")
	var st: Dictionary = Game.stats
	var from: Vector3 = camera.global_position
	var dir: Vector3 = -camera.global_transform.basis.z
	var rng_m: float = st.hook_range
	var space := get_world_3d().direct_space_state
	_hook_enemy = null
	_hook_miss = false
	_hook_ring = false
	_hook_node = null
	_hook_n = Vector3.ZERO
	_ring_r = 0.0
	_swing_free = false
	# vault hook rings get generous aim assist (inside RING_RANGE)
	var best_ring := 1e9
	for node in get_tree().get_nodes_in_group("HookRing"):
		var rn := node as Node3D
		var to_r: Vector3 = rn.global_position - from
		var dr: float = to_r.length()
		if dr > RING_RANGE or rad_to_deg(dir.angle_to(to_r)) > 9.0 or dr >= best_ring:
			continue
		var qr := PhysicsRayQueryParameters3D.create(from, rn.global_position, 1)
		qr.exclude = [get_rid()]
		var blk := space.intersect_ray(qr)
		if not blk.is_empty() and not (blk.collider as Node).is_in_group("NoHook"):
			continue
		if not blk.is_empty() and from.distance_to(blk.position) < dr - 0.8:
			continue
		best_ring = dr
		_hook_point = rn.global_position
		_hook_node = rn
		_hook_ring = true
	if _hook_ring:
		hook_charges -= 1
		_hook_dist = from.distance_to(_hook_point)
		_hook_t = _hook_dist / HOOK_FLY_SPEED
		_hook_state = "fly"
		viewmodel.kick(0.4)
		return
	# a little aim assist for enemies: nearest one inside a narrow cone with line of sight
	var best := 1e9
	for node in get_tree().get_nodes_in_group("Enemy"):
		var e := node as Enemy
		if e == null or e.is_dead:
			continue
		var to: Vector3 = e.hook_point() - from
		var d: float = to.length()
		if d > rng_m or rad_to_deg(dir.angle_to(to)) > HOOK_ASSIST_DEG:
			continue
		var q := PhysicsRayQueryParameters3D.create(from, e.hook_point(), 1)
		q.exclude = [get_rid()]
		if not space.intersect_ray(q).is_empty():
			continue
		if d < best:
			best = d
			_hook_enemy = e
	if _hook_enemy:
		_hook_point = _hook_enemy.hook_point()
	else:
		var q := PhysicsRayQueryParameters3D.create(from, from + dir * rng_m, 1 | 4 | 32)
		q.exclude = [get_rid()]
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			_hook_point = from + dir * rng_m
			_hook_miss = true
		else:
			_hook_point = hit.position
			_hook_n = hit.normal
			var col: Object = hit.collider
			if col is Node and (col as Node).is_in_group("HookRing"):
				_hook_node = col as Node3D
				_hook_ring = from.distance_to(_hook_point) <= RING_RANGE
				_hook_miss = not _hook_ring
				if _hook_miss:
					DamageNumber.spawn(get_parent(), _hook_point, "TOO FAR", Color(0.7, 0.8, 0.9))
			elif col is Node and (col as Node).is_in_group("NoHook"):
				# vault stone: the hook glances off
				_hook_miss = true
				FX.burst(get_parent(), _hook_point, Color(0.85, 0.9, 1.0), 8, 2.5)
			elif col is Node and (col as Node).is_in_group("RopeRing"):
				_ring_c = (col as Node3D).global_position
				_ring_r = float(col.get_meta("r"))
			elif col is Enemy:
				_hook_enemy = col as Enemy
			elif col is Node and (col as Node).get_parent() is Enemy:
				_hook_enemy = (col as Node).get_parent() as Enemy
	hook_charges -= 1
	_hook_dist = from.distance_to(_hook_point)
	_hook_t = _hook_dist / HOOK_FLY_SPEED
	_hook_state = "fly"
	viewmodel.kick(0.4)


## The hook arrives: what happens depends on what it caught and which hook it is.
func _hook_land() -> void:
	Sfx.play("grapple_hit")
	var st: Dictionary = Game.stats
	_hook_state = ""
	if _hook_miss:
		return
	if st.hook == "grapnel":
		_air_dashes = _max_air_dashes(st)
		_walljumps = 0
	if _hook_ring:
		_hook_enemy = null
		# a ring on a vault ledge you can pull: the ledge comes to you instead
		if _hook_node != null and is_instance_valid(_hook_node) and _hook_node.has_meta("pull"):
			(_hook_node.get_meta("pull") as Node).call("hook_pull", self)
			_hook_ring = false
			return
		_start_zip(false)
		return
	var e := _hook_enemy
	if e != null and is_instance_valid(e) and not e.is_dead:
		_on_hook_enemy(e)
		if st.hook == "snare":
			e.apply_slow(0.8, 2.0)
			e.mark_vulnerable(1.2, 2.0)
		_hook_state = "taut"
		_prime_grapple_move()
		_hook_choose()
		return
	_hook_enemy = null
	if Game.perk("free_zip"):
		_hook_reload += float(st.hook_cd) * 0.5
	if _can_swing():
		_hook_state = "taut"
	else:
		_start_zip(false)


## The hook is in an enemy. Let go and you fly to it; keep holding and it's dragged to you (Drayton, Dec 31 2026: your choice, where
## its size used to decide). Heavy ones only lurch a few steps your way; what can't move at all pulls you in instead.
func _hook_choose() -> void:
	var e := _hook_enemy
	if e == null and _hook_n != Vector3.ZERO:          # in stone
		if not _hook_held:
			_start_zip(false)
		elif _hook_press >= HOOK_HOLD:
			_start_swing()
	elif e == null or not is_instance_valid(e) or e.is_dead:
		_hook_state = ""
	elif not _hook_held:
		_start_zip(true)
	elif _hook_press >= HOOK_HOLD:
		if e.hook_open():
			_snatch(e)
		elif e.rooted():
			if (e.center() - global_position).slide(Vector3.UP).length() >= WHIRL_NEAR:
				_start_swing()                           # it won't come to you: round it you go
			else:
				_start_zip(true)
		else:
			_pull(e)


func _pull(e: Enemy) -> void:
	var time := YANK_TIME
	if e.heavy():
		time = Enemy.LURCH_TIME
		e.yank(self, time, Enemy.LURCH_SPEED)
		e.stagger(0.6)
	else:
		e.yank(self, time)
		e.stagger(1.3 if Game.stats.hook == "claw" else 0.6)
	skill_fx.wreck(e, time)
	viewmodel.kick(0.6)
	_hook_state = "hold"
	_hook_t = time


## Held on an enemy that is wide open to it (Enemy.hook_open): torn out of its attack.
func _snatch(e: Enemy) -> void:
	e.snatch(self)
	DamageNumber.spawn(get_parent(), e.center() + Vector3.UP * 1.3, "CAUGHT", Color(1.0, 0.86, 0.45))
	skill_fx.wreck(e, 0.6)
	viewmodel.kick(1.0)
	_shake = maxf(_shake, 0.35)
	_hook_state = "hold"
	_hook_t = 0.6
	_grapple_strike_t = SNATCH_WINDOW


## A grapple strike landed: the hook is ready again (Drayton, Dec 31 2026).
func hook_back() -> void:
	var st: Dictionary = Game.stats
	if st.grapple and hook_charges < int(st.hook_charges):
		hook_charges += 1
		_hook_reload = 0.0
		Sfx.play("grapple_hit", -10.0, 1.5)


## Gem effects on any enemy the hook catches.
func _on_hook_enemy(e: Enemy) -> void:
	var st: Dictionary = Game.stats
	DamageNumber.spawn(get_parent(), e.center() + Vector3.UP * 0.6, "HOOKED", Color(0.8, 0.9, 1.0))
	if Game.perk("catch_breath"):
		skill_fx.give_stamina(0.5)
	if Game.perk("meat_hook"):
		e.mark_vulnerable(1.4, 4.0)
		PlayerSkills.Moments.stick(e, viewmodel.hook_model(), global_position, 4.0)
	if Game.perk("chain_gang"):
		for o: Enemy in skill_fx.near(e.center(), 3.0, [e]):
			PlayerSkills.Moments.chain(get_parent(), e, o, YANK_TIME)
			o.yank(e, YANK_TIME)                  # in to the one you hooked, and along with it if it's yanked
	for g: String in st.hgems:
		match g:
			"ruby": e.apply_burn(ItemDB.STATUS_BASE.burn * float(st.ogem_power), 3.0)
			"sapphire": e.apply_chill(0.4, 2.5)
			"emerald": e.apply_siphon(ItemDB.STATUS_BASE.siphon * float(st.ogem_power))
			"topaz": e.apply_charge()
			"malachite": e.apply_poison(3, ItemDB.STATUS_BASE.poison * float(st.ogem_power))
			"amethyst": e.expose(ItemDB.OFFHAND_EXPOSE)


func _start_zip(to_enemy: bool) -> void:
	Sfx.play("grapple_zip")
	_zip_to_enemy = to_enemy
	_hook_state = "zip"
	skill_fx.wreck(null, 0.0, _hook_enemy if to_enemy else null)
	_hook_t = global_position.distance_to(_hook_target()) / maxf(float(Game.stats.hook_reel), 1.0) + 0.4 + ZIP_DELAY + ZIP_RAMP
	_zip_age = 0.0
	_sliding = false
	_crouching = false
	_fov_kick = 7.0
	_prime_grapple_move()


func _prime_grapple_move() -> void:
	if grapple_strike_ready() and melee.handles_current():
		melee.movement("grapple")


func grapple_strike_ready() -> bool:
	if Game.player_class != "grappler" or not Game.stats.grapple:
		return false
	if _grapple_strike_t > 0.0 or _swing_free or _hook_state == "swing":
		return true
	if _hook_state == "zip" and not _zip_to_enemy:
		return true
	return _hook_state in ["zip", "hold", "taut"] and is_instance_valid(_hook_enemy) and not _hook_enemy.is_dead


## The swing takes over the reel. A light target keeps its existing yank.
func release_grapple_for_strike() -> void:
	swing_strike = _hook_state == "swing" or _swing_free
	_leave_wrapped()
	if _hook_state != "":
		_hook_state = ""
		_hook_enemy = null
		_hook_node = null
		_hook_ring = false
		_zip_to_enemy = false              # the rope reels back in (_update_grapple)
	_cling_t = 0.0
	_grapple_strike_t = 0.0
	_swing_free = false


## Holding on to this stone swings you: under it when it is overhead, round it when it is a wall or a pillar.
func _can_swing() -> bool:
	if _hook_n == Vector3.ZERO:
		return false
	if _overhead(_hook_point, _hook_n):
		return true
	var to: Vector3 = _hook_point - camera.global_position
	return absf(_hook_n.y) < 0.6 and to.y > -WHIRL_BELOW and Vector2(to.x, to.z).length() >= WHIRL_NEAR


## High enough over you, and steep enough unless it's a ceiling, to swing under.
func _overhead(at: Vector3, normal: Vector3) -> bool:
	var to: Vector3 = at - camera.global_position
	return to.y >= SWING_ABOVE and (normal.y < -0.4 or to.normalized().y >= SWING_STEEP)


## You're aiming at an enemy a pull would tear out of its attack right now (the brackets round the crosshair).
func _aims_catch() -> bool:
	if hook_charges < 1 or _hook_state != "":
		return false
	var dir: Vector3 = -camera.global_transform.basis.z
	for node in get_tree().get_nodes_in_group("Enemy"):
		var e := node as Enemy
		if e == null or not e.hook_open():
			continue
		var to: Vector3 = e.hook_point() - camera.global_position
		if to.length() <= float(Game.stats.hook_range) and rad_to_deg(dir.angle_to(to)) <= HOOK_ASSIST_DEG + 2.0:
			return true
	return false


func swinging() -> bool:
	return _hook_state == "swing"


## You're aiming at stone overhead you could swing under right now (the bow over the crosshair; any wall in reach can be whirled round).
func _aims_swing() -> bool:
	if hook_charges < 1 or _hook_state != "" or camera.global_rotation.x < 0.12:
		return false
	var from: Vector3 = camera.global_position
	var q := PhysicsRayQueryParameters3D.create(from, from - camera.global_transform.basis.z * float(Game.stats.hook_range), 1 | 4 | 32)
	q.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty() or not _overhead(hit.position, hit.normal):
		return false
	var c := hit.collider as Node
	return not (c.is_in_group("NoHook") or c.is_in_group("HookRing") or c is Enemy or c.get_parent() is Enemy)


func _start_swing() -> void:
	Sfx.play("grapple_zip", -5.0, 0.8)
	_hook_state = "swing"
	_swing_t = 0.0
	_swing_cut = 0.0
	_sliding = false
	_crouching = false
	_dash_t = 0.0
	_mantle_want = 0.0
	_fov_kick = 5.0
	_bends.clear()
	_brush_n = Vector3.ZERO
	_brush_t = 0.0
	_whirl_stuck = 0.0
	_swing_from = _rope_at()
	_whirl = _hook_enemy != null or not _overhead(_hook_point, _hook_n)
	_drawn = false
	if _whirl:
		_start_whirl()
		_swing_v = velocity
		_prime_grapple_move()
		return
	var rope := _hook_point - _rope_at()
	_swing_len = rope.length()
	_swing_to = _swing_len * 0.92
	# never so long that the bottom of the arc drags you over the floor
	var q := PhysicsRayQueryParameters3D.create(global_position, global_position + Vector3.DOWN * 40.0, 1)
	q.exclude = [get_rid()]
	var floor_hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not floor_hit.is_empty():
		_swing_to = minf(_swing_to, _hook_point.y - floor_hit.position.y - FEET - 0.3 - SWING_CLEAR)
	_swing_to = maxf(_swing_to, minf(_swing_len, SWING_MIN))
	# the rope turns what speed you have (a fall too) along the arc
	var n := rope.normalized()
	var along: Vector3 = velocity.slide(n)
	var way: Vector3 = along if along.length() > 1.0 else (-camera.global_transform.basis.z).slide(n)
	if way.length() > 0.01:
		velocity = way.normalized() * clampf(lerpf(along.length(), velocity.length(), 0.7), SWING_KICK, SWING_MAX)
	_swing_v = velocity
	_prime_grapple_move()


## Off round the hook, level: to the side you push, else the way you already move, else the side its stone leaves open.
func _start_whirl() -> void:
	var in_to := (_hook_point - _rope_at()).slide(Vector3.UP)
	var n := in_to.normalized()
	var side := n.cross(Vector3.UP)                    # your right as you face it
	var free := {}
	for sd: float in [-1.0, 1.0]:
		var at := _hook_point + _hook_n * 0.8
		at.y = global_position.y
		var hit := _stone(at, at + side * sd * WHIRL_ROOM)
		free[sd] = WHIRL_ROOM if hit.is_empty() else at.distance_to(hit.position)
	var push := Input.get_axis("left", "right")
	var pushed: Vector3 = head.global_transform.basis.x * push
	var going := velocity.dot(side)
	var way := signf(pushed.dot(side))
	if absf(push) < 0.2 or way == 0.0:
		way = signf(going)
		if absf(going) < 1.5 and _hook_n != Vector3.ZERO and _open_round(side) != _open_round(-side):
			way = 1.0 if _open_round(side) else -1.0
		elif absf(going) < 1.5:
			way = 1.0 if free[1.0] > free[-1.0] else -1.0
			if absf(free[1.0] - free[-1.0]) < 1.0:
				way = 1.0 if _hook_n.dot(side) >= 0.0 else -1.0
	_swing_len = in_to.length()
	_whirl_min = clampf(float(free[way]) - 0.8, WHIRL_TIGHT, WHIRL_MIN)
	_swing_to = clampf(minf(_swing_len * 0.7, float(free[way]) - 0.8), _whirl_min, WHIRL_LONG)
	_whirl_y = global_position.y
	var fast := Vector2(velocity.x, velocity.z).length()
	if _hook_enemy != null:
		_bends.append([_hook_enemy.center(), side.cross(n) * way, _hook_enemy, 0.0])
	elif _ring_r <= 0.0 and not _open_round(side * way):
		_drawn = true                                  # a wall of the room: in to it, on the curve you push
		velocity = velocity.slide(n) + side * way * (6.0 if absf(push) > 0.2 else 0.0)
		velocity = velocity.slide(Vector3.UP).limit_length(maxf(fast, DRAW_SIDE)) + n * minf(maxf(fast, 6.0), DRAW_IN)
		return
	velocity = side * way * clampf(fast, WHIRL_KICK, SWING_MAX)


## The stone the hook sits in ends soon to this side, with room behind it: a pillar, a block, the corner by a doorway.
func _open_round(side: Vector3) -> bool:
	var out := _hook_n.slide(Vector3.UP).normalized()
	var along := side.slide(out).normalized()
	if out == Vector3.ZERO or along == Vector3.ZERO:
		return false
	var from := _hook_point + out * 0.5
	var d := 0.6
	while d <= WHIRL_EDGE:
		var at := from + along * d
		if not _stone(from, at).is_empty():
			return false
		if _stone(at, at - out * 1.2).is_empty() and _stone(at + along * 0.5, at + along * 0.5 - out * WHIRL_BEHIND).is_empty():
			return true
		d += 0.6
	return false


## What the rope turns about: the hook, or the last corner it lies round.
func _swing_pivot() -> Vector3:
	return _bends[-1][0] if not _bends.is_empty() else _hook_point + _hook_n * 0.1


func _stone(from: Vector3, to: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, to, 1)
	q.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(q)


## Stone between you and what the rope turns about: it bends round the corner, and straightens again when you swing back.
## False while it finds no way round.
func _bend_rope(from: Vector3) -> bool:
	if _whirl:
		_wrap_enemies(from)
	if not _bends.is_empty() and _bends[-1][2] == null:
		var last: Vector3 = _bends[-1][0]
		var before: Vector3 = _bends[-2][0] if _bends.size() > 1 else _hook_point + _hook_n * 0.1
		if (last - before).cross(from - last).dot(_bends[-1][1]) < 0.0 and _stone(from, before.move_toward(from, 0.15)).is_empty():
			_bends.pop_back()
			_swing_len += last.distance_to(before)
			_swing_to = minf(_swing_to + last.distance_to(before), WHIRL_LONG if _whirl else 99.0)
	var pivot := _swing_pivot()
	var hit := _stone(from, pivot.move_toward(from, 0.15))
	if hit.is_empty():
		_swing_from = from
		return true
	# the edge it caught on lies between here and the last place it ran free from
	var a := _swing_from
	var b := from
	for i in 6:
		var m := (a + b) * 0.5
		var h := _stone(m, pivot.move_toward(m, 0.15))
		if h.is_empty():
			a = m
		else:
			b = m
			hit = h
	var at: Vector3 = hit.position + hit.normal * 0.12
	if _bends.size() >= SWING_BENDS or not _stone(from, at).is_empty() or (not _whirl and at.y < from.y + 1.0):
		return false
	var turn := (at - pivot).cross(velocity)
	_bends.append([at, turn.normalized(), null, 0.0])
	var leg := at.distance_to(pivot)
	var least := _whirl_min if _whirl else 2.0
	var gap := at - from
	_swing_len = maxf(_swing_len - leg, (gap.slide(Vector3.UP) if _whirl else gap).length())
	_swing_to = maxf(_swing_to - leg, least)
	if _drawn:
		_caught_on(gap)
	_swing_from = from
	return true


## Drawn to a wall, the rope has caught on something on the way: round that you go instead.
func _caught_on(gap: Vector3) -> void:
	_drawn = false
	_swing_len = gap.slide(Vector3.UP).length()
	_swing_to = clampf(_swing_len * 0.8, _whirl_min, WHIRL_LONG)
	_swing_t = minf(_swing_t, 0.7)
	_whirl_y = global_position.y


## Enemies the rope sweeps into catch it as a pillar does (Drayton, Dec 31 2026: "you should be able to wrap enemies up in the same
## way"), and going round one winds it up: `WRAP_TIGHT` round and it is bound (Enemy.bind). You go round bosses too, but nothing binds them.
func _wrap_enemies(from: Vector3) -> void:
	for i in range(_bends.size() - 1, -1, -1):
		var b: Array = _bends[i]
		if b[2] == null:
			continue
		if not is_instance_valid(b[2]) or b[2].is_dead or b[2].is_under():      # gone: the rope falls off it
			_bends.remove_at(i)
			_swing_len = maxf(_swing_len, (_swing_pivot() - from).slide(Vector3.UP).length())
			_swing_to = maxf(_swing_to, _whirl_min)
			continue
		var was: Vector3 = from - _swing_v * get_physics_process_delta_time() - b[0]
		b[0] = b[2].center()
		if i == _bends.size() - 1:
			var now: Vector3 = from - b[0]
			b[3] += was.slide(Vector3.UP).signed_angle_to(now.slide(Vector3.UP), Vector3.UP) * (1.0 if b[1].y > 0.0 else -1.0)
			if b[3] < -WRAP_LOOSE and b[2] != _hook_enemy:
				_bends.remove_at(i)
				_swing_len += b[0].distance_to(_swing_pivot())
				continue
		if absf(b[3]) >= WRAP_TIGHT and b[2].bind(0.25):
			_wrapped_up(b[2])
			_tie_in(b[2], 0.25)
	var pivot := _swing_pivot()
	var rope := pivot - from
	var far := rope.slide(Vector3.UP).length()
	if far < 1.5:
		return
	for node in get_tree().get_nodes_in_group("Enemy"):
		var e := node as Enemy
		if e == null or e.is_dead or e.is_under() or e == _hook_enemy or _bends.any(func(b: Array) -> bool: return b[2] == e) or e.bound():
			continue
		var to: Vector3 = e.center() - from
		var k := to.slide(Vector3.UP).dot(rope.slide(Vector3.UP)) / (far * far)
		if k * far < 1.2 or k > 0.97:
			continue
		var off := to - rope * k
		if absf(off.y) > (e.center().y - e.floor_point().y) + 0.4 or off.slide(Vector3.UP).length() > e.body_radius * 0.8 + 0.1:
			continue
		if _ring_r > 0.0 and _bends.is_empty():      # round a banded pillar the rope runs on: it ties up whoever it sweeps through
			if e.bind(WRAP_HOLD):
				_wrapped_up(e)
				_tie_in(e, WRAP_HOLD)
			continue
		_bends.append([e.center(), Vector3.UP * signf(velocity.cross(rope).y), e, 0.0])
		var gap: Vector3 = e.center() - from
		_swing_len = maxf(_swing_len - e.center().distance_to(pivot), gap.slide(Vector3.UP).length())
		_swing_to = maxf(_swing_to - e.center().distance_to(pivot), _whirl_min)
		if _drawn:
			_caught_on(gap)
		Sfx.play("grapple_hit", -8.0, 1.2)
		return


func _wrapped_up(e: Enemy) -> void:
	if e.get_meta("wrapped", false):
		return
	e.set_meta("wrapped", true)
	DamageNumber.spawn(get_parent(), e.center() + Vector3.UP * 1.0, "WRAPPED", Color(1.0, 0.86, 0.45))
	Sfx.play("grapple_hit", -2.0, 0.7)
	_shake = maxf(_shake, 0.25)
	e.expose(WRAP_HOLD + 1.0)


## Letting go: what is wrapped up stays so for a while.
func _leave_wrapped() -> void:
	if _bends.any(func(b: Array) -> bool: return b[2] != null):
		for e in get_tree().get_nodes_in_group("Enemy"):
			if e.has_meta("wrapped"):
				e.bind(WRAP_HOLD)
	_bends.clear()


## Whoever is right beside one that is wrapped up goes in the same bundle (Drayton, Dec 31 2026: packs that bunch up, "so one swing can
## wrap all three").
func _tie_in(with: Enemy, time: float) -> void:
	for node in get_tree().get_nodes_in_group("Enemy"):
		var e := node as Enemy
		if e == null or e == with or e.is_dead or e.is_under() or e.center().distance_to(with.center()) > WRAP_BUNDLE + e.body_radius:
			continue
		if e.bind(time):
			_wrapped_up(e)


## Stone at `at` has come down, `r` m round it: a hook in it, or a rope round it, comes loose.
func stone_gone(at: Vector3, r: float) -> void:
	var near := func(p: Vector3) -> bool: return Vector2(p.x - at.x, p.z - at.z).length() < r
	if _hook_state == "":
		return
	if _hook_enemy == null and near.call(_hook_point) or _bends.any(func(b: Array) -> bool: return b[2] == null and near.call(b[0])):
		if _hook_state == "swing":
			_end_swing(false)
		else:
			release_grapple_for_strike()


## A wall you swing into: you run on along it at the speed you had while the rope pays out; met about head-on, it ends the swing. (It
## sent you off along any wall and round the room's corners at first; Drayton, Dec 31 2026: "player movment direction can change
## backwards".) Returns true if the swing is over.
func _swing_brush() -> bool:
	if not is_on_wall():
		return false
	var was := _swing_v if not _whirl else _swing_v.slide(Vector3.UP)
	var n := Vector3.ZERO                              # the wall most in your way
	for i in get_slide_collision_count():
		var c := get_slide_collision(i)
		var body := c.get_collider() as Node
		if absf(c.get_normal().y) > 0.75 or body is Enemy or body != null and body.get_parent() is Enemy:
			continue
		if n == Vector3.ZERO or c.get_normal().dot(was) < n.dot(was):
			n = c.get_normal()
	if n == Vector3.ZERO:
		return false
	if _whirl:
		n = n.slide(Vector3.UP).normalized()
	if _whirl and Game.stats.glove == "cling" and _swing_t > 0.25:
		_hook_state = ""
		_hook_n = Vector3.ZERO
		_leave_wrapped()
		_cling_t = CLING_TIME
		_walljumps = 0
		_air_dashes = _max_air_dashes(Game.stats)
		velocity = Vector3.ZERO
		hook_back()
		return true
	if was.dot(n) > 0.0 or was.length() < 1.0:
		return false
	var along := was.slide(n)
	var share := along.length() / was.length()
	if _drawn and n.dot(_hook_n) > 0.7:                # there
		_end_swing(false)
		return true
	if share < WHIRL_HEAD_ON:
		if _whirl:                                     # straight into it: that is the end of it, not a new way to go
			velocity = along + Vector3.UP * velocity.y
			_end_swing(false)
			return true
		return false
	if _whirl:
		along.y = 0.0
	if along.length() < 0.01:
		return false
	velocity = along.normalized() * was.length() * lerpf(0.85, 1.0, share)
	_brush_n = n if _whirl else Vector3.ZERO
	_brush_t = WHIRL_BRUSH
	return false


## Round and round: level, a little off the floor and sinking back to it, a bit faster all the time.
func _whirl_step(delta: float, rope: Vector3) -> void:
	var n := rope.slide(Vector3.UP).normalized()
	var flat := velocity.slide(Vector3.UP)
	var on := flat.slide(n).normalized()
	var fast := flat.length()
	# any way you push speeds you up but back, which slows you: a side key held all the way round would push against you on the far side
	var input_dir := Input.get_vector("left", "right", "forward", "back")
	if _drawn:                                             # in to the wall, faster and faster, and to the side as you push
		var side := n.cross(Vector3.UP)
		var push: Vector3 = head.global_transform.basis * Vector3(input_dir.x, 0, input_dir.y)
		var across := flat.dot(side)
		var want := push.dot(side) * DRAW_SIDE
		if absf(want) > 1.0 and absf(across) < DRAW_SIDE or want * across < 0.0:
			across = move_toward(across, want, DRAW_ACCEL * delta)
		flat = side * across + n * move_toward(flat.dot(n), maxf(DRAW_IN, flat.dot(n)), DRAW_ACCEL * delta)
		_swing_len = rope.slide(Vector3.UP).length()
	elif input_dir.y > 0.5:
		flat -= on * minf(SWING_BRAKE * delta, maxf(flat.length() - 4.0, 0.0))
	elif flat.length() < WHIRL_MAX:
		flat += on * (WHIRL_GAIN + WHIRL_PUMP * input_dir.length()) * delta
	if not _drawn:
		_swing_len = move_toward(_swing_len, _swing_to, WHIRL_REEL * delta)
	var over := rope.slide(Vector3.UP).length() - _swing_len
	if _drawn:
		pass
	elif _brush_t > 0.0 or _brush_n != Vector3.ZERO and not _stone(global_position, global_position - _brush_n * 1.2).is_empty():
		_brush_t -= delta
		_swing_len = maxf(_swing_len, _swing_len + over)            # the wall goes on beside you: so do you
		_swing_to = _swing_len
	elif over > -0.05:
		_brush_n = Vector3.ZERO
		if flat.dot(n) < 0.0:                                       # taut: the speed goes round, none of it is lost
			var round := flat.slide(n).normalized()
			var angle := flat.signed_angle_to(round, Vector3.UP) if round != Vector3.ZERO else 0.0
			flat = flat.rotated(Vector3.UP, clampf(angle, -WHIRL_TURN * delta, WHIRL_TURN * delta))
			if absf(angle) > WHIRL_TURN * delta:                    # (still coming round: the rope pays out meanwhile)
				_swing_len = maxf(_swing_len, _swing_len + over)
		if flat.dot(n) > -0.5:
			flat += n * maxf(-flat.dot(n) + clampf(over / delta * 0.25, 0.0, WHIRL_REEL * 1.2), 0.0)
	flat = flat.limit_length(minf(maxf(fast, WHIRL_MAX), SWING_MAX))
	var sinks := maxf(_swing_t - (RING_LEVEL if _ring_r > 0.0 else 0.0), 0.0)
	var y := _whirl_y + (WHIRL_LIFT if _ring_r > 0.0 else 0.0) - 1.2 * sinks * sinks      # over a drop you sink faster and faster
	var ground := _stone(global_position, global_position + Vector3.DOWN * 5.0)
	if not ground.is_empty():
		y = maxf(y, ground.position.y + FEET + WHIRL_LIFT * (1.0 - _swing_t / (RING_TIME if _ring_r > 0.0 else WHIRL_TIME)))
	velocity = flat + Vector3.UP * clampf((y - global_position.y) * 6.0, -9.0, 4.5)


## Where on you the rope pulls.
func _rope_at() -> Vector3:
	return global_position + Vector3.UP * 0.3


## Hanging from the hook: a pendulum you can push along with the movement keys. Letting go keeps the speed.
func _swing_step(delta: float) -> void:
	_swing_t += delta
	var jumped := Input.is_action_just_pressed("jump")
	var from := _rope_at()
	_whirl_stuck = _whirl_stuck + delta if _whirl and _swing_t > 0.2 and velocity.slide(Vector3.UP).length() < 2.5 else 0.0
	if _swing_brush():
		return
	if _whirl and _ring_r > 0.0 and _bends.is_empty():      # its end comes round with you
		_hook_n = (from - _ring_c).slide(Vector3.UP).normalized()
		_hook_point = Vector3(_ring_c.x, _hook_point.y, _ring_c.z) + _hook_n * _ring_r
	_swing_cut = 0.0 if _bend_rope(from) else _swing_cut + delta
	var rope := _swing_pivot() - from
	var sunk := _whirl and is_on_floor() and _swing_t > 0.6
	sunk = sunk or _drawn and rope.slide(Vector3.UP).length() < DRAW_STOP \
			or _whirl and _hook_n == Vector3.ZERO and (_hook_enemy == null or not is_instance_valid(_hook_enemy) or _hook_enemy.is_dead)
	if jumped or not _hook_held or _swing_cut > SWING_BLOCKED or sunk or _whirl_stuck > WHIRL_STUCK or rope.length() > float(Game.stats.hook_range) * 1.3:
		_end_swing(jumped)
		return
	_fall_speed = 0.0
	if _whirl:
		_whirl_step(delta, rope)
		_swing_v = velocity
		melee.keep_primed()
		return
	var n := rope.normalized()
	if velocity.y < 0.0:
		velocity.y -= gravity * (SWING_FALL - 1.0) * delta
	# push along the arc, or against it
	var input_dir := Input.get_vector("left", "right", "forward", "back")
	var push: Vector3 = head.global_transform.basis * Vector3(input_dir.x, 0, input_dir.y)
	push = push.slide(n)
	if push.length() > 0.05 and n.y > 0.35:           # (not once you are level with the hook)
		push = push.normalized()
		var on := velocity.normalized().dot(push)
		velocity += push * (SWING_PUMP if on > -0.2 else SWING_BRAKE) * delta
	if is_on_floor():
		_swing_to = maxf(_swing_to - 3.0 * delta, SWING_MIN)
	_swing_len = move_toward(_swing_len, _swing_to, SWING_REEL * delta)
	# taut: nothing carries you further out than the rope, and what's too long is hauled in
	var over := rope.length() - _swing_len
	if over > -0.05:
		var out := -velocity.dot(n)
		velocity += n * (out + clampf(over / delta * 0.25, 0.0, SWING_REEL * 1.2))
	velocity = velocity.limit_length(SWING_MAX)
	_swing_v = velocity
	melee.keep_primed()


func _end_swing(jumped: bool) -> void:
	_hook_state = ""
	_hook_n = Vector3.ZERO
	_leave_wrapped()
	_swing_free = true
	if _whirl and not is_on_floor():
		velocity.y = maxf(velocity.y, SWING_HOP)        # a low hop on along your way
	elif velocity.y > 0.0 or jumped:
		velocity.y += SWING_HOP + (2.0 if jumped else 0.0)
	if jumped:
		velocity.y = maxf(velocity.y, JUMP_VELOCITY)
		_mantle_want = MANTLE_EARLY                # (a ledge in reach: you haul yourself onto it)
		Sfx.play("jump")
		if Game.perk("slingshot"):
			velocity *= 1.3
	var launch := float(Game.stats.hook_launch)
	if launch > 1.0:                                   # Spring Coil
		velocity *= 1.15
	if Game.stats.hook == "grapnel":
		_air_dashes = _max_air_dashes(Game.stats)
		_walljumps = 0
	if _swing_t >= SWING_BACK:
		hook_back()
	_fov_kick = 5.0


## Climber's Grip, zipping to a wall with the grapple still held: it reels you all the way in.
func _clinging_in() -> bool:
	return Game.stats.glove == "cling" and not _zip_to_enemy and not _hook_ring \
			and Input.is_action_pressed("block")


## Reel toward the hook. Returns true while still zipping.
func _zip_step(delta: float) -> bool:
	var st: Dictionary = Game.stats
	var target := _hook_target()
	if _zip_to_enemy and (_hook_enemy == null or not is_instance_valid(_hook_enemy) or _hook_enemy.is_dead):
		_zip_to_enemy = false
	var to := target - (global_position + Vector3.UP * 0.3)
	var stop: float = ZIP_STOP + (_hook_enemy.body_radius if _zip_to_enemy else 0.0)
	if _clinging_in():
		stop = CLING_STOP                # reel right up to the wall to hang on it
		if is_on_wall() and to.length() < ZIP_STOP + 0.5:
			stop = to.length() + 0.01
	_hook_t -= delta
	var jumped := Input.is_action_just_pressed("jump")
	if to.length() < stop or _hook_t <= 0.0 or jumped:
		var arrived := to.length() < stop and not jumped
		if arrived and not (_zip_to_enemy and st.hook == "harpoon"):
			_grapple_strike_t = DASH_ATTACK_WINDOW
		_end_zip(to.normalized(), jumped, arrived)
		return false
	_zip_age += delta
	var k := clampf((_zip_age - ZIP_DELAY) / ZIP_RAMP, 0.0, 1.0)
	if k <= 0.0:
		velocity *= 0.85             # the line goes taut: you hang for a moment
	else:
		velocity = to.normalized() * float(st.hook_reel) * lerpf(0.35, 1.0, k * k)
	_fall_speed = 0.0
	return true


func _end_zip(dir: Vector3, jumped: bool, arrived: bool) -> void:
	var st: Dictionary = Game.stats
	_hook_state = ""
	var launch: float = maxf(float(st.hook_launch), RING_LAUNCH) if _hook_ring else float(st.hook_launch)
	velocity = dir * float(st.hook_reel) * launch * (1.3 if jumped and Game.perk("slingshot") else 1.0)
	# keep the sideways fling, but cap the upward one
	velocity.y = minf(velocity.y, ZIP_UP_CAP * (1.25 if float(st.hook_launch) > 1.0 else 1.0))
	if jumped:
		velocity.y = maxf(velocity.y, JUMP_VELOCITY)
	_hook_ring = false
	_fall_speed = 0.0
	if st.hook == "grapnel":
		# refunded again on arrival (wall, ring or enemy), so the reel itself costs nothing
		_air_dashes = _max_air_dashes(st)
		_walljumps = 0
	if _zip_to_enemy and _hook_enemy != null and is_instance_valid(_hook_enemy) and not _hook_enemy.is_dead:
		if st.hook == "harpoon" and arrived:
			# arrive with a strike (not when you jump off the reel or it runs out: that hit from any distance)
			var crit: bool = randf() < float(st.crit)
			var dmg: float = float(st.damage) * 1.1 * (float(st.crit_mult) if crit else 1.0)
			var atk := Attack.new(dmg, self, float(st.knockback))
			atk.crit = crit
			_hook_enemy.take_hit(atk)
			melee.refill()
			viewmodel.swing(float(st.attack_speed) * 1.5)
			_shake = maxf(_shake, 0.5)
		velocity *= 0.3
	elif not jumped and st.glove == "cling" and Input.is_action_pressed("block") and not _hook_ring \
			and _wall_normal() != Vector3.ZERO:
		# Climber's Grip (KAN-33): keep holding the grapple into a wall and you hang there
		_cling_t = CLING_TIME
		_walljumps = 0
		_air_dashes = _max_air_dashes(st)
		velocity = Vector3.ZERO
	if st.glove == "slam":
		for node in get_tree().get_nodes_in_group("Enemy"):
			var e := node as Enemy
			if e and not e.is_dead and e.global_position.distance_to(global_position) < 3.0 + e.body_radius:
				e.take_hit(Attack.new(float(st.damage) * 0.4, self, 9.0))
		FX.dust_ring(get_parent(), global_position + Vector3.DOWN * 0.9, 2.5)
		_shake = maxf(_shake, 0.6)
	_hook_enemy = null


## Attack while blocking to shove forward (every shield). The Ram emblem makes it a heavy bash:
## further and faster, harder hits, longer stagger.
func _bash() -> void:
	Sfx.play("shield_bash")
	if _bash_cd > 0.0 or guard < BASH_GUARD:
		return
	var st: Dictionary = Game.stats
	var heavy: bool = st.emblem == "bash"
	_bash_cd = BASH_CD * (0.75 if heavy else 1.0)
	_bash_t = BASH_TIME * (1.35 if heavy else 1.0)
	_bash_speed = BASH_SPEED * (1.25 if heavy else 1.0)
	_bash_dir = _look_flat()
	guard -= BASH_GUARD
	_guard_delay = GUARD_DELAY
	var power := float(st.damage) * (1.0 if Game.perk("iron_colossus") else (0.7 if heavy else 0.4)) * (1.0 + float(st.get("bash_pct", 0.0)))
	var shove := (16.0 if heavy else 11.0) + (16.0 if Game.perk("shoulder_check") else 0.0)
	viewmodel.bash()
	_fov_kick = 6.0
	var hit := false
	for node in get_tree().get_nodes_in_group("Enemy"):
		var e := node as Enemy
		if e == null or e.is_dead:
			continue
		var to: Vector3 = e.global_position - global_position
		to.y = 0.0
		if to.length() > BASH_RANGE + e.body_radius or rad_to_deg(_bash_dir.angle_to(to.normalized())) > 60.0:
			continue
		e.take_hit(Attack.new(power, self, shove))
		e.stagger(1.5 if heavy else 1.0, true)        # the bash can knock it out of a wind-up
		if "topaz" in st.sgems:
			e.apply_charge()
		hit = true
	if hit:
		melee.refill()
		_shake = maxf(_shake, 0.5)
		viewmodel.kick(1.0)


## Screen shake from outside (stomps, explosions). 0..1
func add_shake(amount: float) -> void:
	_shake = maxf(_shake, amount)


## Knock the player into the air (crystal eruption).
func launch(v: Vector3) -> void:
	velocity += v


## A launch vent: straight up, fast. Air jumps and dashes come back for the landing.
func vent_launch(vy: float) -> void:
	Sfx.play("vent_launch")
	velocity.y = maxf(velocity.y, vy)
	_vent_safe = true      # the landing after a vent never hurts (KAN-25)
	_fov_kick = 8.0
	_air_jumps = _max_air_jumps(Game.stats)
	_air_dashes = _max_air_dashes(Game.stats)
	FX.burst(get_parent(), global_position + Vector3.DOWN * 0.8, Color(1.0, 0.85, 0.5), 14, 4.0)


func _on_animation_player_animation_finished(_anim_name):
	pass   # (old 3D hatchet animations; kept because the scene still connects this signal)


func on_damage(attack: Attack) -> void:
	Sfx.play("hurt")
	Game.damage_taken += attack.damage
	if not attack.fall and not Game.floor_hurt and not Game.sandbox:
		Game.floor_hurt = true                       # health lost (not to a fall): this floor's chest won't be opal
		get_tree().call_group("HUD", "opal_lost")
	if not attack.fall:
		get_tree().call_group("Dungeon", "on_player_hurt")
	melee.player_hit()
	if not attack.fall and not attack.blocked and attack.damage > 0.0:
		melee.hurt()
	_shake = 1.0
	Game.rumble(0.5, 0.8, 0.22)
	if _drink_t > 0.0:
		_drink_t = 0.0          # a hit spoils the swig: no heal, but the dose isn't used
		get_tree().call_group("HUD", "show_message", "INTERRUPTED")
	damaged.emit(attack.damage)
	if attack.attacker and attack.knockback > 0.0:
		var push: Vector3 = global_position - attack.attacker.global_position
		push.y = 0.0
		velocity += push.normalized() * attack.knockback


func on_death() -> void:
	Sfx.play("death")
	alive = false
	Game.on_player_died()
	# slump the camera to the floor
	var tw := create_tween()
	tw.tween_property(head, "position:y", head.position.y - 1.2, 0.6).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(camera, "rotation:z", deg_to_rad(25), 0.6)
	died.emit()
