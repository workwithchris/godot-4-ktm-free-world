class_name HeritageHubsBuilder
## Builds Boudhanath, Swayambhunath, Pashupatinath, and Patan heritage hubs
## from data/landmarks/hubs.json when their chunks stream in, and excludes
## their OSM footprints from generic building extrusion.

const DATA_PATH := "res://data/landmarks/hubs.json"

var _data: Dictionary = {}
var _exclude_aabbs: Array = []
var _mats: HeritageMaterials
var _built_chunks: Dictionary = {}  # Vector2i -> true

const HUB_CHUNKS := {
	"boudha": Vector2i(4, -2),
	"swayambhu": Vector2i(-3, -1),
	"pashupati": Vector2i(3, -1),
	"patan": Vector2i(0, 4),
}

func _init(mats: HeritageMaterials = null) -> void:
	_mats = mats if mats else HeritageMaterials.new()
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
			minx = minf(minx, float(p[0])); maxx = maxf(maxx, float(p[0]))
			minz = minf(minz, float(p[1])); maxz = maxf(maxz, float(p[1]))
		_exclude_aabbs.append({"pts": poly, "minx": minx, "maxx": maxx, "minz": minz, "maxz": maxz})

func is_excluded(pts: Array) -> bool:
	if _exclude_aabbs.is_empty() or pts.size() < 3:
		return false
	var cx := 0.0; var cz := 0.0
	for p in pts:
		cx += float(p[0]); cz += float(p[1])
	cx /= float(pts.size()); cz /= float(pts.size())
	for b in _exclude_aabbs:
		if cx < b["minx"] or cx > b["maxx"] or cz < b["minz"] or cz > b["maxz"]:
			continue
		if _point_in_poly(cx, cz, b["pts"]):
			return true
	return false

func reset_chunk(coord: Vector2i) -> void:
	_built_chunks.erase(coord)

func build_for_chunk(coord: Vector2i, height_fn: Callable) -> Node3D:
	if _data.is_empty() or _built_chunks.has(coord):
		return null
	var root: Node3D = null
	if coord == HUB_CHUNKS["boudha"] and _data.has("boudha"):
		root = _build_boudha(_data["boudha"], height_fn)
	elif coord == HUB_CHUNKS["swayambhu"] and _data.has("swayambhu"):
		root = _build_swayambhu(_data["swayambhu"], height_fn)
	elif coord == HUB_CHUNKS["pashupati"] and _data.has("pashupati"):
		root = _build_pashupati(_data["pashupati"], height_fn)
	elif coord == HUB_CHUNKS["patan"] and _data.has("patan"):
		root = _build_patan(_data["patan"], height_fn)
	if root != null:
		_built_chunks[coord] = true
	return root

# --- 1. Boudhanath ----------------------------------------------------------

func _build_boudha(info: Dictionary, height_fn: Callable) -> Node3D:
	var root := Node3D.new()
	root.name = "BoudhanathPrecinct"
	var faces := PackedVector3Array()
	var c := Vector2(float(info["center"][0]), float(info["center"][1]))
	var y: float = float(height_fn.call(c.x, c.y))

	# Circular stone kora plaza
	_add_cyl(root, 44.0, 44.0, 0.14, Vector3(c.x, y + 0.07, c.y), _mats.plaza_brick, 32)
	_build_stupa(root, faces, c, y, 24.0, 1.0, true, "BoudhanathStupa")

	# Prayer wheel ring around kora perimeter
	for i in range(36):
		var a := float(i) * TAU / 36.0
		_add_cyl(root, 0.32, 0.32, 1.1, Vector3(c.x + cos(a) * 32.0, y + 0.8, c.y + sin(a) * 32.0), _mats.gold, 8)

	for p in info.get("pagodas", []):
		_build_pagoda(root, faces, p["poly"], int(p.get("tiers", 2)), 1, 0.5, height_fn, "BoudhaShrine")

	_attach_collision(root, faces)
	return root

