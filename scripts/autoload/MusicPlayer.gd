extends Node
## Procedural regional music synthesizer for Terpene Cells: World Harvest.
## Synthesizes 7 seamlessly-loopable 16-bit PCM AudioStreamWAV regional themes
## lazily on first play and caches them in memory. Zero external audio assets.

const SAMPLE_RATE: int = 22050
const DEFAULT_VOLUME_DB: float = -12.0

var muted: bool = false
var volume_db: float = DEFAULT_VOLUME_DB
var current_track: String = ""

var _player: AudioStreamPlayer = null
var _tracks: Dictionary = {}
var _rng_state: int = 13374209


func _ready() -> void:
	_ensure_player()


func _ensure_player() -> void:
	if _player != null:
		return
	_player = AudioStreamPlayer.new()
	_player.name = "MusicStreamPlayer"
	_player.bus = "Master"
	_player.volume_db = volume_db
	add_child(_player)


func play_track(track_name: String) -> void:
	_ensure_player()
	if track_name == "":
		stop_music()
		return
	if not _is_valid_track(track_name):
		return
	if track_name == current_track and _player.playing and not muted:
		return

	current_track = track_name
	if muted:
		if _player.playing:
			_player.stop()
		return

	var stream: AudioStreamWAV = _get_or_build_track(track_name)
	if stream == null:
		return
	_player.stream = stream
	_player.volume_db = volume_db
	_player.play()


func stop_music() -> void:
	current_track = ""
	if _player != null and _player.playing:
		_player.stop()


func set_muted(m: bool) -> void:
	muted = m
	_ensure_player()
	if muted:
		if _player.playing:
			_player.stop()
	elif current_track != "":
		var stream: AudioStreamWAV = _get_or_build_track(current_track)
		if stream != null:
			_player.stream = stream
			_player.volume_db = volume_db
			_player.play()


func toggle_mute() -> bool:
	set_muted(not muted)
	return muted


func _is_valid_track(track_name: String) -> bool:
	return (
		track_name == "title"
		or track_name == "hindu_kush"
		or track_name == "kingston_docks"
		or track_name == "amsterdam_canals"
		or track_name == "emerald_triangle"
		or track_name == "greenhouse"
		or track_name == "boss"
	)


func _get_or_build_track(track_name: String) -> AudioStreamWAV:
	if _tracks.has(track_name):
		var cached: AudioStreamWAV = _tracks[track_name]
		return cached

	var built: AudioStreamWAV = null
	match track_name:
		"title":
			built = _build_title()
		"hindu_kush":
			built = _build_hindu_kush()
		"kingston_docks":
			built = _build_kingston_docks()
		"amsterdam_canals":
			built = _build_amsterdam_canals()
		"emerald_triangle":
			built = _build_emerald_triangle()
		"greenhouse":
			built = _build_greenhouse()
		"boss":
			built = _build_boss()
	if built != null:
		_tracks[track_name] = built
	return built


# ==============================================================================
# TRACK BUILDERS
# ==============================================================================

## 1. Title — Warm atmospheric sunset harp/pad arpeggio (D minor / A major)
func _build_title() -> AudioStreamWAV:
	var bpm: float = 108.0
	var beat_sec: float = 60.0 / bpm
	var step_sec: float = beat_sec * 0.5
	var total_beats: int = 16
	var loop_dur: float = float(total_beats) * beat_sec
	var buf: PackedFloat32Array = _new_buffer(loop_dur)

	# 4-bar sunset cadence: Dm9 -> Bbmaj7 -> Gm7 -> A7 (D minor / A major)
	var chords: Array = [
		[50, 53, 57, 64],
		[46, 50, 53, 57],
		[43, 46, 50, 53],
		[45, 49, 52, 55],
	]
	var bass_roots: Array = [38, 34, 31, 33]
	var harp_arps: Array = [
		[62, 65, 69, 72, 74, 69, 65, 64],
		[58, 62, 65, 69, 70, 65, 62, 65],
		[55, 58, 62, 65, 67, 62, 58, 62],
		[57, 61, 64, 69, 73, 69, 64, 61],
	]

	for bar in range(4):
		var bar_t: float = float(bar) * 4.0 * beat_sec
		var chord_notes: Array = chords[bar]
		_mix_pad_chord(buf, bar_t, 4.15 * beat_sec, _midis_to_freqs(chord_notes), 0.24, 0.35)
		_mix_sub_bass(buf, bar_t, 3.85 * beat_sec, _midi_to_hz(float(bass_roots[bar])), 0.26)

		var arp: Array = harp_arps[bar]
		for s in range(arp.size()):
			var note_t: float = bar_t + float(s) * step_sec
			var freq: float = _midi_to_hz(float(arp[s]))
			_mix_harp(buf, note_t, 1.35 * beat_sec, freq, 0.21)
			# Soft sunset echo tail
			_mix_harp(buf, note_t + step_sec * 1.5, 0.85 * beat_sec, freq, 0.065)

	return _finalize_wav(buf, 0.28, 1.15)


