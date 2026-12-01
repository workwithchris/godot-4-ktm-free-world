class_name HouseDressing
## Generates real 3D MultiMesh architectural facades per chunk matching
## nexperience's Basantapur house dressing:
##   - Clean bayLayout along each wall (no windows sliced at corners)
##   - Proud frames, recessed dark/lit glass, mullions, carved Newari headers & stone sills
##   - Projecting 3D balconies with iron railings
##   - Ground-floor open dark shops + rolled shutters, closed roller shutters, signs & awnings
##   - Rooftop concrete corner stubs, solar panels, and terracotta flowerpots

const SIGN_COLORS := [
	Color(0.45, 0.08, 0.06), Color(0.05, 0.15, 0.32), Color(0.56, 0.36, 0.04),
	Color(0.08, 0.24, 0.11), Color(0.62, 0.58, 0.50), Color(0.28, 0.07, 0.20),
]
const AWNING_COLORS := [
	Color(0.07, 0.18, 0.29), Color(0.42, 0.10, 0.07),
	Color(0.09, 0.22, 0.11), Color(0.50, 0.34, 0.07),
]
const PANEL_COLORS := [
	Color(0.11, 0.17, 0.13), Color(0.10, 0.15, 0.20), Color(0.22, 0.10, 0.07),
]

const CARVED_WOOD := Color(0.08, 0.04, 0.025)
const FRAME_CREAM := Color(0.58, 0.54, 0.46)
const FRAME_ALU := Color(0.35, 0.36, 0.35)
const STONE_SILL := Color(0.36, 0.33, 0.28)
const ROLL_SHUTTER := Color(0.24, 0.26, 0.25)
const SHOP_DARK := Color(0.03, 0.028, 0.025)
const RAIL_IRON := Color(0.08, 0.09, 0.08)
const GLASS_DARK := Color(0.04, 0.06, 0.08)
const GLASS_LIT := Color(0.08, 0.12, 0.15)
const GOODS_COL := Color(0.34, 0.18, 0.08)
const SOLAR_COL := Color(0.06, 0.11, 0.18)
const CONCRETE_COL := Color(0.45, 0.44, 0.41)
const REBAR_COL := Color(0.32, 0.16, 0.10)

var _box_mesh: BoxMesh
var _glass_mesh: BoxMesh
var _lit_glass_mesh: BoxMesh
var _lit_sign_mesh: BoxMesh
var _lit_glass_mat: StandardMaterial3D
var _lit_sign_mat: StandardMaterial3D
var _pot_mesh: ArrayMesh

func _init() -> void:
	_box_mesh = BoxMesh.new()
	_box_mesh.size = Vector3.ONE
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.85
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_box_mesh.material = mat

	_glass_mesh = BoxMesh.new()
	_glass_mesh.size = Vector3.ONE
	var gmat := StandardMaterial3D.new()
	gmat.vertex_color_use_as_albedo = true
	gmat.roughness = 0.18
	gmat.metallic = 0.35
	_glass_mesh.material = gmat

	_lit_glass_mesh = BoxMesh.new()
	_lit_glass_mesh.size = Vector3.ONE
	_lit_glass_mat = StandardMaterial3D.new()
	_lit_glass_mat.vertex_color_use_as_albedo = true
	_lit_glass_mat.roughness = 0.22
	_lit_glass_mat.metallic = 0.15
	_lit_glass_mat.emission = Color(0.95, 0.72, 0.36)
	_lit_glass_mat.emission_energy_multiplier = 1.65
	_lit_glass_mat.emission_enabled = false
	_lit_glass_mesh.material = _lit_glass_mat

	_lit_sign_mesh = BoxMesh.new()
	_lit_sign_mesh.size = Vector3.ONE
	_lit_sign_mat = StandardMaterial3D.new()
	_lit_sign_mat.vertex_color_use_as_albedo = true
	_lit_sign_mat.roughness = 0.65
	_lit_sign_mat.emission = Color(0.85, 0.78, 0.65)
	_lit_sign_mat.emission_energy_multiplier = 0.65
	_lit_sign_mat.emission_enabled = false
	_lit_sign_mesh.material = _lit_sign_mat

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pot := CylinderMesh.new()
	pot.top_radius = 0.22; pot.bottom_radius = 0.15; pot.height = 0.34; pot.radial_segments = 8
	st.set_color(Color(0.38, 0.13, 0.07))
	st.append_from(pot, 0, Transform3D(Basis(), Vector3(0, 0.17, 0)))
	var leaf := SphereMesh.new()
	leaf.radius = 0.30; leaf.height = 0.45; leaf.radial_segments = 6; leaf.rings = 4
	st.set_color(Color(0.07, 0.19, 0.05))
	st.append_from(leaf, 0, Transform3D(Basis(), Vector3(0, 0.48, 0)))
	var pmat := StandardMaterial3D.new()
	pmat.vertex_color_use_as_albedo = true
	pmat.roughness = 0.92
	st.set_material(pmat)
	_pot_mesh = st.commit()

