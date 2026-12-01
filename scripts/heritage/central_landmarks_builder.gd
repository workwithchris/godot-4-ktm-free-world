class_name CentralLandmarksBuilder
## Builds the outer Basantapur / Central Kathmandu landmarks:
## Ranipokhari, Ghantaghar, Dharahara Precinct, Shree Gha Vihar,
## Juddha Shamsher Statue, Bhugol Park Memorial, and Pedestrian Skybridges.

static func build(data: Dictionary, mats: HeritageMaterials, height_fn: Callable) -> Node3D:
	var root := Node3D.new()
	root.name = "CentralLandmarks"

	var start := root.get_child_count()
	if data.get("ranipokhari") != null:
		_build_ranipokhari(root, data, mats, height_fn)
	_install_web_landmark(root, "rani", start)

	start = root.get_child_count()
	if data.get("ghantaghar") != null:
		_build_ghantaghar(root, data["ghantaghar"], mats, height_fn)
	_install_web_landmark(root, "ghantaghar", start)

	start = root.get_child_count()
	if data.get("dharahara") != null:
		_build_dharahara(root, data["dharahara"], data.get("dharahara_skylight"), data.get("sundhara_hiti"), mats, height_fn)
	if data.get("dharahara_park") != null:
		_build_dharahara_park(root, data, mats, height_fn)
	_install_web_landmark(root, "dharahara", start)

	start = root.get_child_count()
	for tp in data.get("tundikhel", []):
		_build_tundikhel(root, tp, mats, height_fn)
	_build_tundikhel_details(root, data, mats, height_fn)
	_install_web_landmark(root, "tundikhel", start)

	start = root.get_child_count()
	if _install_web_landmark(root, "ratna", start):
		_build_web_ratna_collisions(root, height_fn)
	elif data.get("ratnapark") != null:
		_build_ratnapark(root, data, mats, height_fn)

	if data.get("peoples_plaza") != null:
		_build_peoples_plaza(root, data["peoples_plaza"], mats, height_fn)
	if data.get("shree_gha") != null:
		_build_shree_gha(root, data["shree_gha"], mats, height_fn)
	if data.get("juddha_shamsher") != null:
		_build_juddha(root, data["juddha_shamsher"], mats, height_fn)
	if data.get("bhugol_park") != null:
		_build_bhugol(root, data["bhugol_park"], mats, height_fn)
	for sb in data.get("skybridges", []):
		_build_skybridge(root, sb, mats, height_fn)
	if data.get("new_road_gate") != null:
		_build_new_road_gate(root, data["new_road_gate"], mats, height_fn)
	if data.get("sankata_court") != null:
		_build_sankata(root, data["sankata_court"], data.get("sankata_temple"), mats, height_fn)
	if data.get("mahankal_pt") != null:
		_build_pagoda_shrine(root, data["mahankal_pt"], 2, 7.6, mats, height_fn, "MahankalThan")
	if data.get("annapurna_pt") != null:
		_build_pagoda_shrine(root, data["annapurna_pt"], 2, 6.8, mats, height_fn, "AnnapurnaAsan")

	return root

static func _install_web_landmark(root: Node3D, asset: String, first_fallback: int) -> bool:
	var asset_path := "res://assets/models/nexperience/%s.glb" % asset
	if not ResourceLoader.exists(asset_path, "PackedScene"):
		return false
	var scene := load(asset_path) as PackedScene
	if scene == null:
		return false
	var landmark := scene.instantiate() as Node3D
	if landmark == null:
		return false
	# Visibility is separate from physics, so the authored game collisions stay active.
	for i in range(first_fallback, root.get_child_count()):
		(root.get_child(i) as Node3D).hide()
	landmark.name = "Web_" + asset
	root.add_child(landmark)
	return true


static func _build_web_ratna_collisions(root: Node3D, height_fn: Callable) -> void:
	var points: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/landmarks/ratna-trees.json"))
	if not points is Array:
		return
	for tree in points:
		_cylinder_collision(root, tree[2], 3.2, _at(_point(tree), height_fn, 1.6))

static func _build_ranipokhari(root: Node3D, data: Dictionary, mats: HeritageMaterials, height_fn: Callable) -> void:
	var poly: Array = data["ranipokhari"]
	if poly.size() < 3:
		return
	var g := Node3D.new()
	g.name = "Ranipokhari"
	root.add_child(g)

	var c := _centroid(data.get("rani_island", poly))
	var base := _min_height(poly, height_fn)
	var water_y := base + 0.15

	# Water surface
	var st_w := SurfaceTool.new(); st_w.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pv := PackedVector2Array()
	for p in poly:
		pv.append(Vector2(p[0], p[1]))
	var idx := Geometry2D.triangulate_polygon(pv)
	for k in range(0, idx.size(), 3):
		for m in [k, k + 1, k + 2]:
			var v := pv[idx[m]]
			st_w.add_vertex(Vector3(v.x, water_y, v.y))
	st_w.set_material(mats.water_pond); st_w.generate_normals()
	_add_mi(g, st_w.commit(), "PondWater")

	# Brick embankment wall around the pond
	var st_b := SurfaceTool.new(); st_b.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(poly.size()):
		var a: Array = poly[i]
		var b: Array = poly[(i + 1) % poly.size()]
		var a0 := Vector3(a[0], base - 0.5, a[1])
		var b0 := Vector3(b[0], base - 0.5, b[1])
		var at := Vector3(a[0], water_y + 0.65, a[1])
		var bt := Vector3(b[0], water_y + 0.65, b[1])
		st_b.add_vertex(a0); st_b.add_vertex(at); st_b.add_vertex(bt)
		st_b.add_vertex(a0); st_b.add_vertex(bt); st_b.add_vertex(b0)
	st_b.set_material(mats.newar_brick); st_b.generate_normals()
	_add_mi(g, st_b.commit(), "Embankment")

	# The mapped crossing enters from the west through the pond's notch.
	var bridge := _polygon(data.get("rani_causeway", []))
	if bridge.size() == 2:
		var length := bridge[0].distance_to(bridge[1])
		var mid := (bridge[0] + bridge[1]) * 0.5
		var crossing := Node3D.new()
		g.add_child(crossing)
		crossing.position = Vector3(mid.x, water_y, mid.y)
		crossing.rotation.y = -(bridge[1] - bridge[0]).angle()
		_add_box(crossing, Vector3(length, 0.55, 4.2), Vector3(0, 0.35, 0), mats.newar_brick)
		for side in [-1.95, 1.95]:
			_add_box(crossing, Vector3(length, 0.18, 0.27), Vector3(0, 1.16, side), mats.plaster)
			for offset in range(2, int(length), 2):
				_add_box(crossing, Vector3(0.22, 0.62, 0.24), Vector3(offset - length * 0.5, 0.81, side), mats.stone)
	var shore := _polygon(poly)
	shore.append(shore[0])
	_walk(g, shore, 0.62, mats.stone, height_fn, 0.32, "PondCoping")

	# Central island & Balgopaleshwar temple (multi-tiered Newari/Shikhara crown)
	_add_box(g, Vector3(16.0, 1.1, 16.0), Vector3(c.x, water_y + 0.3, c.y), mats.newar_brick)
	_add_box(g, Vector3(10.8, 0.35, 10.8), Vector3(c.x, water_y + 1.0, c.y), mats.stone)
	_add_box(g, Vector3(9.5, 4.2, 9.5), Vector3(c.x, water_y + 3.2, c.y), mats.plaster)
	_add_box(g, Vector3(10.6, 0.30, 10.6), Vector3(c.x, water_y + 5.35, c.y), mats.clay_tile)
	_add_box(g, Vector3(6.4, 2.2, 6.4), Vector3(c.x, water_y + 6.5, c.y), mats.plaster)
	_add_cyl(g, 0.4, 5.2, 3.8, Vector3(c.x, water_y + 8.6, c.y), mats.plaster, 8)
	_add_cyl(g, 0.08, 0.45, 1.5, Vector3(c.x, water_y + 11.1, c.y), mats.gold)

