extends CharacterBody3D
## Kathmandu pedestrian NPC: walks between sidewalk points with varied Nepali
## attire (Dhaka topi, sari/pallu, wool shawls, school backpacks), age/height
## profiles (adult, elder with stoop, child), skin tones, and rain umbrellas.

@export var target_a := Vector3.ZERO
@export var target_b := Vector3.ZERO
@export var walk_speed := 1.4

const SHIRTS := [
	Color(0.82, 0.34, 0.16), Color(0.30, 0.45, 0.60), Color(0.35, 0.55, 0.30),
	Color(0.84, 0.72, 0.30), Color(0.85, 0.85, 0.85), Color(0.66, 0.38, 0.40),
	Color(0.45, 0.30, 0.55), Color(0.20, 0.55, 0.52), Color(0.74, 0.30, 0.23),
]
const SARIS := [
	Color(0.76, 0.16, 0.22), Color(0.16, 0.46, 0.44), Color(0.85, 0.56, 0.14),
	Color(0.54, 0.18, 0.48), Color(0.18, 0.48, 0.26),
]
const PANTS := [
	Color(0.22, 0.24, 0.32), Color(0.12, 0.12, 0.14), Color(0.30, 0.30, 0.32),
	Color(0.32, 0.26, 0.18), Color(0.40, 0.40, 0.34),
]
const SKINS := [
	Color(0.82, 0.66, 0.52), Color(0.74, 0.57, 0.42), Color(0.64, 0.47, 0.34), Color(0.53, 0.38, 0.27),
]
const UMBRELLA_COLS := [
	Color(0.16, 0.22, 0.30), Color(0.68, 0.18, 0.20), Color(0.18, 0.42, 0.56), Color(0.25, 0.45, 0.28),
]

@onready var _rig: Node3D = %Rig
@onready var _leg_l: Node3D = %LegL
@onready var _leg_r: Node3D = %LegR
@onready var _arm_l: Node3D = %ArmL
@onready var _arm_r: Node3D = %ArmR
@onready var _head: Node3D = get_node_or_null("Rig/Head")

var _target: Vector3
var _gait := 0.0
var _idle_t := 0.0
var _base_rig_y := 0.0
var _umbrella: Node3D
var _has_umbrella := false
var _pause_timer := 0.0
var _walk_timer := 0.0

func _ready() -> void:
	add_to_group("npcs")
	_target = target_a
	_walk_timer = randf_range(5.0, 16.0)
	_base_rig_y = _rig.position.y if _rig else 0.0
	_setup_character()
	look_at_target()

