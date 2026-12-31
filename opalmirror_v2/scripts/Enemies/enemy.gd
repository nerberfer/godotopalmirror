extends CharacterBody3D
class_name Enemy
## Base for every enemy. Movement decisions live in the StateMachine's states;
## attacks are EnemyAbility states that the Chase/Kite states pick from.
## This script handles physics, sprite animation, shadows, getting hit, dying.
##
## Scene layout expected:
##   Enemy (this)
##   ├─ CollisionShape3D
##   ├─ Sprite              (BillboardSprite)
##   ├─ NavigationAgent3D
##   ├─ HealthComponent
##   └─ StateMachine
##        ├─ EnemyWander, EnemyChase (or EnemyKite)
##        └─ one node per attack (EnemyAbility subclasses)

signal killed(enemy: Enemy)
## A counter (a dodge's or a block's) struck it: emitted for a boss too, which no counter can hold.
signal countered
## The last strike of your combo landed on it (the Sporemother: it throws the spores on your weapon back, PufferBoss).
signal finished
## A strike or spell of yours is landing on it, just before its damage: "dash", "jump" or "slide" when that move made it, else ""
## (the Wisp boss: struck in the air it falls, WispBoss).
signal hit_with(move: String)
## It lost health to this hit (after armour and exposure; status ticks too).
signal hurt(attack: Attack)
## A blow met a part of it that nothing gets through (shut_parts), at that point.
signal blocked(at: Vector3)

const SHARD_SCENE := preload("res://scenes/pickups/shard.tscn")     # XP
const COIN_SCENE := preload("res://scenes/pickups/coin.tscn")
const POTION_SCENE := preload("res://scenes/pickups/potion.tscn")
const SHADOW_TEX := preload("res://assets/sprites/blob_shadow.png")
const PART_DROP_SCENE := preload("res://scenes/pickups/part_drop.tscn")
const BLAST := preload("res://scripts/World/volatile_blast.gd")

## Elite traits: picked at random; any enemy type can roll them.
const ELITE_TRAITS := {
	"swift": {"name": "Swift", "color": Color(0.4, 1.0, 0.85), "desc": "45% faster, attacks more often, winds up quicker."},
	"bulwark": {"name": "Bulwark", "color": Color(0.72, 0.71, 0.7), "desc": "Bigger, double health, hard to knock back."},
	"volatile": {"name": "Volatile", "color": Color(1.0, 0.55, 0.15), "desc": "Explodes on death: back off after the killing blow."},
	"splitting": {"name": "Splitting", "color": Color(0.76, 0.58, 1.0), "desc": "Splits into 2 smaller copies on death."},
	"vampiric": {"name": "Vampiric", "color": Color(0.95, 0.15, 0.3), "desc": "Heals for 60% of the damage it deals."},
	"frenzied": {"name": "Frenzied", "color": Color(1.0, 0.3, 0.2), "desc": "Attacks and recharges abilities twice as fast."},
	"shielded": {"name": "Shielded", "color": Color(1.0, 0.9, 0.82), "desc": "Glass shell blocks the first 4 hits."},
}

@export_group("Stats")
@export var max_health: float = 60.0
@export var walk_speed: float = 1.5
@export var run_speed: float = 3.0
@export var chase_distance: float = 12.0
## Base damage; each ability multiplies this.
@export var attack_damage: float = 12.0
## Minimum pause between any two attacks.
@export var attack_gap: float = 0.6
## Its rhythm (Drayton, Dec 31 2026; notes/enemy-design.md, "Rhythms"): how often it rests short, middling and long after an attack.
@export var rest_odds := Vector3(0.3, 0.45, 0.25)
## Attacks it throws one right after another before a long rest (1: it rests after each).
@export var flurry := 1
## It stands dead still for a time between these before each attack, then goes (0: never).
@export var stillness := Vector2.ZERO
## Global damage tuning on top of floor scaling (+15%; the Geodeback opts out with 1.0).
@export var damage_scale: float = 1.15
@export_range(0.0, 1.0) var knockback_resist: float = 0.0
## How many of the player's combo hits can hold it (delay its attacks) before it breaks free
## and strikes back. -1: from knockback_resist (light 3, medium 2, heavy 1).
@export var poise: float = -1.0
## Pack enemies (scarabs) take turns: while one of the same kind is winding up or on its way in,
## the others don't start an attack.
@export var takes_turns: bool = false
## A floor boss (the Geodeback): never held, staggered or knocked up, wakes only once you're down on its floor,
## and shows the boss bar while it fights (HUD.show_boss).
@export var boss: bool = false
## Attack sequences (a boss's): each is a list of ability names used in that order; one is picked at random once
## the last has run out. Empty: abilities are picked by weight as usual.
@export var sequences: Array = []
var _seq: Array = []
## A boss's hide: the share of a blow (and of status damage) that gets through until its fight opens it up. Its own
## variable because every attack resets damage_taken_mult.
var hide_mult := 1.0
## A row of marks under a boss's health (BossBar), 0..1 each: whatever its fight counts (the Unblinking Sentry's shut
## eyes). `boss_mark_eyes` draws them as eyes closing instead of short bars. (The Geodeback's plates are its PlateShell's.)
var boss_marks: Array[float] = []
var boss_mark_color := Color(1.0, 0.77, 0.32)
var boss_mark_eyes := false
var boss_mark_hot := -1           # the one that flares now (the Unbroken Wisp: the ring your move would stop)
@export var shard_drop: Vector2i = Vector2i(1, 3)
@export_range(0.0, 1.0) var potion_chance: float = 0.12
## Potions were too common: every enemy's chance is scaled by this.
const POTION_DROP_MULT := 0.5

@export_group("Sounds")
## Its own pained voice instead of the generic enemy_hurt, at most every HURT_GAP s (Sfx names; empty: the generic).
@export var hurt_sound := ""
@export var death_sound := ""
## Now and then while it hunts you (every GROWL_GAP s, not while attacking).
@export var growl_sound := ""

@export_group("Body")
@export var body_height: float = 2.0
@export var body_radius: float = 0.4
## Where its body is drawn, while it isn't standing over its own spot (world points along it, PART_RADIUS thick): melee
## hits, spacing and contact go by these instead of the upright body. Empty: it stands. (The Elder Burrower, BurrowerBoss)
var parts := PackedVector3Array()
const PART_RADIUS := 0.5
## Those of them (by index) that are Exposed on their own, while the rest of it isn't (the Thorn Hydra's stuck heads).
var open_parts := {}
## Those of them that nothing gets through (the Thorn Hydra's shut bulb): a blow there does no damage and leaves no status.
var shut_parts := {}
## Where a spell's bolt met one of them (PlayerBolt), only while that blow is dealt; a swing goes by your crosshair.
var struck_at := Vector3.INF
@export var flying: bool = false
@export var hover_height: float = 1.4
@export var shadow_size: float = 1.2

@export_group("Sprite")
## name -> [first_frame, last_frame, fps, loop (optional, default true)]
@export var anims: Dictionary = {"walk": [0, 0, 8.0]}
@export var idle_anim: String = "walk"
## Red tint while winding up attacks. Off for enemies whose wind-up animation says it all.
@export var telegraph_tint: bool = true

const GRAVITY := 9.8
const DUCK_Y := 0.8             # flyers: how high they fly while getting past stone that held them (_note_snag)
const HURT_GAP := 0.7
const WAKE_TIME := 1.3          # s after waking before it may start an attack
const GROWL_GAP := Vector2(5.0, 10.0)
var _hurt_cd := 0.0
var _growl_t := 3.0

