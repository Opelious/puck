extends Node

# Procedural bubbly arcade SFX synthesizer (zero external audio files needed!)

const MIX_RATE := 22050
var _players: Array[AudioStreamPlayer] = []
var _next_player_idx: int = 0
var _cached_streams: Dictionary = {}


func _ready() -> void:
	for i in range(10):
		var p := AudioStreamPlayer.new()
		p.bus = "Master"
		add_child(p)
		_players.append(p)
	_build_all_sfx()


func _build_all_sfx() -> void:
	_cached_streams["puck_tap"] = _gen_tone_burst(0.065, 520.0, 240.0, 0.45, 0.25)
	_cached_streams["slapshot"] = _gen_tone_burst(0.14, 340.0, 85.0, 0.78, 0.55)
	_cached_streams["one_timer"] = _gen_chord_pop([523.25, 659.25, 1046.5], 0.22, 0.85)
	_cached_streams["post_ding"] = _gen_bell(1380.0, 0.38, 0.65)
	_cached_streams["board_thud"] = _gen_tone_burst(0.08, 175.0, 72.0, 0.52, 0.35)
	_cached_streams["dash"] = _gen_whoosh(0.18, 220.0, 760.0, 0.48)
	_cached_streams["brake"] = _gen_noise_sweep(0.22, 0.35)
	_cached_streams["bonk"] = _gen_boing(0.24, 190.0, 440.0, 0.72)
	_cached_streams["poke"] = _gen_tone_burst(0.05, 680.0, 390.0, 0.38, 0.2)
	_cached_streams["hop"] = _gen_boing(0.14, 280.0, 560.0, 0.42)
	_cached_streams["countdown"] = _gen_bell(660.0, 0.16, 0.45)
	_cached_streams["faceoff"] = _gen_chord_pop([587.33, 880.0], 0.28, 0.65)
	_cached_streams["goal_horn"] = _gen_goal_fanfare()
	_cached_streams["ui_pop"] = _gen_boing(0.075, 420.0, 740.0, 0.32)


func play_sfx(name: String, volume_db: float = 0.0, pitch_scale: float = 1.0) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if not _cached_streams.has(name):
		return
	var p := _players[_next_player_idx]
	_next_player_idx = (_next_player_idx + 1) % _players.size()
	p.stream = _cached_streams[name]
	p.volume_db = volume_db + linear_to_db(maxf(GameConfig.master_volume, 0.001))
	p.pitch_scale = clampf(pitch_scale, 0.5, 2.2)
	p.play()


func _make_wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.stereo = false
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in range(samples.size()):
		var v := int(clampf(samples[i], -1.0, 1.0) * 32767.0)
		bytes[i * 2] = v & 0xFF
		bytes[i * 2 + 1] = (v >> 8) & 0xFF
	wav.data = bytes
	return wav


func _gen_tone_burst(duration: float, f_start: float, f_end: float, amp: float, noise_amt: float) -> AudioStreamWAV:
	var count := int(duration * MIX_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var phase := 0.0
	for i in range(count):
		var t := float(i) / float(count)
		var env := pow(1.0 - t, 2.4)
		var freq := lerpf(f_start, f_end, t)
		phase += TAU * freq / float(MIX_RATE)
		var tone := sin(phase)
		var click := (randf() * 2.0 - 1.0) * noise_amt * pow(1.0 - t, 5.0)
		samples[i] = (tone * 0.75 + click) * env * amp
	return _make_wav(samples)


func _gen_boing(duration: float, f_low: float, f_high: float, amp: float) -> AudioStreamWAV:
	var count := int(duration * MIX_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var phase := 0.0
	for i in range(count):
		var t := float(i) / float(count)
		var env := sin(minf(t * 8.0, 1.0) * PI * 0.5) * pow(1.0 - t, 1.6)
		var wobble := sin(t * TAU * 4.5) * 0.14
		var freq := lerpf(f_low, f_high, pow(t, 0.6)) * (1.0 + wobble)
		phase += TAU * freq / float(MIX_RATE)
		samples[i] = sin(phase) * env * amp
	return _make_wav(samples)


func _gen_bell(freq: float, duration: float, amp: float) -> AudioStreamWAV:
	var count := int(duration * MIX_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	for i in range(count):
		var t := float(i) / float(MIX_RATE)
		var env := exp(-t * 9.0)
		var s := sin(TAU * freq * t) * 0.65 + sin(TAU * freq * 2.42 * t) * 0.35
		samples[i] = s * env * amp
	return _make_wav(samples)


func _gen_whoosh(duration: float, f0: float, f1: float, amp: float) -> AudioStreamWAV:
	var count := int(duration * MIX_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var phase := 0.0
	var lp := 0.0
	for i in range(count):
		var t := float(i) / float(count)
		var env := sin(t * PI)
		var freq := lerpf(f0, f1, t)
		phase += TAU * freq / float(MIX_RATE)
		lp = lerpf(lp, randf() * 2.0 - 1.0, 0.25)
		samples[i] = (sin(phase) * 0.4 + lp * 0.6) * env * amp
	return _make_wav(samples)


func _gen_noise_sweep(duration: float, amp: float) -> AudioStreamWAV:
	var count := int(duration * MIX_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var prev := 0.0
	for i in range(count):
		var t := float(i) / float(count)
		var env := pow(1.0 - t, 1.4) * minf(t * 14.0, 1.0)
		var white := randf() * 2.0 - 1.0
		var hp := white - prev * 0.65
		prev = white
		samples[i] = hp * env * amp
	return _make_wav(samples)


func _gen_chord_pop(freqs: Array, duration: float, amp: float) -> AudioStreamWAV:
	var count := int(duration * MIX_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	for i in range(count):
		var t := float(i) / float(MIX_RATE)
		var u := float(i) / float(count)
		var env := minf(u * 20.0, 1.0) * pow(1.0 - u, 1.5)
		var s := 0.0
		for f in freqs:
			s += sin(TAU * float(f) * t)
		samples[i] = (s / float(freqs.size())) * env * amp
	return _make_wav(samples)


func _gen_goal_fanfare() -> AudioStreamWAV:
	var duration := 1.05
	var count := int(duration * MIX_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var notes := [
		[0.0, 0.45, 220.0],
		[0.0, 0.45, 277.18],
		[0.0, 0.45, 329.63],
		[0.42, 0.62, 523.25],
		[0.54, 0.76, 659.25],
		[0.66, 1.04, 783.99],
		[0.66, 1.04, 1046.5],
	]
	for i in range(count):
		var t := float(i) / float(MIX_RATE)
		var s := 0.0
		for n in notes:
			var t0 := float(n[0])
			var t1 := float(n[1])
			if t >= t0 and t <= t1:
				var local_u := (t - t0) / maxf(t1 - t0, 0.01)
				var env := minf(local_u * 14.0, 1.0) * pow(1.0 - local_u, 0.75)
				var f := float(n[2])
				# Warm brassy hockey horn + cheerful arcade pop
				var wave := sin(TAU * f * t) * 0.65 + sin(TAU * f * 2.0 * t) * 0.25 + sin(TAU * f * 3.0 * t) * 0.1
				s += wave * env * 0.26
		samples[i] = clampf(s, -0.95, 0.95)
	return _make_wav(samples)
