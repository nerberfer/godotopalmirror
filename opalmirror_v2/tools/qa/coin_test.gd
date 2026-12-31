extends SceneTree
## Coins: a dropped one bounces, knocks and comes to rest hovering; walking up to a pile takes every coin, with its clinks in turn;
## a shard is a coin without levels; salvage sounds.
## Usage: godot --headless --path . --fixed-fps 60 -s tools/qa/coin_test.gd
## With a display (xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 1920x1080 --fixed-fps 60 -s ...) and
## QA_OUT=<folder> it saves pictures of the drop and the pickup.
const COIN := "res://scenes/pickups/coin.tscn"
var _f := 0
var _bad := false
var _g
var _p: Node3D
var _coins: Array = []
var _heard := {}
var _at := Vector3.ZERO
var _had := 0
var _n := 0
var _low := 99.0


func _check(name: String, ok: bool, info := "") -> void:
	print("COIN %s %s %s" % ["PASS" if ok else "FAIL", name, info])
	_bad = _bad or not ok


## Metres from `at` down to the floor.
func _over(at: Vector3) -> float:
	var hit: Dictionary = _p.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.3, at + Vector3.DOWN * 6.0, 1))
	return at.y - hit.position.y if not hit.is_empty() else 99.0


func _physics_process(_d: float) -> bool:
	_f += 1
	if _f == 3:
		seed(7)
		_g = root.get_node("Game")
		_g.set_meta("ruin_seed", 7)
		_g.start_sandbox()
	if _f == 60:
		_p = get_first_node_in_group("Player")
		root.get_node("Sfx").played.connect(func(n: String) -> void: _heard[n] = int(_heard.get(n, 0)) + 1)
		var fwd := -_p.get_viewport().get_camera_3d().global_basis.z
		fwd = Vector3(fwd.x, 0, fwd.z).normalized()
		_at = _p.global_position + fwd * 4.2
		_at.y -= _over(_at)
		for i in 10:
			var c: Node3D = load(COIN if i < 9 else "res://scenes/pickups/shard.tscn").instantiate()
			_p.get_parent().add_child(c)
			c.global_position = _at + Vector3.UP * 0.9
			_coins.append(c)
	if _f > 60 and _f <= 200:
		_low = minf(_low, _over(_coins[0].global_position))
	if _f == 200:
		_check("rests hovering", _coins.all(func(c): return not c._falling and absf(_over(c.global_position) - 0.35) < 0.06), str(_coins.map(func(c): return snappedf(_over(c.global_position), 0.01))))
		_check("bounced off the floor", _low > 0.05 and _low < 0.25 and _coins[0]._bounces == 3, "lowest %.2f" % _low)
		_check("knocks on the floor", _heard.get("coin_drop", 0) >= 2, str(_heard))
		_check("a shard is a coin without levels", _coins[9].kind == "coin" and _coins[9].get_node_or_null("Sprite3D") == null)
		_had = _g.coins
	if _f > 200 and _f < 260:                                   # walk up to them
		_p.global_position = _p.global_position.move_toward(Vector3(_at.x, _p.global_position.y, _at.z), 0.1)
	if _f == 380:
		_check("all taken", _g.coins >= _had + 10 and _coins.all(func(c): return not is_instance_valid(c)), "%d to %d" % [_had, _g.coins])
		_check("clinks", _heard.get("coin", 0) >= 3, str(_heard))
		var i: int = _g.bag.find(null)
		_g.bag[i] = load("res://scripts/Items/item_db.gd").make_item("gem", "ruby", 0, 1)
		var v: int = _g.salvage(i)
		_check("salvage pours", v > 0 and _heard.get("coins_gain", 0) == 1)
		print("COIN done: ", "FAILED" if _bad else "all passed")
		quit(1 if _bad else 0)
	if OS.get_environment("QA_OUT") != "" and DisplayServer.get_name() != "headless":
		# drawn only around the frames it saves (needs --fixed-fps; nothing here uses GPU particles)
		var shot := (_f > 62 and _f < 130 and _f % 4 == 0) or (_f > 196 and _f < 260 and _f % 3 == 0)
		if shot:
			root.get_texture().get_image().save_png(OS.get_environment("QA_OUT").path_join("f%03d.png" % _n))
			_n += 1
		RenderingServer.render_loop_enabled = _f < 5 or shot or (_f + 1) % 4 == 0 and _f > 58 and _f < 130 or _f > 190 and _f < 260 and (_f + 1) % 3 == 0
	return false