var player: Player = null
var is_dead := false
var attack_timer := 0.0           # global gap between attacks
## While true the enemy ignores knockback/stun (charges, spins...).
var unstoppable := false
## While true an ability drives `velocity` directly (leaps, floating): no gravity,
## no hover, no steering from this script.
var kinematic := false
## Damage taken is multiplied by this (e.g. tucked in its shell).
var damage_taken_mult := 1.0
## Display name (elites get trait prefixes).
@export var display_name: String = "Enemy"
var elite_traits: Array = []
var is_minion := false
## How big it is next to its normal self (a Splitting elite's copies 0.62, Bulwark 1.22); the 3D model and its death follow it.
var size := 1.0
## s since a Splitting elite's copy appeared: the swing that killed the elite can't hit it too (see newborn).
var _born_t := INF
const NEWBORN_TIME := 0.6
## Sandbox test dummy: no AI, never attacks, health refills every frame (see make_dummy).
## Standing there like part of the ruin (RoomSurprise): no thinking, eyes shut, off the map, until woken or struck.
var asleep := false
var dummy := false
var _dummy_home := Vector3.ZERO
var base_modulate := Color.WHITE
var shield_hits := 0
const SHIELD_HITS := 4
## Draws its traits and statuses on its body (null without a 3D model).
var looks: EnemyLooks = null
var _slow_t := 0.0
var _slow_f := 0.0
## Burn, Poison, Chill (and its freeze) and Charge, and their Fusions (EnemyStatus).
var status := EnemyStatus.new(self)
var _stun := 0.0
## Stun resistance (anti-stunlock): each real stun builds it, it fades over time, and
## it shortens the next stun. Hit flinches (on_damage) don't build it.
const STUN_RESIST_GAIN := 0.3      # per stun
const STUN_RESIST_MAX := 0.8
const STUN_RESIST_DECAY := 0.2     # per second
const STUN_INTERRUPT := 0.3        # an interrupting stagger at least this long cancels an attack wind-up
var _stun_resist := 0.0
## Combo hold (the player's turn): a landed combo hit delays this enemy's next attack until
## just after the player's next beat. Each hit spends poise; when it runs out the enemy breaks
## free, attacks at once and can't be held for HOLD_BREAK_CD. It still moves (slowly) while held.
const HOLD_BREAK_CD := 3.0
const HOLD_MOVE := 0.45            # move speed while held
## Breaking free (Drayton, Dec 20 2026, from the 3D enemy review): it shrugs the hold off for this long before its
## attack can start, so the enemy's turn reads as a reaction (EnemyModel.break_free shows it) instead of an attack
## out of nowhere.
const BREAK_SHRUG := 0.3
## The 3D model drawn in place of the sprite (EnemyModel sets it), or null for sprite enemies.
var model: Node3D = null
## Breakable armour plates (Geodeback), if the scene has a PlateShell child.
@onready var plate_shell: PlateShell = get_node_or_null("PlateShell") as PlateShell
var _poise := 0.0
var _hold_t := 0.0
var _drag_t := 0.0             # without holds (Game.enemy_holds): s a hit still slows its feet, so it can't slip out of your combo
const DRAG_TIME := 1.1
var _hold_cd := 0.0
## Seconds until the attack it is winding up lands (set by telegraph); the player's dodge
## on this beat primes a counter. Large when nothing is coming.
var strike_in := 99.0            # s until the current attack lands (wind-up, then travel; 99 = nothing coming)
var winding := 0.0               # s of wind-up left (a combo hold cuts a wind-up short, never a charge already running)
var face_lock := Vector3.ZERO     # an attack's locked aim: a 3D model faces this instead of the player (zero = free)
var _launch := 0.0               # an upward kick to apply on the next physics step (knock-up)
var _hard_stun := 0.0          # a real stagger: the AI stops (a hit flinch only stops movement)
var _stun_fx := 0.0
var _knock := Vector3.ZERO
var _yank_by: Node3D = null      # grapple: being dragged toward this
var _yank_t := 0.0
var _yank_v := YANK_SPEED
var _vuln_t := 0.0               # snare hook: takes extra damage for a while
var _vuln_mult := 1.0
var _anim := ""
var _anim_t := 0.0
var _anim_speed := 1.0
var _move_dir := Vector3.ZERO
var _move_speed := 0.0
var _shadow: MeshInstance3D
var _base_glow := 1.0
var _hover_base := INF          # flyers: the floor height they hover over (kept over pits)
var _snag_t := 0.0              # flyers: how long stone has held it while it tries to move (_note_snag)
var _duck_t := 0.0              # ... and how much longer it flies low to get past
var _pit_spot := Vector3.INF    # flyers: a spot over a pit they're holding for a while
var _pit_t := 0.0
var _pit_cd := 0.0

## Over-pit spots (world x/z over sunken pits and chasms, y = the walkway). The dungeon
## fills this each floor; Crystal Wisps sometimes hover out over them so you have to jump.
static var pit_spots: Array[Vector3] = []
const EDGE_DROP := 1.2          # walkers won't step off a drop deeper than this...
const KNOCK_OVER := 11.0        # ...unless knocked this hard (a big hit can still send them over)
const PIT_HOLD_CHANCE := 0.5

## Colour of the blood a melee hit draws (BloodSpray). Set per enemy scene if it shouldn't be red.
@export var blood_color: Color = Color(0.78, 0.04, 0.06)

@onready var sprite: BillboardSprite = $Sprite
@onready var nav: NavigationAgent3D = $NavigationAgent3D
@onready var health_component: HealthComponent = $HealthComponent
@onready var state_machine: StateMachine = $StateMachine


## Extra health for how long combos last now. The Wisp boss has it in its scene's max_health.
func _combo_health() -> float:
	if not boss:
		return Game.combo_health_mult()
	return 1.0 if get_node_or_null("Boss") is WispBoss else Game.boss_combo_mult(get_node_or_null("Eyes") is SentryEyes)


func _ready() -> void:
	add_to_group("Enemy")
	player = get_tree().get_first_node_in_group("Player") as Player
	var hp := max_health * Game.enemy_health_mult() * _combo_health()
	health_component.set_max(hp, hp)
	attack_damage *= Game.enemy_damage_mult() * damage_scale
	# States must decide velocity *before* we move, so run them first.
	state_machine.process_physics_priority = -1
	var reach_pad := hover_height if flying else 0.0
	nav.path_desired_distance = 0.6 + reach_pad
	nav.target_desired_distance = 0.6 + reach_pad
	if not flying:
		# Route points float 0.5 m above the floor, 0.7 where the baked mesh bumps up, and "reached" counts height: a
		# walker stood under such a point for good (a burrower in the crossing). So bring them down to its feet.
		nav.path_height_offset = 0.4
		nav.path_desired_distance = 0.5
	_add_traversal()
	_make_shadow()
	if model:
		looks = EnemyLooks.attach(self, model as EnemyModel)
	play_anim(idle_anim)
	_anim_t = randf() * 2.0
	attack_timer = randf_range(0.3, 1.2)   # don't all attack on the same frame


func _process(delta: float) -> void:
	_tick_weak(delta)
	if body_held():
		return                               # frozen mid-flinch: hold the current frame
	_animate(delta)


## Stopped mid-move by a hit's freeze or by ice: the 3D body holds its pose too (EnemyModel).
func body_held() -> bool:
	return _hitstop_t > 0.0 or status.frozen()


# ---------------- hit-stop ----------------
# A melee hit freezes the enemy for a few hundredths of a second (the attacker's weapon
# freezes too, the rest of the world keeps going). It shakes while frozen, and any
# knockback from the hit starts once it thaws.
var _hitstop_t := 0.0
var _sprite_home := Vector3.INF

func hitstop(time: float) -> void:
	if is_dead and _hitstop_t <= 0.0:
		return
	if _sprite_home == Vector3.INF:
		_sprite_home = sprite.position
	_hitstop_t = maxf(_hitstop_t, time)                # (no white flash: the hit's slash mark shows it)

func _tick_hitstop(delta: float) -> bool:
	if _hitstop_t <= 0.0:
		return false
	_hitstop_t -= delta
	if _hitstop_t > 0.0:
		var amp := 0.05 * clampf(_hitstop_t / 0.06, 0.4, 1.0)
		sprite.position = _sprite_home + Vector3(randf_range(-amp, amp), randf_range(-amp, amp) * 0.5, 0.0)
		velocity = Vector3.ZERO
		return true
	sprite.position = _sprite_home
	return false


## Sandbox test dummy: switch the AI off and make it unkillable. It still flinches, flashes,
## shows damage and is knocked back and pulled like any enemy (so knockback and pulls can be
## checked), then walks back to where it was spawned. One that can't walk (the hub's) is never moved.
func make_dummy() -> void:
	dummy = true
	_dummy_home = global_position
	state_machine.process_mode = Node.PROCESS_MODE_DISABLED
	stop()
	health_component.set_max(1.0e9, 1.0e9)


func doze() -> void:
	asleep = true
	state_machine.process_mode = Node.PROCESS_MODE_DISABLED
	stop()
	if model:
		model.doze(true)


func wake() -> void:
	if not asleep:
		return
	asleep = false
	state_machine.process_mode = Node.PROCESS_MODE_INHERIT
	attack_timer = maxf(attack_timer, WAKE_TIME)
	if model:
		model.doze(false)
	Sfx.play_at("sentry_hurt", center(), 2.0)
	FX.debris(get_parent(), center(), Color(0.78, 0.67, 0.5), 20, 2.0)
	FX.puffs(get_parent(), global_position + Vector3.UP * 0.2, Color(0.78, 0.67, 0.5), 12, 1.6)


func _physics_process(delta: float) -> void:
	_born_t += delta
	if dummy and not is_dead:
		health_component.health = health_component.MaxHealth
	if _tick_hitstop(delta):
		return
	if status.frozen() and not is_dead:
		# frozen by chill: nothing moves or counts down (its wind-up and attack timer pause);
		# damage over time still ticks
		status.tick(delta)
		velocity = Vector3.ZERO
		return
	if attack_timer > 0.0:
		attack_timer -= delta
	if _still_for != "":
		_still_t -= delta
	_claim = maxf(_claim - delta, 0.0)
	_claim_for = _claim_for + delta if _claim > 0.0 else 0.0
	if is_dead:
		velocity = Vector3.ZERO
		return
	_hurt_cd -= delta
	if growl_sound != "":
		_growl(delta)

	_tick_status(delta)
	if kinematic:
		move_and_slide()
		_note_perch()
		if _shadow:
			_shadow.global_position = Vector3(global_position.x, _floor_y() + 0.03, global_position.z)
		return
	if dummy:
		var home := _dummy_home - global_position
		home.y = 0.0
		if home.length() > 0.3:
			move(home, walk_speed)                   # walk back to its spot after a knock
		else:
			stop()
	var horiz := _move_dir * _move_speed * (1.0 - _slow_f if _slow_t > 0.0 else 1.0)
	if _stun > 0.0:
		_stun -= delta
		horiz = _knock
		_knock = _knock.lerp(Vector3.ZERO, clampf(delta * 8.0, 0.0, 1.0))
	if _vuln_t > 0.0:
		_vuln_t -= delta
		if _vuln_t <= 0.0:
			damage_taken_mult /= _vuln_mult
			_vuln_mult = 1.0
	if _yank_t > 0.0:
		_yank_t -= delta
		if _yank_by != null and is_instance_valid(_yank_by):
			var to := _yank_by.global_position - global_position
			to.y = 0.0
			if to.length() > 1.8 + body_radius:
				horiz = to.normalized() * _yank_v
			else:
				_yank_t = 0.0
	if flying:
		horiz = _pit_hover(delta, horiz)
	elif is_on_floor() and horiz.length() > 0.05 and _yank_t <= 0.0 and not (_stun > 0.0 and horiz.length() > KNOCK_OVER):
		horiz = _edge_guard(horiz)
	if _perched:
		horiz = _perch_off                           # it came down on your head: slide off, never stand there
	velocity.x = horiz.x
	velocity.z = horiz.z

	var floor_y := global_position.y
	if flying:
		floor_y = _floor_y()
		# keep the height of the last floor flown over when crossing a pit or chasm, but not over a
		# lower floor you stand on (Drayton, Dec 21 2026: a scarab that dove down from a ledge kept the
		# ledge's height and flew straight back up out of reach)
		if _hover_base == INF or floor_y > _hover_base - 1.0 or _player_down_at(floor_y):
			_hover_base = floor_y
		else:
			floor_y = _hover_base
		var target_y := floor_y + (minf(hover_height, DUCK_Y) if _duck_t > 0.0 else hover_height) + sin(Time.get_ticks_msec() * 0.003 + float(get_instance_id() % 97)) * 0.15
		velocity.y = (target_y - global_position.y) * 4.0
	elif _launch > 0.0:
		velocity.y = _launch                     # knocked up (MeleeCombo "launch" step field)
		_launch = 0.0
	elif not is_on_floor() or _perched:
		velocity.y -= GRAVITY * delta
	else:
		velocity.y = 0.0

	move_and_slide()
	_note_perch()
	if flying and not boss:
		_note_snag(delta, horiz)
	if _shadow:
		_shadow.global_position = Vector3(global_position.x, (floor_y if flying else global_position.y) + 0.03, global_position.z)


