class_name ComboLayers
extends Node
## Music 2.0 (Noah, Dec 21 2026): a dungeon synth bed with layers your combat brings in.
## A drop-in for ComboGroove (same calls from MeleeCombo, EnemyAbility and Sfx); Game.music_v2
## picks it, and the sandbox's "Music" button switches back to the combo beat for demos.
##
## Everything here is made by tools/audio/make_combo_layers.py (`export` mode) into
## audio/music/v2: twelve loops of exactly the bed's length, one shared gain, played together as
## one AudioStreamSynchronized so they stay sample-aligned; harp notes; a cadence per chord; and
## layers.json (tempo, the chord on every bar, each chord's notes). The design record is the
## project doc "music-2.0".
##   - the bed sets the tempo (66 bpm, G minor); the combo beat's swing-following clock is out
##     for now (Noah: to be brought back in some form later)
##   - combo ladder (skill): each combo hit raises the rung; a rung fades its layer in on the
##     bed's next beat: 1 pulse drum, 2 timpani bass, 3 psaltery and low string counter-melody,
##     4 war drums, 5 horn line, 6 choir. From rung 8 the bed crossfades to its "open" render
##   - hit chords: every hit strums a soft harp chord in the chord the bed is playing, climbing a
##     chord tone every two rungs (about D3 to D5); a finisher adds a two-note turn
##   - tension ladder (danger): time in the fight (+1 every 20 s, at most 2) plus hits taken in
##     the last 12 s (+1 each, at most 2) bring in low drums on the next bar: heartbeat, swells,
##     drive, siege
##   - between combos: rungs 1-2 hold while the fight lasts, the rest fade 2 beats after the last
##     hit; a combo within 6 s of the last keeps the old rung minus one (Drayton's keep rule)
##   - end of fight: a one-bar cadence on the next half bar, everything else fading under it
##   - the bed dips a little under each layer playing, and under enemy wind-up cues

const DIR := "res://audio/music/v2/"
const MUSIC_DB := -3.0                     # the whole music's level on the Ambience bus
const STEMS := ["pulse", "bass", "carp", "war", "horn", "choir"]
const TENSION := ["t1", "t2", "t3", "t4"]
const KEEP_TIME := 6.0                     # s: a combo this soon after the last hit keeps its rung minus one
const LIVE_BEATS := 2.0                    # beats after the last hit before the combo is over
const FADE_IN := 0.5                       # s: a combo layer fading in...
const FADE_OUT := 3.0                      # ...and out
const HOLD_OUT := 4.0                      # s: rungs 1-2 fading out when the fight ends
const OPEN_IN := 1.5                       # s: the crossfade to the open bed...
const OPEN_OUT := 6.0                      # ...and back
const TENSION_IN := 0.8
const TENSION_OUT := 5.0
const LINGER_STEP := 20.0                  # s in a fight per tension step, at most LINGER_MAX of them
const LINGER_MAX := 2
const HURT_WINDOW := 12.0                  # s a hit taken counts toward tension, at most HURT_MAX of them
const HURT_MAX := 2
const FIGHT_HOLD := 3.0                    # s with nobody alerted and no combo before the fight is over
const TAG_FADE := 1.5                      # s: everything fades this fast under the end-of-fight cadence
const DUCK_DB := 0.6                       # dB the bed dips under each combo layer (0.7 of that per tension layer)
const CUE_DIP := -5.0                      # dB the music dips under an enemy's wind-up cue...
const CUE_DIP_MAX := 2.0                   # ...for at most this long
const HIT_STRUM := 0.018                   # s between the strings of a hit chord
const HIT_DB := 8.0                        # the hit chords over the files' level (Noah, Dec 21: at the demos' level they vanished under the hit sounds)
const POOL := 10                           # one-shot players (harp notes, cadences)

var primed := false                        # set by MeleeCombo every frame: a move is primed
var alive := false                         # set by MeleeCombo every frame: a swing plays or a move is primed

var held := false                          # set by MeleeCombo every frame: a combo timer runs, and not on its last seconds

var _data := {}
var _beat := 0.909
var _bar := 3.636
var _loop := 232.7
var _player: AudioStreamPlayer
var _sync: AudioStreamSynchronized
var _index := {}                           # layer name -> stream index
var _pool: Array[AudioStreamPlayer] = []
var _harp := {}                            # midi -> AudioStream
var _tags := {}                            # chord name -> AudioStream
var _clock := 0.0                          # s into the loop (follows the player)
var _running := false

