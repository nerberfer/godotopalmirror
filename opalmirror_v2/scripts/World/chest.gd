extends Area3D
## Treasure chest: walk up to it to pop it open. Spills weapon parts and shards.

const PART_DROP := preload("res://scenes/pickups/part_drop.tscn")
const SHARD := preload("res://scenes/pickups/shard.tscn")
const COIN := preload("res://scenes/pickups/coin.tscn")

@export var parts: int = 2
@export var luck: float = 0.8
## Vault chest (top of the jump puzzle): an extra part, luckier rolls, loot kept on the platform.
var vault := false
## Full-clear chest at the mirror: "gold" / "silver" / "bronze" by clear time ("" = ordinary).
var tier := ""
## Opal version of the clear chest: the floor was cleared without losing any health (Game.opal_on).
## Opal gold guarantees a legendary part, opal silver an epic, opal bronze one rarity better
## than bronze (Drayton, Dec 13 2026).
var opal := false
const OPAL_REFORGE := {"gold": 3, "silver": 2, "bronze": 1}       # reforge charges from an opal chest
const OPAL_MIN_RARITY := {"gold": 4, "silver": 3, "bronze": 1}    # legendary, epic, uncommon
const OPAL_NOTE := {"gold": "A legendary part", "silver": "An epic part", "bronze": "An uncommon or better part"}
const TIER_COLOR := {"opal": Color(0.62, 0.9, 1.0), "gold": Color(1.0, 0.85, 0.4), "silver": Color(0.82, 0.88, 1.0), "bronze": Color(0.85, 0.58, 0.38)}

var opened := false

@onready var sprite: BillboardSprite = $Sprite
@onready var light: OmniLight3D = $OmniLight3D

func _ready() -> void:
	add_to_group("Chest")
	body_entered.connect(_on_body_entered)
	if tier != "":
		var col: Color = TIER_COLOR["opal" if opal else tier]
		sprite.modulate = col
		light.light_color = col
		var lbl := ReadableLabel.new()   # drawn on the HUD overlay in the UI font
		lbl.text = "%s%s Clear" % ["Opal " if opal else "", tier.capitalize()]
		lbl.color = col
		lbl.font_size = 10
		lbl.show_within = 12.0
		lbl.position = Vector3.UP * 1.4
		add_child(lbl)

func _on_body_entered(body: Node3D) -> void:
	if opened or not (body is Player):
		return
	opened = true
	if vault:
		get_tree().call_group("Dungeon", "on_vault_opened")    # more time on the clear chest
	sprite.frame = 1
	light.light_energy = 2.0
	var tw := create_tween()
	tw.tween_property(light, "light_energy", 0.5, 1.0)
	FX.burst(get_parent(), global_position + Vector3.UP * 0.6, Color(1.0, 0.85, 0.4), 24, 4.0)
	var away := (body.global_position - global_position)
	away.y = 0.0
	away = away.normalized()
	if tier != "":
		Sfx.play_at("chest_clear_" + tier, global_position)
		_open_clear_chest(away)
		return
	Sfx.play_at("chest_open_vault" if vault else "chest_open", global_position)
	Sfx.stinger("vault" if vault else "chest")
	for i in parts:
		var d = PART_DROP.instantiate()
		# the first chest of every run guarantees boots (movement abilities live on them)
		if not Game.boots_given and not Game.sandbox:
			Game.boots_given = true
			d.item = ItemDB.roll_part(Game.floor_num, 1.2 if vault else 0.6, "boots")
		else:
			d.item = ItemDB.roll_part(Game.floor_num, 1.2 if vault else 0.6)
		get_parent().add_child(d)
		var spread := 0.55 if vault else 1.1
		var side := away.cross(Vector3.UP) * (float(i) - (parts - 1) * 0.5) * spread
		d.global_position = global_position + away * (0.55 if vault else 1.2) + side
	for i in randi_range(3, 6):
		var s = SHARD.instantiate()
		get_parent().add_child(s)
		s.global_position = global_position + Vector3.UP * 0.6
	for i in randi_range(4, 8) + Game.floor_num / 2:
		var cn = COIN.instantiate()
		get_parent().add_child(cn)
		cn.global_position = global_position + Vector3.UP * 0.6
	get_tree().call_group("HUD", "show_pickup", "Chest opened!", Color(1.0, 0.85, 0.4))


## Full-clear reward. Gold: two parts (Rare or better), lots of XP and coins. Silver: one
## part (Uncommon or better), some of each. Bronze: coins and a little XP.
func _open_clear_chest(away: Vector3) -> void:
	var f := Game.floor_num
	var n_parts := {"gold": 2, "silver": 1, "bronze": 0}[tier] as int
	var min_rarity := {"gold": 2, "silver": 1, "bronze": 0}[tier] as int
	var luck := {"gold": 2.0, "silver": 1.0, "bronze": 0.0}[tier] as float
	if opal:                                         # no health lost this floor
		n_parts = maxi(n_parts, 1)
		luck += 1.0
		get_tree().call_group("HUD", "show_unlock", "Untouched\n%s" % OPAL_NOTE[tier])
		# reforge charges let players steer toward a synergy (Drayton, Dec 14 2026): one rerolls an
		# item's affixes and, on a legendary, its property
		var rf: int = OPAL_REFORGE[tier]
		Game.reforge_charges += rf
		get_tree().call_group("HUD", "show_pickup", "+%d reforge charge%s" % [rf, "" if rf == 1 else "s"], Color(0.6, 0.95, 0.95))
	for i in n_parts:
		var item := ItemDB.roll_part(f, luck)
		var need: int = OPAL_MIN_RARITY[tier] if opal and i == 0 else min_rarity   # one guaranteed part
		if int(item.rarity) < need:
			item = ItemDB.make_item(item.kind, item.type, need, f)
		var d = PART_DROP.instantiate()
		d.item = item
		get_parent().add_child(d)
		var side := away.cross(Vector3.UP) * (float(i) - (n_parts - 1) * 0.5) * 1.1
		d.global_position = global_position + away * 1.2 + side
	var xp := {"gold": 10 + 3 * f, "silver": 5 + 2 * f, "bronze": 2 + f}[tier] as int
	var coins := {"gold": 12 + 3 * f, "silver": 7 + 2 * f, "bronze": 4 + f}[tier] as int
	for i in xp:
		var s = SHARD.instantiate()
		get_parent().add_child(s)
		s.global_position = global_position + Vector3.UP * 0.6
	for i in coins:
		var cn = COIN.instantiate()
		get_parent().add_child(cn)
		cn.global_position = global_position + Vector3.UP * 0.6
	get_tree().call_group("HUD", "show_pickup", "%s%s clear chest!" % ["Opal " if opal else "", tier.capitalize()], TIER_COLOR["opal" if opal else tier])
