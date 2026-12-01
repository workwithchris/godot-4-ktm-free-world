class_name StreetLife
## Generates batched per-chunk Kathmandu street-edge props:
##   - Concrete/steel utility poles + sagging overhead black cable bundles
##   - Parked motorbikes along kerbs
##   - Blue-tarp pavement tea stalls (chiya pasal) & fruit carts
##   - Curled sleeping street dogs

const BIKE_COLORS := [
	Color(0.55, 0.12, 0.12), Color(0.10, 0.16, 0.30),
	Color(0.14, 0.14, 0.15), Color(0.52, 0.48, 0.44),
	Color(0.24, 0.32, 0.20), Color(0.68, 0.28, 0.08),
]
const DOG_COLORS := [
	Color(0.45, 0.33, 0.20), Color(0.56, 0.46, 0.32),
	Color(0.26, 0.21, 0.18), Color(0.64, 0.54, 0.40),
]

var _pole_mesh: ArrayMesh
var _lamp_mesh: ArrayMesh
var _bike_mesh: ArrayMesh
var _stall_mesh: ArrayMesh
var _dog_mesh: ArrayMesh
var _goods_mesh: ArrayMesh
var _traffic_light_mesh: ArrayMesh
var _wire_mat: StandardMaterial3D
var _garland_mat: StandardMaterial3D
var _lamp_mat: StandardMaterial3D

func _init() -> void:
	_lamp_mat = StandardMaterial3D.new()
	_lamp_mat.albedo_color = Color(0.88, 0.84, 0.74)
	_lamp_mat.roughness = 0.35
	_lamp_mat.emission_enabled = false
	_lamp_mat.emission = Color(1.0, 0.78, 0.42)
	_lamp_mat.emission_energy_multiplier = 2.6
	_pole_mesh = _make_pole_mesh()
	_lamp_mesh = _make_lamp_mesh()
	_bike_mesh = _make_bike_mesh()
	_stall_mesh = _make_stall_mesh()
	_dog_mesh = _make_dog_mesh()
	_goods_mesh = _make_goods_mesh()
	_traffic_light_mesh = _make_traffic_light_mesh()
	_wire_mat = StandardMaterial3D.new()
	_wire_mat.albedo_color = Color(0.06, 0.06, 0.07)
	_wire_mat.roughness = 0.85
	_garland_mat = StandardMaterial3D.new()
	_garland_mat.vertex_color_use_as_albedo = true
	_garland_mat.roughness = 0.88
	_garland_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

func set_dusk(enabled: bool) -> void:
	if _lamp_mat:
		_lamp_mat.emission_enabled = enabled

