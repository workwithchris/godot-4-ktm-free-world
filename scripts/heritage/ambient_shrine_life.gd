class_name AmbientShrineLife
extends Node3D
## Living cultural animation in Basantapur Durbar Square:
##   - Curling incense smoke rising from shrine altars
##   - Warm flickering butter lamps (diyo) & dusk point lights
##   - Animated Nepali devotees walking pradakshina circuits with swinging limbs

const SQUARE_CENTER := Vector2(-936.0, 648.0)

const INCENSE_SPOTS := [
	Vector2(-949.0, 650.0),   # Maju Dega plinth approach
	Vector2(-945.0, 639.0),   # Kal Bhairav shrine
	Vector2(-958.0, 643.0),   # Trailokya Mohan steps
	Vector2(-935.0, 633.0),   # Shiva Parvati front
	Vector2(-969.0, 667.0),   # Kasthamandap approach
]

const CIRCUITS := [
	{"cx": -953.0, "cz": 650.0, "r": 9.2, "count": 6},  # Maju Dega
	{"cx": -958.0, "cz": 643.0, "r": 8.5, "count": 5},  # Trailokya Mohan
	{"cx": -935.0, "cz": 633.0, "r": 7.5, "count": 5},  # Shiva Parvati
	{"cx": -921.0, "cz": 649.0, "r": 9.0, "count": 4},  # Gaddi / Square plaza
]

var _height_fn: Callable
var _tracked: Node3D
var _smoke_mmi: MultiMeshInstance3D
var _smoke_data: Array = []
var _diyo_mmi: MultiMeshInstance3D
var _diyo_spots: Array = []
var _diyo_lights: Array[OmniLight3D] = []
var _devotees: Array = []
var _time := 0.0
var _dusk := false

func setup(height_fn: Callable) -> void:
	name = "AmbientShrineLife"
	_height_fn = height_fn
	_build_incense()
	_build_diyo_lamps()
	_build_devotees()

func set_tracked(node: Node3D) -> void:
	_tracked = node

func set_dusk(enabled: bool) -> void:
	_dusk = enabled
	for l in _diyo_lights:
		if is_instance_valid(l):
			l.visible = enabled

func _build_incense() -> void:
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled;
void fragment() {
	float fres = pow(clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 1.8);
	ALBEDO = vec3(0.86, 0.87, 0.90);
	ALPHA = fres * 0.075;
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = sh

	var puff := SphereMesh.new()
	puff.radius = 0.14; puff.height = 0.22; puff.radial_segments = 10; puff.rings = 6
	puff.material = mat

	var puffs_per_spot := 7
	var total := INCENSE_SPOTS.size() * puffs_per_spot
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = puff
	mm.instance_count = total

	for si in range(INCENSE_SPOTS.size()):
		var p: Vector2 = INCENSE_SPOTS[si]
		var py: float = float(_height_fn.call(p.x, p.y)) if _height_fn.is_valid() else 0.0
		for pi in range(puffs_per_spot):
			_smoke_data.append({
				"base": Vector3(p.x, py + 0.55, p.y),
				"phase": float(pi) / float(puffs_per_spot) + float(si) * 0.21,
				"drift": 0.4 + float(si % 3) * 0.15,
			})

	_smoke_mmi = MultiMeshInstance3D.new()
	_smoke_mmi.name = "IncenseSmoke"
	_smoke_mmi.multimesh = mm
	_smoke_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_smoke_mmi)

func _build_diyo_lamps() -> void:
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = Color(1.0, 0.72, 0.22)
	fmat.emission_enabled = true
	fmat.emission = Color(1.0, 0.58, 0.16)
	fmat.emission_energy_multiplier = 2.6
	var flame := SphereMesh.new()
	flame.radius = 0.07; flame.height = 0.16; flame.radial_segments = 6; flame.rings = 4
	flame.material = fmat

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = flame
	var points: Array[Vector3] = []
	for sp in INCENSE_SPOTS:
		var sy: float = float(_height_fn.call(sp.x, sp.y)) if _height_fn.is_valid() else 0.0
		for k in range(3):
			points.append(Vector3(sp.x + (float(k) - 1.0) * 0.35, sy + 0.42, sp.y + 0.2))
		var light := OmniLight3D.new()
		light.light_color = Color(1.0, 0.64, 0.26)
		light.light_energy = 1.6
		light.omni_range = 10.0
		light.position = Vector3(sp.x, sy + 0.9, sp.y)
		light.visible = _dusk
		add_child(light)
		_diyo_lights.append(light)

	mm.instance_count = points.size()
	_diyo_spots = points
	_diyo_mmi = MultiMeshInstance3D.new()
	_diyo_mmi.name = "DiyoFlames"
	_diyo_mmi.multimesh = mm
	_diyo_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_diyo_mmi)

