extends SceneTree
## Not a pass/fail test: skills that are ready or running, as they show on your hands, weapon, shield and staff
## (SkillLooks), one picture each in a sheet. QA_SHOW: what to show, comma-separated `class:skill=strength+skill=strength`
## (skills: SkillLooks.ON, PlayerSkills.showing; block=1 holds the shield up, swing=1 swings the weapon). QA_HEAD the weapon, QA_OUT the file, QA_COLS pictures a row (default 4).
## xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 1280x720 --fixed-fps 60 -s tools/qa/skill_looks_shot.gd
const ALL := "grappler:current=1,grappler:frenzy=1,grappler:grit=1,grappler:hearth=1,grappler:edge=0.4,grappler:edge=1," \
		+ "grappler:riptide=1,grappler:polish=1,arcanist:spellblade=1,arcanist:charge=1,guardian:aegis=1,guardian:bastion=0.6," \
		+ "guardian:iron=1,grappler:studs=4,grappler:trophies=6,grappler:ghost=1,grappler:air=1+winds=3,grappler:smear=1," \
		+ "grappler:lines=1,grappler:white=1"
const HOLD := 24
var _f := 0
var _i := -1
var _sheet: Image
var _runs: Array = []


func _env(k: String, d: String) -> String:
	return OS.get_environment(k) if OS.get_environment(k) != "" else d


func _process(_d: float) -> bool:
	_f += 1
	RenderingServer.render_loop_enabled = _f >= 88 and (_f - 90 + HOLD * 2) % HOLD >= HOLD - 3 or _f == 90
	var game = root.get_node_or_null("Game")
	if _f == 3:
		seed(5)
		_runs = Array(_env("QA_SHOW", ALL).split(","))
		game.player_class = "grappler"
		game.start_sandbox()
		game.god = true
	if _f == 60:
		for n in get_nodes_in_group("HUD"):
			n.visible = false
		game.equipped.head.type = _env("QA_HEAD", "hatchet")
	if _f < 90 or (_f - 90) % HOLD != 0:
		return false
	var p = get_first_node_in_group("Player")
	var cols := int(_env("QA_COLS", "4"))
	if _i < 0:
		_sheet = Image.create(640 * cols, 360 * ceili(float(_runs.size()) / cols), false, Image.FORMAT_RGB8)
	else:
		var img := root.get_texture().get_image()
		img.convert(Image.FORMAT_RGB8)
		img.resize(640, 360, Image.INTERPOLATE_NEAREST)
		_sheet.blit_rect(img, Rect2i(0, 0, 640, 360), Vector2i(_i % cols * 640, _i / cols * 360))
	_i += 1
	if _i >= _runs.size():
		_sheet.save_png(_env("QA_OUT", "/tmp/skill_looks.png"))
		quit()
		return false
	var want: PackedStringArray = String(_runs[_i]).split(":")
	var show := {}
	Input.action_release("block")
	Input.action_release("attack")
	for s in want[1].split("+"):
		show[s.get_slice("=", 0)] = float(s.get_slice("=", 1))
	game.player_class = want[0]
	for slot in ["face", "rim", "emblem", "hook", "chain", "glove", "staff", "sgem"]:
		game.equipped.erase(slot)
	match want[0]:
		"guardian":
			game.equipped.merge({"face": {"kind": "face", "type": "oak", "rarity": 0, "affixes": []}, "rim": {"kind": "rim", "type": "iron", "rarity": 0, "affixes": []}})
		"grappler":
			game.equipped.merge({"hook": {"kind": "hook", "type": "claw", "rarity": 0, "affixes": []}, "chain": {"kind": "chain", "type": "rope", "rarity": 0, "affixes": []}, "glove": {"kind": "glove", "type": "leather", "rarity": 0, "affixes": []}})
		"arcanist":
			game.equipped.merge({"staff": {"kind": "staff", "type": "ash", "rarity": 0, "affixes": []}})
	if show.has("block"):
		Input.action_press("block")
	if show.has("swing"):
		Input.action_press("attack")
	game.dev_looks = {"burn": 6} if show.has("white") else {}
	game.recalc()                             # (the shield's guard numbers, or it won't go up)
	p.viewmodel.rebuild()
	p.viewmodel.rebuild_shield()
	p.viewmodel.rebuild_grapple()
	p.viewmodel.rebuild_staff()
	p.viewmodel.skills.force = show
	p.skill_fx.blade_color = Color(1.0, 0.5, 0.2)
	return false
