class_name WeatherEffects
extends Node3D
## Dynamic camera-following 3D rain curtain and light atmospheric drizzle.

const DROP_COUNT := 650
const BOX_W := 42.0
const BOX_H := 22.0

var _rain_mmi: MultiMeshInstance3D
var _drops: Array = []
var _active := false

func _ready() -> void:
	name = "WeatherEffects"
	_build_rain()
	visible = false

func set_rain(enabled: bool) -> void:
	_active = enabled
	visible = enabled

func _build_rain() -> void:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.albedo_color = Color(0.76, 0.84, 0.90, 0.20)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.006, 0.72, 0.006)
	mesh.material = mat

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = DROP_COUNT

	var rng := RandomNumberGenerator.new()
	rng.seed = 2026
	for i in range(DROP_COUNT):
		var ox := rng.randf_range(-BOX_W * 0.5, BOX_W * 0.5)
		var oy := rng.randf_range(0.0, BOX_H)
		var oz := rng.randf_range(-BOX_W * 0.5, BOX_W * 0.5)
		if ox * ox + oz * oz < 12.25:
			ox += 4.5 if ox >= 0.0 else -4.5
		var spd := rng.randf_range(19.0, 27.0)
		_drops.append({"x": ox, "y": oy, "z": oz, "spd": spd})

	_rain_mmi = MultiMeshInstance3D.new()
	_rain_mmi.name = "RainCurtain"
	_rain_mmi.multimesh = mm
	_rain_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_rain_mmi)

func _process(delta: float) -> void:
	if not _active or _rain_mmi == null or _rain_mmi.multimesh == null:
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var center := cam.global_position
	var mm := _rain_mmi.multimesh
	var tilt := Basis(Vector3.FORWARD, 0.14)
	for i in range(_drops.size()):
		var d: Dictionary = _drops[i]
		var y: float = float(d["y"]) - float(d["spd"]) * delta
		if y < -2.0:
			y += BOX_H
		var x: float = float(d["x"]) + delta * 2.2
		if x > BOX_W * 0.5:
			x -= BOX_W
		d["x"] = x
		d["y"] = y
		var pos := Vector3(center.x + x, maxf(center.y - 4.0, 0.0) + y, center.z + float(d["z"]))
		mm.set_instance_transform(i, Transform3D(tilt, pos))
