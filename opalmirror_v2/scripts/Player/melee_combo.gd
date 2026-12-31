extends Node
class_name MeleeCombo
## Weapon combos for every head. The attacks themselves are data in WeaponMovesets
## (scripts/Player/weapon_movesets.gd); this script plays them.
##
## A combo is a chain of steps. Each step has a SHAPE: the path the blade takes through
## your view, in angles relative to where you look (x = degrees right of the crosshair,
## y = degrees above it). Hits are found by sweeping that path a physics frame at a time.
## Thrusts stab straight out (their reach grows during the strike), spins go all the
## way round you.
##
## Phases of a step:  wind (anticipation) -> active (the blade can hit) ->
## follow (follow-through) -> hold (press again to chain) -> ret (back to idle).
## Click during active/follow/hold to chain, or hold the button: the chain plays once.
##
## Movement feeds in:
##  - Openers: attacking while dashing (or just after), sliding, airborne, or airborne and
##    looking down plays that weapon's opener instead of step 1; the chain continues from
##    step 2. Air steps can hold you up briefly (air combos).
##  - Movement on the beat: a dash, jump or slide in the beat window is the timed input. It
##    "primes" the next step: your place and streak are held for ARM_TIME, and your next click
##    fires that move's special version, counted as timed. The crosshair ring stays lit in opal
##    meanwhile, shrinking as the time runs out. No click in time: the combo ends.
##    Off the beat, a dash/jump/slide during a step's recovery ends the combo (unless a timed
##    click is already queued). A strike itself can't be cut. With no combo going, a move
##    primes an opener the same way: a click in time fires its special as an untimed step 1.
##  - The enemy's turn: each combo hit that can chain holds the enemy it lands on (no new attacks,
##    a wind-up is cut short) until just after your next beat, spending its poise; out of poise
##    it breaks free and strikes back (Enemy.beat_hold). Dodging that attack with a move it lists
##    (EnemyAbility.dodged_by, DODGE_TIME before it lands; checked in Enemy.hit_player) avoids
##    it and primes a counter, as does a perfect block: the next click is a timed special that
##    carries on your streak.
##  - Rhythm: a click from CLICK_EARLY before to CLICK_LATE after the blade reaches its target is "on the
##    beat" - you click on impact: the next step hits harder and its trail glows (same swing speed).
##    The contact moment is predicted along the blade's path, then pinned when a hit lands.
##    The chain only moves on with a timed click: a click off the beat starts the combo over
##    from step 1, but only once the swing has fully recovered, and that "sloppy" swing doesn't
##    hold enemies; only the first click per step counts. Holding the button re-swings step 1
##    the same way. So spam-clicking is slower than the beat and leaves you open.
##    A faint ring closes in on the crosshair from the start of each step and lands on
##    contact (brightening as the window opens); it grows warmer and stronger with the streak (orange when the next
##    step would be a finisher) and ripples out on a timed step. A chime (rising with the
##    streak) marks a timed step, and its damage numbers are amber with the multiplier. Timed steps in a row build a streak (+12% / +20% / +30%), and the
##    last step of a combo on the beat is a finisher (+25% more, heavy stagger, longer
##    hit-stop). Timed special steps (dash/slide/air/down) that connect hand back stamina.
##
## Forgiving wall stops:
##  1. When a step starts, a shape whose path is blocked by a close wall is swapped for its
##     mirror (forehand <-> backhand) or the overhead, if one of those is clear.
##  2. Only walls stop a swing: floors and ceilings never do. Spins never stop.
##  3. Only CLOSE walls stop it (about 55% of reach).
##  4. Enemies always win over walls: once the swing has hit, or while an enemy is still
##     ahead on the rest of the path, walls are ignored.
##  5. A stop is a short glance (sparks, recoil) and the combo resets.
##
## Hit-stop: on contact the weapon and the enemy freeze briefly, Monster Hunter-style.

## A timed dodge got you out of an attack (try_dodge).
signal dodged(kind: String)
## For the practice challenges (Challenge). A strike hit something: timed, move ("dash", "jump", "slide", "grapple"... or ""), finisher,
## grade, counter ("" or what earned it), count (the combo count now), combo (which one it belongs to), foes (who it hit).
signal landed(hit: Dictionary)
signal swept(foes: Array)        # ...and who the same strike hits after that
signal cast(combo: int)          # a spell, and the combo it was woven into (0 = none)

const SHAPES := WeaponMovesets.SHAPES
const IDLE_POSE := [Vector2.ZERO, 0.0, 1.0, 1.0]
const TRACK_STRIKE := 0.65     # an authored 3D swing (shape "track3d") is this far along at the end of the active frames
const TRACK_COCK := 0.22       # ... and at its wound-up key, at the end of the wind-up
const TRACK_HIT := 0.0         # ... and can't hit anything before here (shape "track": {"cock", "strike", "hit"})
const STOP_FRAC := 0.55          # walls closer than this share of reach stop a swing...
const STOP_MIN := 0.8            # ...clamped to these distances (m)
const STOP_MAX := 1.4
const GLANCE_FREEZE := 0.07
const GLANCE_TIME := 0.2
const HITSTOP_CAP := 0.16
const CRIT_STOP := 0.03
const EXTRA_TARGET := [1.0, 0.85, 0.7]   # damage for the 1st, 2nd, 3rd+ enemy in one swing (unless it pierces)
const ATTACK_MOVE := 0.82        # move speed while winding up / striking
const HIT_FROM := 0.3            # the blade must be this far along its path before it can hit...
const WALL_FROM := 0.2           # ...or glance off a wall
const TEMPO := 0.4               # default combo speed (x attack speed); a moveset's "tempo" overrides it
                                 # swings with a beat window you can actually aim for
const CLICK_EARLY := 0.15        # s: the click window opens this long before the weapon finishes crossing the
const CLICK_LATE := 0.25         # screen (end of the strike) and closes this long after (hit-stop on top)
const MOVE_EARLY := 0.1          # s: a dash/jump/slide counts from this long before contact through the
const MOVE_HOLD := 0.2           # follow-through and this long into the hold (moving is how you leave the swing)
const WHIFF_AT := 0.6            # nothing in the swing's path: the beat sits this far through the strike
const BEAT_MIN := 0.9            # s: the combo's beat is the weapon's average natural hit-to-hit gap, but
                                 # never quicker than this (at base attack speed; hit-stop comes on top)
const WIND_MIN := 0.6            # a chained step's wind-up stretches/shrinks to land on the beat, within
const WIND_MAX := 2.0   # spacing test: was 4 (wind-ups drifted a long time waiting for the beat)
const WIND_DRIFT := 0.5          # how far into the wind-up the weapon drifts while waiting for the beat            # this many times its natural length
const DODGE_TIME := 0.35         # s: a dash/jump/slide this soon before an enemy attack lands dodges it,
                                 # if that attack lists the move (EnemyAbility.dodged_by); primes a counter
const COUNTER_SAFE := 0.45       # s: get hit this soon after priming a counter and it's cancelled
const HOLD_SLACK := 0.6          # s: a combo hit holds its enemy for one beat plus this
const SURGE := {"dash": 2.0, "slide": 2.0, "grapple": 2.0}   # m a dash / slide special surges where you look (not air)
                                 # (spacing test: was 3.5 / 3.0; every surge now stops at your sweet range)
                                 # (step "surge" overrides; the old "lunge" nudge is skipped for them)
const PACE_SETTLE := 0.06         # s into a movement strike's wind-up that its landing is still held to the beat
const SURGE_SOON := 0.03         # s: a surge that would wait less than this just goes
const ARM_TIME := 1.1            # s: a primed special stays ready this long, whatever the move. A jump is 0.94 s in
                                 # the air, so at 0.9 a jump could never chain into a slide
const ARM_BONUS_MAX := 0.9        # s: the most gear and the skill tree together can add to it, counters included
const SPELL_ARM := 0.9           # s: a cast holds your place in the combo this long
const APPROACH := 0.5            # s: the crosshair ring appears this long before contact (same speed every swing)
const PREDICT_SAMPLES := 24      # points checked along the blade path to find when it reaches a target
const LOOP_TRIP := 0.65           # the swing after a finisher crosses over in this share of its trip's own time, to stay in rhythm
const PERFECT_WIND := 1.0        # on-the-beat: the next wind-up takes this much of the time (1 = no speed-up)...
const PERFECT_DMG := [1.12, 1.2, 1.3]   # ...and hits this much harder (1st, 2nd, 3rd timed step in a row)...
const STREAK_STEP := 0.15        # ...and this much more for each one after (see _climb)
const FINISHER_DMG := 1.25       # the last step of a combo, on the beat: this much more again
const FINISHER_STAGGER := 0.7
const FINISHER_STOP := 0.05      # extra hit-stop
const SPECIAL_STAMINA := 1.0     # stamina back when a timed dash/slide/air/down strike off a real dodge (or a grapple) connects
const VARIETY_BONUS := 0.1       # finisher damage per different special step used in the chain
## A Flawless hit takes a true click as well as good spacing (Drayton, Dec 28 2026: "how we could make combat reward more skillful
## play"; Game.flawless_timing): the click, or the move on the beat, that called for the swing came this close to the cue. The rest of
## the click window is as wide as ever. A counter off a dodge made in the last LATE_DODGE of its window, or off a perfect block, is always Flawless.
const TRUE_EARLY := 0.07
const TRUE_LATE := 0.08
const LATE_DODGE := 0.57         # (0.2 s of the plain 0.35)
const NEAR_MISS := 0.3           # s: a miss this close before the click window still swings (late); earlier ones are dropped
const MILESTONE := 5             # a milestone every this many combo (Full Voice: MILESTONE_VOICE)
const MILESTONE_VOICE := 4
const OVATION := 20              # Standing Ovation: past this combo the multiplier climbs twice as fast
const IGNITE_TIME := 3.0      # gem trigger: a finisher's burn lasts this long
const CHILL_TIME := 3.0       # gem trigger: a dodge counter's chill
const SHOCK_RADIUS := 3.0     # gem trigger: a Flawless hit shocks enemies this close to the one it struck
const SHOCK_COLOR := Color(0.65, 0.85, 1.0)
const DODGE_COUNTERS := true     # a dodge primes a counter: the next click is a timed step that carries on the string
# Stand and swing, move to dodge (Drayton, Dec 24 2026: "combat will feel the best if by default you swing at an enemy, then look
# for dodge/counter windows while fighting"). Built into the hit, not shown as a bonus; see _role_mult and _earned.
const PLANTED_DMG := 1.3         # a plain hit on the beat
const FREE_MOVE_DMG := 0.8       # a dash, slide or air strike that dodged nothing
const COUNTER_DMG := 1.3         # a dodge counter's strike: this much more on top of its streak multiplier
const COUNTER_ARM := 1.3         # s: a counter stays primed this long (ARM_TIME for a move on the beat): after
                                 # dodging through an attack you often have to turn round to strike back
const COUNTER_SURGE := 2.0       # m a plain-step counter surges where you look (back in after dodging through)
const COUNTER_STOP := 1.2        # m: a plain counter's surge stops this far short of the enemy you look at
const DODGE_WAIT := 0.4          # s: an off-beat move mid-string waits this long for an incoming attack before ending the combo
const MISS_SLOW := 1.15          # a miss restart's hit lands no sooner than this many beats after the last
const MISS_DELAY := 0.25         # s: a mistimed click swings again this long after the cue (never before the follow-through ends)
const CHARGE_TIME := 0.8         # s: holding attack through a wind-up (movesets with "charge") fills a charge this long
const CHARGE_TAP := 0.18         # s: a press shorter than this is a click, not a charge
const CHARGE_MAX := 2.5          # s: it lets go by itself after this long
const CHARGE_DMG := 2.0          # full charge: damage x this (part charge in between)...
const CHARGE_KNOCK := 1.6        # ...and knockback x this
const CHARGE_REACH := 1.5        # full charge cleaves: reach x this, no falloff on extra targets...
const CHARGE_STAGGER := 0.8      # ...and staggers
const CHARGE_PULL := 0.3         # the weapon draws back this much past its wind-up pose
const CHARGE_MOVE := 0.5         # move speed while charging
const WHOOSH_LEAD := 0.11

var player: Player
var viewmodel: Viewmodel

var phase := ""                  # "" = idle
var last_cast := {}               # what the last spell got from spell_cast (Twin Cast's second shot uses it again)
var grapple_speed := 0.0         # m/s as the grapple strike began (Swing Weight)
var step_i := 0                  # chain index of the step playing (0 for openers too)
var combo_step := 0              # 1-based, for tests / HUD; 0 when idle
var _ctx := ""                   # special step playing ("dash", "slide", "air", "down") or "" for the plain chain step
var _step: Dictionary
var _shape: Dictionary
var _shape_id := ""
var _t := 0.0
var _speed := 1.0
var _wind_len := 0.0
var _buffered := false
var _held := false
var _perfect := false            # this step was chained on the beat
var _perfect_next := false
var streak := 0                  # timed steps in a row (0 = none)
## Hit grades (Glance / Solid / Flawless): how cleanly each step's blade met the enemy, from
## distance (the weapon's sweet range, moveset "sweet" as a fraction of reach) and the point in
## the strike (the middle of the arc; thrusts only grade range). The grade doesn't change that
## hit's damage: Solid adds GRADE_LINK[1] and Flawless GRADE_LINK[2] extra links to the streak's
## multiplier (`_quality`), so consistently clean hits snowball. Flawless also lands heavy.
const GRADE_NAMES := ["Glance", "Solid", "Flawless"]
const GRADE_LINK := [0.0, 0.5, 1.0]
const SWEET := [0.5, 0.9]         # default sweet range, x reach
const JAM_FRAC := 0.35            # spacing test: closer than this share of reach is always a Glance
const AIM_SLACK := 0.3           # m round the body that still counts as aiming at it (aimed_at)
const WORD_TIME := 1.2           # s a click's promise to a glowing enemy waits for its swing (and then until that has struck)
var _word := {}                  # enemy id -> s left: glowed as you clicked, so that hit kills it (_give_word)
const GLANCE_DMG := 0.7           # spacing test: a Glance does this much damage (and never holds)
const SWEET_NEAR := 0.15          # just outside the sweet range: still Solid with a mid-arc hit
const ARC_SWEET := Vector2(0.2, 0.9)   # strike progress where the arc counts as clean
const KILL_STOP := 1.5            # hit-stop x this as a glowing enemy dies (EnemyLooks.doomed)...
const KILL_STOP_MIN := 0.09       # ...and at least this long
const FLAWLESS_STOP := 1.6        # hit-stop x this on a Flawless hit
const STONE_STOP := 0.05          # extra hit-stop (s) for a full-strength hit wearing down a shell plate (PlateShell)
var _quality := 0.0               # extra streak links from Solid / Flawless hits this string
## A strike that hits nothing resets the combo count (Drayton, Dec 2026): the swings keep their
## rhythm and the chain goes on, but the count, multiplier, grade bonus and milestones start
## over and the string list restarts.
var _whiffed := false


## The string's score (Drayton): the total damage it has dealt, shown big on the style panel. It
## grows with everything that raises the multiplier (timing, movement specials, counters, grades,
## length), so it reads as how well the whole string went. Restarts with the string (and on a whiff).
var string_damage := 0.0
func _add_score(dmg: float) -> void:
	if dmg <= 0.0:
		return
	string_damage += dmg
	Game.note_string(string_damage, combo)
	player.get_tree().call_group("HUD", "combo_score", string_damage)


## A strike the blade missed with, whose cut goes on (Reflections): it is a miss until the cut lands (flew_on). What that then adds.
func _let_go() -> Dictionary:
	var out := {"links": _links, "streak": _streak_add if spare_whiff <= 0.0 else 0, "move": move_name(_shape_id), "tags": _tags(), "mult": _run_mult(), "bonus": _bonus_mult()}
	_whiff(true)
	return out


## Its cut landed: the strike counts after all (Drayton, Dec 30 2026), maybe with the next one already under way.
func flew_on(was: Dictionary) -> void:
	_string_hits += 1
	streak += int(was.streak)
	_quality += float(GRADE_LINK[1])
	player.get_tree().call_group("HUD", "combo_hit", combo + int(was.links), was.move, was.tags, false, was.mult, 1, "", was.bonus)
	_add_count(int(was.links))


## `quiet`: the HUD doesn't say so (yet).
func _whiff(quiet := false) -> void:
	_whiffed = true
	_counted = true
	if spare_whiff > 0.0:
		return
	if running():                                    # it adds nothing, and costs nothing but the time
		streak = maxi(streak - _streak_add, 0)
		if player.in_fight() and not quiet:
			player.get_tree().call_group("HUD", "combo_whiff")
		return
	_string_serial += 1
	var had := _string_hits > 0 or streak > 0   # swinging at air with nothing going: no fuss
	streak = 0
	_quality = 0.0
	_clear_count()
	_specials.clear()
	if had:
		string_damage = 0.0
		player.get_tree().call_group("HUD", "combo_string_start")
		if not quiet:
			player.get_tree().call_group("HUD", "combo_whiff")
var _step_grade := 1
var flawless_count := 0          # Flawless hits in this combo (_judge)
var _true := false               # this step was called for with a true click...
var _true_next := false          # ...the next one is
var _off := 0.0                  # how far off the click for this step was (s, - early)...
var _off_next := 0.0
var _armed_true := false         # the primed one is: by the move that primed it
var _spell_true := false         # ...by the spell cast into the combo
var _sure := false               # this step is Flawless wherever it lands: a counter off a last-moment dodge or a perfect block
var _sure_next := false
var _armed_sure := false
var _finisher := false           # this step is a finisher (last of the chain, on the beat)
var _cued := false               # (unused: the approach ring replaced the flash)
var _clock := 0.0                # step time since this step began (paused by hit-stop), for the approach ring
var _refunded := false           # stamina already handed back for this step
var _since_beat := 0.0           # step time since the last contact (the beat the next step counts from)
var _beat_cache := {}            # weapon head -> its beat (step time)
var _missed := false             # a mistimed click this swing: the chain is broken (a near one restarts it a little late)
var _sloppy := false             # this swing came from a mistimed click or a held button: no enemy hold
var armed := false               # a dash/jump/slide landed on the beat: the next click fires its special
var _armed_spell_slot := ""
var _armed_ctx := ""             # ...this one ("" = the weapon has none: the plain step)
var _armed_t := 0.0
var _armed_step := 0             # ...as this chain step
var _moved := ""                 # the last movement ability that primed or refilled the ring: not twice in a row
var _swapped := false            # a second one took the strike over
var _counter_t := -1.0
var _opener := false             # primed by a move with no combo going: fires as an untimed step 1
var move_origin := Vector3.ZERO  # Player position before a dodge, for testing the original attack path.
var _last_move := ""             # the last dash/jump/slide ("dash", "jump", "slide")...
var _last_move_kind := ""        # (the move a dodge was made with, for the string list)
var _last_move_ago := 99.0       # ...and how long ago (for dodging enemy attacks)           # time since a counter was primed (-1: none pending)
var _move_chain := false         # clicked while primed but the strike is still going: chain when it ends
var _contact := 0.0              # step time (_clock) when the blade reaches its target: the beat
var _contact_known := false      # true once a hit has actually landed (else _contact is a prediction)
var _next_ctx := ""              # special step called for when the timed click came (dash ends quickly)
var _string_serial := 1
var _spell_time := 0.0
var _spell_next := 0
var _spell_ctx := ""
var _spell_socket := ""
var _spell_opened_string := false
var _spell_swing_queued := false
var _string_hits := 0            # steps of this string that hit something
var _step_hit := false           # this step has hit something
var _string_counter := false     # this string has a counter in it
var _ticked := false             # this swing's click-moment tick has played
const TICK_STEPS := 12           # combo_tick_0..11: the Shepard climb's notes
var _tick_n := 0                 # ticks so far in this string (the climb's step)
var _tick_streak := 0            # streak at the last tick: a lower one means the string broke
var _tick_serial := -1           # _string_serial at the last tick: a new one means a new string
## The combo count (Drayton, Dec 24 2026: one count for the screen, the skills and the items): each swing that lands
## is 1, a strike off a real dodge, a perfect block or a grapple 2 (_links). Every MILESTONE of it is a milestone: a
## pop, and whatever skills and items hang on it.
var combo := 0
var _links := 1                  # what this step adds when it lands
var _counted := true             # ...and has: it landed, or it can't any more
var _milestones := 0             # milestones reached in this string
var kills: KillBlows             # killing blows and what they set off
var _finishers := 0              # finishers landed in this string (Curtain Call)
var _looped := false             # this step started the swings over after a finisher
var _step_mile := false          # this step reaches a milestone if it lands
var _step_counter := false       # this step is a counter
var _luck := 1.0                 # this swing's crit roll, one for everything it hits, made a swing ahead (_luck_next) so the
var _luck_next := randf()        # the kill glow knows of a killing crit before you click
var _aim_frame := -1
var _aim_was: Enemy = null
var _needle_done := false        # Needlepoint refunded this step already
const LEG_RADIUS := 3.0          # Furnace Heart, Shatterpoint, Cold Snap reach
var _counter_pending := false    # a counter is primed: the step it fires counts as one
var _dodge_wait := 0.0
var _chain_dodges := 0            # extra dodges chained onto a primed counter: one link each
## Guardian shield cancel (Drayton, Dec 13 2026): raising the shield cancels a swing at any point,
## strike included (Drayton: perfect-block anything coming in; the strike is most of a 3D swing). Plain attacks wait as after a missed click (Drayton: locking
## until the whole swing would have ended felt sluggish): until MISS_DELAY after the swing's click
## cue (`_guard_lock`, real s), and the next swing is a miss restart (`_guard_restart`: wind-up
## stretched to MISS_SLOW beats after the last hit, no hold), so blocking never makes you faster. The string waits for the
## shield's perfect-block window (`_guard_wait`): a perfect block continues it as a block counter
## (overriding the lock); anything else ends it. Only perfect blocks are rewarded (Drayton).
const GUARD_PHASES := ["wind", "charge", "active", "follow", "hold", "ret"]
var _guard_lock := 0.0
var _guard_restart := false
var _guard_wait := 0.0
var _guard_next := -1            # step a perfect block counters into (-1: no string to continue)
var _counter_kind := ""          # what primed the pending counter: "dash"/"jump"/"slide" (a dodge) or "block"
var _step_counter_kind := ""     # ...for the step it fired (shown in the string list)           # an off-beat move while an attack is about to land: the combo waits to see if it dodges
var _specials := {}              # special steps used in this chain (for the finisher's variety bonus)
var _freeze := 0.0
var _freeze_len := 0.0
var _from_pose: Array = IDLE_POSE
var _pose: Array = IDLE_POSE
var _path_prev := Vector2.ZERO
var _hit_ids := {}
var _hits := 0
var _rehits := 0
var _key_seg := -1
var _shock_done := false
var _rings_done := 0
var _surge_due := false          # the surge waits for the beat with the wind-up: it starts at _surge_at to arrive at _surge_arrive (step time)
var _surge_at := 0.0
var _surge_arrive := 0.0
var _surge_dist := 0.0
var _wind_wait := 0.0            # step time held in the ready pose before the wind-up moves (steady beat)           # this step's surge (m), 0 = none             # slash rings already shown this strike (step "ring")
var _glance_dir := Vector2.ZERO
var _glance_end: Array = IDLE_POSE
var _roll := 0.0
var _roll_applied := 0.0
var _whooshed := false
var _press_ms := 0               # when attack was last pressed (Time ticks)
var _charge_t := 0.0             # s in the charge phase
var _charge_k := 0.0             # this strike's charge (0 none .. 1 full)
var _full_said := false
var _charge_step := 0.0         # step time spent charging (contact comes that much later)
var _strike_from: Array = []     # a charged strike starts from the drawn-back pose
var _broken := false             # a charge let go off the beat: the combo ends after this strike


