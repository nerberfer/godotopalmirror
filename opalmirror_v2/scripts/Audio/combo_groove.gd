class_name ComboGroove
extends Node
## The combo beat (Drayton, Dec 18 2026; a trial: Game.combo_groove, F1 Player tab: Music, turns it off).
## The music bed has no drums or pulse of its own (audio/music/dungeon_bed.ogg, G Phrygian, made by
## tools/audio/make_groove.py); a melee string plays the beat over it.
##   - the beat runs on its own clock (Drayton, Dec 18 2026: with every kick fired by a swing, the
##     beat restarted on each hit and "a lot of choppiness and inconsistency in when the beats are
##     landing"; he chose a clock that follows you over a fixed clock or snapping hits to it). The
##     clock keeps steady time at the string's measured pace; each timed hit (a combo tick: the
##     click moment of a swing that can chain, MeleeCombo) nudges its phase NUDGE of the way toward
##     the hit and its tempo TEMPO_FOLLOW toward the pace, eased in over the next beat (SLEW), so
##     a string on the beat lines up with the downbeats and one hit off time doesn't jerk it
##   - the tick itself climbs the bed's scale instead of half steps (combo_tick_N is N half steps
##     above A, so playing in key is only a choice of file)
##   - layers join with the string's length (its rung). The first few are front-loaded (Drayton:
##     the average string is 3-5 moves, so it has to feel like something early) and more keep
##     arriving so a long string sounds better and better:
##       1st tick  kick on the downbeats
##       2nd       bass (the chord sounding in the bed), hats
##       3rd       snare on every other downbeat
##       4th       faster hats
##       5th       a square-wave pluck on the off-beat (a chord note), an arpeggio from the 7th
##       6th       a two-tom pickup into the next downbeat
##       8th       a held root-and-fifth stab on every downbeat
##   - the tick itself fades out as the drums take over (Drayton: the dings overpowered the rest;
##     the timing hint under the reticle teaches the timing): TICK_DB on the 1st tick, TICK_FADE
##     lower on the 2nd, silent from the 3rd (TICK_UNTIL). An Encore-able finisher keeps its
##     ba-ding, quieter: the only sound that says this finisher can loop
##   - while a swing plays or a move is primed (alive) the downbeats keep their drums (CARRY_DB
##     quieter while primed); once no tick has come for LIVE_FOR beats the string is over and, in
##     a fight, the beat thins to an idle groove on the same clock

