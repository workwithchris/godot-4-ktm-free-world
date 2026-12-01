class_name DurbarMonumentsBuilder
## Builds the missing/specialized Basantapur & Central core landmarks from
## synced OSM footprints & nexperience specifications:
##   - Nau Talle (Basantapur Tower, 30 m 4-tier palace tower)
##   - Indrapur Temple (2-roof + open upper gallery)
##   - Hanuman Dhoka Golden Gate, Guardians, Hanuman Statue, Swet Bhairav
##   - Taleju Bell, Kneeling Garuda, Maru Ganesh / Ashok Binayak, Saraswati, Krishna
##   - Laxmi Narayan Sattal, Simha Sattal, Narayan Mandir, Green-Roofed NW Palace Wings
##   - Yetkha Bahal + Stupa, Banjahity Stone Water Spout, Ason Annapurna Temple

static func build_all(root: Node3D, faces: PackedVector3Array, data: Dictionary, mats: HeritageMaterials, height_fn: Callable) -> void:
	var g := Node3D.new()
	g.name = "DurbarCoreMonuments"
	root.add_child(g)

	if data.get("nau_talle") != null:
		_build_nau_talle(g, faces, data["nau_talle"], mats, height_fn)
	if data.get("indrapur") != null:
		_build_indrapur(g, faces, data["indrapur"], mats, height_fn)
	if data.get("narayan_mandir") != null:
		_build_simple_pagoda(g, faces, data["narayan_mandir"], 2, 1.4, 13.5, mats, height_fn, "NarayanMandir", false)
	if data.get("hanuman_dhoka_gate") != null:
		_build_hanuman_gate(g, data["hanuman_dhoka_gate"], data.get("hanuman_statue"), mats, height_fn)
	if data.get("swet_bhairav") != null:
		_build_swet_bhairav(g, data["swet_bhairav"], mats, height_fn)
	if data.get("taleju_bell") != null:
		_build_taleju_bell(g, faces, data["taleju_bell"], mats, height_fn)
	if data.get("garuda") != null:
		_build_garuda(g, data["garuda"], mats, height_fn)
	if data.get("maru_ganesh_bld") != null:
		_build_gilt_shrine(g, faces, data["maru_ganesh_bld"], mats, height_fn, "MaruGanesh")
	elif data.get("maru_ganesh_pt") != null:
		_build_point_shrine(g, data["maru_ganesh_pt"], mats, height_fn, "MaruGanesh", true)
	if data.get("ashoka_ganesh") != null:
		_build_gilt_shrine(g, faces, data["ashoka_ganesh"], mats, height_fn, "AshokaGanesh")
	if data.get("saraswati_bld") != null:
		_build_gilt_shrine(g, faces, data["saraswati_bld"], mats, height_fn, "SaraswatiShrine")
	if data.get("krishna_pt") != null:
		_build_point_shrine(g, data["krishna_pt"], mats, height_fn, "KrishnaShrine", false)
	if data.get("laxmi_narayan_sattal") != null:
		_build_sattal(g, faces, data["laxmi_narayan_sattal"], 8.5, mats, height_fn, "LaxmiNarayanSattal")
	if data.get("simha_sattal") != null:
		_build_sattal(g, faces, data["simha_sattal"], 7.5, mats, height_fn, "SimhaSattal")
	for pw in data.get("police_wings", []):
		_build_green_wing(g, faces, pw["poly"], mats, height_fn)
	if data.get("yetkha_bahal") != null:
		_build_yetkha_bahal(g, faces, data["yetkha_bahal"], mats, height_fn)
	if data.get("banjahity") != null:
		_build_banjahity(g, data["banjahity"], mats, height_fn)
	if data.get("annapurna_bld") != null:
		_build_simple_pagoda(g, faces, data["annapurna_bld"], 3, 1.2, 14.5, mats, height_fn, "AnnapurnaTemple", true)