func setup(p: Player, vm: Viewmodel) -> void:
	player = p
	viewmodel = vm
	kills = KillBlows.new(self)
	_last_head = _head()
	_take_up(Game.take_kept("melee"))


var _last_head := ""             # the head the live string belongs to (head_changed)

## The equipped weapon head changed (called on every stat recalculation; only a new head acts).
## Drayton, Dec 15 2026: a head swap ends the string like a normal finish, so streak, count, primed
## moves, counters and buffered input are lost, and the next swing is the new head's step 1. The HUD
## keeps the last string up until a new one lands. Reason: the step index and hit data
## of one head mean nothing to another (a sickle's step 4 counted as a finished mace loop).
func head_changed() -> void:
	var h := _head()
	if h == _last_head:
		return
	_last_head = h
	lose_combo()
	armed = false
	_opener = false
	_counter_pending = false
	_counter_t = -1.0
	step_i = 0
	streak = 0
	_quality = 0.0
	_specials.clear()
	_end_now()
	player.get_tree().call_group("HUD", "beat_hit", 0, false)


func _head() -> String:
	return String(Game.equipped.head.type)


func _moveset() -> Dictionary:
	return WeaponMovesets.MOVESETS.get(_head(), {})


func _chain() -> Array:
	return _moveset().get("chain", [])


func handles_current() -> bool:
	return not _chain().is_empty()


func is_busy() -> bool:
	return phase != ""


func move_mult() -> float:
	if phase == "charge":
		return CHARGE_MOVE
	return ATTACK_MOVE if phase in ["wind", "active", "glance"] else 1.0


## The chain can go on from this step: not its last step, or a timed finisher, after which a click or a move on
## the beat starts the swings over without ending the string (trial, Drayton, Dec 24 2026: "after the finisher, you
## could do another timed click to keep the combo going"; it took a move, and that forced a dodge with nothing to dodge).
func _can_chain() -> bool:
	if _broken:
		return false
	return not _is_last() or _perfect


func _is_last() -> bool:
	return step_i + 1 >= _chain().size()


## Attack pressed.
func press() -> void:
	_press_ms = Time.get_ticks_msec()
	if deaf > 0.0:
		return
	_give_word()
	if _guard_lock > 0.0 and not armed:
		return                                       # a guard-cancelled swing hasn't run its time yet
	if _guard_restart and phase == "" and not armed and _spell_time <= 0.0:
		_guard_restart = false
		if handles_current():
			_new_chain(true)                         # like a miss restart: never sooner than a timed hit
		return
	if _spell_time > 0.0 and not armed:
		if _buffered:
			return
		if _spell_next > 0 and phase not in ["", "glance"] and not _can_chain():
			_spell_next = 0
		if _spell_next == 0 and phase != "":
			_spell_swing_queued = not _buffered
			return
		_prime(_spell_ctx, _spell_next)
		_armed_true = _spell_true and _spell_next > 0
		_opener = _spell_next == 0
		_clear_spell_window()
	if armed:
		if phase == "":
			_fire_armed()
		elif not _buffered:
			_buffered = true                         # still striking: fire as soon as the strike ends
			_perfect_next = true
			_true_next = _armed_true
			_sure_next = _armed_sure
			_move_chain = true
			_next_ctx = _armed_pick()
		return
	if phase == "":
		if handles_current():
			_new_chain()
	elif not _buffered:
		# A mistimed click breaks the chain for good this swing (no fishing for the beat). A near
		# miss (or a late click) is kept: the combo restarts at step 1 (sloppy: no hold, streak
		# lost) MISS_DELAY after the next swing could start. A click well before that is dropped;
		# click again nearer the cue to get the restart.
		if _missed or not _on_the_beat() and not player.skill_fx.steady(self):
			if not _missed:
				player.get_tree().call_group("HUD", "beat_miss", -beat_in())   # how early (-) or late (+)
				Sfx.play("combo_miss")
			_missed = true
			if beat_in() <= CLICK_EARLY + NEAR_MISS:
				_buffered = true
				_perfect_next = false
			return
		_perfect_next = true
		_off_next = -beat_in()
		_true_next = _is_true(_off_next)
		player.get_tree().call_group("HUD", "beat_ok")     # ends a run of misses (timing hint)
		if _can_chain():
			Sfx.play("combo_on_beat", _cue_vol())    # heard as you click
		_next_ctx = _special()
		_buffered = true


## An enemy that glows as you click dies to the hit that click gives, whatever happens to its damage on the way: a click
## off the beat, the combo lost, an exposure running out (Drayton, Dec 24 2026: "now a glowing enemy guarantees the next
## hit kills no matter what right?").
func _give_word() -> void:
	for n in player.get_tree().get_nodes_in_group("Enemy"):
		var e := n as Enemy
		if e and not e.is_dead and e.looks and e.looks.glowing():
			_word[e.get_instance_id()] = WORD_TIME


func promised(e: Enemy) -> bool:
	return _word.has(e.get_instance_id())


## `mult`, or as much more as it takes to keep the word given, or to kill what a skill lets die sooner (KillBlows.sooner).
func _keep_word(e: Enemy, mult: float, crit: bool) -> float:
	if not promised(e) and KillBlows.sooner(e) == "":
		return mult
	var does := e.damage_from(player.melee_worth(e, mult, crit))
	var needs := e.health_component.health * 1.01 + 0.01
	return mult * needs / does if does > 0.0 and does < needs else mult


func _current_speed() -> float:
	var base := float(ItemDB.HEADS[_head()].speed)
	var snare := 1.0 - Player.SNARE_SWING * player.snare_k() if player else 1.0   # caught in a net: slower swings
	return maxf(float(Game.stats.attack_speed) / maxf(base, 0.1), 0.1) * _tempo() * snare * Reflections.pace()


func _tempo() -> float:
	return float(_moveset().get("tempo", TEMPO))


## The combo's beat (step time): the weapon's average natural gap from one hit to the next
## (rest of the strike, follow-through, next wind-up, next strike up to contact), at least BEAT_MIN.
func _beat_len() -> float:
	var head := _head()
	if _beat_cache.has(head):
		return _beat_cache[head]
	var c := _chain()
	var total := 0.0
	for i in c.size():
		var a: Dictionary = c[i]
		var b: Dictionary = c[(i + 1) % c.size()]
		total += (1.0 - WHIFF_AT) * float(a.active) + float(a.follow) + float(b.wind) + WHIFF_AT * float(b.active)
	var beat := maxf(total / maxf(c.size(), 1), BEAT_MIN * _tempo())
	if _moveset().has("beat"):
		beat = float(_moveset().beat) * _tempo()     # the weapon's own beat (seconds -> step time)
	_beat_cache[head] = beat
	return beat


## The special version of a step that what you're doing calls for ("dash", "slide", "air",
## "down"), or "" for the plain chain step.
func _special() -> String:
	var ctx: String = player.attack_context()
	var special := _move_special(ctx)
	return special if _moveset().has(_weapon_move(special)) else ""


## Starts a chain at step 1 (its special version if you're dashing, sliding or airborne).
func _new_chain(sloppy: bool = false) -> void:
	_sloppy = sloppy
	_held = Input.is_action_pressed("attack")
	_ctx = _special()
	step_i = 0
	_perfect_next = false
	_move_chain = false
	armed = false
	_specials.clear()
	_start_step()


var spell_move := ""              # the move whose scroll the last spell came from (Enemy.hit_with)


func spell_cast(kind: String) -> Dictionary:
	if Game.player_class != "arcanist" or not handles_current():
		return {"string": 0, "mult": 1.0}
	var slot := primed_spell_slot()
	if armed:
		_spell_next = _armed_step
		_armed_spell_slot = ""
		# Spending a movement scroll leaves any earned counter available for the weapon.
		if not _counter_pending:
			armed = false
			_opener = false
	elif _spell_time <= 0.0:
		_spell_true = phase not in ["", "glance"] and _is_true(-beat_in())
		_spell_next = step_i + 1 if phase not in ["", "glance"] and not _missed and _can_chain() else 0
	if _spell_next == 0 and phase == "" and not armed and not _spell_opened_string:
		_open_spell_string()
	if not slot.is_empty():
		_spell_socket = slot
	elif _spell_time <= 0.0:
		_spell_socket = ""                           # no movement behind this cast: Arcane Bolt, and so are its repeats
	var from_slot = ItemDB.MOVEMENT_SCROLL_SLOTS.find_key(slot)
	spell_move = String(from_slot) if from_slot != null else ""
	_spell_ctx = _move_special(kind) if kind in ["blink", "ward"] else ""
	_spell_time = _spell_arm()
	var mult := 1.0
	if _spell_next > 0 or running():
		mult = _climb()
	if _spell_next > 0 or streak > 0:
		mult *= 1.0 + _aff("c_weave") / 100.0         # the Weave affix: spells during a weapon string
	cast.emit(_string_serial if _spell_next > 0 else 0)
	return {"string": _string_serial if _spell_next > 0 or _spell_opened_string or running() else 0, "mult": mult}


func _clear_spell_window() -> void:
	_spell_time = 0.0
	_spell_swing_queued = false


func primed_spell_slot() -> String:
	return _armed_spell_slot if armed and not _buffered else ""


## The movement whose scroll a cast fires: the one primed, or while the cast countdown runs, the one the last cast came
## from. "" is Arcane Bolt, always, without a movement (Drayton, Dec 29 2026).
func staff_spell_route() -> String:
	var slot := primed_spell_slot()
	if not slot.is_empty():
		return slot
	return _spell_socket if _spell_time > 0.0 else ""


func spell_landed(string_id: int, damage: float) -> void:
	if damage > 0.0 and player.alive:
		refill()
	_tally(string_id, damage)


func _tally(string_id: int, damage: float) -> void:
	if string_id != 0 and string_id == _string_serial and player.alive:
		_add_score(damage)


## The string a status applied right now belongs to (0: no string going). Its damage-over-time
## ticks count toward that string's score while it is still the current one (EnemyStatus).
func status_string() -> int:
	return _string_serial if (phase != "" or armed or _string_hits > 0 or running()) else 0


## The combo count while a string is going, else 0 (`combo` keeps the last string's), with the swing under way.
func live_count() -> int:
	if phase == "" and not armed and _spell_time <= 0.0 and not running():
		return 0
	return combo + (_links if phase != "" and not _counted else 0)


func _clear_count() -> void:
	combo = 0
	flawless_count = 0
	_spent = false
	_string_hits = 0
	_milestones = 0
	_finishers = 0
	kills.clear()


## The combo timer (a trial, Drayton, Dec 28 2026; Game.combo_timer, F1 Player tab). A combo is no longer tied to the swings:
## it lives as long as its timer, which every hit fills, and the bigger the combo the longer it is ("combo building up a
## timer is really nice [...] the movement incentive to the next room is just to beat the timer"). Swings that miss and clicks off the
## beat add nothing and don't end it; losing health does. A swing begun in time still counts if it lands.
const TIMER_BASE := 5.0          # s
const TIMER_STEP := 0.5          # s more for each combo...
const TIMER_MAX := 15.0          # ...up to this
const TIMER_FLAWLESS := 1.0      # s more for each Flawless hit in the combo, on top of that...
const TIMER_FLAWLESS_MAX := 5.0  # ...up to this (Drayton, Dec 29 2026: what a Flawless hit gives)
var time_left := 0.0
var _running := false
var _streak_add := 0             # what this swing added to the streak: taken back if it hits nothing
var _carried := false            # a swing from rest that goes on with the combo: it hits with the combo's multiplier

func running() -> bool:
	return _running and Game.combo_timer


func timer_full() -> float:
	return (minf(TIMER_BASE + TIMER_STEP * combo, TIMER_MAX) + minf(TIMER_FLAWLESS * flawless_count, TIMER_FLAWLESS_MAX)) \
			* (0.5 if Game.curse("impatient") else 1.0)


func refill() -> void:
	if running():
		time_left = timer_full()


## The timer ran out, you were hit, or you changed weapon head: count and multiplier are gone.
func lose_combo() -> void:
	if not _running:
		return
	_running = false
	time_left = 0.0
	_string_serial += 1
	streak = 0
	_streak_add = 0
	_quality = 0.0
	_carried = false
	string_damage = 0.0
	_specials.clear()
	_clear_count()
	player.get_tree().call_group("HUD", "combo_string_start")
	player.get_tree().call_group("HUD", "beat_hit", 0, false)


## An enemy's hit cost you health (not a fall or a hit your shield blocked: Player.on_damage).
func hurt() -> void:
	if not running():
		return
	if player.skill_fx.steady_hit(self):
		_halve()
	else:
		lose_combo()


## Steady Hands took the hit: half the count (rounded up) and half of what the multiplier climbed by are left, and no more
## time than that count's timer. The swing under way keeps what it would add; the score and the Flawless count stay.
func _halve() -> void:
	combo = (combo + 1) / 2
	var coming := 0 if _counted else _streak_add
	streak = (streak - coming + 1) / 2 + coming
	_quality *= 0.5
	_milestones = combo / _milestone_every()
	_step_mile = (combo + _links) / _milestone_every() > _milestones
	time_left = minf(time_left, timer_full())
	_alive_n = combo                                 # (a lower count, but not a lost combo: _watch_alive)
	_tick_streak = mini(_tick_streak, streak)        # (the ticks go on climbing)
	player.get_tree().call_group("HUD", "combo_halved", combo, _climb())


## The combo for the next floor (Game.next_floor), and taking it up there with a full timer.
const KEPT := ["combo", "streak", "_quality", "string_damage", "_milestones", "_finishers", "_string_serial", "_string_hits", "_tick_n", "_tick_streak", "_tick_serial", "flawless_count"]

func keep() -> Dictionary:
	var out := {"skills": player.skill_fx.keep()}
	for k: String in KEPT:
		out[k] = get(k)
	return out


func _take_up(kept: Dictionary) -> void:
	if kept.is_empty():
		return
	for k: String in KEPT:
		set(k, kept[k])
	player.skill_fx.take_up(kept.skills)
	_running = true
	time_left = timer_full()


func _run_timer(delta: float) -> void:
	if not _running:
		return
	if Game.curse("timeless"):
		time_left = timer_full()
	else:
		time_left = maxf(time_left - delta, 0.0)
	if not Game.combo_timer or time_left <= 0.0 and phase not in ["wind", "charge", "active"]:
		lose_combo()


## Whether the combo on the screen is alive: it has landed a hit and can still go on (a click, a move, a dodge or a perfect
## block would carry it). The crosshair's lit circle and the lit score panel show it (Drayton, Dec 27 2026). The moment it is
## lost the HUD hears `combo_over` with the count it had. _spent: that count is over, until a new combo clears it.
var alive := false
var _alive_n := 0
var _spent := false

func _goes_on() -> bool:
	if _spell_time > 0.0:
		return _spell_next > 0 or phase == "" and not armed
	if armed:
		return not _opener
	if phase == "":
		return _guard_wait > 0.0 and _guard_next > 0
	return not _missed and _can_chain()


func _watch_alive() -> void:
	var now := running() if Game.combo_timer else combo > 0 and not _spent and _goes_on()
	if alive and (not now or combo < _alive_n):       # (a lower count: lost and begun again between two looks)
		_spent = combo > 0 and not now
		player.get_tree().call_group("HUD", "combo_over", _alive_n)
	alive = now
	_alive_n = combo if now else 0


func _milestone_every() -> int:
	return MILESTONE_VOICE if Game.perk("full_voice") else MILESTONE


## The count goes up by `n`; past a milestone it says so and sets off what hangs on it.
func _add_count(n: int) -> void:
	var every := _milestone_every()
	var was := combo / every
	combo += n
	Game.note_string(string_damage, combo)           # (a hit scores before it counts)
	if Game.combo_timer and combo > 0:
		_running = true
		time_left = timer_full()
	if combo / every > was:
		_milestone(combo / every * every)


func _milestone(n: int) -> void:
	_milestones += 1
	player.skill_fx.on_milestone(self)
	if _aff("c_encore_mend") > 0.0:
		player.health_component.heal(_aff("c_encore_mend"))
	if _aff("c_circle") > 0.0:
		player.skill_fx.give_stamina(_aff("c_circle"))
	player.get_tree().call_group("HUD", "milestone", n, _milestones)
	if Game.music_v2:
		Sfx.director.milestone()
	# a gentle push outward (FOV), not a shake: the old shake and edge flash felt like being hit
	player._fov_kick = maxf(player._fov_kick, 5.0)


func status_landed(string_id: int, damage: float) -> void:
	_tally(string_id, damage)                        # (damage over time doesn't fill the timer)


## Keep weapon step one available for the first swing after a spell opener.
func _open_spell_string() -> void:
	step_i = -1
	_speed = _current_speed()
	_spell_opened_string = true
	_spell_socket = ""
	_missed = false
	_counter_pending = false
	_counter_t = -1.0
	if running():
		return                                       # it goes on with the combo you have
	_string_serial += 1
	_clear_count()
	_string_counter = false
	_quality = 0.0
	streak = 0
	string_damage = 0.0
	_specials.clear()
	player.get_tree().call_group("HUD", "combo_string_start")