# ---------------- helpers used by states ----------------

func move(dir: Vector3, spd: float) -> void:
	dir.y = 0.0
	_move_dir = dir.normalized() if dir.length() > 0.001 else Vector3.ZERO
	_move_speed = spd * (HOLD_MOVE if _hold_t > 0.0 or dragging() else 1.0)

func stop() -> void:
	_move_dir = Vector3.ZERO
	_move_speed = 0.0

## Properly staggered (not just flinching): the state machine pauses the AI.
func is_stunned() -> bool:
	return _hard_stun > 0.0 and not is_dead

func distance_to_player() -> float:
	if player == null:
		return INF
	var d := player.global_position - global_position
	d.y = 0.0
	return d.length()

func direction_to_player() -> Vector3:
	if player == null:
		return Vector3.ZERO              # no player (the title screen's enemy)
	var d := player.global_position - global_position
	d.y = 0.0
	return d.normalized()

## How far above this enemy's floor the player's feet are (negative = below).
func height_gap() -> float:
	if player == null:
		return 0.0
	return (player.global_position.y - 1.0) - floor_point().y

## You've climbed out of this boss's pit (or stand well up over its floor): it waits below. In the air it goes by the ground
## under you, not your feet: bouncing on a boss's head with down stabs counted as having left, and it stood there until it died
## (Drayton, Dec 28 2026).
## Once you've struck it, it fights wherever you are (provoke).
func out_of_pit() -> bool:
	if provoked:
		return false
	const GAP := EnemyWander.BOSS_WAKE_GAP + 1.0
	var gap := height_gap()
	if player == null or absf(gap) <= GAP:
		return false
	if gap < 0.0 or player.is_on_floor():
		return true
	var from := player.global_position
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 30.0, 1))
	return hit.is_empty() or hit.position.y - floor_point().y > GAP

## Launch velocity for a ballistic hop from here to `target`, peaking `apex` m
## above the higher of the two points.
func ballistic_velocity(target: Vector3, apex: float) -> Vector3:
	var p0 := global_position
	var top := maxf(p0.y, target.y) + apex
	var vy := sqrt(2.0 * GRAVITY * (top - p0.y))
	var t := vy / GRAVITY + sqrt(2.0 * GRAVITY * (top - target.y)) / GRAVITY
	var flat := Vector3(target.x - p0.x, 0.0, target.z - p0.z) / maxf(t, 0.1)
	return Vector3(flat.x, vy, flat.z)

func player_alive() -> bool:
	return player != null and player.alive

func center() -> Vector3:
	return global_position + Vector3.UP * body_height * 0.5

## The one of its `parts` the blow being dealt lands on: where a bolt met it, else the one nearest your crosshair within
## your reach (MeleeCombo._body_at's rule).
func part_struck() -> Vector3:
	if struck_at != Vector3.INF or parts.is_empty() or player == null:
		return struck_at
	var eye: Vector3 = player.camera.global_position
	var look: Vector3 = -player.camera.global_basis.z
	var reach := float(Game.stats.reach) + PART_RADIUS
	var best := parts[0]
	var best_s := -INF
	for at in parts:
		var to := at - eye
		var s := look.dot(to.normalized()) - (10.0 + to.length() if to.length() > reach + 1.0 else 0.0)
		if s > best_s:
			best_s = s
			best = at
	return best

## Point on the floor directly below the enemy.
func floor_point() -> Vector3:
	var p := global_position
	p.y = _floor_y() if flying else global_position.y
	return p

## The floor under it wherever it is: a walker in the air (mid-leap, knocked up) too, where floor_point is its own feet.
func floor_below() -> float:
	return global_position.y if is_on_floor() and not flying else _floor_y()

func can_see_player() -> bool:
	if player == null:
		return false
	var q := PhysicsRayQueryParameters3D.create(center(), player.global_position + Vector3.UP * 0.8, 1)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()

const FLY_OVER := 1.2            # m its way along the floor may end short of you before a flyer leaves it
const FLY_EDGE := 4.5            # m out from that edge it keeps going without seeing you (over half a bridge's gap)

func path_direction_to_player() -> Vector3:
	nav.target_position = player.global_position
	var next := nav.get_next_path_position()
	if flying:                                   # no floor all the way to you (an abyss, a hanging platform): straight across,
		var end := nav.get_final_position()      # from where it sees you or from the floor's last edge
		var short := Vector2(end.x - player.global_position.x, end.z - player.global_position.z).length()
		if short > FLY_OVER and (can_see_player() or Vector2(end.x - global_position.x, end.z - global_position.z).length() < FLY_EDGE):
			return direction_to_player()
	var d := next - global_position
	d.y = 0.0
	if d.length() < 0.05:
		return direction_to_player()
	return d.normalized()

const REST_SHORT := 0.5          # s: on you again right away
const REST_LONG := 2.3           # s: a long opening
const REST_FLURRY := 0.25        # s between the attacks of a flurry...
const REST_AFTER := 2.8          # ...and after it
const HURT := 0.5                # under this share of its health...
const HURT_REST := 0.65          # ...its rests are this much shorter, and never long
var _rest := 1                   # the last rest: 0 short, 1 middling, 2 long
var _flurried := 0               # attacks of this flurry so far


## s before it may start its next attack: uneven, but never two short or two long in a row.
func next_rest() -> float:
	var hurt := health_component.health < health_component.MaxHealth * HURT
	var k := HURT_REST if hurt else 1.0
	if flurry > 1:
		_flurried += 1
		if _flurried < flurry:
			for ab in _abilities():              # it has something to go on with: point blank, that may be the same attack again
				if ab != state_machine.current_state or distance_to_player() < ab.min_range:
					ab._cd = 0.0
			return REST_FLURRY
		_flurried = 0
		return REST_AFTER * k
	var short := 0.0 if _rest == 0 else rest_odds.x * (0.5 if Game.floor_num <= 1 else 1.0)
	var long := 0.0 if _rest == 2 or hurt else rest_odds.z
	var roll := randf() * (short + rest_odds.y + long)
	_rest = 0 if roll < short else 2 if roll < short + long else 1
	return REST_SHORT if _rest == 0 else ([0.0, EnemyAbility.OPENING, REST_LONG][_rest] * k)


## The attack that just ended was a long opening by itself: the flurry is over, and it rests `rest` s.
func flurry_over(rest: float) -> void:
	if boss or flurry <= 1:
		return
	_flurried = 0
	attack_timer = rest


var _still_t := -1.0             # s of standing still left (-1: it isn't)
var _still_for := ""             # the attack that comes after
const STILL_WAIT := 1.5          # s longer it stays still at most, for another enemy's attack to pass

## Dead still before it strikes: nothing is coming yet, so nothing shows that it is but the stillness.
func still() -> bool:
	return _still_t > -STILL_WAIT and _still_for != ""


func _end_still() -> void:
	if _still_for != "":
		_still_for = ""
		play_anim(idle_anim)


