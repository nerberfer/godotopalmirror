extends Node
## Sound effects (autoload "Sfx").
##
##   Sfx.play("whoosh_c")                      2D, for the player's own sounds
##   Sfx.play_at("hit_flesh", world_pos)       3D, placed in the dungeon (falls off, pans)
##
## Each name has several variants on disk (assets/audio/sfx/<name>_1.wav, _2 ...), made by
## tools/sfx_synth.py. A play picks a variant (never the same one twice in a row) and nudges
## its pitch, so repeats don't sound copy-pasted.
##
## Buses (made here, so there's no bus layout file to keep in sync):
##   Master <- SFX (dungeon reverb). The "Volume" setting drives Master.

const DIR := "res://assets/audio/sfx/"

## name: [variants, volume dB, pitch jitter (+/- fraction)]
## Files all peak at -3 dBFS (tools/sfx_synth.py), so these levels are the mix.
const SOUNDS := {
	# combat
	"whoosh_rl": [3, 1.0, 0.05],
	"whoosh_lr": [3, 1.0, 0.05],
	"whoosh_c": [3, -2.0, 0.06],
	"whoosh_heavy": [3, 0.0, 0.04],
	"hit_flesh": [5, -2.0, 0.07],
	"hit_heavy": [3, 0.0, 0.05],
	"hit_crit": [2, -4.0, 0.04],
	"glance_stone": [3, -2.0, 0.07],
	"spatter": [3, -10.0, 0.1],
	# movement
	"footstep": [6, -16.0, 0.07],
	"jump": [3, -11.0, 0.06],
	"land_light": [3, -10.0, 0.06],
	"land_heavy": [3, -4.0, 0.05],
	"meteor_land": [2, 0.0, 0.04],
	"dash": [3, -8.0, 0.06],
	"air_jump": [3, -9.0, 0.06],
	"wall_jump": [3, -8.0, 0.06],
	"slide": [2, -9.0, 0.05],
	"mantle": [2, -9.0, 0.06],
	"wall_bonk": [3, -4.0, 0.06],
}

## Fired for every sound played (name). Used by tests/combat_harness.
signal played(sname: String)

const POOL_2D := 8
const POOL_3D := 16

var _streams := {}          # name -> Array[AudioStream]
var _last := {}             # name -> last variant index
var _pool2d: Array[AudioStreamPlayer] = []
var _pool3d: Array[AudioStreamPlayer3D] = []
var _host3d: Node3D = null  # 3D players live in the dungeon's world


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_make_buses()
	for sname in SOUNDS:
		var list: Array[AudioStream] = []
		for i in int(SOUNDS[sname][0]):
			var path := "%s%s_%d.wav" % [DIR, sname, i + 1]
			if ResourceLoader.exists(path):
				list.append(load(path))
		_streams[sname] = list
	for i in POOL_2D:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_pool2d.append(p)
	Game.settings_changed.connect(_apply_volume)
	_apply_volume()


func _make_buses() -> void:
	if AudioServer.get_bus_index("SFX") != -1:
		return
	AudioServer.add_bus()
	var i := AudioServer.bus_count - 1
	AudioServer.set_bus_name(i, "SFX")
	AudioServer.set_bus_send(i, "Master")
	# a stone dungeon: short pre-delay, medium room, dark tail, kept subtle
	var verb := AudioEffectReverb.new()
	verb.predelay_msec = 22.0
	verb.predelay_feedback = 0.25
	verb.room_size = 0.55
	verb.damping = 0.65
	verb.spread = 0.9
	verb.hipass = 0.12
	verb.dry = 1.0
	verb.wet = 0.16
	AudioServer.add_bus_effect(i, verb)
	# keep big stacked hits from clipping
	var lim := AudioEffectHardLimiter.new()
	lim.ceiling_db = -0.5
	AudioServer.add_bus_effect(0, lim)


func _apply_volume() -> void:
	var v := float(Game.settings.get("volume", 0.8))
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(v, 0.0001)))
	AudioServer.set_bus_mute(0, v <= 0.001)


func _pick(sname: String) -> AudioStream:
	var list: Array = _streams.get(sname, [])
	if list.is_empty():
		return null
	var i := randi() % list.size()
	if list.size() > 1 and i == int(_last.get(sname, -1)):
		i = (i + 1) % list.size()
	_last[sname] = i
	return list[i]


func _pitch(sname: String, pitch: float) -> float:
	var j := float(SOUNDS[sname][2])
	return pitch * (1.0 + randf_range(-j, j))


## A sound heard as your own (no position): swings, footsteps, UI. Returns the player
## (to stop it early with fade_out), or null.
func play(sname: String, vol_db: float = 0.0, pitch: float = 1.0) -> AudioStreamPlayer:
	var s := _pick(sname)
	if s == null:
		return null
	played.emit(sname)
	var p := _free_2d()
	p.stream = s
	p.volume_db = float(SOUNDS[sname][1]) + vol_db
	p.pitch_scale = _pitch(sname, pitch)
	p.play()
	return p


## Fade out a sound started with play() (e.g. the slide when you jump out of it). Does
## nothing if that player has since moved on to another sound.
func fade_out(p: AudioStreamPlayer, stream: AudioStream, time: float = 0.12) -> void:
	if p == null or not p.playing or p.stream != stream:
		return
	var tw := create_tween()
	tw.tween_property(p, "volume_db", p.volume_db - 30.0, time)
	tw.tween_callback(func():
		if p.stream == stream:
			p.stop())


## A sound out in the world: impacts, clangs. Falls off with distance and pans.
func play_at(sname: String, pos: Vector3, vol_db: float = 0.0, pitch: float = 1.0) -> void:
	var s := _pick(sname)
	if s == null:
		return
	played.emit(sname)
	var p := _free_3d()
	if p == null:
		play(sname, vol_db - 3.0, pitch)              # no world to put it in: play it flat
		return
	p.stream = s
	p.global_position = pos
	p.volume_db = float(SOUNDS[sname][1]) + vol_db
	p.pitch_scale = _pitch(sname, pitch)
	p.play()


## Play `sname` `delay` seconds from now (game time).
func play_later(sname: String, delay: float, vol_db: float = 0.0, pitch: float = 1.0) -> void:
	get_tree().create_timer(delay, false).timeout.connect(play.bind(sname, vol_db, pitch))


func _free_2d() -> AudioStreamPlayer:
	for p in _pool2d:
		if not p.playing:
			return p
	return _pool2d[0]                                 # all busy: cut the oldest-started


func _free_3d() -> AudioStreamPlayer3D:
	var host := get_tree().get_first_node_in_group("Dungeon") as Node3D
	if host == null:
		return null
	if host != _host3d:
		# a new floor: the old players went with the old dungeon
		_host3d = host
		_pool3d.clear()
		for i in POOL_3D:
			var p := AudioStreamPlayer3D.new()
			p.bus = "SFX"
			p.unit_size = 4.0
			p.max_distance = 40.0
			p.attenuation_filter_cutoff_hz = 9000.0
			p.attenuation_filter_db = -12.0
			host.add_child(p)
			_pool3d.append(p)
	for p in _pool3d:
		if not p.playing:
			return p
	return _pool3d[0]