var _rung := 0                             # the last hit's rung
var _top := 0                              # the highest rung this fight (rungs 1-2 hold on it)
var _since_hit := 99.0                     # s since the last combo hit
var _kept := 0
var _alert := 0
var _scan := 0.0
var _calm := 99.0                          # s since the fight was last on
var _fighting := false
var _fight_t := 0.0                        # s into this fight
var _hurt: Array[float] = []               # fight times the player was hit
var _player_node: Node = null
var _tag_at := -1.0                        # s until the cadence lands (-1 = none due)
var _tag_fade := false                     # the cadence is playing: everything fades fast
var _dip_for := 0.0
var _dip := 0.0
var _target := {}                          # layer -> 0/1
var _wait := {}                            # layer -> s until its rise may start (beat/bar quantise)
var _gain := {}                            # layer -> 0..1 slewed
var _queue: Array = []                     # [s from now, midi, dB] notes still to strum


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	var f := FileAccess.open(DIR + "layers.json", FileAccess.READ)
	if f == null:
		push_warning("ComboLayers: %slayers.json missing (run tools/audio/make_combo_layers.py export)" % DIR)
		return
	_data = JSON.parse_string(f.get_as_text())
	_beat = float(_data["beat"])
	_bar = float(_data["bar"])
	_loop = float(_data["loop"])
	_sync = AudioStreamSynchronized.new()
	var names: Array = _data["layers"]
	_sync.stream_count = names.size()
	for i in names.size():
		var s: AudioStream = load(DIR + "layer_%s.ogg" % names[i])
		if s is AudioStreamOggVorbis:
			(s as AudioStreamOggVorbis).loop = true
		_sync.set_sync_stream(i, s)
		_sync.set_sync_stream_volume(i, -80.0)
		_index[names[i]] = i
	_player = AudioStreamPlayer.new()
	_player.bus = "Ambience"
	_player.stream = _sync
	_player.volume_db = MUSIC_DB
	_player.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_player)
	for i in POOL:
		var p := AudioStreamPlayer.new()
		p.bus = "Ambience"
		p.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(p)
		_pool.append(p)
	for m in range(36, 85):
		var path := DIR + "harp_%d.ogg" % m
		if ResourceLoader.exists(path):
			_harp[m] = load(path)
	for c in _data["chords"]:
		var path := DIR + "tag_%s.ogg" % c
		if ResourceLoader.exists(path):
			_tags[c] = load(path)
	for k in ["open"] + STEMS + TENSION:
		_target[k] = 0.0
		_wait[k] = -1.0
		_gain[k] = 0.0


# ---------------- the calls ComboGroove also answers ----------------

## Start the bed from its top (a new floor); harmless if it is already running.
func start() -> void:
	if _sync == null:
		return
	if not _running:
		_running = true
		_clock = 0.0
		_player.play()
	_apply()


## Stop the music and forget the fight (main menu, switching systems).
func halt() -> void:
	stop()
	_running = false
	if _player:
		_player.stop()


## Leaving a floor or the run: forget the combo and the fight; the bed keeps going.
func stop() -> void:
	alive = false
	held = false
	primed = false
	_rung = 0
	_top = 0
	_kept = 0
	_since_hit = 99.0
	_calm = 99.0
	_fighting = false
	_fight_t = 0.0
	_hurt.clear()
	_tag_at = -1.0
	_tag_fade = false
	_dip_for = 0.0
	_queue.clear()
	for k in _gain:
		_target[k] = 0.0
		_wait[k] = -1.0
		_gain[k] = 0.0
	_apply()


func in_fight() -> bool:
	return _fighting


## A combo is going (from its first hit until LIVE_BEATS after its last).
func playing() -> bool:
	return _since_hit < LIVE_BEATS * _beat or alive


func cue_dip(secs: float) -> void:
	_dip_for = maxf(_dip_for, minf(secs, CUE_DIP_MAX))


## No groove_ sounds in this system: nothing to dip.
func groove_dip() -> float:
	return 0.0


## A combo hit: `n` hits came before it in this combo; `finisher` = a timed one.
func tick(n: int, finisher: bool, _beat_len: float, _base_vol: float) -> void:
	if n == 0:
		_kept = maxi(_rung - 1, 0) if _since_hit < KEEP_TIME else 0
	_rung = _kept + n + 1
	_top = maxi(_top, _rung)
	_since_hit = 0.0
	_calm = 0.0
	if finisher:                                  # Noah: a harp turn for a finisher
		_turn(_rung)