## A combo affix's total from the gear worn (ItemDB.COMBO_AFFIXES), 0 without it.
func _aff(id: String) -> float:
	return float(Game.stats.get("combo", {}).get(id, 0.0))


## The running multiplier a string has earned: its links and clean hits, then what gear and the tree add for milestones.
func _climb() -> float:
	var n := streak + _quality
	if Game.perk("standing_ovation"):
		n += maxi(live_count() - OVATION, 0)
	return _eased(streak_mult(n)) * (1.0 + _aff("c_encore") / 100.0 * _milestones)


## With the combo timer combos last, so past EASE_FROM the multiplier climbs slower, up to MULT_MAX (Standing Ovation: MULT_OVATION).
const EASE_FROM := 2.5
const EASE := 0.33
const MULT_MAX := 4.0
const MULT_OVATION := 5.0
const MULT_NO_CEILING := 6.0      # (a cursed weapon head: Curses)
func _eased(m: float) -> float:
	if not Game.combo_timer or m <= EASE_FROM:
		return m
	if Game.curse("no_ceiling"):
		return minf(EASE_FROM + (m - EASE_FROM) * EASE * 2.0, MULT_NO_CEILING)
	return minf(EASE_FROM + (m - EASE_FROM) * EASE, MULT_OVATION if Game.perk("standing_ovation") else MULT_MAX)


func _arm_time() -> float:
	return (COUNTER_ARM if _counter_pending else ARM_TIME) + minf(_aff("c_prime"), ARM_BONUS_MAX)


func _spell_arm() -> float:
	return SPELL_ARM + _aff("c_link")


func _dodge_time() -> float:
	return DODGE_TIME + _aff("c_dodge") + (0.1 if _last_move == "slide" and Game.perk("low_profile") else 0.0)


## Extra damage from combo affixes on this step's hit (finisher, timing, its special, grade,
## counter); multiplies the hit on top of `_beat_mult`.
func _affix_mult() -> float:
	var m := 1.0
	if _perfect:
		m *= 1.0 + _aff("c_beat") / 100.0
	if _finisher:
		m *= 1.0 + (_aff("c_finisher") * 0.5 + _aff("c_variety") * 6.0 * _specials.size()) / 100.0
	match _ctx:
		"dash": m *= 1.0 + _aff("c_dash") / 100.0
		"air", "down": m *= 1.0 + _aff("c_jump") / 100.0
		"slide": m *= 1.0 + _aff("c_slide") / 100.0
		"grapple": m *= 1.0 + _aff("c_line") / 100.0
	if _ctx in MOVE_STRIKES and Game.curse("predator"):
		m *= 1.5
	if _step_counter:
		m *= 1.0 + (_aff("c_counter") + (_aff("c_shield") if _step_counter_kind == "block" else 0.0)) / 100.0
	return m * player.skill_fx.step_mult(self)


## Damage multiplier for timing: the running streak's, times this step's one-hit bonus.
func _beat_mult() -> float:
	return _run_mult() * _bonus_mult()


## This step answers something: a dodge or perfect block primed it, or a grapple that caught (the Grappler's own way in). Only these
## count the move as a link of its own and give stamina back; any other movement strike is one link, like a plain hit.
func _earned() -> bool:
	return _step_counter or _ctx == "grapple"


## The links this step adds besides its own: what it answers, the dodges chained onto its counter, and what skills add. The kill glow
## asks the same (_suppose_next), so what it says is what the hit does.
const MOVE_STRIKES := ["dash", "air", "down", "slide"]

func _move_links() -> int:
	var n := 1 if _earned() else 0
	if _ctx in MOVE_STRIKES and Game.curse("quickening"):
		n += 1
	if _ctx == "dash" and Game.perk("blade_rush"):
		n += 1
	if _step_counter:
		n += _chain_dodges
	if (_step_counter_kind == "block" and Game.perk("unbroken_line")) or (_ctx == "grapple" and Game.perk("anchor_point")):
		n += 1
	return n


## What the way you struck is worth: standing your ground on the beat hits hardest, a move that dodged nothing hits lighter.
func _role_mult() -> float:
	var k := _finish_share() if _perfect and Game.kill_blows else 1.0
	if _earned():
		return k
	if _ctx != "":
		return FREE_MOVE_DMG * k
	return PLANTED_DMG * k if _perfect else 1.0


## With killing blows the last swing has no bonus of its own: what it was worth is spread over every timed hit.
func _finish_share() -> float:
	var all := 0.0
	for s: Dictionary in _chain():
		all += float(s.dmg)
	return 1.0 + (FINISHER_DMG - 1.0) * float(_chain()[-1].dmg) / all


## The string's running multiplier (streak, grades, milestone bonuses): it only climbs while the string
## lasts, so it's the number the HUD shows (Drayton: the shown multiplier dipped mid-combo when
## it included the finisher and counter bonuses, which apply to one hit only).
func _run_mult() -> float:
	if not _perfect and not _carried:
		return 1.0
	return _climb()


## This step's one-hit bonus on top of the running multiplier: a finisher's, a dodge counter's.
## The HUD shows it apart, as "+N%".
func _bonus_mult() -> float:
	if not _perfect:
		return 1.0
	var m := 1.0
	if _finisher:
		m *= FINISHER_DMG * (1.0 + VARIETY_BONUS * _specials.size())
	if _step_counter and _step_counter_kind != "block":
		m *= COUNTER_DMG                             # a dodge counter hits harder (Drayton)
	return m


## This step always crits on it.
func _sure_crit(e: Enemy) -> bool:
	if Game.curse("dull"):
		return false
	var open := e.exposed_here()
	return open and _step.get("weakspot", false) or open and Game.has_prop("true_verdict") \
			or _finisher and e.status.chilled() and Game.has_prop("shatterpoint") \
			or _finisher and open and Game.perk("executioner")


## What your next hit on `e` would do, before its own armour (Enemy.damage_from): the swing under way until it lands, then
## the one a click would start now: the timed next one while you can still click in time, what is primed while the
## ring is blue (so a dash can take a kill away again), else a first swing. For a clean hit: a Glance, or being the
## second one struck, can't save an enemy this says will die . Crits are known ahead (_luck).
func next_blow(e: Enemy) -> float:
	if not handles_current():
		return 0.0
	var was := [_step, _ctx, _perfect, _finisher, _step_counter, _step_counter_kind, _specials, streak, step_i, _looped, _step_grade, _carried, grapple_speed]
	var under_way := phase in ["wind", "charge", "active"] and not _step_hit
	if not under_way:
		_suppose_next()
	_step_grade = 1
	var k := float(_step.dmg) * _beat_mult() * _role_mult() * _affix_mult() * player.skill_fx.target_mult(self, e, false)
	if under_way:
		k *= lerpf(1.0, CHARGE_DMG, _charge_k)
	var dmg := player.melee_worth(e, k, _sure_crit(e) or (_luck if under_way else _luck_next) < player.crit_chance(e))
	_step = was[0]
	_ctx = was[1]
	_perfect = was[2]
	_finisher = was[3]
	_step_counter = was[4]
	_step_counter_kind = was[5]
	_specials = was[6]
	streak = was[7]
	step_i = was[8]
	_looped = was[9]
	_step_grade = was[10]
	_carried = was[11]
	grapple_speed = was[12]
	if KillBlows.sooner(e) != "":
		var does := e.damage_from(dmg)
		var needs := e.health_component.health * 1.01 + 0.01
		if does > 0.0 and does < needs:
			dmg *= needs / does
	return dmg


## The enemy your next swing would meet: the nearest one your aim passes through, in reach (and a surge more while the ring is blue).
func aimed_at() -> Enemy:
	if _aim_frame == Engine.get_physics_frames():
		return _aim_was if is_instance_valid(_aim_was) else null
	_aim_frame = Engine.get_physics_frames()
	_aim_was = null
	var eye: Vector3 = player.camera.global_position
	var look := -_aim_basis().z
	var best := float(Game.stats.reach) + (float(SURGE.dash) if armed else 0.0) + AIM_SLACK
	for n in player.get_tree().get_nodes_in_group("Enemy"):
		var e := n as Enemy
		if e == null or e.is_dead or e.collision_layer == 0:
			continue
		var b := _body_at(e, eye)
		var to: Vector3 = (b[0] as Vector3) + Vector3.UP * float(b[2]) * 0.5 - eye
		var along := to.dot(look)
		var off := to - look * along
		var d := to.length() - float(b[1])
		if along > 0.0 and d < best and Vector2(off.x, off.z).length() < float(b[1]) + AIM_SLACK and absf(off.y) < float(b[2]) * 0.5 + AIM_SLACK:
			best = d
			_aim_was = e
	return _aim_was


## Sets this step's numbers as _start_step would for a click now (next_blow puts them back).
func _suppose_next() -> void:
	var timed := false
	var next := 0
	var ctx := ""
	if armed:
		timed = not _opener
		next = _armed_step
		ctx = _armed_pick()
	elif _spell_time > 0.0:
		timed = _spell_next > 0
		next = _spell_next
	elif _buffered:
		timed = _perfect_next
		next = step_i + 1 if timed else 0
		ctx = _next_ctx
	elif phase in ["active", "follow", "hold", "ret"] and _can_chain() and not _missed and beat_in() > -CLICK_LATE:
		timed = true
		next = step_i + 1
	_ctx = ctx
	grapple_speed = player.velocity.length() if ctx == "grapple" else 0.0
	_perfect = timed
	_looped = next >= _chain().size()
	step_i = next % _chain().size()
	_step_counter = armed and _counter_pending
	_step_counter_kind = _counter_kind if _step_counter else ""
	_specials = _specials.duplicate()
	var move := _weapon_move(ctx) if ctx != "" else ""
	if move != "" and _moveset().has(move):
		_step = _moveset()[move]
		_specials[move] = true
	else:
		_step = _chain()[step_i]
	_carried = running() and not timed
	streak = streak + 1 + _move_links() if timed or _carried else 0
	_finisher = timed and _is_last() and not Game.kill_blows


## A one-hit bonus multiplier as the HUD writes it: x1.25 -> "+25%".
static func bonus_text(bonus: float) -> String:
	return "+%d%%" % roundi((bonus - 1.0) * 100.0)


## Damage multiplier for a streak of timed hits: PERFECT_DMG, then rising STREAK_STEP a hit,
## so longer strings keep paying more.
static func streak_mult(n: float) -> float:
	if n <= 0.0:
		return 1.0
	if n <= 1.0:
		return lerpf(1.0, float(PERFECT_DMG[0]), n)
	if n <= PERFECT_DMG.size():
		var i := int(floor(n)) - 1
		var f: float = n - floor(n)
		return lerpf(float(PERFECT_DMG[i]), float(PERFECT_DMG[mini(i + 1, PERFECT_DMG.size() - 1)]), f)
	return float(PERFECT_DMG[-1]) + STREAK_STEP * (n - PERFECT_DMG.size())


## True if the next step of the chain would be its last (so timing it makes a finisher).
func finisher_next() -> bool:
	return not Game.kill_blows and step_i + 2 == _chain().size()


## For the crosshair's ring. mode: "approach" (k 0->1, lands on contact, same speed every
## swing), "glow" (k 1->0: click window left), "move" (follow-through: a dash/jump/slide still
## counts), "armed" (k 1->0: primed time left; "spell": the Arcanist's cast countdown; "kept": a boss's
## attack chain is holding it, so it isn't running out), "not_yet" (a click now is a mistake), or ""
## (nothing to show).
func ring_state() -> Dictionary:
	if armed and _move_chain or _spell_time > 0.0 and _spell_swing_queued:
		return {"mode": ""}                          # your click is in, waiting for the swing to end: nothing left to ask for
	if _spell_time > 0.0:
		return {"mode": "armed", "k": _spell_time / _spell_arm(), "spell": true}   # drawn in Arcane Bolt violet
	if not_yet > 0.0:
		return {"mode": "not_yet"}
	if _cued_for > 0.0 and phase == "":
		if _cue_left > 0.0:
			return {"mode": "approach", "k": clampf(1.0 - _cue_left / APPROACH, 0.0, 1.0)}
		return {"mode": "glow", "k": clampf(1.0 + _cue_left / maxf(_cue_window, 0.01), 0.0, 1.0)}
	if armed:
		if _kept > 0.0:
			return {"mode": "armed", "k": 1.0, "kept": true}
		return {"mode": "armed", "k": clampf(1.0 - _armed_t / _arm_time(), 0.0, 1.0)}
	if phase == "wind" and _moveset().get("charge", false) and Input.is_action_pressed("attack") \
			and _held_s() >= CHARGE_TAP:
		return {"mode": ""}                          # holding into a charge: only the charge ring closes
	if phase == "charge":
		if _held_s() < CHARGE_TAP:
			return {"mode": ""}
		return {"mode": "charge", "k": _charge_t / CHARGE_TIME, "late": _charge_t > CHARGE_TIME + CLICK_LATE}
	if phase in ["", "glance", "ret"] or _buffered or not _can_chain() or _step.is_empty():
		return {"mode": ""}
	var d := -beat_in()                                          # real seconds from the cue
	if d < 0.0:
		var k := 1.0 + d / APPROACH
		return {"mode": "approach", "k": k} if k > 0.0 else {"mode": ""}
	if _on_the_beat():
		return {"mode": "glow", "k": clampf(1.0 - d / CLICK_LATE, 0.0, 1.0)}
	if _move_on_beat():
		return {"mode": "move"}
	return {"mode": ""}


## The click cue is the moment the weapon has finished crossing the screen (end of the strike).
## A click counts from a moment before it to a moment after; the next swing still waits out the
## follow-through, and its hit lands on the steady beat (the wind-up stretches to fit).
func _on_the_beat() -> bool:
	if phase in ["", "glance"]:
		return false
	var d := -beat_in()
	return d >= -CLICK_EARLY and d <= CLICK_LATE


## A click this far off the cue (s) is dead on.
func _is_true(off: float) -> bool:
	return off >= -TRUE_EARLY and off <= TRUE_LATE


## The grade of the strike that just landed, `spacing` its best one by distance and arc alone, and the count of Flawless ones this combo.
func _judge(spacing: int) -> int:
	if not Game.flawless_timing:
		return spacing
	var out := 2 if _sure else (mini(spacing, 1) if not _true else spacing)
	if out == 2:
		flawless_count += 1
	return out


## What kept the strike that just landed from being Flawless, for its lesson: "" (nothing), "rest" (it had no click to time), "early", "late", "near", "far".
func flaw() -> String:
	if _step_grade == 2:
		return ""
	if not _perfect:
		return "rest"
	if not _true:
		return "early" if _off < 0.0 else "late"
	return "near" if _flaw_near else "far"

var _flaw_near := false


## Real seconds until the click cue (negative once it has passed).
func beat_in() -> float:
	var cue := _wind_len + _charge_step + float(_step.active)
	return (cue - _clock) / maxf(_speed, 0.001)


## A dash/jump/slide counts from just before contact, through the follow-through, a moment into the hold.
func _move_on_beat() -> bool:
	if phase == "hold":
		return _t <= MOVE_HOLD * _speed
	if phase not in ["wind", "active", "follow"]:
		return false
	return _clock - _contact >= -MOVE_EARLY * _speed


## When (step time) the blade will reach a target: the first point along the strike's path that
## touches an enemy in reach. Nothing in the way: WHIFF_AT through the strike.
func _predict_contact() -> float:
	var active := float(_step.active)
	var eye: Vector3 = player.camera.global_position
	var cam_pitch := float(player.camera.rotation.x)
	var width := float(_shape.width)
	var u_from := clampf(_t / active, 0.0, 1.0) if phase == "active" else 0.0
	var enemies: Array = []
	for node in get_tree().get_nodes_in_group("Enemy"):
		var e := node as Enemy
		if e != null and not e.is_dead:
			enemies.append(e)
	var prev: Vector2 = _shape.from
	var tracked := _tracked()
	if tracked:
		prev = viewmodel.track_view(_shape.track3d, _trk("cock", TRACK_COCK), _trk_point())
	for i in range(1, PREDICT_SAMPLES + 1):
		var u := float(i) / PREDICT_SAMPLES
		var k := _strike_k(u)
		var p: Vector2 = (_shape.from as Vector2).lerp(_shape.to, k)
		if tracked:
			var tu := _track_u("active", u * active)
			p = viewmodel.track_view(_shape.track3d, tu, _trk_point())
			if tu < _trk("hit", TRACK_HIT):
				prev = p
				continue
		elif k < HIT_FROM:
			continue
		if u >= u_from:
			var reach := _reach_now(k)
			for e in enemies:
				var box := _view_box(e, eye, cam_pitch, reach)
				if box.size != Vector2.ZERO and _touches(prev, p, box, width):
					return _wind_len + _charge_step + _last_pass(u) * active
		prev = p
	return _wind_len + _charge_step + _last_pass(WHIFF_AT / _passes()) * active


## Multi-pass strikes (rehit: the scissor goes across and back) hit the same spot once per
## pass; the beat is the LAST pass, so you respond to the end of the attack. u: a point in the
## strike (0..1) -> the same angle in the last pass.
func _last_pass(u: float) -> float:
	if not _shape.has("rehit"):
		return u
	var pass_len := 1.0 / _passes()
	return u + floorf((1.0 - u) / pass_len + 0.0001) * pass_len


func _passes() -> int:
	if not _shape.has("rehit"):
		return 1
	var span := absf((_shape.to as Vector2).x - (_shape.from as Vector2).x)
	return maxi(int(round(span / float(_shape.rehit))), 1)


func _touches(a: Vector2, b: Vector2, box: Rect2, width: float) -> bool:
	if _seg_rect_dist(a, b, box) <= width:
		return true
	# spins go past +-180 degrees: check the enemy one turn either way too
	return _is_spin() and (_seg_rect_dist(a, b, Rect2(box.position + Vector2(360, 0), box.size)) <= width \
		or _seg_rect_dist(a, b, Rect2(box.position - Vector2(360, 0), box.size)) <= width)


## A dash ("dash"), jump ("jump") or slide ("slide") started. On the beat it is the timed input:
## the next step comes out as that move's special version as soon as the strike ends. Off the
## beat it ends the combo if the step is recovering (a strike can't be cut), unless a timed
## click is already queued.
func movement(kind: String) -> void:
	move_origin = player.global_position
	_last_move = kind
	_last_move_ago = 0.0
	if armed:
		_refill(kind)
		return
	if phase == "glance":
		return
	if phase in ["follow", "hold", "ret"] and not _can_chain():
		return       # after a string's last step the move is just a move until the weapon is back at
		             # rest (as for clicks): only a timed finisher flows on into more of the string
	var ctx := _move_special(kind)
	var spell_slot := _spell_slot_of(kind)
	var can_prime := ctx != "" or spell_slot != ""
	if _spell_time > 0.0 and can_prime and not _buffered and not _spell_swing_queued:
		_prime(ctx, _spell_next, spell_slot)
		_armed_true = _spell_true and _spell_next > 0
		_moved = kind
		_opener = _spell_next == 0
		_clear_spell_window()
		player.skill_fx.on_beat_move(kind)
		return
	var queued := _buffered and _perfect_next
	if not can_prime:
		# this move's strike isn't learned yet: no priming, no opener. Moving during recovery
		# still ends the combo, as off the beat
		if phase == "charge" or phase in ["follow", "hold", "ret"] and not queued:
			if phase != "charge" and _threat_soon():
				_dodge_wait = DODGE_WAIT             # maybe a dodge: a counter would carry the string on
			else:
				cancel()
		return
	if phase == "charge":
		cancel()                                     # backing out of a charge: the move opens a combo
	if phase != "" and _can_chain() and _move_on_beat() and not (_buffered and not _perfect_next):
		var on_cue := _is_true(-beat_in())
		_prime(ctx, step_i + 1, spell_slot)          # moved on your own beat
		_armed_true = on_cue
		_moved = kind
		player.skill_fx.on_beat_move(kind)
		player.get_tree().call_group("HUD", "beat_ok")
		Sfx.play("combo_on_beat", _cue_vol())  # the same confirm as a timed click
		return
	if phase in ["follow", "hold", "ret"] and not queued:
		if _threat_soon():
			_dodge_wait = DODGE_WAIT                 # maybe a dodge: a counter would carry the string on
			return
		cancel()
	if phase == "":
		# no combo going (or it just ended): the move opens one. The ring lights, and a click
		# in time fires its special as step 1, untimed (no stamina back, no streak)
		_prime(ctx, 0, spell_slot)
		_moved = kind
		_opener = true
		_specials.clear()


