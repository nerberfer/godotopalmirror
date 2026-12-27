extends Control
class_name FloorBar
## The top of the screen: enemies left before the mirror appears, the floor, and the clear time, over a line that is
## the time to beat: gold up to par, silver to SILVER x par, bronze after. The gem on it is now, in opal
## while the opal chest is still on (no health lost), else in the colour of the chest you're on track for.
## No box and no chest name (Drayton, Dec 23 2026, picked the gold HUD from mockups). See hud_art.gd.

const Art := preload("res://scripts/UI/hud_art.gd")
const GAP := 14.0
const BASE := 13.5        # the text's baseline
const TRACK_Y := 19.0
const TRACK_W := 120.0
const TRACK_SPAN := 2.0  # the track shows 0 .. 2x par

var floor_text := "Floor 1"
var left := 0              # enemies still alive: the mirror appears when none are left
var cleared := false       # the floor is cleared
var awake := false         # ... and its chest opened, so the mirror is awake
var pit := ""              # a boss floor's pit: "sealed" (left counts the enemies outside it), "open", "shut" (the boss fight), or ""
var sandbox := false
var hub := false           # between runs: nothing but the movement course's clock while you run it
var course := -1.0         # ... its seconds, and the best so far (0: none)
var course_best := 0.0
var island := false        # beyond the last mirror: only the boss, no clock
var t := 0.0
var par := 0.0
var silver := 1.5
var tier := ""             # set once cleared: the time is final
var stopped := false       # a boss floor's clock has stopped: only the boss is left
var bonus := 0.0           # seconds added to both deadlines (the vault)
var _flash_until := 0      # msec: show "+0:30" until then
var _title: Label


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func _ready() -> void:
	_title = Art.heading(Game.FONT_HEAD)
	add_child(_title)
	var par_node := get_parent() as Control
	if par_node:
		par_node.resized.connect(refresh)     # stay centred when the window changes


static func clock_text(s: float) -> String:
	return "%d:%02d" % [int(s) / 60, int(s) % 60]


## The tier this time earns (or the final one once cleared).
func current_tier() -> String:
	if tier != "":
		return tier
	if t <= gold_deadline():
		return "gold"
	return "silver" if t <= silver_deadline() else "bronze"


func gold_deadline() -> float:
	return par + bonus

func silver_deadline() -> float:
	return par * silver + bonus

## The vault's bonus: show "+0:30" beside the goal for a moment.
func flash_bonus(secs: float) -> void:
	bonus = secs
	_flash_until = Time.get_ticks_msec() + 2500
	refresh()


## [left text, title, right text, right colour]
func _texts() -> Array:
	if hub:
		if course < 0.0:
			return ["", "", "", Art.C_TEXT]
		return ["Best %s" % Hub.clock(course_best) if course_best > 0.0 else "", Hub.clock(course), "", Art.C_TEXT]
	if not Game.practice.is_empty():
		return ["", "Practice", "", Art.C_DIM]
	if sandbox:
		return ["F1 test menu", "Sandbox", "Tab inventory", Art.C_DIM]
	var goal := "%d left" % left
	if cleared or tier != "":
		goal = "Mirror awake" if awake else "Open the chest"
	elif island or pit in ["open", "shut"]:
		goal = "Boss left"
	if island:
		return [goal, "Beyond the Mirror", "", Art.C_TEXT]
	var time := clock_text(t)
	if tier != "":
		time += "  " + tier.capitalize()
	elif Time.get_ticks_msec() < _flash_until:
		time += "  +" + clock_text(bonus)
	return [goal, floor_text, time, _now_color()]


## The chest this floor is on track for: opal while no health is lost, then by the time.
func _now_color() -> Color:
	return Art.TIER["opal" if tier == "" and Game.opal_on() else current_tier()]


func refresh() -> void:
	var s := _texts()
	var fs := Game.FONT_BODY
	var half := Art.width(s[1], Game.FONT_HEAD) * 0.5 + GAP + maxf(Art.width(s[0], fs), Art.width(s[2], fs))
	var want := Vector2(ceilf(maxf(half, TRACK_W * 0.5)) * 2.0, TRACK_Y + 3.0)
	custom_minimum_size = want
	size = want
	position = Vector2(floorf((get_parent_area_size().x - want.x) * 0.5), 0)
	queue_redraw()


func _draw() -> void:
	var s := _texts()
	if hub and course < 0.0 or Game.practice.get("challenge", "") != "":      # (the mission's panel says it)
		Art.set_heading(_title, "", 0.0, BASE, 0.5)
		return
	var mid := size.x * 0.5
	Art.shade(self, Rect2(-20, 0, mid + 20, 32), 0.0, 0.6, true)
	Art.shade(self, Rect2(mid, 0, mid + 20, 32), 0.6, 0.0, true)
	Art.set_heading(_title, s[1], mid, BASE + 0.5, 0.5)
	var side := Art.width(s[1], Game.FONT_HEAD) * 0.5 + GAP
	Art.text(self, s[0], mid - side, BASE, Game.FONT_BODY, Art.C_TEXT, 1.0)
	Art.text(self, s[2], mid + side, BASE, Game.FONT_BODY, s[3])
	if sandbox or island or hub:
		return
	var span := maxf(par * TRACK_SPAN + bonus, 0.1)
	var x := mid - TRACK_W * 0.5
	var gold := TRACK_W * minf(gold_deadline() / span, 1.0)
	var silv := TRACK_W * minf(silver_deadline() / span, 1.0)
	draw_rect(Rect2(x - 0.5, TRACK_Y - 0.5, TRACK_W + 1.0, 2.5), Color(0.04, 0.02, 0.03, 0.85))
	draw_rect(Rect2(x, TRACK_Y, gold - 0.5, 1.5), Art.TIER.gold.darkened(0.6))
	draw_rect(Rect2(x + gold, TRACK_Y, silv - gold - 0.5, 1.5), Art.TIER.silver.darkened(0.6))
	draw_rect(Rect2(x + silv, TRACK_Y, TRACK_W - silv, 1.5), Art.TIER.bronze.darkened(0.6))
	var now := TRACK_W * clampf(t / span, 0.0, 1.0)
	draw_rect(Rect2(x, TRACK_Y, now, 1.5), Art.TIER[current_tier()])
	Art.gem(self, Vector2(x + now, TRACK_Y + 0.75), 5, _now_color())