static func _build_ghantaghar(root: Node3D, pos: Array, mats: HeritageMaterials, height_fn: Callable) -> void:
	var x := float(pos[0]); var z := float(pos[1])
	var y: float = height_fn.call(x, z)
	var g := Node3D.new()
	g.name = "Ghantaghar"
	g.position = Vector3(x, y, z)
	root.add_child(g)

	_add_box(g, Vector3(9.0, 0.5, 9.0), Vector3(0, 0.25, 0), mats.stone)
	_add_box(g, Vector3(8.2, 3.7, 8.2), Vector3(0, 2.35, 0), mats.plaster)
	for cy in [0.7, 3.9, 4.35, 19.6]:
		_add_box(g, Vector3(8.5, 0.22, 8.5) if cy < 5.0 else Vector3(6.6, 0.28, 6.6), Vector3(0, cy, 0), mats.stone)
	# Corner pilasters & flanking Tri-Chandra / Jamal colonnade wings
	for sx in [-3.95, 3.95]:
		for sz in [-3.95, 3.95]:
			_add_box(g, Vector3(0.55, 4.1, 0.55), Vector3(sx, 2.35, sz), mats.plaster)
	for wx in [-12.5, 12.5]:
		_add_box(g, Vector3(14.0, 6.8, 7.6), Vector3(wx, 3.4, 0), mats.plaster)
		_add_box(g, Vector3(14.4, 0.45, 8.0), Vector3(wx, 7.0, 0), mats.clay_tile)

	# Tapering 4-sided white shaft
	_add_cyl(g, 4.0, 5.25, 19.6, Vector3(0, 14.2, 0), mats.plaster, 4, PI / 4.0)

	# 4 clock dials + vertical ochre recesses
	for face in range(4):
		var f := Node3D.new()
		f.rotation.y = float(face) * PI * 0.5
		g.add_child(f)
		for px in [-1.08, 0.0, 1.08]:
			_add_box(f, Vector3(0.61, 13.3, 0.12), Vector3(px, 12.55, 3.25), mats.ochre)
		var dial := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 1.3; cm.bottom_radius = 1.3; cm.height = 0.12; cm.radial_segments = 24
		cm.material = mats.clock_dial
		dial.mesh = cm
		dial.position = Vector3(0, 21.85, 3.06)
		dial.rotation.x = PI * 0.5
		f.add_child(dial)
		var bezel := Node3D.new()
		f.add_child(bezel)
		bezel.position = Vector3(0, 21.85, 3.16)
		bezel.rotation.x = PI * 0.5
		_ring(bezel, Vector3.ZERO, 1.30, 0.075, mats.stone)
		_add_box(f, Vector3(2.6, 1.65, 0.12), Vector3(0, 1.33, 4.15), mats.dark_shrine)

	# Octagonal belfry + spire
	_add_cyl(g, 4.15, 4.3, 0.8, Vector3(0, 24.2, 0), mats.plaster, 8)
	for i in range(8):
		var a := float(i) * PI * 0.25
		_add_box(g, Vector3(0.28, 2.35, 0.28), Vector3(sin(a) * 3.65, 25.9, cos(a) * 3.65), mats.plaster)
	_add_cyl(g, 0.7, 4.95, 1.35, Vector3(0, 27.88, 0), mats.stone, 8)
	_add_cyl(g, 0.0, 0.18, 0.8, Vector3(0, 28.96, 0), mats.gold, 8)

