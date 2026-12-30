extends Area3D
## Treasure chest: walk up and press Interact to open it, then choose ONE thing (Drayton, Dec 21 2026):
## an item, bonus XP, or a healing draught. A floor chest (the vault's too) offers 2 items; the clear chest
## at the mirror 2 / 3 / 4 for bronze / silver / gold, +1 if it is opal. Once open, the choice stays
## up until one is taken. The coins and the loose XP a chest always spilled still spill when you choose.
## The choice itself is ChestScreen (scripts/UI/chest_screen.gd); everything it does is here.

const PART_DROP := preload("res://scenes/pickups/part_drop.tscn")
const SHARD := preload("res://scenes/pickups/shard.tscn")
const COIN := preload("res://scenes/pickups/coin.tscn")
const MODEL_DIR := "res://assets/models/props/"

const FLOOR_ITEMS := 2
const CLEAR_ITEMS := {"gold": 4, "silver": 3, "bronze": 2}
const CLEAR_RARITY := {"gold": 2, "silver": 1, "bronze": 0}       # every item at least this (Rare, Uncommon, Common)
const CLEAR_LUCK := {"gold": 2.0, "silver": 1.0, "bronze": 0.0}
const FLOOR_LUCK := 0.6
const VAULT_LUCK := 1.2
## Bonus XP as a share of the level you're working on, so it stays worth an item all run.
const FLOOR_XP := 0.5
const CLEAR_XP := {"gold": 1.0, "silver": 0.8, "bronze": 0.6}

const OPAL_MIN_RARITY := {"gold": 4, "silver": 3, "bronze": 1}    # legendary, epic, uncommon
const OPAL_NOTE := {"gold": "one is legendary", "silver": "one is epic or better", "bronze": "one is uncommon or better"}
const TIER_COLOR := {"opal": Color(0.62, 0.9, 1.0), "gold": Color(1.0, 0.85, 0.4), "silver": Color(0.82, 0.88, 1.0), "bronze": Color(0.85, 0.58, 0.38)}
const FLOOR_COLOR := Color(1.0, 0.8, 0.45)

## Each model's size over the first ones, which were 1 m wide (Drayton, Dec 22 2026: "let's make them bigger"): the same
## numbers as SCALE in tools/models/chest_rig.py, for the collision, light, name and spill.
const SCALE := {"": 1.25, "bronze": 1.3, "silver": 1.4, "gold": 1.5}
const LID_OPEN := -112.0         # degrees the lid swings back
const LID_TIME := 0.32
const GLOW_REST := 0.5           # light energy, shut
const GLOW_OPEN := 1.8
const GLOW_EMPTY := 0.12         # once you've taken something

## Vault chest (top of the jump puzzle): luckier rolls, loot kept on the platform.
var vault := false
## Full-clear chest at the mirror: "gold" / "silver" / "bronze" by clear time ("" = ordinary).
var tier := ""
## Opal version of the clear chest: the floor was cleared without losing any health to a hit (Game.opal_on).
## Opal gold guarantees a legendary part, opal silver an epic, opal bronze one rarity better
## than bronze (Drayton, Dec 13 2026).
var opal := false
## The last floor's clear chest holds no loot, since the run ends at the mirror beside it: it shows the symbol your
## skill tree path drew (SymbolScreen; Drayton, Dec 22 2026).
var last := false

var options: Array = []          # {"type": "item", "item": ..} | {"type": "xp", "xp": n} | {"type": "draught"}
var lid_up := false              # opened, maybe still undecided
var opened := false              # something was taken: empty now (the maps stop showing it)

var _inside := false
var _lid: Node3D
var _loot: Node3D             # the treasure inside, gone once you take something
var _tw: Tween

@onready var light: OmniLight3D = $OmniLight3D


func _ready() -> void:
	add_to_group("Chest")
	body_entered.connect(_on_body.bind(true))
	body_exited.connect(_on_body.bind(false))
	var k := size()
	light.position *= k
	light.omni_range *= k
	light.light_color = color()
	light.light_energy = GLOW_REST
	_build_model()
	if tier != "":
		var lbl := ReadableLabel.new()   # drawn on the HUD overlay in the UI font
		lbl.text = "%s%s Clear" % ["Opal " if opal else "", tier.capitalize()]
		lbl.color = color()
		lbl.font_size = 10
		lbl.show_within = 12.0
		lbl.position = Vector3.UP * (0.95 * k + 0.25)
		add_child(lbl)
	_face_room.call_deferred()


func size() -> float:
	return SCALE[tier]


## "floor", "bronze", "silver", "gold", "opal_bronze", "opal_silver" or "opal_gold": one model each.
func model_key() -> String:
	return "floor" if tier == "" else ("opal_" if opal else "") + tier


func color() -> Color:
	return FLOOR_COLOR if tier == "" else TIER_COLOR["opal" if opal else tier]


func title() -> String:
	if tier != "":
		return "%s%s chest" % ["Opal " if opal else "", tier if opal else tier.capitalize()]
	return "Vault chest" if vault else "Chest"