## The scroll socket a movement picks ("" = none).
func _spell_slot_of(kind: String) -> String:
	return kind if Game.player_class == "arcanist" and Game.stats.staff and kind in ItemDB.MOVEMENT_SCROLL_SLOTS else ""


## Another movement ability while one is primed (Drayton, Dec 24 2026: "if you used another it would refill the circle,
## prime the associated movement attack over the original, and be chainable into more movements"), for as long as
## you like, but never the same one twice in a row. Silent: a knock here tapped on every move while just running about
## (Drayton, Dec 27 2026: "every movement has a tapping sound with it now [...] and it feels weird").
func _refill(kind: String) -> void:
	if _move_chain or _moved == kind:
		return
	var ctx := _move_special(kind)
	var slot := _spell_slot_of(kind)
	if ctx == "" and slot == "":
		return
	_moved = kind
	_swapped = true
	_armed_ctx = ctx if _moveset().has(_weapon_move(ctx)) else ""
	_armed_spell_slot = slot
	_armed_t = 0.0


## The shield went up mid-swing (Guardian). Cancels the swing at any point and holds the string
## for `window` (the perfect-block window).
func guard_cancel(window: float) -> bool:
	if phase not in GUARD_PHASES or _step.is_empty():
		return false
	_guard_lock = maxf(beat_in() + MISS_DELAY, 0.0)    # as a missed click: MISS_DELAY after the cue
	_guard_restart = true
	if phase in ["wind", "charge"] or phase == "active" and _hits == 0:
		_guard_next = _this_step()                   # hadn't landed yet: that step becomes the counter
	else:
		_guard_next = step_i + 1 if _can_chain() and not _missed else -1
	_guard_wait = window + 0.05
	_dodge_wait = 0.0
	armed = false
	_opener = false
	_counter_pending = false                         # (or the next plain move would be primed as a counter)
	_lower()                                         # weapon down, place and streak held
	return true


## A guard-cancelled string can be continued by a perfect-block counter.
func counter_ready() -> bool:
	return armed and _counter_pending


## A perfect block: primes a counter (the plain step, no move special).
func perfect_block() -> void:
	blocks += 1
	_met_block()
	if armed and _counter_pending:
		_armed_sure = true


func _met_block() -> void:
	if _guard_wait > 0.0:                            # blocked out of a swing: the string goes on
		_guard_wait = 0.0
		_guard_lock = 0.0
		_guard_restart = false
		if _guard_next >= 0:
			_prime("", _guard_next)
			_counter_t = 0.0
			_counter_pending = true
		else:
			_counter("", false)
		_counter_kind = "block"
		player.get_tree().call_group("HUD", "combo_counter", "block")
		return
	if not armed or _opener:
		_counter("", false)                          # the block already says PERFECT
		_counter_kind = "block"
		player.get_tree().call_group("HUD", "combo_counter", "block")


## Perfect blocks so far. An attack that wants to know whether it was met by one compares it across its blow: just_blocked() misses
## one made while a counter was already primed.
var blocks := 0


## A perfect block primed a counter this very moment (for an attack that wants to know how it was met).
func just_blocked() -> bool:
	return armed and _counter_pending and _counter_kind == "block" and _counter_t >= 0.0 and _counter_t < 0.02


## Ward Strike: Ward soaked a hit, which primes a counter as a dodge would.
func ward_counter() -> void:
	if armed and not _opener:
		return
	_counter("", false)
	_counter_kind = "ward"
	player.get_tree().call_group("HUD", "combo_counter", "ward")


## Resonant Staff: a spell cast off a movement is a link of its own in the string that's going.
func spell_link() -> void:
	if _spell_next > 0 or _spell_opened_string:
		streak += 1
		_add_count(1)


## Aegis Strike: a finisher's follow-through, when the shield is up without being held.
func finisher_recovering() -> bool:
	return _finisher and phase in ["follow", "hold", "ret"]


## The player took damage: a counter primed just now didn't dodge anything after all.
func player_hit() -> void:
	if phase == "charge":
		cancel()                                     # hit while charging: it's lost
	if armed and _counter_t >= 0.0 and _counter_t < COUNTER_SAFE:
		_disarm()
	_counter_t = -1.0


func _move_special(kind: String) -> String:
	if kind in ["blink", "ward"]:
		return kind if _moveset().has("dash") else ""
	var ctx := kind
	if kind == "jump":
		ctx = "down" if rad_to_deg(float(player.camera.rotation.x)) < Player.DOWN_ATTACK_PITCH else "air"
	return ctx


## Physical exits use the same timing and consume the same move as a contact dodge.
## Each attack checks its own shape at move_origin and at the current position.
func can_evade() -> bool:
	return _last_move in ["dash", "slide"] and _last_move_ago <= _dodge_time()

## Seconds since your last dash, slide or jump.
func move_ago() -> float:
	return _last_move_ago

func try_evade() -> bool:
	return try_dodge(["dash", "slide"])


## An enemy attack is landing on you. If your last move is one it lists and came just before,
## you dodge it: no hit, and a counter is primed. Called from Enemy.hit_player.
## `window` widens the timing for hazards you clear by being in the air (a ring you jump).
func try_dodge(dodges: Array, window: float = DODGE_TIME) -> bool:
	if window == DODGE_TIME:
		window = _dodge_time()                       # the Wide dodge affix
	if _last_move == "" or _last_move not in dodges or _last_move_ago > window:
		return false
	var ctx := _move_special(_last_move)
	_last_move_kind = _last_move
	_last_move = ""
	_dodge_wait = 0.0
	if DODGE_COUNTERS:
		var kind := _last_move_kind
		if armed and _counter_pending:
			# a chained dodge (Drayton, Dec 13 2026): already holding a counter, the next dodge
			# keeps it, restarts its window and adds a link, so two attacks in a row can both be
			# dodged without attacking in between
			_armed_t = 0.0
			_counter_t = 0.0
			_chain_dodges += 1
		elif armed and not _opener:
			_counter_pending = true                  # already primed on your own beat: it counts as a counter too
			_counter_t = 0.0
		else:
			_counter(ctx, false)                     # a dodge upgrades a plain opener to a counter
		_moved = kind
		_armed_spell_slot = _spell_slot_of(kind)     # a move that dodged still picks its scroll
		_counter_kind = kind
		_armed_sure = _last_move_ago <= window * LATE_DODGE
		player.get_tree().call_group("HUD", "combo_counter", kind)   # "Dash dodge" by the reticle
	if _last_move_kind == "dash":
		player.dash_dodged()                         # the dash is given back
	player.skill_fx.on_dodge(_last_move_kind)
	dodged.emit(_last_move_kind)
	if _last_move_kind in ["dash", "slide"] and Game.has_prop("vein_runner"):
		# Vein Runner: a dodging dash or slide siphons every enemy within LEG_RADIUS
		for o in _near(player.global_position, LEG_RADIUS, null):
			o.apply_siphon(_siphon_dps())
	return true


## A committed sequence is still coming (the Opalbuster's Rampage): a counter primed by dodging its earlier blows
## waits for the rest instead of running out between them, so all its dodges chain into one counter.
func keep_counter() -> void:
	if armed and _counter_pending:
		_armed_t = 0.0
		_kept = KEPT_FOR


## The Scarab Queen's ball is on its way back: a step primed by a move on your beat waits for it.
func keep_primed() -> void:
	if armed and not _opener:
		_armed_t = 0.0
		_kept = KEPT_FOR


## s left of the primed step being held for you (keep_counter, keep_primed: called every frame): its ring is a light
## running round instead of standing still, which looked stuck (Drayton, Dec 22 and 27 2026).
const KEPT_FOR := 0.1
var _kept := 0.0


## s in which a swing that hits nothing doesn't end the combo: the Gulping Mossback backed out from under it (AbGulp).
var spare_whiff := 0.0


## s left in which clicking now is a mistake (the Gulping Mossback has you on its tongue, AbGulp: called every frame): the ring goes
## faint and wide instead of asking for the click.
var not_yet := 0.0
## s in which clicks do nothing (its tongue has only just hit you). Taking back a swing that had begun would keep its link in the
## combo: mashing then ran the count past 100.
var deaf := 0.0


## Your ring closes on a moment that isn't your swing's: the tongue has you, and in `left` s is the time to click (AbGulp; called every
## frame). Below 0 it glows, for `window` s.
var _cue_left := 0.0
var _cue_window := 0.0
var _cued_for := 0.0
func ring_cue(left: float, window: float) -> void:
	_cue_left = left
	_cue_window = window
	_cued_for = 0.05


## The Gulping Mossback's jaws shut on you (AbGulp): the combo is over, whatever was primed.
func drop_combo() -> void:
	lose_combo()
	armed = false
	_opener = false
	_counter_pending = false
	_guard_drop()


## The string carries over to an opening somewhere else (the Scarab Queen's ball knocks it over, AbSunBall): a counter is primed
## where the string stands, as by a dodge, so the walk there doesn't end it.
func carry_counter() -> void:
	if not (armed and _counter_pending):
		_counter("", false)
	if streak > 0:
		_spent = false
	_counter_kind = "carry"


## Real seconds from one hit on the beat to the next: the beat, and the hit-stop it doesn't count.
func beat_time() -> float:
	return _beat_len() / maxf(_current_speed(), 0.05) + float(_step.get("stop", 0.0))


## s from this strike landing to when the next one does, clicked on time: the rest of this swing and the next one's wind-up as they
## are really played (3D swings run longer than their steps say: _stretched), or, when the string can't go on, the whole recovery and
## a fresh first swing. AbSunBall times the ball's return by it. LANDS_AT: how far through its strike a swing meets something flying in.
const LANDS_AT := 0.8
func next_hit_in() -> float:
	if _step.is_empty():
		return fresh_hit_in()
	var rest := float(_step.follow) + (maxf(float(_step.active) - _t, 0.0) if phase == "active" else 0.0)
	if finished_loop():
		return (rest + float(_step.hold) + float(_step.ret)) / maxf(_current_speed(), 0.05) + fresh_hit_in()
	var next: Dictionary = _swing_of((step_i + 1) % _chain().size())
	var wind := clampf(_beat_len() - rest - WHIFF_AT * float(next.active), float(next.wind) * WIND_MIN, float(next.wind) * WIND_MAX)
	return (rest + wind + LANDS_AT * float(next.active)) / maxf(_current_speed(), 0.05)


## This strike ends the string: only a fresh swing comes after it.
func finished_loop() -> bool:
	return _step.is_empty() or not _can_chain()


## s from a click to when the swing it starts lands: the step a move on your beat primed, else a combo's first.
func fresh_hit_in() -> float:
	var first := _swing_of(0)
	var wind := float(first.wind)
	if armed and not _opener:
		var ctx := _armed_pick()
		first = _swing_of(_armed_step % _chain().size())
		if ctx != "":
			first = _moveset()[_weapon_move(ctx)]
			if Game.swing3d:
				first = _stretched(first)
		wind = float(first.wind) * PERFECT_WIND * WIND_MIN      # (your last strike is long over: it doesn't wait for the beat)
	return (wind + LANDS_AT * float(first.active)) / maxf(_current_speed(), 0.05)


## A step of the weapon's loop, as long as it is really played.
func _swing_of(i: int) -> Dictionary:
	var st: Dictionary = _chain()[i]
	return _stretched(st) if Game.swing3d else st


## Is an enemy attack about to land (wind-up or travel ending within DODGE_WAIT)? Then a move
## that would end the combo waits instead: if it dodges, the counter carries the string on.
func _threat_soon() -> bool:
	for n in player.get_tree().get_nodes_in_group("Enemy"):
		var e := n as Enemy
		if e and not e.is_dead and e.strike_in > -0.05 and e.strike_in < DODGE_WAIT:
			return true
	for n in player.get_tree().get_nodes_in_group("EnemyShot"):
		if n.has_method("eta") and float(n.eta(player)) < DODGE_WAIT:
			return true
	return false


## A combo breaker landed (Enemy.hit_player; later-floor enemies only): the string is over,
## streak and count lost, as on a whiff, and the swing stops.
func break_string() -> void:
	lose_combo()
	_whiff()
	_dodge_wait = 0.0
	_counter_pending = false
	cancel()


## The timing sounds keep one steady pitch (a melodic climb read as going up and down and
## sounded too arcade-like); the streak shows as a gentle rise in volume instead, never falling.
const CUE_VOL_STEP := 0.5        # dB louder per link...
const CUE_VOL_MAX := 4.0         # ...up to this
func _cue_vol() -> float:
	return minf(CUE_VOL_STEP * maxi(streak, 0), CUE_VOL_MAX)


## Display names for the moves (combo popups and the string list).
const MOVE_NAMES := {"fore": "Forehand", "back": "Backhand", "slam": "Smash", "cross_smash": "Cross smash", "wide": "Haymaker",
	"rise": "Uppercut", "spear_cut": "Crescent cut", "stab_down": "Down stab", "hock": "Hock chop",
	"ankle": "Ankle hook", "passing": "Passing cut", "battering": "Battering ram",
	"fall_thrust": "Falling cut", "vault_stab": "Low stab",
	"boarding": "Boarding chop", "flank": "Flank spike", "wreck": "Wrecking swing"}

static func move_name(shape_id: String) -> String:
	if MOVE_NAMES.has(shape_id):
		return MOVE_NAMES[shape_id]
	var n := shape_id.replace("_", " ")
	return n.substr(0, 1).to_upper() + n.substr(1)


## What's special about this step, for the popup: the move it came from, counter, charge.
func _tags() -> Array:
	var t: Array = []
	if _ctx != "":
		t.append({"dash": "Dash", "slide": "Slide", "air": "Jump", "down": "Jump"}.get(_ctx, _ctx.capitalize()))
	if _step_counter:
		t.append("Counter")
	if _charge_k >= 1.0:
		t.append("Charged")
	return t


## Prime a counter: the next click is a timed special that carries on the streak.
func _counter(ctx: String, label: bool = true) -> void:
	_chain_dodges = 0
	var after_spell := _spell_time > 0.0
	_clear_spell_window()
	var next := 0
	if after_spell:
		next = _spell_next
	elif phase == "wind":
		next = _this_step()                          # hadn't swung yet: that step becomes the counter
		_lower()
	elif phase != "" and _can_chain():
		next = step_i + 1
	_prime(ctx, next)
	if next > 0:
		_spent = false                               # a dodge or block saves even a combo a mistimed click had ended
	_counter_t = 0.0
	_counter_pending = true
	if label:
		DamageNumber.spawn(player.get_parent(), player.global_position + Vector3.UP * 1.9, "COUNTER",
				Color(0.62, 0.9, 1.0), true)


## The step under way, to start over as a counter. Just past a finisher it is still past the chain's end, so _start_step goes
## on with the combo instead of taking step 1 for a new one.
func _this_step() -> int:
	return step_i + (_chain().size() if _looped else 0)


func _prime(ctx: String, next_step: int, spell_slot: String = "") -> void:
	armed = true
	_armed_true = false
	_armed_sure = false
	_opener = false
	_moved = ""
	_swapped = false
	_armed_ctx = ctx if _moveset().has(_weapon_move(ctx)) else ""
	_armed_t = 0.0
	_armed_spell_slot = spell_slot
	_armed_step = next_step
	_spell_swing_queued = false                      # this step replaces a queued swing: left on, the cast countdown never ran out
	if phase in ["follow", "hold", "ret"]:
		_lower()                                     # the swing is over: weapon down, place held


## Primed: the click fires the special step, counted as timed.
func _fire_armed() -> void:
	_held = Input.is_action_pressed("attack")
	if running():
		_sloppy = false
	step_i = _armed_step
	_ctx = _armed_pick()
	_perfect_next = not _opener                      # an opener from a plain move isn't timed
	_true_next = _armed_true
	_sure_next = _armed_sure
	_opener = false
	armed = false
	_start_step()


## The special step a primed click fires: what you're doing now, else the move that primed it.
func _armed_pick() -> String:
	if _armed_ctx in ["blink", "ward"]:
		return _armed_ctx
	var now := _special()
	# (after a second ability its strike it is, not the first one's that you may still be in the middle of)
	if now == "" or _swapped and _armed_ctx != "" and now != "grapple" and not (now in ["air", "down"] and _armed_ctx in ["air", "down"]):
		return _armed_ctx
	return now


## End the swing but keep the chain (step, streak, specials): primed and waiting for a click.
func _lower() -> void:
	phase = ""
	combo_step = 0
	_buffered = false
	_move_chain = false
	_surge_due = false
	_pose = IDLE_POSE
	viewmodel.combo_trail(false)
	viewmodel.combo_end()


## The primed move ran out with no click: drop it while keeping any active spell countdown.
func _disarm() -> void:
	_chain_dodges = 0
	if _spell_opened_string and _spell_time <= 0.0:
		_end_now()
	armed = false
	_opener = false
	_counter_pending = false
	if phase == "" and _spell_time <= 0.0:
		step_i = 0
		if running():
			return
		streak = 0
		_quality = 0.0
		_specials.clear()
		player.get_tree().call_group("HUD", "beat_hit", 0, false)


## A guard cancel that wasn't a perfect block: the string ends (streak lost).
func _guard_drop() -> void:
	step_i = 0
	if running():                                    # (only this pass through the swings is over)
		_end_now()
		return
	streak = 0
	_quality = 0.0
	_specials.clear()
	_end_now()
	player.get_tree().call_group("HUD", "beat_hit", 0, false)


## Something else took over (meteor, flask, death...): drop the swing at once.
func cancel() -> void:
	armed = false
	_opener = false
	if phase != "" or _spell_time > 0.0 or _spell_opened_string:
		_end_now()


func _end_now() -> void:
	if not running():
		_string_serial += 1
	_clear_spell_window()
	_spell_socket = ""
	_spell_opened_string = false
	phase = ""
	_missed = false
	combo_step = 0
	step_i = 0
	_ctx = ""
	_buffered = false
	_move_chain = false
	_surge_due = false
	_pose = IDLE_POSE
	viewmodel.combo_end()


## A movement strike lands no sooner than the weapon's plain swing would (Drayton, Dec 24 2026: "it also can be much faster
## to always movement attack"; a move cuts the last swing's follow-through, so it had a head start). What an enemy's attack
## earned you (a dodge or block counter) stays quick, as does a plunge. A grapple strike keeps the pace too, since it gives the
## hook back: a real flight takes about a beat anyway, and hooking what you already stand beside is no faster than swinging.
func _keeps_pace() -> bool:
	return _ctx != "" and not _step_counter and _ctx != "down"


func _weapon_move(ctx: String) -> String:
	return "dash" if ctx in ["blink", "ward"] else ctx