static func _build_dharahara(root: Node3D, pos: Array, skylight_poly: Variant, hiti_poly: Variant, mats: HeritageMaterials, height_fn: Callable) -> void:
	var x := float(pos[0]); var z := float(pos[1])
	var y: float = height_fn.call(x, z)
	var g := Node3D.new()
	g.name = "Dharahara"
	g.position = Vector3(x, y, z)
	root.add_child(g)

	# 82 m reconstructed Dharahara tower matching basantapur-district.js
	_add_cyl(g, 13.5, 13.8, 0.7, Vector3(0, 0.35, 0), mats.stone, 32)
	_cylinder_collision(g, 10.9, 11.0, Vector3(0, 5.5, 0))
	_add_cyl(g, 10.5, 11.5, 1.2, Vector3(0, 0.6, 0), mats.stone, 32)
	_add_cyl(g, 8.9, 10.0, 3.0, Vector3(0, 2.7, 0), mats.plaster, 32)
	_add_cyl(g, 6.4, 8.1, 68.0, Vector3(0, 38.2, 0), mats.plaster, 32)
	for level in range(9):
		var ly := 8.0 + float(level) * 7.1
		var r := 8.1 - ((ly - 4.2) / 68.0) * 1.7
		_add_cyl(g, r + 0.22, r + 0.3, 0.28, Vector3(0, ly, 0), mats.plaster, 48)
		for face in range(4):
			var angle := face * PI * 0.5 + (level % 2) * PI * 0.25
			var direction := Vector3(sin(angle), 0, cos(angle))
			var window := Node3D.new()
			g.add_child(window)
			window.position = direction * (r + 0.04) + Vector3.UP * (ly + 2.4)
			window.rotation.x = PI * 0.5
			window.rotation.y = angle
			_add_cyl(window, 0.43, 0.43, 0.16, Vector3.ZERO, mats.plaster, 16)
			_add_cyl(window, 0.31, 0.31, 0.10, Vector3.UP * 0.09, mats.dark_shrine, 16)
	_add_cyl(g, 9.0, 9.0, 0.5, Vector3(0, 70.3, 0), mats.plaster, 32)
	_add_cyl(g, 7.3, 7.4, 4.6, Vector3(0, 73.3, 0), mats.plaster, 32)
	_ring(g, Vector3(0, 70.76, 0), 8.75, 0.10, mats.plaster)
	_ring(g, Vector3(0, 72.10, 0), 8.75, 0.10, mats.plaster)
	for i in range(60):
		var angle := TAU * i / 60.0
		_add_box(g, Vector3(0.11, 1.33, 0.11), Vector3(sin(angle) * 8.75, 71.43, cos(angle) * 8.75), mats.plaster)
	var dome := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 7.4; sm.height = 4.15; sm.is_hemisphere = true
	sm.radial_segments = 48; sm.rings = 20
	sm.material = mats.plaster
	dome.mesh = sm; dome.position = Vector3(0, 77.65, 0)
	g.add_child(dome)
	_add_cyl(g, 0.16, 0.7, 2.3, Vector3(0, 80.8, 0), mats.gold, 16)

	if skylight_poly is Array and skylight_poly.size() >= 3:
		var c := _centroid(skylight_poly)
		var sy: float = height_fn.call(c.x, c.y)
		var rad := 0.0
		for p in skylight_poly:
			rad = maxf(rad, c.distance_to(Vector2(p[0], p[1])))
		rad = clampf(rad, 4.0, 14.0)
		_add_cyl(root, rad, rad, 0.4, Vector3(c.x, sy + 0.2, c.y), mats.stone, 24)
		_cylinder_collision(root, rad, 2.2, Vector3(c.x, sy + 1.1, c.y))
		_add_cyl(root, 0.05, rad, 9.6, Vector3(c.x, sy + 5.2, c.y), mats.glass_skylight, 48)
		for row in range(8):
			var fraction := float(row) / 8.0
			_ring(root, Vector3(c.x, sy + 0.4 + 9.6 * fraction, c.y), rad * (1.0 - fraction), 0.045, mats.steel)
		var tip := Vector3(c.x, sy + 10.0, c.y)
		for rib in range(16):
			var angle := TAU * rib / 16.0
			var foot := Vector3(c.x + cos(angle) * rad, sy + 0.4, c.y + sin(angle) * rad)
			var bar := MeshInstance3D.new()
			var beam := BoxMesh.new()
			beam.size = Vector3(0.07, 0.07, foot.distance_to(tip))
			beam.material = mats.steel
			bar.mesh = beam
			root.add_child(bar)
			bar.position = (foot + tip) * 0.5
			bar.basis = Basis.looking_at(tip - bar.position)

	# Sunken stone-spout basin (Sundhara Hiti) beside Dharahara
	if hiti_poly is Array and hiti_poly.size() >= 3:
		var hc := _centroid(hiti_poly)
		var hy: float = float(height_fn.call(hc.x, hc.y))
		var wall := Node3D.new()
		wall.name = "SundharaHiti"
		wall.position = Vector3(hc.x, hy, hc.y)
		root.add_child(wall)
		_add_box(wall, Vector3(14.0, 0.3, 10.0), Vector3(0, 0.15, 0), mats.stone)
		_add_box(wall, Vector3(12.0, 1.5, 0.4), Vector3(0, 0.75, -4.6), mats.stone)
		for j in range(5):
			var xx := (float(j) - 2.0) * 2.1
			_add_box(wall, Vector3(0.7, 0.9, 0.15), Vector3(xx, 0.9, -4.3), mats.plaster)
			_add_cyl(wall, 0.08, 0.12, 0.55, Vector3(xx, 0.75, -3.95), mats.gold, 8)

static func _build_peoples_plaza(root: Node3D, poly: Array, mats: HeritageMaterials, height_fn: Callable) -> void:
	if poly.size() < 3:
		return
	var base := _min_height(poly, height_fn) - 0.3
	var top := base + 14.0
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(poly.size()):
		var a: Array = poly[i]; var b: Array = poly[(i + 1) % poly.size()]
		var a0 := Vector3(a[0], base, a[1]); var b0 := Vector3(b[0], base, b[1])
		var at := Vector3(a[0], top, a[1]); var bt := Vector3(b[0], top, b[1])
		st.add_vertex(a0); st.add_vertex(at); st.add_vertex(bt)
		st.add_vertex(a0); st.add_vertex(bt); st.add_vertex(b0)
	st.set_material(mats.plaster); st.generate_normals()
	_add_mi(root, st.commit(), "PeoplesPlaza")

static func _build_shree_gha(root: Node3D, pos: Array, mats: HeritageMaterials, height_fn: Callable) -> void:
	var x := float(pos[0]); var z := float(pos[1])
	var y: float = height_fn.call(x, z)
	var g := Node3D.new()
	g.name = "ShreeGhaVihar"
	g.position = Vector3(x, y, z)
	root.add_child(g)

	_add_box(g, Vector3(14.8, 0.35, 14.8), Vector3(0, 0.175, 0), mats.newar_brick)
	_add_box(g, Vector3(14.1, 0.45, 14.1), Vector3(0, 0.575, 0), mats.newar_brick)
	_add_box(g, Vector3(13.3, 0.50, 13.3), Vector3(0, 1.05, 0), mats.newar_brick)
	_add_cyl(g, 5.6, 5.8, 1.7, Vector3(0, 2.15, 0), mats.plaster, 24)
	var dome := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 5.45; sm.height = 8.4; sm.radial_segments = 24; sm.rings = 12
	sm.material = mats.plaster
	dome.mesh = sm
	dome.position = Vector3(0, 2.9, 0)
	g.add_child(dome)
	_add_box(g, Vector3(2.8, 1.6, 2.8), Vector3(0, 7.6, 0), mats.gold)
	_add_cyl(g, 0.1, 1.4, 3.2, Vector3(0, 10.0, 0), mats.gold, 12)

