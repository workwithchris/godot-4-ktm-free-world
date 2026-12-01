extends Control
## Title screen: Play drops into the loading screen, Launch Options configures
## starting area/mode/atmosphere, and Quit exits the app.

const LOADING_SCENE := "res://scenes/loading_screen.tscn"

@onready var _play_button: Button = %PlayButton
@onready var _options_button: Button = %OptionsButton
@onready var _quit_button: Button = %QuitButton
@onready var _options_panel: PanelContainer = %OptionsPanel
@onready var _spawn_button: Button = %SpawnButton
@onready var _mode_button: Button = %ModeButton
@onready var _time_button: Button = %TimeButton
@onready var _weather_button: Button = %WeatherButton
@onready var _fullscreen_button: Button = %FullscreenButton
@onready var _options_close_button: Button = %OptionsCloseButton
@onready var _hero_block: VBoxContainer = %HeroBlock
@onready var _content_margin: MarginContainer = %ContentMargin
@onready var _background: TextureRect = %Background
@onready var _fade_overlay: ColorRect = %FadeOverlay

var _ambient_time := 0.0
var _transitioning := false

func _ready() -> void:
	_play_button.pressed.connect(_on_play_pressed)
	_options_button.pressed.connect(_toggle_options)
	_quit_button.pressed.connect(_on_quit_pressed)
	_options_close_button.pressed.connect(_close_options)

	_spawn_button.pressed.connect(_on_spawn_toggled)
	_mode_button.pressed.connect(_on_mode_toggled)
	_time_button.pressed.connect(_on_time_toggled)
	_weather_button.pressed.connect(_on_weather_toggled)
	_fullscreen_button.pressed.connect(_on_fullscreen_toggled)

	for btn in [_play_button, _options_button, _quit_button]:
		btn.mouse_entered.connect(_on_button_hover.bind(btn, true))
		btn.mouse_exited.connect(_on_button_hover.bind(btn, false))

	_sync_option_labels()
	_play_button.grab_focus()
	_play_entrance_animation()

func _process(delta: float) -> void:
	_ambient_time += delta
	_background.position = Vector2(
		sin(_ambient_time * 0.2) * 10.0 - 24.0,
		cos(_ambient_time * 0.15) * 6.0 - 16.0
	)

func _play_entrance_animation() -> void:
	_content_margin.modulate.a = 0.0
	_hero_block.modulate.a = 0.0
	var tween := create_tween().set_parallel(true).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tween.tween_property(_content_margin, "modulate:a", 1.0, 0.45)
	tween.tween_property(_hero_block, "modulate:a", 1.0, 0.6).set_delay(0.08)

func _on_button_hover(btn: Button, hovered: bool) -> void:
	var target_scale := Vector2(1.025, 1.025) if hovered else Vector2.ONE
	var tween := create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tween.tween_property(btn, "scale", target_scale, 0.12)

func _toggle_options() -> void:
	if _options_panel.visible:
		_close_options()
	else:
		_options_panel.visible = true
		_options_panel.modulate.a = 0.0
		var tween := create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		tween.tween_property(_options_panel, "modulate:a", 1.0, 0.18)
		_spawn_button.grab_focus()

func _close_options() -> void:
	_options_panel.visible = false
	_options_button.grab_focus()

func _on_spawn_toggled() -> void:
	GameSettings.spawn_location = "basantapur" if GameSettings.spawn_location == "default" else "default"
	_sync_option_labels()

func _on_mode_toggled() -> void:
	GameSettings.start_in_car = not GameSettings.start_in_car
	_sync_option_labels()

func _on_time_toggled() -> void:
	GameSettings.start_dusk = not GameSettings.start_dusk
	_sync_option_labels()

func _on_weather_toggled() -> void:
	GameSettings.start_wet = not GameSettings.start_wet
	_sync_option_labels()

func _on_fullscreen_toggled() -> void:
	GameSettings.toggle_fullscreen()
	_sync_option_labels()

func _sync_option_labels() -> void:
	_spawn_button.text = "BASANTAPUR SQ" if GameSettings.spawn_location == "basantapur" else "CENTRAL KATHMANDU"
	_mode_button.text = "IN CAR" if GameSettings.start_in_car else "ON FOOT"
	_time_button.text = "DUSK + LIT WINDOWS" if GameSettings.start_dusk else "GOLDEN DAY"
	_weather_button.text = "WET REFLECTIONS" if GameSettings.start_wet else "DRY ASPHALT"
	_fullscreen_button.text = "FULLSCREEN" if GameSettings.is_fullscreen() else "WINDOWED"

func _on_play_pressed() -> void:
	if _transitioning:
		return
	_transitioning = true
	_play_button.disabled = true
	_options_button.disabled = true
	_quit_button.disabled = true
	var tween := create_tween().set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tween.tween_property(_fade_overlay, "color:a", 1.0, 0.25)
	await tween.finished
	get_tree().change_scene_to_file(LOADING_SCENE)

func _on_quit_pressed() -> void:
	get_tree().quit()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		if _options_panel.visible:
			_close_options()
		else:
			get_tree().quit()
