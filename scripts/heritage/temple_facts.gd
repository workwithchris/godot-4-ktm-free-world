class_name TempleFacts
extends CanvasLayer
## Shows a crisp discovery card with historical facts when the player walks or
## drives near major Basantapur & Kathmandu Valley heritage monuments.

const MONUMENTS := [
	{"name": "Kasthamandap", "x": -1009.0, "z": 672.7, "r": 26.0,
		"fact": "Legend says it was built from the wood of a single sal tree and gave Kathmandu its name. Rebuilt after the 2015 earthquake."},
	{"name": "Maju Dega", "x": -965.6, "z": 637.1, "r": 24.0,
		"fact": "Its nine-stepped plinth is the square's favourite seat for watching the city go by. Built in 1690."},
	{"name": "Trailokya Mohan & Garuda", "x": -959.5, "z": 673.4, "r": 20.0,
		"fact": "A three-roofed temple to Vishnu, faced by a kneeling bronze Garuda statue across the steps."},
	{"name": "Shiva Parvati Temple", "x": -935.9, "z": 623.5, "r": 20.0,
		"fact": "Carved figures of Shiva and Parvati lean out of the upper window, watching the square below."},
	{"name": "Nau Talle · Basantapur Tower", "x": -856.0, "z": 675.9, "r": 24.0,
		"fact": "The nine-storey royal palace tower of Prithvi Narayan Shah rising four tiered roofs above Basantapur Square."},
	{"name": "Gaddi Baithak", "x": -910.2, "z": 663.9, "r": 28.0,
		"fact": "The white neoclassical reception hall added to Hanuman Dhoka in 1908, overlooking Durbar Square."},
	{"name": "Kumari Ghar", "x": -933.5, "z": 693.7, "r": 24.0,
		"fact": "Home of the Kumari, the living goddess, who may appear briefly at the carved upper courtyard window."},
	{"name": "Hanuman Dhoka Gate", "x": -849.0, "z": 606.7, "r": 18.0,
		"fact": "Hanuman, the monkey god draped in a red cloak, guards the gilded palace gate that gives Hanuman Dhoka its name."},
	{"name": "Jagan Nath Temple", "x": -864.1, "z": 597.6, "r": 18.0,
		"fact": "One of the oldest temples in the square, from the 16th century, with carved roof struts."},
	{"name": "Gopinath Temple", "x": -855.5, "z": 579.2, "r": 18.0,
		"fact": "A three-roofed Krishna temple raised on a three-metre stepped brick plinth with a ground-floor arcade."},
	{"name": "Indrapur Temple", "x": -867.6, "z": 577.0, "r": 16.0,
		"fact": "A two-roofed temple beside Kal Bhairav with plain tiled eaves and an open upper gallery."},
	{"name": "Kal Bhairav", "x": -877.4, "z": 587.9, "r": 18.0,
		"fact": "A fierce form of Shiva carved from a single stone. Legend says anyone who lies in front of him will die."},
	{"name": "Kageshwor Temple", "x": -844.2, "z": 560.0, "r": 18.0,
		"fact": "A Shiva temple whose top was rebuilt after the great 1934 earthquake in a white shikhara style unlike its neighbours."},
	{"name": "Taleju Temple", "x": -796.2, "z": 562.0, "r": 32.0,
		"fact": "The Malla kings' royal goddess. Her 12-terrace temple towers over the palace and opens only once a year during Dashain."},
	{"name": "Maru Ganesh · Ashok Binayak", "x": -988.5, "z": 646.7, "r": 16.0,
		"fact": "Ganesh, remover of obstacles, is greeted first: worshippers stop here at dawn with bells before visiting other shrines."},
	{"name": "Narayan Mandir", "x": -959.4, "z": 618.5, "r": 18.0,
		"fact": "A brick pagoda to Vishnu, preserver of the world, facing across Makhan toward Maju Dega."},
	{"name": "Akash Bhairav · Indrachowk", "x": -647.8, "z": 444.9, "r": 22.0,
		"fact": "Indrachowk's three-tiered temple to Akash Bhairav above the bustling textile and spice bazaar."},
	{"name": "Annapurna Ajima · Ason", "x": -372.1, "z": 293.2, "r": 24.0,
		"fact": "Goddess of grain and abundance at the six-way crossroads of Ason Tole's oldest spice market."},
	{"name": "Ranipokhari · Ghantaghar", "x": -86.5, "z": 243.7, "r": 52.0,
		"fact": "King Pratap Malla's 1670 sacred pond and island Balgopaleshwar shrine beside Tri-Chandra's 1894 clock tower."},
	{"name": "Dharahara & Sundhara", "x": -377.4, "z": 1039.2, "r": 45.0,
		"fact": "Kathmandu's landmark tower beside the historic sunken stone water spouts of Sundhara Hiti."},
	{"name": "Boudhanath Stupa", "x": 4533.4, "z": -1280.2, "r": 65.0,
		"fact": "One of the largest spherical stupas in the world, encircled by prayer wheels and monasteries along the kora."},
	{"name": "Swayambhunath Stupa", "x": -2523.9, "z": -548.8, "r": 50.0,
		"fact": "Ancient hilltop stupa overlooking the entire Kathmandu Valley, topped by gilded Buddha eyes and 13 spire rings."},
	{"name": "Pashupatinath Temple", "x": 3217.8, "z": -50.1, "r": 55.0,
		"fact": "Sacred golden-roofed Shiva temple complex beside the stone Arya Ghats on the banks of the Bagmati River."},
	{"name": "Krishna Mandir · Patan", "x": 906.7, "z": 4024.2, "r": 45.0,
		"fact": "Built in 1637 in carved Chobhar stone with 21 gilded pinnacles and multi-tiered cusped arcades."},
]

var _tracked: Node3D
var _panel: PanelContainer
var _title: Label
var _body: Label
var _current := ""

func _ready() -> void:
	layer = 5
	_panel = PanelContainer.new()
	_panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_panel.offset_left = 24.0
	_panel.offset_right = 416.0
	_panel.offset_top = 128.0
	_panel.offset_bottom = 228.0
	_panel.visible = false
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.07, 0.08, 0.84)
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 16; sb.content_margin_right = 16
	sb.content_margin_top = 12; sb.content_margin_bottom = 12
	_panel.add_theme_stylebox_override("panel", sb)
	add_child(_panel)

	var vb := VBoxContainer.new()
	_panel.add_child(vb)

	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 17)
	_title.add_theme_color_override("font_color", Color(0.98, 0.78, 0.34))
	vb.add_child(_title)

	_body = Label.new()
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.add_theme_font_size_override("font_size", 13)
	_body.add_theme_color_override("font_color", Color(0.93, 0.91, 0.87))
	vb.add_child(_body)

func set_tracked(node: Node3D) -> void:
	_tracked = node

func _process(_delta: float) -> void:
	if _panel:
		_panel.visible = false
	return
	if _tracked == null:
		return
	var p := _tracked.global_position
	var best_m: Variant = null
	var best_d2 := INF
	for m in MONUMENTS:
		var r: float = m["r"]
		var dx := p.x - float(m["x"])
		var dz := p.z - float(m["z"])
		var d2 := dx * dx + dz * dz
		if d2 <= r * r and d2 < best_d2:
			best_d2 = d2
			best_m = m
	if best_m != null:
		if _current != String(best_m["name"]):
			_current = String(best_m["name"])
			_title.text = _current
			_body.text = String(best_m["fact"])
		_panel.visible = true
	else:
		_current = ""
		_panel.visible = false