const BED := "res://audio/music/dungeon_bed.ogg"
const BED_DB := -11.0
const BED_LIFT := 10.0                      # dB the bed comes up while a string is going (fights drowned it)
const FIGHT := ["res://audio/music/fight_low.ogg", "res://audio/music/fight_high.ogg"]
const FIGHT_LIFT := 8.0                    # dB the bed comes up once enemies have noticed you, before any string
const FIGHT_LOW_DB := -9.0                # the low fight layer, in a fight
const FIGHT_HIGH_DB := -17.0               # the high one at full heat
const FIGHT_HOLD := 3.0                    # s the fight layers stay after the last alerted enemy is gone
const FIGHT_IN := 1.5                      # s to fade a fight layer in...
const FIGHT_OUT := 4.0                     # ...and out
const HEAT_TICK := 0.2                     # heat a combo tick adds (0..1: how hot the fight is; the high layer follows it)
const HEAT_COOL := 0.05                    # heat lost a second
const HEAT_CROWD := 0.2                    # heat's floor for each alerted enemy past the second
const KEEP_TIME := 6.0                     # s: a string that starts this soon after the last tick keeps some of its layers
const KEEP_DROP := 1                       # ...this many rungs under where that string ended
const KEEP_SOON := 2.5                     # beats: back on the beat this soon after a miss and nothing is lost
const IDLE_MAX := 12.0                     # s the idle groove runs without a timed hit before it winds down
const IDLE_HAT_DB := -4.0                  # the idle groove's off-beat hat, its in-between hats and its soft bass pulse
const IDLE_FAST_DB := -10.0
const IDLE_BASS_DB := -8.0
const PACE_LO := 0.7                       # a gap between ticks counts toward the pace only this close to it (x the pace):
const PACE_HI := 1.5                       # a primed special's long wait or a quick counter doesn't swing the tempo
const CUE_DIP := -5.0                      # the music dips under an enemy's wind-up cue (Drayton: keep them clear of the music)...
const CUE_DIP_GROOVE := -3.0               # ...and the drums a little
const CUE_DIP_MAX := 2.0                   # s: the longest dip, whatever the cue's length
const DUCK_DB := -5.0                     # every other sound, while a string is going (Sfx._duck)
const LIFT_HOLD := 2.5                     # s after the last tick before it settles back
const LIFT_UP := 6.0                       # dB/s up
const LIFT_DOWN := 1.5                     # dB/s down
const KEY := 10                            # G, in half steps above A
const SCALE := [0, 1, 3, 5, 7, 8, 10]      # Phrygian
const BASS_ROOT := -2                      # the bed's root (G2) against the bass sample (A2), half steps
const CHORD_ROUND := 43.5                  # s: the bed's chord round (it plays twice in the loop)
## start (s), root and top note (half steps above the bed's root) of each chord in the round
## start (s) and the three notes (half steps above the bed's root) of each chord in the round
const CHORDS := [[0.0, 0, 3, 7], [10.0, 1, 5, 8], [16.5, 0, 3, 7], [24.5, 5, 8, 12], [32.0, 7, 10, 13], [38.0, 1, 5, 8]]
const KICK_FROM := 1                       # the tick in the string (1 = first) each layer joins at
const BASS_FROM := 2
const HAT_FROM := 2
const SNARE_FROM := 3
const FAST_FROM := 4
const PLUCK_FROM := 5
const TOM_FROM := 6
const ARP_FROM := 7
const STAB_FROM := 8
const TICK_DB := -5.0                      # the tick against its level without the groove
const TICK_FADE := -6.0                    # more off the 2nd tick
const TICK_UNTIL := 2                      # the last tick in a string that still sounds
const ENCORE_DB := -4.0                    # ...and the finisher's ba-ding
const GAP_MAX := 2.2                       # x the weapon's beat: a longer gap between ticks isn't the string's pace
const CARRY_DB := -3.0                     # the downbeat drums while a move is primed, against a swing's
const NUDGE := 0.4                         # share of a hit's distance from the downbeat the clock moves toward it, mid-string
const PULL_MAX := 0.25                     # x the beat: the most one hit moves the clock
const SLEW := 0.12                         # the clock runs at most this much fast or slow while it moves
const TEMPO_FOLLOW := 0.5                  # share of the way the clock's tempo moves to the measured pace on each hit
const LIVE_FOR := 1.5                      # beats without a tick (and no swing or primed move) before the string is over
# Drayton, Dec 18 2026: on fast weapons the music sounded "very frantic, especially the high hats".
# The quarter-beat layers (fast hats, the arpeggio, the primed roll) pack into short beats, so they
# only play while a quarter is at least this long. Measured string paces (timed bot): sickle 1.06 s
# (quarters 0.27 s: dropped), spear 1.32, hatchet 1.37, pick 1.50, mace 1.64 (kept)
const QUARTER_MIN := 0.3

var primed := false                        # set by MeleeCombo every frame: a move is primed
var _beat := 0.0                           # s: the clock's beat (0 = the clock is stopped)
var _t := 0.0                              # s since the clock's last downbeat
var _e := 1                                # the next eighth of the beat to play (1..7; 8 = the downbeat)
var _db := 0                               # downbeats since the clock started
var _live := false                         # a string is going: the downbeats get their drums
var _pull := 0.0                           # s the clock still has to move toward the last hit
var _guess := false                        # the clock's beat is a guess (a first hit with no pace measured yet)
var _gap_was := 0.0                        # s between the last two ticks
var _n := 0                                # the last tick's place in its string (1 = first)
var _fin := false                          # the last tick was a finisher's: no hats unless a move primes the Encore
var _gap := 99.0                           # s since the last tick, whether or not a groove is going
var _gaps: Array[float] = []               # this string's gaps between ticks (its pace)
var _lift := 0.0                           # dB the bed is lifted right now
var alive := false                         # set by MeleeCombo every frame: a swing is still playing or a move is primed
var _rung := 0                             # the last tick's rung on the ladder: its place plus the rungs kept
var _keep := 0                             # rungs this string kept from the one before
var _heat := 0.0
var _alert := 0                            # enemies that have noticed the player (scanned a few times a second)
var _scan := 0.0
var _calm := 99.0                          # s since the fight was last on
var _low := 0.0                            # the fight layers' gains right now
var _high := 0.0
var _idle := false                         # between strings in a fight: hats and a soft pulse keep the beat going
var _idle_for := 0.0                       # s the idle groove has run since the last tick
var _out: Array = []                       # the wind-down still to play: [s from now, sound, dB, pitch]
var _pace := 0.0                           # s: the measured pace carried from string to string (0 = none yet)
var _odd := 0                              # gaps in a row that didn't fit the pace
var _pace_beat := 0.0                      # the weapon's beat that pace was measured on
var _dip_for := 0.0                        # s of enemy cue left to dip under
var _dip := 0.0                            # dB (0..CUE_DIP) the music is dipped right now


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE


