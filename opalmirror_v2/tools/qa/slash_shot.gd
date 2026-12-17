extends SceneTree
## Hit slash preview (Forge to opal, by multiplier): lines up Sandstone's 3D-model enemies and two sprite enemies in the sandbox,
## hits each through Player.deal_melee_hit with a different timing and streak, and saves the frame
## to QA_OUT (default /tmp/slash.png) shortly after. Also checks no white flash fired.
## QA_STYLE=slash|chop|stab|spike|blunt draws that mark shape (HitSlash styles) on every enemy.
## xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 1280x720 -s tools/qa/slash_shot.gd
const LINEUP := [
	["sentry", {"timed": false, "grade": 1, "mult": 1.0}, "off the beat, x1"],
	["scarab", {"timed": true, "grade": 1, "mult": 1.5}, "x1.5 warm white"],
	["burrower", {"timed": true, "grade": 1, "mult": 2.8}, "x2.8 gold, glow"],
	["toad", {"timed": true, "grade": 1, "mult": 3.8}, "x3.8 opal, ring, streaks"],
	["opalbuster", {"timed": true, "grade": 2, "mult": 5.6}, "x5.6 Flawless, ring, tip flare, blaze"],
]
var _f := 0
var _enemies: Array = []
var _shot := -1
var _delay := int(OS.get_environment("QA_DELAY")) if OS.get_environment("QA_DELAY") != "" else 4

func _process(_d: float) -> bool:
	_f += 1
	var game = root.get_node_or_null("Game")
	if game == null:
		return false
	if _f == 3:
		game.start_sandbox()
		game.god = true
	if _f == 120:
		var d = get_first_node_in_group("Dungeon")
		if d == null:
			for n in root.get_children():
				if n.has_method("sandbox_spawn"):
					d = n
		var dun = _find(root, "sandbox_spawn")
		var p = dun.player
		var head := p.get_node("Head") as Node3D
		var fwd := -head.global_transform.basis.z
		fwd.y = 0.0
		fwd = fwd.normalized()
		var right := fwd.cross(Vector3.UP)
		for i in LINEUP.size():
			var e = dun.ENEMY_SCENES[LINEUP[i][0]].instantiate()
			dun.entities.add_child(e)
			e.global_position = p.global_position + fwd * (5.5 + (0.8 if i == 2 else 0.0)) + right * (float(i) - 2.0) * 1.7 + Vector3.UP * 0.05
			dun.register_enemy(e, false)
			e.make_dummy()
			_enemies.append(e)
	if _f == 150:
		var p = _find(root, "sandbox_spawn").player
		var cam: Camera3D = p.camera
		for i in _enemies.size():
			var e = _enemies[i]
			e.global_position.y = e.global_position.y   # stay put
			var info: Dictionary = LINEUP[i][1].duplicate()
			if OS.get_environment("QA_STYLE") != "":
				info["style"] = OS.get_environment("QA_STYLE")
			var a := deg_to_rad([-25.0, 160.0, 20.0, -150.0, 35.0][i])
			info["dir"] = (cam.global_transform.basis.x * cos(a) + cam.global_transform.basis.y * sin(a)).normalized()
			p.melee_slash = info
			# the blade's contact as it often is: on the body's edge (alternating sides, high or low)
			var side: Vector3 = cam.global_transform.basis.x * (1.0 if i % 2 == 0 else -1.0)
			var contact: Vector3 = e.global_position + Vector3.UP * e.body_height * (0.25 if i % 2 == 0 else 0.92) + side * e.body_radius
			p.deal_melee_hit(e, 1.0, 0.0, Vector3.ZERO, contact)
			p.melee_slash = {}
			var bs = e.sprite
			print("SLASH ", LINEUP[i][0], " ", LINEUP[i][2], " flash_t=", bs.get("_flash_t") if bs else "n/a")
		var n := 0
		var px = get_nodes_in_group("WorldTextLayer")[0].get_node_or_null("SlashPixels")
		for c in (px.get_child(0).get_children() if px else []):
			if c.get_script() == load("res://scripts/Visual/hit_slash.gd"):
				n += 1
		print("SLASH marks on screen: ", n)
		_shot = _f + _delay
	if _f == _shot:
		var img := root.get_texture().get_image()
		var out := OS.get_environment("QA_OUT") if OS.get_environment("QA_OUT") != "" else "/tmp/slash.png"
		img.save_png(out)
		print("saved ", out)
		quit()
	return false

func _find(n: Node, m: String) -> Node:
	if n.has_method(m):
		return n
	for c in n.get_children():
		var r := _find(c, m)
		if r:
			return r
	return null