# --- Nau Talle / Basantapur Tower (30 m, 4 roofs, 11 m 3-storey brick base) --

static func _build_nau_talle(root: Node3D, faces: PackedVector3Array, poly: Array, mats: HeritageMaterials, height_fn: Callable) -> void:
	if poly.size() < 3:
		return
	var g := Node3D.new(); g.name = "NauTalleTower"; root.add_child(g)
	var c := _centroid(poly)
	var base := _min_height(poly, height_fn) - 0.25
	var st_brick := SurfaceTool.new(); st_brick.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_wood := SurfaceTool.new(); st_wood.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_roof := SurfaceTool.new(); st_roof.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_stone := SurfaceTool.new(); st_stone.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Low stone plinth
	_extrude(st_stone, faces, poly, base, base + 0.6)
	_cap(st_stone, poly, base + 0.6)

	# 11 m palace-wing base with 3 timber window cornice bands
	var y := base + 0.6
	var base_h := 11.0
	var b_poly := _scale_poly(poly, c, 0.88)
	_extrude(st_brick, faces, b_poly, y, y + base_h)
	_cap(st_brick, b_poly, y + base_h)
	for fl in range(3):
		var wy := y + 2.0 + float(fl) * 3.1
		var trim_p := _scale_poly(poly, c, 0.91)
		_extrude(st_wood, faces, trim_p, wy - 0.12, wy + 0.14)
		for edge_i in range(b_poly.size()):
			var a := Vector2(b_poly[edge_i][0], b_poly[edge_i][1])
			var b := Vector2(b_poly[(edge_i + 1) % b_poly.size()][0], b_poly[(edge_i + 1) % b_poly.size()][1])
			var span := a.distance_to(b)
			if span < 3.0:
				continue
			var dir := (b - a) / span
			var nrm := Vector2(-dir.y, dir.x)
			var mid := a.lerp(b, 0.5)
			if nrm.dot(mid - c) < 0.0:
				nrm = -nrm
			var wyaw := atan2(nrm.x, nrm.y)
			for bay in [-1, 0, 1]:
				var bp := mid + dir * (float(bay) * span * 0.27) + nrm * 0.08
				_add_box(g, Vector3(1.15, 1.45, 0.18), Vector3(bp.x, wy + 0.9, bp.y), mats.dark_eave_wood, wyaw)
				_add_box(g, Vector3(1.40, 0.16, 0.24), Vector3(bp.x, wy + 1.65, bp.y), mats.carved_wood, wyaw)
	y += base_h

	# 4 diminishing curved pagoda tiers climbing up to ~30 m
	var cur_sc := 0.86
	for t in range(4):
		var tier_h := 3.2 - float(t) * 0.35
		var rise := 1.8 - float(t) * 0.18
		var w_poly := _scale_poly(poly, c, cur_sc)
		_extrude(st_brick, faces, w_poly, y, y + tier_h)
		var trim_p := _scale_poly(poly, c, cur_sc * 1.03)
		_extrude(st_wood, faces, trim_p, y + tier_h * 0.35, y + tier_h * 0.65)
		_add_curved_roof(st_roof, st_wood, poly, c, cur_sc * 1.38, cur_sc * (0.14 if t == 3 else 0.56), y + tier_h - 0.25, y + tier_h + rise)
		y += tier_h + rise - 0.22
		cur_sc *= 0.72

	_finish(g, st_stone, mats.stone, "Plinth")
	_finish(g, st_brick, mats.newar_brick, "Walls")
	_finish(g, st_wood, mats.carved_wood, "CarvedTimber")
	_finish(g, st_roof, mats.clay_tile, "Roofs")
	_add_cyl(g, 0.08, 0.42, 2.2, Vector3(c.x, y + 1.1, c.y), mats.gold, 14)

# --- Indrapur Temple (11.4 m, 2 plain roofs + open upper gallery) -----------

