extends Node3D
## Streams the whole Kathmandu Valley in around the car. A single global
## terrain (+ ocean/skirt) is built once from data/terrain.json; buildings,
## roads, trees, greens, NPCs and traffic are loaded/unloaded per ~1km chunk
## (data/chunks/{cx}_{cz}.json) as the car moves, off the main thread, so the
## whole valley never has to exist in memory or as one mesh at once.
## Beyond the fetched valley data, a terrain skirt slopes down to a flat ocean
## plane so the map never shows a visible edge.

@export var manifest_path := "res://data/manifest.json"
@export var car_path: NodePath
@export var player_path: NodePath
@export var camera_path: NodePath
## Vertical exaggeration for the terrain (1.0 = true-to-life).
@export var height_scale := 1.0
## Pedestrian NPC scene spawned along roads.
@export var npc_scene: PackedScene
## Traffic vehicle scene spawned driving along roads.
@export var traffic_scene: PackedScene

## Streaming tuning.
@export var load_radius := 900.0
@export var unload_radius := 1400.0
@export var stream_interval := 0.5
## Road widths come from OSM and vary a lot (many minor streets have no width
## tag and fall back to a thin default). Clamp every drivable road up to this
## minimum so streets read as consistent, proper roads instead of thin slivers.
@export var road_min_width := 4.8
## Max async chunks attached to the tree per frame. Attaching builds meshes,
## collision, NPCs and traffic on the main thread, so a burst of loads finishing
## together can hitch; draining a few per frame keeps streaming smooth.
@export var max_chunk_attaches_per_frame := 1
@export var npcs_per_chunk := 12
@export var traffic_per_chunk := 6
## Fraction of compact-footprint buildings rebuilt in old-Kathmandu Newar style:
## dark-brick walls under tiered, overhanging tiled pagoda roofs instead of the
## flat concrete roof + parapet. 0 = all modern, 1 = every eligible building.
@export_range(0.0, 1.0) var pagoda_fraction := 0.56

## Ocean / terrain-skirt tuning.
@export var ocean_extent := 40000.0
@export var skirt_falloff := 1500.0
@export var sea_level_offset := -6.0

const BUILDING_SHADER := preload("res://shaders/building.gdshader")
const ROAD_SHADER := preload("res://shaders/road.gdshader")
const OCEAN_SHADER := preload("res://shaders/ocean.gdshader")
const GREENS_SHADER := preload("res://shaders/greens.gdshader")
const WATERWAY_SHADER := preload("res://shaders/waterway.gdshader")
const TERRAIN_SHADER := preload("res://shaders/terrain.gdshader")

## Real building asset scattered in as a landmark prop on a random eligible
## footprint per chunk (not a full replacement for the procedural city --
## this is a fixed model, so it can't deform to arbitrary OSM footprints).
## It's a placeholder ("Futuristic Building" by 3DHaupt, CC-BY-NC) standing in
## until the intended old-town-style models are swapped in.
const PROP_BUILDING_SCENE := preload("res://assets/building.glb")
## Rough guess at the source model's native footprint/height in metres --
## no display access to eyeball this, so tune by looking at it in-editor.
const PROP_NATIVE_SIZE := Vector3(10.0, 15.0, 10.0)
## Fraction of chunks (with an eligible building) that get the prop, so
## concurrently-loaded instances stay bounded regardless of map size.
const PROP_CHANCE := 0.0

# Authentic Kathmandu / Basantapur Newar & urban palette (warm earth,
# terracotta brick, sandstone, weathered concrete and lime plaster) plus the
# pastel painted facades common around New Road / Bishal Bazar.
const PALETTE := [
	Color(0.667, 0.537, 0.463),  # #aa8976 warm earth brick
	Color(0.753, 0.706, 0.627),  # #c0b4a0 sandstone plaster
	Color(0.584, 0.459, 0.388),  # #957563 weathered terracotta
	Color(0.722, 0.706, 0.647),  # #b8b4a5 warm concrete
	Color(0.725, 0.655, 0.584),  # #b9a795 clay plaster
	Color(0.667, 0.663, 0.608),  # #aaa99b stone grey
	Color(0.745, 0.714, 0.647),  # #beb6a5 pale ochre plaster
	Color(0.667, 0.580, 0.486),  # #aa947c warm mud-brick
	Color(0.640, 0.400, 0.300),  # #a3664c fired brick red
	Color(0.560, 0.510, 0.380),  # #8f8261 olive ochre
	Color(0.620, 0.440, 0.360),  # burnt terracotta
	Color(0.675, 0.620, 0.545),  # warm lime wash
	Color(0.565, 0.545, 0.505),  # weathered cement
	Color(0.520, 0.480, 0.400),  # khaki plaster
]
const ROOF_PALETTE := [
	Color(0.608, 0.592, 0.557),  # #9b978e
	Color(0.529, 0.541, 0.525),  # #878a86
	Color(0.667, 0.639, 0.596),  # #aaa398
	Color(0.569, 0.553, 0.514),  # #918d83
	Color(0.659, 0.600, 0.533),  # #a89988
	Color(0.616, 0.506, 0.447),  # #9d8172
]

var _chunk_size := 1000.0
## Whichever entity the world streams/spawns around -- the on-foot player by
## default, or the car while the player is driving it (see main.gd).
var _tracked: Node3D

# Terrain (global, shared, read-only once built -- safe to read from worker threads).
var _nx := 0
var _nz := 0
var _minx := 0.0
var _maxx := 0.0
var _minz := 0.0
var _maxz := 0.0
var _h := PackedFloat32Array()
var _hmax := 1.0

# Shared procedural textures/meshes/materials, built once so per-chunk loads don't redo the work.
var _window_tex: ImageTexture
var _asphalt_tex: ImageTexture
var _tree_mesh_res: ArrayMesh
var _tank_mesh_res: Mesh
var _rebar_mesh_res: ArrayMesh
var _wall_mat: ShaderMaterial
var _roof_mat: StandardMaterial3D
var _curb_mat: StandardMaterial3D
var _road_mat: ShaderMaterial
var _mark_mat: StandardMaterial3D
var _footpath_mat: StandardMaterial3D
var _green_mat: ShaderMaterial
var _waterway_mat: ShaderMaterial
var _waterways: Dictionary = {}

# Streaming state.
var _loaded: Dictionary = {}    # Vector2i -> Node3D chunk container
var _pending: Dictionary = {}   # Vector2i -> true (in-flight async load)
var _ready_queue: Array = []    # [[coord, built], ...] finished async chunks awaiting attach
var _stream_timer := 0.0
var _basantapur: BasantapurBuilder
var _hubs: HeritageHubsBuilder
var _dressing: HouseDressing
var _street_life: StreetLife
var _wet_enabled: bool = false
var _dusk_enabled: bool = false

func _ready() -> void:
	var player := get_node_or_null(player_path)
	_tracked = player if player else get_node_or_null(car_path)

	var mf := FileAccess.open(manifest_path, FileAccess.READ)
	if mf == null:
		push_error("Kathmandu manifest not found at %s" % manifest_path)
		return
	var manifest: Dictionary = JSON.parse_string(mf.get_as_text())
	mf.close()
	_chunk_size = float(manifest.get("chunk_size", 1000.0))

	_window_tex = _window_texture()
	_asphalt_tex = _asphalt_texture()
	_tree_mesh_res = _tree_mesh()
	_tank_mesh_res = _water_tank_mesh()
	_rebar_mesh_res = _rebar_bundle_mesh()
	_init_shared_materials()
	_basantapur = BasantapurBuilder.new()
	_basantapur.set_tracked(_tracked)
	_hubs = HeritageHubsBuilder.new(_basantapur.get_materials() if _basantapur.has_method("get_materials") else null)
	_dressing = HouseDressing.new()
	_street_life = StreetLife.new()

	_load_terrain(String(manifest.get("terrain", "res://data/terrain.json")))
	_load_waterways()
	_level_basantapur_core_terrain()
	_build_terrain()
	_build_ocean_and_skirt()

	# Force-load a block of chunks around the start point synchronously, so
	# there's a spawn point and immediate surroundings ready before the
	# player appears.
	var start_coord := _coord_at(START_TARGET.x, START_TARGET.y)
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			_load_chunk_sync(start_coord + Vector2i(dx, dz))
	_place_start({"pos": [START_TARGET.x, START_TARGET.y], "dir": [0.0, -1.0]})

func _process(delta: float) -> void:
	# Drain a bounded number of finished async chunks per frame so a burst of
	# loads completing at once can't stall the main thread on attach work.
	var budget := max_chunk_attaches_per_frame
	while budget > 0 and not _ready_queue.is_empty():
		var item: Array = _ready_queue.pop_front()
		var coord: Vector2i = item[0]
		if not _loaded.has(coord):
			_attach_chunk(coord, item[1])
		budget -= 1

	if _tracked == null:
		return
	_stream_timer -= delta
	if _stream_timer <= 0.0:
		_stream_timer = stream_interval
		_update_streaming()

## Called by main.gd when control switches between the on-foot player and the
## car, so streaming/unloading keeps following whichever one is now "the player".
func set_tracked(node: Node3D) -> void:
	_tracked = node
	if _basantapur:
		_basantapur.set_tracked(node)

func prepare_spawn(point: Vector2) -> void:
	_load_chunk_sync(_coord_at(point.x, point.y))

## Drives the building shader's lit-window emission for dusk/night mode.
func set_dusk(enabled: bool) -> void:
	_dusk_enabled = enabled
	if _wall_mat:
		_wall_mat.set_shader_parameter("lit_window_chance", 0.28 if enabled else 0.0)
	if _dressing:
		_dressing.set_dusk(enabled)
	if _street_life:
		_street_life.set_dusk(enabled)
	if _basantapur:
		_basantapur.set_dusk(enabled)
	get_tree().call_group("traffic", "set_dusk", enabled)

## Drives the road shader's puddle/wetness parameter and NPC rain umbrellas.
func set_wet(enabled: bool) -> void:
	_wet_enabled = enabled
	if _road_mat:
		_road_mat.set_shader_parameter("wetness", 0.75 if enabled else 0.12)
	if _basantapur:
		_basantapur.set_wet(enabled)
	get_tree().call_group("npcs", "set_rain", enabled)

func _is_building_excluded(pts: Array) -> bool:
	return (_basantapur != null and _basantapur.is_excluded(pts)) or (_hubs != null and _hubs.is_excluded(pts))

# --- chunk streaming ---------------------------------------------------------

func _coord_at(x: float, z: float) -> Vector2i:
	return Vector2i(int(floor(x / _chunk_size)), int(floor(z / _chunk_size)))

func _chunk_center(c: Vector2i) -> Vector2:
	return Vector2((c.x + 0.5) * _chunk_size, (c.y + 0.5) * _chunk_size)