func _start_step() -> void:
	_clear_spell_window()
	_looped = step_i >= _chain().size()          # past the finisher: the swings start over
	step_i = step_i % _chain().size()
	_ticked = false
	if step_i == 0 and not _looped and not _spell_opened_string and not running() \
			and not (_counter_pending and _counter_kind == "carry" and streak > 0):     # (carried over from a loop just finished: still the same one)
		# a new string
		_specials.clear()
		_clear_count()
		_string_serial += 1
		_spell_socket = ""
		_string_counter = false
		string_damage = 0.0
		player.get_tree().call_group("HUD", "combo_string_start")
	_spell_opened_string = false
	_step_counter = _counter_pending
	_step_counter_kind = _counter_kind if _counter_pending else ""
	if _counter_pending:
		_string_counter = true
		_counter_pending = false
	grapple_speed = player.velocity.length() if _ctx == "grapple" else 0.0
	player.skill_fx.riptide = false
	_step_hit = false
	_luck = _luck_next
	_luck_next = randf()
	_whiffed = false
	_needle_done = false
	if _ctx == "dash" and Game.has_prop("ember_wake"):          # a line of fire along the surge
		player.legend.start_trail("fire", SURGE.dash + 1.0, 3.0, 1.3,
				float(Game.stats.props.ember_wake) * float(Game.stats.get("dmg_scale", 1.0)))
	elif _ctx == "slide" and Game.has_prop("glacial_run"):     # a frozen strip along the surge
		player.legend.start_trail("frost", 3.0, 4.0, 1.3)
	if _ctx != "":
		var weapon_move := _weapon_move(_ctx)
		_step = _moveset()[weapon_move]
		_specials[weapon_move] = true
	else:
		_step = _chain()[step_i]
	combo_step = step_i + 1
	_shape_id = _pick_shape(String(_step.shape))
	_shape = SHAPES[_shape_id]
	if _ctx != "" and _moveset().get("flip_specials", false) and not Game.swing3d and _wrong_side(_shape):   # 3D: a mirrored swing would cut with the back of the blade
		_shape = _flipped(_shape)                    # start on the side the blade is on
	if Game.swing3d:
		_step = _stretched(_step)
	_rings_done = 0
	_missed = false
	_charge_k = 0.0
	_charge_t = 0.0
	_charge_step = 0.0
	_strike_from = []
	_full_said = false
	_broken = false
	_speed = _current_speed()
	_perfect = _perfect_next
	_perfect_next = false
	_true = _true_next and _perfect
	_true_next = false
	_sure = _sure_next and _step_counter
	_sure_next = false
	_off = _off_next
	_off_next = 0.0
	# the streak counts every link of the chain: a step that answers an attack is two (the dodge or block that set
	# it up, then the strike), so meeting attacks raises the multiplier faster. A move that dodged nothing isn't
	# a link of its own (_earned).
	var move_link := _move_links()
	_chain_dodges = 0
	_links = 1 + move_link
	_counted = false
	var was := streak
	_carried = false
	if running() and not _perfect:
		_carried = not _sloppy
		if _sloppy:
			_links = 0                               # off the beat: it adds nothing and hits without the multiplier
		else:
			streak += _links
	else:
		streak = streak + 1 + move_link if _perfect else move_link
	_streak_add = streak - was
	if step_i == 0 and not running() and not _looped and not _perfect and not _step_counter and _aff("c_headstart") > 0.0:
		streak += int(_aff("c_headstart"))           # the Head start affix: a new string starts at a link
		_links += int(_aff("c_headstart"))
	_step_mile = (combo + _links) / _milestone_every() > combo / _milestone_every()
	if not _perfect and not running():
		_quality = 0.0
	var lucky: bool = player.skill_fx.lucky_step(_perfect)      # Lucky Seven
	_finisher = _perfect and (_is_last() or lucky) and not Game.kill_blows
	_cued = false
	_refunded = false
	_clock = 0.0
	if _perfect and _finisher:                       # (a timed click already rang as you clicked)
		Sfx.play("perfect_block", -3.0, minf(1.0 + 0.1 * (streak - 1), 1.4))
		player.get_tree().call_group("HUD", "beat_hit", streak, _finisher)
	elif streak == 0:
		player.get_tree().call_group("HUD", "beat_hit", 0, false)     # streak broken: empty the pips
	# chained straight out of an authored swing: the next one starts from where that left the weapon. A swing
	# lowered for a primed special (_lower: phase is "" by now) is still held on screen where it ended, so that
	# counts too; a swing that was ended outright has no track left (Viewmodel.combo_end)
	_from_track = viewmodel.combo_track()
	_from_tu = viewmodel.combo_track_u()
	_view_from = viewmodel.combo_view()
	_from_tw = viewmodel.combo_track_w() if not _from_track.is_empty() else 0.0
	_wind_len = float(_step.wind) * (PERFECT_WIND if _perfect else 1.0)
	var entry_min := _wind_len + _chain_entry()      # the least time the trip over from the last swing takes
	_wind_wait = 0.0
	_contact_known = false
	if _perfect:
		# chained on the beat: stretch the wind-up so this hit lands one beat after the last one
		var natural := _wind_len
		# strike start -> contact (predicted with a real wind-up length: the swing's curve is scaled by it, and
		# at 0 it always read as touching at once, so chained hits came ~0.2 s behind the beat)
		var reach_in := _predict_contact() - _wind_len
		var most := natural * WIND_MAX
		if _keeps_pace():
			most = maxf(most, _beat_len())           # a movement strike waits for the beat, however short its own wind-up
		_wind_len = clampf(_beat_len() - _since_beat - reach_in, natural * WIND_MIN, most)
		# extra time is spent drifting part-way into the wind-up first; the rest of the wind-up
		# then plays at its natural speed (stretching all of it made slow, floaty wind-ups, and
		# holding still in the last pose looked like a stall)
		_wind_wait = maxf(_wind_len - natural, 0.0)
	elif _sloppy:
		# a restart after a miss never lands sooner than a timed hit would, plus a little: with the
		# quick restart (MISS_DELAY) and a natural-speed wind-up, missing on purpose (clicking just
		# after the window) was the fastest way to swing on the sickle
		var natural := _wind_len
		var reach_in := _predict_contact() - _wind_len
		_wind_len = clampf(_beat_len() * MISS_SLOW - _since_beat - reach_in, natural, natural * WIND_MAX)
		_wind_wait = maxf(_wind_len - natural, 0.0)
	if _direct:                                      # (a wind-up already stretched to the beat has the time)
		_wind_len = maxf(_wind_len, entry_min * (LOOP_TRIP if _looped and _perfect and _ctx == "" else 1.0))
	_contact = _predict_contact()
	# Arrive as the blade first lands (first pass on multi-pass strikes).
	var arrive := _contact - float(_passes() - 1) / _passes() * float(_step.active)
	_surge_arrive = arrive
	var surge_time := clampf(arrive / maxf(_speed, 0.001), 0.12, 0.4)
	_surge_dist = _surge_for(surge_time)
	_surge_at = maxf(arrive - surge_time * _speed, 0.0)
	_surge_due = _surge_dist > 0.0 and _surge_at > SURGE_SOON * _speed and _ctx != "grapple"
	if _ctx == "grapple":
		player.release_grapple_for_strike()
	if _surge_dist > 0.0 and not _surge_due:
		player.combo_surge(_surge_dir(), _surge_dist, surge_time)
		Sfx.play("dash", 2.0, 1.1)
	_from_pose = _pose if phase != "" else _idle_pose()
	_build_path()
	phase = "wind"
	_t = 0.0
	_buffered = false
	_hit_ids.clear()
	_hits = 0
	_rehits = 0
	_key_seg = -1
	_shock_done = false
	_whooshed = false
	_path_prev = _shape.from
	if _tracked():
		_path_prev = viewmodel.track_view(_shape.track3d, _trk("cock", TRACK_COCK), _trk_point())
	viewmodel.combo_begin()


# ---------------- per frame ----------------

func _physics_process(delta: float) -> void:
	_run_timer(delta)
	_watch_alive()
	_update_swing_cam()
	for id in _word.keys():
		_word[id] -= delta
		if _word[id] <= 0.0 and phase not in ["wind", "charge", "active"]:
			_word.erase(id)
	Sfx.groove.primed = armed and (Game.combo_groove or Game.music_v2)   # the combo beat's drums play quieter while a move is primed
	Sfx.groove.alive = (Game.combo_groove or Game.music_v2) and (armed or (phase != "" and phase != "ret"))   # ...and its string stays live while a swing plays (ComboGroove.stop clears both)
	Sfx.director.count = combo if alive else 0       # the combo's instruments play as long as it lives...
	Sfx.director.left = time_left if running() else 99.0   # ...and drop out one by one over its last seconds
	_roll = move_toward(_roll, 0.0, delta * 0.9)
	var want := _roll if Game.settings.screen_shake else 0.0
	if player and player.camera and want != _roll_applied:
		player.camera.rotation.z += want - _roll_applied
		_roll_applied = want
	if _spell_time > 0.0 and not _spell_swing_queued:
		_spell_time = maxf(0.0, _spell_time - delta)
		if _spell_time == 0.0 and phase == "" and not armed:
			_end_now()
	if phase == "" and (armed or _spell_time > 0.0 or _guard_restart):
		_since_beat += delta * _speed
	if _guard_restart and phase == "" and _since_beat > _beat_len() * MISS_SLOW:
		_guard_restart = false                       # long enough: the next swing is a normal one
	_last_move_ago += delta
	spare_whiff = maxf(spare_whiff - delta, 0.0)
	_kept = maxf(_kept - delta, 0.0)
	not_yet = maxf(not_yet - delta, 0.0)
	deaf = maxf(deaf - delta, 0.0)
	_cued_for = maxf(_cued_for - delta, 0.0)
	_guard_lock = maxf(_guard_lock - delta, 0.0)
	if _guard_wait > 0.0:
		_guard_wait -= delta
		if _guard_wait <= 0.0 and phase == "" and not armed:
			_guard_drop()                            # no perfect block: the string is over
	if _dodge_wait > 0.0:
		_dodge_wait -= delta
		if _dodge_wait <= 0.0 and not armed and phase in ["follow", "hold", "ret"]:
			cancel()                                 # nothing was dodged: the move ends the combo after all
	if _counter_t >= 0.0:
		_counter_t += delta
	if armed and not _move_chain:
		_armed_t += delta
		if _armed_t > _arm_time():
			_disarm()
	if phase == "":
		return
	if not player.alive or not handles_current():
		cancel()
		return
	if not Input.is_action_pressed("attack"):
		_held = false
	elif _held and _spell_time <= 0.0 and phase == "ret" and _t >= float(_step.ret) * 0.9:
		_buffered = true                             # holding: swing again only once fully recovered
	if _freeze > 0.0:
		_freeze -= delta
		_apply_pose(clampf(_freeze / maxf(_freeze_len, 0.001), 0.0, 1.0))
		return
	_t += delta * _speed
	var clock_was := _clock
	_clock += delta * _speed
	_since_beat += delta * _speed
	if not _contact_known and clock_was < _contact and _clock >= _contact:
		_since_beat = _clock - _contact              # a whiff: the predicted contact still sets the beat
	if not _contact_known and phase in ["wind", "active"]:
		_contact = _predict_contact()              # you can turn during the swing: keep it current
		if phase == "wind" and _perfect and _keeps_pace() and _t <= PACE_SETTLE * _speed:
			# the move itself changes what the blade meets first (you drop, turn, close in): still not before the beat
			var early := _beat_len() - (_since_beat + _contact - _clock)
			if early > 0.0:
				_wind_len += early
				_wind_wait += early
				_contact += early
	# the click moment: a soft tap when it arrives (the hit's own sound comes earlier, so it is
	# no guide to the timing)
	if not _ticked and _spell_time <= 0.0 and phase in ["active", "follow", "hold"] and _can_chain() and not _missed \
			and beat_in() <= 0.0:
		_ticked = true
		# a Shepard climb, one half step a swing (the finisher included), seeming to
		# rise for the whole string (Drayton, Dec 15 2026).
		# A new string (_string_serial moves on a fresh step 1, a whiff and any end) or a broken
		# streak starts the climb again. Reading only the streak let it run on into the next
		# string: an opener starts at streak 1, no lower than the last string's (Drayton)
		if _string_serial != _tick_serial or streak <= 0 or streak < _tick_streak:
			_tick_n = 0
		_tick_serial = _string_serial
		_tick_streak = streak
		# a finisher: a "ba-ding" on the same note, so it stands out without breaking the climb
		var last := _is_last() and not Game.kill_blows
		var cue := "combo_encore_%d" if last else "combo_tick_%d"
		if Game.combo_groove or Game.music_v2:
			# the combo beat (ComboGroove) or the music (MusicDirector)
			Sfx.groove.tick(_tick_n, last, _beat_len() / maxf(_speed, 0.01), 1.5 if finisher_next() else 0.0)
		else:
			Sfx.play(cue % (_tick_n % TICK_STEPS), _cue_vol() + (1.5 if finisher_next() else 0.0))
		_tick_n += 1
	if _missed and _buffered and _can_chain() and phase in ["hold", "ret"] and beat_in() <= -MISS_DELAY:
		viewmodel.combo_trail(false)
		_new_chain(true)                             # missed: start over, a little after the cue
	if _surge_due and phase == "wind" and _t >= _surge_at:
		_surge_due = false                           # the wait for the beat is over: go in with the blade
		var time := clampf((_surge_arrive - _t) / maxf(_speed, 0.001), 0.12, 0.4)
		_surge_dist = _surge_for(time)
		if _surge_dist > 0.0:
			player.combo_surge(_surge_dir(), _surge_dist, time)
			Sfx.play("dash", 2.0, 1.1)
	match phase:
		"wind":
			var k := _wind_k()
			_pose = _path_at(k * _path_idx[0]) if not _path_pts.is_empty() else _lerp_pose(_from_pose, _shape.wind, k)
			if _tracked():
				_pose = _from_pose                   # an authored swing blends in from wherever the weapon was
			if not _whooshed and _t >= _wind_len - WHOOSH_LEAD:
				_whooshed = true
				Sfx.play(_whoosh(), 0.0, sqrt(_speed) * float(_step.get("pitch", 1.0)))
			if _t >= _wind_len:
				if _moveset().get("charge", false) and Input.is_action_pressed("attack"):
					_next_phase("charge")            # still holding: charge it
					_extend_holds(CHARGE_TIME + CLICK_LATE + 0.15)
				else:
					_strike()
		"charge":
			_charge_phase(delta)
		"active":
			_sweep()
		"follow":
			var k := _ease_out(clampf(_t / float(_step.follow), 0.0, 1.0))
			if _path_pts.is_empty():
				_pose = _lerp_pose(_shape.strike, _shape.follow, k)
			else:
				_pose = _path_at(lerpf(_path_idx[1], _path_idx[2], k))
			if _t >= float(_step.follow):
				viewmodel.combo_trail(false)
				if _buffered and _can_chain() and _perfect_next:
					_chain_next()
				else:
					_next_phase("hold")                 # a mistimed click waits out the recovery
		"hold":
			_pose = _idle_pose() if _tracked() else _lerp_pose(_shape.follow, _idle_pose(), _recover_k(_t))
			if _buffered and _can_chain() and _perfect_next:
				_chain_next()
			elif _t >= float(_step.hold):
				_next_phase("ret")
		"ret":
			_pose = _idle_pose() if _tracked() else _lerp_pose(_shape.follow, _idle_pose(), _recover_k(float(_step.hold) + _t))
			if _buffered and _perfect_next and _t >= float(_step.ret):
				_perfect_next = false
				_new_chain()                         # timed, but this string is over: a fresh combo, once back at rest
			elif _buffered and _t >= float(_step.ret):
				_perfect_next = false
				_new_chain(true)                     # mistimed or held: start over, fully recovered
			elif _t >= float(_step.ret):
				_finish(_buffered)
		"glance":
			_glance_anim()
	if phase != "":
		_apply_pose(0.35 if phase == "charge" and _charge_t >= CHARGE_TIME else 0.0)


func _strike() -> void:
	_next_phase("active")
	_on_active_start()
	_sweep()


func _held_s() -> float:
	return (Time.get_ticks_msec() - _press_ms) / 1000.0


## Holding attack at the end of the wind-up: the weapon draws back further while the charge
## fills (the ring closes in opal and lands when it's full). Letting go strikes. A quick press
## is just a click; let go with the ring full (or just after) and it's on the beat: the combo
## carries on. Let go early or late and it still hits, but the combo ends with it.
func _charge_phase(delta: float) -> void:
	_charge_t += delta
	var k := clampf(_charge_t / CHARGE_TIME, 0.0, 1.0)
	_pose = _lerp_pose(_shape.strike, _shape.wind, 1.0 + CHARGE_PULL * _ease_out(k))
	if k >= 1.0 and not _full_said:
		_full_said = true
		Sfx.play("perfect_block", -6.0, 0.8)
		viewmodel.kick(0.4)
	if Input.is_action_pressed("attack") and _charge_t < CHARGE_MAX:
		return
	var tap := _held_s() < CHARGE_TAP
	if not tap:
		var on_beat := _charge_t >= CHARGE_TIME - CLICK_EARLY and _charge_t <= CHARGE_TIME + CLICK_LATE
		_charge_k = 1.0 if on_beat else k
		if not on_beat:
			_broken = true                           # off the beat: big hit, but the combo ends
			_perfect = false
			_finisher = false
			if running():
				streak = maxi(streak - _streak_add, 0)
				_streak_add = 0
				_links = 0
				_carried = false
			else:
				streak = 0
				_quality = 0.0
			player.get_tree().call_group("HUD", "beat_miss", _charge_t - CHARGE_TIME, true)
		else:
			_off = _charge_t - CHARGE_TIME
			_true = _is_true(_off)
			player.get_tree().call_group("HUD", "beat_ok")
	_strike_from = _pose
	if not _path_pts.is_empty():                     # the curved strike starts from the drawn-back pose
		_path_pts[int(_path_idx[0])] = _full_pose(_pose)
	_charge_step = _clock - _wind_len                # contact comes this much later
	_strike()
	_contact = _predict_contact()


## Enemies held by the combo stay held through a charge that's let go on time.
func _extend_holds(t: float) -> void:
	for node in get_tree().get_nodes_in_group("Enemy"):
		var e := node as Enemy
		if e != null and not e.is_dead:
			e.extend_hold(t)


func _chain_next() -> void:
	if running():
		_sloppy = false                              # back on the beat
	if _move_chain:
		_ctx = _next_ctx if _next_ctx == "grapple" else _armed_pick()
		armed = false
	else:
		_ctx = _special()
		if _ctx == "":
			_ctx = _next_ctx                         # e.g. clicked mid-dash, dash over by now
		if _ctx == "" and player.skill_fx.riptide:
			_ctx = "dash"                            # Riptide: a slide strike hands you a dash strike
	_move_chain = false
	step_i += 1
	_start_step()


func _next_phase(p: String) -> void:
	phase = p
	_t = 0.0


func _finish(restart: bool) -> void:
	if _spell_time > 0.0 and not restart:
		_lower()
		if _spell_swing_queued:
			press()
		return
	_end_now()
	if restart:
		_new_chain()


## The step plays an authored 3D swing (the pose only matters as where it blends from / back to).
func _tracked() -> bool:
	return Game.swing3d and not _shape.is_empty() and not (_shape.get("track3d", []) as Array).is_empty()


const REAR_TIME := 0.35          # s: a held strike takes this long to rear right back (track "rear")
const REAR_OUT := 0.55           # ... and comes out of it over this much of the strike
var _rear_k := 0.0
var _rear_from := 0.0            # how far reared back the strike was let go from
var _from_track: Array = []      # the authored swing the step was chained out of (it starts from there)
var _from_tu := 0.0
var _from_tw := 0.0
const VIEW_LET_GO := 0.75        # share of the strike by which a lifted wind-up is back on its own path
const VIEW_JOIN := 0.65           # share of the way to the cock
var _view_from := Vector2.ZERO   # how much the last swing was being kept in view when this one started


const ENTRY_GAP := 20.0          # deg: a swing whose own start is further than this from the arm is entered directly
const ENTRY_EXTRA := 0.06        # s: the most a chained wind-up is stretched to cover the distance
var _direct := false             # this wind-up goes straight from the last swing's end to the cocked pose


## Sets up the wind-up of a swing chained out of another authored swing that it was not authored to follow (a
## movement attack out of a string, a string out of a movement attack): its own wind-up starts at the resting
## pose, so blending onto it dragged the arm toward rest and then snapped it to the cock in a few frames. Such
## a swing goes straight to its cocked pose instead (_track_u), and the wind-up is given the extra time the
## longer trip takes, in proportion to its own rest-to-cock trip. Returns that extra time.
func _chain_entry() -> float:
	_direct = false
	if not _tracked() or _from_track.is_empty() or _from_tw < 0.5:
		return 0.0
	var track: Array = _shape.track3d
	if not ArmRig.has_joints(track) or not ArmRig.has_joints(_from_track):
		return 0.0
	var a: Array = ArmRig.at(_from_track, _from_tu)
	var s: Array = ArmRig.at(track, 0.0)
	if _q_dist(a, s) < ENTRY_GAP:                    # authored to carry on from there: its wind-up is the way over
		return 0.0
	_direct = true
	var c: Array = ArmRig.at(track, _trk("cock", TRACK_COCK))
	return clampf(float(_step.wind) * (_q_dist(a, c) / maxf(_q_dist(s, c), 30.0) - 1.0), 0.0, ENTRY_EXTRA)


## How far apart two arm poses are (deg, over the seven joints).
func _q_dist(a: Array, b: Array) -> float:
	var d := 0.0
	for j in 7:
		d += (float(a[j]) - float(b[j])) ** 2
	return sqrt(d)


