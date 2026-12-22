extends EnemyKite
class_name BossHover
## A flying boss between its attacks: hovers at its distance like any EnemyKite, and waits while you are
## out of its pit.


func process(delta: float):
	if enemy.boss and enemy.player_alive() and absf(enemy.height_gap()) > EnemyWander.BOSS_WAKE_GAP + 1.0:
		_dir = Vector3.ZERO                       # you've climbed out of its pit: it waits below
		return
	super(delta)
