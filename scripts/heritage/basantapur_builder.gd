class_name BasantapurBuilder
## Builds Basantapur Durbar Square's heritage landmarks, courtyard compounds,
## and brick-paved plazas from data/landmarks/basantapur.json.
## Designed to integrate seamlessly with kathmandu_map.gd's chunk streaming.

const DATA_PATH := "res://data/landmarks/basantapur.json"
const PAVING_BOUNDS := Rect2(-1042.0, 524.0, 224.0, 218.0)
const SANTANESVARA_PARTS := ["420286759", "420286785", "1028854863"]

var _data: Dictionary = {}
var _exclude_aabbs: Array = []
var _mats: HeritageMaterials
var _dusk_lights: Array[OmniLight3D] = []
var _pigeons: PigeonFlock
var _tracked: Node3D
var _built := false
var _dusk := false
var _detail_cube := BoxMesh.new()

func _init() -> void:
	_mats = HeritageMaterials.new()
	var f := FileAccess.open(DATA_PATH, FileAccess.READ)
	if f == null:
		return
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	if not (parsed is Dictionary):
		return
	_data = parsed
	for poly in _data.get("exclude_polys", []):
		if poly.size() < 3:
			continue
		var minx := INF; var maxx := -INF; var minz := INF; var maxz := -INF
		for p in poly:
			minx = minf(minx, p[0]); maxx = maxf(maxx, p[0])
			minz = minf(minz, p[1]); maxz = maxf(maxz, p[1])
		_exclude_aabbs.append({"pts": poly, "minx": minx, "maxx": maxx, "minz": minz, "maxz": maxz})

func has_data() -> bool:
	return not _data.is_empty()

func get_materials() -> HeritageMaterials:
	return _mats

func is_built() -> bool:
	return _built

func reset_built() -> void:
	_built = false
	_dusk_lights.clear()
	_pigeons = null

func set_tracked(node: Node3D) -> void:
	_tracked = node
	if is_instance_valid(_pigeons):
		_pigeons.set_tracked(node)

var _core_lit_mats: Array[StandardMaterial3D] = []
var _core_wet_mats: Array[Dictionary] = []

func set_dusk(enabled: bool) -> void:
	_dusk = enabled
	_mats.set_dusk(enabled)
	for light in _dusk_lights:
		if is_instance_valid(light):
			light.visible = enabled
	for cm in _core_lit_mats:
		if is_instance_valid(cm):
			cm.emission_enabled = enabled

func set_wet(enabled: bool) -> void:
	_mats.set_wet(enabled)
	for entry in _core_wet_mats:
		var cm: StandardMaterial3D = entry["mat"]
		if is_instance_valid(cm):
			cm.roughness = 0.24 if enabled else float(entry["rough"])
			cm.metallic = 0.12 if enabled else 0.0

## Returns true if a building polygon's centroid falls inside any Basantapur
## landmark/compound footprint so generic extrusion skips it.
const CORE_ORIGIN := Vector2(-852.64, 606.69)
const CORE_RADIUS := 148.0
const CORE_GLB_PATH := "res://assets/models/basantapur_core.glb"
const CORE_INST_PATH := "res://data/landmarks/basantapur_core_instances.json"

func is_excluded(pts: Array) -> bool:
	if pts.size() < 3:
		return false
	var cx := 0.0
	var cz := 0.0
	for p in pts:
		cx += float(p[0])
		cz += float(p[1])
	cx /= float(pts.size())
	cz /= float(pts.size())
	if Vector2(cx, cz).distance_squared_to(CORE_ORIGIN) < CORE_RADIUS * CORE_RADIUS:
		return true
	if _exclude_aabbs.is_empty():
		return false
	for b in _exclude_aabbs:
		if cx < b["minx"] or cx > b["maxx"] or cz < b["minz"] or cz > b["maxz"]:
			continue
		if _point_in_poly(cx, cz, b["pts"]):
			return true
	return false

func replaces_park_ground_cover(x: float, z: float) -> bool:
	if x < -180.0 or x > 25.0 or z < 300.0 or z > 540.0:
		return false
	for key in ["ratnapark", "ratnapark_memorial"]:
		var poly: Array = _data.get(key, [])
		if not poly.is_empty() and _point_in_poly(x, z, poly):
			return true
	return false

func _point_in_poly(x: float, z: float, pts: Array) -> bool:
	var n := pts.size()
	var inside := false
	var j := n - 1
	for i in range(n):
		var xi := float(pts[i][0]); var zi := float(pts[i][1])
		var xj := float(pts[j][0]); var zj := float(pts[j][1])
		if ((zi > z) != (zj > z)) and (x < (xj - xi) * (z - zi) / (zj - zi + 0.0000001) + xi):
			inside = not inside
		j = i
	return inside

func build(height_fn: Callable) -> Node3D:
	_built = true
	_dusk_lights.clear()
	var root := Node3D.new()
	root.name = "BasantapurPrecinct"
	var faces := PackedVector3Array()

	_build_plaza(root, height_fn)
	var has_web_core := _build_web_core(root, height_fn)
	if not has_web_core:
		_build_compounds(root, faces, height_fn)
		if _data.get("gaddi_baithak") != null:
			_build_gaddi_baithak(root, faces, _data["gaddi_baithak"], height_fn)
		if _data.get("taleju") != null:
			_build_taleju(root, faces, _data["taleju"], height_fn)
		if _data.get("octagonal_pavilion") != null:
			_build_octagonal_pavilion(root, faces, _data["octagonal_pavilion"], height_fn)
		if _data.get("kal_bhairav") != null:
			_build_kal_bhairav(root, _data["kal_bhairav"], height_fn)
		if _data.get("pratap_malla_pillar") != null:
			_build_pratap_pillar(root, _data["pratap_malla_pillar"], height_fn)
		if _data.get("kasthamandap") != null:
			_build_kasthamandap(root, faces, _data["kasthamandap"], height_fn)
		if _data.get("maju_dega") != null:
			_build_pagoda_monument(root, faces, _data["maju_dega"], 3, 9, 5.0, height_fn, "MajuDega")
		if _data.get("trailokya_mohan") != null:
			_build_pagoda_monument(root, faces, _data["trailokya_mohan"], 3, 5, 2.0, height_fn, "TrailokyaMohan")
		if _data.get("shiva_parvati") != null:
			_build_shiva_parvati(root, faces, _data["shiva_parvati"], height_fn)
		if _data.get("jagannath") != null:
			_build_pagoda_monument(root, faces, _data["jagannath"], 2, 2, 1.0, height_fn, "JaganNath")
		if _data.get("gopinath") != null:
			_build_pagoda_monument(root, faces, _data["gopinath"], 3, 6, 3.0, height_fn, "GopinathTemple")
		if _data.get("kageshwar") != null:
			_build_kageshwar(root, faces, _data["kageshwar"], height_fn)
		for pagoda in _data.get("pagodas", []):
			if String(pagoda.get("id", "")) in SANTANESVARA_PARTS:
				_build_santanesvara(root, faces, height_fn)
				continue
			var plat := float(pagoda.get("platform", 1.0))
			_build_pagoda_monument(root, faces, pagoda["poly"], int(pagoda.get("tiers", 2)), maxi(1, roundi(plat / 0.5)), plat, height_fn, pagoda.get("name", "Shrine"))
		DurbarMonumentsBuilder.build_all(root, faces, _data, _mats, height_fn)
		if _data.get("market_shrine") != null:
			_build_market_shrine(root, faces, _data["market_shrine"], height_fn)
		_build_market_frontages(root, faces, height_fn)
		_build_market_stalls(root, height_fn)
		_build_square_street_furniture(root, height_fn)
		_build_square_trees(root, faces, height_fn)
	else:
		# Layer living square stalls, street furniture & dusk lights onto the web core
		_build_market_stalls(root, height_fn)
		_build_square_street_furniture(root, height_fn)
		for lp in [Vector2(-958, 656), Vector2(-910, 664), Vector2(-877, 588), Vector2(-849, 607)]:
			var ly: float = float(height_fn.call(lp.x, lp.y))
			_add_dusk_light(root, Vector3(lp.x, ly + 4.5, lp.y), Color(1.0, 0.72, 0.36), 2.8, 28.0)

	if _data.get("akash_bhairav") != null:
		_build_pagoda_monument(root, faces, _data["akash_bhairav"], 3, 1, 0.8, height_fn, "AkashBhairav")
	_build_passages(root, faces, height_fn)
	_build_pigeons(root, height_fn)
	_build_square_ambience_motes(root, height_fn)
	root.add_child(CentralLandmarksBuilder.build(_data, _mats, height_fn))

	if faces.size() > 0:
		var body := StaticBody3D.new()
		root.add_child(body)
		var shape := ConcavePolygonShape3D.new()
		shape.set_faces(faces)
		var cs := CollisionShape3D.new()
		cs.shape = shape
		body.add_child(cs)

	return root

func _build_web_core(root: Node3D, height_fn: Callable) -> bool:
	if not ResourceLoader.exists(CORE_GLB_PATH):
		return false
	var packed := load(CORE_GLB_PATH) as PackedScene
	if packed == null:
		return false
	var core := packed.instantiate() as Node3D
	if core == null:
		return false
	core.name = "BasantapurWebCore"
	var base_y: float = float(height_fn.call(-936.0, 648.0)) + 0.14
	core.position = Vector3(CORE_ORIGIN.x, base_y, CORE_ORIGIN.y)
	root.add_child(core)

	var inst_data := {}
	if FileAccess.file_exists(CORE_INST_PATH):
		var txt := FileAccess.get_file_as_string(CORE_INST_PATH)
		var parsed = JSON.parse_string(txt)
		if parsed is Dictionary:
			inst_data = parsed

	_core_lit_mats.clear()
	_core_wet_mats.clear()
	var seen_mats := {}
	var stack: Array[Node] = [core]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		for ch in cur.get_children():
			stack.append(ch)
		if not (cur is MeshInstance3D):
			continue
		var mi := cur as MeshInstance3D
		if mi.mesh == null:
			continue
		if mi.name.begins_with("__inst_template_"):
			mi.visible = false
			var mid: String = mi.name.trim_prefix("__inst_template_")
			if inst_data.has(mid):
				_spawn_core_multimesh(core, mi.mesh, inst_data[mid], seen_mats)
		else:
			for si in range(mi.mesh.get_surface_count()):
				var smat := mi.mesh.surface_get_material(si)
				if smat is StandardMaterial3D:
					_enhance_core_material(smat as StandardMaterial3D, seen_mats)
			mi.create_trimesh_collision()
	return true

func _enhance_core_material(smat: StandardMaterial3D, seen: Dictionary) -> void:
	var id := smat.get_instance_id()
	if seen.has(id):
		return
	seen[id] = true
	smat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var c := smat.albedo_color
	# Glass/window materials respond to F6 dusk toggle
	if smat.roughness <= 0.45 and c.r < 0.28 and c.g < 0.32 and c.b < 0.36 and c.b >= c.r:
		smat.emission = Color(0.95, 0.72, 0.36)
		smat.emission_energy_multiplier = 1.6
		smat.emission_enabled = _dusk
		_core_lit_mats.append(smat)
	# Matte masonry/plaster/stone gets Godot PBR normal detail + F7 wet sheen
	elif smat.roughness >= 0.70 and not smat.normal_enabled:
		var is_brick := c.r > c.b * 1.25 and c.r > 0.30
		var norm_src := _mats.newar_brick.normal_texture if is_brick else _mats.plaster.normal_texture
		if norm_src:
			smat.normal_enabled = true
			smat.normal_texture = norm_src
			smat.normal_scale = 0.50
			smat.uv1_triplanar = true
			smat.uv1_scale = Vector3(0.35, 0.35, 0.35)
		_core_wet_mats.append({"mat": smat, "rough": smat.roughness})

func _spawn_core_multimesh(parent: Node3D, mesh: Mesh, data: Dictionary, seen_mats: Dictionary) -> void:
	var mat_arr: Array = data.get("m", [])
	if mat_arr.is_empty():
		return
	var col_arr: Array = data.get("c", [])
	var use_col := not col_arr.is_empty()

	var m_copy := mesh.duplicate() as Mesh
	if m_copy:
		for si in range(m_copy.get_surface_count()):
			var smat := m_copy.surface_get_material(si)
			if smat is StandardMaterial3D:
				var dmat := smat.duplicate() as StandardMaterial3D
				if use_col:
					dmat.vertex_color_use_as_albedo = true
				_enhance_core_material(dmat, seen_mats)
				m_copy.surface_set_material(si, dmat)

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = use_col
	mm.mesh = m_copy if m_copy else mesh
	mm.instance_count = mat_arr.size()
	for i in range(mat_arr.size()):
		var m: Array = mat_arr[i]
		var bx := Vector3(float(m[0]), float(m[4]), float(m[8]))
		var by := Vector3(float(m[1]), float(m[5]), float(m[9]))
		var bz := Vector3(float(m[2]), float(m[6]), float(m[10]))
		var org := Vector3(float(m[3]), float(m[7]), float(m[11]))
		mm.set_instance_transform(i, Transform3D(Basis(bx, by, bz), org))
		if use_col and i < col_arr.size():
			var c: Array = col_arr[i]
			mm.set_instance_color(i, Color(float(c[0]), float(c[1]), float(c[2])))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mmi)

# --- Plaza paving -----------------------------------------------------------

func _build_plaza(root: Node3D, height_fn: Callable) -> void:
	# Brick-paved Durbar Square / Basantapur Chowk core area draped to SRTM terrain.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var x0 := PAVING_BOUNDS.position.x; var x1 := PAVING_BOUNDS.end.x
	var z0 := PAVING_BOUNDS.position.y; var z1 := PAVING_BOUNDS.end.y
	var step := 3.0
	var nx := int(ceil((x1 - x0) / step))
	var nz := int(ceil((z1 - z0) / step))
	for iz in range(nz):
		var za := z0 + (z1 - z0) * float(iz) / float(nz)
		var zb := z0 + (z1 - z0) * float(iz + 1) / float(nz)
		for ix in range(nx):
			var xa := x0 + (x1 - x0) * float(ix) / float(nx)
			var xb := x0 + (x1 - x0) * float(ix + 1) / float(nx)
			var a := Vector3(xa, height_fn.call(xa, za) + paving_offset(xa, za), za)
			var b := Vector3(xb, height_fn.call(xb, za) + paving_offset(xb, za), za)
			var c := Vector3(xb, height_fn.call(xb, zb) + paving_offset(xb, zb), zb)
			var d := Vector3(xa, height_fn.call(xa, zb) + paving_offset(xa, zb), zb)
			_quad(st, a, b, c, d)
	st.set_material(_mats.plaza_brick)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = "DurbarSquarePlaza"
	mi.mesh = st.commit()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	mi.create_trimesh_collision()