# --- 2. Swayambhunath -------------------------------------------------------

func _build_swayambhu(info: Dictionary, height_fn: Callable) -> Node3D:
	var root := Node3D.new()
	root.name = "SwayambhunathPrecinct"
	var faces := PackedVector3Array()
	var c := Vector2(float(info["center"][0]), float(info["center"][1]))
	var y: float = float(height_fn.call(c.x, c.y))

	_add_cyl(root, 28.0, 30.0, 0.4, Vector3(c.x, y + 0.1, c.y), _mats.plaza_brick, 24)
	_build_stupa(root, faces, c, y + 0.2, 14.0, 0.85, true, "SwayambhunathStupa")

	# Eastern pilgrim stairs descending the hill
	for s in range(28):
		var sy := y - float(s) * 0.45
		_add_box(root, Vector3(5.0, 0.35, 1.4), Vector3(c.x + 26.0 + float(s) * 1.1, sy, c.y), _mats.stone)

	for p in info.get("pagodas", []):
		_build_pagoda(root, faces, p["poly"], int(p.get("tiers", 2)), 2, 0.8, height_fn, "SwayambhuShrine")

	# Buddha Park giant seated golden Buddha statue
	if info.get("buddha_park") != null:
		var bp: Array = info["buddha_park"]
		var bx := float(bp[0]); var bz := float(bp[1])
		var by: float = float(height_fn.call(bx, bz))
		var bg := Node3D.new(); bg.name = "BuddhaPark"
		bg.position = Vector3(bx, by, bz)
		root.add_child(bg)
		_add_box(bg, Vector3(18.0, 2.4, 14.0), Vector3(0, 1.2, 0), _mats.stone)
		_add_cyl(bg, 4.8, 5.4, 1.8, Vector3(0, 3.3, 0), _mats.gold, 20)
		_add_cyl(bg, 2.2, 3.8, 8.5, Vector3(0, 8.4, 0), _mats.gold, 16)
		var head := MeshInstance3D.new()
		var sm := SphereMesh.new(); sm.radius = 2.0; sm.height = 4.2; sm.material = _mats.gold
		head.mesh = sm; head.position = Vector3(0, 14.2, 0)
		bg.add_child(head)

	_attach_collision(root, faces)
	return root

# --- 3. Pashupatinath -------------------------------------------------------

func _build_pashupati(info: Dictionary, height_fn: Callable) -> Node3D:
	var root := Node3D.new()
	root.name = "PashupatinathPrecinct"
	var faces := PackedVector3Array()

	# Courtyard compounds
	_build_compounds(root, faces, info.get("compounds", []), height_fn)

	# Main 2-tiered golden-roofed Pashupatinath temple
	if info.get("main_temple") != null:
		var mp: Array = info["main_temple"]
		_build_pagoda(root, faces, mp, 2, 2, 1.2, height_fn, "PashupatinathMain", true)

	for p in info.get("pagodas", []):
		_build_pagoda(root, faces, p["poly"], int(p.get("tiers", 2)), 2, 0.9, height_fn, "PashupatiShrine")

	# Bagmati River flowing water + stone Arya Ghat platforms
	for seg in info.get("bagmati", []):
		if seg.size() < 2:
			continue
		var st_r := SurfaceTool.new(); st_r.begin(Mesh.PRIMITIVE_TRIANGLES)
		var st_g := SurfaceTool.new(); st_g.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in range(seg.size() - 1):
			var a := Vector2(float(seg[i][0]), float(seg[i][1]))
			var b := Vector2(float(seg[i + 1][0]), float(seg[i + 1][1]))
			var dir := b - a
			if dir.length_squared() < 0.1:
				continue
			var side := Vector2(-dir.y, dir.x).normalized()
			var ya: float = float(height_fn.call(a.x, a.y)) - 0.15
			var yb: float = float(height_fn.call(b.x, b.y)) - 0.15
			var w := 11.0
			_quad(st_r, Vector3(a.x + side.x * w, ya, a.y + side.y * w), Vector3(a.x - side.x * w, ya, a.y - side.y * w),
				Vector3(b.x - side.x * w, yb, b.y - side.y * w), Vector3(b.x + side.x * w, yb, b.y + side.y * w))
			# Stone ghat embankment shelves along both riverbanks
			for sgn in [-1.0, 1.0]:
				var gw := w + 3.5
				var iw := w
				_quad(st_g, Vector3(a.x + side.x * iw * sgn, ya + 0.45, a.y + side.y * iw * sgn),
					Vector3(a.x + side.x * gw * sgn, ya + 0.9, a.y + side.y * gw * sgn),
					Vector3(b.x + side.x * gw * sgn, yb + 0.9, b.y + side.y * gw * sgn),
					Vector3(b.x + side.x * iw * sgn, yb + 0.45, b.y + side.y * iw * sgn))
		st_r.set_material(_mats.water_pond); st_r.generate_normals()
		_add_mi(root, st_r.commit(), "BagmatiRiver")
		st_g.set_material(_mats.stone); st_g.generate_normals()
		_add_mi(root, st_g.commit(), "AryaGhat")

	_attach_collision(root, faces)
	return root