func _update_streaming() -> void:
	var cp := _tracked.global_position
	var tracked_coord := _coord_at(cp.x, cp.z)
	var r := int(ceil(load_radius / _chunk_size)) + 1

	for dz in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var c := tracked_coord + Vector2i(dx, dz)
			if _loaded.has(c) or _pending.has(c):
				continue
			var center := _chunk_center(c)
			if Vector2(center.x - cp.x, center.y - cp.z).length() <= load_radius:
				_load_chunk_async(c)

	for c in _loaded.keys():
		var center := _chunk_center(c)
		if Vector2(center.x - cp.x, center.y - cp.z).length() > unload_radius:
			_unload_chunk(c)

func _load_chunk_sync(coord: Vector2i) -> Variant:
	if _loaded.has(coord):
		return null
	var path := "res://data/chunks/%d_%d.json" % [coord.x, coord.y]
	if not FileAccess.file_exists(path):
		return null
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return null
	var data: Dictionary = JSON.parse_string(f.get_as_text())
	f.close()
	var built := _build_chunk_meshes(data, coord)
	_attach_chunk(coord, built)
	return data

func _load_chunk_async(coord: Vector2i) -> void:
	var path := "res://data/chunks/%d_%d.json" % [coord.x, coord.y]
	if not FileAccess.file_exists(path):
		return
	_pending[coord] = WorkerThreadPool.add_task(_build_chunk_task.bind(coord, path))

func _build_chunk_task(coord: Vector2i, path: String) -> void:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		call_deferred("_finish_async_chunk", coord, {})
		return
	var data: Dictionary = JSON.parse_string(f.get_as_text())
	f.close()
	var built := _build_chunk_meshes(data, coord)
	call_deferred("_finish_async_chunk", coord, built)

func _finish_async_chunk(coord: Vector2i, built: Dictionary) -> void:
	if not _pending.has(coord):
		return
	WorkerThreadPool.wait_for_task_completion(_pending[coord])
	_pending.erase(coord)
	if built.is_empty() or _loaded.has(coord):
		return
	# Queue for throttled attach in _process rather than attaching inline, so
	# several chunks finishing on the same frame don't hitch together.
	_ready_queue.append([coord, built])

func _exit_tree() -> void:
	for task_id in _pending.values():
		WorkerThreadPool.wait_for_task_completion(task_id)
	_pending.clear()

func _unload_chunk(coord: Vector2i) -> void:
	var node = _loaded.get(coord)
	if node:
		node.queue_free()
	_loaded.erase(coord)
	if coord == Vector2i(-1, 0) and _basantapur:
		_basantapur.reset_built()
	if _hubs:
		_hubs.reset_chunk(coord)

func _attach_chunk(coord: Vector2i, built: Dictionary) -> void:
	if built.is_empty():
		return
	var root := Node3D.new()
	root.name = "Chunk_%d_%d" % [coord.x, coord.y]
	add_child(root)

	for key in ["walls_mesh", "roofs_mesh", "curbs_mesh", "roads_mesh", "markings_mesh", "footpaths_mesh", "greens_mesh", "waterways_mesh", "street_wires", "street_garlands"]:
		var mesh: Mesh = built.get(key)
		if mesh != null:
			var mi := MeshInstance3D.new()
			mi.mesh = mesh
			if key in ["waterways_mesh", "street_wires", "street_garlands"]:
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(mi)

	for mm_key in ["tree_multimesh", "tank_multimesh", "rebar_multimesh", "dressing_boxes", "dressing_glass", "dressing_lit_glass", "dressing_lit_signs", "dressing_pots", "street_poles", "street_lamps", "street_bikes", "street_stalls", "street_dogs", "street_goods", "street_traffic_lights"]:
		var mm: MultiMesh = built.get(mm_key)
		if mm != null:
			var mmi := MultiMeshInstance3D.new()
			mmi.name = mm_key
			mmi.multimesh = mm
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(mmi)

	var faces: PackedVector3Array = built.get("collision_faces", PackedVector3Array())
	if faces.size() > 0:
		var body := StaticBody3D.new()
		root.add_child(body)
		var shape := ConcavePolygonShape3D.new()
		shape.set_faces(faces)
		var cs := CollisionShape3D.new()
		cs.shape = shape
		body.add_child(cs)

	var prop: Variant = built.get("prop")
	if prop != null:
		var inst := PROP_BUILDING_SCENE.instantiate()
		if inst is Node3D:
			root.add_child(inst)
			inst.position = prop["pos"]
			inst.scale = prop["scale"]
		else:
			inst.queue_free()

	_spawn_npcs_for_chunk(root, built.get("npc_spawns", []))
	_spawn_traffic_for_chunk(root, built.get("traffic_paths", []))

	if coord == Vector2i(-1, 0) and _basantapur and _basantapur.has_data() and not _basantapur.is_built():
		root.add_child(_basantapur.build(Callable(self, "_height_at")))
	if _hubs:
		var hub_node := _hubs.build_for_chunk(coord, Callable(self, "_height_at"))
		if hub_node:
			root.add_child(hub_node)

	_loaded[coord] = root

# --- per-chunk mesh building (thread-safe: only touches its own locals plus
# read-only terrain/texture fields set up once before streaming starts) -------

func _build_chunk_meshes(data: Dictionary, coord: Vector2i) -> Dictionary:
	var result := {}
	var faces := PackedVector3Array()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(coord)

	var buildings: Array = data.get("buildings", [])
	var wb := _build_buildings_mesh(buildings, faces, rng)
	result["walls_mesh"] = wb.get("walls")
	result["roofs_mesh"] = wb.get("roofs")
	result["prop"] = wb.get("prop")
	result["tank_multimesh"] = wb.get("tanks")
	result["rebar_multimesh"] = wb.get("rebar")
	if _dressing and not buildings.is_empty():
		var dr := _dressing.build_chunk_dressing(buildings, Callable(self, "_height_at"), Callable(self, "_is_building_excluded"))
		for dk in dr.keys():
			result[dk] = dr[dk]

	var roads: Array = data.get("roads", [])
	result["curbs_mesh"] = _build_curbs_mesh(roads)
	result["roads_mesh"] = _build_roads_mesh(roads)
	result["markings_mesh"] = _build_markings_mesh(roads)
	if _street_life and not roads.is_empty():
		var sl := _street_life.build_chunk_street_life(roads, Callable(self, "_rw"), Callable(self, "_height_at"))
		for sk in sl.keys():
			result[sk] = sl[sk]
	result["waterways_mesh"] = _build_waterways_mesh(coord)
	result["greens_mesh"] = _build_greens_mesh(data.get("greens", []))

	var footpaths: Array = data.get("footpaths", [])
	result["footpaths_mesh"] = _build_footpaths_mesh(footpaths)

	var trees: Array = data.get("trees", [])
	if not trees.is_empty():
		result["tree_multimesh"] = _build_trees_multimesh(trees, faces)

	result["collision_faces"] = faces
	result["npc_spawns"] = _npc_spawn_points(roads, footpaths, data.get("buildings", []), rng)
	result["traffic_paths"] = _traffic_lane_paths(roads, rng)
	return result

