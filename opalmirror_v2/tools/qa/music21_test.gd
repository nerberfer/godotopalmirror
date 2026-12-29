extends SceneTree
## Music 2.1 (MusicDirector) without a level: a stand-in player and dungeon drive the flow meter,
## a fight (a live combo), the resolve, two rooms, a stinger, a finisher ornament and the combo's
## instruments (joining, thinning as the timer runs out, going with the combo), and the
## director's state is printed every second.
## Usage: godot --headless --path . -s tools/qa/music21_test.gd
## No game class names here: naming them compiles before the autoloads exist.

const PLAYER_SRC := """extends CharacterBody3D
signal damaged(amount)
var _dash_t := 0.0
var _sliding := false
var _walljumps := 0
"""
const DUNGEON_SRC := """extends Node
var room := ""
func music_room() -> String:
	return room
"""

var _t := 0.0
var _next := 0.0
var _ready_done := false
var _pl: CharacterBody3D
var _dg: Node
var _fails: Array[String] = []
var _seen := {}
var _prev := 0.0


func _make(src: String) -> Object:
	var s := GDScript.new()
	s.source_code = src
	s.reload()
	return s.new()


func _process(delta: float) -> bool:
	var sfx := root.get_node_or_null("Sfx")
	var game := root.get_node_or_null("Game")
	if sfx == null or game == null:
		return false
	var d: Node = sfx.get("director")
	if not _ready_done:
		_ready_done = true
		_pl = _make(PLAYER_SRC)
		_pl.add_to_group("Player")
		root.add_child(_pl)
		_dg = _make(DUNGEON_SRC)
		_dg.add_to_group("Dungeon")
		root.add_child(_dg)
		game.music_v2 = true
		sfx.switch_music()
		sfx.play_ambience("sandstone")
		print("system is director: ", sfx.groove == d)
		return false
	_prev = _t
	_t += delta
	# script: idle, then moving fast, a fight, calm again, rooms
	_pl.velocity = Vector3(12, 0, 0) if _t > 3.0 and _t < 14.0 else Vector3.ZERO
	if _t > 5.0 and _t < 14.0 and fmod(_t, 2.0) < delta:
		_pl._dash_t = 0.2
	elif fmod(_t, 2.0) > 0.3:
		_pl._dash_t = 0.0
	d.alive = _t > 16.0 and _t < 24.0
	if _at(18.0):
		d.strike(true)
		print("pool busy after ornament: ", _busy(d))
		if _busy(d) < 2:
			_fails.append("the finisher ornament didn't play")
	if _at(20.0):
		d.tick(3, true, 0.857, 0.0)
	_dg.room = "cavern" if _t > 40.0 and _t < 46.0 else ("chasm" if _t >= 46.0 and _t < 52.0 else "nave")
	if _at(53.0):
		sfx.stinger("mirror")
		print("pool busy after stinger: ", _busy(d))
	# a combo with no enemy about (on the way to the next room), its timer running low and filled again
	d.count = 0 if _t < 57.0 or _t > 70.0 else (4 if _t < 60.0 else 16)
	d.left = 1.0 if _t > 64.0 and _t < 66.5 else 10.0
	var sec := String(d.get("_sec"))
	_seen[sec] = true
	if _t >= _next:
		_next += 1.0
		var g: Dictionary = d.get("_gain")
		var parts := []
		for k in ["x_base", "x_motif", "x_flow1", "x_flow2", "x_flow3", "f_base", "f_flow"]:
			parts.append("%s %.2f" % [k.substr(0, 1) + k.substr(k.length() - 1), float(g[k])])
		var stems := ""
		for k in d.get("_combo"):
			stems += "#" if float(g[k]) > 0.5 else "."
		print("%5.1f  %-10s flow %.2f lv %d  fight %s  room %-6s lp %5.0f  %s  combo %s" % [_t, sec, float(d.get("_flow")),
			int(d.get("_flow_lv")), d.in_fight(), String(d.get("_room")), float(d.get("_lp")), "  ".join(parts), stems])
	_check(d)
	if _t > 78.0:
		for s in ["explore", "to_fight", "fight", "to_resolve", "resolve"]:
			if not _seen.has(s):
				_fails.append("never in " + s)
		print("FAILS: ", _fails if not _fails.is_empty() else "none")
		quit(1 if not _fails.is_empty() else 0)
	return false


func _busy(d: Node) -> int:
	var n := 0
	for p in d.get("_pool"):
		if (p as AudioStreamPlayer).playing:
			n += 1
	return n


func _check(d: Node) -> void:
	var g: Dictionary = d.get("_gain")
	if _at(13.5) and int(d.get("_flow_lv")) < 2:
		_fails.append("flow never reached level 2 while moving fast")
	if _at(13.5) and float(g["x_flow1"]) < 0.9:
		_fails.append("the bass pulse didn't come in")
	if _at(22.0) and (float(g["f_base"]) < 0.9 or float(g["x_base"]) > 0.1):
		_fails.append("the fight didn't take over")
	if _at(39.0) and (String(d.get("_sec")) != "explore" or float(g["x_base"]) < 0.9 or float(g["f_base"]) > 0.01):
		_fails.append("explore didn't come back after the fight")
	if _at(45.5) and float(d.get("_lp")) > 1500.0:
		_fails.append("the cavern didn't muffle")
	if _at(51.5) and float(g["x_motif"]) > 0.2:
		_fails.append("the chasm kept the motif")
	for want: Array in [[56.5, 0], [59.9, 3], [63.9, 6], [66.4, 2], [69.0, 6], [72.0, 0]]:
		if _at(want[0]):
			var n := 0
			for k in d.get("_combo"):
				n += 1 if float(g[k]) > 0.9 else 0
			if n != want[1]:
				_fails.append("%d combo instruments at %.1f s, not %d" % [n, want[0], want[1]])
	if _at(69.5) and not d.in_fight():
		_fails.append("the fight music left a living combo")
	if _at(77.5) and (String(d.get("_sec")) != "explore" or float(g["f_base"]) > 0.01):
		_fails.append("explore didn't come back after the combo")


func _at(x: float) -> bool:
	return _prev < x and _t >= x
