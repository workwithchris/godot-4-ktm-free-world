extends Node3D
## Game glue: switches control between the on-foot player and the car,
## keeps the HUD/camera/world-streaming in sync with whichever is active,
## and lets the player reset the car (R).

@onready var _car: VehicleBody3D = $Car
@onready var _player: CharacterBody3D = $Player
@onready var _camera = $ChaseCamera
@onready var _map = $Map
@onready var _pause_menu = $PauseMenu
@onready var _minimap = $Minimap
@onready var _navigation = $Navigation
@onready var _hud = $HUD

const ENTER_RADIUS := 3.2
const EXIT_SIDE_OFFSET := 2.4

const CAR_CAM_DISTANCE := 6.4
const CAR_CAM_HEIGHT := 2.15
const CAR_CAM_LOOK_HEIGHT := 1.0
const FOOT_CAM_DISTANCE := 4.25
const FOOT_CAM_HEIGHT := 2.0
const FOOT_CAM_LOOK_HEIGHT := 2.22
const SQUARE_ENTRY := Vector2(-950.0, 659.0)
const SQUARE_PARKING := Vector2(-914.0, 684.7)
const SQUARE_VIEW := Vector3(-0.72, 0.0, -0.69)
const PARKING_HEADING := Vector3(0.98, 0.0, 0.20)
const WALK_STOPS := [
	["Maju Dega", Vector2(-953.0, 650.0), "Look up at the stepped temple plinth."],
	["Shiva Parvati Temple", Vector2(-934.0, 634.0), "Find the temple above the brick steps."],
	["Gaddi Baithak", Vector2(-932.0, 649.0), "Look for the white palace façade."],
]

var _driving := false
var _dusk := false
var _wet := false
var _spawn_transform: Transform3D
var _walk_step := 0
var _show_walk := true
var _seasons: SeasonsController
var _festivals: FestivalController
var _temple_facts: TempleFacts
var _sky: ValleySkyController
var _soundscape: SoundscapeController
var _weather_fx: WeatherEffects
var _shrine_life: AmbientShrineLife
var _time_mode := 0   # 0 = Morning Day, 1 = Golden Hour, 2 = Dusk / Evening
var _photo_mode := false
var _base_fog_density := -1.0

func _ready() -> void:
	if GameSettings.spawn_location == "basantapur":
		_place_at(_player, SQUARE_ENTRY, SQUARE_VIEW, 0.06)
		_place_at(_car, SQUARE_PARKING, PARKING_HEADING, 0.5)
	_spawn_transform = _car.global_transform

	_sky = ValleySkyController.new()
	add_child(_sky)
	_weather_fx = WeatherEffects.new()
	add_child(_weather_fx)
	_soundscape = SoundscapeController.new()
	add_child(_soundscape)
	_shrine_life = AmbientShrineLife.new()
	add_child(_shrine_life)
	_shrine_life.setup(Callable(_map, "height_at"))
	_seasons = SeasonsController.new()
	add_child(_seasons)
	_festivals = FestivalController.new()
	add_child(_festivals)
	_festivals.setup(Callable(_map, "height_at"))
	_temple_facts = TempleFacts.new()
	add_child(_temple_facts)

	# Player starts on foot by default unless configured from the main menu.
	if GameSettings.start_in_car:
		_enter_car()
	else:
		_player.active = true
		_car.active = false
		_camera.set_target(_player, FOOT_CAM_DISTANCE, FOOT_CAM_HEIGHT, FOOT_CAM_LOOK_HEIGHT, false)
		_sync_tracked_target(_player)

	_set_time_mode(2 if GameSettings.start_dusk else 0)

	if GameSettings.start_wet:
		_wet = true
		_map.set_wet(true)
	_apply_season_atmosphere()
	if _pause_menu and _pause_menu.has_method("setup_actions"):
		_pause_menu.setup_actions(self, _navigation)

func _sync_tracked_target(node: Node3D) -> void:
	_map.set_tracked(node)
	_minimap.set_tracked(node)
	_navigation.set_tracked(node)
	_pause_menu.set_tracked(node)
	if _temple_facts:
		_temple_facts.set_tracked(node)
	if _soundscape:
		_soundscape.set_tracked(node)
	if _shrine_life:
		_shrine_life.set_tracked(node)

