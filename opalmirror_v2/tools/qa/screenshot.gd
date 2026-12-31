extends SceneTree
## Starts a run on QA_FLOOR, waits, saves a screenshot from the player's view.
## QA_INVENTORY=1 opens the inventory first (to check UI text). QA_HURT=1: the opal chest is lost (the gem on the time line changes colour). QA_SANDBOX=1: the sandbox hub.
## QA_CHEST=floor|vault|bronze|silver|gold|opal_bronze|opal_silver|opal_gold stands that chest in front of you and
## opens its choice, option QA_PICK chosen (0 = first); QA_PICK=none leaves the chest shut. QA_CHEST=real goes to the
## floor's own chest instead. QA_LEVELUP=1 opens the level-up screen after the mirror.
## QA_COMBO=1 fills the string list (a full 8 rows, with a dodge counter) and the style panel's
## score and milestone lines, to check the right side of the HUD.
## QA_BOSSPIT=9 (with QA_FLOOR=6) stands 9 m from the floor's boss in its pit, looking at it.
## QA_ARCS=1 drains some stamina and guard first, so the crosshair arcs show.
## QA_SPELLRING=1 holds the Arcanist cast countdown ring (violet). Use with QA_CLASS=arcanist.
## QA_CLASS=grappler (etc.) starts the run as that class (default guardian).
## QA_CURSED=1 (with QA_INVENTORY=1) wears a cursed head and gem and hovers a cursed one in the bag (QA_HOVER as below; "worn":
## the head you wear). With QA_CHEST it is the chest's first option.
## QA_FAST=1 (with --fixed-fps 60): draws only the last frames, several times quicker without a GPU.
## QA_OFFER=glove:twin,rim:wide,skyfall (with QA_CHEST) puts those parts first in it: kind:type for a plain one, an id for a named one.
## QA_FLASK=deep,quick (with QA_CHEST) makes the chest's first options those flasks, to check how a card compares them.
## QA_ITEMS=1 (with QA_INVENTORY=1) fills the bag with themed parts and hovers bag slot QA_HOVER (0 = first), to check
## theme pips, the folded tooltip and the theme compare.
## QA_ALLFX=1 (with QA_SANDBOX=1) switches every F1 effect on, to check the Build block when it is full.
## QA_TAB=stats|move|status|combo|skill (with QA_INVENTORY=1) opens that Character tab.
## QA_PERKS=treasure_map,... has those skills on; QA_FUSION=1 learns the way to the run's first Fusion and
## one of its statuses' keystones.
## QA_RXHOVER=1 (with QA_ITEMS=1) hovers the Build block's first Fusion instead.
## QA_F1TAB=Effects (with QA_SANDBOX=1) opens the F1 sandbox menu on that tab.
## QA_SHIELD=iron,spiked,bash equips that shield face, rim and emblem (Guardian; any may be left empty).
## QA_BLOCK=1 holds the shield (or off-hand) raised, to check the back of the shield and the hand on it.
## QA_RICHTEXT=1 overlays a rich-text line, normal and [b]bold[/b], to check the UI font weights.
var _f := 0
var _shot_at := -1
var _the_chest


## A chest 2 m in front of the player, facing them.
func _chest(kind: String) -> void:
	var hud = get_first_node_in_group("HUD")
	if hud._skill_panel.visible:
		hud._close_skills()                              # (a dev run past floor 1 opens on the level-up screen)
	var pl = get_first_node_in_group("Player")
	if kind == "real":
		_the_chest = get_first_node_in_group("Chest")
		var z: Vector3 = _the_chest.global_transform.basis.z
		pl.global_position = _the_chest.global_position + z * 2.6 + Vector3.UP * 1.0
		pl.get_node("Head").rotation.y = atan2(z.x, z.z)
		pl.camera.rotation.x = deg_to_rad(-22.0)
		return
	_the_chest = load("res://scenes/world/chest.tscn").instantiate()
	_the_chest.vault = kind == "vault"
	_the_chest.opal = kind.begins_with("opal_")
	_the_chest.tier = "" if kind in ["floor", "vault"] else kind.trim_prefix("opal_")
	pl.get_parent().add_child(_the_chest)
	var f: Vector3 = -pl.get_node("Head").global_transform.basis.z
	var at: Vector3 = pl.global_position + Vector3(f.x, 0, f.z).normalized() * 2.3
	var hit: Dictionary = pl.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.5, at + Vector3.DOWN * 3.0, 1))
	_the_chest.global_position = hit.position if not hit.is_empty() else at
	pl.camera.rotation.x = deg_to_rad(-30.0)