func _setup_character() -> void:
	var kind := randi() % 10
	var is_child := kind == 0
	var is_elder := kind == 1 or kind == 2
	var is_porter := kind == 3
	var is_monk := kind == 4
	var is_sadhu := kind == 5
	var is_tourist := kind == 6
	var is_sari_puja := kind == 7
	var is_kurta := kind == 8
	# kind == 9: young city local

	if is_child:
		_rig.scale = Vector3.ONE * randf_range(0.72, 0.82)
		walk_speed = randf_range(1.45, 1.85)
	elif is_elder:
		_rig.scale = Vector3.ONE * randf_range(0.92, 0.98)
		_rig.rotation.x = 0.12
		walk_speed = randf_range(0.85, 1.15)
	elif is_porter:
		_rig.scale = Vector3(0.98, 0.94, 0.98)
		_rig.rotation.x = 0.14
		walk_speed = randf_range(0.90, 1.15)
	else:
		_rig.scale = Vector3(randf_range(0.94, 1.06), randf_range(0.95, 1.08), randf_range(0.94, 1.06))
		walk_speed = randf_range(1.15, 1.75)

	var skin: Color = SKINS[randi() % SKINS.size()]
	var shirt: Color = SHIRTS[randi() % SHIRTS.size()]
	var pants: Color = PANTS[randi() % PANTS.size()]
	if is_child:
		shirt = Color(0.56, 0.72, 0.88)
		pants = Color(0.16, 0.21, 0.33)
	elif is_monk:
		shirt = Color(0.46, 0.12, 0.14)
		pants = Color(0.38, 0.10, 0.12)
	elif is_sadhu:
		shirt = Color(0.86, 0.42, 0.10)
		pants = Color(0.78, 0.36, 0.08)
	elif is_sari_puja or is_kurta:
		shirt = SARIS[randi() % SARIS.size()]
	elif is_elder:
		shirt = Color(0.78, 0.76, 0.72)  # Daura tunic
		pants = Color(0.24, 0.24, 0.26)
	elif is_tourist:
		skin = Color(0.86, 0.73, 0.64)
		shirt = Color(0.26, 0.46, 0.42)

	_paint(get_node_or_null("Rig/Head"), skin)
	_paint(get_node_or_null("Rig/Neck"), skin)
	var hair_node := get_node_or_null("Rig/Head/Hair") as MeshInstance3D
	var hair_back := get_node_or_null("Rig/Head/HairBack") as MeshInstance3D
	if is_monk:
		if hair_node: hair_node.visible = false
		if hair_back: hair_back.visible = false
	else:
		var hair_col := Color(0.68, 0.68, 0.68) if (is_elder and kind == 1) else Color(0.11, 0.09, 0.08)
		_paint(hair_node, hair_col)
		_paint(hair_back, hair_col)
	_paint(get_node_or_null("Rig/ArmL/Hand"), skin)
	_paint(get_node_or_null("Rig/ArmR/Hand"), skin)
	_paint(%Torso, shirt)
	_paint(get_node_or_null("Rig/ArmL/Mesh"), shirt)
	_paint(get_node_or_null("Rig/ArmR/Mesh"), shirt)
	_paint(get_node_or_null("Rig/LegL/Mesh"), pants)
	_paint(get_node_or_null("Rig/LegR/Mesh"), pants)

	if is_child:
		_add_box_prop(%Torso, Vector3(0.28, 0.34, 0.14), Vector3(0, 0.02, 0.19), Color(0.20, 0.30, 0.48))
	elif is_porter:
		# Conical woven doko basket on back
		_add_cyl_prop(%Torso, 0.24, 0.09, 0.56, Vector3(0, 0.08, 0.26), Color(0.58, 0.44, 0.25))
		_add_cyl_prop(get_node_or_null("Rig/Head"), 0.11, 0.12, 0.07, Vector3(0, 0.15, 0), Color(0.45, 0.36, 0.24))
	elif is_tourist:
		_add_box_prop(%Torso, Vector3(0.28, 0.38, 0.15), Vector3(0, 0.03, 0.20), Color(0.24, 0.34, 0.26))
		_add_box_prop(%Torso, Vector3(0.13, 0.09, 0.08), Vector3(0.04, 0.08, -0.17), Color(0.10, 0.10, 0.11))
	elif is_sadhu:
		_add_cyl_prop(get_node_or_null("Rig/Head"), 0.08, 0.10, 0.14, Vector3(0, 0.18, 0), Color(0.14, 0.11, 0.10))
		_add_box_prop(get_node_or_null("Rig/Head"), Vector3(0.05, 0.04, 0.02), Vector3(0, 0.03, -0.13), Color(0.92, 0.65, 0.12))
	elif is_monk:
		_add_cyl_prop(%Torso, 0.20, 0.215, 0.26, Vector3(0, 0.08, 0), Color(0.58, 0.18, 0.16))
	elif is_sari_puja or is_kurta:
		_add_cyl_prop(_rig, 0.17, 0.25, 0.72, Vector3(0, 0.48, 0), shirt)
		_add_cyl_prop(_rig, 0.25, 0.255, 0.06, Vector3(0, 0.15, 0), Color(0.85, 0.64, 0.12))
		if is_sari_puja:
			# Brass puja plate with flowers held in hand
			_add_cyl_prop(_arm_r, 0.14, 0.11, 0.04, Vector3(0, -0.54, -0.14), Color(0.82, 0.64, 0.22))
	elif is_elder:
		# Fitted Daura waistcoat (tapered cylinder matching torso) + snug Dhaka topi
		var vest := MeshInstance3D.new()
		var vm := CylinderMesh.new()
		vm.top_radius = 0.194; vm.bottom_radius = 0.164; vm.height = 0.44; vm.radial_segments = 12
		var vmat := StandardMaterial3D.new(); vmat.albedo_color = Color(0.18, 0.17, 0.16); vmat.roughness = 0.88
		vm.material = vmat
		vest.mesh = vm; vest.position = Vector3(0, -0.02, 0)
		%Torso.add_child(vest)
		var topi := MeshInstance3D.new()
		var tm := CylinderMesh.new()
		tm.top_radius = 0.104; tm.bottom_radius = 0.118; tm.height = 0.072; tm.radial_segments = 12
		var topi_cols := [Color(0.46, 0.12, 0.16), Color(0.14, 0.28, 0.20), Color(0.16, 0.20, 0.34), Color(0.20, 0.19, 0.18)]
		var tmat := StandardMaterial3D.new(); tmat.albedo_color = topi_cols[randi() % topi_cols.size()]; tmat.roughness = 0.85
		tm.material = tmat
		topi.mesh = tm; topi.position = Vector3(0, 0.112, 0.008); topi.rotation.x = 0.08
		if _head: _head.add_child(topi)
		if kind == 2:
			_add_cyl_prop(%Torso, 0.195, 0.215, 0.24, Vector3(0, 0.11, 0), Color(0.55, 0.46, 0.36))
	else:
		# Local youth: varied cross-body shoulder bag, scarf, or phone
		if randf() < 0.55:
			_add_box_prop(%Torso, Vector3(0.18, 0.22, 0.08), Vector3(0.16, -0.06, 0.06), Color(0.26, 0.19, 0.14))
			_add_cyl_prop(%Torso, 0.19, 0.19, 0.07, Vector3(0, 0.22, 0), Color(0.68, 0.24, 0.20))
		else:
			_add_box_prop(_arm_r, Vector3(0.07, 0.12, 0.02), Vector3(0, -0.52, -0.10), Color(0.12, 0.14, 0.18))
	# Waist sash / belt for adult profiles
	if not is_child and not is_monk:
		_add_cyl_prop(%Torso, 0.165, 0.162, 0.055, Vector3(0, -0.22, 0), Color(0.16, 0.13, 0.11))

	# Rain umbrella (shown when rain/wet mode is toggled)
	_has_umbrella = randf() < 0.78
	if _has_umbrella:
		_build_umbrella()
		set_rain(GameSettings.start_wet if "start_wet" in GameSettings else false)