static func _build_indrapur(root: Node3D, faces: PackedVector3Array, poly: Array, mats: HeritageMaterials, height_fn: Callable) -> void:
	if poly.size() < 3:
		return
	var g := Node3D.new(); g.name = "IndrapurTemple"; root.add_child(g)
	var c := _centroid(poly)
	var base := _min_height(poly, height_fn) - 0.2
	var st_stone := SurfaceTool.new(); st_stone.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_brick := SurfaceTool.new(); st_brick.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_wood := SurfaceTool.new(); st_wood.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_roof := SurfaceTool.new(); st_roof.begin(Mesh.PRIMITIVE_TRIANGLES)

	_extrude(st_stone, faces, poly, base, base + 0.6)
	_cap(st_stone, poly, base + 0.6)
	var y := base + 0.6

	# Ground floor arcade + inner sanctuary
	var sanct_p := _scale_poly(poly, c, 0.48)
	_extrude(st_brick, faces, sanct_p, y, y + 3.4)
	var col_p := _scale_poly(poly, c, 0.78)
	for pt in col_p:
		_add_box(g, Vector3(0.24, 3.2, 0.24), Vector3(pt[0], y + 1.6, pt[1]), mats.carved_wood)
	_add_curved_roof(st_roof, st_wood, poly, c, 1.05, 0.56, y + 3.15, y + 4.75)

	# Open colonnaded upper gallery
	var y2 := y + 4.55
	var gal_p := _scale_poly(poly, c, 0.54)
	_extrude(st_wood, faces, gal_p, y2, y2 + 0.52) # Gallery balustrade
	for pt in gal_p:
		_add_box(g, Vector3(0.20, 2.5, 0.20), Vector3(pt[0], y2 + 1.25, pt[1]), mats.carved_wood)
	_add_curved_roof(st_roof, st_wood, poly, c, 0.74, 0.12, y2 + 2.35, y2 + 3.95)

	_finish(g, st_stone, mats.stone, "Plinth")
	_finish(g, st_brick, mats.newar_brick, "Sanctuary")
	_finish(g, st_wood, mats.carved_wood, "Timber")
	_finish(g, st_roof, mats.clay_tile, "Roofs")
	_add_cyl(g, 0.05, 0.22, 1.0, Vector3(c.x, y2 + 4.45, c.y), mats.gold, 12)

# --- Hanuman Dhoka Main Gate, Guardian Lions, Hanuman Statue & Swet Bhairav -