static func _build_juddha(root: Node3D, pos: Array, mats: HeritageMaterials, height_fn: Callable) -> void:
	var x := float(pos[0]); var z := float(pos[1])
	var y: float = height_fn.call(x, z)
	var g := Node3D.new()
	g.name = "JuddhaShamsherStatue"
	g.position = Vector3(x, y, z)
	root.add_child(g)

	_add_box(g, Vector3(4.6, 0.4, 4.6), Vector3(0, 0.2, 0), mats.stone)
	_add_box(g, Vector3(3.2, 3.6, 3.2), Vector3(0, 2.2, 0), mats.stone)
	_add_box(g, Vector3(1.1, 2.2, 0.9), Vector3(0, 5.1, 0), mats.bronze)

static func _build_bhugol(root: Node3D, pos: Array, mats: HeritageMaterials, height_fn: Callable) -> void:
	var x := float(pos[0]); var z := float(pos[1])
	var y: float = height_fn.call(x, z)
	var g := Node3D.new()
	g.name = "BhugolParkMemorial"
	g.position = Vector3(x, y, z)
	root.add_child(g)

	for i in range(3):
		var r := 3.2 - float(i) * 0.45
		_add_cyl(g, r, r, 0.22, Vector3(0, 0.11 + float(i) * 0.22, 0), mats.stone, 16)
	_add_cyl(g, 0.88, 1.06, 3.5, Vector3(0, 2.96, 0), mats.stone, 6)
	var globe := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.93; sm.height = 1.86; sm.radial_segments = 16; sm.rings = 10
	sm.material = mats.stone
	globe.mesh = sm
	globe.position = Vector3(0, 6.02, 0)
	g.add_child(globe)
	_add_cyl(g, 0.22, 0.3, 0.9, Vector3(0, 7.5, 0), mats.bronze, 8)

static func _build_tundikhel(root: Node3D, poly: Array, mats: HeritageMaterials, height_fn: Callable) -> void:
	if poly.size() < 3:
		return
	var g := Node3D.new()
	g.name = "Tundikhel"
	root.add_child(g)
	_ground(g, _polygon(poly), _grass_material(), height_fn, 0.18, "GrassGround")
	for i in range(poly.size()):
		var a := Vector2(poly[i][0], poly[i][1])
		var b := Vector2(poly[(i + 1) % poly.size()][0], poly[(i + 1) % poly.size()][1])
		var length := a.distance_to(b)
		if length < 2.0:
			continue
		var mid := (a + b) * 0.5
		var my: float = float(height_fn.call(mid.x, mid.y))
		var curb := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(length, 0.35, 0.25); bm.material = mats.stone
		curb.mesh = bm; curb.position = Vector3(mid.x, my + 0.18, mid.y)
		curb.rotation.y = -atan2(b.y - a.y, b.x - a.x)
		g.add_child(curb)
		# Wrought-iron perimeter fence rail atop stone curb
		var rail := MeshInstance3D.new()
		var rm := BoxMesh.new(); rm.size = Vector3(length, 0.08, 0.06); rm.material = mats.steel
		rail.mesh = rm; rail.position = Vector3(mid.x, my + 1.15, mid.y)
		rail.rotation.y = curb.rotation.y
		g.add_child(rail)
static func _build_tundikhel_details(root: Node3D, data: Dictionary, mats: HeritageMaterials, height_fn: Callable) -> void:
	var grounds := Node3D.new()
	grounds.name = "TundikhelParadeGround"
	root.add_child(grounds)
	var tarmac := _color_material(Color("#4d4f4e"))
	var dirt := _color_material(Color("#b5a17a"))
	var mint := _color_material(Color("#609d7a"))
	var yellow := _color_material(Color("#e2b23a"))
	var green_roof := _color_material(Color("#314b40"))
	for road in data.get("tundikhel_parade", []):
		var line := _polygon(road[1])
		_walk(grounds, line, road[0], tarmac, height_fn, 0.26, "ParadeRoad")
		var length := line[0].distance_to(line[1])
		var dash := SurfaceTool.new()
		dash.begin(Mesh.PRIMITIVE_TRIANGLES)
		for d in range(3, int(length) - 3, 6):
			_walk_segment(dash, line[0].lerp(line[1], d / length), line[0].lerp(line[1], (d + 2.6) / length), 0.18, height_fn, 0.28)
		_finish_surface(grounds, dash, yellow, "ParadeRoadMarkings")
	if data.has("tundikhel_track"):
		var center := _point(data["tundikhel_track"])
		_walk(grounds, _ellipse(center, 21.0, 21.0), 2.6, dirt, height_fn, 0.26, "RunningTrack")
		_walk(grounds, _polygon(data["tundikhel_dirt_path"]), 3.2, dirt, height_fn, 0.26, "KantipathDirtWalk")
	for stand in data.get("tundikhel_stands", []):
		var poly := _polygon(stand["poly"])
		if poly.size() < 3:
			continue
		var frame := Node3D.new()
		frame.name = "SainikManch" if stand["kind"] == "sainik" else "TundikhelGrandstand"
		var axis := Vector2.RIGHT
		var longest := 0.0
		for i in range(poly.size()):
			var edge := poly[(i + 1) % poly.size()] - poly[i]
			if edge.length_squared() > longest:
				longest = edge.length_squared()
				axis = edge.normalized()
		if axis.x < 0.0:
			axis = -axis
		var side := Vector2(-axis.y, axis.x)
		var bounds := Rect2(Vector2(poly[0].dot(axis), poly[0].dot(side)), Vector2.ZERO)
		for point in poly:
			bounds = bounds.expand(Vector2(point.dot(axis), point.dot(side)))
		var center := axis * bounds.get_center().x + side * bounds.get_center().y
		grounds.add_child(frame)
		frame.position = _at(center, height_fn, 0.0)
		frame.rotation.y = -axis.angle()
		var w := bounds.size.x
		var d := bounds.size.y
		if stand["kind"] == "khula":
			_add_box(frame, Vector3(w, 3.2, d), Vector3(0, 1.6, 0), mats.plaster)
			_box_collision(frame, Vector3(w, 3.2, d), Vector3(0, 1.6, 0))
			_hip_roof(frame, w + 0.7, d + 0.7, 3.2, 1.4, green_roof)
			continue
		var ceremonial: bool = stand["kind"] == "sainik"
		var plinth := 1.2 if ceremonial else 0.45
		_add_box(frame, Vector3(w, plinth, d), Vector3(0, plinth * 0.5, 0), mats.plaster)
		_box_collision(frame, Vector3(w, plinth, d), Vector3(0, plinth * 0.5, 0))
		for row in range(5):
			var z := d * (0.24 - row * 0.13)
			var y := plinth + row * 0.32
			_add_box(frame, Vector3(w - 0.6, y, d * 0.14), Vector3(0, y * 0.5, z), mats.stone)
			_add_box(frame, Vector3(w - 1.3, 0.28, 0.24), Vector3(0, y + 0.22, z), mats.vermilion)
		var post_count := maxi(3, int(w / 4.0))
		for i in range(post_count):
			var x := lerpf(-w * 0.47, w * 0.47, float(i) / (post_count - 1))
			for z in [-d * 0.43, d * 0.43]:
				_add_box(frame, Vector3(0.35, 5.5, 0.35), Vector3(x, 2.75, z), mint if ceremonial else mats.steel)
		_add_box(frame, Vector3(w, 0.45, 0.22), Vector3(0, 0.23, d * 0.48), mint)
		_add_box(frame, Vector3(w * 0.75, 0.55, 0.10), Vector3(0, 5.14, d * 0.48), mats.vermilion)
		_hip_roof(frame, w + 1.2, d + 1.0, 5.5, 1.25, yellow if ceremonial else green_roof)