func _build_umbrella() -> void:
	_umbrella = Node3D.new()
	_umbrella.visible = false
	_rig.add_child(_umbrella)
	_add_cyl_prop(_umbrella, 0.015, 0.015, 0.85, Vector3(0.22, 1.55, -0.08), Color(0.2, 0.2, 0.22))
	var canopy := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.04; cm.bottom_radius = 0.58; cm.height = 0.20; cm.radial_segments = 10
	var mat := StandardMaterial3D.new()
	mat.albedo_color = UMBRELLA_COLS[randi() % UMBRELLA_COLS.size()]
	mat.roughness = 0.85
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	cm.material = mat
	canopy.mesh = cm
	canopy.position = Vector3(0.22, 2.02, -0.08)
	_umbrella.add_child(canopy)

func set_rain(raining: bool) -> void:
	if _umbrella and _has_umbrella:
		_umbrella.visible = raining

func _add_box_prop(parent: Node, sz: Vector3, pos: Vector3, col: Color) -> void:
	if parent == null:
		return
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	var m := StandardMaterial3D.new(); m.albedo_color = col; m.roughness = 0.88
	bm.material = m
	mi.mesh = bm; mi.position = pos
	parent.add_child(mi)

func _add_cyl_prop(parent: Node, r0: float, r1: float, h: float, pos: Vector3, col: Color) -> void:
	if parent == null:
		return
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r0; cm.bottom_radius = r1; cm.height = h; cm.radial_segments = 12
	var m := StandardMaterial3D.new(); m.albedo_color = col; m.roughness = 0.88
	cm.material = m
	mi.mesh = cm; mi.position = pos
	parent.add_child(mi)

