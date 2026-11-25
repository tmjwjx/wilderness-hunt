extends Node

const SAMPLE_RATE := 22050
const CAMP_MUSIC = preload("res://assets/music/camp.wav")
const HUNT_MUSIC: Array[AudioStreamWAV] = [
	preload("res://assets/music/dry_valley.wav"),
	preload("res://assets/music/deep_forest.wav"),
	preload("res://assets/music/marsh.wav"),
	preload("res://assets/music/volcano.wav"),
]
const EFFECT_VOICES := 5
const WARNING_VOICES := 2
const WARNING_CUES := [&"boss_warning", &"elite_warning", &"fissure_warning"]
const TONES := {
	&"wave": [146.0, 86.0, 0.22, 0.17, 0.13],
	&"shot": [184.0, 86.0, 0.065, 0.12, 0.78],
	&"kill": [118.0, 54.0, 0.11, 0.17, 0.38],
	&"damage": [106.0, 50.0, 0.18, 0.22, 0.43],
	&"upgrade": [274.0, 204.0, 0.24, 0.16, 0.12],
	&"win": [236.0, 151.0, 0.45, 0.19, 0.12],
	&"lose": [84.0, 46.0, 0.43, 0.21, 0.28],
	&"boss_warning": [112.0, 63.0, 0.28, 0.32, 0.30],
	&"elite_warning": [256.0, 125.0, 0.15, 0.25, 0.19],
	&"fissure_warning": [670.0, 192.0, 0.18, 0.30, 0.72],
}

var _volume := 1.0
var _sounds: Dictionary[StringName, AudioStreamWAV] = {}
var _voices: Array[AudioStreamPlayer] = []
var _next_voice := 0
var _next_warning := 0
var _music: AudioStreamPlayer
var _music_source: AudioStreamWAV


func _ready() -> void:
	_music = AudioStreamPlayer.new()
	_music.volume_linear = 0.45
	add_child(_music)
	for cue in TONES:
		var spec: Array = TONES[cue]
		_sounds[cue] = _synthesize(spec[0], spec[1], spec[2], spec[3], spec[4])
	for i in range(EFFECT_VOICES + WARNING_VOICES):
		var voice := AudioStreamPlayer.new()
		add_child(voice)
		_voices.append(voice)


func play(cue: StringName) -> void:
	if _volume <= 0.0:
		return
	var voice: AudioStreamPlayer
	if cue in WARNING_CUES:
		voice = _voices[EFFECT_VOICES + _next_warning]
		_next_warning = (_next_warning + 1) % WARNING_VOICES
	else:
		voice = _voices[_next_voice]
		_next_voice = (_next_voice + 1) % EFFECT_VOICES
	voice.stream = _sounds[cue]
	voice.play()


func set_volume(percent: int) -> void:
	_volume = clampf(float(percent) / 100.0, 0.0, 1.0)
	for voice in _voices:
		voice.volume_linear = _volume
		if _volume <= 0.0:
			voice.stop()


func set_music_volume(percent: int) -> void:
	_music.volume_linear = clampf(float(percent) / 100.0, 0.0, 1.0)
	_sync_music()


func set_music_state(region: int, fighting: bool) -> void:
	var source: AudioStreamWAV = CAMP_MUSIC
	if fighting and region >= 0 and region < HUNT_MUSIC.size():
		source = HUNT_MUSIC[region]
	if source != _music_source:
		_music_source = source
		var loop := source.duplicate() as AudioStreamWAV
		loop.loop_begin = 0
		loop.loop_end = roundi(loop.get_length() * loop.mix_rate)
		loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
		_music.stream = loop
	_sync_music()


func _sync_music() -> void:
	if _music.volume_linear <= 0.0:
		_music.stop()
	elif _music.stream != null and not _music.playing:
		_music.play()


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