## 2. Hindu Kush — Mystic Phrygian sitar-plucked drone + tabla percussive pulse
func _build_hindu_kush() -> AudioStreamWAV:
	_rng_state = 202602
	var bpm: float = 108.0
	var beat_sec: float = 60.0 / bpm
	var sixteenth: float = beat_sec * 0.25
	var total_beats: int = 16
	var loop_dur: float = float(total_beats) * beat_sec
	var buf: PackedFloat32Array = _new_buffer(loop_dur)

	# Continuous tanpura drone: D2 + A2 + D3 (exact loop-cycle quantized)
	_mix_tanpura_drone(buf, [73.416, 110.0, 146.832], 0.22)

	# Mystic D Phrygian sitar phrase (note MIDI, step index 0..63, dur in 16ths, bend semitones)
	var melody: Array = [
		[62, 0, 6, -1.0],
		[63, 6, 4, 0.0],
		[65, 10, 4, -1.0],
		[63, 14, 2, 0.0],
		[62, 16, 6, 1.0],
		[60, 22, 4, 0.0],
		[62, 26, 6, -2.0],
		[69, 32, 6, -1.0],
		[70, 38, 4, 0.0],
		[69, 42, 4, 1.0],
		[67, 46, 4, 0.0],
		[65, 50, 4, 1.0],
		[63, 54, 4, 0.0],
		[62, 58, 6, 1.0],
	]
	for item in melody:
		var ev: Array = item
		var freq: float = _midi_to_hz(float(ev[0]))
		var start_t: float = float(ev[1]) * sixteenth
		var dur_t: float = float(ev[2]) * sixteenth * 1.45
		var bend_semi: float = float(ev[3])
		_mix_sitar(buf, start_t, dur_t, freq, 0.25, bend_semi)
		# Sympathetic echo resonance
		_mix_sitar(buf, start_t + sixteenth * 3.0, dur_t * 0.65, freq, 0.07, 0.0)

	# Tabla groove (bayan low bend + dayan resonant tap)
	var bayan_steps: Array = [0, 6, 8, 12]
	var dayan_steps: Array = [2, 4, 10, 14, 15]
	for bar in range(4):
		var bar_off: int = bar * 16
		for bs in bayan_steps:
			var t_b: float = float(bar_off + int(bs)) * sixteenth
			var accent: float = 0.34 if int(bs) == 0 else 0.24
			_mix_tabla(buf, t_b, 132.0, 76.0, 0.22, accent)
		for ds in dayan_steps:
			var step_i: int = int(ds)
			var t_d: float = float(bar_off + step_i) * sixteenth
			var pitch: float = 340.0 if (step_i == 4 or step_i == 14) else 455.0
			_mix_tabla(buf, t_d, pitch, pitch * 0.94, 0.095, 0.17)

	return _finalize_wav(buf, 0.36, 1.2)


## 3. Kingston Docks — Warm dub reggae sub-bass + off-beat organ skank + crisp hi-hat
func _build_kingston_docks() -> AudioStreamWAV:
	_rng_state = 202603
	var bpm: float = 82.0
	var beat_sec: float = 60.0 / bpm
	var sixteenth: float = beat_sec * 0.25
	var total_beats: int = 8
	var loop_dur: float = float(total_beats) * beat_sec
	var buf: PackedFloat32Array = _new_buffer(loop_dur)

	# Deep dub sub-bassline in G minor (G1=31, Bb1=34, C2=36, D2=38, F1=29)
	var bass_events: Array = [
		[31, 0, 5],
		[31, 6, 2],
		[34, 8, 4],
		[38, 12, 3],
		[36, 16, 5],
		[36, 22, 2],
		[34, 24, 4],
		[33, 28, 2],
		[31, 30, 2],
	]
	for item in bass_events:
		var ev: Array = item
		var freq: float = _midi_to_hz(float(ev[0]))
		var start_t: float = float(ev[1]) * sixteenth
		var dur_t: float = float(ev[2]) * sixteenth * 0.95
		_mix_sub_bass(buf, start_t, dur_t, freq, 0.44)

	# Off-beat Hammond organ skank chords with dub tape-echo repeats
	var gm_chord: Array = _midis_to_freqs([55, 58, 62, 67])
	var cm_chord: Array = _midis_to_freqs([55, 60, 63, 67])
	var dm_chord: Array = _midis_to_freqs([57, 60, 62, 66])

	for beat in range(total_beats):
		var skank_t: float = (float(beat) + 0.5) * beat_sec
		var chord: Array = gm_chord
		if beat == 4 or beat == 5:
			chord = cm_chord
		elif beat == 6 or beat == 7:
			chord = dm_chord
		_mix_organ_stab(buf, skank_t, 0.14, chord, 0.23)
		# Classic dub dotted-8th echo
		_mix_organ_stab(buf, skank_t + sixteenth * 3.0, 0.13, chord, 0.095)
		_mix_organ_stab(buf, skank_t + sixteenth * 6.0, 0.12, chord, 0.04)

	# One-drop kick + rimshot on beat 3 (beats 2 and 6), crisp swung hi-hat groove
	for bar in range(2):
		var bar_step: int = bar * 16
		# Subtle pickup kick on 1, heavy one-drop kick + snare rim on beat 3
		_mix_kick(buf, float(bar_step) * sixteenth, 0.20, 115.0)
		_mix_kick(buf, float(bar_step + 8) * sixteenth, 0.42, 135.0)
		_mix_snare(buf, float(bar_step + 8) * sixteenth, 0.22, false)
		for s in range(16):
			var swing: float = 0.018 if (s % 2 == 1) else 0.0
			var hat_t: float = float(bar_step + s) * sixteenth + swing
			var is_open: bool = (s == 10 or s == 14)
			var hat_gain: float = 0.12 if (s % 2 == 0) else 0.065
			var hat_dur: float = 0.085 if is_open else 0.035
			_mix_hihat(buf, hat_t, hat_dur, hat_gain)

	return _finalize_wav(buf, 0.30, 1.25)


