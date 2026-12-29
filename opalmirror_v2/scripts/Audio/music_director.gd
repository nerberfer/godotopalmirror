class_name MusicDirector
extends Node
## The music (Noah's music 2.1, Dec 22 2026; decisions: notes/music.md; plan: project doc "music-2.1-plan"). A biome piece in sections
## that follows the game rather than the combo alone:
##   sections   explore and fight are separate synced loops on one tempo grid. A fight comes in on
##              the next beat (explore keeps running, muted, underneath); when it ends the fight
##              finishes its bar, a resolve clip plays and explore fades back where it was.
##   flow       how fluidly you move (speed over a run, time in the air, dashes, slides, wall
##              kicks) fills a meter; its levels bring in the explore piece's three flow layers (a
##              bass pulse, a muted arpeggio, low drums) and the fight's lead.
##   rooms      the room you are in shapes the piece through the "Music" bus: a great hall opens
##              wide, a cavern is muffled, a hallway thins, a chasm keeps only the drone.
##   events     stingers for the mirror waking and chests (Sfx.stinger).
##   combo      (Drayton, Dec 29 2026) instruments join the fight as the combo grows (COMBO_FROM) and stay as
##              long as its timer runs: between rooms and through the mirror the fight music goes on with them.
##              Over the timer's last seconds they drop out one by one, and a hit brings them back. Every
##              swing that lands plucks two notes of the chord, higher as the combo grows; a milestone adds a turn.
## Same calls as ComboGroove (Sfx.groove): primed, alive, start, halt, stop,
## in_fight, playing, cue_dip, groove_dip, tick, strike, hurt.
## Material: tools/audio/make_biome_music.py (placeholder Sandstone Halls, every biome for now).

const DIR := "res://audio/music/v21/sandstone/"
const BUS := "Music"
const MUSIC_DB := 0.0                       # set A-weighted against music 2.0's bed (Dec 22 2026)
const POOL := 14                            # one-shot players (resolve, stingers, ornaments)
const FIGHT_HOLD := 1.5                     # s with nobody alerted and no combo before the fight ends
const END_STEP := 2                         # beats: the resolve lands on the next half bar
const COMBO_FROM := [1, 2, 4, 7, 11, 16]    # the combo at which each combo stem comes in: hand drum, low string,
                                            # plucked arpeggio, war drums, horn, choir
const THIN := 3.0                           # s left on the combo timer from which they drop out (StylePanel.LOW)
const COMBO_IN := 0.5                       # s: a combo stem rising (after waiting for the beat)...
const COMBO_OUT := 1.0                      # ...and falling
const FIGHT_LP := 2200.0                    # Hz: in a fight no room muffles the music more than this
const LIVE_BEATS := 2.0                     # beats after the last combo hit before the combo is over
const FIGHT_IN := 0.25                      # s: the fight's crossfade in...
const EXPLORE_OUT := 0.8                    # ...and explore under it
const FIGHT_OUT := 0.35                     # s: the fight fading as the resolve lands
const EXPLORE_BACK := 5.0                   # s: explore fading back in, from the resolve's second bar
const LAYER_IN := 1.2                       # s: a flow layer rising (after waiting for the beat)
const LAYER_OUT := 4.0                      # s: a flow layer falling
# flow meter (0..1): fills from moving well, drains after a short grace
const FLOW_SPEED := 0.12                    # a second at twice run speed
const FLOW_AIR := 0.04                      # a second off the floor
const FLOW_DASH := 0.07
const FLOW_SLIDE := 0.05
const FLOW_WALL := 0.09
const FLOW_GRACE := 1.5                     # s without anything before it drains
const FLOW_DRAIN := 0.07                    # a second
const FLOW_UP := [0.25, 0.5, 0.75]          # level 1..3 comes in above these...
const FLOW_DOWN := [0.15, 0.38, 0.6]        # ...and goes below these (hysteresis)
# explore layer by flow level; the fight's lead from level 1 (fights are full of dashes anyway)
const X_FLOW := {"x_flow1": 1, "x_flow2": 2, "x_flow3": 3}
const F_FLOW := 1
# rooms: [lowpass Hz, reverb wet, explore base dB, motif on, flow on]
const ROOMS := {
	"great": [20000.0, 0.22, 0.0, true, true],
	"rotunda": [20000.0, 0.16, 0.0, true, true],
	"nave": [20000.0, 0.1, 0.0, true, true],
	"pit": [20000.0, 0.12, 0.0, true, true],
	"cavern": [700.0, 0.12, 0.0, true, true],
	"chasm": [20000.0, 0.25, 0.0, false, false],
	"hall": [1300.0, 0.04, -4.0, false, true],
	"": [20000.0, 0.08, 0.0, true, true],
}
const ROOM_SLEW := 1.5                      # s to move to a new room's sound
const ROOM_SCAN := 0.4                      # s between room checks
const CUE_DIP := -5.0                       # dB under an enemy's wind-up cue...
const CUE_DIP_MAX := 2.0                    # ...for at most this long
const STING_DIP := -4.0                     # dB the piece dips under a stinger
const ORN_DB := -1.0                        # a landed swing's two notes under the files' level
const FLAWLESS_DIP := -3.0                  # ...and lower still while Flawless hits have a note of their own