func paving_offset(x: float, z: float) -> float:
	if not PAVING_BOUNDS.grow(0.001).has_point(Vector2(x, z)):
		return 0.0
	var plaza_edge := minf(
		minf(x - PAVING_BOUNDS.position.x, PAVING_BOUNDS.end.x - x),
		minf(z - PAVING_BOUNDS.position.y, PAVING_BOUNDS.end.y - z)
	)
	return lerpf(0.06, 0.22, smoothstep(-1.0, 3.5, plaza_edge))

# --- Courtyard compounds (Kumari Ghar, Hanuman Dhoka wings) -----------------

func _build_compounds(root: Node3D, faces: PackedVector3Array, height_fn: Callable) -> void:
	var brick_walls := SurfaceTool.new(); brick_walls.begin(Mesh.PRIMITIVE_TRIANGLES)
	var plaster_walls := SurfaceTool.new(); plaster_walls.begin(Mesh.PRIMITIVE_TRIANGLES)
	var roofs := SurfaceTool.new(); roofs.begin(Mesh.PRIMITIVE_TRIANGLES)
	var trim_batch := _detail_batch()
	var shutter_batch := _detail_batch()
	var plaster_trim := _detail_batch()
	var any_brick := false; var any_plaster := false; var any_roof := false

	for comp in _data.get("compounds", []):
		var h := float(comp.get("h", 9.0))
		var plastered := bool(comp.get("plastered", false))
		var is_kumari := bool(comp.get("kumari", false))
		var st_w := plaster_walls if plastered else brick_walls
		var outers: Array = comp.get("outers", [])
		var inners: Array = comp.get("inners", [])

		for outer in outers:
			var base := _min_height(outer, height_fn) - 0.4
			var top := base + h
			_extrude_ring(st_w, faces, outer, base, top)
			if plastered:
				any_plaster = true
			else:
				any_brick = true

			if is_kumari:
				_build_kumari_trim(root, outer, base, h)

			var holes: Array = []
			for inner in inners:
				if inner.size() >= 3 and _point_in_poly(inner[0][0], inner[0][1], outer):
					_extrude_ring(st_w, faces, inner, base, top)
					holes.append(inner)

			# Collect edges for edge-distance ridge height & window bays
			var all_rings: Array = [outer]
			all_rings.append_array(holes)
			var edges: Array = []
			for ring in all_rings:
				for i in range(ring.size()):
					edges.append([Vector2(ring[i][0], ring[i][1]), Vector2(ring[(i + 1) % ring.size()][0], ring[(i + 1) % ring.size()][1])])

			# Architectural eaves, floor cornice bands & window shutters along wings
			var floors := maxi(1, roundi(h / 3.0))
			var fh := h / float(floors)
			var octr := _centroid(outer)
			for r_idx in range(all_rings.size()):
				var ring: Array = all_rings[r_idx]
				var rctr := octr if r_idx == 0 else _centroid(ring)
				for i in range(ring.size()):
					var a := Vector2(ring[i][0], ring[i][1])
					var b := Vector2(ring[(i + 1) % ring.size()][0], ring[(i + 1) % ring.size()][1])
					var span := a.distance_to(b)
					if span < 2.2:
						continue
					var dir := (b - a) / span
					var out_n := Vector2(-dir.y, dir.x)
					var mid := a.lerp(b, 0.5)
					var want_out := (mid - rctr) if r_idx == 0 else (rctr - mid)
					if out_n.dot(want_out) < 0.0:
						out_n = -out_n
					var frame := Transform3D(Basis(Vector3(dir.x, 0, dir.y), Vector3.UP, Vector3(out_n.x, 0, out_n.y)), Vector3(mid.x, base, mid.y))
					# Overhanging wooden eave + floor cornices
					_detail_box(trim_batch, frame, Vector3(0, h + 0.05, 0.20), Vector3(span + 0.25, 0.22, 0.72))
					for fl in range(1, floors):
						_detail_box(plaster_trim if plastered else trim_batch, frame, Vector3(0, float(fl) * fh, 0.08), Vector3(span, 0.16, 0.20))
					if not is_kumari:
						var bays := clampi(floori(span / 2.8), 1, 14)
						for fl in range(floors):
							var wy := (0.62 if fl == 0 and plastered else 0.54) * fh + float(fl) * fh
							for bi in range(bays):
								var wx := (float(bi) + 0.5 - float(bays) * 0.5) * (span / float(bays))
								if plastered:
									_detail_box(shutter_batch, frame, Vector3(wx, wy, 0.08), Vector3(1.18, 1.85, 0.16))
									_detail_box(plaster_trim, frame, Vector3(wx, wy + 0.98, 0.12), Vector3(1.42, 0.14, 0.24))
									_detail_box(plaster_trim, frame, Vector3(wx, wy - 0.96, 0.12), Vector3(1.42, 0.14, 0.26))
								else:
									_detail_box(trim_batch, frame, Vector3(wx, wy, 0.07), Vector3(1.32, 1.48, 0.18))
									_detail_box(shutter_batch, frame, Vector3(wx, wy, 0.12), Vector3(0.92, 1.15, 0.12))

			# Pitched terracotta roofs sloping up from courtyard edges (matches basantapur-compounds.js)
			var roof_polys := _subtract_holes(_to_vec2_array(outer), holes)
			for rp in roof_polys:
				var idx := Geometry2D.triangulate_polygon(rp)
				for k in range(0, idx.size(), 3):
					var p_a: Vector2 = rp[idx[k]]
					var p_b: Vector2 = rp[idx[k + 1]]
					var p_c: Vector2 = rp[idx[k + 2]]
					var subs := 4
					for su in range(subs):
						for sv in range(subs - su):
							var q00 := p_a + (p_b - p_a) * (float(su) / float(subs)) + (p_c - p_a) * (float(sv) / float(subs))
							var q10 := p_a + (p_b - p_a) * (float(su + 1) / float(subs)) + (p_c - p_a) * (float(sv) / float(subs))
							var q01 := p_a + (p_b - p_a) * (float(su) / float(subs)) + (p_c - p_a) * (float(sv + 1) / float(subs))
							roofs.add_vertex(Vector3(q00.x, _compound_roof_y(q00, top, edges), q00.y))
							roofs.add_vertex(Vector3(q10.x, _compound_roof_y(q10, top, edges), q10.y))
							roofs.add_vertex(Vector3(q01.x, _compound_roof_y(q01, top, edges), q01.y))
							if su + sv < subs - 1:
								var q11 := p_a + (p_b - p_a) * (float(su + 1) / float(subs)) + (p_c - p_a) * (float(sv + 1) / float(subs))
								roofs.add_vertex(Vector3(q10.x, _compound_roof_y(q10, top, edges), q10.y))
								roofs.add_vertex(Vector3(q11.x, _compound_roof_y(q11, top, edges), q11.y))
								roofs.add_vertex(Vector3(q01.x, _compound_roof_y(q01, top, edges), q01.y))
					any_roof = true

	if any_brick:
		brick_walls.set_material(_mats.newar_brick)
		brick_walls.generate_normals()
		_add_mi(root, brick_walls.commit(), "CompoundBrickWalls")
	if any_plaster:
		plaster_walls.set_material(_mats.plaster)
		plaster_walls.generate_normals()
		_add_mi(root, plaster_walls.commit(), "CompoundPlasterWalls")
	if any_roof:
		roofs.set_material(_mats.clay_tile)
		roofs.generate_normals()
		_add_mi(root, roofs.commit(), "CompoundRoofs")
	_finish_detail(root, trim_batch, _mats.carved_wood, "CompoundCarvedTrim")
	_finish_detail(root, shutter_batch, _mats.shutter, "CompoundShutters")
	_finish_detail(root, plaster_trim, _mats.plaster, "CompoundPlasterTrim")

func _compound_roof_y(pt: Vector2, top: float, edges: Array) -> float:
	var best_d := 1e5
	for e in edges:
		var a: Vector2 = e[0]; var b: Vector2 = e[1]
		var ab := b - a
		var ll := ab.length_squared()
		if ll < 0.001:
			continue
		var t := clampf((pt - a).dot(ab) / ll, 0.0, 1.0)
		best_d = minf(best_d, pt.distance_to(a + ab * t))
	return top + 0.15 + minf(2.65, best_d * 0.62)

func _subtract_holes(outer: PackedVector2Array, holes: Array) -> Array[PackedVector2Array]:
	var current: Array[PackedVector2Array] = [outer]
	for h in holes:
		var hole_pv := _to_vec2_array(h)
		var next: Array[PackedVector2Array] = []
		for poly in current:
			var clipped := Geometry2D.clip_polygons(poly, hole_pv)
			for cp in clipped:
				if cp.size() >= 3:
					next.append(cp)
		current = next
	return current

# --- Gaddi Baithak ----------------------------------------------------------

func _build_gaddi_baithak(root: Node3D, faces: PackedVector3Array, poly: Array, height_fn: Callable) -> void:
	var g := Node3D.new()
	g.name = "GaddiBaithak"
	root.add_child(g)

	var base := _min_height(poly, height_fn) - 0.3
	var h := 14.0
	var top := base + h

	var walls := SurfaceTool.new()
	walls.begin(Mesh.PRIMITIVE_TRIANGLES)
	_extrude_ring(walls, faces, poly, base, top)
	walls.set_material(_mats.plaster)
	walls.generate_normals()
	_add_mi(g, walls.commit(), "Shell")

	# Pitched terracotta roof behind the classical parapet.
	var roof := SurfaceTool.new()
	roof.begin(Mesh.PRIMITIVE_TRIANGLES)
	var c := _centroid(poly)
	var apex := Vector3(c.x, top + 2.8, c.y)
	for i in range(poly.size()):
		var a: Array = poly[i]
		var b: Array = poly[(i + 1) % poly.size()]
		roof.add_vertex(Vector3(a[0], top, a[1]))
		roof.add_vertex(Vector3(b[0], top, b[1]))
		roof.add_vertex(apex)
	roof.set_material(_mats.clay_tile)
	roof.generate_normals()
	_add_mi(g, roof.commit(), "Roof")

	if poly.size() >= 21:
		_gaddi_front(g, poly, c, base, 20, 0, 2, false, false)  # SE projecting wing facing Basantapur Dabali
		_gaddi_front(g, poly, c, base, 0, 3, 6, true, true)     # South grand colonnade + end pediments
		_gaddi_front(g, poly, c, base, 3, 7, 5, false, true)    # West plaza return + pediment
		_gaddi_front(g, poly, c, base, 17, 20, 3, false, true)  # East Nau Talle return (3 arched bays + pediment)
		_gaddi_front(g, poly, c, base, 14, 16, 4, false, false) # North courtyard return
		_gaddi_front(g, poly, c, base, 10, 12, 3, false, false) # Inner wing return
	elif poly.size() >= 8:
		_gaddi_front(g, poly, c, base, 0, 3, 6, true, true)
		_gaddi_front(g, poly, c, base, 3, 7, 5, false, true)

	_add_dusk_light(g, Vector3(c.x, base + 7.5, c.y + 12.0), Color(1.0, 0.78, 0.45), 3.2, 32.0)

func _gaddi_front(root: Node3D, polygon: Array, center: Vector2, height: float, first: int, last: int, bays: int, is_grand_south: bool = true, has_pediment: bool = true) -> void:
	var start := Vector2(polygon[first][0], polygon[first][1])
	var end := Vector2(polygon[last][0], polygon[last][1])
	var span := start.distance_to(end)
	if span < 3.0:
		return
	var frame := _wall_frame(start, end, center, height)
	frame.origin += frame.basis.z * 0.40
	var white := _detail_batch()
	var green := _detail_batch()
	var dark_d := _detail_batch()
	var arches := SurfaceTool.new()
	arches.begin(Mesh.PRIMITIVE_TRIANGLES)
	var arch_infill := SurfaceTool.new()
	arch_infill.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bay_width := (span - (6.8 if is_grand_south else 2.6)) / bays
	for bay in range(bays):
		var across := (float(bay) + 0.5 - float(bays) * 0.5) * bay_width
		var radius := minf(0.92, bay_width * 0.30)
		for level in [2.6, 8.1]:
			_detail_box(green, frame, Vector3(across, level, 0.035), Vector3(radius * 2.0, 2.7, 0.10))
			_detail_box(white, frame, Vector3(across, level - 1.37, 0.17), Vector3(radius * 2.6, 0.18, 0.46))
			for side in [-1.0, 1.0]:
				_detail_box(white, frame, Vector3(across + side * radius, level, 0.115), Vector3(0.16, 2.7, 0.28))
			var neck := Vector3(across, level + 1.35, 0.27)
			for segment in range(10):
				var arc_start := Vector2.from_angle(float(segment) * PI / 10.0)
				var arc_end := Vector2.from_angle(float(segment + 1) * PI / 10.0)
				var rim_a := Vector3(arc_start.x, arc_start.y, 0.0)
				var rim_b := Vector3(arc_end.x, arc_end.y, 0.0)
				_quad(arches, frame * (neck + rim_a * radius), frame * (neck + rim_b * radius), frame * (neck + rim_b * (radius + 0.17)), frame * (neck + rim_a * (radius + 0.17)))
				var inset := neck - Vector3.BACK * 0.20
				arch_infill.add_vertex(frame * inset)
				arch_infill.add_vertex(frame * (inset + rim_b * radius))
				arch_infill.add_vertex(frame * (inset + rim_a * radius))
		# Ground dark doorway recess & 1st-floor terrace balcony railing
		_detail_box(dark_d, frame, Vector3(across, 1.55, 0.08), Vector3(1.25, 2.7, 0.14))
		if is_grand_south:
			_detail_box(white, frame, Vector3(across, 4.10, 0.72), Vector3(bay_width * 0.92, 0.12, 0.58))
			for bi in range(-2, 3):
				_detail_box(white, frame, Vector3(across + float(bi) * (bay_width * 0.18), 4.46, 0.92), Vector3(0.06, 0.68, 0.06))
			_detail_box(white, frame, Vector3(across, 4.82, 0.92), Vector3(bay_width * 0.92, 0.09, 0.10))

	# Classical paired/single columns with plinth bases & Ionic capitals
	for pier in range(bays + 1):
		var across := (float(pier) - float(bays) * 0.5) * bay_width
		var shaft_pos := frame * Vector3(across, 8.54, 0.44)
		_add_cyl(root, 0.21, 0.29, 5.4, shaft_pos, _mats.plaster)
		for molding in [Vector2(5.78, 0.74), Vector2(11.25, 0.66), Vector2(11.48, 0.84)]:
			_detail_box(white, frame, Vector3(across, molding.x, 0.44), Vector3(molding.y, 0.20, 0.72))

	# Ground-floor rusticated ashlar horizontal grooves & cornice bands
	for ry in [0.75, 1.25, 1.75, 2.25, 2.75, 3.25]:
		_detail_box(white, frame, Vector3(0, ry, 0.14), Vector3(span - 0.10, 0.06, 0.34))
	for band in [Vector2(0.55, 0.42), Vector2(5.27, 0.42), Vector2(5.56, 0.20), Vector2(12.20, 0.22), Vector2(13.55, 0.40), Vector2(14.65, 0.20)]:
		_detail_box(white, frame, Vector3(0, band.x, 0.20), Vector3(span - 0.15, band.y, 1.05))
	var bal_n := clampi(floori(span / 0.85), 4, 40)
	for bi in range(bal_n):
		var bx := (float(bi) + 0.5 - float(bal_n) * 0.5) * (span / float(bal_n))
		_detail_box(white, frame, Vector3(bx, 14.12, 0.56), Vector3(0.11, 0.86, 0.14))

	# End pavilions + triangular classical pediments + stone urn finials & Victorian terrace lamps (ref_gaddi.jpg)
	if is_grand_south:
		for side: float in [-1.0, 1.0]:
			var px: float = side * (span * 0.5 - 1.95)
			_detail_box(white, frame, Vector3(px, 7.2, 0.24), Vector3(3.6, 14.2, 0.58))
			_detail_box(dark_d, frame, Vector3(px, 1.65, 0.56), Vector3(1.5, 2.8, 0.14))
			_detail_box(green, frame, Vector3(px, 8.8, 0.56), Vector3(1.55, 4.2, 0.14))
			_detail_box(white, frame, Vector3(px, 14.45, 0.55), Vector3(4.1, 0.26, 0.80))
			_detail_box(white, frame, Vector3(px, 15.15, 0.42), Vector3(2.8, 1.15, 0.46))
			_detail_box(white, frame, Vector3(px - 0.95, 15.42, 0.55), Vector3(2.35, 0.20, 0.72), 0.44)
			_detail_box(white, frame, Vector3(px + 0.95, 15.42, 0.55), Vector3(2.35, 0.20, 0.72), -0.44)
			_add_cyl(root, 0.26, 0.18, 0.65, frame * Vector3(px - 0.65, 15.10, 0.65), _mats.plaster, 10)
			_add_cyl(root, 0.26, 0.18, 0.65, frame * Vector3(px + 0.65, 15.10, 0.65), _mats.plaster, 10)
			# Victorian cast-iron corner pedestal lamp
			var lp := frame * Vector3(px, 4.05, 1.35)
			_add_cyl(root, 0.08, 0.14, 1.65, lp, _mats.silver_pole, 8)
			_add_cyl(root, 0.18, 0.18, 0.34, lp + Vector3(0, 0.95, 0), _mats.lamp_glass, 8)
	elif has_pediment:
		var pw := minf(span * 0.82, 12.0)
		_detail_box(white, frame, Vector3(0, 14.85, 0.36), Vector3(pw * 0.72, 1.10, 0.42))
		_detail_box(white, frame, Vector3(-pw * 0.24, 15.25, 0.44), Vector3(pw * 0.52, 0.22, 0.64), 0.28)
		_detail_box(white, frame, Vector3(pw * 0.24, 15.25, 0.44), Vector3(pw * 0.52, 0.22, 0.64), -0.28)

	_finish_detail(root, white, _mats.plaster, "CornicesAndCapitals")
	_finish_detail(root, green, _mats.shutter, "RecessedShutters")
	_finish_detail(root, dark_d, _mats.dark_eave_wood, "DoorRecesses")
	arches.set_material(_mats.plaster)
	arches.generate_normals()
	_add_mi(root, arches.commit(), "ArchedWindowSurrounds")
	arch_infill.set_material(_mats.shutter)
	arch_infill.generate_normals()
	_add_mi(root, arch_infill.commit(), "ArchedFanLights")

