extends CanvasLayer
## Escape toggles a pause overlay: Resume, a full-screen map, back to the
## main menu, or quit. process_mode = ALWAYS so this node keeps handling
## input (and the map keeps rendering) while get_tree().paused freezes
## everything else.

## Whichever entity (player or car) the full map centers on -- kept in sync
## by main.gd via set_tracked() the same way the chase camera and world
## streaming are.
@export var tracked_path: NodePath
## Kept within the map's load_radius (world streams in ~900m around the
## tracked entity) so the full map shows loaded streets/buildings instead of
## bare unstreamed terrain past that range.
@export var map_meters_across := 1600.0

@onready var _menu_panel: Control = %MenuPanel
@onready var _map_panel: Control = %MapPanel
@onready var _map_texture_rect: TextureRect = %MapTextureRect
@onready var _map_marker: Label = %MapMarker

var _tracked: Node3D
var _open := false
var _showing_map := false
var _map_viewport: SubViewport
var _map_camera: Camera3D
var _main: Node
var _nav: Node
var _season_btn: Button
var _festival_btn: Button

const HUB_DESTS := [
	{"label": "Bishal Bazaar", "x": -686.3, "z": 707.2},
	{"label": "Basantapur", "x": -916.0, "z": 642.0},
	{"label": "Boudhanath", "x": 4533.4, "z": -1280.2},
	{"label": "Swayambhu", "x": -2523.9, "z": -548.8},
	{"label": "Pashupati", "x": 3217.8, "z": -50.1},
	{"label": "Patan", "x": 906.7, "z": 4024.2},
]

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false

	_tracked = get_node_or_null(tracked_path)

	_map_viewport = SubViewport.new()
	_map_viewport.size = Vector2i(1024, 1024)
	_map_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_map_viewport.world_3d = get_viewport().world_3d
	add_child(_map_viewport)

	_map_camera = Camera3D.new()
	_map_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_map_camera.size = map_meters_across
	_map_camera.near = 10.0
	_map_camera.far = 2000.0
	_map_camera.rotation_degrees = Vector3(-90, 0, 0)
	_map_viewport.add_child(_map_camera)
	_map_texture_rect.texture = _map_viewport.get_texture()

	%ResumeButton.pressed.connect(_close)
	%MapButton.pressed.connect(_show_map)
	%MapBackButton.pressed.connect(_show_menu)
	%MainMenuButton.pressed.connect(_to_main_menu)
	%QuitButton.pressed.connect(_quit)

	_map_texture_rect.mouse_filter = Control.MOUSE_FILTER_STOP
	_map_texture_rect.gui_input.connect(_on_map_gui_input)
	_build_extra_controls()

func setup_actions(main_node: Node, nav_node: Node) -> void:
	_main = main_node
	_nav = nav_node
	_sync_mode_buttons()

func _sync_mode_buttons() -> void:
	if _main == null:
		return
	if _season_btn and _main.has_method("get_season_name"):
		_season_btn.text = "Season (F10): %s" % String(_main.call("get_season_name"))
	if _festival_btn and _main.has_method("get_festival_name"):
		_festival_btn.text = "Festival: %s" % String(_main.call("get_festival_name"))

func _build_extra_controls() -> void:
	var vbox := %MenuPanel.get_node_or_null("Center/Panel/VBox") as VBoxContainer
	if vbox == null:
		return
	var lbl := Label.new()
	lbl.text = "FAST TRAVEL & ATMOSPHERE"
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.add_theme_color_override("font_color", Color(0.85, 0.80, 0.72, 0.7))
	vbox.add_child(lbl)

	var grid := GridContainer.new()
	grid.columns = 3
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	vbox.add_child(grid)
	for h in HUB_DESTS:
		var btn := Button.new()
		btn.text = String(h["label"])
		btn.custom_minimum_size = Vector2(100, 32)
		btn.pressed.connect(_on_fast_travel.bind(float(h["x"]), float(h["z"])))
		grid.add_child(btn)

	var atmo := HBoxContainer.new()
	atmo.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	vbox.add_child(atmo)
	var dusk_btn := Button.new()
	dusk_btn.text = "Toggle Dusk (F6)"
	dusk_btn.pressed.connect(func():
		if _main and _main.has_method("toggle_dusk"):
			_main.call("toggle_dusk"))
	atmo.add_child(dusk_btn)
	var wet_btn := Button.new()
	wet_btn.text = "Toggle Rain (F7)"
	wet_btn.pressed.connect(func():
		if _main and _main.has_method("toggle_wet"):
			_main.call("toggle_wet"))
	atmo.add_child(wet_btn)

	var culture := HBoxContainer.new()
	culture.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	vbox.add_child(culture)
	_season_btn = Button.new()
	_season_btn.text = "Season (F10): Autumn"
	_season_btn.pressed.connect(func():
		if _main and _main.has_method("cycle_season"):
			_main.call("cycle_season")
			_sync_mode_buttons())
	culture.add_child(_season_btn)
	_festival_btn = Button.new()
	_festival_btn.text = "Festival: None"
	_festival_btn.pressed.connect(func():
		if _main and _main.has_method("cycle_festival"):
			_main.call("cycle_festival")
			_sync_mode_buttons())
	culture.add_child(_festival_btn)

func _on_fast_travel(x: float, z: float) -> void:
	if _main and _main.has_method("warp_to"):
		_main.call("warp_to", x, z)
	_close()

func _on_map_gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton):
		return
	var mb := event as InputEventMouseButton
	if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed and _tracked and _nav and _nav.has_method("set_destination_point"):
		var sz := _map_texture_rect.size
		if sz.x <= 1.0 or sz.y <= 1.0:
			return
		var u := (mb.position.x / sz.x) - 0.5
		var v := (mb.position.y / sz.y) - 0.5
		var wx := _tracked.global_position.x + u * map_meters_across
		var wz := _tracked.global_position.z + v * map_meters_across
		_nav.call("set_destination_point", wx, wz, "Map Pin")
		_close()

## Called by main.gd whenever control switches between the on-foot player and
## the car, so the full map keeps centering on whichever one is active.
func set_tracked(node: Node3D) -> void:
	_tracked = node

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		if not _open:
			_open_pause()
		elif _showing_map:
			_show_menu()
		else:
			_close()
		get_viewport().set_input_as_handled()

func _open_pause() -> void:
	_open = true
	visible = true
	_sync_mode_buttons()
	_show_menu()
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _close() -> void:
	_open = false
	_showing_map = false
	_map_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	visible = false
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _show_map() -> void:
	_showing_map = true
	_menu_panel.visible = false
	_map_panel.visible = true
	_map_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS

func _show_menu() -> void:
	_showing_map = false
	_map_panel.visible = false
	_menu_panel.visible = true
	_map_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED

func _to_main_menu() -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")

func _quit() -> void:
	get_tree().quit()

func _process(_delta: float) -> void:
	if not (_open and _showing_map) or _tracked == null:
		return
	var p := _tracked.global_position
	# Ortho projection means camera height doesn't change the zoom, only how
	# much atmospheric fog the view has to look through -- stay low like the
	# corner minimap does, or the haze washes the whole map out to a blur.
	_map_camera.global_position = Vector3(p.x, p.y + 600.0, p.z)
	var fwd := -_tracked.global_transform.basis.z
	_map_marker.rotation = atan2(fwd.x, -fwd.z)
