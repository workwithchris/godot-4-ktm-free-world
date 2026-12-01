extends CharacterBody3D
## Kathmandu ambient traffic fleet: sculpted motorbikes with helmeted riders,
## green-white Safa Tempo 3-wheelers, white-and-black Kathmandu taxis with glowing
## roof signs, teal/blue microbuses with roof racks, and compact hatchbacks.

const PALETTE := [
	Color(0.74, 0.26, 0.21),
	Color(0.84, 0.84, 0.82),
	Color(0.18, 0.20, 0.23),
	Color(0.16, 0.34, 0.62),
	Color(0.34, 0.35, 0.38),
	Color(0.24, 0.48, 0.42),
]

@export var path: PackedVector3Array = PackedVector3Array()
@export var speed := 6.0
@export var turn_speed := 4.0

var _idx := 1
var _dir := 1
var _visual: Node3D
var _shared_glass_mat: StandardMaterial3D
var _shared_tyre_mat: StandardMaterial3D
var _shared_rim_mat: StandardMaterial3D
var _shared_headlight_mat: StandardMaterial3D
var _shared_taillight_mat: StandardMaterial3D

func _ready() -> void:
	add_to_group("traffic")
	_hide_placeholders()
	_init_shared_mats()
	_visual = Node3D.new()
	_visual.name = "Visual"
	add_child(_visual)

	var roll := randf()
	if roll < 0.38:
		_build_motorbike()
		speed *= 1.18
	elif roll < 0.56:
		_build_safa_tempo()
		speed *= 0.82
	elif roll < 0.74:
		_build_taxi()
	elif roll < 0.88:
		_build_microbus()
		speed *= 0.92
	else:
		_build_hatchback()

	if path.size() >= 2:
		global_position = path[0]
		MathUtils.face_dir(self, path[1] - path[0], 1.0, 1.0)

func _hide_placeholders() -> void:
	for n_name in ["Body", "Cabin", "WheelFL", "WheelFR", "WheelBL", "WheelBR"]:
		var node := get_node_or_null(n_name)
		if node is Node3D:
			(node as Node3D).visible = false

func _set_collider_size(sz: Vector3) -> void:
	var cs := get_node_or_null("CollisionShape3D") as CollisionShape3D
	if cs == null:
		return
	var bs := BoxShape3D.new()
	bs.size = sz
	cs.shape = bs
	cs.position = Vector3(0.0, 0.05, 0.0)

func _init_shared_mats() -> void:
	_shared_glass_mat = StandardMaterial3D.new()
	_shared_glass_mat.albedo_color = Color(0.08, 0.12, 0.16)
	_shared_glass_mat.metallic = 0.85
	_shared_glass_mat.roughness = 0.08

	_shared_tyre_mat = StandardMaterial3D.new()
	_shared_tyre_mat.albedo_color = Color(0.08, 0.08, 0.09)
	_shared_tyre_mat.roughness = 0.90

	_shared_rim_mat = StandardMaterial3D.new()
	_shared_rim_mat.albedo_color = Color(0.72, 0.74, 0.78)
	_shared_rim_mat.metallic = 0.75
	_shared_rim_mat.roughness = 0.25

	_shared_headlight_mat = StandardMaterial3D.new()
	_shared_headlight_mat.albedo_color = Color(1.0, 0.96, 0.84)
	_shared_headlight_mat.emission_enabled = true
	_shared_headlight_mat.emission = Color(1.0, 0.94, 0.78)
	_shared_headlight_mat.emission_energy_multiplier = 1.4

	_shared_taillight_mat = StandardMaterial3D.new()
	_shared_taillight_mat.albedo_color = Color(0.78, 0.10, 0.10)
	_shared_taillight_mat.emission_enabled = true
	_shared_taillight_mat.emission = Color(0.92, 0.12, 0.10)
	_shared_taillight_mat.emission_energy_multiplier = 0.4

func set_dusk(enabled: bool) -> void:
	if _shared_headlight_mat:
		_shared_headlight_mat.emission_energy_multiplier = 2.8 if enabled else 0.4
	if _shared_taillight_mat:
		_shared_taillight_mat.emission_energy_multiplier = 1.6 if enabled else 0.4

func _make_paint(col: Color, metal: float = 0.45, rough: float = 0.30) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.metallic = metal
	mat.roughness = rough
	return mat