static func _build_hanuman_gate(root: Node3D, pos: Array, hanuman_pos: Variant, mats: HeritageMaterials, height_fn: Callable) -> void:
	var x := float(pos[0]); var z := float(pos[1])
	var y: float = float(height_fn.call(x, z))
	var g := Node3D.new(); g.name = "HanumanDhokaGate"; g.position = Vector3(x, y, z)
	g.rotation.y = -PI * 0.52
	root.add_child(g)

	for side: float in [-1.0, 1.0]:
		_add_box(g, Vector3(2.3, 7.2, 0.28), Vector3(side * 3.65, 3.6, 0.08), mats.plaster)
		_add_box(g, Vector3(0.95, 5.9, 0.7), Vector3(side * 2.1, 2.95, 0.32), mats.palace_teal)
		_add_box(g, Vector3(1.18, 0.36, 0.86), Vector3(side * 2.1, 0.25, 0.38), mats.carved_wood)
		_add_box(g, Vector3(1.16, 0.22, 0.84), Vector3(side * 2.1, 5.98, 0.38), mats.gilded_copper)
		# Stone lions flanking entrance
		var lx: float = side * 4.45
		_add_box(g, Vector3(2.4, 0.62, 1.9), Vector3(lx, 0.31, 1.0), mats.stone)
		_add_box(g, Vector3(1.1, 0.95, 1.35), Vector3(lx, 1.15, 1.0), mats.plaster)
		_add_box(g, Vector3(0.85, 0.85, 0.72), Vector3(lx, 1.85, 1.55), mats.gilded_copper)
		_add_box(g, Vector3(0.55, 0.35, 0.45), Vector3(lx, 1.55, 1.92), mats.vermilion)

	# Golden door lintel & upper halo panel
	_add_box(g, Vector3(5.35, 1.12, 0.62), Vector3(0, 6.0, 0.36), mats.palace_teal)
	_add_box(g, Vector3(5.8, 0.22, 0.78), Vector3(0, 6.62, 0.36), mats.carved_wood)
	_add_box(g, Vector3(2.9, 4.8, 0.16), Vector3(0, 2.4, 0.62), mats.gilded_copper)
	_add_box(g, Vector3(2.2, 4.3, 0.18), Vector3(0, 2.15, 0.68), mats.dark_eave_wood)
	_add_box(g, Vector3(3.35, 2.1, 0.24), Vector3(0, 8.0, 0.25), mats.dark_shrine)
	_add_cyl(g, 0.65, 0.65, 0.14, Vector3(0, 8.15, 0.45), mats.vermilion, 16, PI * 0.5)

	if hanuman_pos is Array and (hanuman_pos as Array).size() >= 2:
		var hx := float(hanuman_pos[0]) - 3.6
		var hz := float(hanuman_pos[1])
		var hy: float = float(height_fn.call(hx, hz))
		var h := Node3D.new(); h.name = "HanumanStatue"; h.position = Vector3(hx, hy, hz)
		h.rotation.y = g.rotation.y
		root.add_child(h)
		_add_box(h, Vector3(1.7, 0.42, 1.5), Vector3(0, 0.21, 0), mats.stone)
		_add_box(h, Vector3(1.52, 0.14, 1.32), Vector3(0, 0.49, 0), mats.gilded_copper)
		_add_box(h, Vector3(1.25, 1.5, 0.95), Vector3(0, 1.35, 0), mats.vermilion) # Red cloak
		_add_cyl(h, 0.22, 0.28, 0.52, Vector3(0, 2.25, 0.08), mats.vermilion, 10)
		_add_cyl(h, 0.05, 0.05, 2.8, Vector3(-0.62, 1.6, -0.15), mats.gilded_copper, 8)
		_add_cyl(h, 0.05, 0.85, 0.28, Vector3(0, 3.05, 0), mats.gilded_copper, 14) # Royal umbrella

static func _build_swet_bhairav(root: Node3D, pos: Array, mats: HeritageMaterials, height_fn: Callable) -> void:
	var x := float(pos[0]); var z := float(pos[1])
	var y: float = float(height_fn.call(x, z))
	var g := Node3D.new(); g.name = "SwetBhairav"; g.position = Vector3(x, y, z); root.add_child(g)
	_add_box(g, Vector3(3.5, 3.7, 0.30), Vector3(0, 2.0, 0), mats.carved_wood)
	_add_box(g, Vector3(2.8, 2.9, 0.18), Vector3(0, 2.0, 0.14), mats.dark_shrine)
	_add_cyl(g, 0.82, 0.82, 0.18, Vector3(0, 2.05, 0.22), mats.gilded_copper, 16, PI * 0.5)
	for j in range(-3, 4):
		_add_box(g, Vector3(0.05, 2.8, 0.06), Vector3(float(j) * 0.36, 2.0, 0.36), mats.carved_wood)
	_add_box(g, Vector3(3.8, 0.18, 0.85), Vector3(0, 3.98, 0.22), mats.valance)

# --- Taleju Bell & Kneeling Garuda -----------------------------------------