static func _build_skybridge(root: Node3D, pts: Array, mats: HeritageMaterials, height_fn: Callable) -> void:
	if pts.size() < 2:
		return
	var g := Node3D.new()
	g.name = "Skybridge"
	root.add_child(g)
	var deck_h := 5.8
	var y: float = float(height_fn.call(float(pts[0][0]), float(pts[0][1]))) + deck_h
	for i in range(pts.size() - 1):
		var a := Vector2(pts[i][0], pts[i][1])
		var b := Vector2(pts[i + 1][0], pts[i + 1][1])
		var length := a.distance_to(b)
		if length < 1.0:
			continue
		var mid := (a + b) * 0.5
		var yaw := -atan2(b.y - a.y, b.x - a.x)
		var seg := Node3D.new()
		seg.position = Vector3(mid.x, y, mid.y)
		seg.rotation.y = yaw
		g.add_child(seg)
		# Deck slab + safety railings + vertical pickets
		_add_box(seg, Vector3(length, 0.34, 2.9), Vector3.ZERO, mats.stone)
		for side in [-1.0, 1.0]:
			_add_box(seg, Vector3(length, 0.10, 0.10), Vector3(0, 1.18, side * 1.32), mats.steel)
			_add_box(seg, Vector3(length, 0.06, 0.06), Vector3(0, 0.65, side * 1.32), mats.steel)
		var posts := maxi(2, int(floor(length / 2.2)))
		for pi in range(posts + 1):
			var px := -length * 0.5 + length * (float(pi) / float(posts))
			for side in [-1.0, 1.0]:
				_add_box(seg, Vector3(0.08, 1.25, 0.08), Vector3(px, 0.62, side * 1.32), mats.steel)
		# Roof canopy & supporting steel uprights
		var roof_posts := maxi(2, int(floor(length / 5.0)))
		for rpi in range(roof_posts + 1):
			var rx := -length * 0.5 + length * (float(rpi) / float(roof_posts))
			for side in [-1.0, 1.0]:
				_add_box(seg, Vector3(0.10, 2.5, 0.10), Vector3(rx, 1.25, side * 1.32), mats.steel)
		_add_box(seg, Vector3(length + 0.6, 0.12, 3.4), Vector3(0, 2.52, 0), mats.palace_teal)
		# Support piers down to ground at ends and midpoint
		for end_x in [-length * 0.45, length * 0.45]:
			for side in [-1.0, 1.0]:
				_add_cyl(seg, 0.18, 0.22, deck_h, Vector3(end_x, -deck_h * 0.5, side * 1.25), mats.steel, 10)
	# Sloped pedestrian access staircases at start & end of skybridge
	for end_idx in [0, pts.size() - 1]:
		var ep := Vector2(float(pts[end_idx][0]), float(pts[end_idx][1]))
		var other := Vector2(float(pts[1 if end_idx == 0 else pts.size() - 2][0]), float(pts[1 if end_idx == 0 else pts.size() - 2][1]))
		var dir := (ep - other).normalized()
		var nrm := Vector2(-dir.y, dir.x)
		var stair_len := 8.5
		var stair_mid := ep + nrm * (2.1 if end_idx == 0 else -2.1) + dir * (stair_len * 0.35)
		var sy := y - deck_h * 0.5
		var stair := Node3D.new()
		stair.position = Vector3(stair_mid.x, sy, stair_mid.y)
		stair.rotation.y = -atan2(dir.y, dir.x)
		stair.rotation.z = atan2(deck_h, stair_len)
		g.add_child(stair)
		var hyp := sqrt(deck_h * deck_h + stair_len * stair_len)
		_add_box(stair, Vector3(hyp, 0.24, 1.8), Vector3.ZERO, mats.stone)
		for side in [-1.0, 1.0]:
			_add_box(stair, Vector3(hyp, 0.08, 0.08), Vector3(0, 1.05, side * 0.85), mats.steel)