## A swing landed (MeleeCombo, once per swing): a harp chord in the chord the bed is playing,
## at the combo's rung. Chords follow the hits; the timed ticks only climb the ladder (Noah, Dec
## 21: tick-only chords meant most hits made no sound).
## `clean`: at full strength; softer for a hit that isn't Flawless, whose own note must stand out.
func strike(finisher: bool, clean := true) -> void:
	_calm = 0.0
	_hit_chord(maxi(_rung, 1), finisher or _rung >= int(_data.get("open_from", 8)), 0.0 if clean else PLAIN_DB)


## The note for the `run`th Flawless hit in a row: one in the chord the bed is playing, above the last one. "" music: G minor pentatonic.
const PLAIN_DB := -4.0
const SONG := Vector2i(67, 91)             # midi: where the climb starts, and its top
var _song := 0
func flawless_note(run: int) -> int:
	var pcs: Array = _chord()[1] if _running and not _data.is_empty() else [0, 2, 5, 7, 10]
	var from := SONG.x if run <= 1 else mini(_song + 1, SONG.y)
	_song = SONG.y
	for m in range(from, SONG.y + 1):
		if pcs.has(m % 12) or pcs.has(float(m % 12)):
			_song = m
			break
	return _song


## The player was hit (Player.damaged): tension for HURT_WINDOW seconds.
func hurt() -> void:
	_calm = 0.0                                   # being hit starts a fight if nothing has yet
	_hurt.append(_fight_t if _fighting else 0.0)


# ---------------- the music ----------------

func _process(delta: float) -> void:
	if not _running or _sync == null:
		return
	var pos := _player.get_playback_position()
	_clock = pos if pos > 0.0 else fmod(_clock + delta, _loop)
	_watch_player()
	_since_hit += delta
	_fight_step(delta)
	_strum(delta)
	if _tag_at >= 0.0:
		_tag_at -= delta
		if _tag_at < 0.0:
			_play_tag()
	_layers(delta)
	_dip_for = maxf(_dip_for - delta, 0.0)
	_dip = move_toward(_dip, CUE_DIP if _dip_for > 0.0 else 0.0, delta * absf(CUE_DIP) / (0.15 if _dip_for > 0.0 else 0.8))
	_apply()


## Hook the player's damaged signal (the player node changes with every floor).
func _watch_player() -> void:
	if is_instance_valid(_player_node):
		return
	_player_node = get_tree().get_first_node_in_group("Player")
	if _player_node and _player_node.has_signal("damaged"):
		_player_node.connect("damaged", func(_a): hurt())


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
	var was := _fighting
	_fighting = _calm < FIGHT_HOLD
	if _fighting and not was:
		_fight_t = 0.0
		_hurt = _hurt.filter(func(t): return t == 0.0)   # keep a hit that started this fight
		_tag_fade = false
		_tag_at = -1.0
	elif was and not _fighting and held:
		_top = 0                                    # (no cadence: the combo, and its music, go on to the next fight)
	elif was and not _fighting:
		# the cadence lands on the next half bar (at most 1.8 s; a whole bar read as lag)
		var half := 2.0 * _beat
		_tag_at = half - fmod(_clock, half)
	if _fighting:
		_fight_t += delta


func _tension() -> int:
	if not _fighting:
		return 0
	var lv := mini(LINGER_MAX, int(_fight_t / LINGER_STEP))
	var recent := 0
	for t in _hurt:
		if _fight_t - t < HURT_WINDOW:
			recent += 1
	return mini(4, lv + mini(HURT_MAX, recent))


func _layers(delta: float) -> void:
	var live := playing() or held
	var from: Dictionary = _data["stem_from"]
	var want := {}
	for k in STEMS:
		var f := int(from[k])
		want[k] = (live and _rung >= f) or (_fighting and f <= 2 and _top >= f)
	want["open"] = live and _rung >= int(_data.get("open_from", 8))
	var lv := _tension()
	for i in TENSION.size():
		want[TENSION[i]] = lv >= i + 1
	for k in want:
		var on: bool = want[k] and not _tag_fade
		if on and _target[k] == 0.0:
			if _wait[k] < 0.0:                 # rise on the next beat (combo) or bar (tension)
				var unit := _bar if k in TENSION else _beat
				_wait[k] = unit - fmod(_clock, unit)
			_wait[k] -= delta
			if _wait[k] <= 0.0:
				_target[k] = 1.0
				_wait[k] = -1.0
		elif not on:
			_target[k] = 0.0
			_wait[k] = -1.0
		var up := OPEN_IN if k == "open" else (TENSION_IN if k in TENSION else FADE_IN)
		var dn := TAG_FADE if _tag_fade else (OPEN_OUT if k == "open" else (TENSION_OUT if k in TENSION
				else (HOLD_OUT if int(from.get(k, 9)) <= 2 else FADE_OUT)))
		_gain[k] = move_toward(_gain[k], _target[k], delta / (up if _target[k] > _gain[k] else dn))
	if _tag_fade:
		var any := false
		for k in _gain:
			any = any or _gain[k] > 0.0
		if not any:
			_tag_fade = false
			_top = 0
			_rung = 0