static func _build_taleju_bell(root: Node3D, faces: PackedVector3Array, poly: Array, mats: HeritageMaterials, height_fn: Callable) -> void:
	if poly.size() < 3:
		return
	var c := _centroid(poly)
	var base := _min_height(poly, height_fn) - 0.15
	var g := Node3D.new(); g.name = "TalejuBell"; root.add_child(g)
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_extrude(st, faces, poly, base, base + 0.9)
	_cap(st, poly, base + 0.9)
	_finish(g, st, mats.stone, "Stand")
	var ty := base + 0.9
	for sx: float in [-1.2, 1.2]:
		_add_box(g, Vector3(0.32, 3.4, 0.32), Vector3(c.x + sx, ty + 1.7, c.y), mats.stone)
	_add_box(g, Vector3(3.2, 0.32, 0.42), Vector3(c.x, ty + 3.45, c.y), mats.carved_wood)
	_add_cyl(g, 0.04, 1.65, 0.65, Vector3(c.x, ty + 4.1, c.y), mats.clay_tile, 4, 0.0, PI * 0.25)
	_add_cyl(g, 0.42, 0.68, 1.35, Vector3(c.x, ty + 2.35, c.y), mats.bronze, 16)

static func _build_garuda(root: Node3D, pos: Array, mats: HeritageMaterials, height_fn: Callable) -> void:
	var x := float(pos[0]); var z := float(pos[1])
	var y: float = float(height_fn.call(x, z))
	var g := Node3D.new(); g.name = "GarudaTrailokya"; g.position = Vector3(x, y, z)
	g.rotation.y = 0.25
	root.add_child(g)
	_add_box(g, Vector3(2.4, 0.45, 2.4), Vector3(0, 0.22, 0), mats.stone)
	_add_box(g, Vector3(1.8, 0.55, 1.8), Vector3(0, 0.72, 0), mats.stone)
	_add_cyl(g, 0.58, 0.72, 0.42, Vector3(0, 1.20, 0), mats.stone, 12)
	_add_box(g, Vector3(0.65, 1.05, 0.55), Vector3(0, 1.95, 0), mats.gilded_copper) # Kneeling torso
	_add_cyl(g, 0.22, 0.26, 0.42, Vector3(0, 2.65, 0.05), mats.gilded_copper, 10)
	for sx: float in [-1.0, 1.0]:
		_add_box(g, Vector3(0.85, 0.75, 0.14), Vector3(sx * 0.65, 2.15, -0.22), mats.gilded_copper, 0.0, sx * 0.28)

# --- Gilt Shrines, Point Shrines, Sattals & Green Palace Wings -------------

static func _build_gilt_shrine(root: Node3D, faces: PackedVector3Array, poly: Array, mats: HeritageMaterials, height_fn: Callable, label: String) -> void:
	var c := _centroid(poly)
	var base := _min_height(poly, height_fn) - 0.15
	var g := Node3D.new(); g.name = label; root.add_child(g)
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_extrude(st, faces, poly, base, base + 0.45)
	_cap(st, poly, base + 0.45)
	var wp := _scale_poly(poly, c, 0.76)
	_extrude(st, faces, wp, base + 0.45, base + 3.1)
	_finish(g, st, mats.newar_brick, "Body")
	var st_r := SurfaceTool.new(); st_r.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_w := SurfaceTool.new(); st_w.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_curved_roof(st_r, st_w, poly, c, 1.08, 0.12, base + 2.95, base + 4.35)
	_finish(g, st_r, mats.gilded_copper, "GiltRoof")
	_finish(g, st_w, mats.carved_wood, "Eaves")
	_add_cyl(g, 0.05, 0.22, 0.75, Vector3(c.x, base + 4.72, c.y), mats.gold, 12)

