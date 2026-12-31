extends State
class_name EnemyAbility
## Base class for attacks. Put one node per attack under the enemy's StateMachine.
## EnemyChase / EnemyKite call Enemy.pick_ability(), which chooses randomly
## (by weight) among abilities that are off cooldown and in range.

@export var min_range: float = 0.0
@export var max_range: float = 2.0
@export var cooldown: float = 3.0
@export var weight: float = 1.0
@export var needs_sight: bool = true
## Damage = enemy.attack_damage * damage_mult
@export var damage_mult: float = 1.0
## Telegraph time before the attack lands.
@export var windup: float = 0.6
## Movement that gets you out of this attack: "dash", "jump", "slide". Doing one of these just
## before it lands (MeleeCombo.DODGE_TIME) avoids the hit and primes a counter. Any other move
## doesn't help, and a dash's invulnerability doesn't cover attacks that don't list "dash".
## Each ability sets its own in _init(); a scene can override it.
@export var dodged_by: Array[String] = []
## A combo breaker: landing it ends the player's string. Only enemies made for later floors get
## these (Drayton: early-floor enemies have none); give it its own tell and a wind-up of WIND_HEAVY.
@export var breaker: bool = false
## A breaker's own colour (Dec 20 2026, the Opalbuster's Wrecker, the first): its wind-up glow and markings.
## Red like your health and the damage edge: this one costs you the string.
const BREAKER_COLOR := Color(1.0, 0.2, 0.14)
## A committed attack (Drayton, Dec 13 2026): nothing cuts its wind-up, not even the two interrupters
## (shield bash, full hatchet charge; since Dec 21 2026 no other hit or hold stops any wind-up, see
## Enemy.stagger), and a Chill freeze doesn't pause it. The hold still pins the enemy afterwards.
@export var committed: bool = false
## It has you to itself (Drayton, Dec 23 2026, the Opalbuster's combo, which you can't back away from): it waits for the
## others' attacks to end, and they start none until it is over (Enemy.floor_taken).
var alone := false

## Wind-up tiers (Drayton, Dec 12 2026): fixed, not scaled to the weapon, chosen against every
## weapon's beat (MeleeCombo.beat_time: 0.88-1.16 s) and the counter.
const WIND_QUICK := 0.9          # ~one sickle beat: cheap pack attacks only (scarab dive)
const WIND_STD := 1.2            # ~one beat on any weapon: finish the swing you're in, then dodge
const WIND_HEAVY := 1.75         # 1.5 mace beats: big hits and breakers (2.0 until the weapons sped up, Dec 24 2026)
const RECOVER_MIN := 0.9         # after a dodged or missed attack, nothing new this soon (ARM_TIME: the counter lands first)
const OPENING := 1.2             # ...and without holds this long: with the next wind-up, room for the counter and a swing or two
const GROUP_GAP := 0.5           # s between attacks landing from different enemies (packs take turns)
## s from an attack only a jump clears to another enemy's that only a slide does, and the other way round (first measured for
## the Spore Puffer boss's throws).
const SWITCH_GAP := {"jump": 1.05, "slide": 0.8}
## State to return to afterwards.
@export var return_state: String = "EnemyChase"

var _cd := 0.0
var _cue_player: AudioStreamPlayer3D


## An audible wind-up cue from the enemy (Drayton: every attack needs one, so you can react while
## tracking other enemies). Make it as long as the wind-up; exit() stops it if the attack is cut.
func play_cue(stream: AudioStream, db: float = -4.0, from: float = 0.0) -> void:
	if stream == null:
		return
	if _cue_player == null:
		_cue_player = AudioStreamPlayer3D.new()
		_cue_player.bus = &"SFX"
		_cue_player.max_distance = 40.0
		_cue_player.position.y = 0.5
		enemy.add_child(_cue_player)
		enemy.health_component.died.connect(_cue_player.stop)
	_cue_player.stream = stream
	_cue_player.volume_db = db
	_cue_player.play(maxf(from, 0.0))
	Sfx.groove.cue_dip(stream.get_length())          # the music dips under the wind-up cue


func stop_cue() -> void:
	if _cue_player != null:
		_cue_player.stop()

func _process(delta: float) -> void:
	if _cd > 0.0:
		_cd -= delta

## A well-timed dodge that evades the attack is a dodge (Drayton, Dec 2026: having to dodge INTO
## an attack felt awkward): when an attack lands or passes without hitting you, a listed move made
## just before it (MeleeCombo.DODGE_TIME) while you were close (within EVADE_MARGIN of where it
## would hit) primes the counter, whichever way you went. Walking out of range gives nothing.
## Call where the attack misses, with your distance and the distance at which it would have hit.
const EVADE_MARGIN := 2.5
func evade(dist: float, hit_dist: float) -> bool:
	if dist > hit_dist + EVADE_MARGIN or not enemy.player_alive():
		return false
	return enemy.player.melee.try_dodge(dodged_by)


func usable(dist: float, sees: bool) -> bool:
	return _cd <= 0.0 and dist >= min_range and dist <= max_range and (sees or not needs_sight)

## Right now a pull on the grapple tears it out of this attack (Enemy.snatch).
func hook_open() -> bool:
	return false


## "jump" or "slide" if that is the only move that clears it, else "".
func only_move() -> String:
	return the_move(dodged_by)


static func the_move(moves: Array) -> String:
	return String(moves[0]) if moves.size() == 1 and moves[0] in SWITCH_GAP else ""


## s from its start until it reaches you, if it started now. An attack that travels adds its flight.
func lands_in() -> float:
	return windup


## Call when the attack is over.
func finish() -> void:
	_cd = cooldown
	var rest := RECOVER_MIN if Game.enemy_holds or enemy.boss or "frenzied" in enemy.elite_traits else OPENING
	enemy.attack_timer = maxf(enemy.attack_gap, rest)   # a counter always lands before the next one starts
	enemy.unstoppable = false
	enemy.damage_taken_mult = 1.0
	enemy.calm()
	emit_signal("Transitioned", self, return_state)

func exit():
	enemy.strike_in = 99.0                   # nothing incoming any more (see Enemy.strike_in)
	enemy.winding = 0.0
	enemy.face_lock = Vector3.ZERO           # the model turns freely again
	stop_cue()                               # a held or staggered wind-up goes quiet with it
	# safety: if something interrupts us, never leave the enemy stuck in a special mode
	enemy.unstoppable = false
	enemy.damage_taken_mult = 1.0