## The line beside the title: what this chest gave you beyond the choice.
func note() -> String:
	if not opal:
		return ""
	return "No hits taken: +1 item, %s" % OPAL_NOTE[tier]


func _build_model() -> void:
	var m: Node3D = (load(MODEL_DIR + "chest_%s.glb" % model_key()) as PackedScene).instantiate()
	m.name = "Model"
	add_child(m)
	Outline.apply(m)
	_lid = m.find_child("Lid", true, false)
	_loot = m.find_child("Loot", true, false)
	# solid to you only (the vault grates' layer): enemies, shots and hooks ignore it
	var body := StaticBody3D.new()
	body.collision_layer = 64
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.0, 0.72, 0.66) * size()
	cs.shape = box
	cs.position.y = 0.36 * size()
	body.add_child(cs)
	add_child(body)


## Turn the front to the open floor: a clear chest to you, any other away from the nearest walls.
func _face_room() -> void:
	await get_tree().physics_frame
	if not is_inside_tree():
		return
	if tier != "":
		var p := get_tree().get_first_node_in_group("Player") as Node3D
		if p:
			var to := p.global_position - global_position
			if Vector2(to.x, to.z).length() > 0.3:
				rotation.y = atan2(to.x, to.z)
			return
	var space := get_world_3d().direct_space_state
	var from := global_position + Vector3.UP * 0.5
	var open := Vector3.ZERO
	for k in 8:
		var dir := Vector3.BACK.rotated(Vector3.UP, TAU * k / 8.0)
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + dir * 6.0, 1))
		open += dir * (6.0 if hit.is_empty() else from.distance_to(hit.position))
	if open.length() > 0.5:
		rotation.y = snappedf(atan2(open.x, open.z), PI / 4.0)
	else:
		rotation.y = randi() % 4 * PI / 2.0


# ---------------- opening ----------------

func _on_body(body: Node3D, inside: bool) -> void:
	if not (body is Player):
		return
	_inside = inside
	_prompt()


func _prompt() -> void:
	var text := "" if opened or not _inside else "%s  %s" % [Game.key_name("interact"), "Choose" if lid_up else "Open"]
	get_tree().call_group("HUD", "set_prompt", text)


func _process(_delta: float) -> void:
	if _inside and not opened and Game.interacted():
		get_tree().call_group("HUD", "show_symbol" if last else "show_chest", self)


## The lid swings up and what's inside is settled (the first time only).
func open_lid() -> void:
	if lid_up:
		return
	lid_up = true
	if last:
		opened = true                                          # nothing to choose
		_loot.visible = false
		_prompt()
	else:
		roll_options()
	if tier != "":
		get_tree().call_group("Dungeon", "on_clear_chest_opened")
	if vault:
		get_tree().call_group("Dungeon", "on_vault_opened")    # more time on the clear chest
	Sfx.play_at(("chest_clear_" + tier) if tier != "" else ("chest_open_vault" if vault else "chest_open"), global_position)
	if tier == "":
		Sfx.stinger("vault" if vault else "chest")
	_tw = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)      # (the choice pauses the game)
	_tw.tween_property(_lid, "rotation_degrees:x", LID_OPEN, LID_TIME).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tw.parallel().tween_property(light, "light_energy", GLOW_OPEN, LID_TIME)


# ---------------- what's inside ----------------