var primed := false                         # set by MeleeCombo every frame (unused here, kept for the API)
var alive := false                          # set by MeleeCombo every frame: a swing plays or a move is primed

var count := 0                              # set by MeleeCombo every frame: the living combo, 0 without one
var left := 99.0                            # set by MeleeCombo every frame: s left on its timer

var _data := {}
var _song := 0                              # the last Flawless note
var _beat := 0.857
var _bar := 3.43
var _xlen := 82.3
var _flen := 27.4
var _x: AudioStreamPlayer                   # explore stems, synced
var _f: AudioStreamPlayer                   # fight stems, synced
var _xi := {}                               # stem -> index in _x
var _fi := {}
var _pool: Array[AudioStreamPlayer] = []
var _resolve: AudioStream
var _combo: Array = []                      # the combo stems, in the order they join (played with the fight's)
var _stings := {}
var _notes := {}                            # midi -> AudioStream
var _running := false
var _xclock := 0.0
var _fclock := 0.0
var _gain := {}                             # stem -> linear gain, slewed
var _target := {}                           # stem -> 0/1
var _wait := {}                             # stem -> s until it may rise (beat quantise)
var _sec := "explore"                       # explore, to_fight (waiting for the beat), fight, resolve
var _sec_t := 0.0                           # s left in a wait
var _fighting := false
var _calm := 99.0
var _alert := 0
var _scan := 0.0
var _since_hit := 99.0
var _rung := 0
var _flow := 0.0
var _flow_lv := 0
var _idle := 99.0
var _pl: Node = null
var _was_dash := false
var _was_slide := false
var _walls := 0
var _room := ""
var _room_scan := 0.0
var _lp := 20000.0
var _wet := 0.08
var _base_db := 0.0
var _dip_for := 0.0
var _dip := 0.0
var _sting_for := 0.0
var _bus := -1


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	var f := FileAccess.open(DIR + "section.json", FileAccess.READ)
	if f == null:
		push_warning("MusicDirector: %ssection.json missing (run tools/audio/make_biome_music.py)" % DIR)
		return
	_data = JSON.parse_string(f.get_as_text())
	_beat = float(_data["beat"])
	_bar = float(_data["bar"])
	_xlen = float(_data["explore"]["length"])
	_flen = float(_data["fight"]["length"])
	_make_bus()
	_x = _synced(_data["explore"]["stems"], _xi)
	_combo = _data["combo"]["stems"]
	_f = _synced(_data["fight"]["stems"] + _combo, _fi)
	for i in POOL:
		var p := AudioStreamPlayer.new()
		p.bus = "Ambience"                      # stingers and ornaments skip the room shaping
		p.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(p)
		_pool.append(p)
	_resolve = load(DIR + "resolve.ogg")
	for k in ["mirror", "chest", "vault"]:
		if ResourceLoader.exists(DIR + "stinger_%s.ogg" % k):
			_stings[k] = load(DIR + "stinger_%s.ogg" % k)
	for m in _data["notes"]:
		_notes[int(m)] = load(DIR + "note_%d.ogg" % int(m))
	for k in _xi.keys() + _fi.keys():
		_gain[k] = 0.0
		_target[k] = 0.0
		_wait[k] = -1.0