# --- 4. Patan Durbar Square -------------------------------------------------

func _build_patan(info: Dictionary, height_fn: Callable) -> Node3D:
	var root := Node3D.new()
	root.name = "PatanPrecinct"
	var faces := PackedVector3Array()
	var c := Vector2(float(info["center"][0]), float(info["center"][1]))

	# Stone-paved Patan Durbar Square
	var st_p := SurfaceTool.new(); st_p.begin(Mesh.PRIMITIVE_TRIANGLES)
	var x0 := c.x - 55.0; var x1 := c.x + 55.0
	var z0 := c.y - 75.0; var z1 := c.y + 75.0
	for iz in range(12):
		var za := lerpf(z0, z1, float(iz) / 12.0)
		var zb := lerpf(z0, z1, float(iz + 1) / 12.0)
		for ix in range(10):
			var xa := lerpf(x0, x1, float(ix) / 10.0)
			var xb := lerpf(x0, x1, float(ix + 1) / 10.0)
			_quad(st_p,
				Vector3(xa, float(height_fn.call(xa, za)) + 0.05, za),
				Vector3(xb, float(height_fn.call(xb, za)) + 0.05, za),
				Vector3(xb, float(height_fn.call(xb, zb)) + 0.05, zb),
				Vector3(xa, float(height_fn.call(xa, zb)) + 0.05, zb))
	st_p.set_material(_mats.plaza_brick); st_p.generate_normals()
	_add_mi(root, st_p.commit(), "PatanSquarePlaza")

	_build_compounds(root, faces, info.get("compounds", []), height_fn)

	# Krishna Mandir (carved stone shikhara temple)
	if info.get("krishna_mandir") != null:
		_build_krishna_mandir(root, faces, info["krishna_mandir"], height_fn)

	# Pimbahal Pokhari (pond + white stupa)
	if info.get("pimbahal") != null:
		var pp: Array = info["pimbahal"]
		var pc := _centroid(pp)
		var py := _min_height(pp, height_fn) + 0.15
		var st_w := SurfaceTool.new(); st_w.begin(Mesh.PRIMITIVE_TRIANGLES)
		var pv := _to_vec2_array(pp)
		var idx := Geometry2D.triangulate_polygon(pv)
		for k in range(0, idx.size(), 3):
			for m in [k, k + 1, k + 2]:
				st_w.add_vertex(Vector3(pv[idx[m]].x, py, pv[idx[m]].y))
		st_w.set_material(_mats.water_pond); st_w.generate_normals()
		_add_mi(root, st_w.commit(), "PimbahalPokhari")
		_build_stupa(root, faces, pc, py + 0.2, 4.5, 0.8, false, "PimbahalStupa")

	for sp in info.get("ashok_stupas", []):
		_build_stupa(root, faces, _centroid(sp), _min_height(sp, height_fn), 7.5, 0.9, false, "AshokStupa")

	if info.get("golden_buddha") != null:
		_build_pagoda(root, faces, info["golden_buddha"], 2, 2, 0.8, height_fn, "GoldenBuddha", true)

	for p in info.get("pagodas", []):
		_build_pagoda(root, faces, p["poly"], int(p.get("tiers", 2)), 2, 1.0, height_fn, "PatanTemple")

	_place_patan_lions(root, faces, c, height_fn)

	_attach_collision(root, faces)
	return root

