extends EnemyKite
class_name BossHover
## A flying boss between its attacks: hovers at its distance like any EnemyKite, and waits while you are
## out of its pit.


func process(delta: float):
	if enemy.boss and enemy.player_alive() and enemy.out_of_pit():
		_dir = Vector3.ZERO                       # you've climbed out of its pit: it waits below
		return
	super(delta)