func _process(_delta: float) -> void:
	var near_car := _player.global_position.distance_to(_car.global_position) <= ENTER_RADIUS
	var searching := get_viewport().gui_get_focus_owner() is LineEdit
	if not searching and Input.is_action_just_pressed("interact"):
		if _driving:
			_exit_car()
		elif near_car:
			_enter_car()

	if not searching and Input.is_action_just_pressed("reset_car"):
		_reset_car()

	var position_3d := _car.global_position if _driving else _player.global_position
	var position_2d := Vector2(position_3d.x, position_3d.z)
	if _seasons:
		_seasons.set_anchor(position_2d)
	var in_square := position_2d.distance_to(SQUARE_ENTRY) < 140.0
	var lateral_speed := Vector2(_car.linear_velocity.x, _car.linear_velocity.z).length()
	var time_names := ["MORNING", "GOLDEN HOUR", "DUSK"]
	_hud.update_session(position_2d, _driving, roundi(lateral_speed * 3.6), time_names[_time_mode], _wet,
		"E   Enter car" if near_car and not _driving else "")
	_update_walk(position_2d, in_square and not _driving and _show_walk)

func _update_walk(position_2d: Vector2, visible_walk: bool) -> void:
	var total := WALK_STOPS.size()
	if visible_walk and _walk_step < total:
		var current_stop: Vector2 = WALK_STOPS[_walk_step][1]
		if position_2d.distance_to(current_stop) < 4.5:
			_walk_step += 1
	if visible_walk and _walk_step < total:
		var target: Vector2 = WALK_STOPS[_walk_step][1]
		_hud.update_walk(true, _walk_step, total, WALK_STOPS[_walk_step][0],
			"%d m   •   %s" % [roundi(position_2d.distance_to(target)), WALK_STOPS[_walk_step][2]])
		_minimap.set_waypoint(target)
	else:
		_hud.update_walk(visible_walk, _walk_step, total, "Walk complete", "All three stops visited. Free roam is open.")
		_minimap.set_waypoint(null)

func _unhandled_input(event: InputEvent) -> void:
	if get_viewport().gui_get_focus_owner() is LineEdit:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F6:
			_set_time_mode((_time_mode + 1) % 3)
		elif event.keycode == KEY_F7:
			toggle_wet()
		elif event.keycode == KEY_F8:
			_warp_to_basantapur()
		elif event.keycode == KEY_F9:
			_show_walk = not _show_walk
		elif event.keycode == KEY_F10:
			cycle_season()
		elif event.keycode == KEY_H:
			if _hud and _hud.has_method("toggle_compact"):
				_hud.call("toggle_compact")
		elif event.keycode == KEY_P:
			_toggle_photo_mode()
		elif event.keycode == KEY_N:
			if _soundscape:
				_soundscape.toggle_mute()
		elif event.keycode == KEY_B:
			if _driving and _soundscape:
				_soundscape.play_horn()
		elif event.keycode == KEY_V:
			if _camera and _camera.has_method("toggle_aerial"):
				_camera.call("toggle_aerial")

func _toggle_photo_mode() -> void:
	_photo_mode = not _photo_mode
	_hud.visible = not _photo_mode
	_minimap.visible = not _photo_mode
	_navigation.visible = not _photo_mode
	if _temple_facts:
		_temple_facts.visible = not _photo_mode

