## Synthesized Dual-Tone Vehicle Horn (Placeholder AudioStreamWAV).
## Supports tap-to-honk and hold-to-honk without audio overlap or sound spam.
class_name StreetHorn
extends AudioStreamPlayer3D

const SAMPLE_RATE := 22050
const DURATION_SEC := 1.0
const FREQ_A := 415.0
const FREQ_B := 523.25 # Crisp dual-tone automotive klaxon interval
const MIN_RETRIGGER_SEC := 0.12

var _is_honking: bool = false
var _last_start_ms: int = 0


func _ready() -> void:
	name = "VehicleHorn"
	unit_size = 6.0
	max_distance = 45.0
	volume_db = -7.0
	stream = _build_dual_tone_wav()


func set_honk_pressed(pressed: bool) -> void:
	if pressed and not _is_honking:
		var now_ms := Time.get_ticks_msec()
		if now_ms - _last_start_ms >= int(MIN_RETRIGGER_SEC * 1000.0):
			_last_start_ms = now_ms
			_is_honking = true
			if not playing:
				play()
	elif not pressed and _is_honking:
		_is_honking = false
		if playing:
			stop()


func is_honking() -> bool:
	return _is_honking and playing


func _build_dual_tone_wav() -> AudioStreamWAV:
	var sample_count := int(SAMPLE_RATE * DURATION_SEC)
	var data := PackedByteArray()
	data.resize(sample_count * 2)

	for i in range(sample_count):
		var t := float(i) / float(SAMPLE_RATE)
		# Soft brassy dual-tone wave with gentle 2nd harmonic
		var s_a := sin(TAU * FREQ_A * t) + 0.25 * sin(TAU * FREQ_A * 2.0 * t)
		var s_b := sin(TAU * FREQ_B * t) + 0.22 * sin(TAU * FREQ_B * 2.0 * t)
		var env := 1.0
		if t < 0.025:
			env = t / 0.025
		var sample_f := clampf((s_a + s_b) * 0.30 * env, -0.95, 0.95)
		var sample_i := int(roundf(sample_f * 32767.0))
		data.encode_s16(i * 2, sample_i)

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = int(0.08 * SAMPLE_RATE)
	wav.loop_end = int(0.88 * SAMPLE_RATE)
	wav.data = data
	return wav