## A fight is on (an enemy has noticed you, or a string is going): the rest of the mix dips.
func in_fight() -> bool:
	return Game.combo_groove and _calm < FIGHT_HOLD


## An enemy's wind-up cue is playing for `secs`: the music dips under it, so the cue is never
## buried (Drayton, Dec 18 2026: louder music, but careful of enemy cues).
func cue_dip(secs: float) -> void:
	if Game.combo_groove:
		_dip_for = maxf(_dip_for, minf(secs, CUE_DIP_MAX))


## dB the groove's own sounds are dipped by right now (an enemy cue).
func groove_dip() -> float:
	return _dip / CUE_DIP * CUE_DIP_GROOVE if CUE_DIP != 0.0 else 0.0


## Leaving the run (main menu, a new run or floor): the beat and everything it remembers stop at
## once. The player's MeleeCombo sets `alive` and `primed` every frame; freed mid-swing it left
## them on, so the clock never saw the string end and the drums played on in the menu (Drayton,
## Dec 18 2026).
func stop() -> void:
	alive = false
	primed = false
	_beat = 0.0
	_live = false
	_idle = false
	_guess = false
	_fin = false
	_pull = 0.0
	_out.clear()
	_gaps.clear()
	_pace = 0.0
	_rung = 0
	_keep = 0
	_n = 0
	_gap = 99.0
	_calm = 99.0
	_heat = 0.0
	_alert = 0
	_dip_for = 0.0


## A string is playing the beat (from its first tick until LIFT_HOLD after its last).
func playing() -> bool:
	return Game.combo_groove and _gap < LIFT_HOLD


## The tick's note for the nth tick (0 = first) of a string: a step of the bed's scale.
static func note(n: int) -> int:
	return (KEY + int(SCALE[n % SCALE.size()])) % 12


## A combo tick: `n` ticks came before it in this string, `beat` is the weapon's beat in seconds.
## `base_vol` is the tick's own volume offset without its streak rise.
func tick(n: int, encore: bool, beat: float, base_vol: float) -> void:
	# Doom-style: a fight builds across strings. One that starts soon after the last keeps most of
	# the instruments that one earned (Drayton, Dec 18 2026, from the fight layers demo)
	if n == 0:
		# Drayton, Dec 18 2026: losing two rungs on every miss was too punishing. A quick recovery
		# (the next timed hit within KEEP_SOON beats of the last one) climbs on as if the string had
		# carried on; a longer pause costs one rung
		var drop := 0 if (_beat > 0.0 and _gap < maxf(_beat, _pace) * KEEP_SOON) else KEEP_DROP
		_keep = clampi(_rung - drop, 0, STAB_FROM) if (_gap < KEEP_TIME or _idle) else 0
	var was_idle := _idle
	_idle = false
	_out.clear()
	_heat = minf(_heat + HEAT_TICK, 1.0)
	if encore:
		Sfx.play("combo_encore_%d" % note(n), base_vol + ENCORE_DB)
	elif n < TICK_UNTIL and _keep == 0:             # (no ding on a string that keeps its drums)
		Sfx.play("combo_tick_%d" % note(n), base_vol + TICK_DB + (TICK_FADE if n > 0 else 0.0))
	if n == 0 or n != _n:
		_gaps.clear()                               # a new string
	elif _gap < beat * GAP_MAX and not _fin:        # (not the wait through an Encore: that isn't the pace)
		if _pace <= 0.0 or (_gap > _pace * PACE_LO and _gap < _pace * PACE_HI):
			_gaps.append(_gap)
			_odd = 0
		else:
			_odd += 1
			if _odd >= 2:                           # twice running: the pace itself was the odd one out
				_gaps = [_gap]
				_odd = 0
	# The weapon's own beat is shorter than real chained swings, so the pace is measured. A new
	# string has no gaps yet: it keeps the last string's pace (same weapon, same fight) instead of
	# dropping back to the short beat (Drayton, Dec 18 2026: the music "seems to randomly speed up
	# sometimes")
	if _pace_beat <= 0.0 or absf(beat / _pace_beat - 1.0) > 0.2 or (_gap >= KEEP_TIME and not was_idle):
		_pace = 0.0                                 # another weapon, or a fresh fight
	_pace_beat = beat
	if not _gaps.is_empty():
		var g := _gaps.duplicate()
		g.sort()
		_pace = g[int(g.size() / 2.0)]
	var target := maxf(beat, _pace)
	_gap_was = _gap
	_gap = 0.0
	_n = n + 1
	_rung = _n + _keep
	_fin = encore
	if _beat <= 0.0 or not _live or (_guess and n == 1):
		# Start the clock on this hit, as a downbeat: no clock yet, a string starting over the idle
		# groove (it has no kick, so the jump isn't heard, and following it slowly left the drums up
		# to a beat behind the hits), or the second hit of a string that had no pace to go on (the
		# first one ran on a guess: the weapon's beat is shorter than real swings)
		if _beat <= 0.0:
			_db = 0
		elif _guess and n == 1:
			target = clampf(_gap_was, beat, beat * GAP_MAX)
		_guess = _pace <= 0.0 and n == 0
		_beat = target
		_t = 0.0
		_e = 1
		_pull = 0.0
		_live = true
		_idle = false
		_strike(0.0)
		return
	_guess = false
	_beat = lerpf(_beat, target, TEMPO_FOLLOW)
	# where the hit fell against the clock: + after the downbeat, - before the next one
	var err := _t if _t < _beat * 0.5 else _t - _beat
	_pull = clampf(-err * NUDGE, -_beat * PULL_MAX, _beat * PULL_MAX)


