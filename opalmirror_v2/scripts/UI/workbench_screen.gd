extends "res://scripts/UI/shop_screen.gd"
## The workbench (Drayton, Dec 23 2026): move a status from an old item to a better one of its kind. Pick the old item, the
## status if it has more than one, the better item, and the bonus the status takes the place of; then look at the finished
## item and make it or go back. Nothing changes before that last press. Gems hand on their type and skip the bonus.
## Same look and rows as the merchant's screen, which it extends. No class_name on purpose: the HUD preloads it.

signal made(old: Dictionary, item: Dictionary)

const HOW := "Moves a status from one item to a stronger one of the same kind.\n\nThe old item is used up. Its status takes the place of a bonus you choose, as strong as the better item can hold it. A gem hands on its type.\n\nThis bench works once."

var _trail: Array[String] = []        # the steps behind you


func _init() -> void:
	heading = "Workbench"


func open(_none: Array = []) -> void:
	super([])
	_coins.get_parent().get_child(_coins.get_index() - 1).visible = false       # (it's free: no purse)
	_coins.visible = false
	_trail.clear()
	step = "old"
	_say(_ask())
	_fill()
	_pick(0 if not rows.is_empty() else -1)
	if rows.is_empty():
		ScrollText.set_text(info, HOW)
	else:
		Game.pad.select_control.call_deferred(rows[0].button)


func _way_out() -> String:
	return "Leave" if _trail.is_empty() else "Back"


func _ask() -> String:
	match step:
		"old": return "Take a status from which item? It is used up." if not _olds().is_empty() else "You need an item with a status, and a stronger one of the same kind."
		"move": return "Move which status?"
		"new": return "Put it on which item?"
		"line": return "Replace which bonus?"
		"make": return "Uses up your %s." % ItemDB.item_name(_deal.old)
	return ""


## [slot, item] for all that has a status another of your items could take.
func _olds() -> Array:
	return Game.owned().filter(func(e): return ItemDB.transfer_moves(e[1]).any(func(m): return not _news(e[1], m).is_empty()))


func _news(old: Dictionary, move: int) -> Array:
	return Game.owned().filter(func(e): return not ItemDB.transfer_lines(old, move, e[1]).is_empty())


func _on(to: String, more: Dictionary) -> void:
	_trail.append(step)
	_go(to, more)


func _old(it: Dictionary) -> void:
	var moves := ItemDB.transfer_moves(it).filter(func(m): return not _news(it, m).is_empty())
	if moves.size() == 1:
		_on("new", {"old": it, "move": moves[0]})
	else:
		_on("move", {"old": it, "moves": moves})


func _new(it: Dictionary) -> void:
	if _deal.move == ItemDB.GEM_LINE:
		_on("make", {"new": it, "line": ItemDB.GEM_LINE})
	else:
		_on("line", {"new": it})


## The better item with the status in place of `line`.
func _finished(line: int) -> Dictionary:
	var it: Dictionary = _deal.new.duplicate(true)
	ItemDB.transfer_apply(_deal.old, _deal.move, it, line)
	return it


func _list() -> void:
	match step:
		"old":
			for e in _olds():
				_item(e, _old.bind(e[1]))
		"move":
			for m in _deal.moves:
				var a: Dictionary = _deal.old.affixes[m]
				_choice(ItemDB.reforge_text(a), ItemDB.reforge_color(a), _deal.old, "", 32.0, _on.bind("new", {"move": m}))
		"new":
			for e in _news(_deal.old, _deal.move):
				_item(e, _new.bind(e[1]))
		"line":
			for l in ItemDB.transfer_lines(_deal.old, _deal.move, _deal.new):
				var a: Dictionary = _deal.new.affixes[l]
				_choice(ItemDB.reforge_text(a), ItemDB.reforge_color(a), _finished(l), "", 32.0, _on.bind("make", {"line": l}))
		"make":
			var it := _finished(_deal.line)
			_choice("Make the " + ItemDB.item_name(it), ItemDB.rarity_color(it), it, "", 32.0, _make)


func _item(e: Array, press: Callable) -> void:
	_choice(ItemDB.item_name(e[1]), ItemDB.rarity_color(e[1]), e[1], ItemDB.SLOT_LABELS[e[0]] if e[0] != "" else "bag", 16.0, press)


func _make() -> void:
	var old: Dictionary = _deal.old
	Game.transfer(old, _deal.move, _deal.new, _deal.line)
	made.emit(old, _deal.new)
	left.emit()


func back() -> void:
	if _trail.is_empty():
		left.emit()
	else:
		_go(_trail.pop_back())