## Weighted random pick among attacks that are off cooldown and in range.
## Returns the ability's node name, or "" if none fit right now.
func pick_ability(allowed: Array[String] = []) -> String:
	if attack_timer > 0.0 or _hold_t > 0.0 or not player_alive():
		return ""
	if _still_for != "":
		if _still_t > 0.0:
			return ""
		allowed = [_still_for]
		if not still() or not (state_machine.get_node(_still_for) as EnemyAbility).usable(distance_to_player(), can_see_player()):
			_end_still()                         # you got out of its reach, or it waited too long: something else
			return ""
	if allowed.is_empty() and not sequences.is_empty():
		if _seq.is_empty():
			_seq = (sequences.pick_random() as Array).duplicate()
		allowed = [String(_seq[0])]
	var dist := distance_to_player()
	var sees := can_see_player()
	var options: Array[EnemyAbility] = []
	var total := 0.0
	for child in state_machine.get_children():
		var ab := child as EnemyAbility
		if ab and (allowed.is_empty() or String(ab.name) in allowed) and ab.usable(dist, sees):
			options.append(ab)
			total += ab.weight
	if options.is_empty():
		if boss and height_gap() > EnemyWander.BOSS_WAKE_GAP + 1.0:
			_seq.clear()                         # you're up out of that one's reach: try another sequence
		return ""
	if _claim > 0.0:                             # it is waiting its turn: for that attack, not another
		var waiting := options.filter(func(o: EnemyAbility) -> bool: return o.alone)
		if not waiting.is_empty():
			options.assign(waiting)
			total = 0.0
			for ab in options:
				total += ab.weight
	var roll := randf() * total
	var pick: EnemyAbility = options.back()
	for ab in options:
		roll -= ab.weight
		if roll <= 0.0:
			pick = ab
			break
	if pick.alone and _claim_for < CLAIM_MAX and not floor_taken() and not _floor_free():
		_claim = CLAIM                           # it wants you to itself: next, once the attacks under way are over
		return ""
	if stillness.y > 0.0 and _still_for == "":
		_still_for = pick.name
		_still_t = randf_range(stillness.x, stillness.y)
		play_anim(idle_anim, 0.12)               # (it all but stops breathing)
		return ""
	if not _group_clear(pick.windup) or not _dodge_clear(pick) or not _my_turn(pick):
		return ""                                # someone else's attack lands about then: wait a moment
	_claim = 0.0
	_still_for = ""
	_take_turn(pick)
	if not _seq.is_empty() and String(_seq[0]) == String(pick.name):
		_seq.pop_front()
	_ability_sound(pick)
	return pick.name


## An attack that needs you to itself (EnemyAbility.alone): once it wants to start, the others start nothing new, and it goes when
## those under way are over. (Drayton asked that it hold off until it is the only enemy on you, "unless you think there is a better
## way": leaving one weak enemy alive would have switched it off for good.)
const CLAIM := 0.6               # s a claim lasts unless it is renewed: it lapses if you get out of range
const CLAIM_MAX := 5.0           # s it waits at most
var _claim := 0.0
var _claim_for := 0.0

func holds_floor() -> bool:
	if is_dead or not player_alive():
		return false
	var ab := state_machine.current_state as EnemyAbility
	return _claim > 0.0 or ab != null and ab.alone and winding > 0.0


## Someone else has you to itself now.
func floor_taken() -> bool:
	for n in get_tree().get_nodes_in_group("Enemy"):
		var e := n as Enemy
		if e and e != self and not e._paused() and e.holds_floor():
			return true
	return false


## Nobody else is in the middle of an attack, and no shot is about to reach you.
func _floor_free() -> bool:
	for n in get_tree().get_nodes_in_group("Enemy"):
		var e := n as Enemy
		if e and e != self and not e.is_dead and not e._paused() and e.state_machine.current_state is EnemyAbility and e.state_machine.current_state.name != "Grounded":
			return false
	for n in get_tree().get_nodes_in_group("EnemyShot"):
		if n.has_method("eta") and float(n.eta(player)) < 3.0:
			return false
	return true


## The floor stops enemies far from you (Dungeon). One you left in the middle of an attack isn't about to land it: it used to
## keep every other enemy from attacking until you came back (Dec 29 2026).
func _paused() -> bool:
	return process_mode == Node.PROCESS_MODE_DISABLED


## Groups take turns (Drayton, Dec 2026): attacks from different enemies land at least
## EnemyAbility.GROUP_GAP apart, so a counter doesn't walk straight into the next hit, and a pack
## (takes_turns) sends one at a time. `land`: when this attack would land (its wind-up).
func _group_clear(land: float) -> bool:
	if floor_taken():
		return false
	for n in get_tree().get_nodes_in_group("Enemy"):
		var e := n as Enemy
		if e == null or e == self or e.is_dead or e.strike_in > 50.0 or e._paused():
			continue
		if takes_turns and e.scene_file_path == scene_file_path:
			return false                         # a pack-mate is already coming
		if absf(e.strike_in - land) < EnemyAbility.GROUP_GAP:
			return false
	return true


## A group fights in turns (Drayton, Dec 28 2026, with holds gone: "i definitely would want there to be logic behind these attacks
## though and i wouldn't want the player to feel like they were up against undodgeable spam"). However many there are, their
## attacks reach you TURN_GAP apart, a swing's time. After TURN_RUN of them in a row comes a breather, TURN_REST long. The
## one you are hitting goes first, the one that went last lets the others go, and one you can't see waits longer. Not bosses: they have their own rhythm.
const TURN_GAP := 1.6            # s between two enemies' attacks reaching you: a swing, and time to get back to it
const TURN_RUN := 2              # this many without a pause between them...
const TURN_REST := 3.0           # ...then at least this long to the next
const TURN_AGAIN := 0.6          # s more for the one that went last, and while the one you are hitting is about to answer
const TURN_UNSEEN := 0.6         # s more for one out of your view
const TURN_VIEW := 0.5           # (cos: 60 degrees to either side of where you look)
const TURN_KEEP := 6.0           # s an attack that has landed is remembered
static var turns: Array = []     # [when it reaches you, whose], oldest first, times on `_clock`
var _turn: Array = []            # the last of them that is this one's: it follows the attack while it is on its way


static func _clock() -> float:
	return Engine.get_physics_frames() / float(Engine.physics_ticks_per_second)


func _in_view() -> bool:
	var head := player.get_node_or_null("Head") as Node3D
	if head == null:
		return true
	var look := -head.global_transform.basis.z
	look.y = 0.0
	var to := global_position - player.global_position
	to.y = 0.0
	return look.normalized().dot(to.normalized()) > TURN_VIEW


func _company() -> bool:
	for n in get_tree().get_nodes_in_group("Enemy"):
		var e := n as Enemy
		if e and e != self and not e.is_dead and not e.dummy and not e._paused() and e.state_machine and not (e.state_machine.current_state is EnemyWander):
			return true
	return false


## Someone else is under your blows and ready to answer them.
func _other_struck() -> bool:
	for n in get_tree().get_nodes_in_group("Enemy"):
		var e := n as Enemy
		if e and e != self and not e.is_dead and not e._paused() and e._drag_t > 0.0 and e.attack_timer <= 0.0 and not (e.state_machine.current_state is EnemyAbility):
			return true
	return false


func _my_turn(ab: EnemyAbility) -> bool:
	if boss or Game.enemy_holds:
		return true
	var now := _clock()
	turns = turns.filter(func(t: Array) -> bool: return t[0] > now - TURN_KEEP)
	var others := turns.filter(func(t: Array) -> bool: return t[1] != get_instance_id())
	if others.is_empty() and not _company():
		return true                              # alone, it keeps its own rhythm
	var land := now + ab.lands_in()
	var before := turns.filter(func(t: Array) -> bool: return t[0] <= land)
	before.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var gap := TURN_GAP + (0.0 if _in_view() else TURN_UNSEEN)
	if _drag_t <= 0.0 and (_other_struck() or not before.is_empty() and before.back()[1] == get_instance_id()):
		gap += TURN_AGAIN
	var run := 0
	for i in before.size():
		run = run + 1 if i > 0 and before[i][0] - before[i - 1][0] < TURN_REST else 1
	if run >= TURN_RUN:
		gap = maxf(gap, TURN_REST)
	for t: Array in turns:
		if land - t[0] < gap and t[0] - land < TURN_GAP:
			return false
	return true


func _take_turn(ab: EnemyAbility, land := -1.0) -> void:
	_turn = [_clock() + (land if land >= 0.0 else ab.lands_in()), get_instance_id()]
	turns.append(_turn)


## Keeps the turn's time true while the attack is on its way (a dive, a burrow and a charge only know as they go).
func _track_turn() -> void:
	if _turn.is_empty() or strike_in > 50.0 or strike_in < 0.0:
		return
	var ab := state_machine.current_state as EnemyAbility
	_turn[0] = _clock() + strike_in + (ab.lands_in() - ab.windup if ab and winding > 0.0 else 0.0)


## Two enemies never ask for a jump and then a slide, or the other way round, faster than you can do both (Drayton, Dec 29
## 2026, with the pairings): you must land before you can slide, and get up before you can jump.
func _dodge_clear(ab: EnemyAbility, at := -1.0) -> bool:
	var mine := ab.only_move()
	if mine == "":
		return true
	var land := at if at >= 0.0 else ab.lands_in()
	var company := false
	for n in get_tree().get_nodes_in_group("Enemy"):
		var e := n as Enemy
		if e == null or e == self or e.is_dead or e._paused():
			continue
		company = true
		var its := e.state_machine.current_state as EnemyAbility
		if its and (e.winding > 0.0 or e.strike_in < 50.0) and not _apart(mine, land, its.only_move(), e.winding + its.lands_in() - its.windup if e.winding > 0.0 else e.strike_in):
			return false
	if company:                                  # (one that fights alone times its own shots)
		for n in get_tree().get_nodes_in_group("EnemyShot"):
			var by = n.get("dodged_by")
			if by is Array and n.has_method("eta") and not _apart(mine, land, EnemyAbility.the_move(by), n.eta(player)):
				return false
	return true


func _apart(mine: String, land: float, other: String, other_land: float) -> bool:
	if other == "" or other == mine or other_land > 50.0:
		return true
	return land - other_land >= EnemyAbility.SWITCH_GAP[other] if land >= other_land else other_land - land >= EnemyAbility.SWITCH_GAP[mine]


## Sound for an ability starting, by its script (ab_stomp.gd -> golem_stomp ...).
const ABILITY_SOUNDS := {"ab_burrow": "burrow",
	"ab_spore": "spore_puff", "ab_snare": "vine_lash", "ab_hop": "toad_croak", "ab_tongue": "toad_slurp", "ab_toad_swipe": "toad_swish",
	"ab_leap": "toad_leap", "ab_eruption": "crystal_eruption", "ab_dive": "scarab_buzz"}

