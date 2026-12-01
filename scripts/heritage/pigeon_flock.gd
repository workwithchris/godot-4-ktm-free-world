class_name PigeonFlock
extends MultiMeshInstance3D
## Interactive Durbar Square pigeon flock: pecks gently on the stone paving
## and flutters up & outward whenever the player or car approaches.

var _home: PackedVector3Array = PackedVector3Array()
var _pos: PackedVector3Array = PackedVector3Array()
var _vel: PackedVector3Array = PackedVector3Array()
var _yaw: PackedFloat32Array = PackedFloat32Array()
var _phase: PackedFloat32Array = PackedFloat32Array()
var _tracked: Node3D

func setup(count: int, mat: Material, height_fn: Callable, custom_mesh: Mesh = null, spots: Array = []) -> void:
	name = "SquarePigeons"
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	if custom_mesh != null:
		mm.mesh = custom_mesh
	else:
		var bm := BoxMesh.new()
		bm.size = Vector3(0.18, 0.16, 0.28)
		bm.material = mat
		mm.mesh = bm
	mm.instance_count = count
	multimesh = mm

	var rng := RandomNumberGenerator.new()
	rng.seed = 27704
	_home.resize(count)
	_pos.resize(count)
	_vel.resize(count)
	_yaw.resize(count)
	_phase.resize(count)

	for i in range(count):
		var px: float
		var pz: float
		if not spots.is_empty():
			var c: Vector2 = spots[i % spots.size()]
			px = c.x + rng.randf_range(-2.0, 2.0)
			pz = c.y + rng.randf_range(-2.0, 2.0)
		else:
			px = rng.randf_range(-955.0, -865.0)
			pz = rng.randf_range(585.0, 665.0)
		var py: float = float(height_fn.call(px, pz)) + 0.16
		var p := Vector3(px, py, pz)
		_home[i] = p
		_pos[i] = p
		_vel[i] = Vector3.ZERO
		_yaw[i] = rng.randf() * TAU
		_phase[i] = rng.randf() * TAU
		var g := rng.randf_range(0.38, 0.72)
		mm.set_instance_color(i, Color(g, g, g + 0.04))
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, _yaw[i]), p))

func set_tracked(node: Node3D) -> void:
	_tracked = node

func _process(delta: float) -> void:
	if multimesh == null:
		return
	var tp := _tracked.global_position if _tracked else Vector3(1e9, 0.0, 1e9)
	# Skip animation if far from Durbar Square to save CPU.
	if tp.distance_squared_to(Vector3(-910.0, tp.y, 625.0)) > 120.0 * 120.0:
		return

	var count := multimesh.instance_count
	for i in range(count):
		var p := _pos[i]
		var h := _home[i]
		var v := _vel[i]
		var away := p - tp
		away.y = 0.0
		var d2 := away.length_squared()
		if d2 < 42.0 and d2 > 0.001:
			# Scatter upward and outward when approached.
			var push := away.normalized() * 6.5 + Vector3(0.0, 4.2, 0.0)
			v = v.lerp(push, clampf(delta * 5.0, 0.0, 1.0))
			_yaw[i] = atan2(push.x, push.z)
		else:
			# Glide gently back to roost spot.
			var to_home := h - p
			if to_home.length_squared() > 0.04:
				v = v.lerp(to_home.normalized() * minf(to_home.length() * 1.4, 5.0), clampf(delta * 2.2, 0.0, 1.0))
			else:
				v = v.lerp(Vector3.ZERO, clampf(delta * 6.0, 0.0, 1.0))

		p += v * delta
		if p.y < h.y:
			p.y = h.y
			v.y = 0.0
		_pos[i] = p
		_vel[i] = v
		_phase[i] += delta * (14.0 if p.y > h.y + 0.25 else 4.0)
		var peck := sin(_phase[i]) * (0.28 if p.y <= h.y + 0.05 else 0.1)
		var basis := Basis(Vector3.UP, _yaw[i]) * Basis(Vector3.RIGHT, peck)
		multimesh.set_instance_transform(i, Transform3D(basis, p))
