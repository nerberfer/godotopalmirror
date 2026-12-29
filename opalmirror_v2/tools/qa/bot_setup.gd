extends RefCounted
## Shared by the boss bots (burrower, toad, hydra), to size boss health against the combo rules.
## BOT_GEAR=guardian|grappler|arcanist: an average run's gear, levels and skills, and the boss as strong as on its floor.
## BOT_SLOP=0.15: this share of its clicks comes too late (a person's do).
## BOT_RULES=before: the combo rules before the timer (Game.combo_timer).  BOT_COMBO=20: arrives with that combo going.


static func begin(game, boss: String, roll: int) -> bool:
	if OS.get_environment("BOT_RULES") == "before":
		game.combo_timer = false
	if OS.get_environment("BOT_GEAR") == "":
		return false
	game.player_class = OS.get_environment("BOT_GEAR")
	game.fight_boss(boss, roll)
	seed(roll)
	return true


static func arrive(p) -> void:
	var n := int(OS.get_environment("BOT_COMBO"))
	if n <= 0:
		return
	var m = p.melee
	m._take_up({"combo": n, "streak": n, "_quality": n * 0.5, "string_damage": 0.0, "_milestones": n / 5, "_finishers": 0, "_string_serial": 1,
			"_string_hits": n, "_tick_n": 0, "_tick_streak": 0, "_tick_serial": 0, "flawless_count": 0, "skills": p.skill_fx.keep()})


## When it clicks, s to the cue (below 0: after it).
static func late() -> float:
	var slop := OS.get_environment("BOT_SLOP")
	return -0.4 if slop != "" and randf() < float(slop) else -0.03