func _place_patan_lions(root: Node3D, faces: PackedVector3Array, center: Vector2, height_fn: Callable) -> void:
	if not ResourceLoader.exists("res://assets/models/patan_lion.glb"):
		return
	var packed: PackedScene = load("res://assets/models/patan_lion.glb") as PackedScene
	if packed == null:
		return
	var plinth_st := SurfaceTool.new(); plinth_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var offsets := [Vector2(-42.0, -10.5), Vector2(-42.0, -1.5)]
	for i in range(offsets.size()):
		var p: Vector2 = center + offsets[i]
		var ly: float = float(height_fn.call(p.x, p.y)) + 0.05
		var plinth_poly := [
			[p.x - 1.1, p.y - 0.85], [p.x + 1.1, p.y - 0.85],
			[p.x + 1.1, p.y + 0.85], [p.x - 1.1, p.y + 0.85],
		]
		_extrude_ring(plinth_st, faces, plinth_poly, ly, ly + 0.9)
		_flat_cap(plinth_st, plinth_poly, ly + 0.9)

		var inst := packed.instantiate()
		if inst is Node3D:
			var n3d: Node3D = inst as Node3D
			n3d.name = "PatanGuardianLion_%d" % i
			var bounds := _collect_aabb(n3d, Transform3D.IDENTITY)
			var h := maxf(bounds.size.y, 0.01)
			var sc := 1.75 / h
			n3d.scale = Vector3.ONE * sc
			n3d.rotation.y = PI * 0.5
			var min_y := bounds.position.y * sc
			n3d.position = Vector3(p.x, ly + 0.9 - min_y, p.y)
			root.add_child(n3d)
	plinth_st.set_material(_mats.stone); plinth_st.generate_normals()
	_add_mi(root, plinth_st.commit(), "PatanLionPlinths")

func _collect_aabb(node: Node, xf: Transform3D) -> AABB:
	var n_xf: Transform3D = (node as Node3D).transform if node is Node3D else Transform3D.IDENTITY
	var local_xf: Transform3D = xf * n_xf
	var out := AABB()
	var has := false
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		out = local_xf * (node as MeshInstance3D).mesh.get_aabb()
		has = true
	for ch in node.get_children():
		var cb: AABB = _collect_aabb(ch, local_xf)
		if cb.size != Vector3.ZERO:
			out = out.merge(cb) if has else cb
			has = true
	return out if has else AABB(Vector3.ZERO, Vector3(1.0, 1.0, 1.0))

func _build_krishna_mandir(root: Node3D, faces: PackedVector3Array, poly: Array, height_fn: Callable) -> void:
	var c := _centroid(poly)
	var base := _min_height(poly, height_fn)
	var g := Node3D.new(); g.name = "KrishnaMandir"
	root.add_child(g)
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for s in range(3):
		var sp := _scale_poly(poly, c, 1.0 - float(s) * 0.08)
		var y0 := base + float(s) * 0.45
		_extrude_ring(st, faces, sp, y0, y0 + 0.45)
		_flat_cap(st, sp, y0 + 0.45)
	var y := base + 1.35
	for level in range(3):
		var sc := 0.72 - float(level) * 0.14
		var lp := _scale_poly(poly, c, sc)
		var lh := 3.2 - float(level) * 0.45
		_extrude_ring(st, faces, lp, y, y + lh)
		_flat_cap(st, lp, y + lh)
		y += lh
	st.set_material(_mats.stone); st.generate_normals()
	_add_mi(g, st.commit(), "StoneShikhara")
	_add_cyl(g, 0.4, 2.2, 5.5, Vector3(c.x, y + 2.75, c.y), _mats.stone, 8, PI / 4.0)
	_add_cyl(g, 0.08, 0.45, 1.2, Vector3(c.x, y + 6.1, c.y), _mats.gold, 12)