## 4. Amsterdam Canals — Moody dark Dutch synthwave bass pulse + glassy arpeggio
func _build_amsterdam_canals() -> AudioStreamWAV:
	_rng_state = 202604
	var bpm: float = 112.0
	var beat_sec: float = 60.0 / bpm
	var sixteenth: float = beat_sec * 0.25
	var total_beats: int = 16
	var loop_dur: float = float(total_beats) * beat_sec
	var buf: PackedFloat32Array = _new_buffer(loop_dur)

	# Dark nocturnal progression in C minor: Cm -> Ab -> Fm -> G
	var bass_roots: Array = [36, 32, 29, 31]
	var pad_chords: Array = [
		[48, 51, 55, 60],
		[44, 48, 51, 56],
		[41, 44, 48, 53],
		[43, 47, 50, 55],
	]
	var arp_patterns: Array = [
		[60, 63, 67, 70, 72, 70, 67, 63],
		[56, 60, 63, 67, 68, 67, 63, 60],
		[53, 56, 60, 63, 65, 63, 60, 56],
		[55, 59, 62, 65, 67, 65, 62, 59],
	]

	for bar in range(4):
		var bar_t: float = float(bar) * 4.0 * beat_sec
		var bar_step: int = bar * 16
		var root_midi: float = float(bass_roots[bar])
		var pad_midis: Array = pad_chords[bar]
		var pad_freqs: Array = _midis_to_freqs(pad_midis)
		_mix_pad_chord(buf, bar_t, 4.1 * beat_sec, pad_freqs, 0.16, 0.5)

		# Driving 8th-note synthwave bass pulse
		for e in range(8):
			var b_t: float = float(bar_step + e * 2) * sixteenth
			var oct_boost: float = 12.0 if (e == 3 or e == 7) else 0.0
			var b_freq: float = _midi_to_hz(root_midi + oct_boost)
			_mix_synth_bass(buf, b_t, sixteenth * 1.75, b_freq, 0.30, 0.45)

		# Glassy 16th-note neon arpeggio
		var arp: Array = arp_patterns[bar]
		for s in range(16):
			var a_t: float = float(bar_step + s) * sixteenth
			var note_midi: float = float(arp[s % arp.size()])
			_mix_glass_arp(buf, a_t, sixteenth * 1.6, _midi_to_hz(note_midi), 0.14)

		# Tight synthwave pulse drums
		_mix_kick(buf, float(bar_step) * sixteenth, 0.34, 145.0)
		_mix_kick(buf, float(bar_step + 8) * sixteenth, 0.32, 145.0)
		_mix_snare(buf, float(bar_step + 4) * sixteenth, 0.22, true)
		_mix_snare(buf, float(bar_step + 12) * sixteenth, 0.24, true)
		for h in range(8):
			_mix_hihat(buf, float(bar_step + h * 2 + 1) * sixteenth, 0.04, 0.075)

	return _finalize_wav(buf, 0.38, 1.25)


## 5. Emerald Triangle — Lush ancient redwood low synth pads + rhythmic mystical chimes
func _build_emerald_triangle() -> AudioStreamWAV:
	_rng_state = 202605
	var bpm: float = 100.0
	var beat_sec: float = 60.0 / bpm
	var sixteenth: float = beat_sec * 0.25
	var total_beats: int = 16
	var loop_dur: float = float(total_beats) * beat_sec
	var buf: PackedFloat32Array = _new_buffer(loop_dur)

	# Ancient E Dorian forest pads: Em9 -> A13 -> Cmaj7 -> Bm7
	var chords: Array = [
		[40, 47, 50, 54, 55],
		[45, 52, 55, 57, 61],
		[36, 43, 47, 52, 55],
		[35, 42, 45, 50, 54],
	]
	for bar in range(4):
		var bar_t: float = float(bar) * 4.0 * beat_sec
		var chord_midis: Array = chords[bar]
		_mix_pad_chord(buf, bar_t, 4.4 * beat_sec, _midis_to_freqs(chord_midis), 0.28, 0.25)
		# Deep forest heartbeat pulse
		_mix_sub_bass(buf, bar_t, 1.6 * beat_sec, _midi_to_hz(float(chord_midis[0])), 0.22)
		_mix_tabla(buf, bar_t, 88.0, 52.0, 0.24, 0.16)
		_mix_tabla(buf, bar_t + 2.5 * beat_sec, 96.0, 58.0, 0.20, 0.11)

	# Rhythmic mystical redwood chimes (dotted-8th / syncopated Dorian sparkle)
	var chimes: Array = [
		[76, 0],
		[79, 3],
		[83, 6],
		[78, 10],
		[81, 13],
		[76, 16],
		[81, 19],
		[85, 22],
		[79, 26],
		[76, 30],
		[79, 32],
		[83, 35],
		[86, 38],
		[83, 42],
		[79, 45],
		[78, 48],
		[81, 51],
		[83, 54],
		[78, 58],
		[74, 61],
	]
	for item in chimes:
		var ev: Array = item
		var freq: float = _midi_to_hz(float(ev[0]))
		var start_t: float = float(ev[1]) * sixteenth
		_mix_chime(buf, start_t, 1.45, freq, 0.145)
		_mix_chime(buf, start_t + sixteenth * 3.0, 1.0, freq, 0.045)

	return _finalize_wav(buf, 0.26, 1.1)