## The "Music" bus: a lowpass and a reverb the rooms move, sending to Ambience (its volume setting).
func _make_bus() -> void:
	_bus = AudioServer.get_bus_index(BUS)
	if _bus != -1:
		return
	AudioServer.add_bus()
	_bus = AudioServer.bus_count - 1
	AudioServer.set_bus_name(_bus, BUS)
	AudioServer.set_bus_send(_bus, "Ambience")
	var lp := AudioEffectLowPassFilter.new()
	lp.cutoff_hz = 20000.0
	AudioServer.add_bus_effect(_bus, lp)
	var verb := AudioEffectReverb.new()
	verb.room_size = 0.85
	verb.damping = 0.6
	verb.spread = 1.0
	verb.hipass = 0.2                           # keep the sub out of the tail
	verb.dry = 1.0
	verb.wet = 0.08
	AudioServer.add_bus_effect(_bus, verb)


func _synced(stems: Array, index: Dictionary) -> AudioStreamPlayer:
	var sync := AudioStreamSynchronized.new()
	sync.stream_count = stems.size()
	for i in stems.size():
		var s: AudioStream = load(DIR + "%s.ogg" % stems[i])
		if s is AudioStreamOggVorbis:
			(s as AudioStreamOggVorbis).loop = true
		sync.set_sync_stream(i, s)
		sync.set_sync_stream_volume(i, -80.0)
		index[stems[i]] = i
	var p := AudioStreamPlayer.new()
	p.bus = BUS
	p.stream = sync
	p.volume_db = MUSIC_DB
	p.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(p)
	return p


# ---------------- the calls ComboGroove also answers ----------------

## Start the piece from its top (a new floor); harmless if it is already running.
func start() -> void:
	if _x == null:
		return
	if not _running:
		_running = true
		_xclock = 0.0
		_x.play()
	_apply()


## Stop the music and forget everything (main menu, switching systems).
func halt() -> void:
	stop()
	_running = false
	if _x:
		_x.stop()
		_f.stop()


## Leaving a floor or the run: forget the fight, the flow and the combo; explore keeps going.
func stop() -> void:
	alive = false
	primed = false
	count = 0
	left = 99.0
	_rung = 0
	_since_hit = 99.0
	_calm = 99.0
	_fighting = false
	_sec = "explore"
	_flow = 0.0
	_flow_lv = 0
	_dip_for = 0.0
	_sting_for = 0.0
	if _f:
		_f.stop()
	for k in _gain:
		_target[k] = 0.0
		_wait[k] = -1.0
		_gain[k] = 0.0
	_apply()


func in_fight() -> bool:
	return _fighting


func playing() -> bool:
	return _since_hit < LIVE_BEATS * _beat or alive or count > 0


func cue_dip(secs: float) -> void:
	_dip_for = maxf(_dip_for, minf(secs, CUE_DIP_MAX))


func groove_dip() -> float:
	return 0.0


## A combo hit (MeleeCombo, at each click cue). Only an Encore-able finisher makes music: a turn.
func tick(n: int, encore: bool, _beat_len: float, _base_vol: float) -> void:
	_rung = n + 1
	_since_hit = 0.0
	_calm = 0.0
	if encore:
		_ornament(_rung, true)


## A swing landed (MeleeCombo, once per swing): two quiet plucked notes.
func strike(finisher: bool) -> void:
	_since_hit = 0.0
	_calm = 0.0
	_ornament(maxi(count, 1), false, 0.0 if finisher or not Game.flawless_timing else FLAWLESS_DIP)