# --- Shared Stupa / Compound / Pagoda Builders ------------------------------

func _build_stupa(root: Node3D, faces: PackedVector3Array, c: Vector2, base_y: float, radius: float, scale_h: float, with_flags: bool, label: String) -> void:
	var g := Node3D.new(); g.name = label
	g.position = Vector3(c.x, base_y, c.y)
	root.add_child(g)

	# 3 stepped white mandala terraces
	for t in range(3):
		var w := radius * 2.0 * (1.0 - float(t) * 0.14)
		var ty := float(t) * 1.15 * scale_h
		_add_box(g, Vector3(w, 1.15 * scale_h, w), Vector3(0, ty + 0.575 * scale_h, 0), _mats.plaster)
		var hw := w * 0.5
		_add_collision_box(faces, c.x, base_y + ty, c.y, hw, 1.15 * scale_h)

	var dome_y := 3.45 * scale_h
	var dr := radius * 0.68
	var dome := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = dr; sm.height = dr * 1.4; sm.radial_segments = 28; sm.rings = 14
	sm.material = _mats.plaster
	dome.mesh = sm; dome.position = Vector3(0, dome_y, 0)
	g.add_child(dome)

	# Golden harmika with Buddha Eyes on all 4 faces
	var hy := dome_y + dr * 0.72
	var hw := dr * 0.34
	_add_box(g, Vector3(hw, hw * 0.75, hw), Vector3(0, hy + hw * 0.375, 0), _mats.buddha_eyes)

	# 13-step golden spire + parasol
	var sy := hy + hw * 0.75
	for ring in range(13):
		var frac := float(ring) / 13.0
		var r := lerpf(hw * 0.52, hw * 0.12, frac)
		_add_cyl(g, r * 0.92, r, 0.38 * scale_h, Vector3(0, sy + float(ring) * 0.38 * scale_h, 0), _mats.gold, 12)
	var top_y := sy + 13.0 * 0.38 * scale_h
	_add_cyl(g, hw * 0.28, hw * 0.28, 0.2 * scale_h, Vector3(0, top_y + 0.3 * scale_h, 0), _mats.gold, 12)

	if with_flags and not _mats.flag_mats.is_empty():
		for i in range(8):
			var a := float(i) * TAU / 8.0
			var end_r := radius * 1.15
			var mid := Vector3(cos(a) * end_r * 0.5, (top_y + dome_y) * 0.52, sin(a) * end_r * 0.5)
			var line := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(end_r, 0.25, 0.08)
			bm.material = _mats.flag_mats[i % _mats.flag_mats.size()]
			line.mesh = bm; line.position = mid
			line.rotation.y = -a
			line.rotation.z = -0.32
			g.add_child(line)

