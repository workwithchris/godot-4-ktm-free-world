class_name SoundscapeController
extends Node
## Living Kathmandu audio atmosphere synthesized in memory + Basantapur field mix:
##   - Wind air & distance-weighted Basantapur Durbar Square ambience
##   - Monsoon / Rain patter loop smoothly crossfaded
##   - Harmonic bronze temple bells near the 5 Valley hubs
##   - Distant Kathmandu dual-tone traffic horns + manual player car horn (B)

const HUB_CENTERS := [
	Vector2(-916.0, 642.0),    # Basantapur
	Vector2(2260.0, -780.0),   # Boudhanath
	Vector2(-1900.0, -830.0),  # Swayambhu
	Vector2(1800.0, 560.0),    # Pashupatinath
	Vector2(1060.0, 2940.0),   # Patan
]

var _wind_player: AudioStreamPlayer
var _rain_player: AudioStreamPlayer
var _square_player: AudioStreamPlayer
var _bell_player: AudioStreamPlayer
var _horn_player: AudioStreamPlayer
var _horn_stream: AudioStreamWAV

var _tracked: Node3D
var _wet := false
var _dusk := false
var _bell_timer := 3.5
var _horn_timer := 6.0
var _muted := false

func _ready() -> void:
	name = "SoundscapeController"
	_init_players()

func set_tracked(node: Node3D) -> void:
	_tracked = node

func set_atmosphere(dusk: bool, wet: bool) -> void:
	_dusk = dusk
	_wet = wet

func toggle_mute() -> bool:
	_muted = not _muted
	AudioServer.set_bus_mute(0, _muted)
	return _muted

func is_muted() -> bool:
	return _muted

func play_horn() -> void:
	if _horn_player and _horn_stream and not _muted:
		_horn_player.pitch_scale = randf_range(0.95, 1.06)
		_horn_player.volume_db = -8.0
		_horn_player.play()

func _process(delta: float) -> void:
	if _tracked == null or _muted:
		return
	var pos2 := Vector2(_tracked.global_position.x, _tracked.global_position.z)

	# Smoothly blend rain loop volume
	if _rain_player:
		var target_rain_db := -11.0 if _wet else -70.0
		_rain_player.volume_db = lerpf(_rain_player.volume_db, target_rain_db, clampf(delta * 2.5, 0.0, 1.0))

	# Smoothly blend wind air & Basantapur field ambience based on square proximity & dusk calm
	if _wind_player:
		var target_wind_db := -14.0 if _wet else (-20.0 if _dusk else -17.5)
		_wind_player.volume_db = lerpf(_wind_player.volume_db, target_wind_db, clampf(delta * 1.5, 0.0, 1.0))
	if _square_player:
		var dist_sq := pos2.distance_to(HUB_CENTERS[0])
		var falloff := 1.0 / (1.0 + pow(dist_sq / 110.0, 2.0))
		var time_gain := 0.55 if _dusk else 1.0
		var level := clampf(falloff * time_gain, 0.001, 1.0)
		var target_sq_db := linear_to_db(level * 0.48)
		_square_player.volume_db = lerpf(_square_player.volume_db, target_sq_db, clampf(delta * 2.0, 0.0, 1.0))

	# Ambient temple bells near any Valley heritage hub
	_bell_timer -= delta
	if _bell_timer <= 0.0:
		_bell_timer = randf_range(6.5, 14.0)
		var min_d := 1e9
		for hc in HUB_CENTERS:
			min_d = minf(min_d, pos2.distance_to(hc))
		if min_d < 340.0 and _bell_player:
			var atten := 1.0 / (1.0 + pow(min_d / 120.0, 2.0))
			_bell_player.pitch_scale = randf_range(0.86, 1.18)
			_bell_player.volume_db = linear_to_db(maxf(0.02, atten * 0.24))
			_bell_player.play()

	# Distant street horns outside quiet inner temple plazas
	_horn_timer -= delta
	if _horn_timer <= 0.0:
		_horn_timer = randf_range(5.0, 12.0)
		var dist_core := pos2.distance_to(HUB_CENTERS[0])
		if dist_core > 45.0 and _horn_player and not _horn_player.playing:
			_horn_player.pitch_scale = randf_range(0.88, 1.16)
			_horn_player.volume_db = randf_range(-26.0, -19.0)
			_horn_player.play()