## 6. Greenhouse — Serene warm lo-fi botanical chords
func _build_greenhouse() -> AudioStreamWAV:
	_rng_state = 202606
	var bpm: float = 80.0
	var beat_sec: float = 60.0 / bpm
	var sixteenth: float = beat_sec * 0.25
	var total_beats: int = 8
	var loop_dur: float = float(total_beats) * beat_sec
	var buf: PackedFloat32Array = _new_buffer(loop_dur)

	# Lush botanical jazz-lofi chords (2 beats each): Fmaj9 -> Em7 -> Dm9 -> Cmaj9
	var chords: Array = [
		[53, 57, 60, 64, 67],
		[52, 55, 59, 62, 67],
		[50, 53, 57, 60, 64],
		[48, 52, 55, 59, 62],
	]
	var bass_roots: Array = [41, 40, 38, 36]
	for c_idx in range(4):
		var c_t: float = float(c_idx) * 2.0 * beat_sec
		var chord_midis: Array = chords[c_idx]
		_mix_epiano_chord(buf, c_t, 2.15 * beat_sec, _midis_to_freqs(chord_midis), 0.27)
		_mix_sub_bass(buf, c_t, 1.85 * beat_sec, _midi_to_hz(float(bass_roots[c_idx])), 0.22)

	# Delicate botanical kalimba droplets floating above the chords
	var droplets: Array = [
		[72, 2],
		[76, 5],
		[74, 10],
		[71, 13],
		[69, 18],
		[72, 21],
		[76, 26],
		[74, 29],
	]
	for item in droplets:
		var ev: Array = item
		var start_t: float = float(ev[1]) * sixteenth
		_mix_harp(buf, start_t, 0.85, _midi_to_hz(float(ev[0])), 0.13)

	# Soft cozy lo-fi brushed beat
	for bar in range(2):
		var off: int = bar * 16
		_mix_kick(buf, float(off) * sixteenth, 0.22, 105.0)
		_mix_kick(buf, float(off + 10) * sixteenth, 0.17, 100.0)
		_mix_snare(buf, float(off + 4) * sixteenth, 0.10, false)
		_mix_snare(buf, float(off + 12) * sixteenth, 0.11, false)
		for s in range(8):
			var swing: float = 0.015 if (s % 2 == 1) else 0.0
			_mix_hihat(buf, float(off + s * 2) * sixteenth + swing, 0.032, 0.048)

	return _finalize_wav(buf, 0.22, 1.1)


## 7. Boss — Driving Dead Cells-style dark rock/synth boss theme
func _build_boss() -> AudioStreamWAV:
	_rng_state = 202607
	var bpm: float = 144.0
	var beat_sec: float = 60.0 / bpm
	var sixteenth: float = beat_sec * 0.25
	var total_beats: int = 16
	var loop_dur: float = float(total_beats) * beat_sec
	var buf: PackedFloat32Array = _new_buffer(loop_dur)

	# Aggressive 16th-note dark rock bassline in E minor / Phrygian (Em -> C -> D -> B7/F)
	var bar_roots: Array = [28, 36, 38, 35]
	var bass_offsets: Array = [0, 0, 12, 0, 7, 0, 10, 0, 0, 0, 12, 0, 7, 5, 3, 2]
	for bar in range(4):
		var root_m: int = int(bar_roots[bar])
		var bar_step: int = bar * 16
		for s in range(16):
			var off_semi: int = int(bass_offsets[s])
			if bar == 3 and s >= 12:
				off_semi = 1 if (s == 12 or s == 13) else 0
			var b_freq: float = _midi_to_hz(float(root_m + off_semi))
			var b_gain: float = 0.30 if (s % 4 == 0) else 0.22
			_mix_synth_bass(buf, float(bar_step + s) * sixteenth, sixteenth * 0.92, b_freq, b_gain, 0.85)

	# Dramatic baroque-rock aggressive lead melody
	var lead: Array = [
		[64, 0, 3],
		[67, 3, 3],
		[71, 6, 2],
		[72, 8, 4],
		[71, 12, 2],
		[67, 14, 2],
		[69, 16, 3],
		[72, 19, 3],
		[76, 22, 2],
		[74, 24, 4],
		[72, 28, 4],
		[74, 32, 3],
		[71, 35, 3],
		[69, 38, 2],
		[67, 40, 4],
		[66, 44, 4],
		[63, 48, 3],
		[66, 51, 3],
		[71, 54, 2],
		[75, 56, 4],
		[71, 60, 2],
		[66, 62, 2],
	]
	for item in lead:
		var ev: Array = item
		var freq: float = _midi_to_hz(float(ev[0]))
		var start_t: float = float(ev[1]) * sixteenth
		var dur_t: float = float(ev[2]) * sixteenth * 0.95
		_mix_boss_lead(buf, start_t, dur_t, freq, 0.21)

	# Driving kick/snare/hi-hat pulse
	var kick_steps: Array = [0, 3, 6, 8, 10, 14]
	for bar in range(4):
		var off: int = bar * 16
		for ks in kick_steps:
			_mix_kick(buf, float(off + int(ks)) * sixteenth, 0.40, 165.0)
		_mix_snare(buf, float(off + 4) * sixteenth, 0.30, true)
		_mix_snare(buf, float(off + 12) * sixteenth, 0.32, true)
		if bar == 3:
			_mix_snare(buf, float(off + 14) * sixteenth, 0.22, true)
			_mix_snare(buf, float(off + 15) * sixteenth, 0.26, true)
		for s in range(8):
			_mix_hihat(buf, float(off + s * 2) * sixteenth, 0.035, 0.095)

	return _finalize_wav(buf, 0.50, 1.45)


