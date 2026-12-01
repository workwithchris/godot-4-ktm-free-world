class_name ValleySkyController
extends Node3D
## 360-degree Kathmandu Valley hill ring (Shivapuri, Nagarkot, Phulchowki,
## Chandragiri, Nagarjun), northern snow-capped Himalayas, drifting cloud
## banks, and dusk/night starfield following the camera horizon.

const RIM_RADIUS := 1550.0
const HIMAL_RADIUS := 1700.0

var _rim: MeshInstance3D
var _himal: MeshInstance3D
var _rim_mat: ShaderMaterial
var _himal_mat: ShaderMaterial
var _clouds_mmi: MultiMeshInstance3D
var _cloud_mat: StandardMaterial3D
var _stars_mmi: MultiMeshInstance3D
var _star_mat: StandardMaterial3D
var _cloud_data: Array = []
var _time := 0.0

func _ready() -> void:
	name = "ValleySkyController"
	_build_rims()
	_build_clouds()
	_build_stars()
	set_atmosphere(false, false, 0)

func set_atmosphere(dusk: bool, wet: bool, season_idx: int) -> void:
	var horizon := Color(0.84, 0.55, 0.42) if dusk else (Color(0.64, 0.70, 0.75) if wet else Color(0.80, 0.85, 0.89))
	var hill_col := Color(0.16, 0.17, 0.24) if dusk else (Color(0.24, 0.30, 0.36) if wet else Color(0.26, 0.34, 0.42))
	var snow_col := Color(1.00, 0.76, 0.62) if dusk else (Color(0.76, 0.80, 0.85) if wet else Color(0.96, 0.97, 0.99))
	var haze := 0.54 if wet else (0.46 if season_idx == 3 else 0.22)
	var himal_vis := 0.28 if wet else (0.72 if season_idx == 3 else 1.0)

	if _rim_mat:
		_rim_mat.set_shader_parameter("horizon_col", horizon)
		_rim_mat.set_shader_parameter("body_col", hill_col)
		_rim_mat.set_shader_parameter("haze", haze)
		_rim_mat.set_shader_parameter("vis", 1.0)
	if _himal_mat:
		_himal_mat.set_shader_parameter("horizon_col", horizon)
		_himal_mat.set_shader_parameter("body_col", snow_col)
		_himal_mat.set_shader_parameter("haze", haze * 0.7)
		_himal_mat.set_shader_parameter("vis", himal_vis)
	if _cloud_mat:
		_cloud_mat.albedo_color = Color(0.92, 0.66, 0.56, 0.30) if dusk else (Color(0.60, 0.65, 0.70, 0.48) if wet else Color(0.98, 0.97, 0.95, 0.24))
	if _stars_mmi:
		_stars_mmi.visible = dusk

func _process(delta: float) -> void:
	_time += delta
	var cam := get_viewport().get_camera_3d()
	if cam:
		global_position = Vector3(cam.global_position.x, cam.global_position.y * 0.25, cam.global_position.z)
		# Keep the background silhouettes behind streamed buildings and hills.
		var rim_scale := cam.far * 0.88 / HIMAL_RADIUS
		var eye_offset := cam.global_position.y - global_position.y
		_rim.position.y = eye_offset
		_himal.position.y = eye_offset
		_rim.scale = Vector3.ONE * rim_scale
		_himal.scale = Vector3.ONE * rim_scale

	if _clouds_mmi and _clouds_mmi.multimesh:
		var mm := _clouds_mmi.multimesh
		for i in range(_cloud_data.size()):
			var c: Dictionary = _cloud_data[i]
			var az: float = float(c["az"]) + _time * float(c["speed"])
			var dist: float = float(c["dist"])
			var y: float = float(c["y"])
			var sc: Vector3 = c["scale"]
			var pos := Vector3(sin(az) * dist, y, -cos(az) * dist)
			var b := Basis(Vector3.UP, -az).scaled(sc)
			mm.set_instance_transform(i, Transform3D(b, pos))