func _build_devotees() -> void:
	var outfits := [
		Color(0.56, 0.16, 0.18), Color(0.16, 0.34, 0.42),
		Color(0.68, 0.48, 0.16), Color(0.32, 0.24, 0.40),
		Color(0.76, 0.72, 0.64), Color(0.24, 0.36, 0.22),
	]
	var skins := [Color(0.68, 0.50, 0.36), Color(0.60, 0.43, 0.30), Color(0.74, 0.57, 0.42)]

	var leg_mesh := CylinderMesh.new()
	leg_mesh.top_radius = 0.072; leg_mesh.bottom_radius = 0.054; leg_mesh.height = 0.72; leg_mesh.radial_segments = 10
	var arm_mesh := CylinderMesh.new()
	arm_mesh.top_radius = 0.052; arm_mesh.bottom_radius = 0.040; arm_mesh.height = 0.46; arm_mesh.radial_segments = 10
	var torso_mesh := CylinderMesh.new()
	torso_mesh.top_radius = 0.18; torso_mesh.bottom_radius = 0.155; torso_mesh.height = 0.54; torso_mesh.radial_segments = 12
	var neck_mesh := CylinderMesh.new()
	neck_mesh.top_radius = 0.05; neck_mesh.bottom_radius = 0.06; neck_mesh.height = 0.09; neck_mesh.radial_segments = 8
	var head_mesh := SphereMesh.new()
	head_mesh.radius = 0.11; head_mesh.height = 0.24; head_mesh.radial_segments = 12; head_mesh.rings = 6
	var hair_mesh := SphereMesh.new()
	hair_mesh.radius = 0.117; hair_mesh.height = 0.16; hair_mesh.radial_segments = 10; hair_mesh.rings = 5
	var eye_mesh := SphereMesh.new()
	eye_mesh.radius = 0.014; eye_mesh.height = 0.028; eye_mesh.radial_segments = 6; eye_mesh.rings = 4
	var shoe_mesh := BoxMesh.new()
	shoe_mesh.size = Vector3(0.10, 0.055, 0.19)
	var topi_mesh := CylinderMesh.new()
	topi_mesh.top_radius = 0.095; topi_mesh.bottom_radius = 0.112; topi_mesh.height = 0.10; topi_mesh.radial_segments = 10
	var plate_mesh := CylinderMesh.new()
	plate_mesh.top_radius = 0.13; plate_mesh.bottom_radius = 0.10; plate_mesh.height = 0.035; plate_mesh.radial_segments = 10

	var hair_mat := StandardMaterial3D.new(); hair_mat.albedo_color = Color(0.10, 0.09, 0.08); hair_mat.roughness = 0.88
	var grey_mat := StandardMaterial3D.new(); grey_mat.albedo_color = Color(0.68, 0.68, 0.68); grey_mat.roughness = 0.88
	var eye_mat := StandardMaterial3D.new(); eye_mat.albedo_color = Color(0.08, 0.07, 0.07); eye_mat.roughness = 0.25
	var sole_mat := StandardMaterial3D.new(); sole_mat.albedo_color = Color(0.84, 0.82, 0.78); sole_mat.roughness = 0.85
	var topi_mat := StandardMaterial3D.new(); topi_mat.albedo_color = Color(0.68, 0.18, 0.22); topi_mat.roughness = 0.85
	var brass_mat := StandardMaterial3D.new(); brass_mat.albedo_color = Color(0.82, 0.64, 0.22); brass_mat.metallic = 0.70; brass_mat.roughness = 0.35

	var idx := 0
	for c in CIRCUITS:
		var count: int = int(c["count"])
		for i in range(count):
			var root := Node3D.new()
			root.name = "Devotee_%d" % idx
			var smat := StandardMaterial3D.new()
			smat.albedo_color = outfits[idx % outfits.size()]
			smat.roughness = 0.90
			var kmat := StandardMaterial3D.new()
			kmat.albedo_color = skins[idx % skins.size()]
			kmat.roughness = 0.80
			var pmat := StandardMaterial3D.new()
			pmat.albedo_color = Color(0.18, 0.20, 0.24)
			pmat.roughness = 0.90

			var torso := MeshInstance3D.new()
			torso.mesh = torso_mesh; torso.material_override = smat
			torso.position = Vector3(0, 1.06, 0); torso.scale = Vector3(1, 1, 0.68)
			root.add_child(torso)

			var neck := MeshInstance3D.new()
			neck.mesh = neck_mesh; neck.material_override = kmat
			neck.position = Vector3(0, 1.36, 0)
			root.add_child(neck)

			var head := MeshInstance3D.new()
			head.mesh = head_mesh; head.material_override = kmat
			head.position = Vector3(0, 1.49, 0)
			root.add_child(head)

			var hair := MeshInstance3D.new()
			hair.mesh = hair_mesh
			hair.material_override = grey_mat if (idx % 5 == 0) else hair_mat
			hair.position = Vector3(0, 0.055, -0.012)
			head.add_child(hair)
			for ex in [-0.040, 0.040]:
				var eye := MeshInstance3D.new()
				eye.mesh = eye_mesh; eye.material_override = eye_mat
				eye.position = Vector3(ex, 0.012, 0.10)
				head.add_child(eye)
			if idx % 3 == 0:
				var topi := MeshInstance3D.new()
				topi.mesh = topi_mesh; topi.material_override = topi_mat
				topi.position = Vector3(0, 0.145, 0)
				head.add_child(topi)

			var ll := Node3D.new(); ll.position = Vector3(-0.09, 0.78, 0)
			var llm := MeshInstance3D.new(); llm.mesh = leg_mesh; llm.material_override = pmat; llm.position = Vector3(0, -0.36, 0)
			var lls := MeshInstance3D.new(); lls.mesh = shoe_mesh; lls.material_override = sole_mat; lls.position = Vector3(0, -0.74, 0.03)
			ll.add_child(llm); ll.add_child(lls); root.add_child(ll)

			var lr := Node3D.new(); lr.position = Vector3(0.09, 0.78, 0)
			var lrm := MeshInstance3D.new(); lrm.mesh = leg_mesh; lrm.material_override = pmat; lrm.position = Vector3(0, -0.36, 0)
			var lrs := MeshInstance3D.new(); lrs.mesh = shoe_mesh; lrs.material_override = sole_mat; lrs.position = Vector3(0, -0.74, 0.03)
			lr.add_child(lrm); lr.add_child(lrs); root.add_child(lr)

			var al := Node3D.new(); al.position = Vector3(-0.21, 1.30, 0)
			var alm := MeshInstance3D.new(); alm.mesh = arm_mesh; alm.material_override = smat; alm.position = Vector3(0, -0.22, 0)
			al.add_child(alm); root.add_child(al)

			var ar := Node3D.new(); ar.position = Vector3(0.21, 1.30, 0)
			var arm := MeshInstance3D.new(); arm.mesh = arm_mesh; arm.material_override = smat; arm.position = Vector3(0, -0.22, 0)
			ar.add_child(arm)
			if idx % 3 == 1:
				var plate := MeshInstance3D.new()
				plate.mesh = plate_mesh; plate.material_override = brass_mat
				plate.position = Vector3(0, -0.46, 0.12)
				ar.add_child(plate)
			root.add_child(ar)

			add_child(root)
			_devotees.append({
				"node": root, "ll": ll, "lr": lr, "al": al, "ar": ar,
				"cx": float(c["cx"]), "cz": float(c["cz"]),
				"r": float(c["r"]) + float(i % 2) * 0.65,
				"angle": float(i) / float(count) * TAU + 1.15,
				"speed": randf_range(0.85, 1.25),
				"phase": float(i) * 1.3,
			})
			idx += 1

