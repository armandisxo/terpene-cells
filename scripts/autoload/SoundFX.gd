extends Node
## Procedural audio synthesizer that generates punchy retro-action WAV sound effects at startup.
## Zero external audio dependencies — works immediately upon opening the project in Godot 4.

const SAMPLE_RATE: int = 22050
const POOL_SIZE: int = 12

var _sounds: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []
var _next_player: int = 0
var muted: bool = false


func _ready() -> void:
	for i in range(POOL_SIZE):
		var p: AudioStreamPlayer = AudioStreamPlayer.new()
		p.bus = "Master"
		add_child(p)
		_players.append(p)
	_build_all_sounds()


func play(sfx_name: String, volume_db: float = -6.0, pitch_variance: float = 0.08) -> void:
	if muted or not _sounds.has(sfx_name):
		return
	var p: AudioStreamPlayer = _players[_next_player]
	_next_player = (_next_player + 1) % POOL_SIZE
	p.stream = _sounds[sfx_name]
	p.volume_db = volume_db
	p.pitch_scale = randf_range(1.0 - pitch_variance, 1.0 + pitch_variance)
	p.play()


func _build_all_sounds() -> void:
	_sounds["slash"] = _make_sweep(0.11, 520.0, 140.0, 0.35, true)
	_sounds["heavy_slash"] = _make_sweep(0.18, 280.0, 75.0, 0.55, true)
	_sounds["hit"] = _make_impact(0.10, 180.0, 55.0, 0.65)
	_sounds["crit"] = _make_chord_burst(0.18, [660.0, 990.0, 1320.0], 0.5)
	_sounds["parry"] = _make_chord_burst(0.26, [1046.5, 1568.0, 2093.0], 0.65)
	_sounds["hurt"] = _make_sweep(0.20, 220.0, 62.0, 0.70, true)
	_sounds["jump"] = _make_sweep(0.10, 230.0, 540.0, 0.28, false)
	_sounds["double_jump"] = _make_sweep(0.12, 340.0, 760.0, 0.30, false)
	_sounds["roll"] = _make_noise_whoosh(0.15, 0.30)
	_sounds["slam"] = _make_impact(0.24, 150.0, 36.0, 0.85)
	_sounds["door_break"] = _make_impact(0.19, 260.0, 60.0, 0.75)
	_sounds["shoot"] = _make_sweep(0.09, 880.0, 320.0, 0.28, false)
	_sounds["explosion"] = _make_impact(0.32, 130.0, 28.0, 0.90)
	_sounds["pickup"] = _make_arpeggio([587.3, 880.0], 0.06, 0.30)
	_sounds["coin"] = _make_arpeggio([987.8, 1318.5], 0.055, 0.28)
	_sounds["scroll"] = _make_arpeggio([440.0, 554.4, 659.3, 880.0], 0.08, 0.42)
	_sounds["heal"] = _make_arpeggio([392.0, 493.9, 587.3, 784.0], 0.075, 0.36)
	_sounds["teleport"] = _make_sweep(0.24, 300.0, 1280.0, 0.40, false)
	_sounds["alert"] = _make_sweep(0.09, 760.0, 1180.0, 0.26, false)
	_sounds["boss_roar"] = _make_impact(0.45, 160.0, 34.0, 0.92)
	_sounds["ui_click"] = _make_sweep(0.045, 620.0, 820.0, 0.22, false)


func _to_wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var wav: AudioStreamWAV = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in range(samples.size()):
		var v: int = clampi(int(samples[i] * 32767.0), -32768, 32767)
		bytes[i * 2] = v & 0xFF
		bytes[i * 2 + 1] = (v >> 8) & 0xFF
	wav.data = bytes
	return wav


func _make_sweep(duration: float, f0: float, f1: float, gain: float, add_noise: bool) -> AudioStreamWAV:
	var count: int = maxi(1, int(duration * float(SAMPLE_RATE)))
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(count)
	var phase: float = 0.0
	for i in range(count):
		var t: float = float(i) / float(count)
		var freq: float = lerpf(f0, f1, t)
		phase += TAU * freq / float(SAMPLE_RATE)
		var env: float = (1.0 - t) * (1.0 - t)
		var tone: float = sin(phase) * 0.65 + (0.35 if sin(phase) >= 0.0 else -0.35)
		if add_noise:
			tone = tone * 0.6 + randf_range(-1.0, 1.0) * 0.4
		buf[i] = tone * env * gain
	return _to_wav(buf)


func _make_impact(duration: float, f0: float, f1: float, gain: float) -> AudioStreamWAV:
	var count: int = maxi(1, int(duration * float(SAMPLE_RATE)))
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(count)
	var phase: float = 0.0
	for i in range(count):
		var t: float = float(i) / float(count)
		var freq: float = lerpf(f0, f1, sqrt(t))
		phase += TAU * freq / float(SAMPLE_RATE)
		var env: float = pow(1.0 - t, 1.7)
		var crunch: float = randf_range(-1.0, 1.0) * pow(1.0 - t, 2.4)
		buf[i] = clampf((sin(phase) * 0.72 + crunch * 0.55) * env * gain, -1.0, 1.0)
	return _to_wav(buf)


func _make_noise_whoosh(duration: float, gain: float) -> AudioStreamWAV:
	var count: int = maxi(1, int(duration * float(SAMPLE_RATE)))
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(count)
	var lp: float = 0.0
	for i in range(count):
		var t: float = float(i) / float(count)
		var env: float = sin(t * PI)
		var raw: float = randf_range(-1.0, 1.0)
		lp = lerpf(lp, raw, 0.25)
		buf[i] = lp * env * gain
	return _to_wav(buf)


func _make_chord_burst(duration: float, freqs: Array, gain: float) -> AudioStreamWAV:
	var count: int = maxi(1, int(duration * float(SAMPLE_RATE)))
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(count)
	for i in range(count):
		var t: float = float(i) / float(count)
		var env: float = pow(1.0 - t, 1.4)
		var s: float = 0.0
		var sec: float = float(i) / float(SAMPLE_RATE)
		for f in freqs:
			s += sin(TAU * float(f) * sec)
		buf[i] = (s / float(maxi(1, freqs.size()))) * env * gain
	return _to_wav(buf)


func _make_arpeggio(notes: Array, step_dur: float, gain: float) -> AudioStreamWAV:
	var step_samples: int = maxi(1, int(step_dur * float(SAMPLE_RATE)))
	var total: int = step_samples * notes.size()
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(total)
	for n_idx in range(notes.size()):
		var freq: float = float(notes[n_idx])
		for j in range(step_samples):
			var idx: int = n_idx * step_samples + j
			var t: float = float(j) / float(step_samples)
			var env: float = (1.0 - t * 0.75) * minf(1.0, t * 18.0)
			var sec: float = float(j) / float(SAMPLE_RATE)
			var wave: float = sin(TAU * freq * sec) * 0.75 + sin(TAU * freq * 2.0 * sec) * 0.25
			buf[idx] = wave * env * gain
	return _to_wav(buf)