func build_chunk_street_life(roads: Array, rw_fn: Callable, height_fn: Callable) -> Dictionary:
	var pole_xf: Array[Transform3D] = []
	var bike_xf: Array[Transform3D] = []
	var bike_col: Array[Color] = []
	var stall_xf: Array[Transform3D] = []
	var dog_xf: Array[Transform3D] = []
	var dog_col: Array[Color] = []
	var goods_xf: Array[Transform3D] = []
	var traffic_xf: Array[Transform3D] = []
	var traffic_pts: Array[Vector2] = []
	var wire_spans: Array = []
	var garland_spans: Array = []

	var pole_cap := 48
	var bike_cap := 42
	var stall_cap := 14
	var dog_cap := 18
	var goods_cap := 28
	var traffic_cap := 16

	for r in roads:
		var pts: Array = r.get("p", [])
		if pts.size() < 2:
			continue
		var rw: float = float(rw_fn.call(r))
		var hw := rw * 0.5
		if hw < 1.6:
			continue
		var seed_v := absf(float(pts[0][0]) * 1.7 + float(pts[0][1]) * 3.1)
		var prev_pole := Vector3.ZERO
		var has_prev := false

		# Cantilever traffic light at start of wide arterial roads (outside Basantapur core)
		if rw >= 8.5 and traffic_xf.size() < traffic_cap:
			var tax := float(pts[0][0]); var taz := float(pts[0][1])
			var tbx := float(pts[1][0]); var tbz := float(pts[1][1])
			var tseg := Vector2(tbx - tax, tbz - taz)
			if tseg.length() >= 14.0 and Vector2(tax, taz).distance_squared_to(Vector2(-852.64, 606.69)) > 155.0 * 155.0:
				var tdir := tseg.normalized()
				var tnrm := Vector2(-tdir.y, tdir.x)
				var tp := Vector2(tax, taz) + tdir * 3.5 + tnrm * (hw + 0.55)
				var too_close := false
				for existing in traffic_pts:
					if existing.distance_squared_to(tp) < 48.0 * 48.0:
						too_close = true
						break
				if not too_close:
					traffic_pts.append(tp)
					var ty: float = float(height_fn.call(tp.x, tp.y)) + 0.12
					var tyaw := atan2(tdir.x, tdir.y)
					traffic_xf.append(Transform3D(Basis(Vector3.UP, tyaw), Vector3(tp.x, ty, tp.y)))

		for i in range(pts.size() - 1):
			var ax := float(pts[i][0]); var az := float(pts[i][1])
			var bx := float(pts[i + 1][0]); var bz := float(pts[i + 1][1])
			# Keep Basantapur & Kasthamandap open stone plaza free of modern utility poles
			var mx0 := (ax + bx) * 0.5; var mz0 := (az + bz) * 0.5
			if (mx0 >= -1042.0 and mx0 <= -818.0 and mz0 >= 524.0 and mz0 <= 736.0) or Vector2(ax, az).distance_squared_to(Vector2(-936.0, 648.0)) < 78.0 * 78.0:
				has_prev = false
				continue
			var seg := Vector2(bx - ax, bz - az)
			var L := seg.length()
			if L < 8.0:
				continue
			var dir := seg / L
			var nrm := Vector2(-dir.y, dir.x)
			var side := 1.0 if _h01(seed_v + float(i)) < 0.5 else -1.0
			var yaw := atan2(dir.x, dir.y)

			# Utility poles + overhead cables every ~34 m
			if L > 16.0 and pole_xf.size() < pole_cap:
				var px := lerpf(ax, bx, 0.5) + nrm.x * side * (hw + 0.72)
				var pz := lerpf(az, bz, 0.5) + nrm.y * side * (hw + 0.72)
				var py: float = float(height_fn.call(px, pz)) + 0.06
				var ppos := Vector3(px, py, pz)
				pole_xf.append(Transform3D(Basis(Vector3.UP, yaw), ppos))
				if has_prev and prev_pole.distance_to(ppos) < 58.0 and prev_pole.distance_to(ppos) > 10.0:
					wire_spans.append([prev_pole, ppos])
				prev_pole = ppos
				has_prev = true
			else:
				has_prev = false

			# Parked motorbikes along kerb
			var rk := _h01(seed_v + float(i) * 5.7)
			if rk < 0.36 and bike_xf.size() < bike_cap:
				var frac := 0.25 + 0.5 * rk
				var mx := lerpf(ax, bx, frac) + nrm.x * (-side) * (hw + 0.55)
				var mz := lerpf(az, bz, frac) + nrm.y * (-side) * (hw + 0.55)
				var my: float = float(height_fn.call(mx, mz)) + 0.17
				var bbasis := Basis(Vector3.UP, yaw + (0.28 if rk > 0.18 else -0.25))
				bike_xf.append(Transform3D(bbasis, Vector3(mx, my, mz)))
				bike_col.append(BIKE_COLORS[int(rk * 100.0) % BIKE_COLORS.size()])

			# Tea stalls / fruit carts on wider streets
			if rw >= 6.5 and rk > 0.78 and stall_xf.size() < stall_cap:
				var sx := lerpf(ax, bx, 0.35) + nrm.x * side * (hw + 0.95)
				var sz := lerpf(az, bz, 0.35) + nrm.y * side * (hw + 0.95)
				var sy: float = float(height_fn.call(sx, sz)) + 0.17
				stall_xf.append(Transform3D(Basis(Vector3.UP, yaw + PI * 0.5 * side), Vector3(sx, sy, sz)))

			# Curled sleeping street dogs
			if rk > 0.45 and rk < 0.56 and dog_xf.size() < dog_cap:
				var dx := lerpf(ax, bx, 0.65) + nrm.x * side * (hw + 0.75)
				var dz := lerpf(az, bz, 0.65) + nrm.y * side * (hw + 0.75)
				var dy: float = float(height_fn.call(dx, dz)) + 0.17
				dog_xf.append(Transform3D(Basis(Vector3.UP, rk * TAU), Vector3(dx, dy, dz)))
				dog_col.append(DOG_COLORS[int(rk * 100.0) % DOG_COLORS.size()])

			# Ason / Basantapur old-town alley goods (spice sacks & brass pots) + prayer-flag garlands
			var near_old_town := Vector2(mx0, mz0).distance_squared_to(Vector2(-936.0, 648.0)) < 550.0 * 550.0
			if near_old_town and rw >= 3.2 and rw <= 9.0:
				if rk > 0.12 and rk < 0.34 and goods_xf.size() < goods_cap:
					var gx := lerpf(ax, bx, 0.48) + nrm.x * side * (hw + 0.68)
					var gz := lerpf(az, bz, 0.48) + nrm.y * side * (hw + 0.68)
					var gy: float = float(height_fn.call(gx, gz)) + 0.17
					goods_xf.append(Transform3D(Basis(Vector3.UP, yaw + PI * 0.5 * side), Vector3(gx, gy, gz)))
				if rw <= 7.2 and L >= 12.0 and rk > 0.60 and rk < 0.82 and garland_spans.size() < 18:
					var mid_x := lerpf(ax, bx, 0.5)
					var mid_z := lerpf(az, bz, 0.5)
					var ga := Vector3(mid_x - nrm.x * (hw + 1.1), float(height_fn.call(mid_x, mid_z)) + 4.4, mid_z - nrm.y * (hw + 1.1))
					var gb := Vector3(mid_x + nrm.x * (hw + 1.1), float(height_fn.call(mid_x, mid_z)) + 4.4, mid_z + nrm.y * (hw + 1.1))
					garland_spans.append([ga, gb])

	var out := {}
	if not pole_xf.is_empty():
		out["street_poles"] = _mm_from_xforms(_pole_mesh, pole_xf, [])
		out["street_lamps"] = _mm_from_xforms(_lamp_mesh, pole_xf, [])
	if not wire_spans.is_empty():
		out["street_wires"] = _build_wires_mesh(wire_spans)
	if not bike_xf.is_empty():
		out["street_bikes"] = _mm_from_xforms(_bike_mesh, bike_xf, bike_col)
	if not stall_xf.is_empty():
		out["street_stalls"] = _mm_from_xforms(_stall_mesh, stall_xf, [])
	if not dog_xf.is_empty():
		out["street_dogs"] = _mm_from_xforms(_dog_mesh, dog_xf, dog_col)
	if not goods_xf.is_empty():
		out["street_goods"] = _mm_from_xforms(_goods_mesh, goods_xf, [])
	if not traffic_xf.is_empty():
		out["street_traffic_lights"] = _mm_from_xforms(_traffic_light_mesh, traffic_xf, [])
	if not garland_spans.is_empty():
		out["street_garlands"] = _build_garlands_mesh(garland_spans)
	return out