func _build_compounds(root: Node3D, faces: PackedVector3Array, compounds: Array, height_fn: Callable) -> void:
	var brick_w := SurfaceTool.new(); brick_w.begin(Mesh.PRIMITIVE_TRIANGLES)
	var plaster_w := SurfaceTool.new(); plaster_w.begin(Mesh.PRIMITIVE_TRIANGLES)
	var roofs := SurfaceTool.new(); roofs.begin(Mesh.PRIMITIVE_TRIANGLES)
	var any_b := false; var any_p := false; var any_r := false
	for comp in compounds:
		var h := float(comp.get("h", 8.5))
		var pl := bool(comp.get("plastered", false))
		var st := plaster_w if pl else brick_w
		var inners: Array = comp.get("inners", [])
		for outer in comp.get("outers", []):
			var base := _min_height(outer, height_fn) - 0.3
			var top := base + h
			_extrude_ring(st, faces, outer, base, top)
			if pl:
				any_p = true
			else:
				any_b = true
			var holes: Array = []
			for inner in inners:
				if inner.size() >= 3 and _point_in_poly(float(inner[0][0]), float(inner[0][1]), outer):
					_extrude_ring(st, faces, inner, base, top)
					holes.append(inner)
			var cur: Array[PackedVector2Array] = [_to_vec2_array(outer)]
			for hl in holes:
				var hpv := _to_vec2_array(hl)
				var nxt: Array[PackedVector2Array] = []
				for poly in cur:
					for cp in Geometry2D.clip_polygons(poly, hpv):
						if cp.size() >= 3:
							nxt.append(cp)
				cur = nxt
			for rp in cur:
				var idx := Geometry2D.triangulate_polygon(rp)
				for k in range(0, idx.size(), 3):
					for m in [k, k + 1, k + 2]:
						roofs.add_vertex(Vector3(rp[idx[m]].x, top, rp[idx[m]].y))
					any_r = true
	if any_b:
		brick_w.set_material(_mats.newar_brick); brick_w.generate_normals(); _add_mi(root, brick_w.commit(), "CompWalls")
	if any_p:
		plaster_w.set_material(_mats.plaster); plaster_w.generate_normals(); _add_mi(root, plaster_w.commit(), "CompPlaster")
	if any_r:
		roofs.set_material(_mats.clay_tile); roofs.generate_normals(); _add_mi(root, roofs.commit(), "CompRoofs")

func _build_pagoda(root: Node3D, faces: PackedVector3Array, poly: Array, tiers: int, plinth_steps: int, plinth_h: float, height_fn: Callable, label: String, gold_roof := false) -> void:
	if poly.size() < 3:
		return
	var g := Node3D.new(); g.name = label
	root.add_child(g)
	var c := _centroid(poly)
	var y := _min_height(poly, height_fn) - 0.2
	var st_b := SurfaceTool.new(); st_b.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_r := SurfaceTool.new(); st_r.begin(Mesh.PRIMITIVE_TRIANGLES)
	if plinth_steps > 0 and plinth_h > 0.0:
		var sh := plinth_h / float(plinth_steps)
		for s in range(plinth_steps):
			var sp := _scale_poly(poly, c, 1.0 - float(s) * 0.06)
			_extrude_ring(st_b, faces, sp, y, y + sh)
			_flat_cap(st_b, sp, y + sh)
			y += sh
	var sc := 0.84
	for t in range(tiers):
		var th := 3.0 if t == 0 else 2.2
		var wp := _scale_poly(poly, c, sc)
		_extrude_ring(st_b, faces, wp, y, y + th)
		var ep := _scale_poly(poly, c, sc * 1.3)
		var rp := _scale_poly(poly, c, sc * (0.12 if t == tiers - 1 else 0.54))
		var ey := y + th - 0.4; var ry := y + th + 1.35
		for i in range(ep.size()):
			var j := (i + 1) % ep.size()
			_quad(st_r, Vector3(ep[i][0], ey, ep[i][1]), Vector3(ep[j][0], ey, ep[j][1]),
				Vector3(rp[j][0], ry, rp[j][1]), Vector3(rp[i][0], ry, rp[i][1]))
		if t == tiers - 1:
			_flat_cap(st_r, rp, ry)
		y = ry - 0.15
		sc *= 0.68
	st_b.set_material(_mats.newar_brick); st_b.generate_normals(); _add_mi(g, st_b.commit(), "Walls")
	st_r.set_material(_mats.gold if gold_roof else _mats.clay_tile); st_r.generate_normals(); _add_mi(g, st_r.commit(), "Roofs")
	_add_cyl(g, 0.05, 0.25, 1.1, Vector3(c.x, y + 0.5, c.y), _mats.gold, 12)