# ==============================================================================
# SYNTHESIS PRIMITIVES (all wrap modulo total_samples for 100% seamless loops)
# ==============================================================================

func _new_buffer(duration_sec: float) -> PackedFloat32Array:
	var count: int = maxi(1, int(round(duration_sec * float(SAMPLE_RATE))))
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(count)
	buf.fill(0.0)
	return buf


func _midi_to_hz(midi: float) -> float:
	return 440.0 * pow(2.0, (midi - 69.0) / 12.0)


func _midis_to_freqs(midis: Array) -> Array:
	var out: Array = []
	for m in midis:
		out.append(_midi_to_hz(float(m)))
	return out


func _next_noise() -> float:
	_rng_state = (_rng_state * 1664525 + 1013904223) & 0x7FFFFFFF
	return (float(_rng_state) / 1073741824.0) - 1.0


func _mix_tanpura_drone(buf: PackedFloat32Array, freqs: Array, gain: float) -> void:
	var total: int = buf.size()
	var loop_dur: float = float(total) / float(SAMPLE_RATE)
	var inv_sr: float = 1.0 / float(SAMPLE_RATE)
	var norm: float = gain / float(maxi(1, freqs.size()))

	# Quantize each drone frequency to an exact integer number of cycles per loop
	var q_freqs: Array = []
	for f in freqs:
		var cycles: float = maxf(1.0, round(float(f) * loop_dur))
		q_freqs.append(cycles / loop_dur)

	var lfo_cycles: float = maxf(1.0, round(0.45 * loop_dur))
	var lfo_hz: float = lfo_cycles / loop_dur

	for i in range(total):
		var sec: float = float(i) * inv_sr
		var lfo: float = 0.82 + 0.18 * sin(TAU * lfo_hz * sec)
		var s: float = 0.0
		for qf in q_freqs:
			var w: float = TAU * float(qf) * sec
			# Tanpura buzzing jawari overtones
			s += sin(w) * 0.55 + sin(w * 2.0) * 0.24 + sin(w * 3.0) * 0.14 + sin(w * 5.0) * 0.07
		buf[i] += s * norm * lfo


func _mix_pad_chord(
	buf: PackedFloat32Array,
	start_sec: float,
	dur_sec: float,
	freqs: Array,
	gain: float,
	lfo_hz: float
) -> void:
	var total: int = buf.size()
	var start_i: int = int(round(start_sec * float(SAMPLE_RATE)))
	var count: int = maxi(1, int(round(dur_sec * float(SAMPLE_RATE))))
	var inv_sr: float = 1.0 / float(SAMPLE_RATE)
	var inv_cnt: float = 1.0 / float(count)
	var norm: float = gain / float(maxi(1, freqs.size()))

	for j in range(count):
		var t: float = float(j) * inv_cnt
		var env: float = sin(t * PI)
		env = env * (0.65 + 0.35 * sin(t * PI))
		var sec: float = float(j) * inv_sr
		var shimmer: float = 0.88 + 0.12 * sin(TAU * lfo_hz * sec)
		var s: float = 0.0
		for f in freqs:
			var freq: float = float(f)
			var w1: float = TAU * freq * sec
			var w2: float = TAU * (freq * 1.0035) * sec
			s += sin(w1) * 0.52 + sin(w2) * 0.33 + sin(w1 * 2.0) * 0.15
		var idx: int = (start_i + j) % total
		buf[idx] += s * env * shimmer * norm


func _mix_harp(
	buf: PackedFloat32Array,
	start_sec: float,
	dur_sec: float,
	freq: float,
	gain: float
) -> void:
	var total: int = buf.size()
	var start_i: int = int(round(start_sec * float(SAMPLE_RATE)))
	var count: int = maxi(1, int(round(dur_sec * float(SAMPLE_RATE))))
	var inv_sr: float = 1.0 / float(SAMPLE_RATE)
	var inv_cnt: float = 1.0 / float(count)

	for j in range(count):
		var t: float = float(j) * inv_cnt
		var atk: float = minf(1.0, float(j) / 140.0)
		var decay: float = exp(-4.2 * t)
		var env: float = atk * decay * (1.0 - t)
		var sec: float = float(j) * inv_sr
		var w: float = TAU * freq * sec
		var bright: float = exp(-8.5 * t)
		var wave: float = sin(w) * 0.68 + sin(w * 2.0) * (0.24 * bright + 0.08) + sin(w * 3.0) * (0.12 * bright)
		var idx: int = (start_i + j) % total
		buf[idx] += wave * env * gain


