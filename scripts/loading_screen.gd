extends Control
## Streams scenes/kathmandu.tscn in on a background thread and maps real
## progress across three phases:
##   0% - 70%:  threaded PackedScene load
##   70% - 85%: instantiating & building initial terrain/chunks
##   85% - 100%: 12-frame GPU shader warmup behind the loading overlay

const TARGET_SCENE := "res://scenes/kathmandu.tscn"
const TIPS := [
	"Tip: Press Tab or / anytime to search 5,000+ real Kathmandu landmarks.",
	"Tip: Press E near your car to hop out and explore narrow Thamel alleys on foot.",
	"Tip: Press F6 to switch between Golden Day and Dusk lighting with lit windows.",
	"Tip: Press F7 to toggle rain-slicked wet roads across the Valley.",
	"Tip: Press Esc to open the full-screen Valley map and pause menu.",
	"Tip: Press R anytime to reset your car upright onto the nearest road.",
]

@onready var _status: Label = %StatusLabel
@onready var _bar: ProgressBar = %ProgressBar
@onready var _percent: Label = %PercentLabel
@onready var _tip: Label = %TipLabel
@onready var _pulse_dot: ColorRect = %PulseDot
@onready var _background: TextureRect = %Background
@onready var _fade_overlay: ColorRect = %FadeOverlay

var _target_progress := 0.0
var _display_progress := 0.0
var _tip_index := 0
var _tip_timer := 0.0
var _ambient_time := 0.0

func _ready() -> void:
	_status.text = "Loading map data..."
	_tip.text = TIPS[0]
	_percent.text = "0%"
	_bar.value = 0.0

	# Fade in smoothly from the main menu transition.
	var fade_in := create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	fade_in.tween_property(_fade_overlay, "color:a", 0.0, 0.3)

	# Let the label/bar actually paint before the load call takes over the thread.
	await get_tree().process_frame
	await get_tree().process_frame

	var err := ResourceLoader.load_threaded_request(TARGET_SCENE)
	if err != OK:
		_status.text = "Failed to load (error %d)" % err
		return

	while true:
		var progress: Array = []
		var status := ResourceLoader.load_threaded_get_status(TARGET_SCENE, progress)
		match status:
			ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				_target_progress = progress[0] * 70.0
				await get_tree().process_frame
			ResourceLoader.THREAD_LOAD_LOADED:
				break
			_:
				_status.text = "Failed to load (status %d)" % status
				return

	_target_progress = 72.0
	_status.text = "Generating streets, buildings and traffic..."
	await get_tree().process_frame
	await get_tree().process_frame

	# Build the world now and let it render a few frames *behind* this loading
	# UI. Adding it runs the heavy terrain/starting-chunk generation, and the
	# frames after that give the GPU time to compile the building/road/etc.
	# shader pipelines.
	var packed: PackedScene = ResourceLoader.load_threaded_get(TARGET_SCENE)
	var world := packed.instantiate()
	get_tree().root.add_child(world)
	var overlays: Array[CanvasLayer] = [world.get_node("HUD"), world.get_node("Navigation"), world.get_node("Minimap")]
	for overlay in overlays:
		overlay.hide()

	_target_progress = 85.0
	_display_progress = maxf(_display_progress, 85.0)
	_bar.value = _display_progress
	_percent.text = "%d%%" % int(round(_display_progress))
	_status.text = "Warming up shaders..."

	for i in range(12):
		_target_progress = 85.0 + ((i + 1) / 12.0) * 15.0
		await get_tree().process_frame

	_display_progress = 100.0
	_bar.value = 100.0
	_percent.text = "100%"

	# Smoothly fade the loading screen out to reveal the live Kathmandu world.
	var fade_out := create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	fade_out.tween_property(self, "modulate:a", 0.0, 0.3)
	await fade_out.finished

	# Promote the world to the active scene and drop the loading screen.
	get_tree().current_scene = world
	for overlay in overlays:
		overlay.show()
	queue_free()

func _process(delta: float) -> void:
	_ambient_time += delta
	_pulse_dot.modulate.a = 0.45 + 0.55 * abs(sin(_ambient_time * 3.0))
	_background.position = Vector2(
		sin(_ambient_time * 0.18) * 8.0 - 20.0,
		cos(_ambient_time * 0.14) * 5.0 - 12.0
	)

	if _display_progress < _target_progress:
		_display_progress = move_toward(_display_progress, _target_progress, delta * 120.0)
		_bar.value = _display_progress
		_percent.text = "%d%%" % int(round(_display_progress))

	_tip_timer += delta
	if _tip_timer >= 3.5:
		_tip_timer = 0.0
		_tip_index = (_tip_index + 1) % TIPS.size()
		_tip.text = TIPS[_tip_index]
