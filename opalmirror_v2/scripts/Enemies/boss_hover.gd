extends EnemyKite
class_name BossHover
## A flying boss between its attacks: hovers at its distance like any EnemyKite, shows the boss bar (HUD.show_boss, as
## EnemyChase does for one that walks), and waits while you are out of its pit.


func enter():
	super()
	if enemy.boss:
		enemy.get_tree().call_group("HUD", "show_boss", enemy)


func process(delta: float):
	if enemy.boss and enemy.player_alive() and absf(enemy.height_gap()) > EnemyWander.BOSS_WAKE_GAP + 1.0:
		_dir = Vector3.ZERO                       # you've climbed out of its pit: it waits below
		return
	super(delta)