func _process(_d: float) -> bool:
	_f += 1
	var game = root.get_node_or_null("Game")
	if game == null:
		return false
	if OS.get_environment("QA_FAST") != "":
		# draws nothing until just before the picture: needs --fixed-fps 60, and off if the game ever gets GPU particles
		RenderingServer.render_loop_enabled = _shot_at > 0 and _f >= _shot_at - 8
	if _f == 3:
		game.dev_floor = int(OS.get_environment("QA_FLOOR")) if OS.get_environment("QA_FLOOR") != "" else 1
		if OS.get_environment("QA_SANDBOX") != "":
			game.start_sandbox()
		else:
			game.start_run_as(OS.get_environment("QA_CLASS") if OS.get_environment("QA_CLASS") != "" else "guardian")
		game.god = true
		_shot_at = _f + 200
	if _f == _shot_at - 40 and OS.get_environment("QA_BOSSPIT") != "":
		# QA_BOSSPIT=1 (with QA_FLOOR=6): stand in the boss's pit, QA_BOSSPIT m from the boss, looking at it
		var d = root.get_tree().get_first_node_in_group("Dungeon")
		var hud = root.get_tree().get_first_node_in_group("HUD")
		if hud._skill_panel.visible:
			hud._close_skills()                  # (a dev run past floor 1 opens on the level-up screen)
		for n in root.get_tree().get_nodes_in_group("Enemy"):
			if n.get("boss"):
				var sp: Dictionary = d.ruin.spaces[d.ruin.exit]
				print("BOSS %s in the exit room, a %s, %d gates" % [n.display_name, sp.kind, d._pit_gates.size()])
				var pl = root.get_tree().get_first_node_in_group("Player")
				var away: Vector3 = Vector3(sp.center) - n.global_position
				away.y = 0.0
				away = away.normalized() if away.length() > 0.5 else Vector3.BACK
				pl.global_position = n.global_position + away * float(OS.get_environment("QA_BOSSPIT")) + Vector3.UP * 1.1
				var to: Vector3 = n.global_position + Vector3.UP * 1.5 - (pl.global_position + Vector3.UP * 0.6)
				pl.get_node("Head").rotation.y = atan2(-to.x, -to.z)
				pl.camera.rotation.x = atan2(to.y, Vector2(to.x, to.z).length())
	if _f == _shot_at - 31 and OS.get_environment("QA_HURT") != "":
		root.get_node("Game").floor_hurt = true                  # QA_HURT=1: the opal chest is lost
	if _f == _shot_at - 33 and OS.get_environment("QA_ALLFX") != "":    # every F1 effect on (sandbox)
		var g = root.get_node("Game")
		var db = load("res://scripts/Items/item_db.gd")
		for id in db.LEGENDARY_PROPS:
			g.dev_effects.props[id] = 1.0
		for id in db.AFFIX_THEMES.keys().filter(func(i): return db.gem_of(i) == ""):
			g.dev_effects.affix[id] = float(db.COMBO_AFFIXES[id].max) if db.COMBO_AFFIXES.has(id) else float(db.AFFIXES[id][2])
		g.recalc()
	if _f == _shot_at - 32 and OS.get_environment("QA_ITEMS") != "":
		var g = root.get_node("Game")
		var db = load("res://scripts/Items/item_db.gd")
		var gem = db.make_item("gem", "malachite", 3, 4)
		gem.affixes = [{"id": "c_ignite", "v": 45.0}]
		var eq_gem = db.make_item("gem", "ruby", 2, 3)
		eq_gem.affixes = [{"id": "c_chill", "v": 30.0}, {"id": "c_encore_mend", "v": 3.0}]
		g.equipped["gem"] = eq_gem
		# effects on moves, so the combo chips show theme bands (dash: burn/charge/blood, slide: blood)
		var haft = db.make_item("haft", g.equipped["haft"].type, 2, 3)
		haft.affixes = [{"id": "c_dash_ignite", "v": 30.0}, {"id": "c_dash_charge", "v": 4.0}]
		g.equipped["haft"] = haft
		var boots = db.make_item("boots", "runner", 4, 4)
		boots["prop"] = "vein_runner"
		g.equipped["boots"] = boots
		var head = db.make_item("head", "pick", 4, 5)
		head.affixes = [{"id": "crit", "v": 4.0}, {"id": "dmg_pct", "v": 9.0}, {"id": "c_dash", "v": 22.0}, {"id": "c_weak", "v": 40.0}]
		var sap = db.make_item("gem", "sapphire", 1, 2)
		var topaz = db.make_item("gem", "topaz", 2, 2)
		topaz.affixes = [{"id": "c_shock", "v": 30.0}]
		var items = [gem, head, sap, topaz, db.make_item("gem", "emerald", 3, 3)]
		for i in items.size():
			g.bag[i] = items[i]
		g.recalc()
	if _f == _shot_at - 6 and OS.get_environment("QA_TAB") != "":
		for n in get_nodes_in_group("HUD"):
			var inv = n.get("_inventory")
			if inv != null:
				inv._set_tab(OS.get_environment("QA_TAB"))
	if _f == _shot_at - 32 and OS.get_environment("QA_CURSED") != "":
		var g = root.get_node("Game")
		var db = load("res://scripts/Items/item_db.gd")
		var cu = load("res://scripts/Items/curses.gd")
		seed(int(OS.get_environment("QA_CURSED")))
		g.equipped["head"] = cu.put(db.make_item("head", "maul", 3, 3), "bloodthirst", "brittle")
		g.equipped["gem"] = cu.put(db.make_item("gem", "topaz", 3, 3), "two_faced", "marked")
		g.bag[0] = cu.put(db.make_item("armor", "chain", 3, 3), "timeless", "hollow")
		g.bag[1] = cu.put(db.make_item("boots", "runner", 3, 3), "weightless", "impatient")
		g.bag[2] = cu.put(db.make_item("haft", "wood", 3, 3), "quickening", "blind")
		g.bag[3] = db.make_item("head", "pick", 4, 3)
		g.bag[4] = db.make_item("armor", "leather", 3, 3)
		g.recalc()
		g.inventory_changed.emit()
	if _f == _shot_at - 5 and OS.get_environment("QA_CURSED") != "" and OS.get_environment("QA_INVENTORY") != "":
		for n in get_nodes_in_group("HUD"):
			var inv = n.get("_inventory")
			if inv != null:
				var worn: bool = OS.get_environment("QA_HOVER") == "worn"
				var bs = inv._equip.head if worn else inv._bag[int(OS.get_environment("QA_HOVER"))]
				bs.get_viewport().warp_mouse(bs.get_global_rect().get_center())
				inv._on_hover(bs)
	if _f == _shot_at - 5 and OS.get_environment("QA_ITEMS") != "":
		for n in get_nodes_in_group("HUD"):
			var inv = n.get("_inventory")
			if inv != null:
				if OS.get_environment("QA_RXHOVER") != "":     # hover the Build block's first Fusion instead
					var chip = inv._kit_rx.get_children().filter(func(c): return not c.is_queued_for_deletion())[0]
					var mv := InputEventMouseMotion.new()
					mv.position = root.get_final_transform() * chip.get_global_rect().get_center()
					mv.global_position = mv.position
					root.push_input(mv)
					chip.mouse_entered.emit()
				elif OS.get_environment("QA_HOVER") != "":
					var bs = inv._bag[int(OS.get_environment("QA_HOVER"))]
					bs.get_viewport().warp_mouse(bs.get_global_rect().get_center())
					inv._on_hover(bs)
	if _f == _shot_at - 30 and OS.get_environment("QA_F1TAB") != "":
		for n in get_nodes_in_group("HUD"):
			var sb = n.get("_sandbox_ui")
			if sb != null:
				sb.open()
				sb._show_tab(OS.get_environment("QA_F1TAB"))
	if _f == _shot_at - 30 and OS.get_environment("QA_INVENTORY") != "":
		for n in get_nodes_in_group("HUD"):
			var inv = n.get("_inventory")
			if inv != null and inv.has_method("open"):
				n._open_inventory()                  # (over the level-up screen with QA_LEVELUP=1)
				break
	if _f == _shot_at - 32 and OS.get_environment("QA_LEVELUP") != "":
		var g = root.get_node("Game")                    # QA_LEVELUP=1: the level-up screen after the mirror (2 levels)
		g.mirror_from = g.level
		g.add_xp(g.xp_need() + g.xp_need(g.level + 1))
		g._mirror_levels()
		call_group("HUD", "show_level_screen")
	if _f == _shot_at - 95:
		var g = root.get_node("Game")
		if OS.get_environment("QA_FUSION") != "":
			g.skill_points = 99
			g.at_mirror = true                           # (points can only be spent at the mirror)
			g.take_skill(g.tree.fusions[0])
			g.take_skill(g.tree.clusters[g.tree.nodes[g.tree.fusions[0]].pair[0]][-1])
			g.at_mirror = false
		for id in OS.get_environment("QA_PERKS").split(",", false):
			g.perks[id] = true
	if _f == _shot_at - 90 and OS.get_environment("QA_CHEST") != "":
		_chest(OS.get_environment("QA_CHEST"))
	if _f == _shot_at - 40 and OS.get_environment("QA_CHEST") != "" and OS.get_environment("QA_PICK") != "none":
		_the_chest.rotation.y += deg_to_rad(20.0)
		if OS.get_environment("QA_CURSED") != "":
			var db = load("res://scripts/Items/item_db.gd")
			_the_chest.open_lid()
			_the_chest.options[0] = {"type": "item", "item": load("res://scripts/Items/curses.gd").put(db.make_item("armor", "chain", 3, 2), "timeless", "hollow")}
		if OS.get_environment("QA_OFFER") != "":
			var pf = load("res://scripts/Items/part_fx.gd")
			_the_chest.open_lid()
			var offer := OS.get_environment("QA_OFFER").split(",")
			for i in offer.size():
				var kt := offer[i].split(":")
				_the_chest.options[i] = {"type": "item", "item": pf.plain(kt[0], kt[1], 1) if kt.size() > 1 else pf.make(kt[0], 1)}
		if OS.get_environment("QA_FLASK") != "":
			var fdb = load("res://scripts/Items/item_db.gd")
			var fl := OS.get_environment("QA_FLASK").split(",")
			_the_chest.open_lid()
			for i in fl.size():
				_the_chest.options[i] = {"type": "item", "item": fdb.make_item("flask", fl[i], 2, 1)}
		get_first_node_in_group("HUD").show_chest(_the_chest)
	if _f == _shot_at - 10 and OS.get_environment("QA_CHEST") != "" and OS.get_environment("QA_PICK") != "none":
		var cs = get_first_node_in_group("HUD")._chest_screen
		cs._tw.custom_step(2.0)                          # (past the lid opening)
		cs._select(int(OS.get_environment("QA_PICK")))
	if _f == _shot_at - 25 and OS.get_environment("QA_COMBO") != "":
		call_group("HUD", "combo_string_start")
		call_group("HUD", "combo_hit", 1, "Forehand", [], false, 1.12, 2, "")
		call_group("HUD", "combo_hit", 3, "Passing cut", ["Dash", "Counter"], false, 1.3, 1, "dash", 1.3)
		call_group("HUD", "combo_hit", 5, "Fall reap", ["Jump"], false, 1.5, 2, "")
		call_group("HUD", "milestone", 10, 1)
		call_group("HUD", "combo_hit", 7, "Hamstring", ["Slide"], true, 1.68, 1, "", 1.25)
		call_group("HUD", "combo_score", 1234.0)
	if _f == _shot_at - 1 and OS.get_environment("QA_BURST") != "":
		call_group("HUD", "milestone", 20, 2)       # QA_BURST=1: the milestone burst mid-flight
	if _f == _shot_at - 20 and OS.get_environment("QA_RICHTEXT") != "":
		var layer := CanvasLayer.new()
		layer.layer = 50
		root.add_child(layer)
		var r := RichTextLabel.new()
		r.bbcode_enabled = true
		r.fit_content = true
		r.position = Vector2(20, 120)
		r.size = Vector2(440, 60)
		r.add_theme_font_size_override("normal_font_size", root.get_node("Game").font_px(9))
		r.add_theme_font_size_override("bold_font_size", root.get_node("Game").font_px(9))
		r.text = "normal: Heals 34% max health at once\n[b]bold: Heals 34% max health at once[/b]"
		layer.add_child(r)
	if OS.get_environment("QA_ARCS") != "" and _f > _shot_at - 40 and _f < _shot_at:
		var pl = get_first_node_in_group("Player")
		if pl:
			pl.stamina = 1.4             # part-used stamina and guard, so the crosshair arcs show
			pl.guard = float(root.get_node("Game").stats.guard_max) * 0.6
	if _f == _shot_at - 80 and OS.get_environment("QA_SHIELD") != "":
		var parts := OS.get_environment("QA_SHIELD").split(",")
		for k in mini(parts.size(), 3):
			if parts[k] != "":
				var slot: String = ["face", "rim", "emblem"][k]
				game.equipped[slot] = load("res://scripts/Items/item_db.gd").make_item(slot, parts[k], 1, 1)
		game.recalc()
	if OS.get_environment("QA_BLOCK") != "" and _f > _shot_at - 60 and _f < _shot_at:
		Input.action_press("block")          # raised for a second, so the viewmodel has eased all the way up
	if OS.get_environment("QA_SPELLRING") != "" and _f > _shot_at - 40 and _f < _shot_at:
		var sp = get_first_node_in_group("Player")
		if sp:
			sp.melee._spell_time = sp.melee.SPELL_ARM * 0.7
	if _f == _shot_at:
		var img := root.get_texture().get_image()
		img.save_png(OS.get_environment("QA_OUT") if OS.get_environment("QA_OUT") != "" else "/tmp/shot.png")
		print("saved ", img.get_size())
		quit(0)
	return false
