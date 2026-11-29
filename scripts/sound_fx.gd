extends Node
class_name SoundFX
## Sintetizador procedural de efectos de sonido (WAV en memoria, sin archivos externos).
## Genera sonidos nitidos de disparo, hitmarker, eliminacion, dash, salto, compra y victoria.

const SAMPLE_RATE := 22050

var _streams: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []
var _next_player := 0
var _enabled := true


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		_enabled = false
		return

	# Pool de 12 reproductores simultaneos para evitar cortes
	for i in range(12):
		var p := AudioStreamPlayer.new()
		p.volume_db = -6.0
		add_child(p)
		_players.append(p)

	_streams["shoot_0"] = _synth_sweep(0.11, 760.0, 190.0, 0.35, true)
	_streams["shoot_1"] = _synth_sweep(0.08, 1080.0, 320.0, 0.32, true)
	_streams["shoot_2"] = _synth_sweep(0.14, 520.0, 110.0, 0.42, true)
	_streams["shoot_3"] = _synth_chord([880.0, 1320.0], 0.16, 0.36, true)
	_streams["hit"] = _synth_sweep(0.045, 1900.0, 1450.0, 0.30, false)
	_streams["kill"] = _synth_two_tone(660.0, 990.0, 0.09, 0.14, 0.36)
	_streams["hurt"] = _synth_sweep(0.16, 210.0, 68.0, 0.45, true)
	_streams["jump"] = _synth_sweep(0.12, 220.0, 520.0, 0.25, false)
	_streams["jumppad"] = _synth_sweep(0.28, 260.0, 1120.0, 0.36, false)
	_streams["dash"] = _synth_noise_whoosh(0.18, 0.34)
	_streams["buy"] = _synth_two_tone(523.0, 784.0, 0.08, 0.14, 0.34)
	_streams["victory"] = _synth_chord([523.25, 659.25, 783.99, 1046.5], 0.55, 0.32, false)
	_streams["click"] = _synth_sweep(0.035, 1100.0, 800.0, 0.22, false)


func play(sfx_name: String, pitch_jitter: float = 0.06, vol_offset_db: float = 0.0) -> void:
	if not _enabled or not _streams.has(sfx_name) or _players.is_empty():
		return
	var p := _players[_next_player % _players.size()]
	_next_player += 1
	p.stream = _streams[sfx_name]
	p.pitch_scale = 1.0 + randf_range(-pitch_jitter, pitch_jitter)
	p.volume_db = -6.0 + vol_offset_db
	p.play()


func _make_wav(samples: PackedByteArray) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = samples
	return wav


func _write_i16(buf: PackedByteArray, idx: int, val: float) -> void:
	var s := clampi(int(val * 32767.0), -32767, 32767)
	buf[idx * 2] = s & 0xFF
	buf[idx * 2 + 1] = (s >> 8) & 0xFF


func _synth_sweep(duration: float, f_start: float, f_end: float, amp: float, add_punch: bool) -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * duration)
	var buf := PackedByteArray()
	buf.resize(count * 2)
	var phase := 0.0
	for i in range(count):
		var t := float(i) / float(count)
		var freq := lerpf(f_start, f_end, pow(t, 0.7))
		phase += TAU * freq / float(SAMPLE_RATE)
		var env := pow(1.0 - t, 1.8)
		var wave := sin(phase)
		if add_punch:
			wave = clampf(wave * 1.5, -1.0, 1.0) * 0.75 + randf_range(-0.25, 0.25) * (1.0 - t)
		_write_i16(buf, i, wave * env * amp)
	return _make_wav(buf)


func _synth_two_tone(f1: float, f2: float, d1: float, d2: float, amp: float) -> AudioStreamWAV:
	var c1 := int(SAMPLE_RATE * d1)
	var c2 := int(SAMPLE_RATE * d2)
	var total := c1 + c2
	var buf := PackedByteArray()
	buf.resize(total * 2)
	var phase := 0.0
	for i in range(total):
		var freq := f1 if i < c1 else f2
		var local_t := float(i) / float(c1) if i < c1 else float(i - c1) / float(c2)
		phase += TAU * freq / float(SAMPLE_RATE)
		var env := (1.0 - local_t)
		var wave := sin(phase) * 0.75 + sin(phase * 2.0) * 0.25
		_write_i16(buf, i, wave * env * amp)
	return _make_wav(buf)


func _synth_chord(freqs: Array, duration: float, amp: float, with_sweep: bool) -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * duration)
	var buf := PackedByteArray()
	buf.resize(count * 2)
	var phases: Array[float] = []
	for _f in freqs:
		phases.append(0.0)
	for i in range(count):
		var t := float(i) / float(count)
		var env := pow(1.0 - t, 1.3)
		var sum := 0.0
		for j in range(freqs.size()):
			var f := float(freqs[j]) * (lerpf(1.0, 0.55, t) if with_sweep else 1.0)
			phases[j] += TAU * f / float(SAMPLE_RATE)
			sum += sin(phases[j])
		_write_i16(buf, i, (sum / float(freqs.size())) * env * amp)
	return _make_wav(buf)


func _synth_noise_whoosh(duration: float, amp: float) -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * duration)
	var buf := PackedByteArray()
	buf.resize(count * 2)
	var prev := 0.0
	for i in range(count):
		var t := float(i) / float(count)
		var env := sin(t * PI)
		var n := randf_range(-1.0, 1.0)
		prev = lerpf(prev, n, 0.22)
		_write_i16(buf, i, prev * env * amp)
	return _make_wav(buf)