func _bump(az: float, centre: float, width: float, height: float) -> float:
	var d := fmod(az - centre + 540.0, 360.0) - 180.0
	return height * exp(-(d * d) / (2.0 * width * width))

func _rim_elevation(az: float) -> float:
	var ridge := 1.6 + 0.38 * sin(deg_to_rad(az * 3.0)) + 0.24 * sin(deg_to_rad(az * 7.3) + 1.2) + 0.14 * sin(deg_to_rad(az * 17.1) + 0.4)
	return maxf(ridge,
		ridge * 0.4
		+ _bump(az, 2.0, 24.0, 4.4)
		+ _bump(az, 75.0, 16.0, 2.8)
		+ _bump(az, 158.0, 18.0, 4.1)
		+ _bump(az, 245.0, 26.0, 3.7)
		+ _bump(az, 303.0, 13.0, 3.2))

func _tri(x: float) -> float:
	return 1.0 - 2.0 * absf(x - floorf(x) - 0.5)

func _himal_elevation(az: float) -> float:
	var d := fmod(az + 540.0, 360.0) - 180.0
	if absf(d) > 84.0:
		return 0.0
	var fade := cos((d / 84.0) * (PI * 0.5))
	var teeth := pow(_tri(d / 23.0), 2.0) * 1.6 + _tri(d / 9.7 + 0.3) * 0.72 + _tri(d / 3.1 + 0.7) * 0.32
	return (5.4 + teeth * 2.55 * fade) * (1.0 - smoothstep(62.0, 84.0, absf(d)))

func _build_band_mesh(radius: float, segments: int, is_himal: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(segments):
		var az0 := float(i) / float(segments) * 360.0
		var az1 := float(i + 1) / float(segments) * 360.0
		var e0 := deg_to_rad(_himal_elevation(az0) if is_himal else _rim_elevation(az0))
		var e1 := deg_to_rad(_himal_elevation(az1) if is_himal else _rim_elevation(az1))
		var x0 := sin(deg_to_rad(az0)) * radius
		var z0 := -cos(deg_to_rad(az0)) * radius
		var x1 := sin(deg_to_rad(az1)) * radius
		var z1 := -cos(deg_to_rad(az1)) * radius
		var yb := -radius * 0.08
		var y0 := tan(e0) * radius
		var y1 := tan(e1) * radius
		var b0 := Vector3(x0, yb, z0)
		var b1 := Vector3(x1, yb, z1)
		var t0 := Vector3(x0, y0, z0)
		var t1 := Vector3(x1, y1, z1)
		st.set_uv(Vector2(float(i) / float(segments), 0.0)); st.add_vertex(b0)
		st.set_uv(Vector2(float(i + 1) / float(segments), 0.0)); st.add_vertex(b1)
		st.set_uv(Vector2(float(i) / float(segments), 1.0)); st.add_vertex(t0)

		st.set_uv(Vector2(float(i) / float(segments), 1.0)); st.add_vertex(t0)
		st.set_uv(Vector2(float(i + 1) / float(segments), 0.0)); st.add_vertex(b1)
		st.set_uv(Vector2(float(i + 1) / float(segments), 1.0)); st.add_vertex(t1)
	return st.commit()

func _make_rim_shader(is_snow: bool) -> ShaderMaterial:
	var sh := Shader.new()
	var snow_line := "vec3 rock = mix(body_col * 0.42, body_col, smoothstep(0.64, 0.94, UV.y));" if is_snow else "vec3 rock = body_col;"
	var min_clear := "0.42" if is_snow else "0.24"
	var max_clear := "0.94" if is_snow else "0.78"
	sh.code = """shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;
uniform vec3 horizon_col : source_color = vec3(0.80, 0.85, 0.89);
uniform vec3 body_col : source_color = vec3(0.26, 0.34, 0.42);
uniform float haze = 0.16;
uniform float vis = 1.0;
void fragment() {
	float clear_f = mix(%s, %s, smoothstep(0.0, 1.0, UV.y)) * (1.0 - haze);
	%s
	vec3 col = mix(horizon_col, rock, clear_f);
	ALBEDO = mix(horizon_col, col, vis);
}
""" % [min_clear, max_clear, snow_line]
	var m := ShaderMaterial.new()
	m.shader = sh
	return m

func _build_rims() -> void:
	_himal_mat = _make_rim_shader(true)
	_himal = MeshInstance3D.new()
	_himal.name = "HimalayasRim"
	_himal.mesh = _build_band_mesh(HIMAL_RADIUS, 720, true)
	_himal.material_override = _himal_mat
	_himal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_himal)

	_rim_mat = _make_rim_shader(false)
	_rim = MeshInstance3D.new()
	_rim.name = "ValleyHillsRim"
	_rim.mesh = _build_band_mesh(RIM_RADIUS, 540, false)
	_rim.material_override = _rim_mat
	_rim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_rim)