# --- Taleju Temple Precinct -------------------------------------------------

func _build_taleju(root: Node3D, faces: PackedVector3Array, poly: Array, height_fn: Callable) -> void:
	var g := Node3D.new()
	g.name = "TalejuTemple"
	root.add_child(g)

	var base := _min_height(poly, height_fn) - 0.3
	var c := _centroid(poly)

	# Buff stone forecourt pavement if present
	if _data.get("taleju_forecourt") != null:
		var fc_poly: Array = _data["taleju_forecourt"]
		var st_fc := SurfaceTool.new(); st_fc.begin(Mesh.PRIMITIVE_TRIANGLES)
		_flat_cap(st_fc, fc_poly, base + 0.34)
		st_fc.set_material(_mats.stone); st_fc.generate_normals()
		_add_mi(g, st_fc.commit(), "Forecourt")

	# 12 broad diminishing terraces with brick risers & tiled treads
	var steps := 12
	var step_h := 0.80
	var st_riser := SurfaceTool.new(); st_riser.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_tread := SurfaceTool.new(); st_tread.begin(Mesh.PRIMITIVE_TRIANGLES)

	for s in range(steps):
		var scale := 1.0 - float(s) * 0.027
		var scaled_poly := _scale_poly(poly, c, scale)
		var y0 := base + float(s) * step_h
		var y1 := y0 + step_h
		_extrude_ring(st_riser, faces, scaled_poly, y0, y1)
		_flat_cap(st_tread, scaled_poly, y1)

	# Ceremonial stair climbing the south face toward the sanctuary
	for step_i in range(24):
		var frac := float(step_i) / 24.0
		var sy := base + frac * float(steps) * step_h
		var sz := c.y + 15.0 * (1.0 - frac * 0.42)
		_add_box(g, Vector3(4.2, step_h * 0.52, 0.72), Vector3(c.x, sy + 0.2, sz), _mats.stone)

	st_riser.set_material(_mats.newar_brick); st_riser.generate_normals()
	st_tread.set_material(_mats.clay_tile); st_tread.generate_normals()
	_add_mi(g, st_riser.commit(), "TerracesRisers")
	_add_mi(g, st_tread.commit(), "TerraceTreads")

	var sanct_poly := _scale_poly(poly, c, 0.38)
	var sanct_base := base + float(steps) * step_h
	_build_pagoda_monument(g, faces, sanct_poly, 3, 0, 0.0, func(_x, _z): return sanct_base, "TalejuSanctuary")
	_add_dusk_light(g, Vector3(c.x, sanct_base + 4.0, c.y), Color(1.0, 0.70, 0.35), 3.5, 38.0)

# --- Kal Bhairav & Pratap Malla Pillar --------------------------------------

func _build_kal_bhairav(root: Node3D, pos: Array, height_fn: Callable) -> void:
	var x := float(pos[0]); var z := float(pos[1])
	var y: float = float(height_fn.call(x, z))
	var g := Node3D.new()
	g.name = "KalBhairav"
	g.position = Vector3(x, y, z)
	g.rotation.y = -0.2
	root.add_child(g)

	# Stone platform & brick/stone surround
	_add_box(g, Vector3(5.8, 0.30, 2.2), Vector3(0, 0.15, 0), _mats.stone)
	_add_box(g, Vector3(5.2, 5.7, 0.48), Vector3(0, 3.15, 0), _mats.stone)
	# Semicircular shrine halo + dark granite torana arch framing the 6-arm relief
	_add_box(g, Vector3(4.1, 3.6, 0.16), Vector3(0, 2.25, 0.24), _mats.shiva_parvati_facade)
	_add_cyl(g, 2.05, 2.05, 0.18, Vector3(0, 3.35, 0.26), _mats.palace_teal, 16)
	_add_box(g, Vector3(3.4, 3.8, 0.14), Vector3(0, 2.4, 0.34), _mats.kal_bhairav_mat)
	for side in [-1.0, 1.0]:
		_add_box(g, Vector3(0.36, 3.1, 0.28), Vector3(side * 2.12, 1.95, 0.42), _mats.dark_shrine)
	for ri in range(11):
		var a := float(ri) * PI / 10.0
		_add_box(g, Vector3(0.32, 0.22, 0.20), Vector3(cos(a) * 2.05, 3.35 + sin(a) * 2.05, 0.45), _mats.gold if (ri % 2 == 0) else _mats.dark_shrine)
	# Timber awning, crimson valance with brass bells & double stone cornice eaves
	_add_box(g, Vector3(5.8, 0.22, 1.65), Vector3(0, 6.07, 0.20), _mats.carved_wood)
	_add_box(g, Vector3(5.65, 0.27, 0.12), Vector3(0, 5.90, 1.00), _mats.valance)
	_add_box(g, Vector3(5.55, 0.20, 1.50), Vector3(0, 6.65, 0.15), _mats.stone)
	# Three characteristic stepped domed finials atop Kal Bhairav
	for xx in [-1.65, 0.0, 1.65]:
		var r0 := 0.62 if xx == 0.0 else 0.48
		_add_cyl(g, r0 + 0.08, r0 + 0.12, 0.20, Vector3(xx, 6.85, 0.10), _mats.stone, 12)
		_add_cyl(g, r0 * 0.72, r0, 0.55, Vector3(xx, 7.18, 0.10), _mats.stone, 12)
		_add_cyl(g, 0.08, r0 * 0.55, 0.55, Vector3(xx, 7.68, 0.10), _mats.gold, 12)
	# Offering bowls & crimson sindoor / marigold offerings on the stone platform
	for ox in [-1.1, 0.0, 1.1]:
		_add_cyl(g, 0.20, 0.14, 0.16, Vector3(ox, 0.38, 0.78), _mats.gold, 10)
		_add_cyl(g, 0.14, 0.18, 0.08, Vector3(ox, 0.48, 0.78), _mats.valance if ox == 0.0 else _mats.ochre, 8)
	_add_dusk_light(g, Vector3(0, 3.2, 2.2), Color(1.0, 0.65, 0.25), 2.5, 18.0)

func _build_pratap_pillar(root: Node3D, pos: Array, height_fn: Callable) -> void:
	var x := float(pos[0]); var z := float(pos[1])
	var y: float = float(height_fn.call(x, z))
	var g := Node3D.new()
	g.name = "PratapMallaPillar"
	g.position = Vector3(x, y, z)
	root.add_child(g)

	_add_box(g, Vector3(3.2, 0.35, 3.2), Vector3(0, 0.175, 0), _mats.stone)
	_add_box(g, Vector3(2.5, 0.4, 2.5), Vector3(0, 0.55, 0), _mats.stone)
	_add_box(g, Vector3(1.6, 0.65, 1.6), Vector3(0, 1.075, 0), _mats.stone)
	_add_cyl(g, 0.36, 0.49, 7.2, Vector3(0, 5.0, 0), _mats.stone)
	for ring_i in range(7):
		_add_cyl(g, 0.48, 0.50, 0.08, Vector3(0, 6.75 + float(ring_i) * 0.23, 0), _mats.stone)
	# Stacked lotus capital rings (basantapur-landmarks.js)
	_add_cyl(g, 0.72, 0.56, 0.28, Vector3(0, 8.60, 0), _mats.stone, 14)
	_add_cyl(g, 0.80, 0.70, 0.44, Vector3(0, 8.95, 0), _mats.stone, 14)
	_add_box(g, Vector3(1.65, 0.32, 1.65), Vector3(0, 9.05, 0), _mats.stone)
	for petal_i in range(12):
		var ang := float(petal_i) * TAU / 12.0
		_add_box(g, Vector3(0.18, 0.32, 0.14), Vector3(sin(ang) * 0.76, 9.20, cos(ang) * 0.76), _mats.stone)
	# Seated golden King Pratap Malla (knees, torso, arms, head & crown)
	_add_box(g, Vector3(0.95, 0.26, 0.62), Vector3(0, 9.38, 0), _mats.gold)
	_add_cyl(g, 0.28, 0.36, 0.82, Vector3(0, 9.72, 0), _mats.gold, 12)
	for side in [-1.0, 1.0]:
		_add_cyl(g, 0.08, 0.10, 0.44, Vector3(side * 0.46, 9.90, 0.06), _mats.gold, 8)
	_add_cyl(g, 0.18, 0.20, 0.32, Vector3(0, 10.26, 0), _mats.gold, 12)
	_add_cyl(g, 0.02, 0.22, 0.36, Vector3(0, 10.58, 0), _mats.gold, 12)
	# 5-hooded cobra canopy arching over the king
	_add_box(g, Vector3(0.14, 1.38, 0.14), Vector3(0, 10.26, -0.36), _mats.dark_shrine)
	_add_box(g, Vector3(0.16, 0.14, 0.42), Vector3(0, 10.95, -0.18), _mats.dark_shrine)
	for hi in range(-2, 3):
		var hy := 10.98 - float(abs(hi)) * 0.06
		_add_cyl(g, 0.07, 0.10, 0.26, Vector3(float(hi) * 0.13, hy, 0.04), _mats.gold, 8)

# --- Octagonal Pavilion & Multi-tier Pagodas --------------------------------

func _build_octagonal_pavilion(root: Node3D, faces: PackedVector3Array, poly: Array, height_fn: Callable) -> void:
	var c := _centroid(poly)
	var base := _min_height(poly, height_fn) - 0.2
	var g := Node3D.new()
	g.name = "OctagonalPavilion"
	root.add_child(g)

	var st_stone := SurfaceTool.new(); st_stone.begin(Mesh.PRIMITIVE_TRIANGLES)
	for step in range(5):
		var sp := _scale_poly(poly, c, 1.0 - float(step) * 0.055)
		var y0 := base + float(step) * 0.28
		_extrude_ring(st_stone, faces, sp, y0, y0 + 0.28)
		_flat_cap(st_stone, sp, y0 + 0.28)
	st_stone.set_material(_mats.stone)
	st_stone.generate_normals()
	_add_mi(g, st_stone.commit(), "Plinth")

	var st_wood := SurfaceTool.new(); st_wood.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_roof := SurfaceTool.new(); st_roof.begin(Mesh.PRIMITIVE_TRIANGLES)
	for tier in range(3):
		var s := pow(0.72, tier)
		var y := base + 1.4 + float(tier) * 2.55
		var wp := _scale_poly(poly, c, s * 0.65)
		_extrude_ring(st_wood, faces, wp, y, y + 1.65)
		var outer := _scale_poly(poly, c, s * 0.98)
		var inner := _scale_poly(poly, c, 0.05 if tier == 2 else s * 0.3)
		for i in range(outer.size()):
			var j := (i + 1) % outer.size()
			_quad(st_roof,
				Vector3(outer[i][0], y + 1.4, outer[i][1]),
				Vector3(outer[j][0], y + 1.4, outer[j][1]),
				Vector3(inner[j][0], y + 2.8, inner[j][1]),
				Vector3(inner[i][0], y + 2.8, inner[i][1]))
	st_wood.set_material(_mats.carved_wood); st_wood.generate_normals()
	st_roof.set_material(_mats.clay_tile); st_roof.generate_normals()
	_add_mi(g, st_wood.commit(), "Core")
	_add_mi(g, st_roof.commit(), "Roofs")
	_add_cyl(g, 0.06, 0.28, 0.9, Vector3(c.x, base + 9.6, c.y), _mats.gold)

