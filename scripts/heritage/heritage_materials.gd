class_name HeritageMaterials
## PBR materials for Basantapur heritage architecture using CC0 Poly Haven
## scans (brick, plaster, stone paving) and procedural clay roof tiles,
## carved Sal timber, gilded copper, and Kal Bhairav surface detail.

var clay_tile: StandardMaterial3D
var green_tile: StandardMaterial3D
var newar_brick: StandardMaterial3D
var plaza_brick: StandardMaterial3D
var plaster: StandardMaterial3D
var carved_wood: StandardMaterial3D
var dark_eave_wood: StandardMaterial3D
var shutter: StandardMaterial3D
var stone: StandardMaterial3D
var gold: StandardMaterial3D
var valance: StandardMaterial3D
var dark_shrine: StandardMaterial3D
var kal_bhairav_mat: StandardMaterial3D
var water_pond: StandardMaterial3D
var glass_skylight: StandardMaterial3D
var bronze: StandardMaterial3D
var clock_dial: StandardMaterial3D
var steel: StandardMaterial3D
var silver_pole: StandardMaterial3D
var lion_stone: StandardMaterial3D
var ochre: StandardMaterial3D
var canopy_leaf: StandardMaterial3D
var grass_ground: StandardMaterial3D
var pigeon_mat: StandardMaterial3D
var crowd_mat: StandardMaterial3D
var lamp_glass: StandardMaterial3D
var light_pool: StandardMaterial3D
var buddha_eyes: StandardMaterial3D
var shiva_parvati_peach: StandardMaterial3D
var shiva_parvati_facade: StandardMaterial3D
var gilded_copper: StandardMaterial3D
var palace_teal: StandardMaterial3D
var vermilion: StandardMaterial3D
var flag_mats: Array[StandardMaterial3D] = []
var stall_awnings: Array[StandardMaterial3D] = []

