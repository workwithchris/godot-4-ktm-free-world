extends CanvasLayer

const HUD := preload("res://scripts/valley_hud.gd")
## Search real Kathmandu places (res://data/places.json). Selecting one drops a
## beacon at that location and shows a HUD arrow + distance pointing toward it.

@export var car_path: NodePath
@export var world_root_path: NodePath  ## a Node3D to parent the beacon & route under
@export var map_path: NodePath
@export var places_path := "res://data/places.json"

var _car: Node3D
var _world: Node3D
var _map: Node
var _places: Array = []
var _dest = null            # Vector2(x, z) or null
var _dest_name := ""
var _beacon: MeshInstance3D
var _route_mesh: MeshInstance3D
var _router := RoadRouter.new()
var _route: PackedVector2Array = PackedVector2Array()
var _route_idx := 0
var _recalc_timer := 0.0

# Guided Heritage Tour stops across the 5 Kathmandu Valley hubs
const TOUR_STOPS := [
	{"name": "Bishal Bazaar / New Road", "x": -686.3, "z": 707.2},
	{"name": "Basantapur Durbar Square", "x": -916.0, "z": 642.0},
	{"name": "Dharahara Tower", "x": -377.4, "z": 1039.2},
	{"name": "Ranipokhari / Ghantaghar", "x": -22.0, "z": 250.0},
	{"name": "Swayambhunath Stupa", "x": -2523.9, "z": -548.8},
	{"name": "Pashupatinath Temple", "x": 3217.8, "z": -50.1},
	{"name": "Boudhanath Stupa", "x": 4533.4, "z": -1280.2},
	{"name": "Patan Durbar Square", "x": 906.7, "z": 4024.2},
]
var _tour_active := false
var _tour_idx := 0
var _tour_time := 0.0

var _search: LineEdit
var _results: VBoxContainer
var _arrow: Label
var _nav_label: Label
var _clear_btn: Button
var _tour_btn: Button
var _chime_player: AudioStreamPlayer

func set_tracked(node: Node3D) -> void:
	_car = node

func _ready() -> void:
	_car = get_node_or_null(car_path)
	_world = get_node_or_null(world_root_path)
	_map = get_node_or_null(map_path)
	if _map == null and _world:
		_map = _world.get_node_or_null("Map")
	var f := FileAccess.open(places_path, FileAccess.READ)
	if f:
		var d = JSON.parse_string(f.get_as_text())
		if d is Dictionary:
			_places = d.get("places", [])
		f.close()
	_build_ui()
	_init_chime()

func _init_chime() -> void:
	const CHIME_PATH := "res://assets/audio/chime.wav"
	if not ResourceLoader.exists(CHIME_PATH):
		return
	var stream := load(CHIME_PATH) as AudioStream
	if stream:
		_chime_player = AudioStreamPlayer.new()
		_chime_player.stream = stream
		_chime_player.volume_db = -6.0
		add_child(_chime_player)

func _build_ui() -> void:
	var top_box := Control.new()
	top_box.set_anchors_preset(Control.PRESET_CENTER_TOP)
	top_box.offset_left = -265.0
	top_box.offset_right = 265.0
	top_box.offset_top = 24.0
	top_box.offset_bottom = 260.0
	top_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(top_box)

	_search = LineEdit.new()
	_search.placeholder_text = "TAB   Search Kathmandu"
	_search.size = Vector2(280, 38)
	_search.position = Vector2(36, 0)
	_search.visible = false
	_search.add_theme_font_override("font", HUD.UI)
	_search.add_theme_font_size_override("font_size", 15)
	_search.add_theme_color_override("font_color", HUD.PAPER)
	_search.add_theme_color_override("font_placeholder_color", HUD.MUTED)
	_search.add_theme_stylebox_override("normal", HUD.panel_style())
	_search.clear_button_enabled = true
	_search.text_changed.connect(_on_text_changed)
	top_box.add_child(_search)

	_results = VBoxContainer.new()
	_results.position = Vector2(36, 42)
	_results.custom_minimum_size = Vector2(280, 0)
	top_box.add_child(_results)

	_nav_label = Label.new()
	_nav_label.add_theme_font_size_override("font_size", 20)
	_nav_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_nav_label.size = Vector2(530, 48)
	_nav_label.position = Vector2(0, 48)
	_nav_label.visible = false
	top_box.add_child(_nav_label)

	_clear_btn = Button.new()
	_clear_btn.text = "✕ Clear"
	_clear_btn.size = Vector2(72, 28)
	_clear_btn.position = Vector2(454, 5)
	_clear_btn.visible = false
	_clear_btn.pressed.connect(_clear_dest)
	top_box.add_child(_clear_btn)

	_tour_btn = Button.new()
	_tour_btn.text = "Heritage Tour"
	_tour_btn.size = Vector2(124, 28)
	_tour_btn.position = Vector2(324, 5)
	_tour_btn.visible = false
	_tour_btn.pressed.connect(_toggle_tour)
	top_box.add_child(_tour_btn)

	_arrow = Label.new()
	_arrow.text = "▲"
	_arrow.add_theme_font_size_override("font_size", 56)
	_arrow.add_theme_color_override("font_color", Color(1.0, 0.85, 0.2))
	_arrow.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_arrow.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_arrow.size = Vector2(80, 72)
	_arrow.pivot_offset = Vector2(40, 36)
	_arrow.position = Vector2(225, 100)
	_arrow.visible = false
	top_box.add_child(_arrow)