func _build_pagoda_monument(root: Node3D, faces: PackedVector3Array, poly: Array, tiers: int, plinth_steps: int, plinth_h: float, height_fn: Callable, label: String) -> void:
	if poly.size() < 3:
		return
	var g := Node3D.new()
	g.name = label if not label.is_empty() else "Shrine"
	root.add_child(g)

	var c := _centroid(poly)
	var maju := label == "MajuDega"
	var shiva_p := label == "ShivaParvati"
	var featured := maju or shiva_p or label == "TrailokyaMohan" or label == "JaganNath" or label == "GopinathTemple"
	var base := _min_height(poly, height_fn) - 0.2
	var st_brick := SurfaceTool.new(); st_brick.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_wood := SurfaceTool.new(); st_wood.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_roof := SurfaceTool.new(); st_roof.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_under := SurfaceTool.new(); st_under.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_val := SurfaceTool.new(); st_val.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_stone := SurfaceTool.new(); st_stone.begin(Mesh.PRIMITIVE_TRIANGLES)
	var details := _detail_batch()
	var panels := _detail_batch()
	var roof_ribs := _detail_batch()
	var open_arcade := label == "Kasthamandap" or label == "JaganNath" or label == "GopinathTemple"

	var y := base
	var taper := 0.042 if maju else 0.06
	if plinth_steps > 0 and plinth_h > 0.0:
		var sh := plinth_h / float(plinth_steps)
		for s in range(plinth_steps):
			var sp := _scale_poly(poly, c, 1.0 - float(s) * taper)
			_extrude_ring(st_brick, faces, sp, y, y + sh)
			_flat_cap(st_brick, sp, y + sh)
			if featured:
				_plinth_nosing(st_stone, sp, c, y + sh)
			y += sh

	var deck_scale := 1.0 - float(maxi(plinth_steps - 1, 0)) * taper
	var cur_scale := deck_scale * (0.65 if maju else 0.80)
	for t in range(tiers):
		var tier_h := (3.3 if t == 0 else 2.5) if maju else (3.2 if t == 0 else 2.3)
		var wall_poly := _scale_poly(poly, c, cur_scale)
		if open_arcade and t == 0:
			_build_portico(details, st_stone, faces, wall_poly, c, y, y + tier_h - 0.25)
			var sanct_poly := _scale_poly(poly, c, cur_scale * 0.38)
			_extrude_ring(st_brick, faces, sanct_poly, y, y + tier_h)
		else:
			_extrude_ring(st_brick, faces, wall_poly, y, y + tier_h)

		if featured:
			_pagoda_panels(details, panels, wall_poly, c, y, tier_h, t)
		elif not (open_arcade and t == 0):
			var trim_poly := _scale_poly(poly, c, cur_scale * 1.02)
			_extrude_ring(st_wood, faces, trim_poly, y + tier_h * 0.35, y + tier_h * 0.62)

		# Swept curved clay-tile roof (4 slope segments + dark underside + diagonal timber struts)
		var eave_scale := deck_scale * 1.05 if maju and t == 0 else cur_scale * 1.34
		var ridge_scale := cur_scale * (0.12 if t == tiers - 1 else 0.54)
		var eave_y := y + tier_h - 0.30
		var ridge_y := y + tier_h + (2.05 if maju and t == 0 else 1.45)
		var segs := 4
		for s in range(segs):
			var t0 := float(s) / float(segs)
			var t1 := float(s + 1) / float(segs)
			var s0 := lerpf(eave_scale, ridge_scale, t0)
			var s1 := lerpf(eave_scale, ridge_scale, t1)
			var y0 := lerpf(eave_y, ridge_y, t0) + 0.26 * pow(1.0 - t0, 4.0)
			var y1 := lerpf(eave_y, ridge_y, t1) + 0.26 * pow(1.0 - t1, 4.0)
			var p0 := _scale_poly(poly, c, s0)
			var p1 := _scale_poly(poly, c, s1)
			for i in range(p0.size()):
				var j := (i + 1) % p0.size()
				var a := Vector3(p0[i][0], y0, p0[i][1])
				var b := Vector3(p0[j][0], y0, p0[j][1])
				var cc := Vector3(p1[j][0], y1, p1[j][1])
				var d := Vector3(p1[i][0], y1, p1[i][1])
				_quad(st_roof, a, b, cc, d)
				_quad(st_under, a - Vector3.UP * 0.08, b - Vector3.UP * 0.08, cc - Vector3.UP * 0.08, d - Vector3.UP * 0.08)

		var eave_poly := _scale_poly(poly, c, eave_scale)
		var ridge_poly := _scale_poly(poly, c, ridge_scale)
		var lip_y := eave_y + 0.26
		for i in range(eave_poly.size()):
			var j := (i + 1) % eave_poly.size()
			_add_beam(roof_ribs,
				Vector3(eave_poly[i][0], lip_y - 0.06, eave_poly[i][1]),
				Vector3(ridge_poly[i][0], ridge_y + 0.06, ridge_poly[i][1]), 0.16, 0.16)
			_add_beam(roof_ribs,
				Vector3(eave_poly[i][0], lip_y - 0.30, eave_poly[i][1]),
				Vector3(eave_poly[j][0], lip_y - 0.30, eave_poly[j][1]), 0.24, 0.30)
			_add_beam(roof_ribs,
				Vector3(ridge_poly[i][0], ridge_y + 0.06, ridge_poly[i][1]),
				Vector3(ridge_poly[j][0], ridge_y + 0.06, ridge_poly[j][1]), 0.22, 0.22)
		if maju and t == 0:
			_build_portico(details, st_stone, faces, _scale_poly(poly, c, deck_scale * 0.91), c, y, lip_y)
		for i in range(eave_poly.size()):
			var j := (i + 1) % eave_poly.size()
			_quad(st_val,
				Vector3(eave_poly[i][0], lip_y - 0.22, eave_poly[i][1]),
				Vector3(eave_poly[j][0], lip_y - 0.22, eave_poly[j][1]),
				Vector3(eave_poly[j][0], lip_y, eave_poly[j][1]),
				Vector3(eave_poly[i][0], lip_y, eave_poly[i][1]))
			# Diagonal carved timber struts (tundal) supporting the overhanging eaves
			var w0 := Vector2(wall_poly[i][0], wall_poly[i][1])
			var w1 := Vector2(wall_poly[j][0], wall_poly[j][1])
			var e0 := Vector2(eave_poly[i][0], eave_poly[i][1])
			var e1 := Vector2(eave_poly[j][0], eave_poly[j][1])
			var edge_len := w0.distance_to(w1)
			var n_struts := 6 - t * 2 if maju else maxi(2, int(edge_len / 2.2))
			if featured:
				var eave_frame := _wall_frame(e0, e1, c, lip_y)
				var eave_span := e0.distance_to(e1)
				var ends := maxi(1, roundi(eave_span / 0.42))
				for tooth in range(ends):
					var across := (float(tooth) + 0.5) / ends - 0.5
					_detail_box(details, eave_frame, Vector3(across * eave_span, -0.18, 0.045), Vector3(0.085, 0.16, 0.18))
			for si in range(n_struts):
				var frac := (float(si) + 0.5) / float(n_struts)
				var wp := w0.lerp(w1, frac)
				var ep := w0.lerp(w1, frac).lerp(e0.lerp(e1, frac), 0.78)
				var foot := Vector3(wp.x, y + tier_h * 0.53, wp.y)
				var head := Vector3(ep.x, lip_y - 0.05, ep.y)
				if featured:
					var axis := head - foot
					var brace := Transform3D(Basis(Quaternion(Vector3.UP, axis.normalized())), foot.lerp(head, 0.5))
					_detail_box(details, brace, Vector3.ZERO, Vector3(0.21, axis.length(), 0.18))
					_detail_box(details, brace, Vector3(0.0, -axis.length() * 0.32, 0.0), Vector3(0.30, 0.24, 0.24))
				else:
					_add_strut(st_wood, foot, head, 0.07)

		if t == tiers - 1:
			_flat_cap(st_roof, ridge_poly, ridge_y)
		y = ridge_y - 0.15
		cur_scale *= 0.68

	st_brick.set_material(_mats.shiva_parvati_peach if shiva_p else _mats.newar_brick); st_brick.generate_normals()
	st_roof.set_material(_mats.gilded_copper if label == "TalejuSanctuary" else _mats.clay_tile)
	st_roof.generate_normals()
	st_under.set_material(_mats.dark_eave_wood); st_under.generate_normals()
	st_val.set_material(_mats.valance); st_val.generate_normals()
	_add_mi(g, st_brick.commit(), "Walls")
	if featured or open_arcade:
		st_stone.set_material(_mats.stone); st_stone.generate_normals()
		_add_mi(g, st_stone.commit(), "DressedTerraceEdges")
		_finish_detail(g, details, _mats.carved_wood, "TimberFramesAndRafters")
		if featured:
			_finish_detail(g, panels, _mats.dark_eave_wood, "RecessedPanelling")
	else:
		st_wood.set_material(_mats.carved_wood); st_wood.generate_normals()
		_add_mi(g, st_wood.commit(), "TimberTrim")
	_add_mi(g, st_roof.commit(), "Roofs")
	_add_mi(g, st_under.commit(), "RoofUndersides")
	_add_mi(g, st_val.commit(), "Valances")
	_finish_detail(g, roof_ribs, _mats.dark_eave_wood, "RoofRibsAndRidges")
	_add_cyl(g, 0.05, 0.25, 1.1, Vector3(c.x, y + 0.5, c.y), _mats.gold)
	# Ceremonial gilded pataka banner draping down south roof slope on major temples
	if label == "MajuDega" or label == "TrailokyaMohan" or label == "JaganNath" or label == "TalejuSanctuary":
		var banner := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.55, 0.06, 3.8)
		banner.mesh = bm
		banner.material_override = _mats.gold
		banner.position = Vector3(c.x, y - 0.85, c.y + 1.95)
		banner.rotation.x = 0.52
		g.add_child(banner)

func _build_shiva_parvati(root: Node3D, faces: PackedVector3Array, poly: Array, height_fn: Callable) -> void:
	if poly.size() < 3:
		return
	var g := Node3D.new(); g.name = "ShivaParvati"; root.add_child(g)
	var c := _centroid(poly)
	var base := _min_height(poly, height_fn) - 0.2
	var st_brick := SurfaceTool.new(); st_brick.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_roof := SurfaceTool.new(); st_roof.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_under := SurfaceTool.new(); st_under.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_stone := SurfaceTool.new(); st_stone.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_val := SurfaceTool.new(); st_val.begin(Mesh.PRIMITIVE_TRIANGLES)
	var timber := _detail_batch()
	var dark_d := _detail_batch()

	# 3-stepped brick plinth (2.0 m high) with dressed stone nosing (ref_shivaparvati.jpg)
	var y := base
	for s in range(3):
		var sp := _scale_poly(poly, c, 1.0 - float(s) * 0.055)
		_extrude_ring(st_brick, faces, sp, y, y + 0.67)
		_flat_cap(st_brick, sp, y + 0.67)
		_plinth_nosing(st_stone, sp, c, y + 0.67)
		y += 0.67

	# Dachi Appa deep red brick main story + full-width dark carved wood upper gallery
	var wall_poly := _scale_poly(poly, c, 0.78)
	var body_h := 5.4
	_extrude_ring(st_brick, faces, wall_poly, y, y + 3.7)
	var upper_p := _scale_poly(poly, c, 0.80)
	_extrude_ring(st_under, faces, upper_p, y + 3.7, y + body_h)

	for i in range(wall_poly.size()):
		var a := Vector2(wall_poly[i][0], wall_poly[i][1])
		var b := Vector2(wall_poly[(i + 1) % wall_poly.size()][0], wall_poly[(i + 1) % wall_poly.size()][1])
		var span := a.distance_to(b)
		if span < 3.0:
			continue
		var frame := _wall_frame(a, b, c, y)
		# Brick dentil cornice + carved timber divider frieze
		_detail_box(timber, frame, Vector3(0, 3.65, 0.18), Vector3(span + 0.35, 0.22, 0.42))
		_detail_box(timber, frame, Vector3(0, body_h - 0.14, 0.22), Vector3(span + 0.45, 0.22, 0.48))
		var nbays := 5 if span > 10.0 else 3
		for bi in range(nbays):
			var bx := (float(bi) + 0.5 - float(nbays) * 0.5) * ((span - 1.2) / float(nbays))
			var is_center := (bi == nbays / 2)
			_lattice_panel(timber, dark_d, frame, Vector2(bx, 1.65), Vector2(1.45 if is_center else 1.28, 2.35), 4)
			# Arched carved wooden torana header over every bay
			_detail_box(timber, frame, Vector3(bx, 3.05, 0.22), Vector3(1.55, 0.42, 0.20))
			_detail_box(timber, frame, Vector3(bx, 4.55, 0.24), Vector3(1.22, 1.35, 0.22))
		# Central south facade: stone stairs + stone guardian lions + Shiva & Parvati upper gallery figures
		if frame.basis.z.z > 0.35:
			for step_i in range(6):
				var sy := base + (float(step_i) + 0.5) * 0.33
				var sz := 3.10 - float(step_i) * 0.42
				_add_box(g, Vector3(2.6, 0.34, 0.48), _wf(frame, Vector3(0, sy - y, sz)), _mats.stone)
			_add_stone_lion(g, _wf(frame, Vector3(-2.1, -0.1, 2.3)), _mats.lion_stone, frame.basis)
			_add_stone_lion(g, _wf(frame, Vector3(2.1, -0.1, 2.3)), _mats.lion_stone, frame.basis)
			_detail_box(dark_d, frame, Vector3(0, 4.55, 0.32), Vector3(1.35, 0.95, 0.28))
			var sp_pos := frame * Vector3(0.0, 4.55, 0.55)
			_add_cyl(g, 0.14, 0.17, 0.55, sp_pos - frame.basis.x * 0.26, _mats.plaster)
			_add_cyl(g, 0.13, 0.16, 0.52, sp_pos + frame.basis.x * 0.26, _mats.vermilion)

	# Single wide overhanging curved jhingati roof + crimson valance + 3 linked gold gajurs
	var eave_p := _scale_poly(poly, c, 0.99)
	var ridge_p := _scale_poly(poly, c, 0.24)
	var eave_y := y + body_h - 0.18
	var ridge_y := y + body_h + 2.40
	for i in range(eave_p.size()):
		var j := (i + 1) % eave_p.size()
		var pa := Vector3(eave_p[i][0], eave_y, eave_p[i][1])
		var pb := Vector3(eave_p[j][0], eave_y, eave_p[j][1])
		var pc := Vector3(ridge_p[j][0], ridge_y, ridge_p[j][1])
		var pd := Vector3(ridge_p[i][0], ridge_y, ridge_p[i][1])
		_quad(st_roof, pa, pb, pc, pd)
		_quad(st_under, pa - Vector3.UP * 0.08, pb - Vector3.UP * 0.08, pc - Vector3.UP * 0.08, pd - Vector3.UP * 0.08)
		_quad(st_val, pa - Vector3.UP * 0.24, pb - Vector3.UP * 0.24, pb, pa)
	_flat_cap(st_roof, ridge_p, ridge_y)

	st_brick.set_material(_mats.newar_brick); st_brick.generate_normals()
	st_roof.set_material(_mats.clay_tile); st_roof.generate_normals()
	st_under.set_material(_mats.dark_eave_wood); st_under.generate_normals()
	st_stone.set_material(_mats.stone); st_stone.generate_normals()
	st_val.set_material(_mats.valance); st_val.generate_normals()
	_add_mi(g, st_brick.commit(), "Walls")
	_add_mi(g, st_roof.commit(), "Roof")
	_add_mi(g, st_under.commit(), "UpperTimberGallery")
	_add_mi(g, st_stone.commit(), "PlinthNosing")
	_add_mi(g, st_val.commit(), "CrimsonValance")
	_finish_detail(g, timber, _mats.carved_wood, "CarvedTimber")
	_finish_detail(g, dark_d, _mats.dark_eave_wood, "WindowInfill")
	_add_box(g, Vector3(4.2, 0.22, 0.16), Vector3(c.x, ridge_y + 0.12, c.y), _mats.gold)
	for gx: float in [-1.45, 0.0, 1.45]:
		_add_cyl(g, 0.05, 0.24, 1.05, Vector3(c.x + gx, ridge_y + 0.55, c.y), _mats.gold)
	_add_dusk_light(g, Vector3(c.x, y + 4.0, c.y + 4.5), Color(1.0, 0.72, 0.35), 2.8, 22.0)