func _init() -> void:
	var tile_tex := _clay_tile_texture()
	var wood_tex := _wood_texture()
	clay_tile = StandardMaterial3D.new()
	clay_tile.albedo_texture = tile_tex
	clay_tile.albedo_color = Color(0.56, 0.41, 0.33)
	clay_tile.roughness = 0.90
	clay_tile.uv1_triplanar = true
	clay_tile.uv1_scale = Vector3(0.45, 0.45, 0.45)
	clay_tile.cull_mode = BaseMaterial3D.CULL_DISABLED

	green_tile = StandardMaterial3D.new()
	green_tile.albedo_texture = tile_tex
	green_tile.albedo_color = Color(0.37, 0.51, 0.36)
	green_tile.roughness = 0.72
	green_tile.metallic = 0.10
	green_tile.uv1_triplanar = true
	green_tile.uv1_scale = Vector3(0.45, 0.45, 0.45)
	green_tile.cull_mode = BaseMaterial3D.CULL_DISABLED

	# Traditional Dachi Appa terracotta fired brick (Malla palaces, Kumari Ghar, temples)
	newar_brick = _pbr_mat(
		"res://assets/textures/wall-diff.jpg",
		"res://assets/textures/wall-normal.jpg",
		"res://assets/textures/wall-rough.jpg",
		Color(0.76, 0.45, 0.36), 0.93, Vector3(0.32, 0.32, 0.32))

	# Weathered grey-buff rectangular stone flagstones matching Kathmandu Durbar Square
	plaza_brick = _pbr_mat(
		"",
		"res://assets/textures/paving-normal.jpg",
		"res://assets/textures/paving-rough.jpg",
		Color(0.96, 0.93, 0.88), 0.94, Vector3(0.28, 0.28, 0.28))
	plaza_brick.albedo_texture = _stone_flagstone_texture()

	# Crisp warm off-white limestone stucco for Gaddi Baithak & Nasal Chowk (keeps white in shadows)
	plaster = _pbr_mat(
		"",
		"res://assets/textures/plaster-normal.jpg",
		"res://assets/textures/plaster-rough.jpg",
		Color(0.91, 0.89, 0.85), 0.88, Vector3(0.26, 0.26, 0.26))
	plaster.normal_scale = 0.22

	shiva_parvati_facade = StandardMaterial3D.new()
	shiva_parvati_facade.albedo_color = Color(0.92, 0.50, 0.34)
	shiva_parvati_facade.roughness = 0.88
	shiva_parvati_facade.cull_mode = BaseMaterial3D.CULL_DISABLED

	carved_wood = StandardMaterial3D.new()
	carved_wood.albedo_texture = wood_tex
	carved_wood.albedo_color = Color(0.18, 0.12, 0.085)
	carved_wood.roughness = 0.88
	carved_wood.cull_mode = BaseMaterial3D.CULL_DISABLED

	dark_eave_wood = StandardMaterial3D.new()
	dark_eave_wood.albedo_texture = wood_tex
	dark_eave_wood.albedo_color = Color(0.10, 0.068, 0.048)
	dark_eave_wood.roughness = 0.92
	dark_eave_wood.cull_mode = BaseMaterial3D.CULL_DISABLED

	shutter = StandardMaterial3D.new()
	shutter.albedo_texture = wood_tex
	shutter.albedo_color = Color(0.17, 0.24, 0.22)
	shutter.roughness = 0.88
	shutter.cull_mode = BaseMaterial3D.CULL_DISABLED

	stone = StandardMaterial3D.new()
	stone.albedo_color = Color(0.58, 0.55, 0.50)
	stone.roughness = 0.94
	stone.cull_mode = BaseMaterial3D.CULL_DISABLED

	gold = StandardMaterial3D.new()
	gold.albedo_color = Color(0.86, 0.67, 0.24)
	gold.metallic = 0.85
	gold.roughness = 0.28

	valance = StandardMaterial3D.new()
	valance.albedo_color = Color(0.46, 0.085, 0.085)
	valance.roughness = 0.88
	valance.cull_mode = BaseMaterial3D.CULL_DISABLED

	dark_shrine = StandardMaterial3D.new()
	dark_shrine.albedo_color = Color(0.16, 0.18, 0.18)
	dark_shrine.roughness = 0.90

	kal_bhairav_mat = StandardMaterial3D.new()
	var kb_tex := _load_tex("res://assets/textures/kal-bhairav-surface.jpg")
	if kb_tex:
		kal_bhairav_mat.albedo_texture = kb_tex
	kal_bhairav_mat.roughness = 0.88

	water_pond = StandardMaterial3D.new()
	water_pond.albedo_color = Color(0.11, 0.40, 0.31)
	water_pond.roughness = 0.16
	water_pond.metallic = 0.12
	water_pond.cull_mode = BaseMaterial3D.CULL_DISABLED

	glass_skylight = StandardMaterial3D.new()
	glass_skylight.albedo_color = Color(0.38, 0.49, 0.50, 0.85)
	glass_skylight.roughness = 0.22
	glass_skylight.metallic = 0.32
	glass_skylight.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass_skylight.cull_mode = BaseMaterial3D.CULL_DISABLED

	bronze = StandardMaterial3D.new()
	bronze.albedo_color = Color(0.28, 0.30, 0.22)
	bronze.metallic = 0.62
	bronze.roughness = 0.72

	clock_dial = StandardMaterial3D.new()
	clock_dial.albedo_texture = _clock_dial_texture()
	clock_dial.roughness = 0.75

	steel = StandardMaterial3D.new()
	steel.albedo_color = Color(0.36, 0.40, 0.40)
	steel.metallic = 0.30
	steel.roughness = 0.62

	silver_pole = StandardMaterial3D.new()
	silver_pole.albedo_color = Color(0.70, 0.72, 0.74)
	silver_pole.metallic = 0.75
	silver_pole.roughness = 0.34

	lion_stone = StandardMaterial3D.new()
	lion_stone.albedo_color = Color(0.74, 0.71, 0.66)
	lion_stone.roughness = 0.86

	ochre = StandardMaterial3D.new()
	ochre.albedo_color = Color(0.73, 0.65, 0.42)
	ochre.roughness = 0.88

	canopy_leaf = StandardMaterial3D.new()
	canopy_leaf.vertex_color_use_as_albedo = true
	canopy_leaf.roughness = 0.96

	grass_ground = StandardMaterial3D.new()
	grass_ground.albedo_color = Color(0.42, 0.47, 0.33)
	grass_ground.roughness = 1.0
	grass_ground.cull_mode = BaseMaterial3D.CULL_DISABLED

	pigeon_mat = StandardMaterial3D.new()
	pigeon_mat.vertex_color_use_as_albedo = true
	pigeon_mat.albedo_color = Color(0.39, 0.42, 0.45)
	pigeon_mat.roughness = 0.85

	crowd_mat = StandardMaterial3D.new()
	crowd_mat.vertex_color_use_as_albedo = true
	crowd_mat.albedo_color = Color(1, 1, 1)
	crowd_mat.roughness = 0.92

	lamp_glass = StandardMaterial3D.new()
	lamp_glass.albedo_color = Color(0.86, 0.73, 0.46)
	lamp_glass.emission = Color(1.0, 0.66, 0.30)
	lamp_glass.emission_energy = 0.0
	lamp_glass.roughness = 0.35

	light_pool = StandardMaterial3D.new()
	light_pool.albedo_texture = _radial_texture()
	light_pool.albedo_color = Color(1.0, 0.70, 0.38, 0.0)
	light_pool.emission = Color(1.0, 0.66, 0.32)
	light_pool.emission_energy = 0.0
	light_pool.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	light_pool.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	light_pool.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	light_pool.cull_mode = BaseMaterial3D.CULL_DISABLED

	buddha_eyes = StandardMaterial3D.new()
	buddha_eyes.albedo_texture = _buddha_eyes_texture()
	buddha_eyes.roughness = 0.80

	shiva_parvati_peach = _pbr_mat(
		"res://assets/textures/plaster-diff.jpg",
		"res://assets/textures/plaster-normal.jpg",
		"res://assets/textures/plaster-rough.jpg",
		Color(1.85, 0.92, 0.62), 0.90, Vector3(0.28, 0.28, 0.28))

	gilded_copper = StandardMaterial3D.new()
	gilded_copper.albedo_color = Color(0.76, 0.58, 0.25)
	gilded_copper.metallic = 0.52
	gilded_copper.roughness = 0.46
	gilded_copper.cull_mode = BaseMaterial3D.CULL_DISABLED

	palace_teal = StandardMaterial3D.new()
	palace_teal.albedo_color = Color(0.24, 0.40, 0.44)
	palace_teal.roughness = 0.86
	palace_teal.cull_mode = BaseMaterial3D.CULL_DISABLED

	vermilion = StandardMaterial3D.new()
	vermilion.albedo_color = Color(0.68, 0.19, 0.13)
	vermilion.roughness = 0.88
	vermilion.cull_mode = BaseMaterial3D.CULL_DISABLED

	for fc in [Color(0.16, 0.36, 0.68), Color(0.92, 0.91, 0.87), Color(0.76, 0.20, 0.16), Color(0.20, 0.52, 0.28), Color(0.86, 0.68, 0.18)]:
		var fm := StandardMaterial3D.new()
		fm.albedo_color = fc
		fm.roughness = 0.90
		fm.cull_mode = BaseMaterial3D.CULL_DISABLED
		flag_mats.append(fm)

	for col in [Color(0.75, 0.24, 0.18), Color(0.18, 0.40, 0.62), Color(0.80, 0.58, 0.20), Color(0.22, 0.48, 0.32)]:
		var m := StandardMaterial3D.new()
		m.albedo_color = col
		m.roughness = 0.90
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		stall_awnings.append(m)

