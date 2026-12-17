extends Node
## Every sound is computed when the game starts, like the pictures: nothing to download, no licence to check.
## A recording named like one of them, for example sounds/coin.ogg, replaces it without any code: see CONTRIBUTING.md.

const RATE := 22050

var _sounds := {}
var _players: Array[AudioStreamPlayer] = []
var _next := 0
var _loop := AudioStreamPlayer.new()
var _ambience := ""


func _ready() -> void:
	_sounds = {
		"coin": _make(0.45, func(t: float) -> float: return (sin(TAU * 1180 * t) + sin(TAU * 1770 * t) * (1.0 if t > 0.07 else 0.0)) * exp(-t * 9.0) * 0.35),
		"take": _make(0.12, func(t: float) -> float: return sin(TAU * (320 + 900 * t) * t) * exp(-t * 26.0) * 0.5),
		"start": _make(0.35, func(t: float) -> float: return _hiss() * exp(-t * 7.0) * (0.6 + 0.4 * sin(TAU * 11 * t)) * 0.28),
		"clean": _make(0.3, func(t: float) -> float: return _hiss() * sin(PI * t / 0.3) * (0.5 + 0.5 * sin(TAU * 8 * t)) * 0.3),
		"miss": _make(0.4, func(t: float) -> float: return signf(sin(TAU * (190 - 160 * t) * t)) * exp(-t * 6.0) * 0.13),
		"step": _make(0.09, func(t: float) -> float: return (_hiss() * 0.4 + sin(TAU * 85 * t)) * exp(-t * 55.0) * 0.35),
		"open": _make(0.7, func(t: float) -> float: return (sin(TAU * 660 * t) + 0.6 * sin(TAU * 990 * t) + 0.4 * sin(TAU * 1980 * t)) * exp(-t * 5.0) * 0.2),
		"level": _make(0.8, func(t: float) -> float: return sin(TAU * [523.0, 659.0, 784.0, 1047.0][mini(3, int(t / 0.11))] * t) * exp(-maxf(0.0, t - 0.33) * 6.0) * 0.28),
		"cast": _make(0.5, func(t: float) -> float: return (sin(TAU * (260 + 700 * t) * t) + 0.5 * sin(TAU * (520 + 1400 * t) * t)) * sin(PI * t / 0.5) * 0.22),
		"fire": _fire(),
		"rain": _rain(),
	}
	for sound: String in _sounds:
		if ResourceLoader.exists("res://sounds/%s.ogg" % sound):
			_sounds[sound] = load("res://sounds/%s.ogg" % sound)
	for i in 10:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	add_child(_loop)
	_loop.finished.connect(_loop.play) # A recording has an end. The ambience does not.
	Config.changed.connect(func(_key: String) -> void: ambience(_ambience))


func play(sound: String, volume := 1.0) -> void:
	volume *= Config.num("audio.volume")
	if volume < 0.02 or not _sounds.has(sound):
		return
	var p := _players[_next]
	_next = (_next + 1) % _players.size()
	p.stream = _sounds[sound]
	p.volume_db = linear_to_db(volume)
	p.pitch_scale = randf_range(0.95, 1.06)
	p.play()


func ambience(sound: String) -> void:
	_ambience = sound
	var volume := Config.num("audio.volume") * Config.num("audio.ambience")
	if sound == "" or volume < 0.02:
		_loop.stop()
		return
	_loop.volume_db = linear_to_db(volume)
	if _loop.stream != _sounds[sound] or not _loop.playing:
		_loop.stream = _sounds[sound]
		_loop.play()


func _hiss() -> float:
	return randf_range(-1, 1)


func _make(seconds: float, wave: Callable) -> AudioStreamWAV:
	var samples := PackedFloat32Array()
	for i in int(seconds * RATE):
		samples.append(wave.call(float(i) / RATE))
	return _stream(samples, false)


## Soft rumble with a few crackles.
func _fire() -> AudioStreamWAV:
	var samples := PackedFloat32Array()
	var low := 0.0
	var pop := 0.0
	for i in RATE * 6:
		low += (_hiss() - low) * 0.02
		if randf() < 0.00035:
			pop = randf_range(0.15, 0.5)
		pop *= 0.985
		samples.append(low * 0.9 + _hiss() * pop * 0.35)
	return _stream(samples, true)


func _rain() -> AudioStreamWAV:
	var samples := PackedFloat32Array()
	var a := 0.0
	var b := 0.0
	for i in RATE * 6:
		var n := _hiss()
		a += (n - a) * 0.35
		b += (n - b) * 0.04
		samples.append((a - b) * 0.16 + b * 0.35)
	return _stream(samples, true)


func _stream(samples: PackedFloat32Array, loop: bool) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		bytes.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32000))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = bytes
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_end = samples.size()
	return wav