## The combo passed a milestone (MeleeCombo): a turn.
func milestone() -> void:
	_ornament(maxi(count, 1), true)


## The note for the `n`th Flawless hit of a combo (midi, without end: Sfx.flawless folds it into its octaves): the
## next one up in the chord playing, or in G minor pentatonic without this music.
func flawless_note(n: int) -> int:
	var pcs: Array = _chord_pcs() if _running and not _data.is_empty() else [0, 2, 5, 7, 10]
	_song = 60 if n <= 1 else _song + 1
	while _song % 12 not in pcs:
		_song += 1
	return _song


## How many combo stems play: by the combo's size, fewer over its timer's last seconds.
func _combo_stems() -> int:
	var n := 0
	for from: int in COMBO_FROM:
		if count >= from:
			n += 1
	return n if left >= THIN else ceili(n * maxf(left, 0.0) / THIN)


## The player was hit: that starts a fight if none is going.
func hurt() -> void:
	_calm = 0.0


## A stinger over the piece (Sfx.stinger: "mirror", "chest", "vault").
func stinger(kind: String) -> void:
	var s: AudioStream = _stings.get(kind)
	if s == null or not _running:
		return
	_one_shot(s, 0.0)
	_sting_for = minf(s.get_length(), 4.0)


# ---------------- the music ----------------

func _process(delta: float) -> void:
	if not _running or _x == null:
		return
	var xp := _x.get_playback_position()
	_xclock = xp if xp > 0.0 else fmod(_xclock + delta, _xlen)
	if _f.playing:
		var fp := _f.get_playback_position()
		_fclock = fp if fp > 0.0 else fmod(_fclock + delta, _flen)
	_since_hit += delta
	_watch_player()
	_flow_step(delta)
	_fight_step(delta)
	_section_step(delta)
	_room_step(delta)
	_layers(delta)
	_dip_for = maxf(_dip_for - delta, 0.0)
	_sting_for = maxf(_sting_for - delta, 0.0)
	var want := CUE_DIP if _dip_for > 0.0 else (STING_DIP if _sting_for > 0.0 else 0.0)
	_dip = move_toward(_dip, want, delta * 5.0 / (0.15 if want < _dip else 0.8))
	_apply()


func _watch_player() -> void:
	if is_instance_valid(_pl):
		return
	_pl = get_tree().get_first_node_in_group("Player")
	if _pl and _pl.has_signal("damaged"):
		_pl.connect("damaged", func(_a): hurt())
	_walls = int(_pl.get("_walljumps")) if _pl else 0


## The flow meter, read off the player each frame (no hooks needed in Player).
func _flow_step(delta: float) -> void:
	var gain := 0.0
	if _pl and _pl is CharacterBody3D and not get_tree().paused:
		var body := _pl as CharacterBody3D
		var v := Vector2(body.velocity.x, body.velocity.z).length()
		var run := 6.2                           # Player.RUN_SPEED
		if v > run * 1.05:
			gain += FLOW_SPEED * clampf(v / run - 1.0, 0.0, 2.0) * delta
		if not body.is_on_floor() and v > run * 0.5:
			gain += FLOW_AIR * delta
		var dash := float(_pl.get("_dash_t")) > 0.0
		if dash and not _was_dash:
			gain += FLOW_DASH
		_was_dash = dash
		var slide := bool(_pl.get("_sliding"))
		if slide and not _was_slide:
			gain += FLOW_SLIDE
		_was_slide = slide
		var w := int(_pl.get("_walljumps"))
		if w > _walls:
			gain += FLOW_WALL * (w - _walls)
		_walls = w
	if gain > 0.0:
		_flow = minf(1.0, _flow + gain)
		_idle = 0.0
	else:
		_idle += delta
		if _idle > FLOW_GRACE:
			_flow = maxf(0.0, _flow - FLOW_DRAIN * delta)
	while _flow_lv < 3 and _flow > FLOW_UP[_flow_lv]:
		_flow_lv += 1
	while _flow_lv > 0 and _flow < FLOW_DOWN[_flow_lv - 1]:
		_flow_lv -= 1