static func _build_point_shrine(root: Node3D, pos: Array, mats: HeritageMaterials, height_fn: Callable, label: String, gilt: bool) -> void:
	var x := float(pos[0]); var z := float(pos[1])
	var y: float = float(height_fn.call(x, z))
	var g := Node3D.new(); g.name = label; g.position = Vector3(x, y, z); root.add_child(g)
	_add_box(g, Vector3(3.4, 0.45, 3.4), Vector3(0, 0.22, 0), mats.stone)
	_add_box(g, Vector3(2.4, 2.3, 2.4), Vector3(0, 1.60, 0), mats.newar_brick)
	_add_box(g, Vector3(1.1, 1.6, 0.15), Vector3(0, 1.35, 1.24), mats.vermilion)
	_add_cyl(g, 0.12, 2.35, 1.45, Vector3(0, 3.45, 0), mats.gilded_copper if gilt else mats.clay_tile, 4, 0.0, PI * 0.25)
	_add_cyl(g, 0.04, 0.18, 0.65, Vector3(0, 4.45, 0), mats.gold, 10)

static func _build_sattal(root: Node3D, faces: PackedVector3Array, poly: Array, h: float, mats: HeritageMaterials, height_fn: Callable, label: String) -> void:
	if poly.size() < 3:
		return
	var c := _centroid(poly)
	var base := _min_height(poly, height_fn) - 0.2
	var g := Node3D.new(); g.name = label; root.add_child(g)
	var st_b := SurfaceTool.new(); st_b.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_r := SurfaceTool.new(); st_r.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_w := SurfaceTool.new(); st_w.begin(Mesh.PRIMITIVE_TRIANGLES)
	_extrude(st_b, faces, poly, base, base + 0.5)
	var upper_p := _scale_poly(poly, c, 0.94)
	_extrude(st_b, faces, upper_p, base + h * 0.44, base + h)
	# Ground floor timber rest-house columns
	for i in range(poly.size()):
		_add_box(g, Vector3(0.24, h * 0.44, 0.24), Vector3(poly[i][0], base + 0.5 + h * 0.22, poly[i][1]), mats.carved_wood)
	_add_curved_roof(st_r, st_w, poly, c, 1.06, 0.22, base + h - 0.15, base + h + 2.1)
	_finish(g, st_b, mats.newar_brick, "Walls")
	_finish(g, st_w, mats.carved_wood, "Timber")
	_finish(g, st_r, mats.clay_tile, "Roof")

static func _build_green_wing(root: Node3D, faces: PackedVector3Array, poly: Array, mats: HeritageMaterials, height_fn: Callable) -> void:
	if poly.size() < 3:
		return
	var c := _centroid(poly)
	var base := _min_height(poly, height_fn) - 0.2
	var st_w := SurfaceTool.new(); st_w.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_r := SurfaceTool.new(); st_r.begin(Mesh.PRIMITIVE_TRIANGLES)
	_extrude(st_w, faces, poly, base, base + 5.2)
	_add_roof_cap_pitched(st_r, poly, c, base + 5.2, base + 7.2)
	_finish(root, st_w, mats.plaster, "PoliceWall")
	_finish(root, st_r, mats.green_tile, "PoliceGreenRoof")

static func _build_yetkha_bahal(root: Node3D, faces: PackedVector3Array, poly: Array, mats: HeritageMaterials, height_fn: Callable) -> void:
	if poly.size() < 3:
		return
	var c := _centroid(poly)
	var base := _min_height(poly, height_fn) - 0.15
	var g := Node3D.new(); g.name = "YetkhaBahal"; root.add_child(g)
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_extrude(st, faces, poly, base, base + 5.5)
	_finish(g, st, mats.newar_brick, "Walls")
	# White bahal chaitya stupa in courtyard centre
	_add_box(g, Vector3(3.4, 0.7, 3.4), Vector3(c.x, base + 0.35, c.y), mats.stone)
	_add_cyl(g, 1.35, 1.55, 1.6, Vector3(c.x, base + 1.5, c.y), mats.plaster, 16)
	_add_cyl(g, 0.08, 0.75, 1.5, Vector3(c.x, base + 3.05, c.y), mats.gold, 12)