func _process(delta: float) -> void:
	_time += delta
	if _tracked:
		var tp := Vector2(_tracked.global_position.x, _tracked.global_position.z)
		var near := tp.distance_to(SQUARE_CENTER) < 260.0
		visible = near
		if not near:
			return

	# Animate incense smoke rising
	if _smoke_mmi and _smoke_mmi.multimesh:
		var mm := _smoke_mmi.multimesh
		for i in range(_smoke_data.size()):
			var d: Dictionary = _smoke_data[i]
			var age := fmod(float(d["phase"]) + _time * 0.24, 1.0)
			var base: Vector3 = d["base"]
			var drift: float = float(d["drift"])
			var pos := base + Vector3(sin(_time * 1.4 + float(i)) * 0.16 + age * drift * 0.4, age * 3.8, cos(_time * 1.1 + float(i)) * 0.14)
			var sc := (0.35 + age * 1.45) * sin(age * PI)
			mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * sc), pos))

	# Flicker diyo flames
	if _diyo_mmi and _diyo_mmi.multimesh:
		var dmm := _diyo_mmi.multimesh
		for i in range(_diyo_spots.size()):
			var p: Vector3 = _diyo_spots[i]
			var fl := 0.8 + 0.35 * sin(_time * 13.0 + float(i) * 2.1)
			dmm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3(fl, fl * 1.2, fl)), p))

	# Move devotees smoothly along pradakshina paths
	for d in _devotees:
		var r: float = float(d["r"])
		var ang: float = float(d["angle"]) + (float(d["speed"]) / r) * delta
		d["angle"] = ang
		var px: float = float(d["cx"]) + cos(ang) * r
		var pz: float = float(d["cz"]) + sin(ang) * r
		var py: float = float(_height_fn.call(px, pz)) if _height_fn.is_valid() else 0.0
		var node: Node3D = d["node"]
		node.position = Vector3(px, py, pz)
		# Face tangent direction (-sin, cos)
		node.rotation.y = atan2(-sin(ang), cos(ang)) + PI
		var ph: float = float(d["phase"]) + delta * float(d["speed"]) * 5.2
		d["phase"] = ph
		var sw := sin(ph) * 0.42
		(d["ll"] as Node3D).rotation.x = sw
		(d["lr"] as Node3D).rotation.x = -sw
		(d["al"] as Node3D).rotation.x = -sw * 0.7
		(d["ar"] as Node3D).rotation.x = sw * 0.7