func _paint(mi: Node, col: Color) -> void:
	if mi is MeshInstance3D:
		var m := StandardMaterial3D.new()
		m.albedo_color = col
		m.roughness = 0.82
		mi.material_override = m

func _physics_process(delta: float) -> void:
	var vy := -1.0 if is_on_floor() else velocity.y - 18.0 * delta
	if _pause_timer > 0.0:
		_pause_timer -= delta
		_idle_t += delta
		velocity = Vector3(0.0, vy, 0.0)
		move_and_slide()
		_settle_idle(delta)
		return

	_walk_timer -= delta
	if _walk_timer <= 0.0:
		_pause_timer = randf_range(1.6, 3.8)
		_walk_timer = randf_range(9.0, 20.0)

	var to := _target - global_position
	to.y = 0.0
	if to.length() < 0.4:
		_target = target_a if _target == target_b else target_b
		to = _target - global_position
		to.y = 0.0

	var dir := to.normalized()
	# Yield briefly if player, car, or obstacle is directly ahead
	var q_orig := global_position + Vector3.UP * 0.85 + dir * 0.35
	var q := PhysicsRayQueryParameters3D.create(q_orig, q_orig + dir * 1.35, 1, [get_rid()])
	if not get_world_3d().direct_space_state.intersect_ray(q).is_empty():
		_idle_t += delta
		velocity = Vector3(0.0, vy, 0.0)
		move_and_slide()
		_settle_idle(delta)
		return

	look_at_target()
	velocity = Vector3(dir.x * walk_speed, vy, dir.z * walk_speed)
	move_and_slide()
	_animate(delta)

func _settle_idle(delta: float) -> void:
	var k := minf(delta * 8.0, 1.0)
	_leg_l.rotation.x = lerpf(_leg_l.rotation.x, 0.0, k)
	_leg_r.rotation.x = lerpf(_leg_r.rotation.x, 0.0, k)
	_arm_l.rotation.x = lerpf(_arm_l.rotation.x, 0.0, k)
	_arm_r.rotation.x = lerpf(_arm_r.rotation.x, 0.0, k)
	if _rig:
		_rig.position.y = lerpf(_rig.position.y, _base_rig_y, k)
		_rig.rotation.y = lerpf(_rig.rotation.y, 0.0, k)
	if _head:
		_head.rotation.y = lerpf(_head.rotation.y, sin(_idle_t * 1.3) * 0.28, minf(delta * 4.0, 1.0))

func _animate(delta: float) -> void:
	_gait += delta * walk_speed * 3.4
	var swing := sin(_gait) * 0.52
	_leg_l.rotation.x = swing
	_leg_r.rotation.x = -swing
	_arm_l.rotation.x = -swing * 0.85
	_arm_r.rotation.x = swing * 0.85
	if _rig:
		_rig.position.y = _base_rig_y + absf(sin(_gait)) * 0.025
		_rig.rotation.y = sin(_gait) * 0.045
	if _head:
		_head.rotation.y = lerpf(_head.rotation.y, 0.0, minf(delta * 6.0, 1.0))

func look_at_target() -> void:
	var flat := _target
	flat.y = global_position.y
	if flat.distance_squared_to(global_position) > 0.001:
		look_at(flat, Vector3.UP)