func _build_buildings_mesh(buildings: Array, faces: PackedVector3Array, rng: RandomNumberGenerator) -> Dictionary:
	if buildings.is_empty():
		return {}
	var walls := SurfaceTool.new()
	walls.begin(Mesh.PRIMITIVE_TRIANGLES)
	walls.set_custom_format(0, SurfaceTool.CUSTOM_RGBA_FLOAT)
	walls.set_smooth_group(-1)
	var roofs := SurfaceTool.new()
	roofs.begin(Mesh.PRIMITIVE_TRIANGLES)
	roofs.set_smooth_group(-1)
	var any_roof := false

	# Roof clutter (water tanks, rebar) is instanced via MultiMesh rather than
	# baked into the roof surface, same reasoning as the tree billboards.
	var tank_xf: Array[Transform3D] = []
	var tank_col: Array[Color] = []
	var rebar_xf: Array[Transform3D] = []
	const TANK_BLACK := Color(0.045, 0.05, 0.055)
	const TANK_BLUE := Color(0.1, 0.24, 0.42)

	# Pick at most one eligible (simple-footprint) building in this chunk to
	# swap for the real prop model instead of procedural extrusion.
	var prop_index := -1
	if rng.randf() < PROP_CHANCE:
		var best_area := 0.0
		for bi in range(buildings.size()):
			var bpts: Array = buildings[bi]["p"]
			var bn := bpts.size()
			if bn > 1 and bpts[0][0] == bpts[bn - 1][0] and bpts[0][1] == bpts[bn - 1][1]:
				bn -= 1
			if bn < 3 or bn > 12:
				continue
			var area := _poly_area2(bpts, bn)
			if area > best_area:
				best_area = area
				prop_index = bi
	var prop_info: Variant = null

	for bidx in range(buildings.size()):
		var bld: Dictionary = buildings[bidx]
		var pts: Array = bld["p"]
		var height: float = float(bld["h"])
		var n := pts.size()
		if n > 1 and pts[0][0] == pts[n - 1][0] and pts[0][1] == pts[n - 1][1]:
			n -= 1
		if n < 3:
			continue
		if (_basantapur and _basantapur.is_excluded(pts)) or (_hubs and _hubs.is_excluded(pts)):
			continue
		if bidx == prop_index:
			var pminx := INF; var pmaxx := -INF; var pminz := INF; var pmaxz := -INF
			var sumx := 0.0; var sumz := 0.0
			for i in range(n):
				var px: float = pts[i][0]
				var pz: float = pts[i][1]
				pminx = minf(pminx, px); pmaxx = maxf(pmaxx, px)
				pminz = minf(pminz, pz); pmaxz = maxf(pmaxz, pz)
				sumx += px; sumz += pz
			var pcx := sumx / n
			var pcz := sumz / n
			var pbase := _height_at(pcx, pcz)
			var pwidth := pmaxx - pminx
			var pdepth := pmaxz - pminz
			var pscale := Vector3(
				clampf(pwidth / PROP_NATIVE_SIZE.x, 0.4, 3.0),
				clampf(height / PROP_NATIVE_SIZE.y, 0.4, 3.0),
				clampf(pdepth / PROP_NATIVE_SIZE.z, 0.4, 3.0))
			prop_info = {"pos": Vector3(pcx, pbase, pcz), "scale": pscale}
			_add_trunk_collision(faces, pcx, pbase, pcz, maxf(pwidth, pdepth) * 0.5, height)
			continue
		var base := INF
		for i in range(n):
			base = minf(base, _height_at(pts[i][0], pts[i][1]))
		base -= 0.5
		var top := base + height
		var ctr := Vector2.ZERO
		for i in range(n):
			ctr += Vector2(pts[i][0], pts[i][1])
		ctr /= float(n)
		var seed: float = pts[0][0] + pts[0][1] * 7.0
		var col: Color = PALETTE[int(_hash01(seed) * PALETTE.size()) % PALETTE.size()]
		col = col.lerp(Color(0.5, 0.5, 0.5), 0.05 * _hash01(seed * 3.1))
		var roof_col: Color = _lin(ROOF_PALETTE[int(_hash01(seed * 1.9) * ROOF_PALETTE.size()) % ROOF_PALETTE.size()])

		# Old-Kathmandu (Newar) treatment: a fraction of compact, roughly
		# rectangular footprints get dark-brick walls and a tiered, overhanging
		# tiled roof instead of the flat concrete top. Long/complex footprints
		# are left modern -- a pagoda roof only reads right over a compact plan.
		var obb := _footprint_obb(pts, n)
		var ohu: float = obb["hu"]
		var ohv: float = obb["hv"]
		var aspect := maxf(ohu, ohv) / maxf(minf(ohu, ohv), 0.5)
		var pagoda_ok: bool = n <= 12 and ohu > 1.6 and ohv > 1.6 \
				and ohu < 22.0 and ohv < 22.0 and aspect < 3.2
		var old_town_frac := 0.80 if ctr.distance_squared_to(Vector2(-936.0, 648.0)) < 450.0 * 450.0 else pagoda_fraction
		var is_pagoda: bool = pagoda_ok and _hash01(seed * 2.71) < old_town_frac
		if is_pagoda:
			# Newar facing-brick ("dachi appa"): deep, warm red-browns.
			col = Color(0.40, 0.19, 0.15).lerp(Color(0.52, 0.29, 0.21), _hash01(seed * 4.43))

		# Most flat-roofed concrete buildings in Kathmandu carry a low parapet
		# lip around the roofline -- bare unpainted concrete, not the facade colour.
		var has_parapet: bool = not is_pagoda and height >= 4.0 and _hash01(seed * 5.3) < 0.72
		var parapet_h: float = 0.3 + _hash01(seed * 6.1) * 0.28
		var parapet_col: Color = Color(0.63, 0.61, 0.57).lerp(col, 0.12)

		for i in range(n):
			var p0: Array = pts[i]
			var p1: Array = pts[(i + 1) % n]
			var a0 := Vector3(p0[0], base, p0[1])
			var b0 := Vector3(p1[0], base, p1[1])
			if a0.distance_to(b0) < 0.05:
				continue
			var at := Vector3(p0[0], top, p0[1])
			var bt := Vector3(p1[0], top, p1[1])
			_wall_tri(walls, faces, col, a0, at, bt, base, top)
			_wall_tri(walls, faces, col, a0, bt, b0, base, top)
			# Reversed-winding collision faces too: walls are a single zero-thickness
			# sheet, so a body that tunnels through at high speed needs a normal
			# facing the OTHER way as well, or physics has no way to push it back out.
			faces.push_back(a0); faces.push_back(bt); faces.push_back(at)
			faces.push_back(a0); faces.push_back(b0); faces.push_back(bt)

			if has_parapet:
				var pt := Vector3(p0[0], top + parapet_h, p0[1])
				var pbt := Vector3(p1[0], top + parapet_h, p1[1])
				_wall_tri(walls, faces, parapet_col, at, pt, pbt, top, top + parapet_h, base, height)
				_wall_tri(walls, faces, parapet_col, at, pbt, bt, top, top + parapet_h, base, height)
				_cornice_ledge(roofs, parapet_col, p0, p1, ctr, top + parapet_h, 0.16, 0.09)
				any_roof = true
			elif not is_pagoda:
				# Bare flat roofs get a thin projecting coping so the skyline has a
				# real edge instead of a paper-thin wall top.
				_cornice_ledge(roofs, roof_col.darkened(0.35), p0, p1, ctr, top, 0.18, 0.10)
				any_roof = true

		if is_pagoda:
			# Single clean hipped/gabled clay-tile or weathered metal Newari roof matching web aerial.
			var tile_col := _lin(Color(0.56, 0.27, 0.18).lerp(Color(0.68, 0.36, 0.24), _hash01(seed * 9.17)))
			if _hash01(seed * 11.3) > 0.78:
				tile_col = _lin(Color(0.45, 0.48, 0.49))  # occasional corrugated zinc
			var rise := clampf(minf(ohu, ohv) * 0.52, 1.1, 2.35)
			var ridge_u := ohu * (0.72 if aspect > 1.35 else 0.18)
			var ridge_v := ohv * 0.16
			_hipped_roof(roofs, obb, ohu, ohv, ridge_u, ridge_v, 0.34, 0.16, top, rise, tile_col)
			any_roof = true
		elif n <= 12:
			var poly := PackedVector2Array()
			for i in range(n):
				poly.append(Vector2(pts[i][0], pts[i][1]))
			var idx := Geometry2D.triangulate_polygon(poly)
			for k in range(0, idx.size(), 3):
				for m in [k, k + 1, k + 2]:
					roofs.set_color(roof_col)
					roofs.add_vertex(Vector3(poly[idx[m]].x, top, poly[idx[m]].y))
			any_roof = true

			# Rooftop clutter -- water tanks and exposed rebar bundles -- only on
			# roofs roomy and tall enough that a couple of props reads as normal
			# rather than comically oversized.
			var rminx := INF; var rmaxx := -INF; var rminz := INF; var rmaxz := -INF
			for p in poly:
				rminx = minf(rminx, p.x); rmaxx = maxf(rmaxx, p.x)
				rminz = minf(rminz, p.y); rmaxz = maxf(rmaxz, p.y)
			var rw := rmaxx - rminx
			var rd := rmaxz - rminz
			if height >= 6.0 and rw > 3.5 and rd > 3.5:
				if _hash01(seed * 7.7) < 0.4:
					var tcount := 1 + (1 if _hash01(seed * 8.3) < 0.3 else 0)
					for ti in range(tcount):
						var tx := rminx + 0.25 * rw + _hash01(seed * (9.1 + ti)) * 0.5 * rw
						var tz := rminz + 0.25 * rd + _hash01(seed * (10.3 + ti)) * 0.5 * rd
						var tyaw := _hash01(seed * (11.7 + ti)) * TAU
						tank_xf.append(Transform3D(Basis(Vector3.UP, tyaw), Vector3(tx, top, tz)))
						tank_col.append(_lin(TANK_BLUE if _hash01(seed * (13.1 + ti)) < 0.18 else TANK_BLACK))
				if _hash01(seed * 15.9) < 0.28:
					var rcount := 1 + int(_hash01(seed * 16.5) * 2.0)
					for ri in range(rcount):
						var rx := rminx + 0.15 * rw + _hash01(seed * (17.1 + ri)) * 0.7 * rw
						var rz := rminz + 0.15 * rd + _hash01(seed * (18.3 + ri)) * 0.7 * rd
						var ryaw := _hash01(seed * (19.7 + ri)) * TAU
						rebar_xf.append(Transform3D(Basis(Vector3.UP, ryaw), Vector3(rx, top, rz)))

	walls.set_material(_wall_mat)
	walls.generate_normals()

	var out := {"walls": walls.commit(), "prop": prop_info}
	if any_roof:
		roofs.set_material(_roof_mat)
		roofs.generate_normals()
		out["roofs"] = roofs.commit()

	if not tank_xf.is_empty():
		var tanks_mm := MultiMesh.new()
		tanks_mm.transform_format = MultiMesh.TRANSFORM_3D
		tanks_mm.use_colors = true
		tanks_mm.mesh = _tank_mesh_res
		tanks_mm.instance_count = tank_xf.size()
		for i in range(tank_xf.size()):
			tanks_mm.set_instance_transform(i, tank_xf[i])
			tanks_mm.set_instance_color(i, tank_col[i])
		out["tanks"] = tanks_mm

	if not rebar_xf.is_empty():
		var rebar_mm := MultiMesh.new()
		rebar_mm.transform_format = MultiMesh.TRANSFORM_3D
		rebar_mm.mesh = _rebar_mesh_res
		rebar_mm.instance_count = rebar_xf.size()
		for i in range(rebar_xf.size()):
			rebar_mm.set_instance_transform(i, rebar_xf[i])
		out["rebar"] = rebar_mm

	return out

func _poly_area2(pts: Array, n: int) -> float:
	var a := 0.0
	for i in range(n):
		var p0: Array = pts[i]
		var p1: Array = pts[(i + 1) % n]
		a += float(p0[0]) * float(p1[1]) - float(p1[0]) * float(p0[1])
	return absf(a) * 0.5

# --- Newar pagoda roofs ------------------------------------------------------
# A tiered, overhanging tiled roof is built over the footprint's oriented
# bounding box (longest edge = primary axis), so the ridge lines up with the
# building even when the plan is rotated relative to world axes.

func _footprint_obb(pts: Array, n: int) -> Dictionary:
	# Primary axis = direction of the longest edge, in the XZ plane.
	var best := -1.0
	var ux := 1.0
	var uz := 0.0
	for i in range(n):
		var p0: Array = pts[i]
		var p1: Array = pts[(i + 1) % n]
		var dx: float = p1[0] - p0[0]
		var dz: float = p1[1] - p0[1]
		var l := dx * dx + dz * dz
		if l > best:
			best = l
			ux = dx
			uz = dz
	var ul := sqrt(maxf(best, 1e-6))
	ux /= ul
	uz /= ul
	var vx := -uz
	var vz := ux
	var umin := INF; var umax := -INF; var vmin := INF; var vmax := -INF
	for i in range(n):
		var pu: float = pts[i][0] * ux + pts[i][1] * uz
		var pv: float = pts[i][0] * vx + pts[i][1] * vz
		umin = minf(umin, pu); umax = maxf(umax, pu)
		vmin = minf(vmin, pv); vmax = maxf(vmax, pv)
	var cu := (umin + umax) * 0.5
	var cv := (vmin + vmax) * 0.5
	return {
		"cx": ux * cu + vx * cv, "cz": uz * cu + vz * cv,
		"ux": ux, "uz": uz, "vx": vx, "vz": vz,
		"hu": (umax - umin) * 0.5, "hv": (vmax - vmin) * 0.5,
	}

func _obb_pt(obb: Dictionary, su: float, sv: float, y: float) -> Vector3:
	return Vector3(
		obb["cx"] + obb["ux"] * su + obb["vx"] * sv,
		y,
		obb["cz"] + obb["uz"] * su + obb["vz"] * sv)