## Push the gains to the synced streams: equal-power bed/open crossfade, the bed dipping under
## the layers, a cosine ease on every fade.
func _apply() -> void:
	if _sync == null:
		return
	var ease := func(g: float) -> float: return (1.0 - cos(PI * g)) / 2.0
	var layers := 0.0
	for k in STEMS:
		layers += ease.call(_gain[k])
	for k in TENSION:
		layers += 0.7 * ease.call(_gain[k])
	var duck := -DUCK_DB * layers + _dip
	var o: float = ease.call(_gain["open"])
	_vol("bed", linear_to_db(maxf(sqrt(1.0 - o), 0.0001)) + duck)
	_vol("open", linear_to_db(maxf(sqrt(o), 0.0001)) + duck)
	for k in STEMS + TENSION:
		_vol(k, linear_to_db(maxf(ease.call(_gain[k]), 0.0001)) + _dip)


func _vol(k: String, db: float) -> void:
	if _index.has(k):
		_sync.set_sync_stream_volume(int(_index[k]), maxf(db, -80.0))


## The chord the bed is playing: its pitch classes, sorted, and its name.
func _chord() -> Array:
	var bars: Array = _data["chord_by_bar"]
	var name: String = bars[int(_clock / _bar) % bars.size()]
	return [name, _data["chords"][name]["pcs"]]


## The chord tones from C3 up, and where a hit chord for `rung` starts among them.
func _voicing(rung: int) -> Array:
	var pcs: Array = _chord()[1]
	var tones: Array[int] = []
	for m in range(48, 80):
		if pcs.has(float(m % 12)) or pcs.has(m % 12):
			tones.append(m)
	if tones.size() < 4:
		return [tones, -1]
	var lo := 0
	while lo < tones.size() and tones[lo] < 50:
		lo += 1
	var top := 0
	for i in tones.size():
		if tones[i] <= 74:
			top = i
	return [tones, mini(lo + int((rung - 1) / 2.0), top - 2)]


func _turn(rung: int) -> void:
	var v := _voicing(rung)
	var tones: Array = v[0]
	var base: int = v[1]
	if base < 0:
		return
	_queue.append([0.14, tones[mini(base + 3, tones.size() - 1)], HIT_DB - 3.0])
	_queue.append([0.26, tones[base + 2], HIT_DB - 4.0])


func _hit_chord(rung: int, finisher: bool, db := 0.0) -> void:
	var ch := _chord()
	var v := _voicing(rung)
	var tones: Array = v[0]
	var base: int = v[1]
	if base < 0:
		return
	var notes: Array[int] = [tones[base], tones[base + 1], tones[base + 2]]
	var vol := HIT_DB + (0.0 if finisher else -1.4) + db
	if finisher:                                  # the finisher adds the root an octave down
		var root := int(_data["chords"][ch[0]]["root"])
		while root >= 48:
			root -= 12
		while root < 36:
			root += 12
		notes.push_front(root)
	for i in notes.size():
		var m := notes[i]
		_queue.append([i * HIT_STRUM, m, vol + (2.5 if m < 48 else 0.0)])   # the low root a little louder


func _strum(delta: float) -> void:
	var i := 0
	while i < _queue.size():
		_queue[i][0] -= delta
		if _queue[i][0] <= 0.0:
			_one_shot(_harp.get(int(_queue[i][1])), float(_queue[i][2]))
			_queue.remove_at(i)
		else:
			i += 1


func _play_tag() -> void:
	_tag_fade = true
	var ch := _chord()
	_one_shot(_tags.get(ch[0]), 0.0)


func _one_shot(s: AudioStream, db: float) -> void:
	if s == null:
		return
	for p in _pool:
		if not p.playing:
			p.stream = s
			p.volume_db = MUSIC_DB + db
			p.play()
			return
	_pool[0].stream = s                             # all busy: take the first (the oldest note)
	_pool[0].volume_db = MUSIC_DB + db
	_pool[0].play()