func _build_clouds() -> void:
	_cloud_mat = StandardMaterial3D.new()
	_cloud_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_cloud_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_cloud_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_cloud_mat.albedo_color = Color(0.98, 0.97, 0.95, 0.58)
	_cloud_mat.disable_fog = true

	var puff := SphereMesh.new()
	puff.radius = 1.0; puff.height = 0.72; puff.radial_segments = 10; puff.rings = 5
	puff.material = _cloud_mat

	var rng := RandomNumberGenerator.new()
	rng.seed = 9912
	var bank_count := 16
	var puffs_per_bank := 5
	var total := bank_count * puffs_per_bank
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = puff
	mm.instance_count = total

	for bi in range(bank_count):
		var baz := float(bi) / float(bank_count) * TAU + rng.randf_range(-0.15, 0.15)
		var bdist := rng.randf_range(1050.0, 1480.0)
		var by := rng.randf_range(380.0, 560.0)
		var spd := rng.randf_range(0.0025, 0.0055)
		for pi in range(puffs_per_bank):
			_cloud_data.append({
				"az": baz + rng.randf_range(-0.08, 0.08),
				"dist": bdist + rng.randf_range(-40.0, 40.0),
				"y": by + rng.randf_range(-10.0, 14.0),
				"speed": spd,
				"scale": Vector3(rng.randf_range(65.0, 135.0), rng.randf_range(18.0, 34.0), rng.randf_range(40.0, 75.0)),
			})

	_clouds_mmi = MultiMeshInstance3D.new()
	_clouds_mmi.name = "ValleyClouds"
	_clouds_mmi.multimesh = mm
	_clouds_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_clouds_mmi)

func _build_stars() -> void:
	_star_mat = StandardMaterial3D.new()
	_star_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_star_mat.albedo_color = Color(0.90, 0.94, 1.0, 1.0)
	_star_mat.emission_enabled = true
	_star_mat.emission = Color(0.85, 0.92, 1.0)
	_star_mat.emission_energy_multiplier = 1.4
	_star_mat.disable_fog = true

	var star_mesh := SphereMesh.new()
	star_mesh.radius = 1.6; star_mesh.height = 3.2; star_mesh.radial_segments = 4; star_mesh.rings = 3
	star_mesh.material = _star_mat

	var count := 220
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = star_mesh
	mm.instance_count = count
	var rng := RandomNumberGenerator.new()
	rng.seed = 4040
	for i in range(count):
		var up := rng.randf_range(0.14, 0.96)
		var r := sqrt(maxf(0.0, 1.0 - up * up))
		var ang := float(i) * 2.399963
		var dist := 1520.0
		var pos := Vector3(cos(ang) * r * dist, up * dist, sin(ang) * r * dist)
		var sc := rng.randf_range(0.55, 1.35)
		mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * sc), pos))

	_stars_mmi = MultiMeshInstance3D.new()
	_stars_mmi.name = "NightStars"
	_stars_mmi.multimesh = mm
	_stars_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_stars_mmi.visible = false
	add_child(_stars_mmi)