func _roof_quad(st: SurfaceTool, col: Color, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	# roofs surface is cull_disabled, so winding order doesn't matter here.
	st.set_color(col); st.add_vertex(a)
	st.set_color(col); st.add_vertex(b)
	st.set_color(col); st.add_vertex(c)
	st.set_color(col); st.add_vertex(a)
	st.set_color(col); st.add_vertex(c)
	st.set_color(col); st.add_vertex(d)

## Thin projecting coping/cornice along one footprint edge, pushed outward from
## the building centre so the slab reads as a real overhang from the street.
func _cornice_ledge(st: SurfaceTool, col: Color, p0: Array, p1: Array, ctr: Vector2, y: float, width: float, drop: float) -> void:
	var mx: float = (p0[0] + p1[0]) * 0.5 - ctr.x
	var mz: float = (p0[1] + p1[1]) * 0.5 - ctr.y
	var ml := sqrt(mx * mx + mz * mz)
	if ml < 0.01:
		return
	var ox := mx / ml * width
	var oz := mz / ml * width
	var a := Vector3(p0[0], y, p0[1])
	var b := Vector3(p1[0], y, p1[1])
	var a2 := Vector3(p0[0] + ox, y, p0[1] + oz)
	var b2 := Vector3(p1[0] + ox, y, p1[1] + oz)
	_roof_quad(st, col, a, b, b2, a2)
	_roof_quad(st, col.darkened(0.3), a2, b2, Vector3(b2.x, y - drop, b2.z), Vector3(a2.x, y - drop, a2.z))

# One pagoda roof tier. The roof *springs from the wall top* at the footprint
# edge and rises to a small ridge cap; a separate eave segment droops down and
# out beyond the walls. Because the spring line sits exactly on the wall, the
# roof clamps onto the building instead of hovering above it.
#   y0    = spring height (wall top for the lowest tier)
#   ov    = how far the eaves overhang past the footprint
#   drop  = how far the eave tip hangs below the spring line
func _hipped_roof(st: SurfaceTool, obb: Dictionary, hu: float, hv: float, tu: float, tv: float, ov: float, drop: float, y0: float, rise: float, col: Color) -> void:
	var y_eave := y0 - drop
	var y_ridge := y0 + rise
	var eu := hu + ov
	var ev := hv + ov
	var su := [-1.0, 1.0, 1.0, -1.0]
	var sv := [-1.0, -1.0, 1.0, 1.0]
	var eave := []
	var ridge := []
	for i in range(4):
		eave.append(_obb_pt(obb, su[i] * eu, sv[i] * ev, y_eave))
		ridge.append(_obb_pt(obb, su[i] * tu, sv[i] * tv, y_ridge))
	for i in range(4):
		var j := (i + 1) % 4
		_roof_quad(st, col, eave[i], eave[j], ridge[j], ridge[i])
	_roof_quad(st, col.darkened(0.12), ridge[0], ridge[1], ridge[2], ridge[3])

func _pagoda_tier(st: SurfaceTool, obb: Dictionary, hu: float, hv: float, ov: float, drop: float, y0: float, rise: float, col: Color) -> void:
	var y_eave := y0 - drop
	var y_ridge := y0 + rise
	var eu := hu + ov
	var ev := hv + ov
	var tu := hu * 0.14
	var tv := hv * 0.14
	# The four corner sign pairs, CCW: (-,-) (+,-) (+,+) (-,+).
	var su := [-1.0, 1.0, 1.0, -1.0]
	var sv := [-1.0, -1.0, 1.0, 1.0]
	var eave := []   # outer, drooping
	var spring := [] # on the wall top
	var ridge := []  # near the apex
	for i in range(4):
		eave.append(_obb_pt(obb, su[i] * eu, sv[i] * ev, y_eave))
		spring.append(_obb_pt(obb, su[i] * hu, sv[i] * hv, y0))
		ridge.append(_obb_pt(obb, su[i] * tu, sv[i] * tv, y_ridge))
	for i in range(4):
		var j := (i + 1) % 4
		_roof_quad(st, col, eave[i], eave[j], spring[j], spring[i])   # drooping eave
		_roof_quad(st, col, spring[i], spring[j], ridge[j], ridge[i]) # main slope
	_roof_quad(st, col.darkened(0.12), ridge[0], ridge[1], ridge[2], ridge[3])

# Set-back brick story between two roof tiers.
func _pagoda_band(st: SurfaceTool, obb: Dictionary, hu: float, hv: float, y0: float, h: float, col: Color) -> void:
	var yt := y0 + h
	var A0 := _obb_pt(obb, -hu, -hv, y0); var A1 := _obb_pt(obb, -hu, -hv, yt)
	var B0 := _obb_pt(obb, hu, -hv, y0); var B1 := _obb_pt(obb, hu, -hv, yt)
	var C0 := _obb_pt(obb, hu, hv, y0); var C1 := _obb_pt(obb, hu, hv, yt)
	var D0 := _obb_pt(obb, -hu, hv, y0); var D1 := _obb_pt(obb, -hu, hv, yt)
	_roof_quad(st, col, A0, B0, B1, A1)
	_roof_quad(st, col, B0, C0, C1, B1)
	_roof_quad(st, col, C0, D0, D1, C1)
	_roof_quad(st, col, D0, A0, A1, D1)

const _PAGODA_SHRINK := 0.6  # each tier's footprint relative to the one below

func _add_pagoda_roof(st: SurfaceTool, obb: Dictionary, hu: float, hv: float, top: float, tiers: int, tile_col: Color, band_col: Color) -> void:
	var y := top    # spring height of the current tier (its roof meets the wall here)
	var chu := hu
	var chv := hv
	for t in range(tiers):
		var mn := minf(chu, chv)
		var ov := clampf(mn * 0.32, 0.5, 1.3)
		var drop := clampf(mn * 0.2, 0.35, 0.8)
		var rise := clampf(mn * 0.55, 1.1, 2.4)
		_pagoda_tier(st, obb, chu, chv, ov, drop, y, rise, tile_col)
		if t < tiers - 1:
			# The next, smaller tier rides a short set-back story that must start
			# ON this roof's slope -- at the height the slope has reached directly
			# above the set-back footprint -- or the upper roof floats in mid-air.
			# Roof runs from footprint chu (at y) up to the ridge cap (0.14*chu);
			# solve the slope height at horizontal extent (SHRINK*chu).
			var nhu := chu * _PAGODA_SHRINK
			var nhv := chv * _PAGODA_SHRINK
			var emerge := y + rise * (1.0 - _PAGODA_SHRINK) / 0.86
			var band_h := clampf(minf(nhu, nhv) * 0.6, 1.0, 1.8)
			_pagoda_band(st, obb, nhu, nhv, emerge, band_h, band_col)
			chu = nhu
			chv = nhv
			y = emerge + band_h   # next tier springs on top of the clerestory band

## Drivable-road width, clamped up to road_min_width so no street renders as a
## thin sliver. Used everywhere a road's width matters (surface, curbs, lane
## markings, traffic lanes) so they all stay consistent.
func _rw(r: Dictionary) -> float:
	return maxf(float(r.get("w", 0.0)), road_min_width)

func _build_curbs_mesh(roads: Array) -> Variant:
	if roads.is_empty():
		return null
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sw_col := _lin(Color(0.74, 0.70, 0.63))
	var curb_face_col := _lin(Color(0.46, 0.43, 0.39))
	var any := false
	var road_boxes: Array[Rect2] = []
	road_boxes.resize(roads.size())
	for r_i in range(roads.size()):
		var oroad: Dictionary = roads[r_i]
		var rpts: Array = oroad["p"]
		var minx := INF; var maxx := -INF; var minz := INF; var maxz := -INF
		for pt in rpts:
			var px: float = pt[0]; var pz: float = pt[1]
			minx = minf(minx, px); maxx = maxf(maxx, px)
			minz = minf(minz, pz); maxz = maxf(maxz, pz)
		var pad := _rw(oroad) * 0.5 + 0.5
		road_boxes[r_i] = Rect2(minx - pad, minz - pad, (maxx - minx) + pad * 2.0, (maxz - minz) + pad * 2.0)

	for r_idx in range(roads.size()):
		var r: Dictionary = roads[r_idx]
		var rw := _rw(r)
		if rw < 4.5:
			continue
		var hw: float = rw * 0.5
		var pts: Array = r["p"]
		var pn := pts.size()
		if pn < 2:
			continue
		# Precompute smooth miter normals at each vertex so curves/roundabouts stay continuous
		var normals: Array[Vector2] = []
		normals.resize(pn)
		for i in range(pn):
			var acc := Vector2.ZERO
			if i > 0:
				var d0 := Vector2(float(pts[i][0]) - float(pts[i - 1][0]), float(pts[i][1]) - float(pts[i - 1][1]))
				var l0 := d0.length()
				if l0 > 0.05:
					acc += Vector2(d0.y / l0, -d0.x / l0)
			if i < pn - 1:
				var d1 := Vector2(float(pts[i + 1][0]) - float(pts[i][0]), float(pts[i + 1][1]) - float(pts[i][1]))
				var l1 := d1.length()
				if l1 > 0.05:
					acc += Vector2(d1.y / l1, -d1.x / l1)
			var al := acc.length()
			normals[i] = acc / al if al > 0.05 else Vector2(1.0, 0.0)

		for i in range(pn - 1):
			var ax: float = pts[i][0]; var az: float = pts[i][1]
			var bx: float = pts[i + 1][0]; var bz: float = pts[i + 1][1]
			# Keep Basantapur Durbar Square + Kasthamandap plaza free of raised street kerbs
			if _in_basantapur_plaza((ax + bx) * 0.5, (az + bz) * 0.5):
				continue
			if Vector2(bx - ax, bz - az).length_squared() < 0.04:
				continue
			var ya := _height_at(ax, az); var yb := _height_at(bx, bz)
			var na: Vector2 = normals[i]
			var nb: Vector2 = normals[i + 1]
			var sw_w := 2.05 if rw >= 8.5 else (1.55 if rw >= 6.5 else 1.22)
			for side: float in [-1.0, 1.0]:
				var in_o: float = (hw + 0.04) * side
				var out_o: float = (hw + sw_w) * side
				var pa_in := Vector2(ax + na.x * in_o, az + na.y * in_o)
				var pb_in := Vector2(bx + nb.x * in_o, bz + nb.y * in_o)
				var pa_out := Vector2(ax + na.x * out_o, az + na.y * out_o)
				var pb_out := Vector2(bx + nb.x * out_o, bz + nb.y * out_o)
				# Skip sidewalk quads that would cut across another intersecting road
				var seg_mid := (pa_in + pb_in + pa_out + pb_out) * 0.25
				if _point_overlaps_other_road(seg_mid, roads, road_boxes, r_idx):
					continue
				var a_in := Vector3(pa_in.x, ya + 0.17, pa_in.y)
				var b_in := Vector3(pb_in.x, yb + 0.17, pb_in.y)
				var a_out := Vector3(pa_out.x, ya + 0.17, pa_out.y)
				var b_out := Vector3(pb_out.x, yb + 0.17, pb_out.y)
				var a_low := Vector3(a_in.x, ya + 0.04, a_in.z)
				var b_low := Vector3(b_in.x, yb + 0.04, b_in.z)
				# Top paved sidewalk surface + vertical 3D kerb face
				_col_quad(st, sw_col, a_in, b_in, b_out, a_out)
				_col_quad(st, curb_face_col, a_low, b_low, b_in, a_in)
				any = true
	if not any:
		return null
	st.set_material(_footpath_mat)
	st.generate_normals()
	return st.commit()

func _point_overlaps_other_road(p: Vector2, roads: Array, road_boxes: Array[Rect2], skip_idx: int) -> bool:
	for j in range(roads.size()):
		if j == skip_idx or not road_boxes[j].has_point(p):
			continue
		var oroad: Dictionary = roads[j]
		var ohw := _rw(oroad) * 0.5 + 0.35
		var ohw2 := ohw * ohw
		var opts: Array = oroad["p"]
		for k in range(opts.size() - 1):
			var oa := Vector2(float(opts[k][0]), float(opts[k][1]))
			var ob := Vector2(float(opts[k + 1][0]), float(opts[k + 1][1]))
			var ab := ob - oa
			var len2 := ab.length_squared()
			var t := 0.0 if len2 < 0.001 else clampf((p - oa).dot(ab) / len2, 0.0, 1.0)
			if p.distance_squared_to(oa + ab * t) < ohw2:
				return true
	return false

func _col_quad(st: SurfaceTool, col: Color, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	var uv_a := Vector2((a.x + a.y) * 0.35, (a.z + a.y) * 0.35)
	var uv_b := Vector2((b.x + b.y) * 0.35, (b.z + b.y) * 0.35)
	var uv_c := Vector2((c.x + c.y) * 0.35, (c.z + c.y) * 0.35)
	var uv_d := Vector2((d.x + d.y) * 0.35, (d.z + d.y) * 0.35)
	st.set_color(col); st.set_uv(uv_a); st.add_vertex(a)
	st.set_color(col); st.set_uv(uv_b); st.add_vertex(b)
	st.set_color(col); st.set_uv(uv_c); st.add_vertex(c)
	st.set_color(col); st.set_uv(uv_a); st.add_vertex(a)
	st.set_color(col); st.set_uv(uv_c); st.add_vertex(c)
	st.set_color(col); st.set_uv(uv_d); st.add_vertex(d)

func _in_basantapur_plaza(x: float, z: float) -> bool:
	return x >= -1042.0 and x <= -818.0 and z >= 524.0 and z <= 736.0

func _build_roads_mesh(roads: Array) -> Variant:
	if roads.is_empty():
		return null
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for r in roads:
		_ribbon(st, r["p"], _rw(r) * 0.5, 0.11, false, Color.WHITE, true)
	st.set_material(_road_mat)
	st.generate_normals()
	return st.commit()

func _build_markings_mesh(roads: Array) -> Variant:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var dash := 2.5
	var gap := 3.5
	var period := dash + gap
	var mw := 0.16
	var any := false
	for r in roads:
		var rw := _rw(r)
		var pts: Array = r["p"]
		if pts.size() < 2:
			continue
		# Zebra crossings & stop lines near ends of wide arterial/collector roads
		if rw >= 7.5:
			for end_i in [0, pts.size() - 2]:
				var eax: float = pts[end_i][0]; var eaz: float = pts[end_i][1]
				var ebx: float = pts[end_i + 1][0]; var ebz: float = pts[end_i + 1][1]
				var seg := Vector2(ebx - eax, ebz - eaz)
				var s_len := seg.length()
				if s_len < 12.0:
					continue
				var dir := seg / s_len
				var nrm := Vector2(dir.y, -dir.x)
				var cx_dist := 4.5 if end_i == 0 else s_len - 4.5
				var z_mid := Vector2(eax, eaz) + dir * cx_dist
				if _in_basantapur_plaza(z_mid.x, z_mid.y):
					continue
				var usable_w := rw - 1.2
				var count := maxi(3, int(floor(usable_w / 0.95)))
				for si in range(count):
					var lat := -usable_w * 0.5 + (float(si) + 0.5) * (usable_w / float(count))
					var c_pt := z_mid + nrm * lat
					var zp0 := _mark_pt(c_pt.x - dir.x * 1.3, c_pt.y - dir.y * 1.3, dir.x, dir.y, 0.0)
					var zp1 := _mark_pt(c_pt.x + dir.x * 1.3, c_pt.y + dir.y * 1.3, dir.x, dir.y, 0.0)
					var s_vec := Vector3(nrm.x, 0.0, nrm.y) * 0.22
					_quad(st, zp0 + s_vec, zp0 - s_vec, zp1 - s_vec, zp1 + s_vec)
					any = true
				# Stop line just before the zebra crossing
				var sl_dir := -1.0 if end_i == 0 else 1.0
				var sl_c := z_mid - dir * (2.2 * sl_dir)
				var sl0 := _mark_pt(sl_c.x - nrm.x * (usable_w * 0.5), sl_c.y - nrm.y * (usable_w * 0.5), dir.x, dir.y, 0.0)
				var sl1 := _mark_pt(sl_c.x + nrm.x * (usable_w * 0.5), sl_c.y + nrm.y * (usable_w * 0.5), dir.x, dir.y, 0.0)
				var sl_w := Vector3(dir.x, 0.0, dir.y) * 0.18
				_quad(st, sl0 + sl_w, sl0 - sl_w, sl1 - sl_w, sl1 + sl_w)
				any = true

		if rw < 9.0:
			continue
		var phase := 0.0
		for i in range(pts.size() - 1):
			var ax: float = pts[i][0]
			var az: float = pts[i][1]
			var ux: float = pts[i + 1][0] - ax
			var uz: float = pts[i + 1][1] - az
			if _in_basantapur_plaza(ax + ux * 0.5, az + uz * 0.5):
				continue
			var L := sqrt(ux * ux + uz * uz)
			if L < 0.01:
				continue
			ux /= L; uz /= L
			var side := Vector3(uz, 0.0, -ux) * mw
			var d := 0.0
			while d < L:
				var pos_in := fmod(phase + d, period)
				if pos_in < dash:
					var e: float = minf(d + (dash - pos_in), L)
					var p0 := _mark_pt(ax, az, ux, uz, d)
					var p1 := _mark_pt(ax, az, ux, uz, e)
					_quad(st, p0 + side, p0 - side, p1 - side, p1 + side)
					any = true
					d = e
				else:
					d += period - pos_in
			phase = fmod(phase + L, period)
	if not any:
		return null
	st.set_material(_mark_mat)
	st.generate_normals()
	return st.commit()

func _mark_pt(ax: float, az: float, ux: float, uz: float, d: float) -> Vector3:
	var x := ax + ux * d
	var z := az + uz * d
	return Vector3(x, _height_at(x, z) + 0.15, z)

## Real OSM sidewalks/footways/steps -- narrow paved strips, raised a hair
## above the road/terrain with a slightly darker under-edge (same inset-curb
## trick _build_curbs_mesh uses for roads), stone-toned where it's a stairway.
func _build_footpaths_mesh(footpaths: Array) -> Variant:
	if footpaths.is_empty():
		return null
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var concrete := _lin(Color(0.68, 0.64, 0.57))
	var stone := _lin(Color(0.58, 0.52, 0.46))
	var edge := _lin(Color(0.4, 0.38, 0.34))
	for fp in footpaths:
		var hw: float = float(fp["w"]) * 0.5
		var col: Color = stone if bool(fp.get("steps", false)) else concrete
		_ribbon(st, fp["p"], hw + 0.14, 0.06, true, edge)
		_ribbon(st, fp["p"], hw, 0.18, true, col)
	st.set_material(_footpath_mat)
	st.generate_normals()
	return st.commit()

func _load_waterways() -> void:
	var file := FileAccess.open("res://data/valley-waterways.json", FileAccess.READ)
	if file == null:
		push_warning("Valley waterways data is missing.")
		return
	var data: Variant = JSON.parse_string(file.get_as_text())
	if data is Dictionary:
		_waterways = data.get("chunks", {})

func _build_waterways_mesh(coord: Vector2i) -> ArrayMesh:
	var segments: Array = _waterways.get("%d_%d" % [coord.x, coord.y], [])
	if segments.is_empty():
		return null
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for segment in segments:
		_ribbon(st, segment[1], float(segment[0]) * 0.5, 0.085)
	st.set_material(_waterway_mat)
	st.generate_normals()
	return st.commit()

func _build_greens_mesh(greens: Array) -> Variant:
	if greens.is_empty():
		return null
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var grass := _lin(Color(0.33, 0.5, 0.26))
	var any := false
	for g in greens:
		var pts: Array = g["p"]
		var n := pts.size()
		if _basantapur and n >= 3:
			var center := Vector2.ZERO
			for point in pts:
				center += Vector2(point[0], point[1])
			center /= n
			if _basantapur.replaces_park_ground_cover(center.x, center.y):
				continue
		if n > 1 and pts[0][0] == pts[n - 1][0] and pts[0][1] == pts[n - 1][1]:
			n -= 1
		if n < 3 or n > 60:
			continue
		var poly := PackedVector2Array()
		for i in range(n):
			poly.append(Vector2(pts[i][0], pts[i][1]))
		var idx := Geometry2D.triangulate_polygon(poly)
		for k in range(0, idx.size(), 3):
			var p := [poly[idx[k]], poly[idx[k + 1]], poly[idx[k + 2]]]
			for q in p:
				st.set_color(grass)
				st.add_vertex(Vector3(q.x, _height_at(q.x, q.y) + 0.07, q.y))
			any = true
	if not any:
		return null
	st.set_material(_green_mat)
	st.generate_normals()
	return st.commit()

func _build_trees_multimesh(trees: Array, faces: PackedVector3Array) -> MultiMesh:
	var local_trees: Array = []
	for tree in trees:
		if not _basantapur or not _basantapur.replaces_park_ground_cover(tree[0], tree[1]):
			local_trees.append(tree)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _tree_mesh_res
	mm.instance_count = local_trees.size()
	for i in range(local_trees.size()):
		var t: Array = local_trees[i]
		var x: float = t[0]
		var z: float = t[1]
		var s: float = t[2] if t.size() > 2 else 1.0
		var basis := Basis(Vector3.UP, _hash01(x + z) * TAU).scaled(Vector3(s, s, s))
		var y := _height_at(x, z)
		mm.set_instance_transform(i, Transform3D(basis, Vector3(x, y, z)))
		_add_trunk_collision(faces, x, y, z, 0.45 * s, 3.0 * s)
	return mm

## Adds an axis-aligned box (double-sided, so it can't be tunnelled through and
## always has a valid push-out normal) as a trunk obstacle for one tree.
func _add_trunk_collision(faces: PackedVector3Array, x: float, y: float, z: float, hw: float, h: float) -> void:
	var corners: Array[Vector3] = [
		Vector3(x - hw, y, z - hw), Vector3(x + hw, y, z - hw),
		Vector3(x + hw, y, z + hw), Vector3(x - hw, y, z + hw),
	]
	for i in range(4):
		var a := corners[i]
		var b := corners[(i + 1) % 4]
		var at := a + Vector3.UP * h
		var bt := b + Vector3.UP * h
		faces.push_back(a); faces.push_back(at); faces.push_back(bt)
		faces.push_back(a); faces.push_back(bt); faces.push_back(b)
		faces.push_back(a); faces.push_back(bt); faces.push_back(at)
		faces.push_back(a); faces.push_back(b); faces.push_back(bt)

## Squat black-plastic rooftop water tank -- one of the single most common
## sights on a real Kathmandu skyline. vertex_color_use_as_albedo lets each
## MultiMesh instance recolour it (mostly black, sometimes blue) cheaply.
func _water_tank_mesh() -> Mesh:
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.32
	cyl.bottom_radius = 0.36
	cyl.height = 0.56
	cyl.radial_segments = 10
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color.WHITE
	mat.roughness = 0.5
	cyl.material = mat
	return cyl

## A small cluster of thin rust-toned rods -- the exposed rebar left
## sticking up from an unfinished top floor, ubiquitous across the city
## since buildings are commonly left "under construction" indefinitely.
func _rebar_bundle_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var offsets: Array[Vector2] = [Vector2(0.0, 0.0), Vector2(0.05, 0.02), Vector2(-0.03, 0.045), Vector2(0.01, -0.05)]
	var heights: Array[float] = [1.15, 0.92, 1.32, 1.05]
	var r := 0.018
	for i in range(offsets.size()):
		var ox: float = offsets[i].x
		var oz: float = offsets[i].y
		var h: float = heights[i]
		var corners: Array[Vector3] = [
			Vector3(ox - r, 0.0, oz - r), Vector3(ox + r, 0.0, oz - r),
			Vector3(ox + r, 0.0, oz + r), Vector3(ox - r, 0.0, oz + r),
		]
		for k in range(4):
			var a: Vector3 = corners[k]
			var b: Vector3 = corners[(k + 1) % 4]
			var at := a + Vector3.UP * h
			var bt := b + Vector3.UP * h
			_quad(st, a, b, bt, at)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = _lin(Color(0.32, 0.24, 0.17))
	mat.roughness = 0.85
	mat.metallic = 0.25
	st.set_material(mat)
	st.generate_normals()
	return st.commit()

# Low-poly 3D broadleaf tree: a tapered trunk under a canopy of a few
# overlapping green blobs. Vertex-coloured so the whole tree is one surface /
# one material, which keeps it cheap to instance across a chunk's MultiMesh.
func _tree_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_trunk_geo(st, _lin(Color(0.34, 0.23, 0.14)), 0.24, 0.16, 2.1)
	# Canopy: several offset, slightly-flattened spheres in varied greens.
	var g_dark := _lin(Color(0.15, 0.33, 0.13))
	var g_mid := _lin(Color(0.20, 0.42, 0.17))
	var g_light := _lin(Color(0.27, 0.50, 0.22))
	_add_blob(st, Vector3(0.0, 3.1, 0.0), 1.75, g_mid)
	_add_blob(st, Vector3(1.0, 2.7, 0.5), 1.25, g_dark)
	_add_blob(st, Vector3(-0.8, 2.9, -0.5), 1.3, g_light)
	_add_blob(st, Vector3(0.1, 4.0, -0.3), 1.2, g_mid)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.98
	st.set_material(mat)
	st.generate_normals()
	return st.commit()

func _tri_c(st: SurfaceTool, col: Color, a: Vector3, b: Vector3, c: Vector3) -> void:
	st.set_color(col); st.add_vertex(a)
	st.set_color(col); st.add_vertex(b)
	st.set_color(col); st.add_vertex(c)

# Tapered n-gon prism trunk from y=0 (radius r0) to y=h (radius r1).
func _add_trunk_geo(st: SurfaceTool, col: Color, r0: float, r1: float, h: float) -> void:
	var segs := 6
	for j in range(segs):
		var t0 := TAU * float(j) / segs
		var t1 := TAU * float(j + 1) / segs
		var b0 := Vector3(r0 * cos(t0), 0.0, r0 * sin(t0))
		var b1 := Vector3(r0 * cos(t1), 0.0, r0 * sin(t1))
		var u0 := Vector3(r1 * cos(t0), h, r1 * sin(t0))
		var u1 := Vector3(r1 * cos(t1), h, r1 * sin(t1))
		_tri_c(st, col, b0, u0, u1)
		_tri_c(st, col, b0, u1, b1)

# Low-poly sphere (slightly flattened vertically) for a foliage blob.
func _add_blob(st: SurfaceTool, center: Vector3, r: float, col: Color) -> void:
	var rings := 4
	var segs := 6
	for i in range(rings):
		var phi0 := PI * float(i) / rings
		var phi1 := PI * float(i + 1) / rings
		for j in range(segs):
			var th0 := TAU * float(j) / segs
			var th1 := TAU * float(j + 1) / segs
			var p00 := center + _sph(r, phi0, th0)
			var p01 := center + _sph(r, phi0, th1)
			var p10 := center + _sph(r, phi1, th0)
			var p11 := center + _sph(r, phi1, th1)
			_tri_c(st, col, p00, p10, p11)
			_tri_c(st, col, p00, p11, p01)

func _sph(r: float, phi: float, theta: float) -> Vector3:
	return Vector3(r * sin(phi) * cos(theta), r * cos(phi) * 0.85, r * sin(phi) * sin(theta))

# --- NPCs / traffic, spawned per chunk instead of once globally --------------

## Precomputes XZ bounding boxes for building footprints so repeated NPC
## spawn checks don't rescan vertices every attempt.
func _precompute_building_aabbs(buildings: Array) -> Array:
	var out: Array = []
	for b in buildings:
		var pts: Array = b["p"]
		if pts.size() < 3:
			continue
		var minx := INF; var maxx := -INF; var minz := INF; var maxz := -INF
		for p in pts:
			minx = minf(minx, p[0]); maxx = maxf(maxx, p[0])
			minz = minf(minz, p[1]); maxz = maxf(maxz, p[1])
		out.append({"pts": pts, "minx": minx, "maxx": maxx, "minz": minz, "maxz": maxz})
	return out

## Kathmandu's old-town blocks often have buildings flush against the street
## (no OSM sidewalk data to size a setback from), so a fixed sidewalk offset
## regularly lands inside a building footprint -- an NPC spawned there is
## stuck out of sight inside the walls. Reject those candidates instead.
func _point_inside_any_building(x: float, z: float, building_aabbs: Array) -> bool:
	for b in building_aabbs:
		if x < b["minx"] or x > b["maxx"] or z < b["minz"] or z > b["maxz"]:
			continue
		var pts: Array = b["pts"]
		var n := pts.size()
		var inside := false
		var j := n - 1
		for i in range(n):
			var xi: float = pts[i][0]; var zi: float = pts[i][1]
			var xj: float = pts[j][0]; var zj: float = pts[j][1]
			if ((zi > z) != (zj > z)) and (x < (xj - xi) * (z - zi) / (zj - zi + 0.0000001) + xi):
				inside = not inside
			j = i
		if inside:
			return true
	return false

## Real sidewalk/footway segments an NPC can walk directly (no synthetic
## offset needed -- the polyline already *is* the path a pedestrian follows).
func _footpath_segments(footpaths: Array) -> Array:
	var segs: Array = []
	for fp in footpaths:
		var pts: Array = fp["p"]
		for i in range(pts.size() - 1):
			segs.append({"ax": pts[i][0], "az": pts[i][1], "bx": pts[i + 1][0], "bz": pts[i + 1][1]})
	return segs

func _npc_spawn_points(roads: Array, footpaths: Array, buildings: Array, rng: RandomNumberGenerator) -> Array:
	if npc_scene == null:
		return []

	# Prefer real mapped sidewalks/footways; fall back to a synthetic offset
	# from the road centerline on streets OSM has no footway data for.
	var foot_segs := _footpath_segments(footpaths)
	var road_candidates: Array = []
	for r in roads:
		if float(r.get("w", 0.0)) >= 5.0 and r["p"].size() >= 2:
			road_candidates.append(r)
	if foot_segs.is_empty() and road_candidates.is_empty():
		return []

	var building_aabbs := _precompute_building_aabbs(buildings)
	var out: Array = []
	var attempts := 0
	var max_attempts := npcs_per_chunk * 12
	const FOOT_BIAS := 0.85  # chance to pick a real footpath over the synthetic offset, when both exist
	while out.size() < npcs_per_chunk and attempts < max_attempts:
		attempts += 1
		var pax: float; var paz: float; var pbx: float; var pbz: float

		if not foot_segs.is_empty() and (road_candidates.is_empty() or rng.randf() < FOOT_BIAS):
			var seg: Dictionary = foot_segs[rng.randi() % foot_segs.size()]
			pax = seg["ax"]; paz = seg["az"]; pbx = seg["bx"]; pbz = seg["bz"]
			if Vector2(pbx - pax, pbz - paz).length() < 1.0:
				continue
		else:
			var r: Dictionary = road_candidates[rng.randi() % road_candidates.size()]
			var pts: Array = r["p"]
			var idx := rng.randi() % (pts.size() - 1)
			var ax: float = pts[idx][0]
			var az: float = pts[idx][1]
			var bx: float = pts[idx + 1][0]
			var bz: float = pts[idx + 1][1]
			var dx := bx - ax
			var dz := bz - az
			var L := sqrt(dx * dx + dz * dz)
			if L < 1.0:
				continue
			var ux := dx / L
			var uz := dz / L
			var sx := uz
			var sz := -ux
			if rng.randf() < 0.5:
				sx = -sx
				sz = -sz
			var hw := _rw(r) * 0.5 + 0.8
			var off := hw + 1.0
			pax = ax + sx * off
			paz = az + sz * off
			pbx = bx + sx * off
			pbz = bz + sz * off

		if _point_inside_any_building(pax, paz, building_aabbs) or _point_inside_any_building(pbx, pbz, building_aabbs):
			continue
		var ya := _height_at(pax, paz)
		var yb := _height_at(pbx, pbz)
		out.append({
			"a": Vector3(pax, ya, paz),
			"b": Vector3(pbx, yb, pbz),
		})
	return out

func _traffic_lane_paths(roads: Array, rng: RandomNumberGenerator) -> Array:
	if traffic_scene == null:
		return []
	var candidates: Array = []
	for r in roads:
		var pts: Array = r["p"]
		if float(r.get("w", 0.0)) >= 6.0 and pts.size() >= 2:
			var p0: Array = pts[0]
			if Vector2(p0[0], p0[1]).distance_squared_to(Vector2(-936.0, 648.0)) > 82.0 * 82.0:
				candidates.append(r)
	if candidates.is_empty():
		return []
	var out: Array = []
	var attempts := 0
	var max_attempts := traffic_per_chunk * 6
	while out.size() < traffic_per_chunk and attempts < max_attempts:
		attempts += 1
		var r: Dictionary = candidates[rng.randi() % candidates.size()]
		var lane := _lane_path(r, rng.randf() < 0.5)
		if lane.size() < 2:
			continue
		out.append({"path": lane, "speed": rng.randf_range(4.0, 9.0)})
	return out

func _spawn_npcs_for_chunk(root: Node3D, spawns: Array) -> void:
	if npc_scene == null:
		return
	for s in spawns:
		var a: Vector3 = s["a"]
		if Vector2(a.x, a.z).distance_to(Vector2(-950.0, 659.0)) < 6.0:
			continue
		var npc = npc_scene.instantiate()
		npc.target_a = s["a"]
		npc.target_b = s["b"]
		root.add_child(npc)
		npc.position = npc.target_a
		if _wet_enabled and npc.has_method("set_rain"):
			npc.set_rain(true)

func _spawn_traffic_for_chunk(root: Node3D, paths: Array) -> void:
	if traffic_scene == null:
		return
	for p in paths:
		var car = traffic_scene.instantiate()
		car.path = p["path"]
		car.speed = p["speed"]
		root.add_child(car)
		car.global_position = p["path"][0]
		if _dusk_enabled and car.has_method("set_dusk"):
			car.set_dusk(true)

## Builds a lane-offset waypoint path (draped onto the terrain) that follows one
## side of a road's centerline, so traffic drives along real streets rather
## than a single straight segment.
func _lane_path(r: Dictionary, side_positive: bool) -> PackedVector3Array:
	var pts: Array = r["p"]
	var hw: float = _rw(r) * 0.5
	var lane_off: float = maxf(hw * 0.5, 1.2)
	var out := PackedVector3Array()
	var n := pts.size()
	for i in range(n):
		var ax: float = pts[i][0]
		var az: float = pts[i][1]
		var dx: float
		var dz: float
		if i < n - 1:
			dx = pts[i + 1][0] - ax
			dz = pts[i + 1][1] - az
		else:
			dx = ax - pts[i - 1][0]
			dz = az - pts[i - 1][1]
		var L := sqrt(dx * dx + dz * dz)
		if L < 0.01:
			continue
		var ux := dx / L
		var uz := dz / L
		var sx := uz
		var sz := -ux
		if not side_positive:
			sx = -sx
			sz = -sz
		var ox := ax + sx * lane_off
		var oz := az + sz * lane_off
		out.append(Vector3(ox, _height_at(ox, oz) + 0.05, oz))
	return out

# --- terrain heightmap (global, built once) ---------------------------------

func _load_terrain(terrain_path: String) -> void:
	var f := FileAccess.open(terrain_path, FileAccess.READ)
	if f == null:
		push_error("Terrain data not found at %s" % terrain_path)
		return
	var t: Dictionary = JSON.parse_string(f.get_as_text())
	f.close()
	_nx = int(t["nx"]); _nz = int(t["nz"])
	_minx = float(t["minx"]); _maxx = float(t["maxx"])
	_minz = float(t["minz"]); _maxz = float(t["maxz"])
	for v in t["h"]:
		_h.append(float(v) * height_scale)
	for v in _h:
		_hmax = maxf(_hmax, v)

## Public height query wrapper used by other systems (NPCs, etc.).
func height_at(x: float, z: float) -> float:
	var paving := _basantapur.paving_offset(x, z) if _basantapur and _basantapur.is_built() else 0.0
	return _height_at(x, z) + paving

## Height sampled with the SAME triangle split as the terrain mesh (a,b,c)/(a,c,d),
## so draped roads/buildings sit exactly on the rendered surface (not buried).
func _height_at(x: float, z: float) -> float:
	if _nx == 0:
		return 0.0
	var fx := clampf((x - _minx) / (_maxx - _minx), 0.0, 1.0) * float(_nx - 1)
	var fz := clampf((z - _minz) / (_maxz - _minz), 0.0, 1.0) * float(_nz - 1)
	var j0 := mini(int(floor(fx)), _nx - 2)
	var i0 := mini(int(floor(fz)), _nz - 2)
	var tx := fx - j0
	var tz := fz - i0
	var ha := _h[i0 * _nx + j0]
	var hb := _h[i0 * _nx + j0 + 1]
	var hc := _h[(i0 + 1) * _nx + j0 + 1]
	var hd := _h[(i0 + 1) * _nx + j0]
	if tz <= tx:
		return ha + (hb - ha) * tx + (hc - hb) * tz
	return ha + (hc - hd) * tx + (hd - ha) * tz

func _grid_pos(i: int, j: int) -> Vector3:
	var x := _minx + (_maxx - _minx) * float(j) / float(_nx - 1)
	var z := _minz + (_maxz - _minz) * float(i) / float(_nz - 1)
	return Vector3(x, _h[i * _nx + j], z)

func _level_basantapur_core_terrain() -> void:
	if _nx == 0 or _nz == 0:
		return
	var core_origin := BasantapurBuilder.CORE_ORIGIN
	var core_y := _height_at(-936.0, 648.0)
	for i in range(_nz):
		var z := _minz + (_maxz - _minz) * float(i) / float(_nz - 1)
		for j in range(_nx):
			var x := _minx + (_maxx - _minx) * float(j) / float(_nx - 1)
			var d := Vector2(x, z).distance_to(core_origin)
			if d < 195.0:
				var w := 1.0 - smoothstep(155.0, 195.0, d)
				var idx := i * _nx + j
				_h[idx] = lerpf(_h[idx], core_y, w)

func _build_terrain() -> void:
	if _nx == 0:
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var faces := PackedVector3Array()
	# Urban valley floor: warm weathered stone/earth in the city rising to
	# greener hillsides at higher elevation. COLOR.a carries how "urban" (paved)
	# the vertex is, so terrain.gdshader can lay real stone paving over the city
	# floor while keeping the hills earthy.
	var low := Color(0.47, 0.44, 0.39)
	var high := Color(0.28, 0.42, 0.21)
	for i in range(_nz - 1):
		for j in range(_nx - 1):
			var a := _grid_pos(i, j)
			var b := _grid_pos(i, j + 1)
			var c := _grid_pos(i + 1, j + 1)
			var d := _grid_pos(i + 1, j)
			var col := low.lerp(high, clampf(a.y / _hmax, 0.0, 1.0))
			# Per-cell tint break-up so the ground isn't a flat wash of colour.
			col = col.lerp(col.darkened(0.12), _hash01(a.x * 0.21 + a.z * 0.13))
			col.a = clampf(1.0 - (a.y - 26.0) / 90.0, 0.0, 1.0)
			_ctri(st, faces, col, a, b, c)
			_ctri(st, faces, col, a, c, d)
	var mat := ShaderMaterial.new()
	mat.shader = TERRAIN_SHADER
	var paving := _load_tex("res://assets/textures/paving-diff.jpg")
	if paving:
		mat.set_shader_parameter("paving_tex", paving)
	var land_cover := _load_tex("res://assets/textures/valley-land-cover.png")
	if land_cover:
		for surface_mat in [mat, _green_mat]:
			surface_mat.set_shader_parameter("land_cover_tex", land_cover)
			surface_mat.set_shader_parameter("land_cover_enabled", true)
			surface_mat.set_shader_parameter("terrain_origin", Vector2(_minx, _minz))
			surface_mat.set_shader_parameter("terrain_size", Vector2(_maxx - _minx, _maxz - _minz))
	st.set_material(mat)
	st.generate_normals()
	_add_mesh(st.commit())

	var body := StaticBody3D.new()
	add_child(body)
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)

# --- ocean + terrain skirt (beyond the fetched valley data) ------------------

func _build_ocean_and_skirt() -> void:
	if _nx == 0:
		return
	var sea_y := sea_level_offset

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# North edge (i = 0) and south edge (i = _nz - 1), full width.
	for j in range(_nx - 1):
		_skirt_quad(st, _grid_pos(0, j), _grid_pos(0, j + 1), Vector3(0, 0, -1), sea_y)
		_skirt_quad(st, _grid_pos(_nz - 1, j + 1), _grid_pos(_nz - 1, j), Vector3(0, 0, 1), sea_y)
	# West edge (j = 0) and east edge (j = _nx - 1), full height.
	for i in range(_nz - 1):
		_skirt_quad(st, _grid_pos(i + 1, 0), _grid_pos(i, 0), Vector3(-1, 0, 0), sea_y)
		_skirt_quad(st, _grid_pos(i, _nx - 1), _grid_pos(i + 1, _nx - 1), Vector3(1, 0, 0), sea_y)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = _lin(Color(0.3, 0.28, 0.24))
	mat.roughness = 1.0
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	st.set_material(mat)
	st.generate_normals()
	_add_mesh(st.commit())

	var cx := (_minx + _maxx) * 0.5
	var cz := (_minz + _maxz) * 0.5
	var e := ocean_extent
	var ost := SurfaceTool.new()
	ost.begin(Mesh.PRIMITIVE_TRIANGLES)
	ost.add_vertex(Vector3(cx - e, sea_y, cz - e))
	ost.add_vertex(Vector3(cx - e, sea_y, cz + e))
	ost.add_vertex(Vector3(cx + e, sea_y, cz + e))
	ost.add_vertex(Vector3(cx - e, sea_y, cz - e))
	ost.add_vertex(Vector3(cx + e, sea_y, cz + e))
	ost.add_vertex(Vector3(cx + e, sea_y, cz - e))
	var ocean_mat := ShaderMaterial.new()
	ocean_mat.shader = OCEAN_SHADER
	ost.set_material(ocean_mat)
	ost.generate_normals()
	_add_mesh(ost.commit())

## One skirt quad sloping from a real terrain edge vertex pair down to sea
## level over `skirt_falloff` metres, so the fetched data's edge isn't a cliff.
func _skirt_quad(st: SurfaceTool, edge_a: Vector3, edge_b: Vector3, out_dir: Vector3, sea_y: float) -> void:
	var far := skirt_falloff
	var outer_a := edge_a + out_dir * far
	outer_a.y = sea_y
	var outer_b := edge_b + out_dir * far
	outer_b.y = sea_y
	_quad(st, edge_a, edge_b, outer_b, outer_a)

# --- procedural textures ----------------------------------------------------

func _asphalt_texture() -> ImageTexture:
	var s := 64
	var img := Image.create_empty(s, s, false, Image.FORMAT_RGB8)
	for y in range(s):
		for x in range(s):
			var n := 0.82 + 0.18 * _hash01(float(x) * 1.7 + float(y) * 2.3)
			img.set_pixel(x, y, Color(n, n, n * 1.02))
	return ImageTexture.create_from_image(img)

## RGB = wall/frame/glass colour. A = 1.0 on glass pixels only, used by
## building.gdshader as a mask for per-window specular/emission variation.
func _window_texture() -> ImageTexture:
	# 4 x 4 crisp 128px bays (512 x 512): each bay = ~2.4 m wide x 3.0 m tall.
	# Alpha channel encodes surface class for building.gdshader:
	#   0.0 = wall surface, 0.5 = opaque frame/sill/mullion/shutter, 1.0 = glass.
	var s := 512
	var cell := 128
	var img := Image.create_empty(s, s, false, Image.FORMAT_RGBA8)
	var frame := Color(0.69, 0.65, 0.56, 0.50)
	var mullion := Color(0.45, 0.41, 0.32, 0.50)
	var sill := Color(0.85, 0.81, 0.73, 0.50)
	var lintel := Color(0.58, 0.54, 0.46, 0.50)
	var shutter := Color(0.24, 0.34, 0.32, 0.50)
	var lattice := Color(0.32, 0.21, 0.14, 0.50)
	var rail := Color(0.26, 0.27, 0.28, 0.50)
	var glass := Color(0.18, 0.24, 0.26, 1.0)
	var glass_warm := Color(0.24, 0.29, 0.30, 1.0)
	for y in range(s):
		for x in range(s):
			var gx := x / cell
			var gy := y / cell
			var cx := x % cell
			var cy := y % cell
			var h := _hash01(float(gx) * 3.17 + float(gy) * 9.73)
			var style := int(h * 8.0) % 8
			var px := Color(0.0, 0.0, 0.0, 0.0)
			if cy >= 18 and cy <= 22:
				px = lintel
			elif cy >= 102 and cy <= 107 and cx >= 24 and cx <= 104:
				px = sill
			if style < 7 and cx >= 30 and cx <= 98 and cy >= 28 and cy <= 101:
				if cx <= 35 or cx >= 93 or cy <= 33 or cy >= 97:
					px = frame
				elif (cx >= 62 and cx <= 66) or (cy >= 62 and cy <= 66):
					px = mullion
				elif style == 2 and (cx % 10 < 3 or cy % 10 < 3):
					px = lattice
				else:
					px = glass if style != 4 else glass_warm
				if style == 1 and (cx <= 38 or cx >= 90):
					px = shutter
			elif style == 7 and cy >= 44 and cy <= 102 and cx >= 22 and cx <= 106:
				if cy <= 50 or cy >= 96 or (cx % 12 < 3):
					px = rail
				elif cx >= 38 and cx <= 90 and cy >= 52 and cy <= 92:
					px = glass
			img.set_pixel(x, y, px)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

# --- helpers ----------------------------------------------------------------

func _add_mesh(mesh: Mesh) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	add_child(mi)

func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	st.add_vertex(a); st.add_vertex(b); st.add_vertex(c)
	st.add_vertex(a); st.add_vertex(c); st.add_vertex(d)

func _load_tex(res_path: String) -> Texture2D:
	if ResourceLoader.exists(res_path):
		var res := ResourceLoader.load(res_path) as Texture2D
		if res:
			return res
	var img := Image.load_from_file(ProjectSettings.globalize_path(res_path))
	if img == null or img.is_empty():
		return null
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

func _init_shared_materials() -> void:
	_wall_mat = ShaderMaterial.new()
	_wall_mat.shader = BUILDING_SHADER
	_wall_mat.set_shader_parameter("window_tex", _window_tex)
	var wall_diff := _load_tex("res://assets/textures/wall-diff.jpg")
	if wall_diff:
		_wall_mat.set_shader_parameter("brick_tex", wall_diff)
	var plaster_diff := _load_tex("res://assets/textures/plaster-diff.jpg")
	if plaster_diff:
		_wall_mat.set_shader_parameter("plaster_tex", plaster_diff)

	_roof_mat = StandardMaterial3D.new()
	_roof_mat.vertex_color_use_as_albedo = true
	_roof_mat.roughness = 0.95
	# Concrete roof decks get the same CC0 plaster scan as the facades so the
	# skyline reads as built-up, weathered surfaces from above, not flat polygons.
	if plaster_diff:
		_roof_mat.albedo_texture = plaster_diff
		_roof_mat.albedo_color = Color(2.0, 2.0, 2.0)
		_roof_mat.uv1_triplanar = true
		_roof_mat.uv1_scale = Vector3(0.16, 0.16, 0.16)
	# Footprint winding varies per source polygon, so the (x,z)->(x,top,z)
	# mapping isn't guaranteed to produce an upward-facing normal; disable
	# culling instead of relying on winding, or roofs vanish from above.
	_roof_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	_curb_mat = StandardMaterial3D.new()
	_curb_mat.albedo_color = _lin(Color(0.5, 0.5, 0.52))
	_curb_mat.roughness = 0.95
	_curb_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	_road_mat = ShaderMaterial.new()
	_road_mat.shader = ROAD_SHADER
	_road_mat.set_shader_parameter("asphalt_tex", _asphalt_tex)
	_road_mat.set_shader_parameter("uv_scale", Vector2(0.34, 0.34))

	_mark_mat = StandardMaterial3D.new()
	_mark_mat.albedo_color = _lin(Color(0.88, 0.87, 0.82))
	_mark_mat.roughness = 0.65
	_mark_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	_footpath_mat = StandardMaterial3D.new()
	_footpath_mat.vertex_color_use_as_albedo = true
	_footpath_mat.roughness = 0.92
	var pave := _load_tex("res://assets/textures/paving-diff.jpg")
	if pave:
		_footpath_mat.albedo_texture = pave
		_footpath_mat.albedo_color = Color(1.7, 1.7, 1.7)
		_footpath_mat.uv1_triplanar = true
		_footpath_mat.uv1_scale = Vector3(0.5, 0.5, 0.5)
	_footpath_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	_waterway_mat = ShaderMaterial.new()
	_waterway_mat.shader = WATERWAY_SHADER

	_green_mat = ShaderMaterial.new()
	_green_mat.shader = GREENS_SHADER

func _ribbon(st: SurfaceTool, pts: Array, hw: float, yoff: float, use_color := false, col := Color.WHITE, skip_basantapur := false) -> void:
	for i in range(pts.size() - 1):
		var ax: float = pts[i][0]
		var az: float = pts[i][1]
		var dx: float = pts[i + 1][0] - ax
		var dz: float = pts[i + 1][1] - az
		if skip_basantapur and _in_basantapur_plaza(ax + dx * 0.5, az + dz * 0.5):
			continue
		var L := sqrt(dx * dx + dz * dz)
		if L < 0.01:
			continue
		var ux := dx / L
		var uz := dz / L
		var sx := uz * hw   # perpendicular offset (road side)
		var sz := -ux * hw
		var start := -hw
		var stop := L + hw
		var n := int(ceil((stop - start) / 4.0))
		var step := (stop - start) / n
		var d := start
		var px := ax + ux * d
		var pz := az + uz * d
		var left := _ribbon_edge(px + sx, pz + sz, yoff)
		var right := _ribbon_edge(px - sx, pz - sz, yoff)
		for k in range(n):
			var d2 := d + step
			var qx := ax + ux * d2
			var qz := az + uz * d2
			var next_left := _ribbon_edge(qx + sx, qz + sz, yoff)
			var next_right := _ribbon_edge(qx - sx, qz - sz, yoff)
			if use_color:
				st.set_color(col)
			_ribbon_vertex(st, left, 0.0, d)
			_ribbon_vertex(st, right, 1.0, d)
			_ribbon_vertex(st, next_right, 1.0, d2)
			_ribbon_vertex(st, left, 0.0, d)
			_ribbon_vertex(st, next_right, 1.0, d2)
			_ribbon_vertex(st, next_left, 0.0, d2)
			d = d2
			left = next_left
			right = next_right

func _ribbon_vertex(st: SurfaceTool, position: Vector3, across: float, along: float) -> void:
	st.set_uv(Vector2(across, along))
	st.add_vertex(position)

func _ribbon_edge(x: float, z: float, offset: float) -> Vector3:
	return Vector3(x, _height_at(x, z) + offset, z)

func _ctri(st: SurfaceTool, faces: PackedVector3Array, col: Color, a: Vector3, b: Vector3, c: Vector3) -> void:
	st.set_color(col); st.add_vertex(a)
	st.set_color(col); st.add_vertex(b)
	st.set_color(col); st.add_vertex(c)
	faces.push_back(a); faces.push_back(b); faces.push_back(c)

## Same as _ctri but stows each vertex's 0..1 base-to-roof height fraction in
## COLOR.a, which building.gdshader reads to fade grime/AO in toward the base.
## CUSTOM0 carries (building base Y, building height) so the shader can place
## storey bands and shopfronts in metres above each building's own footing.
func _wall_tri(st: SurfaceTool, faces: PackedVector3Array, col: Color, a: Vector3, b: Vector3, c: Vector3, base: float, top: float, cbase := INF, cheight := 0.0) -> void:
	if cbase == INF:
		cbase = base
		cheight = top - base
	var span := maxf(top - base, 0.001)
	var custom := Color(cbase, maxf(cheight, 0.001), 0.0, 0.0)
	st.set_custom(0, custom)
	st.set_color(Color(col.r, col.g, col.b, clampf((a.y - base) / span, 0.0, 1.0))); st.add_vertex(a)
	st.set_color(Color(col.r, col.g, col.b, clampf((b.y - base) / span, 0.0, 1.0))); st.add_vertex(b)
	st.set_color(Color(col.r, col.g, col.b, clampf((c.y - base) / span, 0.0, 1.0))); st.add_vertex(c)
	faces.push_back(a); faces.push_back(b); faces.push_back(c)

func _hash01(v: float) -> float:
	var q := sin(v * 12.9898) * 43758.5453
	return q - floor(q)

## Authored colours above are sRGB; StandardMaterial3D albedo and vertex colours
## are consumed as linear, so converting keeps plaster/stone from reading as
## near-white under the game's lighting.
func _lin(c: Color) -> Color:
	return Color(pow(c.r, 2.2), pow(c.g, 2.2), pow(c.b, 2.2), c.a)

## Start on New Road right in front of Bishal Bazaar & Juddha Shamsher Statue
## (verified clear of all building footprints).
const START_TARGET := Vector2(-686.3, 707.2)

func _gate_spawn(roads: Array) -> Dictionary:
	var best_d := INF
	var best := {}
	for r in roads:
		if float(r["w"]) < 3.0:
			continue
		var pts: Array = r["p"]
		for i in range(pts.size() - 1):
			var p: Array = pts[i]
			var dx: float = p[0] - START_TARGET.x
			var dz: float = p[1] - START_TARGET.y
			var d: float = dx * dx + dz * dz
			if d < best_d:
				best_d = d
				var nx: Array = pts[i + 1]
				best = {"pos": [p[0], p[1]], "dir": [nx[0] - p[0], nx[1] - p[1]]}
	return best

## Parks the car at the chosen start point and stands the player a few
## metres off to its side, facing the same way -- the player starts on foot
## by default (see main.gd), so the camera framing itself is main.gd's job,
## done once both nodes below are in their final places.
func _place_start(spawn: Dictionary) -> void:
	if spawn.is_empty():
		return
	var x: float = spawn["pos"][0]
	var z: float = spawn["pos"][1]
	var travel := Vector3(spawn["dir"][0], 0.0, spawn["dir"][1]).normalized()
	var z_axis := -travel
	var x_axis := Vector3.UP.cross(z_axis).normalized()

	var car := get_node_or_null(car_path)
	if car is Node3D:
		var car_pos := Vector3(x, _height_at(x, z) + 1.0, z)
		car.global_transform = Transform3D(Basis(x_axis, Vector3.UP, z_axis), car_pos)
		if "linear_velocity" in car:
			car.linear_velocity = Vector3.ZERO
			car.angular_velocity = Vector3.ZERO

	var player := get_node_or_null(player_path)
	if player is Node3D:
		var px := x + x_axis.x * 2.6
		var pz := z + x_axis.z * 2.6
		player.global_transform = Transform3D(Basis(x_axis, Vector3.UP, z_axis), Vector3(px, _height_at(px, pz), pz))
