class_name MathUtils
## Shared spatial helpers.

## Smoothly rotates `node` to face `dir` nose-first (-Z) on the horizontal plane.
static func face_dir(node: Node3D, dir: Vector3, turn_speed: float, delta: float) -> void:
	if dir.length_squared() < 0.0001:
		return
	var z_axis := -dir.normalized()
	var x_axis := Vector3.UP.cross(z_axis).normalized()
	var target_basis := Basis(x_axis, Vector3.UP, z_axis)
	var cur := node.global_transform.basis.orthonormalized()
	var q := cur.get_rotation_quaternion().slerp(target_basis.get_rotation_quaternion(), clampf(turn_speed * delta, 0.0, 1.0))
	node.global_transform.basis = Basis(q).scaled(node.global_transform.basis.get_scale())