static func _build_new_road_gate(root: Node3D, spec: Dictionary, mats: HeritageMaterials, height_fn: Callable) -> void:
	var pos: Array = spec.get("pos", [-287.79, 754.94])
	var x := float(pos[0]); var z := float(pos[1])
	var y: float = float(height_fn.call(x, z))
	var g := Node3D.new()
	g.name = "NewRoadGate"
	g.position = Vector3(x, y, z)
	g.rotation.y = float(spec.get("angle", 0.108)) + PI * 0.5
	root.add_child(g)

	# Two main pier blocks flanking a 13 m clear carriageway span, each with a pedestrian arch
	for side in [-1.0, 1.0]:
		var px: float = side * 9.3
		_add_box(g, Vector3(5.6, 0.4, 4.8), Vector3(px, 0.2, 0), mats.stone)
		_add_box(g, Vector3(1.5, 7.6, 4.2), Vector3(px - 1.9, 4.0, 0), mats.plaster)
		_add_box(g, Vector3(1.5, 7.6, 4.2), Vector3(px + 1.9, 4.0, 0), mats.plaster)
		_add_box(g, Vector3(5.4, 3.2, 4.2), Vector3(px, 6.2, 0), mats.plaster)
		# Blue Bhairab mask corner panels
		_add_box(g, Vector3(0.95, 1.15, 0.15), Vector3(side * 6.9, 5.8, 2.15), mats.palace_teal)
		_add_box(g, Vector3(0.95, 1.15, 0.15), Vector3(side * 6.9, 5.8, -2.15), mats.palace_teal)
	# Overhead arch bridge & continuous clay-tile canopy + white parapet crest
	_add_box(g, Vector3(24.6, 2.4, 4.2), Vector3(0, 6.6, 0), mats.plaster)
	_add_box(g, Vector3(25.4, 0.35, 5.2), Vector3(0, 7.95, 0), mats.clay_tile)
	_add_box(g, Vector3(24.4, 1.1, 4.0), Vector3(0, 8.65, 0), mats.plaster)
	_add_box(g, Vector3(4.2, 1.4, 4.1), Vector3(0, 9.6, 0), mats.ochre)
	# Twin small roof pavilions with red valances & gilt finials
	for side in [-1.0, 1.0]:
		var px: float = side * 9.3
		_add_box(g, Vector3(3.2, 1.8, 3.2), Vector3(px, 9.8, 0), mats.plaster)
		_add_box(g, Vector3(3.8, 0.22, 3.8), Vector3(px, 10.75, 0), mats.valance)
		_add_cyl(g, 0.3, 2.1, 1.4, Vector3(px, 11.45, 0), mats.clay_tile, 4, PI * 0.25)
		_add_cyl(g, 0.05, 0.25, 0.85, Vector3(px, 12.45, 0), mats.gold, 8)

static func _build_ratnapark(root: Node3D, data: Dictionary, mats: HeritageMaterials, height_fn: Callable) -> void:
	var park := _polygon(data["ratnapark"])
	var memorial := _polygon(data.get("ratnapark_memorial", []))
	var g := Node3D.new()
	g.name = "RatnaPark"
	root.add_child(g)
	var lawn := _grass_material()
	var edging := _color_material(Color("#e3d9be"))
	var planting := _color_material(Color("#68804b"))
	var boundary := SurfaceTool.new()
	boundary.begin(Mesh.PRIMITIVE_TRIANGLES)
	for poly in [park, memorial]:
		if poly.size() < 3:
			continue
		_ground(g, poly, lawn, height_fn, 0.15, "ParkLawn")
		for i in range(poly.size()):
			var a: Vector2 = poly[i]
			var b: Vector2 = poly[(i + 1) % poly.size()]
			var length := a.distance_to(b)
			if length < 0.6:
				continue
			_walk_segment(boundary, a, b, 0.32, height_fn, 0.42)
			var count := maxi(1, int(length / 3.0))
			for k in range(count):
				var point := a.lerp(b, float(k) / count)
				_add_box(g, Vector3(0.15, 0.95, 0.15), _at(point, height_fn, 0.5), mats.steel)
			_walk_segment(boundary, a, b, 0.1, height_fn, 0.95)
	_finish_surface(g, boundary, mats.steel, "ParkRailings")

	for walk in data.get("ratnapark_walks", []):
		_walk(g, _polygon(walk[1]), walk[0], mats.stone, height_fn, 0.23, "GardenWalk", park)
	var center := _point(data["ratnapark_garden"]) if data.has("ratnapark_garden") else _centroid(data["ratnapark"])
	_ground(g, _ellipse(center, 7.5, 7.5), planting, height_fn, 0.24, "FormalGarden")
	for radius in [2.55, 6.1]:
		_walk(g, _ellipse(center, radius, radius), 0.75, edging, height_fn, 0.30, "CircularPromenade")
	for angle in [0.23, PI * 0.5 + 0.23]:
		var axis := Vector2.from_angle(angle) * 6.3
		_walk(g, PackedVector2Array([center - axis, center + axis]), 0.8, edging, height_fn, 0.31, "GardenSpokes")
	_add_cyl(g, 0.85, 1.1, 0.38, _at(center, height_fn, 0.45), mats.stone)
	for bed in data.get("ratnapark_beds", []):
		var poly := _polygon(bed)
		_ground(g, poly, planting, height_fn, 0.25, "AngularGardenBed")
		poly.append(poly[0])
		_walk(g, poly, 0.9, edging, height_fn, 0.32, "StoneBedBorder")
	for bench in data.get("ratnapark_benches", []):
		var seat := Node3D.new()
		g.add_child(seat)
		seat.position = _at(_point(bench), height_fn, 0.0)
		seat.rotation.y = bench[2]
		_add_box(seat, Vector3(2.25, 0.09, 0.48), Vector3(0, 0.55, 0), edging)
		for slat in range(3):
			_add_box(seat, Vector3(2.25, 0.09, 0.06), Vector3(0, 0.76 + slat * 0.12, 0.24), edging)
		for x in [-0.91, 0.91]:
			_add_box(seat, Vector3(0.10, 0.95, 0.10), Vector3(x, 0.48, 0.24), mats.steel)
			_add_box(seat, Vector3(0.10, 0.55, 0.10), Vector3(x, 0.27, -0.17), mats.steel)
	for pp in data.get("ratnapark_pavilions", []):
		var base := _at(_point(pp), height_fn, 0.0)
		_add_cyl(g, 3.1, 3.2, 0.35, base + Vector3.UP * 0.18, mats.stone, 8)
		for post in range(8):
			var angle := TAU * post / 8.0 + PI / 8.0
			var offset := Vector3(sin(angle) * 2.65, 1.67, cos(angle) * 2.65)
			_add_cyl(g, 0.15, 0.2, 2.7, base + offset, mats.plaster, 8)
		_add_cyl(g, 0.15, 3.7, 1.9, base + Vector3.UP * 3.95, mats.clay_tile, 8, PI / 8.0)
		_add_cyl(g, 0.04, 0.22, 0.48, base + Vector3.UP * 5.05, mats.gold, 8)
	if data.get("ratnapark_ganesh") is Array:
		_build_pagoda_shrine(g, data["ratnapark_ganesh"], 1, 5.2, mats, height_fn, "RatnaparkGanesh")
	_park_grove(g, park, data.get("ratnapark_walks", []), center, mats, height_fn)