func _apply_pose(tremble: float) -> void:
	viewmodel.set_combo_pose(_pose[0], _pose[1], _pose[2], _pose[3], tremble,
		_pose.slice(4) if _pose.size() >= 7 and Game.swing3d else [])
	var track: Array = _shape.get("track3d", []) if Game.swing3d and not _shape.is_empty() else []
	# a held strike keeps drawing back past the cocked pose, and swings out of there when it is let go
	var rear: Array = (_shape.get("track", {}) as Dictionary).get("rear", []) if not track.is_empty() else []
	match phase:
		"charge":
			_rear_k = _ease_in_out(clampf(_charge_t / REAR_TIME, 0.0, 1.0))
		"active":
			_rear_k = _rear_from * (1.0 - _ease_in_out(clampf(_t / (maxf(float(_step.active), 0.001) * REAR_OUT), 0.0, 1.0)))
		_:
			_rear_k = 0.0
	if phase == "charge":
		_rear_from = _rear_k
	elif phase != "active":
		_rear_from = 0.0
	viewmodel.set_combo_rear(rear, _rear_k if not rear.is_empty() else 0.0)
	# out of the last authored swing over the wind-up: held as the start of the blend into this one, or
	# faded into this step's own pose path when it has no authored swing
	var fw := 0.0
	if phase == "wind" and not _from_track.is_empty():
		fw = _from_tw
		if track.is_empty():
			var a := clampf(_t / (maxf(_wind_len, 0.001) * 0.85), 0.0, 1.0)
			fw *= 1.0 - a * a * a * (a * (a * 6.0 - 15.0) + 10.0)
	if track.is_empty():
		viewmodel.set_combo_track([], 0.0, 0.0, _from_track, _from_tu, fw)
		return
	var u := _track_u(phase, _t)
	var w := 1.0
	match phase:
		"wind":
			if viewmodel.keeps_in_view() and _view_from.y > 0.0:
				# the drawn arm has already let go of the last cut: it joins this wind-up further on, not back
				# where that one's twisted follow-through ended
				u = maxf(u, _trk("cock", TRACK_COCK) * VIEW_JOIN * _view_from.y)
			# the arm comes over from wherever the last swing left it across the whole wind-up, gently
			# at both ends (it can start on the far side of the screen)
			var a := clampf(_t / (maxf(_wind_len, 0.001) * 0.85), 0.0, 1.0)
			w = a * a * a * (a * (a * 6.0 - 15.0) + 10.0)
		"hold":
			w = 1.0 - _recover_k(_t)
		"ret":
			w = 1.0 - _recover_k(float(_step.hold) + _t)
	viewmodel.set_combo_carry(phase == "wind" and _direct)
	# the arm keeps in sight from the end of one strike until the next one's cock (Viewmodel.IN_VIEW)
	var view := Vector2.ZERO
	var rise := 1.0 if phase in ["wind", "charge"] else 0.0       # and a low wind-up is held up in sight, let go as it strikes
	match phase:
		"active":
			rise = 1.0 - smoothstep(0.1, VIEW_LET_GO, _t / maxf(float(_step.active), 0.001))
		"follow":
			var ft := _t / maxf(float(_step.follow), 0.001)
			view = Vector2(minf(ft / 0.35, 1.0), smoothstep(0.0, 1.0, ft))
		"hold", "ret":
			view = Vector2.ONE
	viewmodel.set_combo_rise(rise)
	viewmodel.set_combo_view(view, _view_from, _next_cock() if view != Vector2.ZERO else [])
	viewmodel.set_combo_track(track, u, w, _from_track, _from_tu, fw)


## The arm at the cock of the strike the chain goes on to (joints), or [] when that one isn't authored with joints.
func _next_cock() -> Array:
	var sh: Dictionary = SHAPES[_chain()[(step_i + 1) % _chain().size()].shape]
	var ks: Array = sh.get("track3d", [])
	if ks.is_empty() or not ArmRig.has_joints(ks):
		return []
	return ArmRig.at(ks, float((sh.get("track", {}) as Dictionary).get("cock", TRACK_COCK)))


func _trk(key: String, def: float) -> float:
	return float((_shape.get("track", {}) as Dictionary).get(key, def))


## Which part of the weapon an authored swing strikes with (Weapon3D.strike_local).
func _trk_point() -> int:
	if _trk("top", 0.0) > 0.0:
		return Weapon3D.STRIKE_TOP
	return Weapon3D.STRIKE_BACK if _trk("back", 0.0) > 0.0 else Weapon3D.STRIKE_EDGE


## How far along its authored 3D swing a step is, t into a phase: one curve from the guard up into
## the cock and through the hit (it slows at the top but never stops, and is fastest late in the
## strike), then a follow-through that leaves at that speed and settles. Blended in over the wind-up
## and out over the recovery (_apply_pose).
func _track_u(ph: String, t: float) -> float:
	var cock := _trk("cock", TRACK_COCK)
	var strike := _trk("strike", TRACK_STRIKE)
	var wl := maxf(_wind_len, 0.001)
	var al := maxf(float(_step.active), 0.001)
	match ph:
		"wind":
			if _direct:              # no trip through its own resting start: the blend is the wind-up
				return cock
			return _hermite(0.0, cock, cock * 0.6, cock, clampf(t / wl, 0.0, 1.0))
		"charge":
			return cock
		"active":
			# speed matches the wind-up's at the cock (scaled to this phase's length), then builds
			return _hermite(cock, strike, cock * al / wl, (strike - cock) * 2.0, clampf(t / al, 0.0, 1.0))
		"follow":
			var fl := maxf(float(_step.follow), 0.001)
			var m0 := minf((strike - cock) * 2.0 * fl / al, (1.0 - strike) * 2.8)   # no overshoot
			return _hermite(strike, 1.0, m0, 0.0, clampf(t / fl, 0.0, 1.0))
	return 1.0


## Swing sound: thrusts for stabs, heavy for the maul and war pick, light otherwise.
func _whoosh() -> String:
	if _step.has("sfx"):
		return String(_step.sfx)
	if _is_thrust():
		return "whoosh_thrust"
	return "whoosh_heavy" if _head() in ["maul", "pick"] else "whoosh_light"


func _is_thrust() -> bool:
	return String(_shape.get("kind", "arc")) == "thrust"


func _is_spin() -> bool:
	return String(_shape.get("kind", "arc")) == "spin"


# ---------------- the strike ----------------

func _on_active_start() -> void:
	viewmodel.combo_trail(true, _perfect, _ctx != "", _step_mile, _charge_k >= 1.0, _true or _sure)
	if _charge_k >= 1.0:
		player.add_shake(0.12)
	var on_floor := player.is_on_floor()
	var lunge := float(_step.get("lunge", 0.0))
	if lunge > 0.0 and _surge_dist <= 0.0 and _ctx != "grapple" and (on_floor or _ctx == "dash"):
		# spacing test: the step goes where you're steering (back, aside or in), straight in with no keys
		var fwd := _lunge_dir()
		var q := PhysicsRayQueryParameters3D.create(player.global_position, player.global_position + fwd * 1.0, 1)
		if player.get_world_3d().direct_space_state.intersect_ray(q).is_empty():
			player.velocity += fwd * lunge
	if not on_floor and _ctx == "air" and Game.perk("hang_time"):
		player.combo_hold()
	elif not on_floor and (_step.get("hang", false) or _moveset().get("air_hang", false)):
		player.combo_hang()


func _reach_now(k: float) -> float:
	var reach := float(Game.stats.reach) * (CHARGE_REACH if _charge_k >= 1.0 else 1.0)
	if _is_thrust():
		return reach * lerpf(float(_shape.reach_from), float(_shape.reach_to), k)
	return reach * float(_shape.get("reach_mult", 1.0))       # a shape can reach past the weapon


## Move the blade along its path for this frame and resolve what it touches.
func _sweep() -> void:
	var u := clampf(_t / float(_step.active), 0.0, 1.0)
	var k := _strike_k(u)
	var p: Vector2 = (_shape.from as Vector2).lerp(_shape.to, k)
	var can_hit := k >= HIT_FROM
	if _tracked():
		# an authored swing hits where its weapon really is: the striking point, seen on screen
		var tu := _track_u("active", _t)
		p = viewmodel.track_view(_shape.track3d, tu, _trk_point())
		can_hit = tu >= _trk("hit", TRACK_HIT)
		if not can_hit:
			_path_prev = p
	_pose = _strike_pose(k)
	if _shape.has("rehit"):
		var turns := int(absf(p.x - (_shape.from as Vector2).x) / float(_shape.rehit))
		if turns > _rehits:
			_rehits = turns
			_hit_ids.clear()                         # a new turn: everything can be hit again
	var landed := false
	if can_hit:
		var reach := _reach_now(k)
		landed = _hit_enemies(_path_prev, p, reach)
		_strike_projectiles(_path_prev, p, reach)
		if RuinFog.active:                          # the blade cuts through the ground fog
			var eye: Vector3 = player.camera.global_position
			RuinFog.stir_segment(eye + _view_dir(_path_prev) * reach * 0.8, eye + _view_dir(p) * reach * 0.8, get_physics_process_delta_time())
		_path_prev = p
	if not landed and _hits == 0 and k >= WALL_FROM and not _is_spin() and _wall_stop(p):
		return
	var rings := int(_step.get("ring", 0))
	if _rings_done < rings and u >= float(_rings_done) / rings:
		_rings_done += 1
		_slash_ring()
		if _rings_done > 1:
			Sfx.play(_whoosh(), 0.0, sqrt(_speed) * float(_step.get("pitch", 1.0)))
	if u >= 1.0:
		if _step.has("shockwave") and not _shock_done:
			_shock_done = true
			_shockwave()
		var line := (_shape.to as Vector2) - (_shape.from as Vector2)
		var cut: Node3D = player.reflections.on_strike(float(_step.dmg) * _beat_mult() * _role_mult() * _affix_mult() * lerpf(1.0, CHARGE_DMG, _charge_k),
				_view_dir_world(line.normalized()) if line.length() > 1.0 else Vector3.ZERO, _perfect and not _sloppy, _hit_ids,
				_beat_len() / maxf(_speed, 0.001), _ctx)
		if not _step_hit and _hit_ids.is_empty() and not _whiffed:
			if cut != null:
				cut.lands = _let_go()                # it may still land
			else:
				_whiff()
		if _move_chain:
			viewmodel.combo_trail(false)
			_chain_next()                            # primed and clicked: straight into the special step
			return
		if armed:
			_lower()                                 # primed: wait for the click with the weapon down
			return
		_next_phase("follow")


func _strike_pose(k: float) -> Array:
	if not _path_pts.is_empty():
		return _path_at(lerpf(_path_idx[0], _path_idx[1], k))
	if not _shape.has("keys"):
		return _lerp_pose(_shape.wind if _strike_from.is_empty() else _strike_from, _shape.strike, k)
	var keys: Array = _shape.keys
	for i in range(keys.size() - 1):
		var u0 := float(keys[i][0])
		var u1 := float(keys[i + 1][0])
		if u1 > u0 and k <= u1:
			if i != _key_seg:
				if _key_seg >= 0:
					viewmodel.combo_trail(true, _perfect, _ctx != "")   # jumped across the screen: restart the trail
				_key_seg = i
			return _lerp_pose(keys[i][1], keys[i + 1][1], clampf((k - u0) / (u1 - u0), 0.0, 1.0))
	return keys[-1][1]


## How cleanly the blade meets this enemy: 0 Glance, 1 Solid, 2 Flawless. In the weapon's sweet
## range and mid-arc = Flawless; one of the two (or just outside the range mid-arc) = Solid.
func _grade(enemy: Enemy, eye: Vector3) -> int:
	var f := _reach_frac(enemy, eye)
	if f < _jam_frac():
		return 0                                     # too close to swing properly: always a Glance
	var sw: Array = _moveset().get("sweet", SWEET)
	var score := 0
	if f >= float(sw[0]) and f <= float(sw[1]):
		score += 2
	elif f >= float(sw[0]) - SWEET_NEAR and f <= float(sw[1]) + SWEET_NEAR:
		score += 1
	var u := clampf(_t / maxf(float(_step.active), 0.001), 0.0, 1.0)
	# (an authored swing only hits once its head is coming in on the crosshair: that is mid-arc)
	if _is_thrust() or _tracked() or (u >= ARC_SWEET.x and u <= ARC_SWEET.y):
		score += 1
	return 2 if score >= 3 else (1 if score == 2 else 0)


func _sweet_mid_frac() -> float:
	var sw: Array = _moveset().get("sweet", SWEET)
	return (float(sw[0]) + float(sw[1])) * 0.5


## Distance from your eye to the enemy's body surface, as a fraction of this strike's reach.
func _reach_frac(enemy: Enemy, eye: Vector3) -> float:
	var reach := float(Game.stats.reach) * (float(_shape.reach_to) if _is_thrust() else float(_shape.get("reach_mult", 1.0)))
	var b := _body_at(enemy, eye)
	var flat := (b[0] as Vector3) + Vector3.UP * float(b[2]) * 0.5 - eye
	var dist := maxf(flat.length() - float(b[1]), 0.0)
	return dist / maxf(reach, 0.1)


## Closer than this fraction of reach a hit is always a Glance (spacing test).
func _jam_frac() -> float:
	return float(_moveset().get("jam", JAM_FRAC))


const PART_HEIGHT := 1.3          # m: a body on the floor is hit up to here (Enemy.parts), so you needn't stare at your feet


## Enemies whose body (as a box in view angles) the blade's path segment passes over.
var _stone := 0.0                 # this strike's hardest hit on a shell plate (0 .. 1.3), from PlateShell


## A hit that wore down a shell plate (PlateShell.absorb; Drayton, Dec 21 2026: hitting the Geodeback's shell
## didn't feel heavy): the strike stops a little longer, more for a harder hit.
func stone_hit(strength: float) -> void:
	_stone = maxf(_stone, strength)


## Which move this strike was made with, for Enemy.hit_with. One whose special isn't learned yet still counts: you are moving as it lands.
func _move_struck() -> String:
	var move := _weapon_move(_ctx)
	if move == "":
		move = _weapon_move(player.attack_context())
	return "jump" if move in ["air", "down"] else move


func _hit_enemies(a: Vector2, b: Vector2, reach: float) -> bool:
	var eye: Vector3 = player.camera.global_position
	var space := player.get_world_3d().direct_space_state
	var cam_pitch := float(player.camera.rotation.x)
	var width := float(_shape.width)
	var landed_now: Array = []
	for node in get_tree().get_nodes_in_group("Enemy"):
		var enemy := node as Enemy
		if enemy == null or enemy.is_dead or enemy.newborn() or enemy.collision_layer == 0 or _hit_ids.has(enemy.get_instance_id()):
			continue
		var box := _view_box(enemy, eye, cam_pitch, reach)
		if box.size == Vector2.ZERO:
			continue
		if not _touches(a, b, box, width):
			continue
		var body := _body_at(enemy, eye)
		var center: Vector3 = (body[0] as Vector3) + Vector3.UP * float(body[2]) * 0.5
		var q := PhysicsRayQueryParameters3D.create(eye, center, 1)
		if not space.intersect_ray(q).is_empty():
			continue
		landed_now.append(enemy)
	if landed_now.is_empty():
		return false
	var new_step := not _step_hit
	if new_step:
		_step_grade = 0
		for enemy in landed_now:
			_step_grade = maxi(_step_grade, _grade(enemy, eye))
			_flaw_near = _reach_frac(enemy, eye) < _sweet_mid_frac()
		_step_grade = _judge(_step_grade)
		if _step_grade == 2:
			_links += int(_aff("c_flawless"))
		_step_hit = true
		_string_hits += 1
		player.get_tree().call_group("HUD", "combo_hit", combo + _links, move_name(_shape_id), _tags(), _finisher, _run_mult(), _step_grade,
				_step_counter_kind, _bonus_mult())
	if not _contact_known and _rehits >= _passes() - 1:
		_contact_known = true                        # (multi-pass strikes: only the last pass pins it)
		_contact = _clock                            # the real contact: the beat is now
		_since_beat = 0.0
	var tangent := b - a
	var push: Vector3
	if tangent.length() < 0.01:
		var f := _view_dir(b)
		push = Vector3(f.x, 0.0, f.z).normalized()   # thrusts push straight away
		tangent = Vector2(0, -1)
	else:
		push = _view_dir_world(tangent.normalized())
	var slash_dir := push                            # the blade's travel, for the hit mark (HitSlash)
	var knock := float(_step.knock) * lerpf(1.0, CHARGE_KNOCK, _charge_k)
	if knock < 0.0:
		push = Vector3.ZERO                          # pulls come straight in
	var pierce: bool = _step.get("pierce", false) or _is_thrust() or _charge_k >= 1.0
	var heavy: bool = _step.get("heavy", false) or _charge_k >= 0.5
	var crit_any := false
	var due := false                                 # a glowing enemy died to it
	var slain: Array = []                            # killing blows: [KillBlows.before, damage, crit]
	var first_dmg := -1.0                            # the first enemy's hit, for the shock gem trigger
	var hit_exposed := false
	if _hits == 0 and not landed_now.is_empty() and Game.music_v2:
		Sfx.groove.strike(_finisher)                 # two plucked notes when a swing first lands
	for enemy in landed_now:
		var fall: float = 1.0 if pierce else float(EXTRA_TARGET[mini(_hits, EXTRA_TARGET.size() - 1)])
		var mult: float = float(_step.dmg) * fall * _beat_mult() * _role_mult() * _affix_mult() * lerpf(1.0, CHARGE_DMG, _charge_k)
		var glance := _grade(enemy, eye) == 0 and not (_sure and _step_grade == 2)
		mult *= player.skill_fx.target_mult(self, enemy)
		var sure := _sure_crit(enemy)
		if glance or fall < 1.0:
			# a poorly spaced hit lands light (spacing test), unless a clean one kills: an enemy that glows dies to
			# whatever you land (Drayton, Dec 24 2026: Glances "could confuse players on the crack system")
			var clean := mult / fall
			if enemy.damage_from(player.melee_worth(enemy, clean, sure or _luck < player.crit_chance(enemy))) >= enemy.health_component.health:
				mult = clean
			elif glance:
				mult *= GLANCE_DMG
		mult = _keep_word(enemy, mult, sure or _luck < player.crit_chance(enemy))
		var contact := _contact_point(enemy, eye, b)
		# War Pick precision steps crit on an Exposed enemy (anywhere on it); exposure damage is Enemy's
		var on_weak: bool = enemy.exposed_here()
		hit_exposed = hit_exposed or on_weak
		if _step.get("shield_break", false) and enemy.shield_hits > 0:
			enemy.shield_hits = 0
			enemy.call("_update_shield")
		player.melee_beat = _run_mult() if _perfect or _carried else 0.0
		player.melee_bonus = _bonus_mult()
		# the hit mark: size, impact and colour from the running multiplier (Forge to opal)
		player.melee_slash = {"timed": _perfect and not _sloppy, "grade": _step_grade,
				"finisher": _finisher, "mult": _run_mult(), "dir": slash_dir, "run": flawless_count if _step_grade == 2 else 0,
				"style": WeaponMovesets.mark_for(_head(), str(_step.get("shape", "")))}
		var gb := 0.6 if _step_grade == 0 else (1.5 if _step_grade == 2 else 1.0)
		var hp_was: float = enemy.health_component.health
		var was_chilled: bool = enemy.status.chilled()
		var was := kills.before(enemy)
		# legendary sure crits: True Verdict (any hit on an exposed enemy), Shatterpoint (a finisher
		# on a chilled enemy)
		enemy.hit_with.emit(_move_struck())
		var res: Dictionary = player.deal_melee_hit(enemy, mult, knock, push, contact,
				float(_step.blood) * gb, "hit_heavy" if heavy else "hit_flesh", -4.0 * _hits - (5.0 if _step_grade == 0 else 0.0), sure, on_weak, _luck)
		_add_score(hp_was - enemy.health_component.health)
		if first_dmg < 0.0:
			first_dmg = float(res.get("damage", 0.0))
		_gem_on_hit(enemy, float(res.get("damage", 0.0)), was_chilled, res.get("crit", false))
		player.skill_fx.on_step_hit(self, enemy)
		player.melee_beat = 0.0
		player.melee_bonus = 1.0
		player.melee_slash = {}
		_hit_ids[enemy.get_instance_id()] = true
		_hits += 1
		if res.get("crit", false):
			crit_any = true
		due = due or res.get("due", false)
		if enemy.is_dead:
			slain.append([was, float(res.get("damage", 0.0)), res.get("crit", false), mult])
		if not enemy.is_dead:
			# spacing test: only a clean hit (Solid or Flawless) holds; counters always do
			var clean := _step_counter or not glance
			if _can_chain() and not _sloppy and clean:
				# your turn: hold it until just after your next beat (spends its poise)
				# a counter takes your turn back: a free hold that refills its poise (Enemy.beat_hold)
				enemy.beat_hold(_beat_len() / maxf(_speed, 0.001) + HOLD_SLACK,
						1.0, _step_counter)
			if float(_step.get("launch", 0.0)) > 0.0:
				enemy.launch(float(_step.launch))
			if float(_step.get("stagger", 0.0)) > 0.0:
				enemy.stagger(float(_step.stagger))
			if _charge_k >= 1.0:
				enemy.stagger(CHARGE_STAGGER, true)       # a full charge can knock it out of a wind-up
			if float(_step.get("slow", 0.0)) > 0.0:
				enemy.apply_slow(float(_step.slow), 2.0)
			if _step.get("expose", false):
				enemy.set_meta("parried", true)
	if _finisher:
		for enemy in landed_now:
			if not enemy.is_dead:
				enemy.stagger(FINISHER_STAGGER)
				enemy.finished.emit()
		player.add_shake(0.3)
	if _perfect and _ctx != "" and not _refunded:
		_refunded = true                             # a timed movement strike that dodged something gives stamina back
		player.stamina = minf(player.stamina + (SPECIAL_STAMINA if _earned() else 0.0) + _aff("c_momentum"), player._stamina_max())
	var hs := float(_step.stop) + (CRIT_STOP if crit_any else 0.0) + 0.012 * (landed_now.size() - 1) \
		+ (FINISHER_STOP if _finisher else 0.0)
	if _freeze_len > 0.0 and _hits > landed_now.size():
		hs = 0.03                                    # already froze earlier in this swing
	hs = minf(hs, HITSTOP_CAP + (FINISHER_STOP if _finisher else 0.0))
	if _stone > 0.0:
		hs += STONE_STOP * minf(_stone, 1.0)          # stone is heavy: the blade sticks a moment
		viewmodel.kick(0.4 * _stone)
		_stone = 0.0
	if new_step:
		_gem_on_step(landed_now, first_dmg)
		player.skill_fx.on_step(self, landed_now, first_dmg, hit_exposed)
		if _step_grade == 2:                         # Flawless: lands heavy
			hs *= FLAWLESS_STOP
			player.add_shake(0.35)
			player._fov_kick = maxf(player._fov_kick, 4.0)
			Sfx.play("hit_heavy", -2.0 if Game.flawless_timing else 2.0, 0.62)
			if Game.flawless_timing:                 # its own note, one up for each this combo, and opal on the blade
				Sfx.flawless(flawless_count)
				viewmodel.flawless(flawless_count)
				refill()                             # (the timer it just made longer)
			else:
				Sfx.play("crit_hit", -4.0, 0.7)
			viewmodel.kick(0.6)
		elif _step_grade == 0:                       # Glance: a light, skidding contact
			hs *= 0.6
		if _perfect and not _sloppy:
			_quality += float(GRADE_LINK[_step_grade])   # clean hits snowball the multiplier
	if due:                                          # the kill a glow promised: the blade bites, then the view opens out
		hs = maxf(hs * KILL_STOP, KILL_STOP_MIN)
		player._fov_kick = maxf(player._fov_kick, 3.0)
		viewmodel.kick(0.4)
	_freeze = hs
	_freeze_len = hs
	for enemy in landed_now:
		enemy.hitstop(hs)
	viewmodel.kick(0.7 + 0.5 * float(_step.dmg - 1.0))
	_roll = clampf(-tangent.normalized().x * 0.02 * float(_step.dmg), -0.04, 0.04)
	if heavy:
		player.add_shake(0.18)
	if _step.get("pogo", false) and not player.is_on_floor():
		player.combo_pogo()
	player.on_melee_landed()
	if new_step and _ctx == "grapple":
		player.hook_back()
	if new_step:
		_counted = true
		_add_count(_links)                           # (after the hit: a milestone's bonus is for the next ones)
		if _finisher:
			_finishers += 1
		landed.emit({"timed": _perfect and not _sloppy, "move": "jump" if _ctx in ["air", "down"] else _ctx, "finisher": _finisher, "grade": _step_grade, "flaw": flaw(),
				"counter": _step_counter_kind, "count": combo, "combo": _string_serial, "foes": landed_now})
	else:
		swept.emit(landed_now)
	for k: Array in slain:                           # (last: they add to the combo and hit others)
		kills.strike(k[0], k[1], k[2])
		_throw_off(k[0].e, slash_dir, k[3])
	player.reflections.landed(landed_now, new_step)
	if new_step and _step_grade == 0 and Game.curse("brittle"):
		lose_combo()
	return true