func _ability_sound(ab: Node) -> void:
	var key := String(ab.get_script().resource_path).get_file().get_basename()
	if ABILITY_SOUNDS.has(key):
		Sfx.play_at(ABILITY_SOUNDS[key], global_position + Vector3.UP * 0.5, 0.0, (ab as EnemyAbility).start_pitch)

## Did the last move bump into level geometry (not the player / other enemies)?
## Returns the wall normal, or Vector3.ZERO.
func wall_hit_normal() -> Vector3:
	for i in get_slide_collision_count():
		var c := get_slide_collision(i)
		var n := c.get_normal()
		if absf(n.y) < 0.5 and not (c.get_collider() is CharacterBody3D):
			return n
	return Vector3.ZERO

## The growl while it hunts you: only while chasing (an attack has its own cue) and in earshot.
func _growl(delta: float) -> void:
	_growl_t -= delta
	if _growl_t > 0.0:
		return
	_growl_t = randf_range(GROWL_GAP.x, GROWL_GAP.y)
	if player_alive() and state_machine and state_machine.current_state is EnemyChase \
			and global_position.distance_to(player.global_position) < 22.0:
		Sfx.play_at(growl_sound, center())


## Deal damage to the player from this enemy.
func hit_player(mult: float, knockback: float = 4.0) -> void:
	if player_alive():
		var cur := state_machine.current_state if state_machine else null
		var dodges: Array = (cur as EnemyAbility).dodged_by if cur is EnemyAbility else []
		var before := player.health_component.health
		if not strike_player(player, attack_damage * mult, self, knockback, dodges):
			return                               # the right move at the right time: avoided, counter primed
		if cur is EnemyAbility and (cur as EnemyAbility).breaker and player.health_component.health < before:
			player.melee.break_string()          # a combo breaker: this one ends your string
		if "vampiric" in elite_traits:
			var dealt := before - player.health_component.health
			if dealt > 0.0:
				health_component.heal(dealt * 0.6)
				EnemyLooks.drain(get_parent(), player.global_position + Vector3.UP * 0.8, center(), EnemyLooks.C_BLOOD, 14)
				DamageNumber.spawn(get_parent(), center() + Vector3.UP * 0.6, dealt * 0.6, DamageNumber.HEAL_COLOR)

## Every enemy hit on the player goes through here (abilities via hit_player; projectiles, spikes and
## rings directly), so dodges apply to all of them. You are in the attack's hitbox when this is called:
## a listed move (MeleeCombo.try_dodge) made just before avoids it and primes a counter; stepping out
## of range just means this is never called (avoided, no counter). Returns true if the hit landed.
static func strike_player(p: Player, dmg: float, src: Node3D, knock: float, dodges: Array, window: float = -1.0) -> bool:
	if p == null or not p.alive:
		return false
	if p.melee.try_dodge(dodges, MeleeCombo.DODGE_TIME if window < 0.0 else window):
		return false
	# a dash doesn't get you out of this one: skip only its i-frames, not post-hit or other protection
	p.health_component.damage(Attack.new(dmg, src, knock), "dash" not in dodges)
	return true

## Walkers stop at ledges and pit edges instead of stepping off (they take the ramps).
## Tries sliding along the edge first, so they don't just freeze.
func _edge_guard(horiz: Vector3) -> Vector3:
	if collision_mask & BossIsland.FENCE:
		return horiz                     # (the island's fence stops it, and turns a roll)
	if _drop_ahead(horiz):
		# slide along the edge: keep only the component that doesn't lead over it
		var ax := Vector3(horiz.x, 0.0, 0.0)
		var az := Vector3(0.0, 0.0, horiz.z)
		if ax.length() > 0.05 and not _drop_ahead(ax):
			return ax
		if az.length() > 0.05 and not _drop_ahead(az):
			return az
		return Vector3.ZERO
	return horiz


func _drop_ahead(dir: Vector3) -> bool:
	var probe := global_position + dir.normalized() * (body_radius + 0.45)
	# start the ray well up: stairs ahead can rise ~0.7 m by the probe, and a ray starting
	# under the slope would miss it and see a drop
	var q := PhysicsRayQueryParameters3D.create(probe + Vector3.UP * 1.3, probe + Vector3.DOWN * EDGE_DROP, 1)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


## Crystal Wisps (flyers) now and then drift out over a nearby pit and hold there,
## so you have to jump (or grapple, or cast) to reach them.
func _pit_hover(delta: float, horiz: Vector3) -> Vector3:
	if pit_spots.is_empty() or player == null:
		return horiz
	if _pit_t > 0.0:
		_pit_t -= delta
		var to := _pit_spot - global_position
		to.y = 0.0
		if to.length() > 0.4:
			return to.normalized() * maxf(_move_speed, 3.0)
		return Vector3.ZERO
	_pit_cd -= delta
	if _pit_cd > 0.0:
		return horiz
	_pit_cd = randf_range(5.0, 9.0)
	if randf() > PIT_HOLD_CHANCE:
		return horiz
	var best := Vector3.INF
	var best_d := INF
	for sp in pit_spots:
		var d := Vector2(sp.x - global_position.x, sp.z - global_position.z).length()
		var dp := Vector2(sp.x - player.global_position.x, sp.z - player.global_position.z).length()
		if d < 10.0 and dp > 3.0 and dp < 12.0 and absf(sp.y - global_position.y) < 5.0:
			var score := d + randf() * 4.0
			if score < best_d:
				best_d = score
				best = sp
	if best != Vector3.INF:
		_pit_spot = best
		_pit_t = randf_range(3.0, 5.0)
	return horiz


## Is it resting on the player's head? Enemies collide with the player, so one that comes down on you
## (a toad's hop, a leap, a knock) used to count you as floor and stand there (Drayton, Dec 18 2026).
## While perched it slides off sideways, away from your middle, and keeps falling.
const PERCH_SLIDE := 7.0           # m/s it slides off at
var _perched := false
var _perch_off := Vector3.ZERO

func _note_perch() -> void:
	_perched = false
	for i in get_slide_collision_count():
		var c := get_slide_collision(i)
		if c.get_collider() is Player and c.get_normal().y > 0.35:
			var away := global_position - (c.get_collider() as Node3D).global_position
			away.y = 0.0
			if away.length() < 0.05:
				away = -direction_to_player() if _perch_off == Vector3.ZERO else _perch_off
				away.y = 0.0
			if away.length() < 0.05:
				away = Vector3.FORWARD
			_perch_off = away.normalized() * PERCH_SLIDE
			_perched = true
			return


## Flyers: the player stands on (or below) this floor height, so it isn't a pit to keep height over.
func _player_down_at(floor_y: float) -> bool:
	return player != null and player.global_position.y - 1.0 < floor_y + 1.0

## Flyers: held by stone while trying to move (jammed where a fallen block leans out over the way), so fly low for a
## while. Routes are only clear up to 2 m, a walker's height, and a scarab hovers above that.
func _note_snag(delta: float, want: Vector3) -> void:
	_duck_t = maxf(0.0, _duck_t - delta)
	var got := get_real_velocity()
	var held := is_on_wall() and _stun <= 0.0 and want.length() > 1.0 and Vector2(got.x, got.z).length() < want.length() * 0.3
	_snag_t = _snag_t + delta if held else 0.0
	if _snag_t > 0.5:
		_snag_t = 0.0
		_duck_t = 1.5

## Flyers: hover over the floor below now, forgetting a higher floor kept over a pit (after a dive).
func reset_hover_base() -> void:
	_hover_base = _floor_y() if flying else INF

func _floor_y() -> float:
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 0.5, global_position + Vector3.DOWN * 6.0, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return hit.position.y if not hit.is_empty() else global_position.y - hover_height

## Each enemy type gets a way to reach you on (or come down from) platforms.
func _add_traversal() -> void:
	if boss:
		return                           # a boss stays in its arena
	var ab: EnemyAbility = null
	var path := scene_file_path
	if path.contains("opalbuster") or path.contains("toad_leaper"):
		ab = AbLeap.new()
	elif path.contains("geodeback"):
		ab = AbSpinRise.new()
	elif path.contains("wisp"):
		ab = AbBlink.new()
	if ab == null:
		return
	ab.name = "Traverse"
	state_machine.add_child(ab)
	state_machine.states["traverse"] = ab
	ab.Transitioned.connect(state_machine.on_child_transitioned)


func _make_shadow() -> void:
	_shadow = MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(shadow_size * 2.0, shadow_size * 1.3)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_texture = SHADOW_TEX
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	plane.material = mat
	_shadow.mesh = plane
	_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_shadow)
	_shadow.top_level = true


# ---------------- sprite animation ----------------

var _anim_made_for := 0.0        # the wind-up the clip playing was made for (0: the one it plays with; EnemyModel)

func play_anim(anim_name: String, speed: float = 1.0, restart: bool = false) -> void:
	_anim_made_for = 0.0
	if not anims.has(anim_name):
		anim_name = idle_anim
	if anim_name != _anim or restart:
		_anim = anim_name
		_anim_t = 0.0
	_anim_speed = speed

## Plays a one-shot animation whose 3rd frame (the "impact" frame) lands
## exactly `windup` seconds from now. Attack sheets are drawn that way.
func play_attack_anim(anim_name: String, windup: float, impact_frame: int = 2) -> void:
	play_anim(anim_name, float(impact_frame) / maxf(windup, 0.05), true)
	var ab := state_machine.current_state as EnemyAbility if state_machine else null
	if ab:
		_anim_made_for = ab.clip_windup

