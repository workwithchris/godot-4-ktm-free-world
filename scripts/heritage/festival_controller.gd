class_name FestivalController
extends Node3D
## Basantapur Durbar Square festival overlays (one active at a time):
##   - HOLI (Fagu Purnima): Chir bamboo pole with multi-tiered cloth strips,
##     white-clad festival crowd stained with abir powder, and drifting powder bursts.
##   - INDRA_JATRA: Tall ceremonial Yosin (Linga) pole, festival banners & festive flags.

enum Festival { NONE, HOLI, INDRA_JATRA }

const HOLI_COLOURS := [
	Color(0.93, 0.23, 0.53), Color(0.77, 0.09, 0.42), Color(0.97, 0.77, 0.12),
	Color(0.18, 0.68, 0.32), Color(0.17, 0.44, 0.88), Color(0.96, 0.48, 0.13),
	Color(0.55, 0.25, 0.75),
]

var active_festival: Festival = Festival.NONE
var _holi_group: Node3D
var _indra_group: Node3D
var _powder_mmi: MultiMeshInstance3D
var _powder_data: Array = []
var _time := 0.0
var _height_fn: Callable

func setup(height_fn: Callable) -> void:
	name = "FestivalController"
	_height_fn = height_fn
	_build_holi()
	_build_indra_jatra()
	_sync_visibility()

func set_festival(f: Festival) -> void:
	active_festival = f
	_sync_visibility()

func festival_name() -> String:
	match active_festival:
		Festival.HOLI: return "Holi (Fagu Purnima)"
		Festival.INDRA_JATRA: return "Indra Jatra"
	return "None"

func _sync_visibility() -> void:
	if _holi_group: _holi_group.visible = (active_festival == Festival.HOLI)
	if _indra_group: _indra_group.visible = (active_festival == Festival.INDRA_JATRA)

func _build_holi() -> void:
	_holi_group = Node3D.new()
	_holi_group.name = "HoliFestival"
	add_child(_holi_group)

	# Chir pole in Basantapur Square
	var cx := -915.0; var cz := 655.0
	var cy: float = float(_height_fn.call(cx, cz)) if _height_fn.is_valid() else 0.0
	var pole_mat := StandardMaterial3D.new()
	pole_mat.albedo_color = Color(0.76, 0.64, 0.38)
	pole_mat.roughness = 0.88
	var pole := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 0.12; pm.bottom_radius = 0.18; pm.height = 12.0; pm.material = pole_mat
	pole.mesh = pm; pole.position = Vector3(cx, cy + 6.0, cz)
	_holi_group.add_child(pole)

	# Three colorful cloth rings (Chir) on the pole
	for tier in range(3):
		var ty := cy + 7.5 + float(tier) * 1.4
		var r := 1.4 - float(tier) * 0.25
		for j in range(10):
			var a := float(j) * TAU / 10.0
			var strip := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(0.28, 0.9, 0.1)
			var sm := StandardMaterial3D.new()
			sm.albedo_color = HOLI_COLOURS[(tier * 3 + j) % HOLI_COLOURS.size()]
			sm.roughness = 0.85
			bm.material = sm
			strip.mesh = bm
			strip.position = Vector3(cx + cos(a) * r * 0.5, ty, cz + sin(a) * r * 0.5)
			strip.rotation.y = -a
			_holi_group.add_child(strip)

	# White-clad + stained Holi crowd around the square
	var cmesh := CapsuleMesh.new()
	cmesh.radius = 0.22; cmesh.height = 1.65
	var cmat := StandardMaterial3D.new()
	cmat.vertex_color_use_as_albedo = true
	cmat.roughness = 0.9
	cmesh.material = cmat

	var crowd_mm := MultiMesh.new()
	crowd_mm.transform_format = MultiMesh.TRANSFORM_3D
	crowd_mm.use_colors = true
	crowd_mm.mesh = cmesh
	var n_people := 64
	crowd_mm.instance_count = n_people
	var rng := RandomNumberGenerator.new()
	rng.seed = 2081
	for i in range(n_people):
		var r := sqrt(3.5 * 3.5 + rng.randf() * (22.0 * 22.0 - 3.5 * 3.5))
		var a := float(i) * 2.399963
		var px := cx + cos(a) * r
		var pz := cz + sin(a) * r
		var py: float = (float(_height_fn.call(px, pz)) if _height_fn.is_valid() else cy) + 0.85
		crowd_mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, rng.randf() * TAU), Vector3(px, py, pz)))
		var white := Color(0.95, 0.93, 0.90)
		var stain: Color = HOLI_COLOURS[i % HOLI_COLOURS.size()]
		crowd_mm.set_instance_color(i, white.lerp(stain, rng.randf_range(0.25, 0.72)))
	var cmmi := MultiMeshInstance3D.new()
	cmmi.name = "HoliCrowd"
	cmmi.multimesh = crowd_mm
	_holi_group.add_child(cmmi)

	# Floating colored abir powder bursts
	var pmesh := SphereMesh.new()
	pmesh.radius = 0.55; pmesh.height = 1.1; pmesh.radial_segments = 6; pmesh.rings = 4
	var pmat := StandardMaterial3D.new()
	pmat.vertex_color_use_as_albedo = true
	pmat.roughness = 1.0
	pmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pmat.albedo_color = Color(1, 1, 1, 0.58)
	pmesh.material = pmat

	var pmm := MultiMesh.new()
	pmm.transform_format = MultiMesh.TRANSFORM_3D
	pmm.use_colors = true
	pmm.mesh = pmesh
	var pcount := 90
	pmm.instance_count = pcount
	for i in range(pcount):
		var a := rng.randf() * TAU
		var rr := rng.randf_range(2.0, 20.0)
		var px := cx + cos(a) * rr
		var pz := cz + sin(a) * rr
		var py: float = (float(_height_fn.call(px, pz)) if _height_fn.is_valid() else cy) + 1.5
		_powder_data.append({"base": Vector3(px, py, pz), "phase": rng.randf() * TAU, "speed": rng.randf_range(0.8, 1.8)})
		pmm.set_instance_color(i, HOLI_COLOURS[i % HOLI_COLOURS.size()])
		pmm.set_instance_transform(i, Transform3D(Basis(), Vector3(px, py, pz)))
	_powder_mmi = MultiMeshInstance3D.new()
	_powder_mmi.name = "HoliPowder"
	_powder_mmi.multimesh = pmm
	_holi_group.add_child(_powder_mmi)