func set_dusk(enabled: bool) -> void:
	lamp_glass.emission_energy = 2.6 if enabled else 0.0
	light_pool.emission_energy = 1.4 if enabled else 0.0
	light_pool.albedo_color.a = 0.55 if enabled else 0.0

func set_wet(enabled: bool) -> void:
	clay_tile.roughness = 0.35 if enabled else 0.90
	green_tile.roughness = 0.32 if enabled else 0.72
	plaza_brick.roughness = 0.28 if enabled else 0.94
	newar_brick.roughness = 0.55 if enabled else 0.93

func _load_tex(res_path: String) -> Texture2D:
	if ResourceLoader.exists(res_path):
		var res := ResourceLoader.load(res_path) as Texture2D
		if res:
			return res
	var abs_path := ProjectSettings.globalize_path(res_path)
	var img := Image.load_from_file(abs_path)
	if img == null or img.is_empty():
		return null
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

func _pbr_mat(diff_path: String, norm_path: String, rough_path: String, tint: Color, rough: float, uv_scale: Vector3) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	m.roughness = rough
	m.uv1_triplanar = true
	m.uv1_scale = uv_scale
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	var diff := _load_tex(diff_path) if not diff_path.is_empty() else null
	var norm := _load_tex(norm_path) if not norm_path.is_empty() else null
	var rgh := _load_tex(rough_path) if not rough_path.is_empty() else null
	if diff:
		m.albedo_texture = diff
	if norm:
		m.normal_enabled = true
		m.normal_texture = norm
		m.normal_scale = 0.55
	if rgh:
		m.roughness_texture = rgh
	return m