func _attach_collision(root: Node3D, faces: PackedVector3Array) -> void:
	if faces.is_empty():
		return
	var body := StaticBody3D.new()
	root.add_child(body)
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	var cs := CollisionShape3D.new(); cs.shape = shape
	body.add_child(cs)

func _add_collision_box(faces: PackedVector3Array, cx: float, y: float, cz: float, hw: float, h: float) -> void:
	var c := [Vector3(cx - hw, y, cz - hw), Vector3(cx + hw, y, cz - hw), Vector3(cx + hw, y, cz + hw), Vector3(cx - hw, y, cz + hw)]
	for i in range(4):
		var a: Vector3 = c[i]; var b: Vector3 = c[(i + 1) % 4]
		faces.push_back(a); faces.push_back(a + Vector3.UP * h); faces.push_back(b + Vector3.UP * h)
		faces.push_back(a); faces.push_back(b + Vector3.UP * h); faces.push_back(b)

func _point_in_poly(x: float, z: float, pts: Array) -> bool:
	var n := pts.size(); var inside := false; var j := n - 1
	for i in range(n):
		var xi := float(pts[i][0]); var zi := float(pts[i][1])
		var xj := float(pts[j][0]); var zj := float(pts[j][1])
		if ((zi > z) != (zj > z)) and (x < (xj - xi) * (z - zi) / (zj - zi + 0.0000001) + xi):
			inside = not inside
		j = i
	return inside

func _extrude_ring(st: SurfaceTool, faces: PackedVector3Array, pts: Array, base: float, top: float) -> void:
	for i in range(pts.size()):
		var a: Array = pts[i]; var b: Array = pts[(i + 1) % pts.size()]
		var a0 := Vector3(a[0], base, a[1]); var b0 := Vector3(b[0], base, b[1])
		var at := Vector3(a[0], top, a[1]); var bt := Vector3(b[0], top, b[1])
		_quad(st, a0, at, bt, b0)
		faces.push_back(a0); faces.push_back(at); faces.push_back(bt)
		faces.push_back(a0); faces.push_back(bt); faces.push_back(b0)

func _flat_cap(st: SurfaceTool, pts: Array, y: float) -> void:
	var pv := _to_vec2_array(pts)
	var idx := Geometry2D.triangulate_polygon(pv)
	for k in range(0, idx.size(), 3):
		for m in [k, k + 1, k + 2]:
			st.add_vertex(Vector3(pv[idx[m]].x, y, pv[idx[m]].y))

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
		m = minf(m, float(height_fn.call(float(p[0]), float(p[1]))))
	return m

func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	st.add_vertex(a); st.add_vertex(b); st.add_vertex(c)
	st.add_vertex(a); st.add_vertex(c); st.add_vertex(d)

func _add_mi(parent: Node3D, mesh: Mesh, label: String) -> void:
	var mi := MeshInstance3D.new(); mi.name = label; mi.mesh = mesh; parent.add_child(mi)

func _add_box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new(); var bm := BoxMesh.new()
	bm.size = size; bm.material = mat; mi.mesh = bm; mi.position = pos; parent.add_child(mi)

func _add_cyl(parent: Node3D, top_r: float, bot_r: float, h: float, pos: Vector3, mat: Material, segs := 16, rot_y := 0.0) -> void:
	var mi := MeshInstance3D.new(); var cm := CylinderMesh.new()
	cm.top_radius = top_r; cm.bottom_radius = bot_r; cm.height = h; cm.radial_segments = segs; cm.material = mat
	mi.mesh = cm; mi.position = pos; mi.rotation.y = rot_y; parent.add_child(mi)
