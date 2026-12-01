extends CanvasLayer

const INK := Color(0.075, 0.09, 0.10, 0.94)
const PAPER := Color(0.99, 0.94, 0.85)
const BRASS := Color(0.95, 0.74, 0.47)
const MUTED := Color(0.77, 0.74, 0.69)
const DISPLAY := preload("res://assets/fonts/din_condensed_bold.ttf")
const UI := preload("res://assets/fonts/din_alternate_bold.ttf")

const DISTRICTS := [
	{"name": "BASANTAPUR", "pos": Vector2(-916.0, 642.0), "r": 220.0},
	{"name": "BISHAL BAZAAR", "pos": Vector2(-686.3, 707.2), "r": 200.0},
	{"name": "DHARAHARA & SUNDAHARA", "pos": Vector2(-407.2, 1045.4), "r": 260.0},
	{"name": "THAMEL", "pos": Vector2(-500.0, -400.0), "r": 480.0},
	{"name": "LAZIMPAT", "pos": Vector2(431.2, -1402.2), "r": 550.0},
	{"name": "SWAYAMBHUNATH", "pos": Vector2(-2523.9, -548.8), "r": 550.0},
	{"name": "PASHUPATINATH", "pos": Vector2(3217.8, -50.1), "r": 600.0},
	{"name": "BOUDHANATH", "pos": Vector2(4533.4, -1280.2), "r": 600.0},
	{"name": "PATAN DURBAR", "pos": Vector2(906.7, 4024.2), "r": 650.0},
]

var _district: Label
var _conditions: Label
var _guide: PanelContainer
var _chapter: Label
var _stop: Label
var _detail: Label
var _controls: Label
var _location_card: PanelContainer
var _controls_card: PanelContainer
var _prompt_card: PanelContainer
var _prompt: Label
var _layout: Control
var _hud_compact := false

static func panel_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = INK
	style.border_color = Color(0.95, 0.74, 0.47, 0.32)
	style.set_border_width_all(1)
	style.set_corner_radius_all(5)
	style.content_margin_left = 14
	style.content_margin_right = 14
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	return style

func _ready() -> void:
	_layout = Control.new()
	_layout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_layout)
	_layout.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_location_card = _card(Control.PRESET_TOP_LEFT)
	_location_card.position = Vector2(24, 24)
	var header := _column(_location_card)
	_label(header, "KATHMANDU VALLEY   /   NEPAL", 13, BRASS, UI)
	_district = _label(header, "BASANTAPUR", 35, PAPER, DISPLAY)
	_conditions = _label(header, "", 14, MUTED, UI)

	_guide = _card(Control.PRESET_BOTTOM_LEFT)
	_guide.visible = false
	_guide.offset_left = 24
	_guide.offset_right = 24
	_guide.offset_top = -24
	_guide.offset_bottom = -24
	_guide.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var guide := _column(_guide)
	guide.custom_minimum_size.x = 250
	_chapter = _label(guide, "", 13, BRASS, UI)
	_stop = _label(guide, "", 30, PAPER, DISPLAY)
	_detail = _label(guide, "", 15, MUTED, UI)
	_label(guide, "Follow the gold diamond on the map    •    F9  Toggle", 12, MUTED, UI)

	_prompt_card = _card(Control.PRESET_CENTER_BOTTOM)
	_prompt_card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_prompt_card.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_prompt_card.offset_top = -24
	_prompt_card.offset_bottom = -24
	_prompt = _label(_prompt_card, "", 17, PAPER, UI)
	_prompt_card.hide()

	_controls_card = _card(Control.PRESET_CENTER_BOTTOM)
	_controls_card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_controls_card.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_controls_card.offset_top = -24
	_controls_card.offset_bottom = -24
	_controls = _label(_controls_card, "", 13, MUTED, UI)

func toggle_compact() -> void:
	_hud_compact = not _hud_compact
	if _location_card:
		_location_card.visible = not _hud_compact
	if _controls_card:
		_controls_card.visible = not _hud_compact

func _district_for(pos_2d: Vector2) -> String:
	for d in DISTRICTS:
		var center: Vector2 = d["pos"]
		var r: float = float(d["r"])
		if pos_2d.distance_squared_to(center) <= r * r:
			return String(d["name"])
	if pos_2d.length() < 1800.0:
		return "CENTRAL KATHMANDU"
	return "KATHMANDU VALLEY"

func update_session(pos_2d: Vector2, driving: bool, kmh: int, time_label: String, wet: bool, prompt: String) -> void:
	_district.text = _district_for(pos_2d)
	var mode := "%d KM/H" % kmh if driving else "ON FOOT"
	_conditions.text = "%s   /   %s   /   %s" % [mode, time_label, "MONSOON" if wet else "CLEAR"]
	_controls.text = "WASD Drive  B Horn  R Reset  E Exit" if driving else "WASD Walk  SHIFT Sprint  WHEEL Zoom"
	_controls.text += "  •  / Search  F6 Time  F7 Rain  F10 Season  H HUD  P Photo  ESC Menu"
	_prompt.text = prompt
	_prompt_card.visible = not prompt.is_empty()
	if _controls_card and not _hud_compact:
		_controls_card.visible = prompt.is_empty()

func update_walk(enabled: bool, step: int, total: int, stop: String, detail: String) -> void:
	_guide.visible = enabled and not _hud_compact
	_chapter.text = "DURBAR WALK   /   %02d OF %02d" % [mini(step + 1, total), total]
	_stop.text = stop
	_detail.text = detail

func _card(preset: Control.LayoutPreset) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", panel_style())
	_layout.add_child(panel)
	panel.set_anchors_and_offsets_preset(preset)
	return panel

func _column(parent: Control) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 3)
	parent.add_child(column)
	return column

func _label(parent: Control, text: String, font_size: int, color: Color, font: Font) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_color_override("font_color", color)
	label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", font_size)
	parent.add_child(label)
	return label