## The drums and bass on a downbeat of a live string.
func _strike(vol: float) -> void:
	var c: Array = _chord()
	if _rung >= KICK_FROM:
		Sfx.play("groove_kick", vol)
	if _rung >= BASS_FROM:
		Sfx.play("groove_bass", 0.0, _semi(BASS_ROOT + int(c[1] if _db % 2 == 1 else c[3])))
	if _rung >= SNARE_FROM and _db % 2 == 0:
		Sfx.play("groove_snare", vol)
	if _rung >= STAB_FROM:
		Sfx.play("groove_stab", 0.0, _semi(BASS_ROOT + int(c[1])))


## The fight layers: the low one while enemies have noticed you (or a string is going), the high
## one with the fight's heat (ticks, and a crowd).
func _fight_step(delta: float) -> void:
	_scan -= delta
	if _scan <= 0.0:
		_scan = 0.25
		_alert = 0
		if Game.combo_groove:
			for e in get_tree().get_nodes_in_group("Enemy"):
				if e is Enemy and not (e as Enemy).dummy and (e as Enemy).state_machine \
						and (e as Enemy).state_machine.current_state != null \
						and not ((e as Enemy).state_machine.current_state is EnemyWander):
					_alert += 1
	var on := Game.combo_groove and (_alert > 0 or playing())
	_calm = 0.0 if on else _calm + delta
	var fight := _calm < FIGHT_HOLD
	var floor_heat := clampf((_alert - 2) * HEAT_CROWD, 0.0, 0.6)
	_heat = maxf(_heat - HEAT_COOL * delta, floor_heat) if fight else move_toward(_heat, 0.0, delta / FIGHT_OUT)
	var low := db_to_linear(FIGHT_LOW_DB) * (0.8 + 0.2 * _heat) if fight else 0.0
	var high := db_to_linear(FIGHT_HIGH_DB) * _heat if fight else 0.0
	var top_l := db_to_linear(FIGHT_LOW_DB)
	var top_h := db_to_linear(FIGHT_HIGH_DB)
	var nl := move_toward(_low, low, delta * top_l / (FIGHT_IN if low > _low else FIGHT_OUT))
	var nh := move_toward(_high, high, delta * top_h / (FIGHT_IN if high > _high else FIGHT_OUT))
	if nl != _low or nh != _high:
		_low = nl
		_high = nh
		Sfx.fight_levels(_low * db_to_linear(_dip), _high * db_to_linear(_dip))