func _build_kasthamandap(root: Node3D, faces: PackedVector3Array, poly: Array, height_fn: Callable) -> void:
	if poly.size() < 3:
		return
	var g := Node3D.new(); g.name = "Kasthamandap"; root.add_child(g)
	var c := _centroid(poly)
	var base := _min_height(poly, height_fn) - 0.15
	var st_brick := SurfaceTool.new(); st_brick.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_stone := SurfaceTool.new(); st_stone.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_roof := SurfaceTool.new(); st_roof.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_under := SurfaceTool.new(); st_under.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_val := SurfaceTool.new(); st_val.begin(Mesh.PRIMITIVE_TRIANGLES)
	var timber := _detail_batch()

	# Low 2-step brick plinth + surrounding perimeter timber picket fence (ref_kasthamandap.jpg)
	var y := base
	for s in range(2):
		var sp := _scale_poly(poly, c, 1.0 - float(s) * 0.04)
		_extrude_ring(st_brick, faces, sp, y, y + 0.45)
		_flat_cap(st_brick, sp, y + 0.45)
		_plinth_nosing(st_stone, sp, c, y + 0.45)
		y += 0.45

	var fence_p := _scale_poly(poly, c, 1.06)
	for i in range(fence_p.size()):
		var a := Vector2(fence_p[i][0], fence_p[i][1])
		var b := Vector2(fence_p[(i + 1) % fence_p.size()][0], fence_p[(i + 1) % fence_p.size()][1])
		var span := a.distance_to(b)
		var ff := _wall_frame(a, b, c, base + 0.15)
		_detail_box(timber, ff, Vector3(0, 0.85, 0), Vector3(span, 0.08, 0.08))
		_detail_box(timber, ff, Vector3(0, 0.35, 0), Vector3(span, 0.08, 0.08))
		var posts := maxi(4, floori(span / 0.45))
		for pi in range(posts + 1):
			var px := (float(pi) / float(posts) - 0.5) * span
			_detail_box(timber, ff, Vector3(px, 0.55, 0), Vector3(0.08, 1.10, 0.08))

	# Ground open salwood colonnade (4 massive center pillars + outer colonnade + side carved balconies)
	var inner_c := _scale_poly(poly, c, 0.24)
	for pt in inner_c:
		_add_box(g, Vector3(0.55, 3.6, 0.55), Vector3(pt[0], y + 1.8, pt[1]), _mats.carved_wood)
	var outer_p := _scale_poly(poly, c, 0.84)
	for i in range(outer_p.size()):
		var p0 := Vector2(outer_p[i][0], outer_p[i][1])
		var p1 := Vector2(outer_p[(i + 1) % outer_p.size()][0], outer_p[(i + 1) % outer_p.size()][1])
		for k in range(5):
			var p := p0.lerp(p1, float(k) / 4.0)
			_add_box(g, Vector3(0.32, 3.3, 0.32), Vector3(p.x, y + 1.65, p.y), _mats.carved_wood)
	# Tiered roofs & open 2nd-floor timber balustrade gallery (3 full tiers matching real Kasthamandap)
	var tiers_cfg := [
		[0.54, 1.05, 0.56, 3.1, 1.85], # 1st broad ground roof
		[0.44, 0.72, 0.38, 2.7, 1.45], # 2nd roof over open timber gallery
		[0.24, 0.44, 0.08, 2.1, 1.35], # 3rd crown roof
	]
	var cur_y := y
	for t in range(3):
		var cfg: Array = tiers_cfg[t]
		var wscale: float = cfg[0]; var escale: float = cfg[1]; var rscale: float = cfg[2]
		var wall_h: float = cfg[3]; var rise_h: float = cfg[4]
		if t > 0:
			var wp := _scale_poly(poly, c, wscale)
			_extrude_ring(st_brick if t == 1 else st_under, faces, wp, cur_y, cur_y + wall_h)
		if t == 1:
			# Open 2nd-floor timber colonnade & wrap-around wooden balcony railing
			var bal_p := _scale_poly(poly, c, 0.57)
			for i in range(bal_p.size()):
				var ba := Vector2(bal_p[i][0], bal_p[i][1])
				var bb := Vector2(bal_p[(i + 1) % bal_p.size()][0], bal_p[(i + 1) % bal_p.size()][1])
				var bf := _wall_frame(ba, bb, c, cur_y)
				var bspan := ba.distance_to(bb)
				_detail_box(timber, bf, Vector3(0, 0.78, 0), Vector3(bspan, 0.10, 0.14))
				for bi in range(9):
					var bx := (float(bi) / 8.0 - 0.5) * bspan
					_detail_box(timber, bf, Vector3(bx, 0.42, 0), Vector3(0.10, 0.85, 0.10))
					_detail_box(timber, bf, Vector3(bx, 1.35, 0), Vector3(0.20, 2.55, 0.20))
		var eave_p := _scale_poly(poly, c, escale)
		var ridge_p := _scale_poly(poly, c, rscale)
		var ey := cur_y + wall_h - 0.15
		var ry := cur_y + wall_h + rise_h
		for i in range(eave_p.size()):
			var j := (i + 1) % eave_p.size()
			var ea := Vector3(eave_p[i][0], ey, eave_p[i][1])
			var eb := Vector3(eave_p[j][0], ey, eave_p[j][1])
			var rc := Vector3(ridge_p[j][0], ry, ridge_p[j][1])
			var rd := Vector3(ridge_p[i][0], ry, ridge_p[i][1])
			_quad(st_roof, ea, eb, rc, rd)
			_quad(st_under, ea - Vector3.UP * 0.08, eb - Vector3.UP * 0.08, rc - Vector3.UP * 0.08, rd - Vector3.UP * 0.08)
			_quad(st_val, ea - Vector3.UP * 0.24, eb - Vector3.UP * 0.24, eb, ea)
		if t == 2:
			_flat_cap(st_roof, ridge_p, ry)
		cur_y = ry - 0.15

	st_brick.set_material(_mats.newar_brick); st_brick.generate_normals()
	st_stone.set_material(_mats.stone); st_stone.generate_normals()
	st_roof.set_material(_mats.clay_tile); st_roof.generate_normals()
	st_under.set_material(_mats.dark_eave_wood); st_under.generate_normals()
	st_val.set_material(_mats.valance); st_val.generate_normals()
	_add_mi(g, st_brick.commit(), "PlinthAndWalls")
	_add_mi(g, st_stone.commit(), "StoneNosing")
	_add_mi(g, st_roof.commit(), "Roofs")
	_add_mi(g, st_under.commit(), "TimberUnder")
	_add_mi(g, st_val.commit(), "Valances")
	_finish_detail(g, timber, _mats.carved_wood, "KasthamandapTimber")
	_add_cyl(g, 0.10, 0.42, 1.35, Vector3(c.x, cur_y + 0.65, c.y), _mats.bronze, 12)
	_add_cyl(g, 0.04, 0.18, 0.65, Vector3(c.x, cur_y + 1.55, c.y), _mats.gold, 12)

func _wf(frame: Transform3D, local: Vector3) -> Vector3:
	return frame * local

func _add_stone_lion(parent: Node3D, pos: Vector3, mat: Material, wall_basis: Basis) -> void:
	var lion := Node3D.new()
	lion.position = pos
	lion.basis = wall_basis
	parent.add_child(lion)
	# Plinth pedestal
	_add_box(lion, Vector3(0.76, 0.34, 1.15), Vector3(0, 0.17, 0), _mats.stone)
	# Seated torso + muscular forequarters (sculpted cylinders/spheres instead of rectangular slab)
	_add_cyl(lion, 0.24, 0.30, 0.72, Vector3(0, 0.70, 0.05), mat, 10)
	_add_box(lion, Vector3(0.40, 0.36, 0.68), Vector3(0, 0.52, -0.10), mat)
	# Sculpted rounded lion head + curled mane ruff + forelegs
	var head := MeshInstance3D.new()
	var sm := SphereMesh.new(); sm.radius = 0.24; sm.height = 0.46; sm.radial_segments = 10; sm.rings = 6; sm.material = mat
	head.mesh = sm; head.position = Vector3(0, 1.16, 0.18)
	lion.add_child(head)
	_add_cyl(lion, 0.28, 0.31, 0.22, Vector3(0, 1.05, 0.10), mat, 10)
	_add_box(lion, Vector3(0.18, 0.14, 0.16), Vector3(0, 1.12, 0.34), mat)
	for lx: float in [-0.15, 0.15]:
		_add_cyl(lion, 0.08, 0.09, 0.58, Vector3(lx, 0.62, 0.24), mat, 8)
		_add_box(lion, Vector3(0.08, 0.12, 0.08), Vector3(lx * 0.95, 1.36, 0.14), mat)

func _plinth_nosing(mesh: SurfaceTool, ring: Array, center: Vector2, height: float) -> void:
	var inner := _scale_poly(ring, center, 0.975)
	for edge in range(ring.size()):
		var next := (edge + 1) % ring.size()
		var outer_a := Vector3(ring[edge][0], height + 0.014, ring[edge][1])
		var outer_b := Vector3(ring[next][0], height + 0.014, ring[next][1])
		var inner_a := Vector3(inner[edge][0], outer_a.y, inner[edge][1])
		var inner_b := Vector3(inner[next][0], outer_b.y, inner[next][1])
		_quad(mesh, outer_a, outer_b, inner_b, inner_a)
		var outward := Vector3(outer_a.x - center.x, 0.0, outer_a.z - center.y).normalized() * 0.025
		var next_outward := Vector3(outer_b.x - center.x, 0.0, outer_b.z - center.y).normalized() * 0.025
		_quad(mesh, outer_a + outward, outer_a + outward - Vector3.UP * 0.095, outer_b + next_outward - Vector3.UP * 0.095, outer_b + next_outward)

func _build_portico(timber: SurfaceTool, stone: SurfaceTool, faces: PackedVector3Array, ring: Array, center: Vector2, base: float, lintel: float) -> void:
	var post_height := lintel - base
	for edge in range(ring.size()):
		var start := Vector2(ring[edge][0], ring[edge][1])
		var end := Vector2(ring[(edge + 1) % ring.size()][0], ring[(edge + 1) % ring.size()][1])
		var frame := _wall_frame(start, end, center, base)
		var span := start.distance_to(end)
		_detail_box(timber, frame, Vector3(0, post_height - 0.19, 0), Vector3(span + 0.28, 0.34, 0.42))
		for post_index in range(4):
			var across := (-0.5 + float(post_index) * 0.25) * span
			var post := frame * Vector3(across, 0, 0)
			var pad: Array = []
			for corner in [Vector3(-0.18, 0, -0.18), Vector3(0.18, 0, -0.18), Vector3(0.18, 0, 0.18), Vector3(-0.18, 0, 0.18)]:
				var point: Vector3 = post + frame.basis * corner
				pad.append([point.x, point.z])
			_extrude_ring(stone, faces, pad, base, base + 0.22)
			_flat_cap(stone, pad, base + 0.22)
			_detail_box(timber, frame, Vector3(across, post_height * 0.5, 0), Vector3(0.27, post_height - 0.35, 0.27))
			_detail_box(timber, frame, Vector3(across, post_height - 0.52, 0), Vector3(0.43, 0.19, 0.39))

func _pagoda_panels(timber: SurfaceTool, panels: SurfaceTool, ring: Array, center: Vector2, base: float, height: float, tier: int) -> void:
	for edge in range(ring.size()):
		var start := Vector2(ring[edge][0], ring[edge][1])
		var end := Vector2(ring[(edge + 1) % ring.size()][0], ring[(edge + 1) % ring.size()][1])
		var span := start.distance_to(end)
		if span < 2.0:
			continue
		var frame := _wall_frame(start, end, center, base)
		_detail_box(timber, frame, Vector3(0, height * 0.79, 0.045), Vector3(span, 0.16, 0.19))
		if tier == 0:
			_lattice_panel(timber, panels, frame, Vector2(0, 1.15), Vector2(minf(span * 0.44, 2.2), 2.16), 5)
			if span > 5.2:
				for side in [-1.0, 1.0]:
					_lattice_panel(timber, panels, frame, Vector2(span * 0.29 * side, 1.48), Vector2(0.78, 1.14), 3)
		else:
			var count := 3 if span > 5.4 else 1
			for panel_index in range(count):
				var across := (float(panel_index) - (count - 1) * 0.5) * span * 0.25
				_lattice_panel(timber, panels, frame, Vector2(across, height * 0.47), Vector2(minf(span * 0.46, 1.1), 1.06), 4)