func _mix_sitar(
	buf: PackedFloat32Array,
	start_sec: float,
	dur_sec: float,
	freq: float,
	gain: float,
	bend_semitones: float
) -> void:
	var total: int = buf.size()
	var start_i: int = int(round(start_sec * float(SAMPLE_RATE)))
	var count: int = maxi(1, int(round(dur_sec * float(SAMPLE_RATE))))
	var inv_sr: float = 1.0 / float(SAMPLE_RATE)
	var inv_cnt: float = 1.0 / float(count)
	var start_freq: float = freq * pow(2.0, bend_semitones / 12.0)
	var phase: float = 0.0

	for j in range(count):
		var t: float = float(j) * inv_cnt
		var bend_k: float = minf(1.0, t * 5.5)
		var cur_f: float = lerpf(start_freq, freq, bend_k)
		phase += TAU * cur_f * inv_sr
		var atk: float = minf(1.0, float(j) / 90.0)
		var env: float = atk * exp(-3.4 * t) * (1.0 - t * 0.35)
		var buzz: float = exp(-4.5 * t)
		# Nasal sitar harmonics (odd+even jawari buzz)
		var wave: float = (
			sin(phase) * 0.42
			+ sin(phase * 2.0) * 0.25
			+ sin(phase * 3.0) * (0.18 + 0.10 * buzz)
			+ sin(phase * 4.0) * (0.10 * buzz)
			+ sin(phase * 5.0) * (0.09 * buzz)
		)
		var idx: int = (start_i + j) % total
		buf[idx] += wave * env * gain


func _mix_sub_bass(
	buf: PackedFloat32Array,
	start_sec: float,
	dur_sec: float,
	freq: float,
	gain: float
) -> void:
	var total: int = buf.size()
	var start_i: int = int(round(start_sec * float(SAMPLE_RATE)))
	var count: int = maxi(1, int(round(dur_sec * float(SAMPLE_RATE))))
	var inv_sr: float = 1.0 / float(SAMPLE_RATE)
	var inv_cnt: float = 1.0 / float(count)

	for j in range(count):
		var t: float = float(j) * inv_cnt
		var atk: float = minf(1.0, float(j) / 220.0)
		var rel: float = minf(1.0, float(count - j) / 420.0)
		var env: float = atk * rel * (1.0 - 0.25 * t)
		var sec: float = float(j) * inv_sr
		var w: float = TAU * freq * sec
		var wave: float = sin(w) * 0.84 + sin(w * 2.0) * 0.16
		var idx: int = (start_i + j) % total
		buf[idx] += wave * env * gain


func _mix_synth_bass(
	buf: PackedFloat32Array,
	start_sec: float,
	dur_sec: float,
	freq: float,
	gain: float,
	grit: float
) -> void:
	var total: int = buf.size()
	var start_i: int = int(round(start_sec * float(SAMPLE_RATE)))
	var count: int = maxi(1, int(round(dur_sec * float(SAMPLE_RATE))))
	var inv_sr: float = 1.0 / float(SAMPLE_RATE)
	var inv_cnt: float = 1.0 / float(count)
	var phase: float = 0.0
	var lp: float = 0.0

	for j in range(count):
		var t: float = float(j) * inv_cnt
		var atk: float = minf(1.0, float(j) / 70.0)
		var rel: float = minf(1.0, float(count - j) / 160.0)
		var env: float = atk * rel * (0.45 + 0.55 * exp(-3.2 * t))
		phase = fmod(phase + freq * inv_sr, 1.0)
		var saw: float = phase * 2.0 - 1.0
		var sq: float = 1.0 if phase < 0.5 else -1.0
		var raw: float = lerpf(saw, (saw * 0.65 + sq * 0.35), grit)
		var cutoff: float = 0.12 + 0.34 * exp(-5.0 * t) + grit * 0.14
		lp += (raw - lp) * minf(0.85, cutoff)
		var idx: int = (start_i + j) % total
		buf[idx] += lp * env * gain


func _mix_organ_stab(
	buf: PackedFloat32Array,
	start_sec: float,
	dur_sec: float,
	freqs: Array,
	gain: float
) -> void:
	var total: int = buf.size()
	var start_i: int = int(round(start_sec * float(SAMPLE_RATE)))
	var count: int = maxi(1, int(round(dur_sec * float(SAMPLE_RATE))))
	var inv_sr: float = 1.0 / float(SAMPLE_RATE)
	var inv_cnt: float = 1.0 / float(count)
	var norm: float = gain / float(maxi(1, freqs.size()))

	for j in range(count):
		var t: float = float(j) * inv_cnt
		var atk: float = minf(1.0, float(j) / 80.0)
		var env: float = atk * pow(1.0 - t, 1.55)
		var sec: float = float(j) * inv_sr
		var s: float = 0.0
		for f in freqs:
			var w: float = TAU * float(f) * sec
			# Classic Hammond drawbar blend (8' + 4' + 2-2/3')
			s += sin(w) * 0.55 + sin(w * 2.0) * 0.30 + sin(w * 3.0) * 0.15
		var idx: int = (start_i + j) % total
		buf[idx] += s * env * norm


