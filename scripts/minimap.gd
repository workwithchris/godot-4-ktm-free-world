extends CanvasLayer
## A live top-down minimap: an orthographic camera renders the real city into a
## SubViewport shown in the corner, with a rotating car marker at the centre.

const HUD := preload("res://scripts/valley_hud.gd")

@export var car_path: NodePath
@export var map_size := 184
@export var meters_across := 215.0

var _car: Node3D
var _vehicle: Node3D
var _cam: Camera3D
var _marker: Label
var _waypoint: Label
var _parking: Label
var _destination: Variant

func set_waypoint(point: Variant) -> void:
	_destination = point

func set_tracked(node: Node3D) -> void:
	_car = node

func _ready() -> void:
	_car = get_node_or_null(car_path)
	_vehicle = _car

	var sv := SubViewport.new()
	sv.size = Vector2i(map_size, map_size)
	sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	sv.world_3d = get_viewport().world_3d  # share the main scene
	sv.transparent_bg = false
	add_child(sv)

	_cam = Camera3D.new()
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_cam.size = meters_across
	_cam.near = 0.5
	_cam.far = 2000.0
	var map_environment := Environment.new()
	map_environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	map_environment.ambient_light_color = Color(0.93, 0.92, 0.86)
	map_environment.ambient_light_energy = 0.7
	map_environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	map_environment.adjustment_enabled = true
	map_environment.adjustment_saturation = 0.57
	_cam.environment = map_environment
	_cam.rotation_degrees = Vector3(-90, 0, 0)  # look straight down (north-up)
	sv.add_child(_cam)

	var margin := 24.0
	var frame := Panel.new()
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_theme_stylebox_override("panel", HUD.panel_style())
	frame.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	frame.offset_left = -(map_size + margin + 12.0)
	frame.offset_top = -(map_size + margin + 34.0)
	frame.offset_right = -margin
	frame.offset_bottom = -margin
	add_child(frame)

	var tr := TextureRect.new()
	tr.texture = sv.get_texture()
	tr.set_anchors_preset(Control.PRESET_FULL_RECT)
	tr.offset_left = 6.0
	tr.offset_top = 28.0
	tr.offset_right = -6.0
	tr.offset_bottom = -6.0
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(tr)

	var label := Label.new()
	label.text = "NEIGHBORHOOD     N ↑"
	label.add_theme_font_size_override("font_size", 12)
	label.add_theme_font_override("font", HUD.UI)
	label.add_theme_color_override("font_color", HUD.BRASS)
	label.position = Vector2(10, 6)
	frame.add_child(label)

	_marker = _map_symbol("▲", HUD.PAPER)
	_parking = _map_symbol("■", Color(0.86, 0.50, 0.31))
	tr.add_child(_parking)
	tr.add_child(_marker)
	_marker.position = Vector2.ONE * (map_size * 0.5 - 12.0)
	_waypoint = _map_symbol("◆", HUD.BRASS)
	tr.add_child(_waypoint)
	_waypoint.hide()

func _map_symbol(symbol: String, color: Color) -> Label:
	var label := Label.new()
	label.text = symbol
	label.add_theme_font_size_override("font_size", 17)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", HUD.INK)
	label.add_theme_constant_override("outline_size", 5)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.size = Vector2(24, 24)
	label.pivot_offset = Vector2(12, 12)
	return label

func _process(_delta: float) -> void:
	if _car == null:
		return
	var p := _car.global_position
	_cam.global_position = Vector3(p.x, p.y + 400.0, p.z)
	# North-up map: rotate the car marker to match heading.
	var fwd := -_car.global_transform.basis.z
	_marker.rotation = atan2(fwd.x, -fwd.z)
	var units := map_size / meters_across
	_parking.hide()
	if _vehicle != null and _vehicle != _car:
		var parked := _vehicle.global_position
		var parked_offset := Vector2(parked.x - p.x, parked.z - p.z) * units
		_parking.position = _marker.position + parked_offset
		_parking.visible = maxf(absf(parked_offset.x), absf(parked_offset.y)) < map_size * 0.5 - 10.0
	_waypoint.visible = _destination is Vector2
	if _waypoint.visible:
		var offset: Vector2 = (_destination - Vector2(p.x, p.z)) * units
		var edge := map_size * 0.5 - 10.0
		_waypoint.position = _marker.position + offset.clamp(Vector2.ONE * -edge, Vector2.ONE * edge)