func _fight_step(delta: float) -> void:
	_scan -= delta
	if _scan <= 0.0:
		_scan = 0.25
		_alert = 0
		for e in get_tree().get_nodes_in_group("Enemy"):
			if e is Enemy and not (e as Enemy).dummy and (e as Enemy).state_machine \
					and (e as Enemy).state_machine.current_state != null \
					and not ((e as Enemy).state_machine.current_state is EnemyWander):
				_alert += 1
	var on := _alert > 0 or playing()
	_calm = 0.0 if on else _calm + delta
	_fighting = _calm < FIGHT_HOLD


## explore -> (next beat) -> fight -> (end of its bar) -> resolve -> explore.
func _section_step(delta: float) -> void:
	match _sec:
		"explore":
			if _fighting:
				_sec = "to_fight"
				_sec_t = _beat - fmod(_xclock, _beat)
		"to_fight":
			_sec_t -= delta
			if _sec_t <= 0.0:
				_sec = "fight"
				_fclock = 0.0
				_f.play()
		"fight":
			if not _fighting:
				_sec = "to_resolve"
				var step := END_STEP * _beat
				_sec_t = step - fmod(_fclock, step)
		"to_resolve":
			if _fighting:                        # back in before the bar was out
				_sec = "fight"
				return
			_sec_t -= delta
			if _sec_t <= 0.0:
				_sec = "resolve"
				_sec_t = _bar                    # explore comes back from the resolve's second bar
				if _resolve:
					_one_shot(_resolve, MUSIC_DB)
		"resolve":
			_sec_t -= delta
			if _fighting:
				_sec = "to_fight"
				_sec_t = _beat - fmod(_xclock, _beat)
			elif _sec_t <= 0.0:
				_sec = "explore"
	if _f.playing and _sec in ["explore", "resolve"] and _gain_sum(_fi) < 0.002:
		_f.stop()


func _gain_sum(index: Dictionary) -> float:
	var t := 0.0
	for k in index:
		t += float(_gain[k])
	return t


## Which room the player is in (Dungeon.music_room), moving the bus toward its sound.
func _room_step(delta: float) -> void:
	_room_scan -= delta
	if _room_scan <= 0.0:
		_room_scan = ROOM_SCAN
		var d := get_tree().get_first_node_in_group("Dungeon")
		_room = String(d.call("music_room")) if d and d.has_method("music_room") else ""
		if not ROOMS.has(_room):
			_room = ""
	var r: Array = ROOMS[_room]
	var k := clampf(delta / ROOM_SLEW, 0.0, 1.0)
	var lp := maxf(float(r[0]), FIGHT_LP) if _fighting else float(r[0])
	_lp = exp(lerpf(log(_lp), log(lp), k))
	_wet = lerpf(_wet, float(r[1]), k)
	_base_db = lerpf(_base_db, float(r[2]), k)