func _animate(delta: float) -> void:
	if not anims.has(_anim):
		return
	var a: Array = anims[_anim]
	var first: int = a[0]
	var count: int = int(a[1]) - first + 1
	_anim_t += delta * _anim_speed
	var idx := int(_anim_t * float(a[2]))
	var loops: bool = a[3] if a.size() > 3 else true
	sprite.frame = first + (idx % max(count, 1) if loops else mini(idx, count - 1))

## Red tint + glowing eyes while winding up an attack.
func telegraph(time: float) -> void:
	strike_in = time
	winding = time
	if not telegraph_tint:
		return
	var tw := create_tween()
	# a 3D model doesn't turn red (it hid the model and said nothing about which move to use); its glowing
	# parts build up instead
	if model == null:
		tw.tween_property(sprite, "modulate", Color(1.6, 0.75, 0.7), time * 0.8)
	tw.parallel().tween_property(sprite, "glow", 3.0, time * 0.8)

# ---------------- exposed ----------------
## Precision's status (Drayton, Dec 16 2026; it replaced weak-spot bands and headshots): an exposed
## enemy takes EXPOSED_DAMAGE_MULT damage over the whole body (more with the exposed-damage
## amplifier), War Pick precision steps crit on it, and red light pulses on its edges (EnemyLooks),
## fading over the last EXPOSURE_FADE s. It never stops the enemy acting. Its own openings (Sentry
## vent, Burrower surfacing, Toad throat) expose it as designed (`natural`); items and gems
## (`expose`) can't expose it again for EXPOSE_CD s after an exposure ends, so it can't stay up.
const EXPOSED_DAMAGE_MULT := 1.3
const EXPOSE_CD := 3.0
const KILL_WINDOW := 2.0         # Kill Window (skill tree): this instead for its first second
var _weak_t := 0.0
var _weak_age := 0.0             # s since this exposure began
var _expose_cd := 0.0
var _fall_t := 0.0             # s left of a boss's fall (expose_fallen)
const EXPOSURE_COLOR := Color(1.0, 0.28, 0.20)
const EXPOSURE_FADE := 0.3

func exposed() -> bool:
	return _weak_t > 0.0 and not is_dead

## 1 while Exposed, falling to 0 over its last EXPOSURE_FADE s: how strongly EnemyLooks shows it.
func exposed_left() -> float:
	return clampf(_weak_t / EXPOSURE_FADE, 0.0, 1.0) if exposed() else 0.0

## For the blow being dealt: all of it is Exposed, or the part the blow lands on is.
func exposed_here() -> bool:
	return exposed() or not is_dead and not open_parts.is_empty() and open_parts.has(parts.find(part_struck()))

## The blow being dealt lands on a part nothing gets through.
func sealed_here() -> bool:
	return not shut_parts.is_empty() and shut_parts.has(parts.find(part_struck()))

## Expose for `time` s (the exposure-time amplifier adds to item sources). Returns false while on
## cooldown. `natural`: the enemy's own opening, which ignores the cooldown and the amplifier.
func expose(time: float, natural: bool = false) -> bool:
	if is_dead or time <= 0.0:
		return false
	if not natural:
		var fx: Object = player.skill_fx if player else null
		if _expose_cd > 0.0 and not exposed() and not (fx and fx.unmask()):
			return false
		time = (time + EnemyStatus.amp("expose_time")) * EnemyStatus.linger()
		if fx:
			fx.on_expose(self)
	var was := exposed()
	if not was:
		_weak_age = 0.0
	_weak_t = maxf(_weak_t, time)
	sprite.set_outline(EXPOSURE_COLOR)
	if not was:
		status.on_exposed()
	return true

## Kept for the enemy abilities' openings.
func expose_weak(time: float) -> void:
	expose(time, true)

## A boss brought down by its own fight (the Scarab Queen on her back, the Wisp crashed...): Exposed for `time` s, and its
## health bar gold for as long (BossBar). No other exposure turns the bar.
func expose_fallen(time: float) -> void:
	_fall_t = maxf(_fall_t, time)
	expose(time, true)

func fallen() -> bool:
	return _fall_t > 0.0 and exposed()

## How much of your blows its hide, rings or shell keep off its health right now, 0..1 (BossBar turns to steel by it).
## Not while it is out of reach altogether (under the sand), and not the Thorn Hydra: its heads always take full damage.
func guarded() -> float:
	if is_dead or collision_layer == 0:
		return 0.0
	var through := damage_taken_mult * hide_mult
	if plate_shell:
		through *= plate_shell.lets_through()
	return clampf(1.0 - through, 0.0, 1.0)

## What a blow of `dmg` would take off its health right now.
func damage_from(dmg: float) -> float:
	if shield_hits > 0 or sealed_here():
		return 0.0
	return dmg * damage_taken_mult * hide_mult * exposure_damage_multiplier(true) * (plate_shell.lets_through() if plate_shell else 1.0)

var weak_hits := 0  # Counted by the Sentry QA.

func close_weak() -> void:
	if _weak_t > 0.0:
		_expose_cd = EXPOSE_CD
	_weak_t = 0.0
	_fall_t = 0.0
	sprite.set_outline(Color.TRANSPARENT)

func _tick_weak(delta: float) -> void:
	_expose_cd = maxf(_expose_cd - delta, 0.0)
	if _weak_t <= 0.0:
		return
	_weak_age += delta
	_weak_t -= delta
	_fall_t = maxf(_fall_t - delta, 0.0)
	if player and player.skill_fx and player.skill_fx.marked == self:
		_weak_t = maxf(_weak_t, EXPOSURE_FADE + 0.1)       # Marked Prey: until it dies or you expose another
	if _weak_t <= 0.0 or is_dead:
		close_weak()
	elif _weak_t < EXPOSURE_FADE:
		var tint := EXPOSURE_COLOR
		tint.a = _weak_t / EXPOSURE_FADE
		sprite.set_outline(tint)


## Return to normal colours after an attack.
func calm(time: float = 0.25) -> void:
	if looks:
		looks.vent()
	var tw := create_tween()
	tw.tween_property(sprite, "modulate", base_modulate, time)
	tw.parallel().tween_property(sprite, "glow", 1.0, time)

## Quick forward jab toward the player.
func lunge(amount: float = 0.35, aim: Vector3 = Vector3.ZERO) -> void:
	var base := sprite.position
	var dir := (direction_to_player() if aim.is_zero_approx() else aim) * amount
	var tw := create_tween()
	tw.tween_property(sprite, "position", base + dir, 0.07)
	tw.tween_property(sprite, "position", base, 0.18)


# ---------------- damage ----------------

## `blow`: a hit that lands somewhere, so one Exposed part is enough (not a status's damage).
func exposure_damage_multiplier(blow: bool = false) -> float:
	if not (exposed_here() if blow else exposed()):
		return 1.0
	return (KILL_WINDOW if exposed() and _weak_age < 1.0 and Game.perk("kill_window") else EXPOSED_DAMAGE_MULT) * (1.0 + EnemyStatus.amp("expose_pct"))

## Use this (not health_component.damage) so armour multipliers apply.
## Returns true if the hit drew blood (false when dead already or a shield soaked it).
## Any hit on a boss starts its fight, from wherever you landed it (Drayton, Dec 28 2026: "can we just make damaging the boss
## start the fight?"): it no longer waits for you to come down, and Dungeon brings you into its pit and shuts the gates.
var provoked := false            # until it goes back to waiting (EnemyWander.enter)

func provoke() -> void:
	provoked = true
	var cur := state_machine.current_state
	if cur is EnemyWander:
		state_machine.transition_to((cur as EnemyWander).alert_state)


func take_hit(attack: Attack) -> bool:
	if is_dead:
		return false
	wake()
	if boss and not dummy:
		provoke()
	if not attack.status_tick and sealed_here():
		var spot := part_struck()
		DamageNumber.spawn(get_parent(), spot + Vector3.UP * 0.7, "BLOCK", DamageNumber.BLOCK_COLOR)
		blocked.emit(spot)
		return false
	var num_pos := center() + Vector3.UP * body_height * 0.35 if parts.is_empty() else part_struck() + Vector3.UP * 0.7
	if shield_hits > 0:
		shield_hits -= 1
		DamageNumber.spawn(get_parent(), num_pos, "BLOCK", DamageNumber.BLOCK_COLOR)
		_update_shield()
		return false
	var exposed_mult := exposure_damage_multiplier(not attack.status_tick)
	attack.damage *= damage_taken_mult * exposed_mult * hide_mult
	if plate_shell and plate_shell.absorb(attack):
		return false                     # a stone plate took it (Geodeback): break it to reach the body
	if exposed_mult > 1.0 and attack.damage > 0.0:
		weak_hits += 1
	if attack.beat > 1.0:
		# a combo step on the beat: amber, with the string's multiplier and any one-hit bonus apart
		var txt := "%d  x%s" % [roundi(attack.damage), String.num(attack.beat, 2).trim_suffix("0").trim_suffix(".")]
		if attack.beat_bonus > 1.001:
			txt += "  " + MeleeCombo.bonus_text(attack.beat_bonus)
		DamageNumber.spawn(get_parent(), num_pos, txt,
			DamageNumber.CRIT_COLOR if attack.crit else DamageNumber.BEAT_COLOR, attack.crit)
	else:
		DamageNumber.spawn(get_parent(), num_pos, attack.damage,
			DamageNumber.CRIT_COLOR if attack.crit else Color.WHITE, attack.crit)
	health_component.damage(attack)
	if hurt_sound == "":
		Sfx.play_at("enemy_hurt", num_pos)
	elif _hurt_cd <= 0.0:
		_hurt_cd = HURT_GAP
		Sfx.play_at(hurt_sound, center())
	return true


# ---------------- status effects (from gems) ----------------