static func _semi(half_steps: int) -> float:
	return pow(2.0, half_steps / 12.0)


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
	_fight_step(delta)
	var want := BED_LIFT if playing() else (FIGHT_LIFT if _calm < FIGHT_HOLD else 0.0)
	_dip_for = maxf(_dip_for - delta, 0.0)
	var dip_to := CUE_DIP if _dip_for > 0.0 else 0.0
	var dip_moved := not is_equal_approx(_dip, dip_to)
	_dip = move_toward(_dip, dip_to, delta * (40.0 if dip_to < _dip else 8.0))   # quick under the cue, easing back
	if want != _lift or dip_moved:
		_lift = move_toward(_lift, want, delta * (LIFT_UP if want > _lift else LIFT_DOWN))
		Sfx.bed_lift(_lift + _dip)
	if dip_moved:
		Sfx.fight_levels(_low * db_to_linear(_dip), _high * db_to_linear(_dip))
	while not _out.is_empty() and float(_out[0][0]) <= 0.0:
		var o: Array = _out.pop_front()
		Sfx.play(o[1], o[2], o[3])
	for o in _out:
		o[0] -= delta
	if _beat <= 0.0:
		return
	var adv := delta
	if _pull != 0.0:                                # ease the clock toward the last hit
		var d := clampf(_pull, -delta * SLEW, delta * SLEW)
		adv += d
		_pull -= d
	_t += adv
	if _live and _gap > _beat * LIVE_FOR and not alive and not primed:
		_end_string()                               # no tick came: the string is over
		if _beat <= 0.0:
			return
	if _idle:
		_idle_for += delta
		if _calm >= FIGHT_HOLD or _idle_for > IDLE_MAX:
			_wind_down()
			return
	while _t >= _e * _beat / 8.0:
		var i := _e
		_e += 1
		if i >= 8:
			_t -= _beat
			_e = 1
			_downbeat()
		elif _idle:
			_idle_eighth(i)
		else:
			_eighth(i)


func _downbeat() -> void:
	_db += 1
	if _idle:
		if not alive:                               # (mid-swing a real hit is coming: leave it the downbeat)
			Sfx.play("groove_bass", IDLE_BASS_DB, _semi(BASS_ROOT + int(_chord()[1])))
	elif _live and not _guess:
		_strike(CARRY_DB if primed else 0.0)


## An eighth of the beat in a live string (4 = the off-beat).
func _eighth(i: int) -> void:
	if _rung >= HAT_FROM and i == 4:
		Sfx.play("groove_hat", -3.0 if primed else 0.0)
	elif _rung >= FAST_FROM and (i == 2 or i == 6) and _quarters():
		Sfx.play("groove_hat", -5.0)
	var c: Array = _chord()
	if _rung >= PLUCK_FROM and i == 4:
		Sfx.play("groove_pluck", 0.0, _semi(BASS_ROOT + int(c[3])))
	elif _rung >= ARP_FROM and (i == 2 or i == 6) and _quarters():
		Sfx.play("groove_pluck", -3.0, _semi(BASS_ROOT + int(c[2] if i == 2 else c[1]) + (12 if i == 6 else 0)))
	if _rung >= TOM_FROM and i >= 6:
		Sfx.play("groove_tom", 0.0 if i == 7 else -3.0, 1.0 if i == 6 else 0.8)


## The string is over (its finisher, a mistimed click, a pause to dodge). In a fight the beat
## doesn't stop: it thins to an idle groove, hats and a soft bass pulse with no kick or snare, on
## the same clock, until the next timed hit takes it back with the kept instruments (Drayton,
## Dec 18 2026: the music stopping and starting through a fight felt choppy).
func _end_string() -> void:
	_live = false
	_fin = false
	if _rung < HAT_FROM or _calm >= FIGHT_HOLD:
		_beat = 0.0
		return
	_idle = true
	_idle_for = 0.0


func _idle_eighth(i: int) -> void:
	if i == 4:
		Sfx.play("groove_hat", IDLE_HAT_DB)
	elif _rung >= FAST_FROM and (i == 2 or i == 6) and _quarters():
		Sfx.play("groove_hat", IDLE_FAST_DB)


## A quarter of the beat is long enough for the quarter-beat layers (QUARTER_MIN).
func _quarters() -> bool:
	return _beat / 4.0 >= QUARTER_MIN


## The fight is over (or went quiet too long): two falling toms and a few fading hats, not a cut.
func _wind_down() -> void:
	_idle = false
	_live = false
	var b := _beat
	_beat = 0.0
	_out = [[0.0, "groove_tom", -3.0, 1.0], [b * 0.5, "groove_tom", -5.0, 0.8]]
	for k in 4:
		_out.append([b * (1.0 + 0.25 * k), "groove_hat", -6.0 - 3.0 * k, 1.0])