func _layers(delta: float) -> void:
	var r: Array = ROOMS[_room]
	var explore := _sec in ["explore", "to_fight", "resolve"] and not (_sec == "resolve" and _sec_t > 0.0)
	var fight := _sec in ["fight", "to_resolve"]
	var want := {}
	want["x_base"] = explore
	want["x_motif"] = explore and bool(r[3])
	for k in X_FLOW:
		want[k] = explore and bool(r[4]) and _flow_lv >= int(X_FLOW[k])
	want["f_base"] = fight
	want["f_flow"] = fight and _flow_lv >= F_FLOW
	var stems := _combo_stems()
	for i in _combo.size():
		want[_combo[i]] = fight and i < stems
	for k in want:
		var on := 1.0 if want[k] else 0.0
		if on > float(_target[k]) and float(_wait[k]) < 0.0:
			# a flow layer waits for the next beat; a section change is already on the beat
			_wait[k] = 0.0 if k in ["x_base", "x_motif", "f_base"] else _beat - fmod(_xclock if k.begins_with("x") else _fclock, _beat)
		elif on == 0.0:
			_wait[k] = -1.0
		_target[k] = on
		if float(_wait[k]) >= 0.0:
			_wait[k] = float(_wait[k]) - delta
			if float(_wait[k]) > 0.0:
				continue
		var g := float(_gain[k])
		var tgt := float(_target[k])
		if k in _combo:
			_gain[k] = move_toward(g, tgt, delta / (COMBO_IN if tgt > g else (COMBO_OUT if fight else FIGHT_OUT)))
			continue
		var t_in := FIGHT_IN if k.begins_with("f") else (EXPLORE_BACK if k in ["x_base", "x_motif"] else LAYER_IN)
		var t_out := FIGHT_OUT if k.begins_with("f") else (EXPLORE_OUT if fight or _sec == "to_resolve" else LAYER_OUT)
		_gain[k] = move_toward(g, tgt, delta / (t_in if tgt > g else t_out))


func _apply() -> void:
	if _x == null:
		return
	for k in _xi:
		var db := linear_to_db(maxf(float(_gain[k]), 0.0001)) + (_base_db if k == "x_base" else 0.0)
		(_x.stream as AudioStreamSynchronized).set_sync_stream_volume(int(_xi[k]), maxf(db, -80.0))
	for k in _fi:
		(_f.stream as AudioStreamSynchronized).set_sync_stream_volume(int(_fi[k]), maxf(linear_to_db(maxf(float(_gain[k]), 0.0001)), -80.0))
	_x.volume_db = MUSIC_DB + _dip
	_f.volume_db = MUSIC_DB + _dip
	if _bus != -1 and AudioServer.get_bus_effect_count(_bus) >= 2:
		(AudioServer.get_bus_effect(_bus, 0) as AudioEffectLowPassFilter).cutoff_hz = _lp
		(AudioServer.get_bus_effect(_bus, 1) as AudioEffectReverb).wet = _wet


func _one_shot(s: AudioStream, db: float) -> void:
	for p in _pool:
		if not p.playing:
			p.stream = s
			p.volume_db = db
			p.play()
			return
	_pool[0].stream = s
	_pool[0].volume_db = db
	_pool[0].play()


## The chord sounding now (explore or fight), as pitch classes.
func _chord_pcs() -> Array:
	var out: Array = []
	for pc in _chord_pcs_raw():
		out.append(int(pc))                      # JSON numbers are floats: `in` wouldn't match an int
	return out


func _chord_pcs_raw() -> Array:
	var sec: Dictionary = _data["fight"] if _sec in ["fight", "to_resolve"] else _data["explore"]
	var clock := _fclock if _sec in ["fight", "to_resolve"] else _xclock
	var bar := int(fmod(clock, _flen if sec == _data["fight"] else _xlen) / _bar)   # (the combo stems are longer than the fight's)
	for c in sec["chords"]:
		if bar < int(c[1]):
			return _data["chord_pcs"][c[0]]
		bar -= int(c[1])
	return _data["chord_pcs"][sec["chords"][0][0]]


## A quiet dyad (or a two-note turn) from the chord, a little higher on longer combos.
func _ornament(rung: int, turn: bool, db := 0.0) -> void:
	var pcs := _chord_pcs()
	var tones: Array = []
	for m in _notes:
		if int(m) % 12 in pcs:
			tones.append(int(m))
	tones.sort()
	if tones.size() < 3:
		return
	var i := mini(1 + rung / 4, tones.size() - 2)
	_one_shot(_notes[tones[i]], ORN_DB + db)
	if turn:
		get_tree().create_timer(_beat * 0.5).timeout.connect(func(): _one_shot(_notes[tones[i + 1]], ORN_DB - 2.0))
	else:
		_one_shot(_notes[tones[i + 1]], ORN_DB - 3.0 + db)