func apply_slow(fraction: float, time: float) -> void:
	_slow_f = maxf(_slow_f if _slow_t > 0.0 else 0.0, clampf(fraction, 0.0, 0.8))
	_slow_t = maxf(_slow_t, time)

func apply_burn(total_damage: float, time: float) -> void:
	if not sealed_here():
		status.add_burn(total_damage, time)

## Chill sources (Sapphire, the chill gem trigger, Frost): the slow plus freeze build-up.
## Move slows (a step's "slow", the snare) use apply_slow and don't build up.
func apply_chill(fraction: float, time: float) -> void:
	if not sealed_here():
		status.add_chill(fraction, time)

## Poison: `stacks` more stacks, each dealing `dps` a second (EnemyStatus).
func apply_poison(stacks: int, dps: float) -> void:
	if not sealed_here():
		status.add_poison(stacks, dps)

func apply_siphon(dps: float, time: float = EnemyStatus.SIPHON_TIME) -> void:
	if not sealed_here():
		status.add_siphon(dps, time)

func apply_charge(time: float = EnemyStatus.CHARGE_TIME) -> void:
	if not sealed_here():
		status.add_charge(time)

const YANK_SPEED := 17.0
const LURCH_SPEED := 8.0        # a heavy enemy on the hook: about 2.5 m of stumbling your way
const LURCH_TIME := 0.32

## Too big for the grapple to reel in: a pull only makes it stumble toward you.
func heavy() -> bool:
	return knockback_resist >= 0.6 or body_radius > 0.75


## Nothing moves it: a pull reels you in instead.
func rooted() -> bool:
	return boss or unstoppable or knockback_resist >= 1.0 or (dummy and walk_speed <= 0.0)


## On the grapple: dragged toward `by` for up to `time` seconds.
func yank(by: Node3D, time: float, speed: float = YANK_SPEED) -> void:
	if unstoppable or boss or (dummy and walk_speed <= 0.0):
		return
	_yank_by = by
	_yank_t = time
	_yank_v = speed


## Snare Hook, Meat Hook: take `mult` x damage for `time` seconds (the stronger kept).
func mark_vulnerable(mult: float, time: float) -> void:
	if _vuln_t > 0.0 and mult > _vuln_mult:
		damage_taken_mult /= _vuln_mult
	if _vuln_t <= 0.0 or mult > _vuln_mult:
		_vuln_mult = mult
		damage_taken_mult *= mult
	_vuln_t = maxf(_vuln_t, time)


## Poise left in this exchange, 0..1 (1 when not held): what the model's lean shows.
func poise_frac() -> float:
	if _hold_t <= 0.0:
		return 1.0
	return clampf(_poise / maxf(_poise_max(), 0.01), 0.0, 1.0)


## A landed melee hit, for the model's recoil: `dir` is where the blow pushes it (world, flat),
## `strength` about 1 for a Solid hit (Glance less, Flawless, crits and finishers more). `heavy`: a finisher or
## Flawless hit, which gives a killing blow the heavy death. `at`, `blow`: where it landed and the swing's own direction.
func react_hit(dir: Vector3, strength: float, heavy: bool = false, at := Vector3.INF, blow := Vector3.ZERO) -> void:
	if model:
		model.hit(dir, strength, heavy, at, blow)


func _poise_max() -> float:
	if poise > 0.0:
		return poise
	return 3.0 if knockback_resist < 0.3 else (2.0 if knockback_resist < 0.7 else 1.0)


## A landed combo hit: hold the enemy (no new attacks) for `time`,
## spending `cost` poise. Out of poise: it breaks free and strikes back instead.
## Returns true if it is held.
## A counter's hit (`free`) takes the turn back: it holds even right after breaking free, costs no
## poise and starts a fresh exchange (full poise).
func beat_hold(time: float, cost: float, free: bool = false) -> bool:
	if free and not is_dead:
		countered.emit()
	if boss or unstoppable or is_dead or dummy or (_hold_cd > 0.0 and not free and Game.enemy_holds):
		return false
	if not Game.enemy_holds:
		_drag_t = DRAG_TIME                      # its feet only: it attacks on its own rhythm (Drayton, Dec 28 2026)
		return false
	if free:
		_hold_cd = 0.0
		_poise = _poise_max()
		cost = 0.0
	elif _hold_t <= 0.0:
		_poise = _poise_max()                    # not held right now: a fresh exchange
	_poise -= cost
	if _poise < -0.01:
		_break_free()
		return false
	# Hits never stop an attack already winding up (Drayton, Dec 21 2026: "i shouldn't be able to hit an
	# enemy mid windup and stop their attack"): the hold only keeps it from starting the next one, so an
	# attack you swing into still comes and you dodge it (the dodge counter keeps the string going).
	_hold_t = maxf(_hold_t, time)
	return true


## Keeps a hold going (no poise spent) while the player charges: only if already held.
func extend_hold(time: float) -> void:
	if _hold_t > 0.0:
		_hold_t = maxf(_hold_t, time)


## Out of poise: shrug off the hold and attack straight away (the enemy's turn).
func _break_free() -> void:
	_hold_t = 0.0
	_poise = 0.0
	_hold_cd = HOLD_BREAK_CD
	attack_timer = BREAK_SHRUG
	if model:
		model.break_free()
	FX.burst(get_parent(), center() + Vector3.UP * 0.4, Color(1.0, 0.45, 0.35), 10, 2.5, 0.1, 1.0, 0.4)


## Knock it up into the air (`speed` m/s upward, less for heavy enemies). Flyers ignore it.
func launch(speed: float) -> void:
	if boss or unstoppable or is_dead or flying or (dummy and walk_speed <= 0.0):      # (the hub's dummy stays put)
		return
	_launch = speed * (1.0 - knockback_resist * 0.5)
	_stun = maxf(_stun, 0.5)


## Struck by something swinging through the room (SwingStone): thrown along at `v`, hard enough to go over an edge, for `share`
## of its full health. False if nothing moves it: a boss, a dead one, or one that shrugs off blows just now.
func swept(v: Vector3, share: float) -> bool:
	if boss or unstoppable or is_dead or dummy:
		return false
	health_component.damage(Attack.new(health_component.MaxHealth * share, null, 0.0))
	if is_dead:
		return true
	_knock = Vector3(v.x, 0.0, v.z)
	_stun = maxf(_stun, 0.5)
	if not flying:
		_launch = 3.0                    # (off its feet, so it can't stop at the edge, nor leap back from over it)
		_hard_stun = maxf(_hard_stun, 0.9)
	return true


## A melee hit from the air (Player.deal_melee_hit while you're off the ground): an enemy with a "Grounded" state
## (AbGrounded: the Crystal Wisp) is knocked out of the air, whatever it was doing.
func air_struck() -> void:
	if is_dead or dummy or unstoppable or state_machine == null:
		return
	var g = state_machine.states.get("grounded")
	if g == null or state_machine.current_state == g or not g.has_method("can_ground") or not g.can_ground():
		return
	state_machine.transition_to("Grounded")


func is_held() -> bool:
	return _hold_t > 0.0


## Slowed by your last hit, unless an attack of its own is under way.
func dragging() -> bool:
	return _drag_t > 0.0 and winding <= 0.0 and strike_in > 50.0


## `interrupt`: only the shield bash and a fully charged hatchet strike (Drayton, Dec 21 2026) knock an
## enemy out of an attack it is winding up; every other stagger lets an attack already under way play on
## untouched (no AI pause either: that stalled the wind-up while `strike_in` kept counting, so a dodge
## timed off the cue came early). Committed attacks are never cut.
func stagger(time: float, interrupt: bool = false) -> void:
	if boss or unstoppable or is_dead:
		return
	var t := time * (1.0 - knockback_resist * 0.5) * (1.0 - _stun_resist)
	if t <= 0.05:
		return
	_stun_resist = minf(_stun_resist + STUN_RESIST_GAIN, STUN_RESIST_MAX)
	_stun = maxf(_stun, t)
	var under_way := winding > 0.0 or strike_in < 50.0
	if interrupt and t >= STUN_INTERRUPT and state_machine and winding > 0.0:
		var cur := state_machine.current_state
		if cur is EnemyAbility and not (cur as EnemyAbility).committed:
			(cur as EnemyAbility).finish()           # knocked out of its wind-up: it never lands
			strike_in = 99.0
			winding = 0.0
			under_way = false
	if not under_way:
		_hard_stun = maxf(_hard_stun, t)
	FX.burst(get_parent(), center() + Vector3.UP * 0.6, Color(1.0, 0.9, 0.4), 8, 2.0, 0.1, 1.0, 0.4)

func _tick_status(delta: float) -> void:
	_stun_resist = maxf(_stun_resist - STUN_RESIST_DECAY * delta, 0.0)
	if strike_in < 50.0:                     # (99 = nothing coming: left alone, or it crept under 50
		strike_in = strike_in - delta if strike_in > -1.0 else 99.0   # after ~50 s and looked like an attack)
	winding = maxf(winding - delta, 0.0)
	_hold_cd = maxf(_hold_cd - delta, 0.0)
	_drag_t = maxf(_drag_t - delta, 0.0)
	_track_turn()
	if _hold_t > 0.0:
		_hold_t -= delta
		if _hold_t <= 0.0:
			attack_timer = minf(attack_timer, 0.15)  # the player dropped the beat: an opening
	_hard_stun = maxf(_hard_stun - delta, 0.0)
	# dizzy sparks over its head while properly stunned
	if _hard_stun > 0.0:
		_stun_fx -= delta
		if _stun_fx <= 0.0:
			_stun_fx = 0.12
			FX.burst(get_parent(), center() + Vector3.UP * (0.55 + body_radius), Color(1.0, 0.9, 0.4), 2, 0.7, 0.08, 1.0, 0.35)
	if _slow_t > 0.0:
		_slow_t -= delta
	status.tick(delta)