func roll_options() -> void:
	options.clear()
	var f := Game.floor_num
	var n: int = FLOOR_ITEMS if tier == "" else int(CLEAR_ITEMS[tier]) + (1 if opal else 0)
	if tier != "" and not Game.tree_rules:
		n = maxi(n, 3)
	n += 1 if Game.perk("treasure_map") else 0
	n = maxi(n - (1 if Game.curse("greedy") else 0), 1)
	var luck: float = (VAULT_LUCK if vault else FLOOR_LUCK) if tier == "" else float(CLEAR_LUCK[tier]) + (1.0 if opal else 0.0)
	var items: Array = []
	var kinds := {}
	ItemDB.PartFX.offered.clear()
	for i in n:
		var item: Dictionary
		var find: Dictionary = Game.take_find(luck) if tier == "" and (i > 0 or Game.boots_given) and not Game.sandbox else {}
		if not find.is_empty() and ItemDB.PartFX.offered.has(ItemDB.PartFX.key(find)):
			find = {}                                # (already in this chest)
		# the first chest of every run guarantees boots (movement abilities live on them)
		if not find.is_empty():
			item = find                              # bought at the opal pool since the last run
		elif i == 0 and tier == "" and not Game.boots_given and not Game.sandbox:
			Game.boots_given = true
			item = ItemDB.roll_part(f, luck, "boots")
		else:
			# different kinds side by side, so it's a real choice (a kind says nothing about rarity,
			# so rolling again for one leaves the odds alone)
			for k in 12:
				item = ItemDB.roll_part(f, luck)
				if not kinds.has(item.kind):
					break
		kinds[item.kind] = true
		if tier != "":
			var need: int = OPAL_MIN_RARITY[tier] if opal and i == 0 else CLEAR_RARITY[tier]
			# a promised legendary goes to a part that has a legendary property (Drayton): reroll the
			# part until one does, preferring a kind not already offered
			if not Game.tree_rules:
				if int(item.rarity) < need:
					item = ItemDB.PartFX.pick([item.kind], need, f, need)
				if int(item.rarity) < need:                  # (none that good of its kind)
					item = ItemDB.PartFX.pick(ItemDB.drop_kinds().keys(), need, f, need)
			elif need >= 4 and ItemDB.props_for(item).is_empty():
				for k in 40:
					var alt: Dictionary = ItemDB.roll_part(f, luck)
					if not ItemDB.props_for(alt).is_empty() and (k >= 20 or not kinds.has(alt.kind)):
						item = alt
						break
				kinds[item.kind] = true
			if int(item.rarity) < need and Game.tree_rules:
				item = ItemDB.make_item(item.kind, item.type, need, f)
		items.append(item)
		ItemDB.PartFX.offered[ItemDB.PartFX.key(item)] = true
	ItemDB.PartFX.offered.clear()
	items.sort_custom(func(a, b): return int(a.rarity) > int(b.rarity))
	for it in items:
		options.append({"type": "item", "item": it})
	if not Game.tree_rules:
		options.append({"type": "draught"})
		return
	var share: float = FLOOR_XP if tier == "" else float(CLEAR_XP[tier])
	var need_xp := Game.xp_need(Game.level + Game.pending_levels())
	options.append({"type": "xp", "xp": int(snappedf(need_xp * share, 5.0))})
	options.append({"type": "draught"})


## "dose" (one more in the flask), "drink" (the flask is full: drunk on the spot) or "" (no use for it now).
static func draught_use() -> String:
	if Game.potions < Game.max_potions():
		return "dose"
	var p := (Engine.get_main_loop() as SceneTree).get_first_node_in_group("Player")
	if p and p.health_component.health < p.health_component.MaxHealth:
		return "drink"
	return ""


## Take option `i`; the rest are gone. `equip`: wear the item now. What it replaces goes to the bag, and
## anything the bag has no room for lies on the floor in front of the chest.
func take(i: int, equip: bool = false) -> void:
	if opened or i < 0 or i >= options.size():
		return
	var o: Dictionary = options[i]
	if o.type == "draught" and draught_use() == "":
		return
	opened = true
	Game.tally("chests")
	var col := color()
	match o.type:
		"item":
			col = ItemDB.rarity_color(o.item)
			var left = o.item
			if equip:
				left = Game.equip_item(o.item)
			elif Game.add_to_bag(o.item):
				left = null
			if left != null:
				_drop_part(left)
			Sfx.play("part")
			get_tree().call_group("HUD", "show_pickup", ("Equipped " if equip else "+ ") + ItemDB.item_name(o.item), col)
		"xp":
			Game.add_xp(o.xp)
			Sfx.play("shard")
			get_tree().call_group("HUD", "show_pickup", "+%d XP" % o.xp, Color(0.55, 0.85, 1.0))
		"draught":
			if draught_use() == "dose":
				Game.add_potion()
				Sfx.play("potion_refill")
				get_tree().call_group("HUD", "show_pickup", "+ Healing dose", Color(1.0, 0.5, 0.5))
			else:
				get_tree().call_group("Player", "drink_draught")
	_spill(col)
	_prompt()
	get_tree().call_group("Dungeon", "on_chest_taken", self)      # (an ambush, from some: RoomSurprise)


## Coins and loose XP, as every chest has always spilled, and the light goes out.
func _spill(col: Color) -> void:
	var f := Game.floor_num
	var xp := randi_range(3, 6)
	var coins := randi_range(4, 8) + f / 2
	if tier != "":
		xp = {"gold": 10 + 3 * f, "silver": 5 + 2 * f, "bronze": 2 + f}[tier]
		coins = {"gold": 12 + 3 * f, "silver": 7 + 2 * f, "bronze": 4 + f}[tier]
	if not Game.tree_rules:
		coins += xp / 3
		xp = 0
	for k in xp + coins:
		var s: Node3D = (SHARD if k < xp else COIN).instantiate()
		get_parent().add_child(s)
		s.global_position = global_position + Vector3.UP * 0.6 * size()
	FX.burst(get_parent(), global_position + Vector3.UP * 0.6 * size(), col, 24, 4.0)
	if _tw:
		_tw.kill()
	_lid.rotation_degrees.x = LID_OPEN
	_loot.visible = false
	_tw = create_tween()
	_tw.tween_property(light, "light_energy", GLOW_EMPTY, 1.0)


func _drop_part(item: Dictionary) -> void:
	var d = PART_DROP.instantiate()
	d.item = item
	get_parent().add_child(d)
	d.global_position = global_position + global_transform.basis.z * (0.85 if vault else 1.2 * size())