func _build_santanesvara(root: Node3D, faces: PackedVector3Array, height_fn: Callable) -> void:
	var center := Vector2(-951.40, 649.94)
	var base: float = height_fn.call(center.x, center.y) + paving_offset(center.x, center.y)
	var shrine := Node3D.new()
	shrine.name = "Santanesvara"
	root.add_child(shrine)
	var stone := SurfaceTool.new()
	stone.begin(Mesh.PRIMITIVE_TRIANGLES)
	stone.set_smooth_group(-1)

	for step in range(3):
		var radius := 1.48 - float(step) * 0.14
		var ring: Array = []
		for side in range(4):
			var corner := Vector2.from_angle(PI * 0.19 + float(side) * TAU / 4.0) * radius
			ring.append([center.x + corner.x, center.y + corner.y])
		var bottom := base + float(step) * 0.17
		_extrude_ring(stone, faces, ring, bottom, bottom + 0.17)
		_flat_cap(stone, ring, bottom + 0.17)

	var profile := [Vector2(0.0, 0.96), Vector2(1.29, 0.96), Vector2(1.37, 1.04),
		Vector2(1.55, 1.04), Vector2(1.67, 0.91), Vector2(2.24, 0.86),
		Vector2(2.90, 0.76), Vector2(3.44, 0.61), Vector2(3.91, 0.45), Vector2(4.24, 0.29), Vector2(4.36, 0.30)]
	var lower: Array[Vector3] = []
	for section in profile:
		var upper: Array[Vector3] = []
		for rib in range(16):
			var angle := float(rib) * TAU / 16.0
			var rib_scale := 1.0 if rib % 2 == 0 else 0.88
			var point: Vector2 = center + Vector2.from_angle(angle) * section.y * rib_scale
			upper.append(Vector3(point.x, base + 0.51 + section.x, point.y))
		if not lower.is_empty():
			for rib in range(16):
				var next := (rib + 1) % 16
				_quad(stone, lower[rib], upper[rib], upper[next], lower[next])
				if section.x == 1.29:
					faces.append_array(PackedVector3Array([lower[rib], upper[rib], upper[next], lower[rib], upper[next], lower[next]]))
		lower = upper
	stone.set_material(_mats.plaster)
	stone.generate_normals()
	_add_mi(shrine, stone.commit(), "LimewashedShikhara")
	_add_cyl(shrine, 0.26, 0.30, 0.13, Vector3(center.x, base + 4.93, center.y), _mats.stone)
	_add_cyl(shrine, 0.035, 0.19, 0.52, Vector3(center.x, base + 5.22, center.y), _mats.bronze)

func _wall_frame(start: Vector2, end: Vector2, center: Vector2, height: float) -> Transform3D:
	var mid := start.lerp(end, 0.5)
	var tangent := (end - start).normalized()
	var normal := Vector2(-tangent.y, tangent.x)
	if normal.dot(mid - center) < 0.0:
		tangent = -tangent
		normal = -normal
	return Transform3D(Basis(Vector3(tangent.x, 0, tangent.y), Vector3.UP, Vector3(normal.x, 0, normal.y)), Vector3(mid.x, height, mid.y))

func _detail_batch() -> SurfaceTool:
	var batch := SurfaceTool.new()
	batch.begin(Mesh.PRIMITIVE_TRIANGLES)
	return batch

func _detail_box(batch: SurfaceTool, frame: Transform3D, position: Vector3, size: Vector3, angle := 0.0) -> void:
	var shape := Basis(Vector3.BACK, angle) * Basis.from_scale(size)
	batch.append_from(_detail_cube, 0, frame * Transform3D(shape, position))

func _finish_detail(root: Node3D, batch: SurfaceTool, material: Material, label: String) -> void:
	batch.set_material(material)
	_add_mi(root, batch.commit(), label)

func _lattice_panel(timber: SurfaceTool, infill: SurfaceTool, frame: Transform3D, position: Vector2, size: Vector2, divisions: int) -> void:
	var width := size.x
	var height := size.y
	_detail_box(infill, frame, Vector3(position.x, position.y, 0.032), Vector3(width, height, 0.075))
	for side in [-1.0, 1.0]:
		_detail_box(timber, frame, Vector3(position.x + side * width * 0.5, position.y, 0.09), Vector3(0.105, height + 0.17, 0.13))
		_detail_box(timber, frame, Vector3(position.x, position.y + side * height * 0.5, 0.10), Vector3(width + 0.22, 0.12, 0.19))
	_detail_box(timber, frame, Vector3(position.x, position.y + height * 0.5 + 0.10, 0.14), Vector3(width + 0.30, 0.085, 0.23))
	var spacing := width / float(divisions)
	for partition in range(1, divisions):
		var panel_x := position.x - width * 0.5 + spacing * float(partition)
		_detail_box(timber, frame, Vector3(panel_x, position.y, 0.084), Vector3(0.035, height, 0.045))
	for row in [-0.22, 0.22]:
		_detail_box(timber, frame, Vector3(position.x, position.y + height * row, 0.085), Vector3(width, 0.035, 0.045))
	for cell in range(divisions):
		var panel_x := position.x - width * 0.5 + spacing * (float(cell) + 0.5)
		for angle in [-PI * 0.25, PI * 0.25]:
			_detail_box(timber, frame, Vector3(panel_x, position.y, 0.091), Vector3(spacing, 0.025, 0.04), angle)

func _add_beam(batch: SurfaceTool, a: Vector3, b: Vector3, width: float, depth: float) -> void:
	var axis := b - a
	if axis.length_squared() < 0.0001:
		return
	var frame := Transform3D(Basis(Quaternion(Vector3.UP, axis.normalized())), a.lerp(b, 0.5))
	_detail_box(batch, frame, Vector3.ZERO, Vector3(width, axis.length(), depth))

func _add_strut(st: SurfaceTool, a: Vector3, b: Vector3, hw: float) -> void:
	var dir := (b - a).normalized()
	var side := dir.cross(Vector3.UP)
	if side.length_squared() < 0.001:
		side = Vector3.RIGHT
	side = side.normalized() * hw
	var up := Vector3.UP * hw
	_quad(st, a - side, a + side, b + side, b - side)
	_quad(st, a - up, a + up, b + up, b - up)

# --- Geometry helpers -------------------------------------------------------

func _extrude_ring(st: SurfaceTool, faces: PackedVector3Array, pts: Array, base: float, top: float) -> void:
	st.set_smooth_group(-1)
	var n := pts.size()
	for i in range(n):
		var a: Array = pts[i]
		var b: Array = pts[(i + 1) % n]
		var a0 := Vector3(a[0], base, a[1])
		var b0 := Vector3(b[0], base, b[1])
		var at := Vector3(a[0], top, a[1])
		var bt := Vector3(b[0], top, b[1])
		_quad(st, a0, at, bt, b0)
		faces.push_back(a0); faces.push_back(at); faces.push_back(bt)
		faces.push_back(a0); faces.push_back(bt); faces.push_back(b0)
		faces.push_back(a0); faces.push_back(bt); faces.push_back(at)
		faces.push_back(a0); faces.push_back(b0); faces.push_back(bt)

func _flat_cap(st: SurfaceTool, pts: Array, y: float) -> void:
	var pv := _to_vec2_array(pts)
	var idx := Geometry2D.triangulate_polygon(pv)
	for k in range(0, idx.size(), 3):
		for m in [k, k + 1, k + 2]:
			var v := pv[idx[m]]
			st.add_vertex(Vector3(v.x, y, v.y))

