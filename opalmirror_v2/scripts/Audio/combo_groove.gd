class_name ComboGroove
extends Node
## The combo beat (Drayton, Dec 18 2026; a trial: Game.combo_groove, F1 Style tab, turns it off).
## The music bed has no drums or pulse of its own (audio/music/dungeon_bed.ogg, G Phrygian, made by
## tools/audio/make_groove.py); a melee string plays the beat over it. Nothing here runs on a
## clock: every kick, snare and bass note is fired by a combo tick (the click moment of a swing
## that can chain, MeleeCombo), so the groove follows the weapon's own beat and can't drift.
##   - the tick itself climbs the bed's scale instead of half steps (combo_tick_N is N half steps
##     above A, so playing in key is only a choice of file)
##   - layers join with the string's length (early: a three-step string has three ticks, and only
##     Encore goes past that): kick and the hats between ticks from the 2nd tick, bass (the chord
##     sounding in the bed) from the 3rd, a snare on every other tick from the 4th, faster hats
##     from the 5th; an Encore-able finisher adds a crash
##   - hats run on the string's own pace from the last tick and stop before the next one is due,
##     so a string that ends just stops. The pace is measured (the median gap between this
##     string's ticks): the moveset's "beat" is shorter than real chained swings, which the 3D
##     strike stretch slows (hatchet: 0.8 s on paper, about 1.3 s between ticks)
##   - nothing follows a finisher's tick unless a move primes the Encore
##   - while a move is primed (MeleeCombo.armed: a special or counter waiting for the click, which
##     can come any time in ARM_TIME) the beat breaks into a quiet hat roll, and the special's own
##     tick starts the groove again as a new downbeat. Specials and counters are NOT moved onto
##     the beat (snapping them to half beats would delay them after the click: Drayton asked what
##     that costs and it wasn't taken)

const BED := "res://audio/music/dungeon_bed.ogg"
const BED_DB := -11.0
const BED_LIFT := 4.0                      # dB the bed comes up while a string is going (fights drowned it)
const LIFT_HOLD := 2.5                     # s after the last tick before it settles back
const LIFT_UP := 6.0                       # dB/s up
const LIFT_DOWN := 1.5                     # dB/s down
const KEY := 10                            # G, in half steps above A
const SCALE := [0, 1, 3, 5, 7, 8, 10]      # Phrygian
const BASS_ROOT := -2                      # the bed's root (G2) against the bass sample (A2), half steps
const CHORD_ROUND := 43.5                  # s: the bed's chord round (it plays twice in the loop)
## start (s), root and top note (half steps above the bed's root) of each chord in the round
const CHORDS := [[0.0, 0, 7], [10.0, 1, 8], [16.5, 0, 7], [24.5, 5, 12], [32.0, 7, 13], [38.0, 1, 8]]
const KICK_FROM := 2                       # the tick in the string (1 = first) each layer joins at
const HAT_FROM := 2
const BASS_FROM := 3
const SNARE_FROM := 4
const FAST_FROM := 5
const GAP_MAX := 2.2                       # x the weapon's beat: a longer gap between ticks isn't the string's pace
const HAT_STOP := 0.08                     # s before the next tick is due: no hat that close to it

var primed := false                        # set by MeleeCombo every frame: a move is primed
var _beat := 0.0                           # s: the weapon's beat at the last tick (0 = no groove going)
var _since := 0.0                          # s since the last tick
var _hat_i := 1                            # next hat, in subdivisions after the last tick
var _sub := 0.0                            # s between hats
var _n := 0                                # the last tick's place in its string (1 = first)
var _fin := false                          # the last tick was a finisher's: no hats unless a move primes the Encore
var _gap := 99.0                           # s since the last tick, whether or not a groove is going
var _gaps: Array[float] = []               # this string's gaps between ticks (its pace)
var _lift := 0.0                           # dB the bed is lifted right now
var _held := false                         # the soft kick that holds the pulse through a primed wait has played


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE


## The tick's note for the nth tick (0 = first) of a string: a step of the bed's scale.
static func note(n: int) -> int:
	return (KEY + int(SCALE[n % SCALE.size()])) % 12


## A combo tick: `n` ticks came before it in this string, `beat` is the weapon's beat in seconds.
func tick(n: int, encore: bool, beat: float, vol: float) -> void:
	Sfx.play(("combo_encore_%d" if encore else "combo_tick_%d") % note(n), vol)
	if n == 0 or n != _n:
		_gaps.clear()                               # a new string
	elif _gap < beat * GAP_MAX:
		_gaps.append(_gap)
	if not _gaps.is_empty():
		var g := _gaps.duplicate()
		g.sort()
		beat = maxf(beat, g[int(g.size() / 2.0)])
	_gap = 0.0
	_n = n + 1
	_fin = encore
	_beat = beat
	_since = 0.0
	_hat_i = 1
	_held = false
	_sub = beat / (4.0 if _n >= FAST_FROM else 2.0)
	if _n >= KICK_FROM:
		Sfx.play("groove_kick")
	if _n >= BASS_FROM:
		var c: Array = _chord()
		var semi := BASS_ROOT + int(c[1] if n % 2 == 0 else c[2])
		Sfx.play("groove_bass", 0.0, pow(2.0, semi / 12.0))
	if _n >= SNARE_FROM and n % 2 == 1:
		Sfx.play("groove_snare")
	if encore:
		Sfx.play("groove_crash")


## The chord sounding in the bed right now (the first one if the bed isn't playing).
func _chord() -> Array:
	var t := fmod(Sfx.bed_position(), CHORD_ROUND)
	var c: Array = CHORDS[0]
	for ch in CHORDS:
		if float(ch[0]) <= t:
			c = ch
	return c


func _process(delta: float) -> void:
	_gap += delta
	# the music comes up a little while you fight, so the sounds of the fight don't bury it, and
	# settles back after (Drayton: you lose track of the music mid fight, but it shouldn't be
	# annoyingly loud)
	var want := BED_LIFT if _gap < LIFT_HOLD and Game.combo_groove else 0.0
	if want != _lift:
		_lift = move_toward(_lift, want, delta * (LIFT_UP if want > _lift else LIFT_DOWN))
		Sfx.bed_lift(_lift)
	if _beat <= 0.0:
		return
	_since += delta
	if _n >= HAT_FROM or primed:
		while _since >= _hat_i * _sub:
			var h := _hat_i * _sub
			_hat_i += 1
			if h < _beat - HAT_STOP and not _fin and _n >= HAT_FROM:
				var on_half := is_equal_approx(fmod(h / (_beat * 0.5) + 0.001, 1.0), 0.001)
				Sfx.play("groove_hat", 0.0 if on_half else -5.0)
			elif primed:
				Sfx.play("groove_hat", -6.0)         # the break: a quiet roll while the click is awaited
	if primed and not _held and _since >= _beat and _n >= KICK_FROM:
		_held = true
		Sfx.play("groove_kick", -6.0)               # where the next beat would have been
	if _since > _beat and not primed:
		_beat = 0.0                                 # no tick came: the string is over