func _unhandled_input(event: InputEvent) -> void:
	if get_tree().paused:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_TAB or event.keycode == KEY_SLASH:
			if _search.has_focus():
				_close_search()
			else:
				_search.visible = true
				_tour_btn.visible = true
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
				_search.grab_focus()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_ESCAPE and _search.has_focus():
			_close_search()
			get_viewport().set_input_as_handled()

func _close_search() -> void:
	for c in _results.get_children():
		c.queue_free()
	_search.release_focus()
	_search.visible = false
	_tour_btn.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _clear_dest() -> void:
	_tour_active = false
	_tour_btn.text = "Heritage Tour"
	_dest = null
	_dest_name = ""
	_route = PackedVector2Array()
	if _beacon:
		_beacon.queue_free()
		_beacon = null
	if _route_mesh:
		_route_mesh.queue_free()
		_route_mesh = null
	_arrow.visible = false
	_nav_label.visible = false
	_clear_btn.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func set_destination_point(x: float, z: float, label: String) -> void:
	_dest = Vector2(x, z)
	_dest_name = label
	_place_beacon(x, z)
	_compute_route()
	_clear_btn.visible = true

func _toggle_tour() -> void:
	if _tour_active:
		_clear_dest()
		return
	_tour_active = true
	_tour_idx = 0
	_tour_time = 0.0
	_tour_btn.text = "Stop Tour"
	var stop: Dictionary = TOUR_STOPS[_tour_idx]
	set_destination_point(float(stop["x"]), float(stop["z"]), "Tour 1/%d: %s" % [TOUR_STOPS.size(), stop["name"]])
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _on_text_changed(text: String) -> void:
	for c in _results.get_children():
		c.queue_free()
	var q := text.strip_edges().to_lower()
	if q.length() < 2 or _car == null:
		return
	var cx := _car.global_position.x
	var cz := _car.global_position.z
	var matches: Array = []
	for p in _places:
		if String(p["n"]).to_lower().contains(q):
			matches.append(p)
	matches.sort_custom(func(a, b): return _d2(a, cx, cz) < _d2(b, cx, cz))
	for i in range(mini(8, matches.size())):
		var p = matches[i]
		var btn := Button.new()
		btn.text = "%s   —   %s" % [p["n"], _fmt(sqrt(_d2(p, cx, cz)))]
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.pressed.connect(_set_dest.bind(p))
		_results.add_child(btn)

func _set_dest(p: Dictionary) -> void:
	_tour_active = false
	_tour_btn.text = "Heritage Tour"
	set_destination_point(float(p["x"]), float(p["z"]), String(p["n"]))
	_search.text = ""
	_close_search()

func _compute_route() -> void:
	if _dest == null or _car == null:
		return
	var start := Vector2(_car.global_position.x, _car.global_position.z)
	_route = _router.find_route(start, _dest)
	_route_idx = 0
	_build_route_ribbon()