# ---------------- elites ----------------

## Turn this enemy into an Elite with the given traits (call after it's in the tree).
func make_elite(traits: Array) -> void:
	elite_traits = traits
	var names: Array[String] = []
	var kind := display_name
	for t in traits:
		names.append(ELITE_TRAITS[t].name)
	display_name = " ".join(names) + " " + display_name
	health_component.set_max(health_component.MaxHealth * 1.6, health_component.MaxHealth * 1.6)
	attack_damage *= 1.2
	shard_drop = Vector2i(shard_drop.x * 2 + 1, shard_drop.y * 2 + 2)
	for t in traits:
		match t:
			"swift":
				run_speed *= 1.45
				walk_speed *= 1.45
				attack_gap *= 0.7
				for ab in _abilities():
					ab.windup *= 0.75
			"bulwark":
				health_component.set_max(health_component.MaxHealth * 2.0, health_component.MaxHealth * 2.0)
				knockback_resist = minf(knockback_resist + 0.3, 0.95)
				_resize(1.22)
			"frenzied":
				attack_gap *= 0.5
				for ab in _abilities():
					ab.cooldown *= 0.5
			"shielded":
				shield_hits = SHIELD_HITS
	# its traits show on its body (EnemyLooks) and over its head, each word in its own colour
	var plate := EnemyTag.new()
	var parts: Array = []
	for t in traits:
		parts.append([ELITE_TRAITS[t].name, ELITE_TRAITS[t].color])
	parts.append([kind, Color(0.93, 0.9, 0.84)])
	plate.set_parts(parts)
	plate.show_within = 10.0   # only when you're close enough to care
	plate.full_size_at = 4.0
	plate.position = Vector3(0, body_height + 0.45, 0)
	add_child(plate)

## Shrunk copy spawned by a Splitting elite.
func make_minion() -> void:
	is_minion = true
	health_component.set_max(health_component.MaxHealth * 0.35, health_component.MaxHealth * 0.35)
	attack_damage *= 0.6
	shard_drop = Vector2i(0, 1)
	potion_chance = 0.0
	run_speed *= 1.2
	_resize(0.62)
	_born_t = 0.0
	health_component.grant_invuln(NEWBORN_TIME)

## Just split off: nothing can hit it yet. The strike that killed the elite was still going and killed both
## copies the moment they appeared, so one toad seemed to die as three (Drayton, Dec 21 2026).
func newborn() -> bool:
	return _born_t < NEWBORN_TIME

func _resize(f: float) -> void:
	size *= f
	sprite.scale = Vector3.ONE * size
	sprite.position.y *= f
	body_height *= f
	body_radius *= f
	if _shadow:
		_shadow.scale = Vector3.ONE * size

func _abilities() -> Array[EnemyAbility]:
	var out: Array[EnemyAbility] = []
	for c in state_machine.get_children():
		if c is EnemyAbility:
			out.append(c)
	return out

## The glass shell took a blow, or broke (EnemyLooks draws it).
func _update_shield() -> void:
	if looks:
		looks.shield_hit()

func on_damage(attack: Attack) -> void:
	hurt.emit(attack)
	if not attack.slashed and not attack.status_tick:
		sprite.flash()                                   # melee hits show a slash mark instead (HitSlash)
		if model and attack.attacker and is_instance_valid(attack.attacker):
			model.hit(global_position - attack.attacker.global_position, 0.5)   # spells, shield bash: a lighter recoil
	if attack.attacker and attack.knockback != 0.0 and not unstoppable:      # < 0: pulled in
		var away := global_position - attack.attacker.global_position
		away.y = 0.0
		away = away.normalized()
		if attack.push_dir != Vector3.ZERO:
			# a sideways chop shoves it sideways as well as back
			var side := Vector3(attack.push_dir.x, 0.0, attack.push_dir.z)
			away = (away * 0.75 + side * 0.65).normalized()
		_knock = away * attack.knockback * (1.0 - knockback_resist)
		_stun = maxf(_stun, 0.28 * (1.0 - knockback_resist))     # a flinch never shortens a stagger
	var cur := state_machine.current_state
	if cur is EnemyWander:
		state_machine.transition_to((cur as EnemyWander).alert_state)

## Blight (legendary Malachite): a poisoned enemy's stacks jump to the nearest enemy within 6 m.
func _blight() -> void:
	var best: Enemy = null
	var best_d := 6.0
	for n in get_tree().get_nodes_in_group("Enemy"):
		var o := n as Enemy
		if o == null or o == self or o.is_dead:
			continue
		var d := o.center().distance_to(center())
		if d <= best_d:
			best_d = d
			best = o
	if best != null:
		best.apply_poison(status.poison_stacks, status.poison_dps)
		Spells._beam(get_parent(), center(), best.center(), EnemyStatus.C_POISON)


func on_death() -> void:
	Sfx.play_at(death_sound if death_sound != "" else "enemy_death", global_position + Vector3.UP * 0.6)
	is_dead = true
	if looks:
		looks.end()
	remove_from_group("Enemy")
	collision_layer = 0
	collision_mask = 1
	state_machine.process_mode = Node.PROCESS_MODE_DISABLED
	Game.kills += 1
	Game.tally("kills")
	if Game.equipped.get("head") != null:
		Game.practise("head:" + Game.equipped.head.type)
	status.practise()
	if status.poisoned() and Game.has_prop("blight"):
		_blight()
	status.on_death()
	if Game.stats.heal_on_kill > 0.0 and player:
		player.health_component.heal(Game.stats.heal_on_kill)
	if player and player.has_method("on_kill"):
		player.on_kill()
	if not elite_traits.is_empty() and Game.perk("trophy_hunter"):
		Game.trophies += 1
	if "volatile" in elite_traits:
		var b := BLAST.new()
		get_parent().add_child(b)
		b.setup(floor_point(), 3.2, attack_damage * 1.6, 0.8)
	if "splitting" in elite_traits and not scene_file_path.is_empty():
		var scene := load(scene_file_path) as PackedScene
		for i in 2:
			var m: Enemy = scene.instantiate()
			get_parent().add_child(m)
			m.global_position = global_position + Vector3(randf_range(-0.8, 0.8), 0.1, randf_range(-0.8, 0.8))
			m.make_minion()
			get_tree().call_group("Dungeon", "register_enemy", m, false)
	_drop_loot()
	_spawn_puff()
	killed.emit(self)
	var tw := create_tween()
	tw.tween_property(sprite, "modulate", Color(1.5, 1.5, 1.5, 1.0), 0.1)
	tw.tween_property(sprite, "scale", Vector3(1.3, 0.05, 1.0) * size, 0.3)
	if _shadow:
		tw.parallel().tween_property(_shadow, "scale", Vector3.ZERO, 0.3)
	tw.tween_callback(queue_free)

## A floor with more enemies than its loot was set for has each of them drop less (Dungeon.loot_share).
func _loot_share() -> float:
	var d := get_tree().get_first_node_in_group("Dungeon")
	return float(d.loot_share) if d and "loot_share" in d else 1.0


func _drop_loot() -> void:
	if not Game.practice.is_empty():
		return
	var level := get_parent()
	var share := _loot_share()
	var n := 0
	for i in randi_range(shard_drop.x, shard_drop.y):
		n += 1 if n == 0 or randf() < share else 0
	if not Game.tree_rules:                              # (no XP without levels)
		n = 0
	for i in n:
		var s: Node3D = SHARD_SCENE.instantiate()
		level.add_child(s)
		s.global_position = floor_point() + Vector3(randf_range(-0.6, 0.6), 0.5, randf_range(-0.6, 0.6))
	# coins: now and then from anything, always a few from elites
	var nc := 0
	if not elite_traits.is_empty():
		nc = randi_range(3, 5)
	elif not is_minion and randf() < 0.4 * share:
		nc = randi_range(1, 2)
	for i in nc:
		var cn: Node3D = COIN_SCENE.instantiate()
		level.add_child(cn)
		cn.global_position = floor_point() + Vector3(randf_range(-0.6, 0.6), 0.5, randf_range(-0.6, 0.6))
	if randf() < potion_chance * POTION_DROP_MULT * share:
		var p: Node3D = POTION_SCENE.instantiate()
		level.add_child(p)
		p.global_position = floor_point() + Vector3(0, 0.4, 0)
	# weapon parts: elites always drop one (better odds), others sometimes
	var part_chance := 0.0 if is_minion else (1.0 if not elite_traits.is_empty() else 0.12 * share)
	if not Game.tree_rules and not is_minion:            # a part means more now and doesn't come twice, so fewer (notes/parts.md)
		part_chance = ItemDB.PartFX.ELITE_DROP if not elite_traits.is_empty() else ItemDB.PartFX.DROP * share
	if randf() < part_chance:
		drop_part(0.6 if not elite_traits.is_empty() else 0.0)


## Drops a piece of gear where it stands (also Lucky Seven, KillBlows).
func drop_part(luck: float = 0.0) -> void:
	if not Game.practice.is_empty():
		return
	var d = PART_DROP_SCENE.instantiate()
	d.item = ItemDB.roll_part(Game.floor_num, luck)
	get_parent().add_child(d)
	d.global_position = floor_point() + Vector3(randf_range(-0.5, 0.5), 0.0, randf_range(-0.5, 0.5))

func _spawn_puff() -> void:
	if model:
		return                  # a 3D model plays its own death (EnemyModel)
	FX.puffs(get_parent(), center(), Color(0.85, 0.95, 1.0), 24, 3.5)