func _box(pos: Vector3, sz: Vector3, mat: Material, rot_x: float = 0.0, rot_y: float = 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.rotation = Vector3(rot_x, rot_y, 0.0)
	_visual.add_child(mi)
	return mi

func _cyl(pos: Vector3, r0: float, r1: float, h: float, mat: Material, rot_x: float = 0.0, rot_z: float = 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r0
	cm.bottom_radius = r1
	cm.height = h
	cm.radial_segments = 12
	mi.mesh = cm
	mi.material_override = mat
	mi.position = pos
	mi.rotation = Vector3(rot_x, 0.0, rot_z)
	_visual.add_child(mi)
	return mi

func _wheel(pos: Vector3, radius: float, width: float) -> void:
	# Bottom edge sits at pos.y - radius (ground contact is y = -0.25).
	_cyl(pos, radius, radius, width, _shared_tyre_mat, 0.0, PI * 0.5)
	_cyl(pos, radius * 0.56, radius * 0.56, width + 0.02, _shared_rim_mat, 0.0, PI * 0.5)

func _build_motorbike() -> void:
	_set_collider_size(Vector3(0.75, 0.6, 1.90))
	var bike_cols := [Color(0.74, 0.14, 0.14), Color(0.14, 0.15, 0.18), Color(0.15, 0.32, 0.62), Color(0.16, 0.42, 0.28)]
	var bike_mat := _make_paint(bike_cols[randi() % bike_cols.size()], 0.55, 0.28)
	var metal_mat := _make_paint(Color(0.24, 0.25, 0.28), 0.75, 0.35)
	var seat_mat := _make_paint(Color(0.11, 0.11, 0.12), 0.05, 0.82)

	# Tyres grounded at y = -0.25 (center y = 0.02, radius = 0.27)
	_wheel(Vector3(0.0, 0.02, -0.64), 0.27, 0.11)
	_wheel(Vector3(0.0, 0.02, 0.64), 0.27, 0.12)
	# Frame, engine, exhaust
	_box(Vector3(0.0, 0.16, 0.02), Vector3(0.26, 0.28, 0.72), metal_mat)
	_cyl(Vector3(0.15, 0.04, 0.36), 0.042, 0.050, 0.78, _shared_rim_mat, PI * 0.48, 0.0)
	# Fuel tank & contoured seat
	_box(Vector3(0.0, 0.44, -0.18), Vector3(0.28, 0.20, 0.44), bike_mat, 0.14, 0.0)
	_box(Vector3(0.0, 0.41, 0.28), Vector3(0.24, 0.12, 0.54), seat_mat, -0.06, 0.0)
	# Front forks & handlebar + mirrors
	_cyl(Vector3(-0.08, 0.34, -0.49), 0.024, 0.024, 0.66, _shared_rim_mat, -0.34, 0.0)
	_cyl(Vector3(0.08, 0.34, -0.49), 0.024, 0.024, 0.66, _shared_rim_mat, -0.34, 0.0)
	_box(Vector3(0.0, 0.65, -0.36), Vector3(0.64, 0.04, 0.05), metal_mat)
	_box(Vector3(0.0, 0.56, -0.54), Vector3(0.16, 0.14, 0.08), _shared_headlight_mat)
	_box(Vector3(0.0, 0.44, 0.64), Vector3(0.12, 0.07, 0.05), _shared_taillight_mat)

	# Helmeted Kathmandu rider
	var jackets := [Color(0.14, 0.16, 0.20), Color(0.36, 0.22, 0.16), Color(0.18, 0.32, 0.48), Color(0.62, 0.20, 0.18)]
	var helm_cols := [Color(0.10, 0.10, 0.12), Color(0.76, 0.16, 0.16), Color(0.86, 0.86, 0.84), Color(0.14, 0.28, 0.54)]
	var jmat := _make_paint(jackets[randi() % jackets.size()], 0.05, 0.82)
	var pmat := _make_paint(Color(0.16, 0.19, 0.27), 0.02, 0.88)
	var hmat := _make_paint(helm_cols[randi() % helm_cols.size()], 0.45, 0.20)
	# Seated pelvis + angled thighs/shins + boots
	_box(Vector3(0.0, 0.52, 0.16), Vector3(0.28, 0.14, 0.24), pmat)
	_cyl(Vector3(-0.16, 0.34, 0.04), 0.062, 0.052, 0.42, pmat, 0.55, 0.08)
	_cyl(Vector3(0.16, 0.34, 0.04), 0.062, 0.052, 0.42, pmat, 0.55, -0.08)
	# Leaning torso + arms reaching grips
	_box(Vector3(0.0, 0.80, 0.08), Vector3(0.34, 0.46, 0.20), jmat, -0.26, 0.0)
	_cyl(Vector3(-0.21, 0.79, -0.14), 0.048, 0.040, 0.48, jmat, -1.02, 0.12)
	_cyl(Vector3(0.21, 0.79, -0.14), 0.048, 0.040, 0.48, jmat, -1.02, -0.12)
	# Full-face helmet + tinted visor
	var helm := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.135; sm.height = 0.27; sm.radial_segments = 10; sm.rings = 6
	helm.mesh = sm
	helm.material_override = hmat
	helm.position = Vector3(0.0, 1.15, -0.03)
	_visual.add_child(helm)
	_box(Vector3(0.0, 1.15, -0.14), Vector3(0.18, 0.08, 0.08), _shared_glass_mat)

func _build_safa_tempo() -> void:
	_set_collider_size(Vector3(1.36, 0.6, 2.95))
	var green_mat := _make_paint(Color(0.10, 0.44, 0.26), 0.25, 0.45)
	var cream_mat := _make_paint(Color(0.92, 0.91, 0.85), 0.10, 0.55)
	var trim_mat := _make_paint(Color(0.12, 0.13, 0.15), 0.20, 0.72)

	# 3-wheeler tyre layout grounded at y = -0.25
	_wheel(Vector3(0.0, -0.01, -1.05), 0.24, 0.14)
	_wheel(Vector3(-0.62, -0.01, 0.92), 0.24, 0.15)
	_wheel(Vector3(0.62, -0.01, 0.92), 0.24, 0.15)

	# Lower green apron + front nose + bumper
	_box(Vector3(0.0, 0.22, -0.02), Vector3(1.26, 0.44, 2.74), green_mat)
	_box(Vector3(0.0, 0.22, -1.40), Vector3(1.18, 0.34, 0.10), trim_mat)
	# Front cowl & sloped windshield
	_box(Vector3(0.0, 0.54, -1.16), Vector3(1.18, 0.28, 0.46), cream_mat, 0.18, 0.0)
	_box(Vector3(0.0, 0.86, -0.96), Vector3(1.12, 0.50, 0.06), _shared_glass_mat, -0.28, 0.0)
	# Cream canopy roof + side canopy frames
	_box(Vector3(0.0, 1.15, 0.12), Vector3(1.24, 0.10, 2.24), cream_mat)
	for px in [-0.59, 0.59]:
		for pz in [-0.72, 0.12, 1.24]:
			_box(Vector3(px, 0.78, pz), Vector3(0.06, 0.68, 0.07), green_mat)
	# Rear passenger bench silhouettes + side cream curtain strip
	_box(Vector3(0.0, 0.56, 1.28), Vector3(1.22, 0.28, 0.08), cream_mat)
	_box(Vector3(-0.46, 0.52, 0.36), Vector3(0.24, 0.22, 1.56), trim_mat)
	_box(Vector3(0.46, 0.52, 0.36), Vector3(0.24, 0.22, 1.56), trim_mat)
	# Roof luggage rack rail
	_box(Vector3(0.0, 1.24, 0.22), Vector3(1.06, 0.06, 1.65), green_mat)
	# Headlights & taillights
	_box(Vector3(-0.42, 0.36, -1.40), Vector3(0.18, 0.12, 0.05), _shared_headlight_mat)
	_box(Vector3(0.42, 0.36, -1.40), Vector3(0.18, 0.12, 0.05), _shared_headlight_mat)
	_box(Vector3(-0.48, 0.30, 1.36), Vector3(0.14, 0.12, 0.05), _shared_taillight_mat)
	_box(Vector3(0.48, 0.30, 1.36), Vector3(0.14, 0.12, 0.05), _shared_taillight_mat)

func _build_taxi() -> void:
	_set_collider_size(Vector3(1.62, 0.6, 3.50))
	var white_mat := _make_paint(Color(0.93, 0.92, 0.89), 0.28, 0.28)
	var black_mat := _make_paint(Color(0.10, 0.11, 0.13), 0.35, 0.34)
	var bumper_mat := _make_paint(Color(0.13, 0.13, 0.15), 0.10, 0.78)
	var taxi_sign_mat := StandardMaterial3D.new()
	taxi_sign_mat.albedo_color = Color(0.98, 0.80, 0.18)
	taxi_sign_mat.emission_enabled = true
	taxi_sign_mat.emission = Color(1.0, 0.84, 0.22)
	taxi_sign_mat.emission_energy_multiplier = 1.3

	# 4 wheels tucked flush into wheel track grounded at y = -0.25
	for wx in [-0.72, 0.72]:
		for wz in [-1.06, 1.06]:
			_wheel(Vector3(wx, 0.02, wz), 0.27, 0.16)

	# Lower white sedan hull + matte bumpers + grille
	_box(Vector3(0.0, 0.26, 0.0), Vector3(1.56, 0.44, 3.42), white_mat)
	_box(Vector3(0.0, 0.12, -1.73), Vector3(1.54, 0.18, 0.10), bumper_mat)
	_box(Vector3(0.0, 0.12, 1.73), Vector3(1.54, 0.18, 0.10), bumper_mat)
	_box(Vector3(0.0, 0.32, -1.72), Vector3(0.72, 0.14, 0.04), bumper_mat)
	# Iconic Kathmandu black cabin roof + pillars + glass core
	_box(Vector3(0.0, 0.71, 0.10), Vector3(1.36, 0.46, 1.82), _shared_glass_mat)
	_box(Vector3(0.0, 0.96, 0.12), Vector3(1.38, 0.08, 1.62), black_mat)
	_box(Vector3(0.0, 0.71, -0.78), Vector3(1.34, 0.44, 0.06), _shared_glass_mat, -0.38, 0.0)
	_box(Vector3(0.0, 0.71, 1.02), Vector3(1.34, 0.44, 0.06), _shared_glass_mat, 0.35, 0.0)
	for px in [-0.67, 0.67]:
		_box(Vector3(px, 0.72, 0.10), Vector3(0.07, 0.44, 0.09), black_mat)
	# Side mirrors + TAXI illuminated roof beacon + lights
	_box(Vector3(-0.83, 0.52, -0.58), Vector3(0.10, 0.07, 0.08), black_mat)
	_box(Vector3(0.83, 0.52, -0.58), Vector3(0.10, 0.07, 0.08), black_mat)
	_box(Vector3(0.0, 1.06, -0.08), Vector3(0.42, 0.14, 0.18), taxi_sign_mat)
	_box(Vector3(-0.56, 0.34, -1.72), Vector3(0.24, 0.12, 0.05), _shared_headlight_mat)
	_box(Vector3(0.56, 0.34, -1.72), Vector3(0.24, 0.12, 0.05), _shared_headlight_mat)
	_box(Vector3(-0.58, 0.34, 1.72), Vector3(0.22, 0.12, 0.05), _shared_taillight_mat)
	_box(Vector3(0.58, 0.34, 1.72), Vector3(0.22, 0.12, 0.05), _shared_taillight_mat)

func _build_microbus() -> void:
	_set_collider_size(Vector3(1.74, 0.6, 4.10))
	var is_teal := randf() < 0.62
	var body_col := Color(0.14, 0.52, 0.46) if is_teal else Color(0.17, 0.34, 0.64)
	var body_mat := _make_paint(body_col, 0.32, 0.36)
	var upper_mat := _make_paint(Color(0.92, 0.92, 0.90), 0.22, 0.38)
	var trim_mat := _make_paint(Color(0.12, 0.13, 0.15), 0.20, 0.72)

	for wx in [-0.78, 0.78]:
		for wz in [-1.24, 1.24]:
			_wheel(Vector3(wx, 0.04, wz), 0.29, 0.18)

	# Lower colored van body + bumpers + front nose
	_box(Vector3(0.0, 0.36, 0.0), Vector3(1.68, 0.58, 4.02), body_mat)
	_box(Vector3(0.0, 0.14, -2.03), Vector3(1.66, 0.20, 0.10), trim_mat)
	_box(Vector3(0.0, 0.14, 2.03), Vector3(1.66, 0.20, 0.10), trim_mat)
	# Recessed dark glass beltline + crisp white upper crown
	_box(Vector3(0.0, 0.90, 0.02), Vector3(1.62, 0.54, 3.84), _shared_glass_mat)
	_box(Vector3(0.0, 1.22, 0.02), Vector3(1.64, 0.14, 3.88), upper_mat)
	_box(Vector3(0.0, 0.90, -1.94), Vector3(1.56, 0.54, 0.06), _shared_glass_mat, -0.22, 0.0)
	for px in [-0.82, 0.82]:
		for pz in [-1.30, -0.35, 0.65, 1.65]:
			_box(Vector3(px, 0.90, pz), Vector3(0.05, 0.56, 0.10), upper_mat)
	# Roof luggage rack
	_box(Vector3(0.0, 1.33, 0.28), Vector3(1.36, 0.07, 2.50), trim_mat)
	_box(Vector3(-0.62, 0.42, -2.02), Vector3(0.24, 0.14, 0.05), _shared_headlight_mat)
	_box(Vector3(0.62, 0.42, -2.02), Vector3(0.24, 0.14, 0.05), _shared_headlight_mat)
	_box(Vector3(-0.70, 0.46, 2.02), Vector3(0.14, 0.26, 0.05), _shared_taillight_mat)
	_box(Vector3(0.70, 0.46, 2.02), Vector3(0.14, 0.26, 0.05), _shared_taillight_mat)

func _build_hatchback() -> void:
	_set_collider_size(Vector3(1.66, 0.6, 3.65))
	var paint_col: Color = PALETTE[randi() % PALETTE.size()]
	var body_mat := _make_paint(paint_col, 0.50, 0.28)
	var trim_mat := _make_paint(Color(0.13, 0.14, 0.16), 0.15, 0.78)

	for wx in [-0.74, 0.74]:
		for wz in [-1.10, 1.10]:
			_wheel(Vector3(wx, 0.03, wz), 0.28, 0.17)

	# Sculpted hatchback body + bumpers + greenhouse cabin
	_box(Vector3(0.0, 0.28, 0.0), Vector3(1.62, 0.48, 3.56), body_mat)
	_box(Vector3(0.0, 0.13, -1.80), Vector3(1.60, 0.18, 0.10), trim_mat)
	_box(Vector3(0.0, 0.13, 1.80), Vector3(1.60, 0.18, 0.10), trim_mat)
	_box(Vector3(0.0, 0.75, 0.16), Vector3(1.38, 0.46, 2.02), _shared_glass_mat)
	_box(Vector3(0.0, 1.00, 0.20), Vector3(1.38, 0.08, 1.84), body_mat)
	_box(Vector3(0.0, 0.75, -0.82), Vector3(1.36, 0.44, 0.06), _shared_glass_mat, -0.40, 0.0)
	_box(Vector3(0.0, 0.75, 1.24), Vector3(1.36, 0.44, 0.06), _shared_glass_mat, 0.42, 0.0)
	for px in [-0.68, 0.68]:
		_box(Vector3(px, 0.75, 0.16), Vector3(0.07, 0.44, 0.10), body_mat)
	_box(Vector3(-0.85, 0.54, -0.58), Vector3(0.10, 0.07, 0.08), trim_mat)
	_box(Vector3(0.85, 0.54, -0.58), Vector3(0.10, 0.07, 0.08), trim_mat)
	_box(Vector3(-0.58, 0.36, -1.79), Vector3(0.24, 0.12, 0.05), _shared_headlight_mat)
	_box(Vector3(0.58, 0.36, -1.79), Vector3(0.24, 0.12, 0.05), _shared_headlight_mat)
	_box(Vector3(-0.60, 0.38, 1.79), Vector3(0.22, 0.13, 0.05), _shared_taillight_mat)
	_box(Vector3(0.60, 0.38, 1.79), Vector3(0.22, 0.13, 0.05), _shared_taillight_mat)

func _physics_process(delta: float) -> void:
	var vy := -1.0 if is_on_floor() else velocity.y - 18.0 * delta
	if path.size() < 2:
		velocity = Vector3(0.0, vy, 0.0)
		move_and_slide()
		return

	var target: Vector3 = path[_idx]
	var to := target - global_position
	to.y = 0.0
	if to.length() < 0.8:
		_advance()
		target = path[_idx]
		to = target - global_position
		to.y = 0.0

	var dir := Vector3.ZERO
	if to.length() > 0.001:
		dir = to.normalized()
		MathUtils.face_dir(self, dir, turn_speed, delta)

	var move_speed := 0.0 if _obstacle_ahead(dir) else speed
	velocity = Vector3(dir.x * move_speed, vy, dir.z * move_speed)
	move_and_slide()

func _obstacle_ahead(dir: Vector3) -> bool:
	if dir.length_squared() < 0.001:
		return false
	var origin := global_position + Vector3.UP * 0.6 + dir * 2.1
	var q := PhysicsRayQueryParameters3D.create(origin, origin + dir * 5.0, 1, [get_rid()])
	return not get_world_3d().direct_space_state.intersect_ray(q).is_empty()

func _advance() -> void:
	_idx += _dir
	if _idx >= path.size():
		_idx = path.size() - 2
		_dir = -1
	elif _idx < 0:
		_idx = 1
		_dir = 1