func _set_time_mode(mode_idx: int) -> void:
	_time_mode = mode_idx % 3
	_dusk = (_time_mode == 2)
	_map.set_dusk(_dusk or _time_mode == 1)
	if _car and _car.has_method("set_dusk"):
		_car.set_dusk(_dusk or _time_mode == 1)
	var sun: DirectionalLight3D = $Sun
	var environment: Environment = $WorldEnvironment.environment
	var sky: ProceduralSkyMaterial = environment.sky.sky_material
	match _time_mode:
		0: # Daylight aligned with nexperience's Basantapur scene.
			sun.light_energy = 0.88
			sun.light_color = Color(1.0, 0.94, 0.84)
			sun.rotation_degrees = Vector3(-51.6, -52.1, 0)
			environment.ambient_light_energy = 0.48
			environment.fog_light_color = Color(0.66, 0.75, 0.82)
			environment.fog_aerial_perspective = 0.28
			sky.sky_top_color = Color(0.23, 0.48, 0.66)
			sky.sky_horizon_color = Color(0.68, 0.76, 0.81)
		1: # Warm golden hour shadows
			sun.light_energy = 1.18
			sun.light_color = Color(1.0, 0.74, 0.48)
			sun.rotation_degrees = Vector3(-19, 68, 0)
			environment.ambient_light_energy = 0.52
			environment.fog_light_color = Color(0.87, 0.73, 0.58)
			environment.fog_aerial_perspective = 0.36
			sky.sky_top_color = Color(0.28, 0.42, 0.62)
			sky.sky_horizon_color = Color(0.95, 0.74, 0.55)
		2: # Blue-hour dusk with glowing temple diyo lamps & windows
			sun.light_energy = 0.65
			sun.light_color = Color(0.96, 0.60, 0.44)
			sun.rotation_degrees = Vector3(-11, 78, 0)
			environment.ambient_light_energy = 0.38
			environment.fog_light_color = Color(0.52, 0.44, 0.49)
			environment.fog_aerial_perspective = 0.42
			sky.sky_top_color = Color(0.11, 0.17, 0.31)
			sky.sky_horizon_color = Color(0.84, 0.55, 0.42)
	_apply_season_atmosphere()

func _set_dusk(enabled: bool) -> void:
	_set_time_mode(2 if enabled else 0)

func toggle_dusk() -> void:
	_set_dusk(not _dusk)

func toggle_wet() -> void:
	_wet = not _wet
	_map.set_wet(_wet)
	_apply_season_atmosphere()

func cycle_season() -> String:
	if _seasons == null:
		return "Autumn"
	var s := _seasons.cycle_season()
	if s == SeasonsController.Season.MONSOON:
		_wet = true
		_map.set_wet(true)
	elif _wet and s == SeasonsController.Season.AUTUMN:
		_wet = false
		_map.set_wet(false)
	_apply_season_atmosphere()
	return _seasons.season_name()

func cycle_festival() -> String:
	if _festivals == null:
		return "None"
	var nxt := ((int(_festivals.active_festival) + 1) % 3) as FestivalController.Festival
	_festivals.set_festival(nxt)
	return _festivals.festival_name()

func get_season_name() -> String:
	return _seasons.season_name() if _seasons else "Autumn (Dashain Kites)"

func get_festival_name() -> String:
	return _festivals.festival_name() if _festivals else "None"

func _apply_season_atmosphere() -> void:
	if _seasons:
		_seasons.set_atmosphere(_dusk, _wet)
	if _weather_fx:
		_weather_fx.set_rain(_wet)
	if _player and _player.has_method("set_wet"):
		_player.set_wet(_wet)
	if _soundscape:
		_soundscape.set_atmosphere(_dusk, _wet)
	if _shrine_life:
		_shrine_life.set_dusk(_dusk or _time_mode == 1)
	if _sky:
		var sidx := int(_seasons.current_season) if _seasons else 0
		_sky.set_atmosphere(_dusk, _wet, sidx)
	var env := ($WorldEnvironment as WorldEnvironment).environment
	if env:
		if _base_fog_density < 0.0:
			_base_fog_density = env.fog_density
		var winter := (_seasons != null and _seasons.current_season == SeasonsController.Season.WINTER)
		env.fog_density = _base_fog_density * (2.6 if winter else (1.5 if _wet else 1.0))

func warp_to(bx: float, bz: float) -> void:
	var pt := Vector2(bx, bz)
	_map.prepare_spawn(pt)
	if _driving:
		_place_at(_car, pt, Vector3.FORWARD, 0.5)
		_camera.set_target(_car, CAR_CAM_DISTANCE, CAR_CAM_HEIGHT, CAR_CAM_LOOK_HEIGHT)
	else:
		_place_at(_player, pt, Vector3.FORWARD, 0.1)
		_camera.set_target(_player, FOOT_CAM_DISTANCE, FOOT_CAM_HEIGHT, FOOT_CAM_LOOK_HEIGHT, false)