## Domino (Reflections): a killed enemy goes away from you and along the blade.
func _throw_off(e: Enemy, along: Vector3, mult: float) -> void:
	var away := e.global_position - player.global_position
	player.reflections.felled(e, Vector3(away.x, 0, away.z).normalized() + Vector3(along.x, 0, along.z) * 0.8, mult)


## Gem triggers (ItemDB.COMBO_AFFIXES with GEM_PARTS; Drayton, Dec 14 2026), infusions (status
## sources on weapon parts) and the hit-based legendary properties (ItemDB.LEGENDARY_PROPS): combo
## events, never poise or holds. Per enemy hit.
const RIPOSTE_EXPOSE := 1.5     # Riposte Mail: counters expose for this long (ignoring the cooldown)

## Siphon's damage a second for infusions and legendaries (ItemDB.compute_stats).
func _siphon_dps() -> float:
	var d := float(Game.stats.get("siphon_dps", 0.0))
	return d if d > 0.0 else ItemDB.STATUS_BASE.siphon * float(Game.stats.get("tree_power", 1.0))   # (a skill's own)


func _gem_on_hit(enemy: Enemy, dmg: float, was_chilled: bool = false, crit: bool = false) -> void:
	if enemy.is_dead:
		return
	var jump := _ctx in ["air", "down"]
	var was_exposed := enemy.exposed_here()
	# Amethyst (built in): Flawless hits expose; Siphon and Exposed infusions; Riposte Mail
	var st0: Dictionary = Game.stats
	if _step_grade == 2 and float(st0.get("expose", 0.0)) > 0.0:
		enemy.expose(float(st0.expose))
	if _finisher and _aff("c_fin_expose") > 0.0:
		enemy.expose(_aff("c_fin_expose"))
	if _step_counter and _aff("c_counter_expose") > 0.0:
		enemy.expose(_aff("c_counter_expose"))
	if jump and _aff("c_jump_expose") > 0.0:
		enemy.expose(_aff("c_jump_expose"))
	if _step_counter and Game.has_prop("riposte_mail"):
		enemy.expose(RIPOSTE_EXPOSE, true)
	if _ctx == "slide" and _aff("c_slide_siphon") > 0.0:
		enemy.apply_siphon(_siphon_dps(), _aff("c_slide_siphon"))
	if _finisher and _aff("c_fin_siphon") > 0.0:
		enemy.apply_siphon(_siphon_dps(), EnemyStatus.SIPHON_TIME)
	if _step_counter and _step_counter_kind != "block" and _aff("c_counter_siphon") > 0.0:
		enemy.apply_siphon(_siphon_dps(), _aff("c_counter_siphon"))
	if _finisher and _aff("c_ignite") > 0.0:
		enemy.apply_burn(dmg * _aff("c_ignite") / 100.0, IGNITE_TIME)
	if _step_counter and _step_counter_kind != "block" and _aff("c_chill") > 0.0:
		enemy.apply_chill(_aff("c_chill") / 100.0, CHILL_TIME)
	# infusions
	if _finisher and _aff("c_fin_ignite") > 0.0:
		enemy.apply_burn(dmg * _aff("c_fin_ignite") / 100.0, IGNITE_TIME)
	if _ctx == "dash" and _aff("c_dash_ignite") > 0.0:
		enemy.apply_burn(dmg * _aff("c_dash_ignite") / 100.0, IGNITE_TIME)
	if _perfect and _aff("c_beat_poison") > 0.0:
		enemy.apply_poison(int(_aff("c_beat_poison")), _poison_dps())
	if _ctx == "slide" and _aff("c_slide_poison") > 0.0:
		enemy.apply_poison(int(_aff("c_slide_poison")), _poison_dps())
	if _ctx == "slide" and _aff("c_slide_chill") > 0.0:
		enemy.apply_chill(_aff("c_slide_chill") / 100.0, CHILL_TIME)
	if _step_counter and _aff("c_counter_chill") > 0.0:
		enemy.apply_chill(_aff("c_counter_chill") / 100.0, CHILL_TIME)
	if _ctx == "dash" and _aff("c_dash_charge") > 0.0:
		enemy.apply_charge(_aff("c_dash_charge"))
	if jump and _aff("c_jump_charge") > 0.0:
		enemy.apply_charge(_aff("c_jump_charge"))
	if enemy.is_dead:
		return
	var st := enemy.status
	# Burn: Furnace Heart flares a burning finisher target into everything within 3 m
	if _finisher and Game.has_prop("furnace_heart") and st.burning():
		var total: float = st.burn_dps * st.burn_t
		for o in _near(enemy.center(), LEG_RADIUS, enemy):
			o.apply_burn(total, maxf(st.burn_t, 1.0))
			Spells._beam(player.get_parent(), enemy.center(), o.center(), Color(1.0, 0.5, 0.15))
		FX.burst(player.get_parent(), enemy.center(), Color(1.0, 0.5, 0.15), 20, 4.5, 0.14, 2.0, 0.5)
		Sfx.play_at("hit_heavy", enemy.center(), -6.0, 0.75)
	# Poison: Thousand Cuts (plain timed steps stack, the finisher ticks every stack) and Viper's Fall
	if Game.has_prop("thousand_cuts") and st.poisoned():
		if _finisher:
			st._dot(st.poison_tick(), EnemyStatus.C_POISON)
		elif _perfect and _ctx == "":
			enemy.apply_poison(1, _poison_dps())
	if jump and Game.has_prop("vipers_fall"):
		enemy.apply_poison(maxi(1, live_count() / 2), _poison_dps())
	# Chill: Shatterpoint throws shards from a chilled finisher target
	if _finisher and was_chilled and Game.has_prop("shatterpoint"):
		for o in _near(enemy.center(), LEG_RADIUS, enemy):
			_side_hit(o, dmg * 0.3, crit)
			o.apply_chill(0.3, CHILL_TIME)
		FX.burst(player.get_parent(), enemy.center(), EnemyStatus.C_FREEZE, 22, 5.0, 0.1, 0.0, 0.5)
		Sfx.play_at("hit_crystal", enemy.center(), -2.0, 1.2)
	# Precision: Needlepoint refunds stamina on a dash strike at an exposed enemy (once a step)
	if was_exposed and _ctx == "dash" and Game.has_prop("needlepoint") and not _needle_done:
		_needle_done = true
		player.stamina = minf(player.stamina + 1.0, player._stamina_max())


## Once per step: a Flawless hit shocks enemies near the one it struck; a counter heals. Legendary:
## Thunderfall (jump strikes), Grounding Plate and Cold Snap (counter strikes).
func _gem_on_step(landed: Array, dmg: float) -> void:
	if _step_counter and _aff("c_mend") > 0.0:
		player.health_component.heal(_aff("c_mend"))
	if not landed.is_empty() and dmg > 0.0:
		var tgt: Enemy = landed[0]
		if _ctx in ["air", "down"] and Game.has_prop("thunderfall"):
			Spells._beam(player.get_parent(), tgt.center() + Vector3.UP * 8.0, tgt.center(), EnemyStatus.C_CHARGE)
			var hit := {tgt: 1}
			for o in _near(tgt.center(), 5.0, tgt):
				if o.status.charged():
					EnemyStatus.arc(tgt, o, dmg * 0.4, player, hit)
			Sfx.play_at("chain_spark", tgt.center(), -2.0, 0.8)
		if _step_counter and Game.has_prop("grounding_plate"):
			var hit2 := {}
			var any := false
			for o in _near(player.global_position, 4.0, null):
				if o.status.charged() and not hit2.has(o):
					EnemyStatus.arc(tgt, o, dmg * 0.5, player, hit2)
					any = true
			if any:
				Sfx.play_at("chain_spark", tgt.center(), -3.0, 1.1)
	if _step_counter and Game.has_prop("cold_snap"):
		for o in _near(player.global_position, LEG_RADIUS, null):
			o.apply_chill(0.3, CHILL_TIME)
		FX.burst(player.get_parent(), player.global_position + Vector3.UP * 0.5, EnemyStatus.C_CHILL, 18, 4.0, 0.1, 0.0, 0.5)
	if _step_grade != 2 or _aff("c_shock") <= 0.0 or landed.is_empty() or dmg <= 0.0:
		return
	var src: Enemy = landed[0]
	var from: Vector3 = src.center()
	var zapped := false
	# arcs pass on through charged enemies (EnemyStatus.arc), and Charge what they hit
	var hit := {}
	for x in landed:
		hit[x] = 1
	for n in player.get_tree().get_nodes_in_group("Enemy"):
		var e := n as Enemy
		if e == null or e.is_dead or hit.has(e) or e.center().distance_to(from) > SHOCK_RADIUS:
			continue
		EnemyStatus.arc(src, e, dmg * _aff("c_shock") / 100.0, player, hit, SHOCK_COLOR)
		zapped = true
	for x in hit.keys():
		if not landed.has(x) and is_instance_valid(x) and not x.is_dead:
			x.apply_charge()
	if zapped:
		Sfx.play_at("chain_spark", from, -6.0)


## Living enemies within `r` of `at` (flat-ish distance between centres), except `skip`.
func _near(at: Vector3, r: float, skip: Enemy) -> Array:
	var out: Array = []
	for n in player.get_tree().get_nodes_in_group("Enemy"):
		var e := n as Enemy
		if e == null or e == skip or e.is_dead or e.center().distance_to(at) > r + e.body_radius:
			continue
		out.append(e)
	return out


## A side hit from a legendary effect (no link, no hold), scored for the string.
func _side_hit(e: Enemy, dmg: float, crit: bool = false) -> void:
	if dmg <= 0.0 or e.is_dead:
		return
	var hp_was: float = e.health_component.health
	var atk := Attack.new(dmg, player, 0.0)
	atk.crit = crit
	e.take_hit(atk)
	_add_score(hp_was - e.health_component.health)


## A poison stack's damage a second for infusions and legendaries (ItemDB: stats.poison_dps).
func _poison_dps() -> float:
	var d := float(Game.stats.get("poison_dps", 0.0))
	return d if d > 0.0 else ItemDB.STATUS_BASE.poison * float(Game.stats.get("tree_power", 1.0))


## How far a movement special surges (dash and slide specials; air and the "down" stab don't).
func _surge_for(time: float = 0.0) -> float:
	var d := 0.0
	if _ctx == "" and _step_counter:
		d = COUNTER_SURGE                            # a plain counter (no strike learned) still gets back in
	elif SURGE.has(_weapon_move(_ctx)):
		d = float(_step.get("surge", SURGE[_weapon_move(_ctx)]))
		if _ctx in ["dash", "slide"] and d > 0.0:
			d += float(Game.stats.get(_ctx + "_surge", 0.0))      # skill tree
	if _ctx == "grapple":
		# Carry the reel speed along the swing direction without adding it twice.
		d = maxf(d, player.velocity.dot(_surge_dir()) * time * (1.0 + _aff("c_carry") / 100.0))
	if d > 0.0:
		# a surge stops where the enemy ahead sits in the middle of your sweet range instead
		# of running into its face (spacing test; it used to stop COUNTER_STOP short, counters only)
		var eye: Vector3 = player.camera.global_position
		var f := _surge_dir()
		for n in player.get_tree().get_nodes_in_group("Enemy"):
			var e := n as Enemy
			if e == null or e.is_dead:
				continue
			var body := _body_at(e, eye)
			var to := (body[0] as Vector3) - eye
			to.y = 0.0
			if to.length() < 0.01 or f.dot(to.normalized()) < 0.85:
				continue
			d = minf(d, maxf(to.length() - float(body[1]) - _sweet_mid(), 0.0))
	return d


## A chain step's lunge: along your movement keys (flat), or forward with none held.
func _lunge_dir() -> Vector3:
	var inp := Input.get_vector("left", "right", "forward", "back")
	if inp.length() < 0.2:
		return _flat_forward()
	var d: Vector3 = player.head.global_transform.basis * Vector3(inp.x, 0.0, inp.y)
	d.y = 0.0
	return d.normalized() if d.length() > 0.01 else _flat_forward()


## The middle of the weapon's sweet range (m from the enemy's body).
func _sweet_mid() -> float:
	var sw: Array = _moveset().get("sweet", SWEET)
	return (float(sw[0]) + float(sw[1])) * 0.5 * float(Game.stats.reach)


## Where you look, flat.
func _surge_dir() -> Vector3:
	var f: Vector3 = -player.camera.global_transform.basis.z
	f.y = 0.0
	return f.normalized() if f.length() > 0.01 else _flat_forward()


## Wind-up progress (0..1). With a wait for the beat (_wind_wait), the weapon first drifts
## WIND_DRIFT of the way from the last swing's end, easing out, then the rest of the wind-up
## plays at natural speed; with no wait it's one eased wind-up.
func _wind_k() -> float:
	if _wind_wait <= 0.0:
		return _ease_in_out(clampf(_t / maxf(_wind_len, 0.001), 0.0, 1.0))
	# drift, then finish the wind-up: two curves that meet at WIND_DRIFT still moving (the slower
	# of the two average speeds), so the weapon never stops dead halfway through the wind-up
	# (a short wait drifts only its share of the way: rushing half the wind-up into a couple of frames
	# snapped the weapon across the screen)
	var t2 := maxf(_wind_len - _wind_wait, 0.001)
	var drift := minf(WIND_DRIFT, _wind_wait / maxf(_wind_len, 0.001))
	var v := minf(drift / _wind_wait, (1.0 - drift) / t2)
	if _t < _wind_wait:
		return _hermite(0.0, drift, 0.0, v * _wind_wait, _t / _wind_wait)
	var u := clampf((_t - _wind_wait) / t2, 0.0, 1.0)
	return _hermite(drift, 1.0, v * t2, 0.0, u)


## Cubic from a to b over u 0..1, starting at slope m0 and ending at slope m1 (per unit u).
func _hermite(a: float, b: float, m0: float, m1: float, u: float) -> float:
	var u2 := u * u
	var u3 := u2 * u
	return (2.0 * u3 - 3.0 * u2 + 1.0) * a + (u3 - 2.0 * u2 + u) * m0 + (-2.0 * u3 + 3.0 * u2) * b + (u3 - u2) * m1


## Recovery after the follow-through, at time t since it ended: one smooth ease from the follow
## pose home across hold + ret. (The weapon used to freeze through the hold, then set off again.)
func _recover_k(t: float) -> float:
	return _ease_in_out(clampf(t / maxf(float(_step.hold) + float(_step.ret), 0.001), 0.0, 1.0))


## Where the weapon rests, as a combo pose: swings start from and return to it. (Viewmodel
## offsets the resting weapon per head, e.g. the sickle sits lower; swings use the normal grip.)
func _idle_pose() -> Array:
	return [viewmodel.rest_offset(), 0.0, 1.0, 1.0]


## A pale ring of cut air round you (spins: shows the strike reaches behind you too).
func _slash_ring() -> void:
	var c: Color = Game.stats.get("gem_color", Color.WHITE)
	FX.slash_ring(player.get_parent(), player.camera.global_position + Vector3.DOWN * 0.55,
			float(Game.stats.reach) * 0.85, Color(0.9, 0.95, 1.0).lerp(c, 0.25))


## Is this shape's wind-up on the other side of the screen from where the blade is now?
func _wrong_side(sh: Dictionary) -> bool:
	var c: float = viewmodel.pose_centre_x()
	var now: float = (_pose[0] as Vector2).x
	var start: float = ((sh.wind as Array)[0] as Vector2).x
	return (now < c) != (start < c)


## A shape mirrored left-right on screen: its path and every pose.
func _flipped(sh: Dictionary) -> Dictionary:
	var f := sh.duplicate(true)
	f.from = Vector2(-(sh.from as Vector2).x, (sh.from as Vector2).y)
	f.to = Vector2(-(sh.to as Vector2).x, (sh.to as Vector2).y)
	for key in ["wind", "strike", "follow"]:
		f[key] = _flip_pose(sh[key])
	if sh.has("path"):
		var path := {}
		for ph in sh.path:
			var mids: Array = []
			for mp in sh.path[ph]:
				mids.append(_flip_pose(mp))
			path[ph] = mids
		f.path = path
	if sh.has("keys"):
		var keys: Array = []
		for kp in sh.keys:
			keys.append([kp[0], _flip_pose(kp[1])])
		f.keys = keys
	return f