static func _park_grove(root: Node3D, park: PackedVector2Array, walks: Array, center: Vector2, mats: HeritageMaterials, height_fn: Callable) -> void:
	var leaf := _color_material(Color("#526d37"))
	var rng := RandomNumberGenerator.new()
	rng.seed = 28523872
	var bounds := Rect2(park[0], Vector2.ZERO)
	for point in park:
		bounds = bounds.expand(point)
	var planted := PackedVector2Array()
	for i in range(260):
		var point := bounds.position + Vector2(rng.randf(), rng.randf()) * bounds.size
		if not Geometry2D.is_point_in_polygon(point, park) or point.distance_to(center) < 24.0:
			continue
		var clear := true
		for walk in walks:
			var path: Array = walk[1]
			for j in range(path.size() - 1):
				var closest := Geometry2D.get_closest_point_to_segment(point, _point(path[j]), _point(path[j + 1]))
				if point.distance_to(closest) < 4.5:
					clear = false
		for tree in planted:
			if point.distance_to(tree) < 7.0:
				clear = false
		if not clear:
			continue
		planted.append(point)
		var size := rng.randf_range(3.4, 5.8)
		var base := _at(point, height_fn, 0.0)
		_add_cyl(root, 0.15, 0.28, size, base + Vector3.UP * size * 0.5, mats.carved_wood, 7)
		var crown := SphereMesh.new()
		crown.radius = size * 0.48
		crown.height = size * 1.15
		crown.radial_segments = 9
		crown.rings = 5
		crown.material = leaf
		for lobe in range(3):
			var mesh := MeshInstance3D.new()
			var azimuth := lobe * TAU / 3.0 + size
			mesh.mesh = crown
			mesh.position = base + Vector3(cos(azimuth) * size * 0.23, size * (1.0 + 0.08 * lobe), sin(azimuth) * size * 0.23)
			mesh.scale = Vector3(1.0, 0.86, 1.0)
			root.add_child(mesh)
		_box_collision(root, Vector3(0.52, size, 0.52), base + Vector3.UP * size * 0.5)
		if planted.size() >= 45:
			break

static func _build_sankata(root: Node3D, court: Array, temple_pt: Variant, mats: HeritageMaterials, height_fn: Callable) -> void:
	if court.size() < 3:
		return
	var g := Node3D.new()
	g.name = "SankataPrecinct"
	root.add_child(g)
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pv := PackedVector2Array()
	for p in court:
		pv.append(Vector2(p[0], p[1]))
	var idx := Geometry2D.triangulate_polygon(pv)
	for k in range(0, idx.size(), 3):
		for m in [k, k + 1, k + 2]:
			var v := pv[idx[m]]
			st.add_vertex(Vector3(v.x, float(height_fn.call(v.x, v.y)) + 0.14, v.y))
	st.set_material(mats.plaza_brick); st.generate_normals()
	_add_mi(g, st.commit(), "SankataCourtyard")
	if temple_pt is Array:
		_build_pagoda_shrine(g, temple_pt, 2, 8.8, mats, height_fn, "SankataTemple")

static func _build_pagoda_shrine(root: Node3D, pos: Array, tiers: int, w: float, mats: HeritageMaterials, height_fn: Callable, label: String) -> void:
	var x := float(pos[0]); var z := float(pos[1])
	var y: float = float(height_fn.call(x, z))
	var g := Node3D.new()
	g.name = label
	g.position = Vector3(x, y, z)
	root.add_child(g)
	_add_box(g, Vector3(w + 1.4, 0.55, w + 1.4), Vector3(0, 0.275, 0), mats.stone)
	var cur_y := 0.55
	for t in range(tiers):
		var sc := pow(0.72, float(t))
		var bw := w * sc
		var bh := 2.6 * sc
		_add_box(g, Vector3(bw * 0.72, bh, bw * 0.72), Vector3(0, cur_y + bh * 0.5, 0), mats.newar_brick)
		_add_cyl(g, bw * 0.32, bw * 0.78, 1.4 * sc, Vector3(0, cur_y + bh + 0.6 * sc, 0), mats.clay_tile, 4, PI * 0.25)
		cur_y += bh + 1.15 * sc
	_add_cyl(g, 0.05, 0.28, 1.1, Vector3(0, cur_y + 0.55, 0), mats.gold, 8)

static func _build_dharahara_park(root: Node3D, data: Dictionary, mats: HeritageMaterials, height_fn: Callable) -> void:
	var boundary := _polygon(data["dharahara_park"])
	if boundary.size() < 3:
		return
	var g := Node3D.new()
	g.name = "DharaharaPrecinct"
	root.add_child(g)
	_ground(g, boundary, mats.plaza_brick, height_fn, 0.17, "PrecinctPaving")
	if data.has("old_dharahara"):
		var ruins := _polygon(data["old_dharahara"])
		_ground(g, ruins, mats.stone, height_fn, 0.25, "OldDharaharaFootprint")
		_add_cyl(g, 3.2, 3.6, 0.65, _at(_centroid(data["old_dharahara"]), height_fn, 0.50), mats.stone, 32)
	var planting := _color_material(Color("#66794e"))
	for garden in data.get("dharahara_gardens", []):
		var bed := _ellipse(_point(garden[0]), garden[1], garden[2])
		_ground(g, bed, planting, height_fn, 0.22, "PrecinctGarden")
		_walk(g, bed, 0.75, mats.stone, height_fn, 0.29, "GardenWalk")
		for i in range(0, bed.size() - 1, 4):
			if Geometry2D.is_point_in_polygon(bed[i], boundary):
				_add_cyl(g, 0.32, 0.48, 0.48, _at(bed[i], height_fn, 0.48), planting, 8)

static func _point(point: Array) -> Vector2:
	return Vector2(point[0], point[1])

