extends CharacterBody3D
## On-foot player: WASD/arrows move relative to the chase camera's current
## facing (GTA-style), Space jumps. Disabled while the player is driving the
## car (see main.gd), so it doesn't fight the vehicle for input/physics.
##
## The body is a jointed low-poly figure (see player.tscn: Rig/Torso, Head,
## ArmL/ArmR, LegL/LegR) rather than a single capsule. There's no skeleton or
## animation clips -- _animate() below just swings the limb pivots on a sine
## cycle driven by ground speed, the same "procedural walk" trick used for
## the car's wheels having no engine model behind them.

@export var speed := 4.8
@export var sprint_speed := 7.6
@export var stroll_speed := 2.3
@export var jump_velocity := 6.0
@export var gravity := 18.0
@export var turn_speed := 10.0
@export var camera_path: NodePath

## Degrees the legs/arms swing at a full stride, and how many stride-radians
## accumulate per metre of ground travel (stride "frequency").
@export var leg_swing_deg := 34.0
@export var arm_swing_deg := 28.0
@export var stride_rate := 2.6
@export var bob_amount := 0.045
## How fast limbs relax back to neutral when idle, and pull into the airborne
## pose when off the ground.
@export var pose_blend_speed := 9.0

@onready var _camera: Camera3D = get_node_or_null(camera_path)
@onready var _rig: Node3D = %Rig
@onready var _leg_l: Node3D = %LegL
@onready var _leg_r: Node3D = %LegR
@onready var _arm_l: Node3D = %ArmL
@onready var _arm_r: Node3D = %ArmR

var _gait_phase := 0.0
var _step_audio: AudioStreamPlayer3D
var _prev_swing := 0.0
var _is_sprinting := false
var _dust_mmi: MultiMeshInstance3D
var _dust_data: Array = []
var _dust_next := 0
var _dust_wet := false

func is_sprinting() -> bool:
	return _is_sprinting

func set_wet(w: bool) -> void:
	_dust_wet = w

## Toggled by main.gd: false while the player is riding in the car, so the
## body neither processes input nor sits there as a solid obstacle.
var active := true:
	set(value):
		active = value
		set_physics_process(value)
		visible = value
		if is_inside_tree():
			var col := get_node_or_null("CollisionShape3D")
			if col:
				col.disabled = not value

func _ready() -> void:
	active = active
	const STEP_PATH := "res://assets/audio/footstep.wav"
	if ResourceLoader.exists(STEP_PATH):
		var s := load(STEP_PATH) as AudioStream
		if s:
			_step_audio = AudioStreamPlayer3D.new()
			_step_audio.stream = s
			_step_audio.volume_db = -12.0
			add_child(_step_audio)
	_init_foot_dust()

func _init_foot_dust() -> void:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.albedo_color = Color(0.76, 0.69, 0.58, 0.24)
	var puff := SphereMesh.new()
	puff.radius = 0.18; puff.height = 0.26; puff.radial_segments = 6; puff.rings = 4
	puff.material = mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = puff
	mm.instance_count = 32
	for i in range(32):
		_dust_data.append({"pos": Vector3(0, -500, 0), "vel": Vector3.ZERO, "age": 1.0})
		mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ZERO), Vector3(0, -500, 0)))
	_dust_mmi = MultiMeshInstance3D.new()
	_dust_mmi.name = "FootDust"
	_dust_mmi.multimesh = mm
	_dust_mmi.top_level = true
	_dust_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_dust_mmi)

func _emit_dust(sprint: bool) -> void:
	if _dust_wet or _dust_data.is_empty():
		return
	var count := 2 if sprint else 1
	for k in range(count):
		var d: Dictionary = _dust_data[_dust_next]
		_dust_next = (_dust_next + 1) % _dust_data.size()
		d["pos"] = global_position + Vector3(randf_range(-0.16, 0.16), 0.08, randf_range(-0.16, 0.16))
		d["vel"] = Vector3(randf_range(-0.35, 0.35), randf_range(0.25, 0.55), randf_range(-0.35, 0.35))
		d["age"] = 0.0

func _update_dust(delta: float) -> void:
	if _dust_mmi == null or _dust_mmi.multimesh == null:
		return
	var mm := _dust_mmi.multimesh
	for i in range(_dust_data.size()):
		var d: Dictionary = _dust_data[i]
		var age := float(d["age"])
		if age >= 1.0:
			mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ZERO), Vector3(0, -500, 0)))
			continue
		age = minf(1.0, age + delta * 1.15)
		d["age"] = age
		var p: Vector3 = d["pos"] + (d["vel"] as Vector3) * delta
		d["pos"] = p
		var sc := sin(age * PI) * 1.35
		mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * sc), p))