func _build_route_ribbon() -> void:
	if _route_mesh:
		_route_mesh.queue_free()
		_route_mesh = null
	if _world == null or _route.size() < 2:
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hw := 0.85
	for i in range(_route.size() - 1):
		var a := _route[i]
		var b := _route[i + 1]
		var dir := b - a
		if dir.length_squared() < 0.01:
			continue
		var side := Vector2(-dir.y, dir.x).normalized() * hw
		var ya := (_get_h(a.x, a.y)) + 0.25
		var yb := (_get_h(b.x, b.y)) + 0.25
		var v0 := Vector3(a.x + side.x, ya, a.y + side.y)
		var v1 := Vector3(a.x - side.x, ya, a.y - side.y)
		var v2 := Vector3(b.x - side.x, yb, b.y - side.y)
		var v3 := Vector3(b.x + side.x, yb, b.y + side.y)
		st.add_vertex(v0); st.add_vertex(v1); st.add_vertex(v2)
		st.add_vertex(v0); st.add_vertex(v2); st.add_vertex(v3)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.2, 0.82, 1.0, 0.78)
	mat.emission_enabled = true
	mat.emission = Color(0.15, 0.75, 1.0)
	mat.emission_energy_multiplier = 1.6
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	st.set_material(mat)
	st.generate_normals()
	_route_mesh = MeshInstance3D.new()
	_route_mesh.name = "NavRouteRibbon"
	_route_mesh.mesh = st.commit()
	_world.add_child(_route_mesh)

func _get_h(x: float, z: float) -> float:
	if _map and _map.has_method("height_at"):
		return float(_map.call("height_at", x, z))
	return 0.0

func _place_beacon(x: float, z: float) -> void:
	if _beacon:
		_beacon.queue_free()
	if _world == null:
		return
	var mesh := CylinderMesh.new()
	mesh.top_radius = 4.0
	mesh.bottom_radius = 4.0
	mesh.height = 500.0
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.85, 0.2, 0.45)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.8, 0.1)
	mat.emission_energy_multiplier = 3.0
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.material = mat
	_beacon = MeshInstance3D.new()
	_beacon.mesh = mesh
	_beacon.position = Vector3(x, 240.0, z)
	_world.add_child(_beacon)

func _process(delta: float) -> void:
	if _tour_active:
		_tour_time += delta
	if _dest == null or _car == null:
		return
	var dest: Vector2 = _dest
	var cp := _car.global_position
	var pos2 := Vector2(cp.x, cp.z)
	var dist := (dest - pos2).length()

	# Advance along A* waypoints toward the next street turn.
	while _route_idx < _route.size() - 1 and pos2.distance_to(_route[_route_idx]) < 14.0:
		_route_idx += 1
	_recalc_timer -= delta
	if _recalc_timer <= 0.0:
		_recalc_timer = 4.0
		if _route.is_empty() or pos2.distance_to(_route[_route_idx]) > 60.0:
			_compute_route()

	var steer_target := _route[_route_idx] if _route_idx < _route.size() else dest
	var to := steer_target - pos2
	if to.length_squared() < 1.0:
		to = dest - pos2
	var fwd := -_car.global_transform.basis.z
	var right := _car.global_transform.basis.x
	var fwd2 := Vector2(fwd.x, fwd.z).normalized()
	var right2 := Vector2(right.x, right.z).normalized()
	var dir := to.normalized()
	var bearing := atan2(dir.dot(right2), dir.dot(fwd2))
	_arrow.rotation = bearing
	_arrow.visible = true
	_nav_label.visible = true
	if dist < 28.0:
		if _chime_player and not _chime_player.playing:
			_chime_player.play()
		if _tour_active:
			_tour_idx += 1
			if _tour_idx >= TOUR_STOPS.size():
				_nav_label.text = "Tour Complete! (%.1fs)" % _tour_time
				_arrow.visible = false
				_tour_active = false
				_tour_btn.text = "Heritage Tour"
			else:
				var nxt: Dictionary = TOUR_STOPS[_tour_idx]
				set_destination_point(float(nxt["x"]), float(nxt["z"]), "Tour %d/%d: %s" % [_tour_idx + 1, TOUR_STOPS.size(), nxt["name"]])
		else:
			_nav_label.text = "Arrived at %s" % _dest_name
			_arrow.visible = false
	else:
		var suffix := "  (%.0fs)" % _tour_time if _tour_active else ""
		_nav_label.text = "%s\n%s%s" % [_dest_name, _fmt(dist), suffix]

func _d2(p: Dictionary, cx: float, cz: float) -> float:
	var dx := float(p["x"]) - cx
	var dz := float(p["z"]) - cz
	return dx * dx + dz * dz

func _fmt(d: float) -> String:
	if d >= 1000.0:
		return "%.1f km" % (d / 1000.0)
	return "%d m" % int(d)