func set_dusk(enabled: bool) -> void:
	if _lit_glass_mat:
		_lit_glass_mat.emission_enabled = enabled
	if _lit_sign_mat:
		_lit_sign_mat.emission_enabled = enabled

func build_chunk_dressing(buildings: Array, height_fn: Callable, is_excluded_fn: Callable) -> Dictionary:
	var box_xf: Array[Transform3D] = []
	var box_col: Array[Color] = []
	var glass_xf: Array[Transform3D] = []
	var glass_col: Array[Color] = []
	var lit_glass_xf: Array[Transform3D] = []
	var lit_glass_col: Array[Color] = []
	var lit_sign_xf: Array[Transform3D] = []
	var lit_sign_col: Array[Color] = []
	var pot_xf: Array[Transform3D] = []

	for bld in buildings:
		var pts: Array = bld["p"]
		var n := pts.size()
		if n > 1 and pts[0][0] == pts[n - 1][0] and pts[0][1] == pts[n - 1][1]:
			n -= 1
		if n < 3 or n > 48:
			continue
		if is_excluded_fn.is_valid() and bool(is_excluded_fn.call(pts)):
			continue
		var height: float = float(bld["h"])
		if height < 3.0:
			continue

		var base := INF
		var cx := 0.0; var cz := 0.0
		var signed_area := 0.0
		for i in range(n):
			var px := float(pts[i][0]); var pz := float(pts[i][1])
			var qx := float(pts[(i + 1) % n][0]); var qz := float(pts[(i + 1) % n][1])
			signed_area += px * qz - qx * pz
			base = minf(base, float(height_fn.call(px, pz)))
			cx += px; cz += pz
		var ground := base
		cx /= float(n); cz /= float(n)
		# Positive shoelace in (x, z) means CW from above: outward is right-hand (+tz, -tx) if signed_area < 0, else (-tz, +tx).
		var out_sign := 1.0 if signed_area > 0.0 else -1.0

		var seed_v := absf(cx * 3.1 + cz * 7.3)
		var h0 := _h01(seed_v)
		var levels := clampi(roundi(height / 2.85), 1, 8)
		var fh := height / float(levels)

		# 3 styles matching basantapur-house-dressing.js: newari, modern, aluminium
		var style := "newari" if h0 < 0.48 else ("modern" if h0 < 0.78 else "aluminium")
		var frame_col := CARVED_WOOD if style == "newari" else (FRAME_ALU if style == "aluminium" else FRAME_CREAM)

		# Dress up to 4 longest exterior edges (handles corner blocks and narrow alleys cleanly)
		var edges: Array = []
		for i in range(n):
			var p0: Array = pts[i]
			var p1: Array = pts[(i + 1) % n]
			var ax := float(p0[0]); var az := float(p0[1])
			var bx := float(p1[0]); var bz := float(p1[1])
			var length := Vector2(bx - ax, bz - az).length()
			if length >= 2.0:
				edges.append({"len": length, "ax": ax, "az": az, "bx": bx, "bz": bz, "i": i})
		edges.sort_custom(func(u, v): return u["len"] > v["len"])

		var edge_limit := mini(4, edges.size())
		var spacing := 2.30 if style == "newari" else 2.65
		for ei in range(edge_limit):
			var e: Dictionary = edges[ei]
			var ax: float = e["ax"]; var az: float = e["az"]
			var bx: float = e["bx"]; var bz: float = e["bz"]
			var length: float = e["len"]
			var tangent := Vector2(bx - ax, bz - az) / length
			var outward := Vector2(tangent.y, -tangent.x) * out_sign
			var mid := Vector2((ax + bx) * 0.5, (az + bz) * 0.5)
			var yaw := atan2(outward.x, outward.y)
			var wall_basis := Basis(Vector3.UP, yaw)

			# Roofline cornice ledge
			_emit(box_xf, box_col, wall_basis, Vector3(mid.x + outward.x * 0.06, ground + height - 0.62, mid.y + outward.y * 0.06), Vector3(length + 0.08, 0.14, 0.20), CARVED_WOOD if style == "newari" else STONE_SILL)

			# Ground-floor shops on front-facing wide commercial buildings
			if height >= 4.2 and fh >= 2.5 and length >= 2.8 and (ei == 0 or _h01(seed_v + float(ei) * 11.7) < 0.65):
				var usable_s := length - 0.5
				var sbays := maxi(1, floori(usable_s / 3.0))
				var sw_full := usable_s / float(sbays)
				var sw := minf(2.45, sw_full - 0.35)
				var sh := minf(2.25, fh - 0.55)
				for k in range(sbays):
					var offset_along := (0.25 + (float(k) + 0.5) * sw_full) / length
					var px := lerpf(ax, bx, offset_along)
					var pz := lerpf(az, bz, offset_along)
					var rk := _h01(seed_v + float(k) * 5.3 + float(ei))
					if rk < 0.62:
						# Open shop interior + rolled shutter hood + stacked goods
						if rk < 0.44:
							_emit(lit_glass_xf, lit_glass_col, wall_basis, Vector3(px + outward.x * 0.06, ground + sh * 0.5, pz + outward.y * 0.06), Vector3(sw, sh, 0.08), SHOP_DARK)
						else:
							_emit(box_xf, box_col, wall_basis, Vector3(px + outward.x * 0.06, ground + sh * 0.5, pz + outward.y * 0.06), Vector3(sw, sh, 0.08), SHOP_DARK)
						_emit(box_xf, box_col, wall_basis, Vector3(px + outward.x * 0.14, ground + sh - 0.12, pz + outward.y * 0.14), Vector3(sw + 0.10, 0.26, 0.22), ROLL_SHUTTER)
						if rk < 0.38:
							_emit(box_xf, box_col, wall_basis, Vector3(px + outward.x * 0.32, ground + 0.32, pz + outward.y * 0.32), Vector3(sw * 0.65, 0.65, 0.42), GOODS_COL)
					else:
						# Closed corrugated steel roller shutter
						_emit(box_xf, box_col, wall_basis, Vector3(px + outward.x * 0.08, ground + sh * 0.5, pz + outward.y * 0.08), Vector3(sw, sh, 0.06), ROLL_SHUTTER)
					# Signboard above shopfront (backlit at dusk)
					_emit(lit_sign_xf, lit_sign_col, wall_basis, Vector3(px + outward.x * 0.13, ground + sh + 0.32, pz + outward.y * 0.13), Vector3(sw + 0.18, 0.42, 0.08), SIGN_COLORS[int(rk * 100.0) % SIGN_COLORS.size()])
					# Fabric awning
					if rk > 0.25 and rk < 0.80:
						var aw_b := wall_basis * Basis(Vector3.RIGHT, 0.22)
						_emit(box_xf, box_col, aw_b, Vector3(px + outward.x * 0.50, ground + sh + 0.06, pz + outward.y * 0.50), Vector3(sw + 0.15, 0.05, 0.86), AWNING_COLORS[int((rk + 0.17) * 100.0) % AWNING_COLORS.size()])

			# Upper-floor real 3D window bays across every upper level (fl = 1 .. levels - 1)
			var usable := length - 0.85
			if usable >= 0.95:
				var wbays := clampi(maxi(1, floori(usable / spacing)), 1, 6)
				var w_w := 1.12 if style == "newari" else 1.00
				for fl in range(1, levels):
					var fbase := ground + float(fl) * fh - 0.25
					var wh := minf(1.30 if style == "newari" else 1.38, fh * 0.52)
					var wy := fbase + fh * 0.46
					if wh < 0.55 or wy + wh * 0.5 > ground + height - 0.62:
						continue
					# Continuous subtle floor sill ledge
					_emit(box_xf, box_col, wall_basis, Vector3(mid.x + outward.x * 0.06, fbase, mid.y + outward.y * 0.06), Vector3(length + 0.08, 0.11, 0.18), frame_col if style == "newari" else STONE_SILL)
					for k in range(wbays):
						var t_along := (0.42 + (float(k) + 0.5) * (usable / float(wbays))) / length
						var px := lerpf(ax, bx, t_along)
						var pz := lerpf(az, bz, t_along)
						var rk := _h01(seed_v + float(fl) * 13.7 + float(k) * 3.1 + float(ei))
						# Outer frame block proud of wall
						_emit(box_xf, box_col, wall_basis, Vector3(px + outward.x * 0.07, wy, pz + outward.y * 0.07), Vector3(w_w + 0.22, wh + 0.22, 0.12), frame_col)
						# Glass or closed painted shutter panel
						if rk < 0.18:
							_emit(box_xf, box_col, wall_basis, Vector3(px + outward.x * 0.14, wy, pz + outward.y * 0.14), Vector3(w_w, wh, 0.03), PANEL_COLORS[int(rk * 100.0) % PANEL_COLORS.size()])
						elif rk < 0.52:
							_emit(lit_glass_xf, lit_glass_col, wall_basis, Vector3(px + outward.x * 0.14, wy, pz + outward.y * 0.14), Vector3(w_w, wh, 0.03), GLASS_LIT)
						else:
							_emit(glass_xf, glass_col, wall_basis, Vector3(px + outward.x * 0.14, wy, pz + outward.y * 0.14), Vector3(w_w, wh, 0.03), GLASS_DARK)
						# Protruding stone sill below window
						_emit(box_xf, box_col, wall_basis, Vector3(px + outward.x * 0.16, wy - wh * 0.5 - 0.13, pz + outward.y * 0.16), Vector3(w_w + 0.38, 0.09, 0.26), STONE_SILL)
						if style == "newari":
							# Carved wide Newari header & sill beams + tikijhya lattice mullions
							_emit(box_xf, box_col, wall_basis, Vector3(px + outward.x * 0.12, wy + wh * 0.5 + 0.18, pz + outward.y * 0.12), Vector3(w_w + 0.64, 0.18, 0.18), CARVED_WOOD)
							_emit(box_xf, box_col, wall_basis, Vector3(px + outward.x * 0.12, wy - wh * 0.5 - 0.02, pz + outward.y * 0.12), Vector3(w_w + 0.50, 0.09, 0.16), CARVED_WOOD)
							_emit(box_xf, box_col, wall_basis, Vector3(px + outward.x * 0.165, wy + wh * 0.15, pz + outward.y * 0.165), Vector3(w_w, 0.05, 0.04), CARVED_WOOD)
							for mx_off: float in [-w_w / 6.0, w_w / 6.0]:
								var mp := Vector2(px, pz) + tangent * mx_off + outward * 0.165
								_emit(box_xf, box_col, wall_basis, Vector3(mp.x, wy, mp.y), Vector3(0.045, wh, 0.04), CARVED_WOOD)
						else:
							# Center mullion + header lintel + occasional security grille / balcony
							_emit(box_xf, box_col, wall_basis, Vector3(px + outward.x * 0.165, wy, pz + outward.y * 0.165), Vector3(0.05, wh, 0.04), frame_col)
							_emit(box_xf, box_col, wall_basis, Vector3(px + outward.x * 0.13, wy + wh * 0.5 + 0.14, pz + outward.y * 0.13), Vector3(w_w + 0.28, 0.10, 0.20), STONE_SILL)
							if style == "modern" and rk > 0.72:
								for gj in range(3):
									var gy := wy - wh * 0.3 + float(gj) * (wh * 0.3)
									_emit(box_xf, box_col, wall_basis, Vector3(px + outward.x * 0.19, gy, pz + outward.y * 0.19), Vector3(w_w, 0.028, 0.028), RAIL_IRON)
							if fl == 1 and ei == 0 and h0 > 0.62 and (k % 2 == 0):
								# Projecting 3D balcony slab & railing
								_emit(box_xf, box_col, wall_basis, Vector3(px + outward.x * 0.46, wy - wh * 0.5 - 0.16, pz + outward.y * 0.46), Vector3(w_w + 0.72, 0.12, 0.85), STONE_SILL)
								_emit(box_xf, box_col, wall_basis, Vector3(px + outward.x * 0.85, wy - 0.05, pz + outward.y * 0.85), Vector3(w_w + 0.72, 0.06, 0.06), RAIL_IRON)
								for ri in range(-1, 2):
									var rp := Vector2(px, pz) + tangent * (float(ri) * (w_w + 0.5) * 0.45) + outward * 0.85
									_emit(box_xf, box_col, wall_basis, Vector3(rp.x, wy - 0.42, rp.y), Vector3(0.04, 0.72, 0.04), RAIL_IRON)

		# Rooftop terracotta pots, unfinished concrete column stubs + rebar, parapet railings & solar panels
		if height >= 8.5 and h0 > 0.25:
			var top := ground - 0.5 + height
			var roof_r := _h01(seed_v * 4.1)
			if roof_r < 0.32:
				# Unfinished concrete corner stubs with rebar bundles (basantapur-house-dressing.js)
				for ci in range(mini(4, n)):
					var vx := lerpf(float(pts[ci][0]), cx, 0.14)
					var vz := lerpf(float(pts[ci][1]), cz, 0.14)
					_emit(box_xf, box_col, Basis.IDENTITY, Vector3(vx, top + 0.35, vz), Vector3(0.30, 0.70, 0.30), CONCRETE_COL)
					_emit(box_xf, box_col, Basis.IDENTITY, Vector3(vx - 0.07, top + 1.05, vz - 0.07), Vector3(0.03, 0.85, 0.03), REBAR_COL)
					_emit(box_xf, box_col, Basis.IDENTITY, Vector3(vx + 0.07, top + 1.05, vz + 0.07), Vector3(0.03, 0.85, 0.03), REBAR_COL)
			elif roof_r < 0.62 and not edges.is_empty():
				# Terrace parapet railing along longest edge
				var re: Dictionary = edges[0]
				var r_mid := Vector2((float(re["ax"]) + float(re["bx"])) * 0.5, (float(re["az"]) + float(re["bz"])) * 0.5)
				var r_dir := Vector2(float(re["bx"]) - float(re["ax"]), float(re["bz"]) - float(re["az"])).normalized()
				var r_nrm := Vector2(r_dir.y, -r_dir.x) * out_sign
				var r_basis := Basis(Vector3.UP, atan2(r_nrm.x, r_nrm.y))
				_emit(box_xf, box_col, r_basis, Vector3(r_mid.x, top + 0.78, r_mid.y), Vector3(float(re["len"]) * 0.9, 0.05, 0.05), RAIL_IRON)
			if _h01(seed_v * 2.3) < 0.45:
				var sb := Basis(Vector3.RIGHT, 0.28)
				_emit(box_xf, box_col, sb, Vector3(cx + 1.2, top + 0.55, cz), Vector3(1.8, 0.06, 1.3), SOLAR_COL)
			for pi in range(mini(2, n)):
				var vx := lerpf(float(pts[pi][0]), cx, 0.25)
				var vz := lerpf(float(pts[pi][1]), cz, 0.25)
				pot_xf.append(Transform3D(Basis(Vector3.UP, float(pi) * 1.4), Vector3(vx, top, vz)))

	var out := {}
	if not box_xf.is_empty():
		out["dressing_boxes"] = _build_mm(_box_mesh, box_xf, box_col)
	if not glass_xf.is_empty():
		out["dressing_glass"] = _build_mm(_glass_mesh, glass_xf, glass_col)
	if not lit_glass_xf.is_empty():
		out["dressing_lit_glass"] = _build_mm(_lit_glass_mesh, lit_glass_xf, lit_glass_col)
	if not lit_sign_xf.is_empty():
		out["dressing_lit_signs"] = _build_mm(_lit_sign_mesh, lit_sign_xf, lit_sign_col)
	if not pot_xf.is_empty():
		out["dressing_pots"] = _build_mm(_pot_mesh, pot_xf, [])
	return out

func _emit(xfs: Array[Transform3D], cols: Array[Color], b: Basis, pos: Vector3, sz: Vector3, col: Color) -> void:
	xfs.append(Transform3D(b * Basis.from_scale(sz), pos))
	cols.append(col)

func _build_mm(mesh: Mesh, xfs: Array[Transform3D], cols: Array[Color]) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = not cols.is_empty()
	mm.mesh = mesh
	mm.instance_count = xfs.size()
	for i in range(xfs.size()):
		mm.set_instance_transform(i, xfs[i])
		if not cols.is_empty():
			mm.set_instance_color(i, cols[i])
	return mm

func _h01(v: float) -> float:
	var q := sin(v * 12.9898) * 43758.5453
	return q - floor(q)