func _to_vec2_array(pts: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in pts:
		out.append(Vector2(p[0], p[1]))
	return out

func _scale_poly(pts: Array, c: Vector2, s: float) -> Array:
	var out: Array = []
	for p in pts:
		out.append([c.x + (float(p[0]) - c.x) * s, c.y + (float(p[1]) - c.y) * s])
	return out

func _centroid(pts: Array) -> Vector2:
	var sx := 0.0; var sz := 0.0
	for p in pts:
		sx += float(p[0]); sz += float(p[1])
	return Vector2(sx / maxf(float(pts.size()), 1.0), sz / maxf(float(pts.size()), 1.0))

func _min_height(pts: Array, height_fn: Callable) -> float:
	var m := INF
	for p in pts:
		m = minf(m, height_fn.call(float(p[0]), float(p[1])))
	return m

func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	st.add_vertex(a); st.add_vertex(b); st.add_vertex(c)
	st.add_vertex(a); st.add_vertex(c); st.add_vertex(d)

func _add_mi(parent: Node3D, mesh: Mesh, label: String) -> void:
	var mi := MeshInstance3D.new()
	mi.name = label
	mi.mesh = mesh
	parent.add_child(mi)

func _add_box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	bm.material = mat
	mi.mesh = bm
	mi.position = pos
	parent.add_child(mi)

func _add_cyl(parent: Node3D, top_r: float, bot_r: float, h: float, pos: Vector3, mat: Material, segs := 12) -> void:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = top_r
	cm.bottom_radius = bot_r
	cm.height = h
	cm.radial_segments = segs
	cm.material = mat
	mi.mesh = cm
	mi.position = pos
	parent.add_child(mi)

func _add_light_pool(parent: Node3D, pos: Vector3, radius: float) -> void:
	var pm := PlaneMesh.new()
	pm.size = Vector2(radius * 2.0, radius * 2.0)
	pm.material = _mats.light_pool
	var mi := MeshInstance3D.new()
	mi.name = "GroundLightPool"
	mi.mesh = pm
	mi.position = pos + Vector3.UP * 0.035
	parent.add_child(mi)

func _add_dusk_light(parent: Node3D, pos: Vector3, col: Color, energy: float, rng: float) -> void:
	var l := OmniLight3D.new()
	l.position = pos
	l.light_color = col
	l.light_energy = energy
	l.omni_range = rng
	l.visible = _dusk
	parent.add_child(l)
	_dusk_lights.append(l)

func _build_kumari_trim(root: Node3D, outer: Array, base: float, h: float) -> void:
	var g := Node3D.new()
	g.name = "KumariGharTrim"
	root.add_child(g)
	var timber := _detail_batch()
	var infill := _detail_batch()
	var val_st := SurfaceTool.new(); val_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var center := _centroid(outer)
	for edge in range(outer.size()):
		var start := Vector2(outer[edge][0], outer[edge][1])
		var end := Vector2(outer[(edge + 1) % outer.size()][0], outer[(edge + 1) % outer.size()][1])
		var span := start.distance_to(end)
		if span < 0.15:
			continue
		var frame := _wall_frame(start, end, center, base)
		for band in [Vector2(3.05, 0.17), Vector2(6.12, 0.16), Vector2(h - 0.50, 0.22), Vector2(h - 0.29, 0.14)]:
			_detail_box(timber, frame, Vector3(0, band.x, 0.05), Vector3(span + 0.05, band.y, 0.20))
		# Pleated crimson cloth valance under Kumari Ghar eaves (ref_kumari.jpg)
		var v0 := frame * Vector3(-span * 0.5, h - 0.35, 0.48)
		var v1 := frame * Vector3(span * 0.5, h - 0.35, 0.48)
		_quad(val_st, v0 - Vector3.UP * 0.26, v1 - Vector3.UP * 0.26, v1, v0)
		if span < 2.6:
			continue
		var bays := maxi(1, floori(span / 2.9))
		var bay_width := span / bays
		for bay in range(bays):
			var across := (float(bay) + 0.5 - float(bays) * 0.5) * bay_width
			if edge == 0 and bay == floori(bays * 0.5):
				_lattice_panel(timber, infill, frame, Vector2(across, 1.52), Vector2(1.65, 2.75), 5)
				# White-and-crimson entrance guardian lions flanking Kumari Ghar portal
				_add_stone_lion(g, _wf(frame, Vector3(across - 1.55, 0.0, 1.05)), _mats.plaster, frame.basis)
				_add_stone_lion(g, _wf(frame, Vector3(across + 1.55, 0.0, 1.05)), _mats.plaster, frame.basis)
				# Projecting gilded/vermilion central upper Kumari window bay
				_add_box(g, Vector3(2.2, 1.65, 0.42), _wf(frame, Vector3(across, 7.65, 0.24)), _mats.valance)
				_add_box(g, Vector3(1.1, 1.15, 0.48), _wf(frame, Vector3(across, 7.65, 0.28)), _mats.gold)
			_lattice_panel(timber, infill, frame, Vector2(across, 4.77), Vector2(1.13, 1.38), 4)
			_lattice_panel(timber, infill, frame, Vector2(across, 7.65), Vector2(1.58 if edge == 0 else 1.12, 1.48), 5)
			_detail_box(timber, frame, Vector3(across, h - 0.72, 0.13), Vector3(0.17, 0.32, 0.39))
	_finish_detail(g, timber, _mats.carved_wood, "CarvedWindowFrames")
	_finish_detail(g, infill, _mats.dark_eave_wood, "WindowRecesses")
	val_st.set_material(_mats.valance); val_st.generate_normals()
	_add_mi(g, val_st.commit(), "KumariValance")

func _build_market_shrine(root: Node3D, faces: PackedVector3Array, poly: Array, height_fn: Callable) -> void:
	if poly.size() < 3:
		return
	var c := _centroid(poly)
	var base: float = float(height_fn.call(c.x, c.y)) + paving_offset(c.x, c.y) - 0.10
	var g := Node3D.new(); g.name = "BasantapurMarketShrine"; root.add_child(g)
	# White domed Mahadev shrine & flanking low brick resting walls (basantapur-market.js)
	_add_box(g, Vector3(3.4, 0.28, 3.4), Vector3(c.x, base + 0.14, c.y), _mats.plaster)
	_add_box(g, Vector3(2.6, 2.30, 2.6), Vector3(c.x, base + 1.40, c.y), _mats.plaster)
	_add_box(g, Vector3(1.15, 1.80, 0.10), Vector3(c.x, base + 1.18, c.y - 1.33), _mats.dark_shrine)
	_add_box(g, Vector3(3.1, 0.17, 3.1), Vector3(c.x, base + 2.60, c.y), _mats.plaster)
	_add_box(g, Vector3(3.4, 0.17, 3.4), Vector3(c.x, base + 2.82, c.y), _mats.plaster)
	_add_box(g, Vector3(2.5, 0.17, 2.5), Vector3(c.x, base + 3.05, c.y), _mats.plaster)
	_add_cyl(g, 0.35, 1.55, 1.35, Vector3(c.x, base + 3.65, c.y), _mats.plaster, 4)
	_add_cyl(g, 0.08, 0.16, 0.45, Vector3(c.x, base + 4.55, c.y), _mats.gold, 8)
	for side in [-1.0, 1.0]:
		_add_box(g, Vector3(0.28, 0.65, 4.8), Vector3(c.x + side * 2.8, base + 0.33, c.y + 1.0), _mats.newar_brick)
		_add_box(g, Vector3(0.46, 0.10, 4.9), Vector3(c.x + side * 2.8, base + 0.70, c.y + 1.0), _mats.plaster)
	var sc := 0.5
	var sp := _scale_poly(poly, c, sc)
	var st_c := SurfaceTool.new(); st_c.begin(Mesh.PRIMITIVE_TRIANGLES)
	_extrude_ring(st_c, faces, sp, base, base + 2.6)

func _build_market_frontages(root: Node3D, faces: PackedVector3Array, height_fn: Callable) -> void:
	var timber := _detail_batch()
	var infill := _detail_batch()
	var trim_white := _detail_batch()
	for mb in _data.get("market_buildings", []):
		var poly: Array = mb.get("poly", [])
		if poly.size() < 3:
			continue
		var style := String(mb.get("style", "festive" if bool(mb.get("festive", false)) else "cream"))
		var h := float(mb.get("h", 17.4 if style == "festive" else 17.0))
		var base := _min_height(poly, height_fn) - 0.3
		var top := base + h
		var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_extrude_ring(st, faces, poly, base, top)
		if style == "festive":
			st.set_material(_mats.ochre)
		elif style == "cafe":
			st.set_material(_mats.newar_brick)
		else:
			st.set_material(_mats.plaster)
		st.generate_normals()
		_add_mi(root, st.commit(), "MarketFrontage")
		var center := _centroid(poly)
		var roof := SurfaceTool.new(); roof.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in range(poly.size()):
			var j := (i + 1) % poly.size()
			roof.add_vertex(Vector3(poly[i][0], top, poly[i][1]))
			roof.add_vertex(Vector3(poly[j][0], top, poly[j][1]))
			roof.add_vertex(Vector3(center.x, top + 1.15, center.y))
		roof.set_material(_mats.clay_tile); roof.generate_normals()
		_add_mi(root, roof.commit(), "MarketPitchedRoof")
		# Rooftop parasols on Festive Fare terrace
		if style == "festive" and not _mats.stall_awnings.is_empty():
			for ui in [-1, 0, 1]:
				var ux := center.x + float(ui) * 5.2
				var uz := center.y
				_add_cyl(root, 0.04, 0.04, 1.4, Vector3(ux, top + 0.7, uz), _mats.carved_wood, 6)
				_add_cyl(root, 0.08, 1.15, 0.45, Vector3(ux, top + 1.45, uz), _mats.stall_awnings[(ui + 2) % _mats.stall_awnings.size()], 8)
		var floors := maxi(3, floori(h / 3.2))
		for edge in range(poly.size()):
			var start := Vector2(poly[edge][0], poly[edge][1])
			var end := Vector2(poly[(edge + 1) % poly.size()][0], poly[(edge + 1) % poly.size()][1])
			var span := start.distance_to(end)
			if span < 3.1:
				continue
			var frame := _wall_frame(start, end, center, base)
			var bays := maxi(2, floori(span / 2.85))
			var bay_width := span / bays
			_detail_box(timber if style == "heritage" or style == "cafe" else trim_white, frame, Vector3(0, h - 0.16, 0.18), Vector3(span + 0.12, 0.28, 0.48))
			for fl in range(1, floors):
				var ly := 0.45 + float(fl) * 3.15
				if ly > h - 1.6:
					continue
				_detail_box(trim_white if style == "cream" or style == "hotel" else timber, frame, Vector3(0.0, ly + 0.06, 0.08), Vector3(span, 0.14, 0.28))
				# Cream balcony building projecting upper railings
				if style == "cream" and (fl == 2 or fl == 3) and frame.basis.z.z < -0.3:
					_detail_box(trim_white, frame, Vector3(0, ly - 0.06, 0.48), Vector3(span - 0.4, 0.14, 0.90))
					_detail_box(trim_white, frame, Vector3(0, ly + 0.78, 0.88), Vector3(span - 0.4, 0.08, 0.08))
				for bay in range(bays):
					var across := (float(bay) + 0.5 - float(bays) * 0.5) * bay_width
					_lattice_panel(timber, infill, frame, Vector2(across, ly + 1.15), Vector2(1.08, 1.48), 3)
			if frame.basis.z.z < -0.35 or frame.basis.z.x > 0.35:
				for bay in range(bays):
					var across := (float(bay) + 0.5 - float(bays) * 0.5) * bay_width
					_lattice_panel(timber, infill, frame, Vector2(across, 1.40), Vector2(bay_width * 0.78, 2.5), 4)
	_finish_detail(root, timber, _mats.carved_wood, "MarketWindowJoinery")
	_finish_detail(root, infill, _mats.shutter, "MarketShutters")
	_finish_detail(root, trim_white, _mats.plaster, "MarketBalconies")

func _build_market_stalls(root: Node3D, height_fn: Callable) -> void:
	if _mats.stall_awnings.is_empty():
		return
	var g := Node3D.new()
	g.name = "MarketStalls"
	root.add_child(g)
	# 1. Rows of ground-spread Basantapur souvenir cloths/rugs with brass singing bowls & curios
	var mat_origin := Vector2(-936.0, 682.0)
	for row in range(3):
		for col in range(8):
			var mx := mat_origin.x + float(col) * 5.2 + float(row % 2) * 1.4
			var mz := mat_origin.y + float(row) * 5.6
			if Vector2(mx, mz).distance_to(Vector2(-919.0, 691.8)) < 4.5:
				continue
			var my: float = float(height_fn.call(mx, mz)) + paving_offset(mx, mz)
			var rug := Node3D.new()
			rug.position = Vector3(mx, my, mz)
			rug.rotation.y = (float((row + col) % 3) - 1.0) * 0.08
			g.add_child(rug)
			var cloth_m := _mats.stall_awnings[(row * 3 + col) % _mats.stall_awnings.size()]
			_add_box(rug, Vector3(2.8, 0.035, 1.75), Vector3(0, 0.018, 0), cloth_m)
			_add_box(rug, Vector3(2.5, 0.015, 1.45), Vector3(0, 0.038, 0), _mats.ochre if col % 2 == 0 else _mats.valance)
			# Brass singing bowls, prayer wheels & stacked goods arranged on cloth
			for item in range(4):
				var ix := (float(item) - 1.5) * 0.58
				_add_cyl(rug, 0.14, 0.10, 0.09, Vector3(ix, 0.09, -0.25), _mats.gold, 8)
				_add_box(rug, Vector3(0.32, 0.12, 0.38), Vector3(ix, 0.10, 0.35), _mats.stall_awnings[(col + item) % _mats.stall_awnings.size()])

	# 2. Covered timber souvenir stalls around Basantapur Dabali & Maru edge
	var positions := [
		Vector3(-902.0, 0.0, 682.0), Vector3(-894.0, 0.0, 684.0),
		Vector3(-886.0, 0.0, 683.0), Vector3(-878.0, 0.0, 685.0),
		Vector3(-945.0, 0.0, 650.0), Vector3(-947.0, 0.0, 642.0),
		Vector3(-915.0, 0.0, 615.0), Vector3(-907.0, 0.0, 614.0),
	]
	for i in range(positions.size()):
		var p: Vector3 = positions[i]
		var y: float = float(height_fn.call(p.x, p.z)) + paving_offset(p.x, p.z)
		var stall := Node3D.new()
		stall.position = Vector3(p.x, y, p.z)
		stall.rotation.y = PI * 0.5 if i == 4 or i == 5 else (float(i % 4) - 1.5) * 0.12
		g.add_child(stall)
		_add_box(stall, Vector3(2.8, 0.85, 1.4), Vector3(0, 0.425, 0), _mats.carved_wood)
		_add_box(stall, Vector3(2.92, 0.10, 1.47), Vector3(0, 0.85, 0), _mats.dark_eave_wood)
		for stack in range(4):
			var fabric := _mats.stall_awnings[(i + stack + 1) % _mats.stall_awnings.size()]
			var stack_x := float(stack) * 0.61 - 0.9
			_add_box(stall, Vector3(0.43, 0.08, 0.60), Vector3(stack_x, 0.89, 0.25), fabric)
			_add_box(stall, Vector3(0.35, 0.07, 0.44), Vector3(stack_x + 0.02, 0.96, 0.24), _mats.stall_awnings[(i + stack) % _mats.stall_awnings.size()])
		for px in [-1.25, 1.25]:
			for pz in [-0.6, 0.6]:
				_add_box(stall, Vector3(0.1, 2.2, 0.1), Vector3(px, 1.1, pz), _mats.carved_wood)
		var canopy := _mats.stall_awnings[i % _mats.stall_awnings.size()]
		var awning := Node3D.new()
		awning.position = Vector3(0, 2.24, 0.1)
		awning.rotation.x = 0.16
		stall.add_child(awning)
		_add_box(awning, Vector3(3.10, 0.045, 1.95), Vector3.ZERO, canopy)
		for stripe in range(7):
			var across := (float(stripe) - 3.0) * 0.43
			var cloth := _mats.ochre if stripe % 2 == 0 else canopy
			_add_box(awning, Vector3(0.13, 0.012, 1.95), Vector3(across, 0.029, 0), cloth)
			_add_box(awning, Vector3(0.426, 0.19, 0.037), Vector3(across, -0.07, 0.972), canopy)
			_add_box(awning, Vector3(0.035, 0.178, 0.04), Vector3(across, -0.07, 0.993), cloth)
		for hanging in range(3):
			var across := (float(hanging) - 1.0) * 0.77
			var cloth := _mats.stall_awnings[(hanging + i + 1) % _mats.stall_awnings.size()]
			var drop := 0.70 + float(hanging % 2) * 0.19
			_add_box(stall, Vector3(0.52, drop, 0.035), Vector3(across, 1.76 - drop * 0.5, -0.55), cloth)
			_add_box(stall, Vector3(0.48, 0.045, 0.039), Vector3(across, 1.85 - drop, -0.55), _mats.ochre)

func _build_square_street_furniture(root: Node3D, height_fn: Callable) -> void:
	var g := Node3D.new()
	g.name = "SquareStreetFurniture"
	root.add_child(g)

	# Iconic Kathmandu Durbar Square dual-arm silver solar streetlamps (seen across all 4 refs)
	for p in [Vector2(-967, 663), Vector2(-960, 621), Vector2(-918, 616), Vector2(-907, 657), Vector2(-943, 679)]:
		var y: float = float(height_fn.call(p.x, p.y)) + paving_offset(p.x, p.y)
		var lamp := Node3D.new()
		lamp.position = Vector3(p.x, y, p.y)
		g.add_child(lamp)
		_add_cyl(lamp, 0.18, 0.24, 0.35, Vector3(0, 0.175, 0), _mats.stone)
		_add_cyl(lamp, 0.055, 0.09, 5.2, Vector3(0, 2.75, 0), _mats.silver_pole, 8)
		_add_box(lamp, Vector3(0.28, 0.42, 0.22), Vector3(0, 3.6, 0), _mats.silver_pole)
		for side: float in [-1.0, 1.0]:
			var arm := MeshInstance3D.new()
			var bm := BoxMesh.new(); bm.size = Vector3(1.15, 0.06, 0.08); bm.material = _mats.silver_pole
			arm.mesh = bm; arm.position = Vector3(side * 0.55, 4.75, 0); arm.rotation.z = side * 0.26
			lamp.add_child(arm)
			_add_box(lamp, Vector3(0.32, 0.08, 0.18), Vector3(side * 1.08, 4.90, 0), _mats.lamp_glass)
		# Dual angled solar panels atop pole
		var pv := MeshInstance3D.new()
		var pvm := BoxMesh.new(); pvm.size = Vector3(1.1, 0.04, 0.72); pvm.material = _mats.palace_teal
		pv.mesh = pvm; pv.position = Vector3(0, 5.55, 0); pv.rotation.x = 0.38
		lamp.add_child(pv)
		_add_light_pool(lamp, Vector3.ZERO, 4.2)

	# Vendor patio umbrellas beside craft mats (ref_nautalle.jpg bottom-right)
	for ui in range(3):
		var ulist := [Vector2(-924, 686), Vector2(-904, 688), Vector2(-888, 686)]
		var up: Vector2 = ulist[ui]
		var uy: float = float(height_fn.call(up.x, up.y)) + paving_offset(up.x, up.y)
		_add_cyl(g, 0.03, 0.03, 2.3, Vector3(up.x, uy + 1.15, up.y), _mats.silver_pole, 6)
		_add_cyl(g, 0.06, 1.35, 0.38, Vector3(up.x, uy + 2.28, up.y), _mats.silver_pole if ui % 2 == 0 else _mats.stall_awnings[ui % _mats.stall_awnings.size()], 10)

	# Nepali national flags near Maju Dega / Kumari Ghar (ref_basantapur.jpg, ref_kumari.jpg)
	for fp in [Vector2(-954, 636), Vector2(-936, 690)]:
		var fy: float = float(height_fn.call(fp.x, fp.y)) + paving_offset(fp.x, fp.y)
		_add_cyl(g, 0.035, 0.045, 4.2, Vector3(fp.x, fy + 2.1, fp.y), _mats.silver_pole, 6)
		_add_box(g, Vector3(0.03, 0.85, 0.78), Vector3(fp.x, fy + 3.65, fp.y + 0.39), _mats.valance)
		_add_box(g, Vector3(0.035, 0.25, 0.25), Vector3(fp.x, fy + 3.82, fp.y + 0.26), _mats.plaster)
		_add_box(g, Vector3(0.035, 0.25, 0.25), Vector3(fp.x, fy + 3.42, fp.y + 0.28), _mats.plaster)

	var benches := [Vector2(-961, 671), Vector2(-917, 643), Vector2(-926, 674)]
	for i in range(benches.size()):
		var p: Vector2 = benches[i]
		var y: float = float(height_fn.call(p.x, p.y)) + paving_offset(p.x, p.y)
		var bench := Node3D.new()
		bench.position = Vector3(p.x, y, p.y)
		bench.rotation.y = [0.22, -0.18, PI * 0.5][i]
		g.add_child(bench)
		_add_box(bench, Vector3(2.6, 0.14, 0.55), Vector3(0, 0.55, 0), _mats.carved_wood)
		_add_box(bench, Vector3(2.6, 0.10, 0.16), Vector3(0, 0.93, -0.24), _mats.carved_wood)
		for x in [-1.05, 1.05]:
			_add_box(bench, Vector3(0.14, 0.55, 0.45), Vector3(x, 0.28, 0), _mats.dark_eave_wood)

	var tea := Node3D.new()
	tea.position = Vector3(-963, 0, 642)
	tea.rotation.y = 0.32
	g.add_child(tea)
	var tea_y: float = float(height_fn.call(-963, 642)) + paving_offset(-963, 642)
	tea.position.y = tea_y
	_add_box(tea, Vector3(1.9, 0.78, 1.0), Vector3(0, 0.52, 0), _mats.carved_wood)
	_add_box(tea, Vector3(2.0, 0.08, 1.08), Vector3(0, 0.95, 0), _mats.dark_eave_wood)
	_add_cyl(tea, 0.20, 0.24, 0.55, Vector3(-0.35, 1.27, 0), _mats.gold)
	_add_cyl(tea, 0.15, 0.19, 0.40, Vector3(0.32, 1.20, 0), _mats.bronze)

	for p in [Vector2(-959, 669), Vector2(-914, 640), Vector2(-930, 671)]:
		var y: float = float(height_fn.call(p.x, p.y)) + paving_offset(p.x, p.y)
		_add_cyl(g, 0.28, 0.36, 0.55, Vector3(p.x, y + 0.275, p.y), _mats.newar_brick)
		_add_box(g, Vector3(0.72, 0.55, 0.72), Vector3(p.x, y + 0.85, p.y), _mats.grass_ground)

	# Carved stone bollards marking the pedestrian Durbar Square edge
	for bp in [
		Vector2(-978, 636), Vector2(-978, 650), Vector2(-978, 664), Vector2(-978, 678),
		Vector2(-964, 692), Vector2(-948, 692), Vector2(-932, 692),
		Vector2(-892, 622), Vector2(-892, 636), Vector2(-892, 650),
	]:
		var by: float = float(height_fn.call(bp.x, bp.y)) + paving_offset(bp.x, bp.y)
		_add_cyl(g, 0.14, 0.19, 0.72, Vector3(bp.x, by + 0.36, bp.y), _mats.stone, 8)
		_add_cyl(g, 0.04, 0.16, 0.16, Vector3(bp.x, by + 0.80, bp.y), _mats.stone, 8)

	# Warm dusk temple & plaza accent lights (Kasthamandap, Maju Dega, Hanuman Dhoka, Kumari Ghar)
	for lp in [Vector2(-990, 678), Vector2(-958, 656), Vector2(-888, 632), Vector2(-932, 692)]:
		var ly: float = float(height_fn.call(lp.x, lp.y)) + paving_offset(lp.x, lp.y)
		_add_dusk_light(g, Vector3(lp.x, ly + 4.5, lp.y), Color(1.0, 0.72, 0.36), 2.8, 26.0)

func _build_square_ambience_motes(root: Node3D, height_fn: Callable) -> void:
	var cy: float = float(height_fn.call(-936.0, 648.0)) + paving_offset(-936.0, 648.0)
	var motes := CPUParticles3D.new()
	motes.name = "BasantapurSquareMotes"
	motes.position = Vector3(-936.0, cy + 4.5, 648.0)
	motes.amount = 90
	motes.lifetime = 8.0
	motes.preprocess = 4.0
	motes.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	motes.emission_box_extents = Vector3(55.0, 4.0, 55.0)
	motes.direction = Vector3(0.25, 0.35, 0.1)
	motes.spread = 35.0
	motes.gravity = Vector3(0.0, 0.04, 0.0)
	motes.initial_velocity_min = 0.25
	motes.initial_velocity_max = 0.75
	motes.scale_amount_min = 0.08
	motes.scale_amount_max = 0.18
	var qm := QuadMesh.new()
	qm.size = Vector2(0.18, 0.18)
	var qmat := StandardMaterial3D.new()
	qmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qmat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	qmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qmat.albedo_color = Color(1.0, 0.88, 0.65, 0.22)
	qm.material = qmat
	motes.mesh = qm
	root.add_child(motes)

func _build_passages(root: Node3D, faces: PackedVector3Array, height_fn: Callable) -> void:
	var passages: Array = _data.get("passages", [])
	if passages.is_empty():
		return
	var st_wall := SurfaceTool.new()
	var st_roof := SurfaceTool.new()
	var st_trim := SurfaceTool.new()
	st_wall.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_roof.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_trim.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ps in passages:
		var poly: Array = ps.get("poly", [])
		var sides: Array = ps.get("sides", [])
		if poly.size() < 3:
			continue
		var h: float = maxf(6.0, float(ps.get("height", 10.5)))
		var clr: float = float(ps.get("clearance", 2.6))
		var base := _min_height(poly, height_fn) - 0.15
		for side_poly in sides:
			_extrude_ring(st_wall, faces, side_poly, base, base + clr)
		_extrude_ring(st_wall, faces, poly, base + clr, base + h)
		_flat_cap(st_roof, poly, base + h)
		var a: Array = ps.get("a", [])
		var b: Array = ps.get("b", [])
		if a.size() == 2 and b.size() == 2:
			_add_beam(st_trim, Vector3(float(a[0]), base + clr, float(a[1])), Vector3(float(b[0]), base + clr, float(b[1])), 1.85, 0.24)
	_finish_detail(root, st_wall, _mats.newar_brick, "BasantapurPassagesWalls")
	_finish_detail(root, st_roof, _mats.clay_tile, "BasantapurPassagesRoofs")
	_finish_detail(root, st_trim, _mats.carved_wood, "BasantapurPassagesLintels")

func _build_landmark_signs(root: Node3D, height_fn: Callable) -> void:
	var g := Node3D.new()
	g.name = "LandmarkSigns"
	root.add_child(g)
	var signs := [
		[Vector2(-958, 655), "MAJU DEGA"],
		[Vector2(-938, 630), "SHIVA PARVATI"],
		[Vector2(-926, 650), "GADDI BAITHAK"],
		[Vector2(-946, 640), "KAL BHAIRAV"],
	]
	for entry in signs:
		var p: Vector2 = entry[0]
		var y: float = float(height_fn.call(p.x, p.y)) + paving_offset(p.x, p.y)
		var sign := Node3D.new()
		sign.position = Vector3(p.x, y, p.y)
		g.add_child(sign)
		_add_cyl(sign, 0.07, 0.10, 1.25, Vector3(0, 0.625, 0), _mats.carved_wood)
		_add_box(sign, Vector3(2.35, 0.62, 0.10), Vector3(0, 1.50, 0), _mats.dark_eave_wood)
		var label := Label3D.new()
		label.text = entry[1]
		label.font_size = 26
		label.pixel_size = 0.011
		label.modulate = Color(0.96, 0.86, 0.55)
		label.outline_size = 4
		label.outline_modulate = Color(0.05, 0.03, 0.02)
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.position = Vector3(0, 1.50, 0.07)
		sign.add_child(label)

func _build_square_crowd(root: Node3D, height_fn: Callable) -> void:
	var geometry := SurfaceTool.new()
	geometry.begin(Mesh.PRIMITIVE_TRIANGLES)
	var torso := CapsuleMesh.new()
	torso.radius = 0.22; torso.height = 0.82; torso.radial_segments = 8; torso.rings = 4
	geometry.append_from(torso, 0, Transform3D(Basis.IDENTITY, Vector3(0, 1.08, 0)))
	var head := SphereMesh.new()
	head.radius = 0.16; head.height = 0.32; head.radial_segments = 8; head.rings = 4
	geometry.append_from(head, 0, Transform3D(Basis.IDENTITY, Vector3(0, 1.65, 0)))
	var legs := BoxMesh.new()
	legs.size = Vector3(0.30, 0.60, 0.20)
	geometry.append_from(legs, 0, Transform3D(Basis.IDENTITY, Vector3(0, 0.34, 0)))
	geometry.set_material(_mats.crowd_mat)

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = geometry.commit()
	var spots := [
		Vector2(-966, 666), Vector2(-960, 668), Vector2(-955, 671), Vector2(-949, 669),
		Vector2(-943, 671), Vector2(-937, 670), Vector2(-931, 669), Vector2(-925, 668),
		Vector2(-920, 665), Vector2(-917, 660), Vector2(-916, 654), Vector2(-918, 648),
		Vector2(-921, 642), Vector2(-925, 637), Vector2(-930, 634), Vector2(-936, 632),
		Vector2(-942, 633), Vector2(-948, 635), Vector2(-954, 638), Vector2(-959, 642),
		Vector2(-963, 647), Vector2(-966, 653), Vector2(-961, 672), Vector2(-951, 675),
		Vector2(-941, 676), Vector2(-931, 675), Vector2(-921, 674),
	]
	mm.instance_count = spots.size()
	var palette := [Color(0.68, 0.31, 0.24), Color(0.24, 0.39, 0.54), Color(0.78, 0.62, 0.26),
		Color(0.36, 0.45, 0.30), Color(0.55, 0.36, 0.50), Color(0.82, 0.76, 0.64)]
	var rng := RandomNumberGenerator.new()
	rng.seed = 41027
	for i in range(spots.size()):
		var p: Vector2 = spots[i]
		var y: float = float(height_fn.call(p.x, p.y)) + paving_offset(p.x, p.y)
		var s := rng.randf_range(0.92, 1.08)
		var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s))
		mm.set_instance_transform(i, Transform3D(basis, Vector3(p.x, y, p.y)))
		mm.set_instance_color(i, palette[i % palette.size()] * rng.randf_range(0.86, 1.06))
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "SquareCrowd"
	mmi.multimesh = mm
	root.add_child(mmi)