func _mix_glass_arp(
	buf: PackedFloat32Array,
	start_sec: float,
	dur_sec: float,
	freq: float,
	gain: float
) -> void:
	var total: int = buf.size()
	var start_i: int = int(round(start_sec * float(SAMPLE_RATE)))
	var count: int = maxi(1, int(round(dur_sec * float(SAMPLE_RATE))))
	var inv_sr: float = 1.0 / float(SAMPLE_RATE)
	var inv_cnt: float = 1.0 / float(count)

	for j in range(count):
		var t: float = float(j) * inv_cnt
		var atk: float = minf(1.0, float(j) / 60.0)
		var env: float = atk * exp(-4.8 * t) * (1.0 - t)
		var sec: float = float(j) * inv_sr
		var w: float = TAU * freq * sec
		# Glassy FM bell-synth tone
		var mod: float = sin(w * 2.0) * (1.2 * exp(-6.5 * t))
		var wave: float = sin(w + mod) * 0.72 + sin(w * 3.0) * (0.20 * exp(-7.0 * t))
		var idx: int = (start_i + j) % total
		buf[idx] += wave * env * gain


func _mix_chime(
	buf: PackedFloat32Array,
	start_sec: float,
	dur_sec: float,
	freq: float,
	gain: float
) -> void:
	var total: int = buf.size()
	var start_i: int = int(round(start_sec * float(SAMPLE_RATE)))
	var count: int = maxi(1, int(round(dur_sec * float(SAMPLE_RATE))))
	var inv_sr: float = 1.0 / float(SAMPLE_RATE)
	var inv_cnt: float = 1.0 / float(count)

	for j in range(count):
		var t: float = float(j) * inv_cnt
		var atk: float = minf(1.0, float(j) / 90.0)
		var env: float = atk * exp(-3.6 * t) * (1.0 - t)
		var sec: float = float(j) * inv_sr
		var w: float = TAU * freq * sec
		# Mystical inharmonic chime overtones
		var wave: float = (
			sin(w) * 0.62
			+ sin(w * 2.756) * (0.26 * exp(-6.0 * t))
			+ sin(w * 4.07) * (0.12 * exp(-9.0 * t))
		)
		var idx: int = (start_i + j) % total
		buf[idx] += wave * env * gain


func _mix_epiano_chord(
	buf: PackedFloat32Array,
	start_sec: float,
	dur_sec: float,
	freqs: Array,
	gain: float
) -> void:
	var total: int = buf.size()
	var start_i: int = int(round(start_sec * float(SAMPLE_RATE)))
	var count: int = maxi(1, int(round(dur_sec * float(SAMPLE_RATE))))
	var inv_sr: float = 1.0 / float(SAMPLE_RATE)
	var inv_cnt: float = 1.0 / float(count)
	var norm: float = gain / float(maxi(1, freqs.size()))

	for j in range(count):
		var t: float = float(j) * inv_cnt
		var atk: float = minf(1.0, float(j) / 180.0)
		var rel: float = minf(1.0, float(count - j) / 800.0)
		var env: float = atk * rel * exp(-1.75 * t)
		var tine: float = exp(-14.0 * t)
		var sec: float = float(j) * inv_sr
		# Gentle lo-fi tape wow wobble
		var wobble: float = 1.0 + 0.0022 * sin(TAU * 1.4 * sec)
		var s: float = 0.0
		for f in freqs:
			var w: float = TAU * float(f) * wobble * sec
			s += sin(w) * 0.76 + sin(w * 2.0) * 0.14 + sin(w * 3.0) * (0.22 * tine)
		var idx: int = (start_i + j) % total
		buf[idx] += s * env * norm


func _mix_boss_lead(
	buf: PackedFloat32Array,
	start_sec: float,
	dur_sec: float,
	freq: float,
	gain: float
) -> void:
	var total: int = buf.size()
	var start_i: int = int(round(start_sec * float(SAMPLE_RATE)))
	var count: int = maxi(1, int(round(dur_sec * float(SAMPLE_RATE))))
	var inv_sr: float = 1.0 / float(SAMPLE_RATE)
	var inv_cnt: float = 1.0 / float(count)
	var phase: float = 0.0
	var phase2: float = 0.0

	for j in range(count):
		var t: float = float(j) * inv_cnt
		var sec: float = float(j) * inv_sr
		var vib: float = 1.0 + 0.008 * sin(TAU * 6.2 * sec) * minf(1.0, t * 3.0)
		phase = fmod(phase + (freq * vib) * inv_sr, 1.0)
		phase2 = fmod(phase2 + (freq * 1.006 * vib) * inv_sr, 1.0)
		var atk: float = minf(1.0, float(j) / 65.0)
		var rel: float = minf(1.0, float(count - j) / 140.0)
		var env: float = atk * rel * (0.72 + 0.28 * exp(-3.0 * t))
		var s1: float = phase * 2.0 - 1.0
		var s2: float = 1.0 if phase2 < 0.35 else -1.0
		var raw: float = (s1 * 0.6 + s2 * 0.4) * 1.6
		var clipped: float = raw / (1.0 + absf(raw))
		var idx: int = (start_i + j) % total
		buf[idx] += clipped * env * gain


