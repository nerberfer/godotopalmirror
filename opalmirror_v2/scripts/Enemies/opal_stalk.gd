class_name OpalStalk
extends EnemyChase
## The Opalbuster boss walking after you: his own walls aren't in the navmesh, so he goes round them.

const LOOK := 2.4

func physics_process(delta: float):
	super.physics_process(delta)
	if enemy._move_speed <= 0.0:
		return
	var from := enemy.global_position + Vector3.UP
	var q := PhysicsRayQueryParameters3D.create(from, from + enemy._move_dir * LOOK, 1)
	var hit := enemy.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty() or not (hit.collider is CrystalWall):
		return
	var w := hit.collider as CrystalWall
	var side := signf(w.flat_local(enemy.global_position + enemy._move_dir * LOOK).x)
	var end := w.global_position + w.global_basis.x * (side if side != 0.0 else 1.0) * (CrystalWall.WIDTH * 0.5 + enemy.body_radius + 0.7)
	end += w.normal() * signf(w.flat_local(enemy.global_position).y) * (enemy.body_radius + 0.5)
	var to := end - enemy.global_position
	to.y = 0.0
	if to.length() > 0.3:
		enemy._move_dir = to.normalized()
	else:
		enemy._move_dir = w.global_basis.x * side
