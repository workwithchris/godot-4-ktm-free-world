class_name SeasonsController
extends Node3D
## Kathmandu seasonal atmosphere:
##   - autumn (Dashain/Tihar): 56 colorful kites (patang) dipping & swooping over rooftops
##   - spring: purple jacaranda blossom clusters on street & square trees
##   - monsoon: rain + wet surfaces + NPC umbrellas
##   - winter: crisp morning valley mist

enum Season { AUTUMN, SPRING, MONSOON, WINTER }

const KITE_COLOURS := [
	Color(0.84, 0.15, 0.24), Color(0.96, 0.64, 0.38), Color(0.16, 0.62, 0.56),
	Color(0.91, 0.77, 0.42), Color(0.15, 0.27, 0.33), Color(0.51, 0.22, 0.93),
	Color(1.00, 0.00, 0.43), Color(0.23, 0.53, 1.00), Color(1.00, 0.75, 0.04),
]

var current_season: Season = Season.AUTUMN
var _kites_mmi: MultiMeshInstance3D
var _tails_mmi: MultiMeshInstance3D
var _strings_mi: MeshInstance3D
var _strings_mesh: ImmediateMesh
var _blossom_mmi: MultiMeshInstance3D
var _kite_data: Array = []
var _time := 0.0
var _dusk := false
var _wet := false
var _anchor_center := Vector2(-916.0, 642.0)

func _ready() -> void:
	name = "SeasonsController"
	_build_kites()
	_build_jacaranda()
	_apply_season_visibility()

func set_anchor(center: Vector2) -> void:
	if _anchor_center.distance_to(center) < 180.0:
		return
	_anchor_center = center
	_reseed_kites()

func set_season(s: Season) -> void:
	current_season = s
	_apply_season_visibility()

func cycle_season() -> Season:
	current_season = ((int(current_season) + 1) % 4) as Season
	_apply_season_visibility()
	return current_season

func season_name() -> String:
	match current_season:
		Season.AUTUMN: return "Autumn (Dashain Kites)"
		Season.SPRING: return "Spring (Jacaranda)"
		Season.MONSOON: return "Monsoon (Rain)"
		Season.WINTER: return "Winter (Morning Mist)"
	return "Autumn"

func set_atmosphere(dusk: bool, wet: bool) -> void:
	_dusk = dusk
	_wet = wet
	_apply_season_visibility()

func _apply_season_visibility() -> void:
	var show_kites := current_season == Season.AUTUMN and not _dusk and not _wet
	if _kites_mmi: _kites_mmi.visible = show_kites
	if _tails_mmi: _tails_mmi.visible = show_kites
	if _strings_mi: _strings_mi.visible = show_kites
	if _blossom_mmi: _blossom_mmi.visible = (current_season == Season.SPRING)

func _build_kites() -> void:
	var kmesh := QuadMesh.new()
	kmesh.size = Vector2(1.0, 1.0)
	var kmat := StandardMaterial3D.new()
	kmat.vertex_color_use_as_albedo = true
	kmat.roughness = 0.8
	kmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	kmesh.material = kmat

	var tmesh := QuadMesh.new()
	tmesh.size = Vector2(0.14, 1.6)
	var tmat := StandardMaterial3D.new()
	tmat.vertex_color_use_as_albedo = true
	tmat.roughness = 0.9
	tmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	tmesh.material = tmat

	var count := 56
	var kmm := MultiMesh.new()
	kmm.transform_format = MultiMesh.TRANSFORM_3D
	kmm.use_colors = true
	kmm.mesh = kmesh
	kmm.instance_count = count

	var tmm := MultiMesh.new()
	tmm.transform_format = MultiMesh.TRANSFORM_3D
	tmm.use_colors = true
	tmm.mesh = tmesh
	tmm.instance_count = count

	for i in range(count):
		kmm.set_instance_color(i, KITE_COLOURS[i % KITE_COLOURS.size()])
		tmm.set_instance_color(i, KITE_COLOURS[(i + 3) % KITE_COLOURS.size()])

	_kites_mmi = MultiMeshInstance3D.new()
	_kites_mmi.name = "DashainKites"
	_kites_mmi.multimesh = kmm
	add_child(_kites_mmi)

	_tails_mmi = MultiMeshInstance3D.new()
	_tails_mmi.name = "DashainKiteTails"
	_tails_mmi.multimesh = tmm
	add_child(_tails_mmi)

	_strings_mesh = ImmediateMesh.new()
	var smat := StandardMaterial3D.new()
	smat.albedo_color = Color(0.85, 0.82, 0.77, 0.25)
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_strings_mi = MeshInstance3D.new()
	_strings_mi.name = "KiteStrings"
	_strings_mi.mesh = _strings_mesh
	_strings_mi.material_override = smat
	add_child(_strings_mi)

	_reseed_kites()