static func _build_banjahity(root: Node3D, pos: Array, mats: HeritageMaterials, height_fn: Callable) -> void:
	var x := float(pos[0]); var z := float(pos[1])
	var y: float = float(height_fn.call(x, z))
	var g := Node3D.new(); g.name = "BanjahityHiti"; g.position = Vector3(x, y, z); root.add_child(g)
	_add_box(g, Vector3(5.6, 0.35, 4.6), Vector3(0, 0.18, 0), mats.stone)
	_add_box(g, Vector3(4.6, 0.08, 3.6), Vector3(0, 0.37, 0), mats.water_pond)
	_add_box(g, Vector3(0.45, 0.45, 0.9), Vector3(-1.8, 0.6, 0), mats.bronze)

static func _build_simple_pagoda(root: Node3D, faces: PackedVector3Array, poly: Array, tiers: int, plinth_h: float, total_h: float, mats: HeritageMaterials, height_fn: Callable, label: String, gilt: bool) -> void:
	if poly.size() < 3:
		return
	var c := _centroid(poly)
	var base := _min_height(poly, height_fn) - 0.2
	var g := Node3D.new(); g.name = label; root.add_child(g)
	var st_s := SurfaceTool.new(); st_s.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_b := SurfaceTool.new(); st_b.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_w := SurfaceTool.new(); st_w.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_r := SurfaceTool.new(); st_r.begin(Mesh.PRIMITIVE_TRIANGLES)
	_extrude(st_s, faces, poly, base, base + plinth_h)
	_cap(st_s, poly, base + plinth_h)
	var y := base + plinth_h
	var sc := 0.74
	var rem := total_h - plinth_h - 1.2
	for t in range(tiers):
		var th := rem * 0.56 / float(tiers)
		var rh := rem * 0.44 / float(tiers)
		var wp := _scale_poly(poly, c, sc)
		_extrude(st_b, faces, wp, y, y + th)
		_add_curved_roof(st_r, st_w, poly, c, sc * 1.34, sc * (0.12 if t == tiers - 1 else 0.55), y + th - 0.2, y + th + rh)
		y += th + rh - 0.15
		sc *= 0.68
	_finish(g, st_s, mats.stone, "Plinth")
	_finish(g, st_b, mats.newar_brick, "Walls")
	_finish(g, st_w, mats.carved_wood, "Timber")
	_finish(g, st_r, mats.gilded_copper if gilt else mats.clay_tile, "Roofs")
	_add_cyl(g, 0.05, 0.24, 1.0, Vector3(c.x, y + 0.5, c.y), mats.gold, 12)

# --- Geometry Utilities -----------------------------------------------------

static func _add_curved_roof(st_roof: SurfaceTool, st_under: SurfaceTool, poly: Array, c: Vector2, outer_sc: float, inner_sc: float, eave_y: float, ridge_y: float) -> void:
	var segs := 4
	for s in range(segs):
		var t0 := float(s) / float(segs)
		var t1 := float(s + 1) / float(segs)
		var p0 := _scale_poly(poly, c, lerpf(outer_sc, inner_sc, t0))
		var p1 := _scale_poly(poly, c, lerpf(outer_sc, inner_sc, t1))
		var y0 := lerpf(eave_y, ridge_y, t0) + 0.24 * pow(1.0 - t0, 4.0)
		var y1 := lerpf(eave_y, ridge_y, t1) + 0.24 * pow(1.0 - t1, 4.0)
		for i in range(p0.size()):
			var j := (i + 1) % p0.size()
			var a := Vector3(p0[i][0], y0, p0[i][1])
			var b := Vector3(p0[j][0], y0, p0[j][1])
			var cc := Vector3(p1[j][0], y1, p1[j][1])
			var d := Vector3(p1[i][0], y1, p1[i][1])
			st_roof.add_vertex(a); st_roof.add_vertex(b); st_roof.add_vertex(cc)
			st_roof.add_vertex(a); st_roof.add_vertex(cc); st_roof.add_vertex(d)
			st_under.add_vertex(a - Vector3.UP * 0.08); st_under.add_vertex(b - Vector3.UP * 0.08); st_under.add_vertex(cc - Vector3.UP * 0.08)
			st_under.add_vertex(a - Vector3.UP * 0.08); st_under.add_vertex(cc - Vector3.UP * 0.08); st_under.add_vertex(d - Vector3.UP * 0.08)