func _mix_kick(buf: PackedFloat32Array, start_sec: float, gain: float, punch_hz: float) -> void:
	var total: int = buf.size()
	var start_i: int = int(round(start_sec * float(SAMPLE_RATE)))
	var count: int = int(0.16 * float(SAMPLE_RATE))
	var inv_sr: float = 1.0 / float(SAMPLE_RATE)
	var inv_cnt: float = 1.0 / float(count)
	var phase: float = 0.0

	for j in range(count):
		var t: float = float(j) * inv_cnt
		var freq: float = 42.0 + (punch_hz - 42.0) * exp(-18.0 * t)
		phase += TAU * freq * inv_sr
		var env: float = exp(-6.8 * t) * (1.0 - t)
		var idx: int = (start_i + j) % total
		buf[idx] += sin(phase) * env * gain


func _mix_snare(buf: PackedFloat32Array, start_sec: float, gain: float, bright: bool) -> void:
	var total: int = buf.size()
	var start_i: int = int(round(start_sec * float(SAMPLE_RATE)))
	var count: int = int(0.15 * float(SAMPLE_RATE))
	var inv_sr: float = 1.0 / float(SAMPLE_RATE)
	var inv_cnt: float = 1.0 / float(count)
	var phase: float = 0.0
	var lp: float = 0.0
	var alpha: float = 0.62 if bright else 0.28

	for j in range(count):
		var t: float = float(j) * inv_cnt
		var body_f: float = lerpf(210.0, 120.0, t)
		phase += TAU * body_f * inv_sr
		var body: float = sin(phase) * exp(-11.0 * t) * 0.45
		var n: float = _next_noise()
		lp += (n - lp) * alpha
		var wire: float = lp * exp(-8.5 * t) * (0.75 if bright else 0.55)
		var idx: int = (start_i + j) % total
		buf[idx] += (body + wire) * (1.0 - t) * gain


func _mix_hihat(buf: PackedFloat32Array, start_sec: float, dur_sec: float, gain: float) -> void:
	var total: int = buf.size()
	var start_i: int = int(round(start_sec * float(SAMPLE_RATE)))
	var count: int = maxi(1, int(round(dur_sec * float(SAMPLE_RATE))))
	var inv_cnt: float = 1.0 / float(count)
	var prev: float = 0.0

	for j in range(count):
		var t: float = float(j) * inv_cnt
		var raw: float = _next_noise()
		# Simple 1-pole high-pass for crisp metallic shimmer
		var hp: float = raw - prev * 0.82
		prev = raw
		var env: float = exp(-7.5 * t) * (1.0 - t)
		var idx: int = (start_i + j) % total
		buf[idx] += hp * env * gain


func _mix_tabla(
	buf: PackedFloat32Array,
	start_sec: float,
	start_hz: float,
	end_hz: float,
	dur_sec: float,
	gain: float
) -> void:
	var total: int = buf.size()
	var start_i: int = int(round(start_sec * float(SAMPLE_RATE)))
	var count: int = maxi(1, int(round(dur_sec * float(SAMPLE_RATE))))
	var inv_sr: float = 1.0 / float(SAMPLE_RATE)
	var inv_cnt: float = 1.0 / float(count)
	var phase: float = 0.0

	for j in range(count):
		var t: float = float(j) * inv_cnt
		var freq: float = lerpf(start_hz, end_hz, 1.0 - exp(-5.0 * t))
		phase += TAU * freq * inv_sr
		var env: float = minf(1.0, float(j) / 45.0) * exp(-5.5 * t) * (1.0 - t)
		var slap: float = _next_noise() * exp(-32.0 * t) * 0.25
		var tone: float = sin(phase) * 0.78 + sin(phase * 1.52) * 0.22
		var idx: int = (start_i + j) % total
		buf[idx] += (tone + slap) * env * gain


func _finalize_wav(buf: PackedFloat32Array, lp_alpha: float, drive: float) -> AudioStreamWAV:
	var total: int = buf.size()
	# Warm one-pole low-pass + gentle soft-clip saturation
	# Warm up filter state from tail of loop so sample 0 wraps with zero discontinuity
	var lp: float = 0.0
	var warmup: int = mini(64, total)
	for w in range(warmup):
		lp += (buf[total - warmup + w] - lp) * lp_alpha

	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(total * 2)
	for i in range(total):
		lp += (buf[i] - lp) * lp_alpha
		var x: float = lp * drive
		# Smooth soft-clipper
		var shaped: float = x / (1.0 + absf(x) * 0.65)
		var v: int = clampi(int(shaped * 30000.0), -32768, 32767)
		bytes[i * 2] = v & 0xFF
		bytes[i * 2 + 1] = (v >> 8) & 0xFF

	var wav: AudioStreamWAV = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = total
	wav.data = bytes
	return wav