func _reseed_kites() -> void:
	_kite_data.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = 707
	for i in range(56):
		var a := rng.randf() * TAU
		var r := sqrt(40.0 * 40.0 + rng.randf() * (330.0 * 330.0 - 40.0 * 40.0))
		var x := _anchor_center.x + sin(a) * r
		var z := _anchor_center.y + cos(a) * r
		var y := 30.0 + rng.randf() * 58.0
		var lead := y * (0.6 + rng.randf() * 0.4)
		_kite_data.append({
			"x": x, "y": y, "z": z,
			"anchor": Vector3(x - lead * 0.8, 10.0 + rng.randf() * 6.0, z - lead * 0.6),
			"phase": rng.randf() * 10.0,
			"size": 2.0 + rng.randf() * 1.2,
		})

func _build_jacaranda() -> void:
	# Purple jacaranda blossom clusters clustered over Basantapur/central shade trees
	var sm := SphereMesh.new()
	sm.radius = 1.1; sm.height = 1.6; sm.radial_segments = 8; sm.rings = 5
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.92
	sm.material = mat

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = sm
	var spots := [
		Vector2(-945, 650), Vector2(-870, 610), Vector2(-650, 730),
		Vector2(-700, 690), Vector2(-50, 260), Vector2(-380, 1020),
		Vector2(-820, 560), Vector2(-760, 670), Vector2(-120, 320),
	]
	mm.instance_count = spots.size() * 6
	var rng := RandomNumberGenerator.new()
	rng.seed = 303
	var idx := 0
	for s in spots:
		for j in range(6):
			var pos := Vector3(s.x + rng.randf_range(-10.0, 10.0), rng.randf_range(7.0, 11.5), s.y + rng.randf_range(-10.0, 10.0))
			var sc := Vector3(rng.randf_range(1.4, 2.5), rng.randf_range(0.9, 1.4), rng.randf_range(1.4, 2.5))
			mm.set_instance_transform(idx, Transform3D(Basis().scaled(sc), pos))
			mm.set_instance_color(idx, Color(0.61 + rng.randf() * 0.1, 0.48 + rng.randf() * 0.08, 0.85))
			idx += 1

	_blossom_mmi = MultiMeshInstance3D.new()
	_blossom_mmi.name = "JacarandaBlossoms"
	_blossom_mmi.multimesh = mm
	add_child(_blossom_mmi)

func _process(delta: float) -> void:
	if not (_kites_mmi and _kites_mmi.visible):
		return
	_time += delta
	var kmm := _kites_mmi.multimesh
	var tmm := _tails_mmi.multimesh
	_strings_mesh.clear_surfaces()
	_strings_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	for i in range(_kite_data.size()):
		var k: Dictionary = _kite_data[i]
		var sway := sin(_time * 0.7 + k["phase"]) * 3.0
		var dip := sin(_time * 1.3 + k["phase"] * 2.0) * 2.0
		var pos := Vector3(k["x"] + sway, k["y"] + dip, k["z"] + cos(_time * 0.5 + k["phase"]) * 2.0)
		var anchor: Vector3 = k["anchor"]
		var dir := (anchor - pos).normalized()
		var basis := Basis.looking_at(dir, Vector3.UP) * Basis(Vector3.BACK, PI * 0.25 + sin(_time * 2.0 + k["phase"]) * 0.35)
		var sc: float = k["size"]
		kmm.set_instance_transform(i, Transform3D(basis.scaled(Vector3.ONE * sc), pos))
		var tpos := pos - dir * (sc * 0.85) - Vector3(0.0, sc * 0.4, 0.0)
		tmm.set_instance_transform(i, Transform3D(basis.scaled(Vector3.ONE * sc), tpos))
		_strings_mesh.surface_add_vertex(pos)
		_strings_mesh.surface_add_vertex(anchor)
	_strings_mesh.surface_end()