static func _add_roof_cap_pitched(st: SurfaceTool, poly: Array, c: Vector2, eave_y: float, apex_y: float) -> void:
	var apex := Vector3(c.x, apex_y, c.y)
	for i in range(poly.size()):
		var a: Array = poly[i]; var b: Array = poly[(i + 1) % poly.size()]
		st.add_vertex(Vector3(a[0], eave_y, a[1]))
		st.add_vertex(Vector3(b[0], eave_y, b[1]))
		st.add_vertex(apex)

static func _extrude(st: SurfaceTool, faces: PackedVector3Array, pts: Array, y0: float, y1: float) -> void:
	st.set_smooth_group(-1)
	for i in range(pts.size()):
		var a: Array = pts[i]; var b: Array = pts[(i + 1) % pts.size()]
		var va := Vector3(a[0], y0, a[1]); var vb := Vector3(b[0], y0, b[1])
		var vat := Vector3(a[0], y1, a[1]); var vbt := Vector3(b[0], y1, b[1])
		st.add_vertex(va); st.add_vertex(vat); st.add_vertex(vbt)
		st.add_vertex(va); st.add_vertex(vbt); st.add_vertex(vb)
		faces.append_array(PackedVector3Array([va, vat, vbt, va, vbt, vb, va, vbt, vat, va, vb, vbt]))

static func _cap(st: SurfaceTool, pts: Array, y: float) -> void:
	var pv := PackedVector2Array()
	for p in pts: pv.append(Vector2(p[0], p[1]))
	var idx := Geometry2D.triangulate_polygon(pv)
	for k in range(0, idx.size(), 3):
		for m in [k, k + 1, k + 2]:
			st.add_vertex(Vector3(pv[idx[m]].x, y, pv[idx[m]].y))

static func _finish(root: Node3D, st: SurfaceTool, mat: Material, label: String) -> void:
	st.set_material(mat); st.generate_normals()
	var mi := MeshInstance3D.new(); mi.name = label; mi.mesh = st.commit(); root.add_child(mi)

static func _add_box(root: Node3D, size: Vector3, pos: Vector3, mat: Material, rot_y: float = 0.0, rot_z: float = 0.0) -> void:
	var mi := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = size; bm.material = mat
	mi.mesh = bm; mi.position = pos; mi.rotation = Vector3(0.0, rot_y, rot_z); root.add_child(mi)

static func _add_cyl(root: Node3D, top_r: float, bot_r: float, h: float, pos: Vector3, mat: Material, segs: int = 12, rot_x: float = 0.0, rot_y: float = 0.0) -> void:
	var mi := MeshInstance3D.new(); var cm := CylinderMesh.new()
	cm.top_radius = top_r; cm.bottom_radius = bot_r; cm.height = h; cm.radial_segments = segs; cm.material = mat
	mi.mesh = cm; mi.position = pos; mi.rotation = Vector3(rot_x, rot_y, 0.0); root.add_child(mi)

static func _centroid(pts: Array) -> Vector2:
	var sx := 0.0; var sz := 0.0
	for p in pts: sx += float(p[0]); sz += float(p[1])
	return Vector2(sx / float(pts.size()), sz / float(pts.size()))

static func _scale_poly(pts: Array, c: Vector2, sc: float) -> Array:
	var out: Array = []
	for p in pts:
		out.append([c.x + (float(p[0]) - c.x) * sc, c.y + (float(p[1]) - c.y) * sc])
	return out

static func _min_height(pts: Array, height_fn: Callable) -> float:
	var m := INF
	for p in pts: m = minf(m, float(height_fn.call(float(p[0]), float(p[1]))))
	return m if m < INF else 0.0
