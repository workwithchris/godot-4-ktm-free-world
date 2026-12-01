extends VehicleBody3D
## Drives a VehicleBody3D from player input.
## Controls: W/Up = accelerate, S/Down = brake or reverse, A/D or Left/Right = steer.

## Peak driving force applied to the traction wheels.
@export var max_engine_force := 600.0
## Peak reverse force (usually weaker than forward).
@export var max_reverse_force := 250.0
## How hard the brakes bite when stopping.
@export var max_brake := 8.0
## Maximum steering angle in radians (~0.5 rad ≈ 29°).
@export var max_steer := 0.5
## How quickly the wheels turn toward the target angle.
@export var steer_speed := 3.0

## Toggled by main.gd: false while the player is out on foot, so a parked
## car doesn't drift off from stray input or engine braking never settling.
@export var active := true

@onready var _headlight_l: MeshInstance3D = get_node_or_null("HeadlightL")
@onready var _headlight_r: MeshInstance3D = get_node_or_null("HeadlightR")
@onready var _taillight_l: MeshInstance3D = get_node_or_null("TaillightL")
@onready var _taillight_r: MeshInstance3D = get_node_or_null("TaillightR")
var _engine_audio: AudioStreamPlayer3D
var _beam_l: SpotLight3D
var _beam_r: SpotLight3D

func _ready() -> void:
	const ENG_PATH := "res://assets/audio/engine_loop.wav"
	if ResourceLoader.exists(ENG_PATH):
		var s := load(ENG_PATH) as AudioStreamWAV
		if s:
			s.loop_mode = AudioStreamWAV.LOOP_FORWARD
			s.loop_end = int(s.mix_rate)
			_engine_audio = AudioStreamPlayer3D.new()
			_engine_audio.stream = s
			_engine_audio.unit_size = 10.0
			_engine_audio.max_distance = 60.0
			_engine_audio.volume_db = -24.0
			add_child(_engine_audio)
			_engine_audio.play()
	_beam_l = _make_headlight_beam(Vector3(-0.58, 0.22, -1.98))
	_beam_r = _make_headlight_beam(Vector3(0.58, 0.22, -1.98))

func _make_headlight_beam(pos: Vector3) -> SpotLight3D:
	var spot := SpotLight3D.new()
	spot.position = pos
	spot.rotation_degrees = Vector3(-6.0, 0.0, 0.0)
	spot.spot_range = 32.0
	spot.spot_angle = 32.0
	spot.light_color = Color(1.0, 0.94, 0.80)
	spot.light_energy = 2.4
	spot.shadow_enabled = false
	spot.visible = false
	add_child(spot)
	return spot

func set_dusk(enabled: bool) -> void:
	for beam in [_beam_l, _beam_r]:
		if beam:
			beam.visible = enabled
	var energy := 2.8 if enabled else 0.6
	for hl in [_headlight_l, _headlight_r]:
		if hl and hl.mesh and hl.mesh.material is StandardMaterial3D:
			(hl.mesh.material as StandardMaterial3D).emission_energy_multiplier = energy

func _physics_process(delta: float) -> void:
	if _engine_audio:
		var spd := linear_velocity.length()
		_engine_audio.pitch_scale = clampf(0.8 + spd * 0.055, 0.75, 2.4)
		_engine_audio.volume_db = (-12.0 + minf(spd * 0.35, 6.0)) if active else -36.0
	# Don't drive while parked with nobody in it, or while the player is
	# typing in a text field (e.g. place search).
	if not active or get_viewport().gui_get_focus_owner() is LineEdit:
		engine_force = 0.0
		brake = 3.0
		steering = move_toward(steering, 0.0, steer_speed * delta)
		_set_brake_lights(false)
		return

	# get_axis returns strength(positive) - strength(negative).
	# Positive steering yaws the car toward -X (left), so left is the positive action.
	var steer_input := Input.get_axis("steer_right", "steer_left")
	var target_steer := steer_input * max_steer
	steering = move_toward(steering, target_steer, steer_speed * delta)

	var accel := Input.get_action_strength("accelerate")
	var reverse := Input.get_action_strength("brake_reverse")

	# Speed along the car's nose (-Z). Positive means driving nose-first.
	var forward_speed := -global_transform.basis.z.dot(linear_velocity)

	# Measured on this vehicle: positive engine_force pushes it +Z (toward the
	# chase camera). We want W to drive nose-first (-Z), so accelerate uses a
	# NEGATIVE engine_force and reverse uses a positive one.
	if accel > 0.0:
		engine_force = -accel * max_engine_force
		brake = 0.0
	elif reverse > 0.0:
		if forward_speed > 1.0:
			# Still rolling forward -> the S key acts as the brake.
			engine_force = 0.0
			brake = reverse * max_brake
		else:
			# Stopped or already reversing -> drive backwards.
			engine_force = reverse * max_reverse_force
			brake = 0.0
	else:
		# Coasting: a little engine braking so the car settles.
		engine_force = 0.0
		brake = 0.5
	_set_brake_lights(brake > 1.0)

func _set_brake_lights(lit: bool) -> void:
	var energy := 2.4 if lit else 0.24
	for tl in [_taillight_l, _taillight_r]:
		if tl and tl.mesh and tl.mesh.material is StandardMaterial3D:
			(tl.mesh.material as StandardMaterial3D).emission_energy_multiplier = energy