func _flip_pose(p: Array) -> Array:
	var c: float = viewmodel.pose_centre_x()
	var idle := rad_to_deg(viewmodel._idle_rot())
	var pos: Vector2 = p[0]
	var out := [Vector2(2.0 * c - pos.x, pos.y), -float(p[1]) - 2.0 * idle, p[2], -float(p[3])]
	if p.size() >= 7:
		out.append_array([p[4], -float(p[5]), p[6]])     # same lean and depth; the wrist rolls the other way
		if Game.swing3d:
			out[3] = p[3]          # the 3D right hand can't mirror: keep its grip (the arm limits do the rest)
	return out


## A ground shockwave in front of you (mace slams), or all round you (shockwave [r, dmg, true]):
## hurts and staggers everything nearby.
func _shockwave() -> void:
	var sw: Array = _step.shockwave
	var radius := float(sw[0])
	var fwd := _flat_forward()
	var around: bool = sw.size() > 2 and bool(sw[2])     # a ring all round you, not a patch in front
	var from := player.global_position + (Vector3.ZERO if around else fwd * 1.7) + Vector3.UP * 0.5
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 4.0, 1)
	var hit := player.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return                                       # nothing to slam into
	var pt: Vector3 = hit.position
	var slain: Array = []
	for node in get_tree().get_nodes_in_group("Enemy"):
		var enemy := node as Enemy
		if enemy == null or enemy.is_dead or enemy.newborn() or enemy.collision_layer == 0 or _hit_ids.has(enemy.get_instance_id()):
			continue
		var d := Vector2(enemy.global_position.x - pt.x, enemy.global_position.z - pt.z)
		if d.length() > radius + enemy.body_radius or absf(enemy.global_position.y - pt.y) > 1.6:
			continue
		var away := Vector3(d.x, 0.0, d.y).normalized() if d.length() > 0.05 else fwd
		var hp_was: float = enemy.health_component.health
		enemy.hit_with.emit(_move_struck())
		var was := kills.before(enemy)
		var res: Dictionary = player.deal_melee_hit(enemy, _keep_word(enemy, float(sw[1]), _luck < player.crit_chance(enemy)), 1.2, away,
			enemy.global_position + Vector3.UP * enemy.body_height * 0.3, 0.6, "hit_heavy", -6.0, false, false, _luck)
		_add_score(hp_was - enemy.health_component.health)
		_hit_ids[enemy.get_instance_id()] = true
		if not enemy.is_dead:
			enemy.stagger(0.3)
			if _finisher:
				enemy.finished.emit()
		else:
			slain.append([was, float(res.get("damage", 0.0)), res.get("crit", false)])
	for k: Array in slain:
		kills.strike(k[0], k[1], k[2])
		_throw_off(k[0].e, Vector3.ZERO, float(_step.dmg))
	FX.dust_ring(player.get_parent(), pt + Vector3.UP * 0.05, radius * (1.0 if around else 0.6))
	Sfx.play_at("land_heavy", pt)
	player.add_shake(0.35)


## Wisp seekers and other "Strikeable" projectiles can be batted away mid-swing.
func _strike_projectiles(a: Vector2, b: Vector2, reach: float) -> void:
	var eye: Vector3 = player.camera.global_position
	var cam_pitch := float(player.camera.rotation.x)
	for node in get_tree().get_nodes_in_group("Strikeable"):
		var n3 := node as Node3D
		if n3 == null or _hit_ids.has(n3.get_instance_id()):
			continue
		var to: Vector3 = n3.global_position - eye
		var dh := Vector2(to.x, to.z).length()
		if dh > reach + 0.6:
			continue
		var ang := _view_angles(to, cam_pitch)
		var r := rad_to_deg(atan2(0.35, maxf(dh, 0.1)))
		var box := Rect2(ang - Vector2(r, r), Vector2(r, r) * 2.0)
		if _seg_rect_dist(a, b, box) <= float(_shape.width) + 4.0:
			_hit_ids[n3.get_instance_id()] = true
			n3.call("struck")


## An enemy as a rectangle in view angles (x: yaw right, y: pitch up). Zero size = out of reach.
func _view_box(enemy: Enemy, eye: Vector3, cam_pitch: float, reach: float) -> Rect2:
	if enemy.parts.is_empty():
		return _box_of(enemy.global_position, enemy.body_radius, enemy.body_height, eye, cam_pitch, reach)
	# a body lying or leaping: all of it that is in reach
	var all := Rect2()
	for at in enemy.parts:
		var box := _box_of(at + Vector3.DOWN * Enemy.PART_RADIUS, Enemy.PART_RADIUS, PART_HEIGHT, eye, cam_pitch, reach)
		if box.size != Vector2.ZERO and box.position.x < 60.0 and box.end.x > -60.0:      # (not one that lies behind you)
			all = box if all.size == Vector2.ZERO else all.merge(box)
	return all


## What a strike meets on this enemy: [the foot of it, radius, height]. For a body that isn't standing (Enemy.parts), the
## part nearest your crosshair among those within your reach.
func _body_at(enemy: Enemy, eye: Vector3) -> Array:
	if enemy.parts.is_empty():
		return [enemy.global_position, enemy.body_radius, enemy.body_height]
	var look := -_aim_basis().z
	var reach := float(Game.stats.reach) + Enemy.PART_RADIUS
	var best := enemy.parts[0]
	var best_s := -INF
	for at in enemy.parts:
		var to := at - eye
		var s := look.dot(to.normalized()) - (10.0 + to.length() if to.length() > reach + 1.0 else 0.0)
		if s > best_s:
			best_s = s
			best = at
	return [best + Vector3.DOWN * Enemy.PART_RADIUS, Enemy.PART_RADIUS, PART_HEIGHT]


func _box_of(foot: Vector3, radius: float, height: float, eye: Vector3, cam_pitch: float, reach: float) -> Rect2:
	var to: Vector3 = foot - eye
	var dh := Vector2(to.x, to.z).length()
	if dh > reach + radius:
		return Rect2()
	var fwd := _flat_forward()
	var right := fwd.cross(Vector3.UP)
	var yaw := rad_to_deg(atan2(to.dot(right), to.dot(fwd)))
	var r := rad_to_deg(atan2(radius, maxf(dh, 0.1)))
	if dh < radius + 0.35:
		r = 80.0                                     # right up against you: it fills the view
	var feet := foot.y - eye.y
	var lo := rad_to_deg(atan2(feet, maxf(dh, 0.1)) - cam_pitch)
	var hi := rad_to_deg(atan2(feet + height, maxf(dh, 0.1)) - cam_pitch)
	return Rect2(Vector2(yaw - r, lo), Vector2(r * 2.0, maxf(hi - lo, 1.0)))


func _view_angles(to: Vector3, cam_pitch: float) -> Vector2:
	var fwd := _flat_forward()
	var right := fwd.cross(Vector3.UP)
	var dh := Vector2(to.x, to.z).length()
	var yaw := rad_to_deg(atan2(to.dot(right), to.dot(fwd)))
	var pitch := rad_to_deg(atan2(to.y, maxf(dh, 0.01)) - cam_pitch)
	return Vector2(yaw, pitch)


## World direction for a point on the blade path (view angles, degrees).
func _view_dir(p: Vector2) -> Vector3:
	var yaw := deg_to_rad(p.x)
	var pitch := deg_to_rad(p.y)
	var local := Vector3(sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch))
	return (_aim_basis() * local).normalized()


## World direction the blade is travelling, for knockback and blood.
func _view_dir_world(t: Vector2) -> Vector3:
	var b: Basis = _aim_basis()
	return (b.x * t.x + b.y * t.y).normalized()


## The camera's orientation without its roll: hits aim along where you look, not the tilt the
## view takes from slides and swings (the swing camera's roll made the mace miss).
func _aim_basis() -> Basis:
	var cam: Camera3D = player.camera
	return cam.global_transform.basis * Basis(Vector3.BACK, -cam.rotation.z)


## Where on the enemy the blade meets it: along the blade's line, on the near side of
## the body, kept within its width and height.
func _contact_point(enemy: Enemy, eye: Vector3, p: Vector2) -> Vector3:
	var dir := _view_dir(p)
	var b := _body_at(enemy, eye)
	var c: Vector3 = b[0]
	var radius: float = b[1]
	var height: float = b[2]
	var to := c - eye
	var dh := Vector2(to.x, to.z).length()
	var flat := maxf(Vector2(dir.x, dir.z).length(), 0.05)
	var reach_h := maxf(dh - radius * 0.7, 0.3)
	var pt := eye + dir * (reach_h / flat)
	var off := Vector2(pt.x - c.x, pt.z - c.z)
	if off.length() > radius:
		off = off.normalized() * radius
	var y := clampf(pt.y, c.y + height * 0.2, c.y + height * 0.95)
	return Vector3(c.x + off.x, y, c.z + off.y)


# ---------------- walls ----------------

func _stop_dist() -> float:
	return clampf(float(Game.stats.reach) * STOP_FRAC, STOP_MIN, STOP_MAX)


## Wall hit along this view direction within `dist` ({} if none). Floors and ceilings don't count.
func _wall_along(p: Vector2, dist: float) -> Dictionary:
	var eye: Vector3 = player.camera.global_position
	var q := PhysicsRayQueryParameters3D.create(eye, eye + _view_dir(p) * dist, 1)
	var hit := player.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty() or absf((hit.normal as Vector3).y) > 0.65:
		return {}
	hit["dist"] = eye.distance_to(hit.position)
	return hit


## Is there an enemy still ahead on the rest of this swing, nearer than `d`?
func _enemy_ahead(from: Vector2, d: float) -> bool:
	var eye: Vector3 = player.camera.global_position
	var cam_pitch := float(player.camera.rotation.x)
	var reach := float(Game.stats.reach) * (float(_shape.get("reach_to", 1.0)))
	for node in get_tree().get_nodes_in_group("Enemy"):
		var enemy := node as Enemy
		if enemy == null or enemy.is_dead:
			continue
		var box := _view_box(enemy, eye, cam_pitch, reach)
		if box.size == Vector2.ZERO:
			continue
		var body := _body_at(enemy, eye)
		var to: Vector3 = (body[0] as Vector3) - eye
		if Vector2(to.x, to.z).length() - float(body[1]) > d:
			continue
		if _seg_rect_dist(from, _shape.to, box) <= float(_shape.width):
			return true
	return false


func _wall_stop(p: Vector2) -> bool:
	var hit := _wall_along(p, _stop_dist())
	if hit.is_empty():
		return false
	if _enemy_ahead(p, float(hit.dist)):
		return false
	_glance(hit)
	return true


func _glance(hit: Dictionary) -> void:
	phase = "glance"
	_t = 0.0
	_freeze = GLANCE_FREEZE
	_freeze_len = GLANCE_FREEZE
	var dir := (_shape.to as Vector2) - (_shape.from as Vector2)
	_glance_dir = dir.normalized() if dir.length() > 0.01 else Vector2(0, -1)
	_from_pose = _pose
	viewmodel.combo_trail(false)
	viewmodel.kick(1.1)
	var pos: Vector3 = hit.position
	var n: Vector3 = hit.normal
	BloodSpray.sparks(player, pos + n * 0.03, n, _view_dir_world(_glance_dir), 1.0)
	Sfx.play_at("glance", pos)
	FX.debris(player.get_parent(), pos + n * 0.06, Color(0.45, 0.4, 0.38, 0.9), 5, 1.4, 0.035, -6.0, 0.45)
	player.add_shake(0.12)
	_roll = clampf(_glance_dir.x * 0.025, -0.03, 0.03)
	step_i = 0
	_ctx = ""
	combo_step = 0
	_held = false


func _glance_anim() -> void:
	var total := GLANCE_TIME + 0.16
	if _t < GLANCE_TIME:
		var k := _t / GLANCE_TIME
		var snap := 1.0 - pow(1.0 - minf(k / 0.3, 1.0), 3.0)
		var settle := 1.0 - smoothstep(0.3, 1.0, k) * 0.55
		var back := snap * settle
		var wob := sin(k * PI * 6.0) * (1.0 - k) * 5.0
		var p0: Vector2 = _from_pose[0]
		var pos := p0 - _glance_dir * Vector2(1, -1) * 42.0 * back + Vector2(wob, wob * 0.4) + Vector2(0, 10) * back
		var rot := float(_from_pose[1]) + _glance_dir.x * 24.0 * back
		_pose = [pos, rot, float(_from_pose[2]) * (1.0 - 0.04 * back), _from_pose[3]]
		if _from_pose.size() >= 7:
			_pose.append_array(_from_pose.slice(4))
		_glance_end = _pose
	else:
		var k := _ease_in_out(clampf((_t - GLANCE_TIME) / (total - GLANCE_TIME), 0.0, 1.0))
		_pose = _lerp_pose(_glance_end, _idle_pose(), k)
	if _t >= total:
		_finish(_buffered)


## Pick the shape that fits the space: the planned one if its path is clear of close walls,
## else its mirror, else the overhead. Shapes without a mirror are always used as planned.
func _pick_shape(planned: String) -> String:
	var m := String(SHAPES[planned].get("mirror", ""))
	if m == "":
		return planned
	var order: Array[String] = [planned, m]
	if not "over" in order:
		order.append("over")
	var best := planned
	var best_clear := -1.0
	var d := _stop_dist()
	for id in order:
		var sh: Dictionary = SHAPES[id]
		var clear := 1.0
		for i in 7:
			var f := i / 6.0
			var p: Vector2 = (sh.from as Vector2).lerp(sh.to, f)
			var hit := _wall_along(p, d)
			if not hit.is_empty():
				var saved := _shape
				_shape = sh
				var shielded := _enemy_ahead(p, float(hit.dist))
				_shape = saved
				if not shielded:
					clear = f
					break
		if clear >= 1.0:
			return id
		if clear > best_clear:
			best_clear = clear
			best = id
	return best


# ---------------- helpers ----------------

func _flat_forward() -> Vector3:
	var f: Vector3 = -player.head.global_transform.basis.z
	f.y = 0.0
	return f.normalized()


func _lerp_pose(a: Array, b: Array, k: float) -> Array:
	if a.size() < 7 and b.size() < 7:
		return [(a[0] as Vector2).lerp(b[0], k), lerpf(a[1], b[1], k), lerpf(a[2], b[2], k), lerpf(a[3], b[3], k)]
	var fa := _full_pose(a)
	var fb := _full_pose(b)
	var out := [(fa[0] as Vector2).lerp(fb[0], k)]
	for i in range(1, 7):
		out.append(lerpf(fa[i], fb[i], k))
	return out


# ---------------- 3D swing paths ----------------
## A pose can carry three more channels for the 3D weapon, after [grip, rot, size, facing]:
##   tilt: degrees the head leans away from you into the scene (without it, the lean follows
##         the swing as before: Weapon3D.BASE_TILT - rot * SWING_TILT)
##   twist: degrees turned about the haft on top of facing (the wrist rolling the edge round)
##   depth: times the usual distance from the eye (< 1 drawn in close, > 1 reaching out)
## A shape's "path" adds in-between poses per phase: {"wind": [...], "strike": [...],
## "follow": [...]}. The weapon follows a smooth curve (Catmull-Rom) through every pose of the
## move, from where it was, through the wind-up, strike and follow-through, so swings arc and
## carry through instead of sliding in straight lines between three poses. Phase timing is
## unchanged (the strike keeps the hit's own easing, so blade and hit stay in step).
var _path_pts: Array = []
var _path_idx := [0.0, 0.0, 0.0]     # where the wind-up, strike and follow-through end in _path_pts


## How far through its path the strike is at u (0..1 of its time); the hit and the drawn
## weapon both use it. 3D swings speed up all the way through contact and hand that speed on
## to the follow-through (whose ease-out starts fast), so the blade carries; the old flat
## swings ease in and out, which stopped the blade dead at the end of the strike.
func _strike_k(u: float) -> float:
	if Game.swing3d and not _is_thrust():     # a thrust's reach grows over the stab: it keeps the old curve
		return u * (0.4 + 0.6 * u)
	return _ease_in_out(u)


## A 3D swing spends more of its beat visibly swinging: the strike lasts Game.swing_len times
## as long (at most STRETCH_MAX of step time), the wind-up and carry a share of that. The beat
## stays the same; there is just less waiting in it (the wind-up drifts less to fill it).
const STRETCH_MAX := 0.26
func _stretched(st: Dictionary) -> Dictionary:
	var L := clampf(Game.swing_len_of(_head()), 1.0, 2.5)
	var d := st.duplicate()
	d.active = minf(float(st.active) * L, maxf(float(st.active), STRETCH_MAX))
	d.wind = float(st.wind) * (1.0 + 0.4 * (L - 1.0))
	d.follow = float(st.follow) * (1.0 + 0.5 * (L - 1.0))
	return d


## Where the camera leans with a 3D swing, -1..1 across (x) and up (y), read by Player each
## frame: a little the other way while winding up (the body coiling), sweeping with the blade
## through the strike, held through the carry, then easing home.
var swing_cam := Vector2.ZERO
func _update_swing_cam() -> void:
	if not Game.swing3d or phase in ["", "charge"]:
		swing_cam = Vector2.ZERO
		return
	var d: Vector2 = (_shape.to as Vector2) - (_shape.from as Vector2)
	d = d / maxf(d.length(), 1.0)
	var k := 0.0
	match phase:
		"wind":
			k = -0.35 * _ease_in_out(clampf(_t / maxf(_wind_len, 0.001), 0.0, 1.0))
		"active", "glance":
			k = lerpf(-0.35, 1.0, _strike_k(clampf(_t / float(_step.active), 0.0, 1.0)))
		"follow":
			k = lerpf(1.0, 0.75, _ease_out(clampf(_t / float(_step.follow), 0.0, 1.0)))
		"hold":
			k = 0.6
		_:
			k = 0.0
	swing_cam = Vector2(d.x, d.y) * k


func _full_pose(p: Array) -> Array:
	if p.size() >= 7:
		return p
	var tilt := clampf(Weapon3D.BASE_TILT - float(p[1]) * Weapon3D.SWING_TILT, Weapon3D.TILT_RANGE.x, Weapon3D.TILT_RANGE.y)
	return [p[0], p[1], p[2], p[3], tilt, 0.0, 1.0]


func _build_path() -> void:
	_path_pts = []
	if not _shape.has("path") or not Game.swing3d:
		return
	var path: Dictionary = _shape.path
	var pts: Array = [_full_pose(_from_pose)]
	var i := 0
	for ph in ["wind", "strike", "follow"]:
		for mp in path.get(ph, []):
			pts.append(_full_pose(mp))
		pts.append(_full_pose(_shape[ph]))
		_path_idx[i] = float(pts.size() - 1)
		i += 1
	_path_pts = pts


## The pose at s along the path (s = index into _path_pts, fractional between poses).
func _path_at(s: float) -> Array:
	var n := _path_pts.size()
	var i := clampi(int(floor(s)), 0, n - 2)
	var t := clampf(s - i, 0.0, 1.0)
	var p0: Array = _path_pts[maxi(i - 1, 0)]
	var p1: Array = _path_pts[i]
	var p2: Array = _path_pts[i + 1]
	var p3: Array = _path_pts[mini(i + 2, n - 1)]
	var out := []
	for c in 7:
		out.append(_catmull(p0[c], p1[c], p2[c], p3[c], t))
	return out


func _catmull(p0, p1, p2, p3, t: float):
	var t2 := t * t
	var t3 := t2 * t
	return 0.5 * ((2.0 * p1) + (p2 - p0) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (3.0 * p1 - p0 - 3.0 * p2 + p3) * t3)


func _ease_in_out(x: float) -> float:
	return x * x * (3.0 - 2.0 * x)


func _ease_out(x: float) -> float:
	return 1.0 - (1.0 - x) * (1.0 - x)


## Shortest distance from segment ab to rectangle r (0 if they touch).
func _seg_rect_dist(a: Vector2, b: Vector2, r: Rect2) -> float:
	var best := INF
	var n := 8 if a.distance_to(b) < 60.0 else 24
	for i in n + 1:
		var p := a.lerp(b, float(i) / n)
		var dx := maxf(maxf(r.position.x - p.x, 0.0), p.x - r.end.x)
		var dy := maxf(maxf(r.position.y - p.y, 0.0), p.y - r.end.y)
		best = minf(best, Vector2(dx, dy).length())
		if best <= 0.0:
			return 0.0
	return best
