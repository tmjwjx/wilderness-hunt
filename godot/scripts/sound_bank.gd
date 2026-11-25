extends Node

const SAMPLE_RATE := 22050
const TONES := {
	&"wave": [146.0, 86.0, 0.22, 0.17, 0.13],
	&"shot": [184.0, 86.0, 0.065, 0.12, 0.78],
	&"kill": [118.0, 54.0, 0.11, 0.17, 0.38],
	&"damage": [106.0, 50.0, 0.18, 0.22, 0.43],
	&"upgrade": [274.0, 204.0, 0.24, 0.16, 0.12],
	&"win": [236.0, 151.0, 0.45, 0.19, 0.12],
	&"lose": [84.0, 46.0, 0.43, 0.21, 0.28],
}

var _volume := 1.0
var _sounds: Dictionary[StringName, AudioStreamWAV] = {}
var _voices: Array[AudioStreamPlayer] = []
var _next_voice := 0


func _ready() -> void:
	for cue in TONES:
		var spec: Array = TONES[cue]
		_sounds[cue] = _synthesize(spec[0], spec[1], spec[2], spec[3], spec[4])
	for i in range(5):
		var voice := AudioStreamPlayer.new()
		add_child(voice)
		_voices.append(voice)


func play(cue: StringName) -> void:
	if _volume <= 0.0:
		return
	var voice := _voices[_next_voice]
	_next_voice = (_next_voice + 1) % _voices.size()
	voice.stream = _sounds[cue]
	voice.play()


func set_volume(percent: int) -> void:
	_volume = float(percent) / 100.0
	for voice in _voices:
		voice.volume_linear = _volume
		if _volume <= 0.0:
			voice.stop()


func _synthesize(start: float, end: float, duration: float, volume: float, roughness: float) -> AudioStreamWAV:
	var samples := PackedByteArray()
	var length := int(SAMPLE_RATE * duration)
	samples.resize(length * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 92
	var phase := 0.0
	var noise := 0.0
	for i in range(length):
		var progress := float(i) / length
		var frequency := start * pow(end / start, progress)
		phase += TAU * frequency / SAMPLE_RATE
		noise = lerpf(noise, rng.randf_range(-1.0, 1.0), 0.35)
		var tone := sin(phase) * 0.86 + sin(phase * 2.76) * 0.14
		var wave := tone * (1.0 - roughness) + noise * roughness * (1.0 - progress)
		var attack := minf(i / 65.0, 1.0)
		var envelope := attack * pow(1.0 - progress, 2.0)
		samples.encode_s16(i * 2, int(wave * volume * envelope * 32767.0))
	var sample := AudioStreamWAV.new()
	sample.format = AudioStreamWAV.FORMAT_16_BITS
	sample.mix_rate = SAMPLE_RATE
	sample.data = samples
	return sample