func _init_players() -> void:
	_wind_player = AudioStreamPlayer.new()
	_wind_player.stream = _make_noise_loop(3.2, true, 0.055)
	_wind_player.volume_db = -18.0
	_wind_player.autoplay = true
	add_child(_wind_player)

	_rain_player = AudioStreamPlayer.new()
	_rain_player.stream = _make_noise_loop(2.5, false, 0.28)
	_rain_player.volume_db = -70.0
	_rain_player.autoplay = true
	add_child(_rain_player)

	const SQ_PATH := "res://assets/audio/basantapur-square.mp3"
	if ResourceLoader.exists(SQ_PATH):
		var s := load(SQ_PATH) as AudioStream
		if s:
			_square_player = AudioStreamPlayer.new()
			_square_player.stream = s
			_square_player.volume_db = -14.0
			_square_player.autoplay = true
			add_child(_square_player)

	_bell_player = AudioStreamPlayer.new()
	_bell_player.stream = _make_temple_bell(3.0, 560.0)
	_bell_player.volume_db = -18.0
	add_child(_bell_player)

	_horn_stream = _make_kathmandu_horn()
	_horn_player = AudioStreamPlayer.new()
	_horn_player.stream = _horn_stream
	_horn_player.volume_db = -20.0
	add_child(_horn_player)

func _make_noise_loop(seconds: float, brown: bool, amp: float) -> AudioStreamWAV:
	var rate := 22050
	var count := int(seconds * float(rate))
	var data := PackedByteArray()
	data.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7711 if brown else 8822
	var acc := 0.0
	var hp_prev := 0.0
	for i in range(count):
		var w := rng.randf_range(-1.0, 1.0)
		var v := 0.0
		if brown:
			acc = (acc + 0.025 * w) / 1.025
			v = clampf(acc * 3.4 * amp, -0.95, 0.95)
		else:
			#Crisper patter for rain
			var lp := w - hp_prev * 0.55
			hp_prev = w
			v = clampf(lp * amp, -0.95, 0.95)
		var sample := int(round(v * 32767.0))
		data.encode_s16(i * 2, sample)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.data = data
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = count
	return wav

func _make_temple_bell(seconds: float, base_hz: float) -> AudioStreamWAV:
	var rate := 22050
	var count := int(seconds * float(rate))
	var data := PackedByteArray()
	data.resize(count * 2)
	var partials := [1.0, 2.0, 2.76, 4.07, 5.4]
	for i in range(count):
		var t := float(i) / float(rate)
		var attack := minf(1.0, t / 0.012)
		var sum := 0.0
		for pi in range(partials.size()):
			var ratio: float = partials[pi]
			var decay := exp(-t * (1.2 + float(pi) * 0.75))
			sum += sin(TAU * base_hz * ratio * t) * (1.0 / (1.0 + float(pi) * 0.65)) * decay
		var sample := int(round(clampf(sum * attack * 0.36, -0.95, 0.95) * 32767.0))
		data.encode_s16(i * 2, sample)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.data = data
	return wav

func _make_kathmandu_horn() -> AudioStreamWAV:
	var rate := 22050
	var seconds := 0.58
	var count := int(seconds * float(rate))
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in range(count):
		var t := float(i) / float(rate)
		# Two short reedy brassy blasts
		var env := 0.0
		if t < 0.16:
			env = sin(clampf(t / 0.16, 0.0, 1.0) * PI)
		elif t > 0.24 and t < 0.52:
			env = sin(clampf((t - 0.24) / 0.28, 0.0, 1.0) * PI)
		var w1 := sin(TAU * 390.0 * t) + 0.45 * sin(TAU * 780.0 * t)
		var w2 := sin(TAU * 492.0 * t) + 0.40 * sin(TAU * 984.0 * t)
		var v := clampf((w1 + w2) * 0.24 * env, -0.95, 0.95)
		data.encode_s16(i * 2, int(round(v * 32767.0)))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.data = data
	return wav