static func _polygon(points: Array) -> PackedVector2Array:
	var result := PackedVector2Array()
	for point in points:
		result.append(_point(point))
	return result

static func _ellipse(center: Vector2, rx: float, rz: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in range(40):
		var direction := Vector2.from_angle(TAU * i / 40.0)
		points.append(center + direction * Vector2(rx, rz))
	points.append(points[0])
	return points

static func _at(point: Vector2, height_fn: Callable, lift: float) -> Vector3:
	return Vector3(point.x, float(height_fn.call(point.x, point.y)) + lift, point.y)

static func _grass_material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/landmark_grass.gdshader")
	return mat

static func _box_collision(root: Node3D, size: Vector3, position: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	_add_collision(root, shape, position)

static func _cylinder_collision(root: Node3D, radius: float, height: float, position: Vector3) -> void:
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = height
	_add_collision(root, shape, position)

static func _add_collision(root: Node3D, shape: Shape3D, position: Vector3) -> void:
	var body := StaticBody3D.new()
	body.position = position
	var collider := CollisionShape3D.new()
	collider.shape = shape
	body.add_child(collider)
	root.add_child(body)

static func _color_material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.9
	return mat

static func _ground(root: Node3D, points: PackedVector2Array, mat: Material, height_fn: Callable, lift: float, label: String) -> void:
	if points.size() > 3 and points[0] == points[-1]:
		points.resize(points.size() - 1)
	var indices := Geometry2D.triangulate_polygon(points)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(0, indices.size(), 3):
		var a := points[indices[i]]
		var b := points[indices[i + 1]]
		var c := points[indices[i + 2]]
		# Sample large lawns against the same terrain as the player and roads.
		var n := maxi(1, ceili(maxf(a.distance_to(b), maxf(a.distance_to(c), b.distance_to(c))) / 7.0))
		var dx := (b - a) / n
		var dz := (c - a) / n
		for row in range(n):
			for col in range(n - row):
				var point := a + dx * col + dz * row
				_ground_triangle(st, point, point + dx, point + dz, height_fn, lift)
				if col + row < n - 1:
					_ground_triangle(st, point + dx, point + dx + dz, point + dz, height_fn, lift)
	_finish_surface(root, st, mat, label)

static func _ground_triangle(st: SurfaceTool, a: Vector2, b: Vector2, c: Vector2, height_fn: Callable, lift: float) -> void:
	for point in [a, b, c]:
		st.set_uv(point * 0.3)
		st.add_vertex(_at(point, height_fn, lift))

static func _walk(root: Node3D, points: PackedVector2Array, width: float, mat: Material, height_fn: Callable, lift: float, label: String, clip := PackedVector2Array()) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(points.size() - 1):
		_walk_segment(st, points[i], points[i + 1], width, height_fn, lift, clip)
	_finish_surface(root, st, mat, label)

static func _walk_segment(st: SurfaceTool, a: Vector2, b: Vector2, width: float, height_fn: Callable, lift: float, clip := PackedVector2Array()) -> void:
	var length := a.distance_to(b)
	if length < 0.01:
		return
	var direction := (b - a) / length
	var side := Vector2(-direction.y, direction.x) * width * 0.5
	var steps := maxi(1, ceili(length / 2.0))
	for i in range(steps):
		var first := a.lerp(b, float(i) / steps)
		var last := a.lerp(b, float(i + 1) / steps)
		if not clip.is_empty() and not Geometry2D.is_point_in_polygon((first + last) * 0.5, clip):
			continue
		_ground_triangle(st, first - side, last - side, first + side, height_fn, lift)
		_ground_triangle(st, last - side, last + side, first + side, height_fn, lift)

static func _finish_surface(root: Node3D, st: SurfaceTool, mat: Material, label: String) -> void:
	st.set_material(mat)
	st.generate_normals()
	var mesh := st.commit()
	if mesh and mesh.get_surface_count() > 0:
		_add_mi(root, mesh, label)

static func _ring(root: Node3D, position: Vector3, radius: float, thickness: float, mat: Material) -> void:
	var ring := TorusMesh.new()
	ring.inner_radius = radius - thickness
	ring.outer_radius = radius + thickness
	ring.rings = 48
	ring.ring_segments = 8
	ring.material = mat
	var mesh := MeshInstance3D.new()
	mesh.mesh = ring
	mesh.position = position
	root.add_child(mesh)

static func _hip_roof(root: Node3D, width: float, depth: float, height: float, rise: float, mat: Material) -> void:
	var w := width * 0.5
	var d := depth * 0.5
	var ridge := maxf(0.0, w - d)
	var a := Vector3(-w, height, -d)
	var b := Vector3(w, height, -d)
	var c := Vector3(w, height, d)
	var e := Vector3(-w, height, d)
	var left := Vector3(-ridge, height + rise, 0)
	var right := Vector3(ridge, height + rise, 0)
	_add_box(root, Vector3(width, 0.16, depth), Vector3(0, height - 0.08, 0), mat)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for point in [a, b, right, a, right, left, b, c, right, c, e, left, c, left, right, e, a, left]:
		st.add_vertex(point)
	_finish_surface(root, st, mat, "HippedRoof")

static func _centroid(pts: Array) -> Vector2:
	var sx := 0.0; var sz := 0.0
	for p in pts:
		sx += float(p[0]); sz += float(p[1])
	return Vector2(sx / maxf(float(pts.size()), 1.0), sz / maxf(float(pts.size()), 1.0))

static func _min_height(pts: Array, height_fn: Callable) -> float:
	var m := INF
	for p in pts:
		m = minf(m, height_fn.call(float(p[0]), float(p[1])))
	return m

static func _add_mi(parent: Node3D, mesh: Mesh, label: String) -> void:
	var mi := MeshInstance3D.new()
	mi.name = label
	mi.mesh = mesh
	parent.add_child(mi)

static func _add_box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size; bm.material = mat
	mi.mesh = bm; mi.position = pos
	parent.add_child(mi)

static func _add_cyl(parent: Node3D, top_r: float, bot_r: float, h: float, pos: Vector3, mat: Material, segs := 16, rot_y := 0.0) -> void:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = top_r; cm.bottom_radius = bot_r; cm.height = h; cm.radial_segments = segs; cm.material = mat
	mi.mesh = cm; mi.position = pos; mi.rotation.y = rot_y
	parent.add_child(mi)