func _warp_to_basantapur() -> void:
	_map.prepare_spawn(SQUARE_ENTRY)
	if _driving:
		_place_at(_car, SQUARE_PARKING, PARKING_HEADING, 0.5)
		_camera.set_target(_car, CAR_CAM_DISTANCE, CAR_CAM_HEIGHT, CAR_CAM_LOOK_HEIGHT)
	else:
		_place_at(_player, SQUARE_ENTRY, SQUARE_VIEW, 0.06)
		_camera.set_target(_player, FOOT_CAM_DISTANCE, FOOT_CAM_HEIGHT, FOOT_CAM_LOOK_HEIGHT, false)

func _place_at(target: Node3D, point: Vector2, direction: Vector3, lift: float) -> void:
	var origin := Vector3(point.x, float(_map.height_at(point.x, point.y)) + lift, point.y)
	target.global_transform = Transform3D(Basis.looking_at(direction), origin)
	if target is CharacterBody3D:
		target.velocity = Vector3.ZERO
	elif target is VehicleBody3D:
		target.linear_velocity = Vector3.ZERO
		target.angular_velocity = Vector3.ZERO

func _enter_car() -> void:
	_driving = true
	_player.active = false
	_car.active = true
	_car.linear_velocity = Vector3.ZERO
	_car.angular_velocity = Vector3.ZERO
	_camera.set_target(_car, CAR_CAM_DISTANCE, CAR_CAM_HEIGHT, CAR_CAM_LOOK_HEIGHT)
	_sync_tracked_target(_car)

func _exit_car() -> void:
	_driving = false
	_car.active = false
	_car.linear_velocity = Vector3.ZERO
	_car.angular_velocity = Vector3.ZERO

	# Flatten the car's basis (it may be tilted on a slope/suspension) so the
	# player doesn't pop out standing at an angle.
	var car_fwd := -_car.global_transform.basis.z
	car_fwd.y = 0.0
	car_fwd = car_fwd.normalized() if car_fwd.length_squared() > 0.0001 else Vector3.FORWARD
	var z_axis := -car_fwd
	var x_axis := Vector3.UP.cross(z_axis).normalized()
	var flat_basis := Basis(x_axis, Vector3.UP, z_axis)

	var exit_pos := _pick_exit_pos(x_axis, z_axis)

	_player.velocity = Vector3.ZERO
	_player.global_transform = Transform3D(flat_basis, exit_pos)
	_player.active = true

	_camera.set_target(_player, FOOT_CAM_DISTANCE, FOOT_CAM_HEIGHT, FOOT_CAM_LOOK_HEIGHT, false)
	_sync_tracked_target(_player)

## Tries left, right, and rear offsets around the car so exiting next to a
## building wall doesn't trap the player inside geometry.
func _pick_exit_pos(x_axis: Vector3, z_axis: Vector3) -> Vector3:
	var space := get_world_3d().direct_space_state
	var origin := _car.global_position + Vector3.UP * 0.9
	var offsets: Array[Vector3] = [
		x_axis * EXIT_SIDE_OFFSET,
		-x_axis * EXIT_SIDE_OFFSET,
		z_axis * 3.0,
		-z_axis * 3.0,
	]
	for off in offsets:
		var candidate: Vector3 = _car.global_position + off
		var q := PhysicsRayQueryParameters3D.create(origin, candidate + Vector3.UP * 0.9, 1, [_car.get_rid()])
		if space.intersect_ray(q).is_empty():
			candidate.y = float(_map.height_at(candidate.x, candidate.z))
			return candidate
	var fallback: Vector3 = _car.global_position + offsets[0]
	fallback.y = float(_map.height_at(fallback.x, fallback.z))
	return fallback

func _reset_car() -> void:
	_car.global_transform = _spawn_transform
	_car.linear_velocity = Vector3.ZERO
	_car.angular_velocity = Vector3.ZERO
	if _driving:
		_camera.set_target(_car, CAR_CAM_DISTANCE, CAR_CAM_HEIGHT, CAR_CAM_LOOK_HEIGHT)