func _build_indra_jatra() -> void:
	_indra_group = Node3D.new()
	_indra_group.name = "IndraJatraFestival"
	add_child(_indra_group)

	# Ceremonial Yosin (Linga) pole in front of Hanuman Dhoka / Kal Bhairav
	var cx := -892.0; var cz := 604.0
	var cy: float = float(_height_fn.call(cx, cz)) if _height_fn.is_valid() else 0.0
	var wood_mat := StandardMaterial3D.new(); wood_mat.albedo_color = Color(0.45, 0.28, 0.16); wood_mat.roughness = 0.85
	var pole := MeshInstance3D.new()
	var pm := CylinderMesh.new(); pm.top_radius = 0.16; pm.bottom_radius = 0.28; pm.height = 18.0; pm.material = wood_mat
	pole.mesh = pm; pole.position = Vector3(cx, cy + 9.0, cz)
	_indra_group.add_child(pole)

	var banner_mat := StandardMaterial3D.new()
	banner_mat.albedo_color = Color(0.82, 0.18, 0.15)
	banner_mat.roughness = 0.85
	banner_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var banner := MeshInstance3D.new()
	var bm := BoxMesh.new(); bm.size = Vector3(1.1, 7.5, 0.08); bm.material = banner_mat
	banner.mesh = bm; banner.position = Vector3(cx + 0.7, cy + 13.5, cz)
	_indra_group.add_child(banner)

	# Festival garland lines across the square
	var flag_cols := [Color(0.88, 0.18, 0.14), Color(0.95, 0.76, 0.18), Color(0.18, 0.48, 0.78)]
	for i in range(18):
		var t := float(i) / 17.0
		var fx := lerpf(-945.0, -885.0, t)
		var fz := lerpf(650.0, 604.0, t)
		var fy: float = (float(_height_fn.call(fx, fz)) if _height_fn.is_valid() else cy) + 8.5 - sin(t * PI) * 1.4
		var fm := StandardMaterial3D.new(); fm.albedo_color = flag_cols[i % flag_cols.size()]
		var fmesh := BoxMesh.new(); fmesh.size = Vector3(0.6, 0.8, 0.06); fmesh.material = fm
		var fi := MeshInstance3D.new(); fi.mesh = fmesh; fi.position = Vector3(fx, fy, fz)
		_indra_group.add_child(fi)

func _process(delta: float) -> void:
	if active_festival != Festival.HOLI or _powder_mmi == null or not _holi_group.visible:
		return
	_time += delta
	var mm := _powder_mmi.multimesh
	for i in range(_powder_data.size()):
		var d: Dictionary = _powder_data[i]
		var cyc := fmod(_time * float(d["speed"]) + float(d["phase"]), 2.8)
		var lift := cyc * 1.9
		var sc := 0.45 + cyc * 0.85
		var pos: Vector3 = d["base"] + Vector3(sin(_time + float(d["phase"])) * 0.7, lift, cos(_time * 0.8 + float(d["phase"])) * 0.7)
		mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * sc), pos))