func _physics_process(delta: float) -> void:
	var input_dir := Vector2(
		Input.get_axis("move_left", "move_right"),
		Input.get_axis("move_forward", "move_back")
	)
	var searching := get_viewport().gui_get_focus_owner() is LineEdit
	if searching:
		input_dir = Vector2.ZERO
	if input_dir.length() > 1.0:
		input_dir = input_dir.normalized()

	var forward := Vector3.FORWARD
	var right := Vector3.RIGHT
	if _camera:
		forward = -_camera.global_transform.basis.z
		right = _camera.global_transform.basis.x
	forward.y = 0.0
	right.y = 0.0
	forward = forward.normalized() if forward.length_squared() > 0.0001 else Vector3.FORWARD
	right = right.normalized() if right.length_squared() > 0.0001 else Vector3.RIGHT

	var move_dir := forward * -input_dir.y + right * input_dir.x
	if move_dir.length() > 1.0:
		move_dir = move_dir.normalized()

	if is_on_floor():
		if velocity.y < 0.0:
			velocity.y = -1.0
		if not searching and Input.is_action_just_pressed("jump"):
			velocity.y = jump_velocity
	else:
		velocity.y -= gravity * delta

	var cur_speed := speed
	var want_sprint := not searching and Input.is_key_pressed(KEY_SHIFT)
	var want_stroll := not searching and Input.is_key_pressed(KEY_ALT)
	if want_sprint and move_dir.length_squared() > 0.01:
		cur_speed = sprint_speed
		_is_sprinting = true
	elif want_stroll:
		cur_speed = stroll_speed
		_is_sprinting = false
	else:
		_is_sprinting = false

	velocity.x = move_dir.x * cur_speed
	velocity.z = move_dir.z * cur_speed
	move_and_slide()

	if move_dir.length_squared() > 0.0001:
		MathUtils.face_dir(self, move_dir, turn_speed, delta)

	_animate(delta)
	_update_dust(delta)

## Drives the limb pivots each frame: a sine-wave stride while grounded and
## moving, a settled idle pose at rest, and a tucked pose in the air.
func _animate(delta: float) -> void:
	var speed_xz := Vector2(velocity.x, velocity.z).length()
	var t := clampf(pose_blend_speed * delta, 0.0, 1.0)

	if not is_on_floor():
		_leg_l.rotation.x = lerp_angle(_leg_l.rotation.x, deg_to_rad(-16.0), t)
		_leg_r.rotation.x = lerp_angle(_leg_r.rotation.x, deg_to_rad(-16.0), t)
		_arm_l.rotation.x = lerp_angle(_arm_l.rotation.x, deg_to_rad(-30.0), t)
		_arm_r.rotation.x = lerp_angle(_arm_r.rotation.x, deg_to_rad(-30.0), t)
		_rig.position.y = lerpf(_rig.position.y, 0.03, t)
		return

	if speed_xz > 0.15:
		_gait_phase += delta * speed_xz * stride_rate
		var swing := sin(_gait_phase)
		if (_prev_swing <= 0.0 and swing > 0.0) or (_prev_swing >= 0.0 and swing < 0.0):
			if _step_audio:
				_step_audio.pitch_scale = randf_range(0.92, 1.08)
				_step_audio.play()
			_emit_dust(_is_sprinting)
		_prev_swing = swing
		var amp := 1.15 if _is_sprinting else 1.0
		_leg_l.rotation.x = swing * deg_to_rad(leg_swing_deg * amp)
		_leg_r.rotation.x = -swing * deg_to_rad(leg_swing_deg * amp)
		_arm_l.rotation.x = -swing * deg_to_rad(arm_swing_deg * amp)
		_arm_r.rotation.x = swing * deg_to_rad(arm_swing_deg * amp)
		_rig.rotation.x = lerpf(_rig.rotation.x, -0.09 if _is_sprinting else -0.02, t)
		_rig.position.y = absf(cos(_gait_phase)) * bob_amount
	else:
		_gait_phase = 0.0
		_leg_l.rotation.x = lerp_angle(_leg_l.rotation.x, 0.0, t)
		_leg_r.rotation.x = lerp_angle(_leg_r.rotation.x, 0.0, t)
		_arm_l.rotation.x = lerp_angle(_arm_l.rotation.x, 0.0, t)
		_arm_r.rotation.x = lerp_angle(_arm_r.rotation.x, 0.0, t)
		_rig.rotation.x = lerpf(_rig.rotation.x, 0.0, t)
		_rig.position.y = lerpf(_rig.position.y, 0.0, t)
