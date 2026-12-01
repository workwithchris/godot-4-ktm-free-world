extends Camera3D
## Chase camera with GTA-style mouse-look: moving the mouse orbits the camera
## (yaw + pitch).
##
## Two follow modes, picked via set_target()'s follow_facing param:
## - follow_facing = true (driving): the camera's yaw continuously tracks the
##   target's current heading, with mouse-look as an offset on top that decays
##   back to 0 when the mouse sits idle -- so orbiting stays relative to
##   wherever the car is currently pointed, and letting go of the mouse settles
##   the camera back directly behind it. Safe because the car's heading comes
##   from its own vehicle physics, independent of the camera.
## - follow_facing = false (on foot): the camera's yaw is fully independent,
##   moved only by the mouse, with no auto-recenter. This mode exists because
##   the player's own movement/facing is camera-relative (see player.gd) --
##   if the camera also tracked the player's facing like it does the car's,
##   the two would chase each other's tail: camera yaw sets the player's move
##   direction, the player turns to face it, and the camera re-centers on that
##   new facing, repeating every frame. Whenever the input direction isn't
##   dead-ahead of the camera (e.g. strafing), that loop doesn't converge --
##   it spins continuously, which is exactly the "camera moving here and
##   there" bug this mode avoids by never reading the target's facing again
##   after the initial snap in set_target().

## The node to follow (set to the Car in the scene).
@export var target_path: NodePath
## How far behind the target the camera sits.
@export var distance := 8.0
## How high above the target the camera sits.
@export var height := 3.5
## Higher = snappier follow, lower = floatier.
@export var follow_speed := 6.0
## Vertical offset of the point the camera looks at.
@export var look_height := 1.0

## Mouse-look tuning.
@export var mouse_sensitivity := 0.006
@export var min_pitch_deg := -20.0
@export var max_pitch_deg := 60.0
## Seconds of no mouse movement before the camera starts drifting back behind the car.
@export var recenter_delay := 1.2
## Radians/sec the yaw offset recenters at once idle.
@export var recenter_speed := 2.0
## Captures and hides the OS cursor so mouse deltas are unbounded, like a normal 3D game.
@export var capture_mouse := true

var _target: Node3D
var _follow_facing := true
var _aerial := false

func toggle_aerial() -> bool:
	_aerial = not _aerial
	if _aerial:
		_pitch = 0.62
	else:
		_pitch = 0.09 if _follow_facing else 0.02
	return _aerial
var _yaw := 0.0           # absolute yaw, used directly when not follow_facing
var _yaw_offset := 0.0    # orbit offset from the target's heading, used when follow_facing
var _pitch := 0.15        # radians, absolute
var _idle_time := 0.0
var _smoothed_offset := Vector3.ZERO

func _ready() -> void:
	if target_path:
		_target = get_node_or_null(target_path)
		if _target:
			_yaw = _facing_yaw(_target)
	if capture_mouse:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

## Retargets the camera at runtime (e.g. switching between the on-foot player
## and the car). Snaps straight to the new framing instead of lerping from
## wherever the old target left off, so the swap doesn't visibly swoop.
func set_target(node: Node3D, cam_distance: float, cam_height: float, cam_look_height: float, follow_facing: bool = true) -> void:
	_target = node
	distance = cam_distance
	height = cam_height
	look_height = cam_look_height
	_follow_facing = follow_facing
	_yaw_offset = 0.0
	_idle_time = 0.0
	_pitch = 0.09 if follow_facing else 0.02
	fov = 67.0 if follow_facing else 66.0
	if _target:
		_yaw = _facing_yaw(_target)
		_smoothed_offset = _orbit_offset(_yaw)
		global_position = _target.global_position + _smoothed_offset
		look_at(_look_point(_yaw), Vector3.UP)

## The target's backward direction flattened to the horizontal plane (so a
## bumpy/banked chassis doesn't drag the camera's reference frame with it).
func _facing_yaw(node: Node3D) -> float:
	var back := node.global_transform.basis.z
	back.y = 0.0
	if back.length() < 0.001:
		back = Vector3.BACK
	back = back.normalized()
	return atan2(back.x, back.z)

func _unhandled_input(event: InputEvent) -> void:
	# Escape is owned by pause_menu.gd (opens the pause overlay and releases
	# the mouse itself); this only handles look input while actually captured.
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		if _follow_facing:
			_yaw_offset -= event.relative.x * mouse_sensitivity
		else:
			_yaw -= event.relative.x * mouse_sensitivity
		_pitch = clampf(_pitch - event.relative.y * mouse_sensitivity,
				deg_to_rad(min_pitch_deg), deg_to_rad(max_pitch_deg))
		_idle_time = 0.0
	elif event is InputEventMouseButton and event.pressed and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			distance = maxf(2.2, distance * 0.88)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			distance = minf(68.0, distance * 1.14)

func _physics_process(delta: float) -> void:
	if _target == null:
		return

	var yaw: float
	if _follow_facing:
		_idle_time += delta
		if _idle_time > recenter_delay:
			_yaw_offset = move_toward(_yaw_offset, 0.0, recenter_speed * delta)
		yaw = _facing_yaw(_target) + _yaw_offset
	else:
		yaw = _yaw

	_smoothed_offset = _smoothed_offset.lerp(_orbit_offset(yaw), 1.0 - exp(-follow_speed * delta))
	var focus := _target.global_position + Vector3.UP * look_height
	var desired := _target.global_position + _smoothed_offset
	var back := (desired - focus).normalized()
	var query := PhysicsRayQueryParameters3D.create(focus, desired + back * 0.25, 1)
	if _target is CollisionObject3D:
		query.exclude = [_target.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		var hit_point: Vector3 = hit["position"]
		desired = focus + back * maxf(0.12, hit_point.distance_to(focus) - 0.25)
	global_position = desired
	look_at(_look_point(yaw), Vector3.UP)
	if _follow_facing and _target is VehicleBody3D:
		var speed_ratio := clampf(_target.linear_velocity.length() / 30.0, 0.0, 1.0)
		fov = lerpf(fov, 67.0 + speed_ratio * 8.0, 1.0 - exp(-delta * 3.0))
	elif _target and _target.has_method("is_sprinting"):
		var sprinting := bool(_target.call("is_sprinting"))
		fov = lerpf(fov, 71.0 if sprinting else 65.0, 1.0 - exp(-delta * 5.0))

func _orbit_offset(yaw: float) -> Vector3:
	var horiz := cos(_pitch)
	var orbit := Vector3(sin(yaw) * horiz, sin(_pitch), cos(yaw) * horiz)
	if _target and _aerial:
		return orbit * 92.0 + Vector3.UP * 58.0
	var shoulder := Vector3(cos(yaw), 0.0, -sin(yaw)) * (0.0 if _follow_facing else 0.58)
	return orbit * distance + Vector3.UP * height + shoulder

func _look_point(yaw: float) -> Vector3:
	var shoulder := Vector3(cos(yaw), 0.0, -sin(yaw)) * (0.0 if _follow_facing else 0.52)
	return _target.global_position + Vector3.UP * look_height + shoulder