func _clay_tile_texture() -> ImageTexture:
	var s := 128
	var img := Image.create_empty(s, s, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 307
	var cols := 8
	var rows := 8
	var cw := s / cols
	var rh := s / rows
	img.fill(Color(0.28, 0.24, 0.20))
	for row in range(rows):
		for col in range(cols):
			var shade := rng.randf_range(-0.06, 0.08)
			var base := Color(0.64 + shade, 0.51 + shade, 0.40 + shade)
			var x0 := col * cw
			var y0 := row * rh
			for y in range(y0 + 1, y0 + rh - 1):
				for x in range(x0 + 1, x0 + cw - 1):
					var t := float(x - x0) / float(cw)
					var arch := sin(t * PI) * 0.12
					var lip := 0.08 if y == y0 + rh - 2 else 0.0
					img.set_pixel(x, y, Color(base.r + arch + lip, base.g + arch + lip, base.b + arch + lip))
	return ImageTexture.create_from_image(img)

func _radial_texture() -> ImageTexture:
	var s := 128
	var img := Image.create_empty(s, s, false, Image.FORMAT_RGBA8)
	var c := float(s) * 0.5
	for y in range(s):
		for x in range(s):
			var d := Vector2(float(x) - c, float(y) - c).length() / c
			var a := pow(clampf(1.0 - d, 0.0, 1.0), 2.2)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	return ImageTexture.create_from_image(img)

func _wood_texture() -> ImageTexture:
	var s := 128
	var img := Image.create_empty(s, s, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 918
	for x in range(s):
		var base := rng.randf_range(0.70, 1.0)
		for y in range(s):
			var wave := sin(float(y) * 0.13 + float(x) * 0.34) * 0.035
			var v := clampf(base + wave + rng.randf_range(-0.025, 0.025), 0.0, 1.0)
			img.set_pixel(x, y, Color(v, v * 0.98, v * 0.94))
	return ImageTexture.create_from_image(img)

func _clock_dial_texture() -> ImageTexture:
	var s := 128
	var img := Image.create_empty(s, s, false, Image.FORMAT_RGB8)
	img.fill(Color(0.91, 0.89, 0.84))
	var c := s * 0.5
	for y in range(s):
		for x in range(s):
			var dx := float(x) - c
			var dy := float(y) - c
			var r := sqrt(dx * dx + dy * dy)
			if absf(r - 56.0) < 2.2:
				img.set_pixel(x, y, Color(0.15, 0.22, 0.26))
			elif absf(r - 45.0) < 3.0:
				var ang := atan2(dy, dx)
				if absf(sin(ang * 6.0)) > 0.94:
					img.set_pixel(x, y, Color(0.15, 0.22, 0.26))
	for t in range(36):
		var hx := int(c + float(t) * 0.8)
		var hy := int(c - float(t) * 0.55)
		for ox in [-1, 0, 1]:
			img.set_pixel(clampi(hx + ox, 0, s - 1), clampi(hy, 0, s - 1), Color(0.22, 0.38, 0.57))
		var mx := int(c - float(t) * 0.4)
		var my := int(c - float(t) * 0.9)
		for ox in [-1, 0, 1]:
			img.set_pixel(clampi(mx + ox, 0, s - 1), clampi(my, 0, s - 1), Color(0.22, 0.38, 0.57))
	return ImageTexture.create_from_image(img)

func _buddha_eyes_texture() -> ImageTexture:
	var w := 128; var h := 64
	var img := Image.create_empty(w, h, false, Image.FORMAT_RGB8)
	img.fill(Color(0.86, 0.70, 0.30))
	var navy := Color(0.08, 0.21, 0.31)
	var eye_white := Color(0.94, 0.93, 0.88)
	var red := Color(0.65, 0.24, 0.18)
	# Two eyes + central urna + curled nose
	for ex in [34, 94]:
		for y in range(20, 36):
			for x in range(ex - 16, ex + 17):
				var dx := float(x - ex) / 16.0
				var dy := float(y - 28) / 7.0
				if dx * dx + dy * dy <= 1.0:
					img.set_pixel(x, y, eye_white if absf(dx) > 0.25 else navy)
		for x in range(ex - 18, ex + 19):
			var arch_y := 16 + int(pow(float(x - ex) / 18.0, 2.0) * 5.0)
			img.set_pixel(x, arch_y, navy)
			img.set_pixel(x, arch_y + 1, navy)
	for y in range(18, 25):
		for x in range(61, 68):
			img.set_pixel(x, y, red)
	for y in range(36, 54):
		img.set_pixel(64, y, navy)
		img.set_pixel(65, y, navy)
	return ImageTexture.create_from_image(img)

func _stone_flagstone_texture() -> ImageTexture:
	var s := 256
	var img := Image.create_empty(s, s, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 2770
	var rows := 8
	var rh := s / rows
	img.fill(Color(0.32, 0.30, 0.28))
	for row in range(rows):
		var y0 := row * rh
		var cols := 4 if row % 2 == 0 else 5
		var cw := s / cols
		var shift := (row % 2) * (cw / 2)
		for col in range(-1, cols + 1):
			var shade := rng.randf_range(-0.07, 0.08)
			var warm := rng.randf_range(-0.02, 0.03)
			var col_stone := Color(0.58 + shade + warm, 0.55 + shade + warm * 0.5, 0.50 + shade)
			var x0 := col * cw + shift
			for y in range(y0 + 1, y0 + rh - 1):
				for x in range(maxi(0, x0 + 1), mini(s, x0 + cw - 1)):
					var n := rng.randf_range(-0.025, 0.025)
					img.set_pixel(x, y, Color(col_stone.r + n, col_stone.g + n, col_stone.b + n))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)