func _mm_from_xforms(mesh: Mesh, xforms: Array[Transform3D], cols: Array[Color]) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = not cols.is_empty()
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in range(xforms.size()):
		mm.set_instance_transform(i, xforms[i])
		if not cols.is_empty():
			mm.set_instance_color(i, cols[i])
	return mm

func _build_wires_mesh(spans: Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 6
	var w := 0.022
	for sp in spans:
		var a: Vector3 = sp[0]
		var b: Vector3 = sp[1]
		var span_len := a.distance_to(b)
		var sag := clampf(span_len * 0.045, 0.35, 1.4)
		for wire_y in [6.9, 7.6, 8.2]:
			var prev := a + Vector3(0.0, wire_y, 0.0)
			for s in range(1, segs + 1):
				var t := float(s) / float(segs)
				var cur := a.lerp(b, t) + Vector3(0.0, wire_y - 4.0 * sag * t * (1.0 - t), 0.0)
				st.add_vertex(prev + Vector3(-w, 0.0, 0.0))
				st.add_vertex(prev + Vector3(w, 0.0, 0.0))
				st.add_vertex(cur + Vector3(w, 0.0, 0.0))
				st.add_vertex(prev + Vector3(-w, 0.0, 0.0))
				st.add_vertex(cur + Vector3(w, 0.0, 0.0))
				st.add_vertex(cur + Vector3(-w, 0.0, 0.0))
				prev = cur
	st.set_material(_wire_mat)
	st.generate_normals()
	return st.commit()

func _add_part(st: SurfaceTool, mesh: Mesh, pos: Vector3, col: Color, rot_x: float = 0.0, rot_z: float = 0.0) -> void:
	st.set_color(col)
	var b := Basis(Vector3.RIGHT, rot_x) * Basis(Vector3.FORWARD, rot_z)
	st.append_from(mesh, 0, Transform3D(b, pos))

func _make_pole_mesh() -> ArrayMesh:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var post := CylinderMesh.new(); post.top_radius = 0.09; post.bottom_radius = 0.13; post.height = 8.4; post.radial_segments = 6
	_add_part(st, post, Vector3(0, 4.2, 0), Color(0.28, 0.28, 0.27))
	var arm := BoxMesh.new(); arm.size = Vector3(1.1, 0.08, 0.08)
	_add_part(st, arm, Vector3(0, 7.85, 0), Color(0.22, 0.22, 0.22))
	var jbox := BoxMesh.new(); jbox.size = Vector3(0.24, 0.34, 0.20)
	_add_part(st, jbox, Vector3(0, 2.8, 0.12), Color(0.38, 0.38, 0.36))
	var coil := CylinderMesh.new(); coil.top_radius = 0.24; coil.bottom_radius = 0.24; coil.height = 0.06; coil.radial_segments = 8
	_add_part(st, coil, Vector3(0, 6.9, 0.12), Color(0.06, 0.06, 0.06), PI * 0.5)
	var mat := StandardMaterial3D.new(); mat.vertex_color_use_as_albedo = true; mat.roughness = 0.85
	st.set_material(mat); st.generate_normals()
	return st.commit()

func _make_lamp_mesh() -> ArrayMesh:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bulb := BoxMesh.new(); bulb.size = Vector3(0.42, 0.14, 0.24)
	_add_part(st, bulb, Vector3(0, 7.72, 0), Color.WHITE)
	st.set_material(_lamp_mat); st.generate_normals()
	return st.commit()

func _make_bike_mesh() -> ArrayMesh:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var wh := CylinderMesh.new(); wh.top_radius = 0.28; wh.bottom_radius = 0.28; wh.height = 0.10; wh.radial_segments = 8
	_add_part(st, wh, Vector3(0, 0.28, 0.62), Color(0.06, 0.06, 0.06), 0.0, PI * 0.5)
	_add_part(st, wh, Vector3(0, 0.28, -0.62), Color(0.06, 0.06, 0.06), 0.0, PI * 0.5)
	var frame := BoxMesh.new(); frame.size = Vector3(0.18, 0.26, 1.05)
	_add_part(st, frame, Vector3(0, 0.48, 0), Color(0.14, 0.14, 0.15))
	var tank := BoxMesh.new(); tank.size = Vector3(0.32, 0.22, 0.52)
	_add_part(st, tank, Vector3(0, 0.74, -0.14), Color(1.0, 1.0, 1.0))  # instance tinted
	var seat := BoxMesh.new(); seat.size = Vector3(0.28, 0.10, 0.62)
	_add_part(st, seat, Vector3(0, 0.80, 0.30), Color(0.08, 0.08, 0.08))
	var bar := BoxMesh.new(); bar.size = Vector3(0.60, 0.04, 0.04)
	_add_part(st, bar, Vector3(0, 0.96, -0.48), Color(0.28, 0.28, 0.28))
	var mat := StandardMaterial3D.new(); mat.vertex_color_use_as_albedo = true; mat.roughness = 0.65
	st.set_material(mat); st.generate_normals()
	return st.commit()

func _make_stall_mesh() -> ArrayMesh:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tbl := BoxMesh.new(); tbl.size = Vector3(1.35, 0.08, 0.72)
	_add_part(st, tbl, Vector3(0, 0.76, 0), Color(0.26, 0.17, 0.11))
	var tarp := BoxMesh.new(); tarp.size = Vector3(1.80, 0.04, 1.65)
	_add_part(st, tarp, Vector3(0, 2.08, 0.25), Color(0.08, 0.22, 0.42), 0.14)
	var p1 := CylinderMesh.new(); p1.top_radius = 0.03; p1.bottom_radius = 0.03; p1.height = 2.1; p1.radial_segments = 6
	_add_part(st, p1, Vector3(-0.75, 1.05, -0.45), Color(0.25, 0.25, 0.25))
	_add_part(st, p1, Vector3(0.75, 1.05, -0.45), Color(0.25, 0.25, 0.25))
	var kettle := CylinderMesh.new(); kettle.top_radius = 0.12; kettle.bottom_radius = 0.15; kettle.height = 0.24; kettle.radial_segments = 8
	_add_part(st, kettle, Vector3(-0.30, 0.92, 0), Color(0.62, 0.62, 0.58))
	var mat := StandardMaterial3D.new(); mat.vertex_color_use_as_albedo = true; mat.roughness = 0.88; mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	st.set_material(mat); st.generate_normals()
	return st.commit()

func _make_dog_mesh() -> ArrayMesh:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var body := SphereMesh.new(); body.radius = 0.24; body.height = 0.36; body.radial_segments = 8; body.rings = 4
	_add_part(st, body, Vector3(0, 0.14, 0), Color(1.0, 1.0, 1.0))
	var head := SphereMesh.new(); head.radius = 0.12; head.height = 0.22; head.radial_segments = 6; head.rings = 4
	_add_part(st, head, Vector3(0.16, 0.14, 0.22), Color(0.95, 0.92, 0.88))
	var mat := StandardMaterial3D.new(); mat.vertex_color_use_as_albedo = true; mat.roughness = 0.92
	st.set_material(mat); st.generate_normals()
	return st.commit()

func _make_goods_mesh() -> ArrayMesh:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sack := CylinderMesh.new(); sack.top_radius = 0.24; sack.bottom_radius = 0.20; sack.height = 0.52; sack.radial_segments = 8
	var mound := SphereMesh.new(); mound.radius = 0.22; mound.height = 0.18; mound.radial_segments = 8; mound.rings = 4
	var spice_cols := [Color(0.76, 0.27, 0.16), Color(0.88, 0.67, 0.16), Color(0.67, 0.46, 0.26)]
	for i in range(3):
		var x := (float(i) - 1.0) * 0.54
		_add_part(st, sack, Vector3(x, 0.26, 0.0), Color(0.71, 0.63, 0.48))
		_add_part(st, mound, Vector3(x, 0.52, 0.0), spice_cols[i])
	var pot := CylinderMesh.new(); pot.top_radius = 0.16; pot.bottom_radius = 0.12; pot.height = 0.30; pot.radial_segments = 8
	_add_part(st, pot, Vector3(0.0, 0.15, 0.46), Color(0.74, 0.57, 0.28))
	_add_part(st, pot, Vector3(-0.42, 0.15, 0.44), Color(0.67, 0.43, 0.30))
	var mat := StandardMaterial3D.new(); mat.vertex_color_use_as_albedo = true; mat.roughness = 0.82
	st.set_material(mat); st.generate_normals()
	return st.commit()

func _build_garlands_mesh(spans: Array) -> ArrayMesh:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var flag_cols := [
		Color(0.14, 0.36, 0.72), Color(0.92, 0.90, 0.84),
		Color(0.78, 0.20, 0.16), Color(0.18, 0.52, 0.28), Color(0.88, 0.68, 0.14),
	]
	var flags := 10
	for sp in spans:
		var a: Vector3 = sp[0]; var b: Vector3 = sp[1]
		var span_len := a.distance_to(b)
		var sag := clampf(span_len * 0.06, 0.35, 1.1)
		var dir := (b - a).normalized()
		for i in range(flags):
			var t := (float(i) + 0.5) / float(flags)
			var p := a.lerp(b, t) - Vector3(0.0, 4.0 * sag * t * (1.0 - t), 0.0)
			var col: Color = flag_cols[i % flag_cols.size()]
			var fw := 0.22
			var fh := 0.28
			var p0 := p - dir * fw * 0.5
			var p1 := p + dir * fw * 0.5
			var p2 := p - Vector3(0.0, fh, 0.0)
			st.set_color(col); st.add_vertex(p0)
			st.set_color(col); st.add_vertex(p1)
			st.set_color(col); st.add_vertex(p2)
	st.set_material(_garland_mat); st.generate_normals()
	return st.commit()

func _make_traffic_light_mesh() -> ArrayMesh:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steel := Color(0.14, 0.15, 0.17)
	var housing := Color(0.06, 0.06, 0.07)
	var post := CylinderMesh.new(); post.top_radius = 0.10; post.bottom_radius = 0.14; post.height = 5.8; post.radial_segments = 8
	_add_part(st, post, Vector3(0, 2.9, 0), steel)
	var arm := BoxMesh.new(); arm.size = Vector3(3.4, 0.14, 0.14)
	_add_part(st, arm, Vector3(-1.6, 5.55, 0), steel)
	var box := BoxMesh.new(); box.size = Vector3(0.36, 1.05, 0.34)
	_add_part(st, box, Vector3(-2.6, 5.20, 0), housing)
	_add_part(st, box, Vector3(0.0, 3.30, 0.22), housing)
	var lens := CylinderMesh.new(); lens.top_radius = 0.11; lens.bottom_radius = 0.11; lens.height = 0.06; lens.radial_segments = 8
	var sig_cols := [Color(0.95, 0.16, 0.12), Color(0.95, 0.72, 0.10), Color(0.14, 0.88, 0.28)]
	for li in range(3):
		var ly := 5.52 - float(li) * 0.32
		_add_part(st, lens, Vector3(-2.6, ly, 0.18), sig_cols[li], PI * 0.5)
		_add_part(st, lens, Vector3(-2.6, ly, -0.18), sig_cols[li], PI * 0.5)
		_add_part(st, lens, Vector3(0.0, 3.62 - float(li) * 0.32, 0.40), sig_cols[li], PI * 0.5)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.45
	st.set_material(mat); st.generate_normals()
	return st.commit()

func _h01(v: float) -> float:
	var q := sin(v * 12.9898) * 43758.5453
	return q - floor(q)