func _build_square_trees(root: Node3D, faces: PackedVector3Array, height_fn: Callable) -> void:
	var trees: Array = _data.get("square_trees", [])
	if trees.is_empty():
		return
	var g := Node3D.new()
	g.name = "SquareMatureTrees"
	root.add_child(g)

	var sphere := SphereMesh.new()
	sphere.radius = 1.0; sphere.height = 2.0; sphere.radial_segments = 10; sphere.rings = 6
	sphere.material = _mats.canopy_leaf

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = sphere
	mm.instance_count = trees.size() * 13

	var idx := 0
	for ti in range(trees.size()):
		var t: Dictionary = trees[ti]
		var x := float(t["x"]); var z := float(t["z"])
		var r := float(t.get("r", 6.2)); var h := float(t.get("h", 10.0))
		var y: float = float(height_fn.call(x, z))
		_add_cyl(g, 0.28, 0.55, h * 0.68, Vector3(x, y + h * 0.34, z), _mats.carved_wood)
		# Simple trunk collision box
		var hw := 0.5
		var c0 := Vector3(x - hw, y, z - hw); var c1 := Vector3(x + hw, y, z + hw)
		faces.push_back(c0); faces.push_back(c0 + Vector3.UP * 3.0); faces.push_back(c1 + Vector3.UP * 3.0)
		faces.push_back(c0); faces.push_back(c1 + Vector3.UP * 3.0); faces.push_back(c1)

		for j in range(13):
			var ang := float(j) * 2.4 + float(ti)
			var spread := 0.0 if j == 0 else r * (0.25 + float(j % 3) * 0.11)
			var drop := 0.0 if j < 5 else (0.7 + float(j % 4) * 0.35)
			var pos := Vector3(x + cos(ang) * spread, y + h - drop, z + sin(ang) * spread)
			var sc := Vector3(r * (0.36 + float(j % 3) * 0.04), r * (0.30 + float(j % 2) * 0.03), r * 0.38)
			mm.set_instance_transform(idx, Transform3D(Basis().scaled(sc), pos))
			mm.set_instance_color(idx, Color.from_hsv(0.27 + float(j % 3) * 0.013, 0.45, 0.26 + float(j % 4) * 0.035))
			idx += 1

	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	g.add_child(mmi)

func _build_pigeons(root: Node3D, height_fn: Callable) -> void:
	var geometry := SurfaceTool.new()
	geometry.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sphere := SphereMesh.new()
	sphere.radius = 0.5
	sphere.height = 1.0
	sphere.radial_segments = 8
	sphere.rings = 4
	geometry.append_from(sphere, 0, Transform3D(Basis.from_scale(Vector3(0.16, 0.14, 0.24)), Vector3(0, 0.10, 0)))
	geometry.append_from(sphere, 0, Transform3D(Basis.from_scale(Vector3(0.09, 0.10, 0.11)), Vector3(0, 0.19, -0.085)))
	geometry.append_from(sphere, 0, Transform3D(Basis.from_scale(Vector3(0.08, 0.042, 0.17)), Vector3(0, 0.086, 0.13)))
	geometry.set_material(_mats.pigeon_mat)
	var flocks := [Vector2(-948, 657), Vector2(-939, 647), Vector2(-940, 635)]
	_pigeons = PigeonFlock.new()
	_pigeons.setup(36, _mats.pigeon_mat, func(px: float, pz: float) -> float: return float(height_fn.call(px, pz)) + paving_offset(px, pz) - 0.16, geometry.commit(), flocks)
	_pigeons.set_tracked(_tracked)
	root.add_child(_pigeons)

func _build_kageshwar(root: Node3D, faces: PackedVector3Array, poly: Array, height_fn: Callable) -> void:
	# Exact Kageshwor form (kageshwar.js): 1 Newari tiled pagoda roof + open brick
	# arcade below, topped by a white terraced parapet & curved 1934 white Shikhara.
	_build_pagoda_monument(root, faces, poly, 1, 3, 0.9, height_fn, "KageshworLower")
	var c := _centroid(poly)
	var base := _min_height(poly, height_fn) - 0.1
	var g := Node3D.new(); g.name = "KageshworShikhara"; root.add_child(g)
	# White terrace parapet
	_add_box(g, Vector3(5.6, 0.78, 5.6), Vector3(c.x, base + 6.1, c.y), _mats.plaster)
	_add_box(g, Vector3(3.6, 2.35, 3.6), Vector3(c.x, base + 7.2, c.y), _mats.plaster)
	# Curved tapered white shikhara tower
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES); st.set_smooth_group(-1)
	var sections := [[8.3, 1.0], [8.7, 0.85], [9.3, 0.72], [10.1, 0.60], [11.0, 0.48], [11.9, 0.40]]
	for i in range(sections.size() - 1):
		var y0: float = base + float(sections[i][0])
		var y1: float = base + float(sections[i + 1][0])
		var hw0: float = 1.8 * float(sections[i][1])
		var hw1: float = 1.8 * float(sections[i + 1][1])
		var r0 := [[c.x - hw0, c.y - hw0], [c.x + hw0, c.y - hw0], [c.x + hw0, c.y + hw0], [c.x - hw0, c.y + hw0]]
		var r1 := [[c.x - hw1, c.y - hw1], [c.x + hw1, c.y - hw1], [c.x + hw1, c.y + hw1], [c.x - hw1, c.y + hw1]]
		for s in range(4):
			var ns := (s + 1) % 4
			_quad(st, Vector3(r0[s][0], y0, r0[s][1]), Vector3(r1[s][0], y1, r1[s][1]),
				Vector3(r1[ns][0], y1, r1[ns][1]), Vector3(r0[ns][0], y0, r0[ns][1]))
	st.set_material(_mats.plaster); st.generate_normals()
	_add_mi(g, st.commit(), "ShikharaTower")
	_add_cyl(g, 0.24, 0.65, 0.72, Vector3(c.x, base + 12.25, c.y), _mats.plaster, 16)
	_add_cyl(g, 0.05, 0.28, 0.95, Vector3(c.x, base + 13.05, c.y), _mats.gold, 12)

func _build_ambience_audio(root: Node3D, height_fn: Callable) -> void:
	const AUDIO_PATH := "res://assets/audio/basantapur-square.mp3"
	if not ResourceLoader.exists(AUDIO_PATH):
		return
	var stream := load(AUDIO_PATH) as AudioStream
	if stream == null:
		return
	var player := AudioStreamPlayer3D.new()
	player.name = "SquareAmbience"
	player.stream = stream
	player.position = Vector3(-900.0, height_fn.call(-900.0, 625.0) + 3.0, 625.0)
	player.unit_size = 24.0
	player.max_distance = 160.0
	player.volume_db = -6.0
	player.autoplay = true
	root.add_child(player)
