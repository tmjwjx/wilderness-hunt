extends Node

const SAMPLE_RATE := 22050
const CAMP_MUSIC = preload("res://assets/music/camp.wav")
const HUNT_MUSIC: Array[AudioStreamWAV] = [
	preload("res://assets/music/dry_valley.wav"),
	preload("res://assets/music/deep_forest.wav"),
	preload("res://assets/music/marsh.wav"),
	preload("res://assets/music/volcano.wav"),
]
const BOSS_VOICES := [&"boar_warning", &"ape_warning", &"greatjaw_warning", &"ashback_warning"]
const VOICE_GROUPS := {
	&"boar_warning": &"boss_warning", &"ape_warning": &"boss_warning",
	&"greatjaw_warning": &"boss_warning", &"ashback_warning": &"boss_warning",
	&"enemy_leap": &"enemy_impact", &"enemy_drop": &"enemy_impact", &"enemy_sweep": &"enemy_impact",
	&"trade": &"camp_feedback", &"heal": &"camp_feedback", &"upgrade": &"camp_feedback",
	&"wave": &"milestone", &"win": &"milestone", &"lose": &"milestone",
	&"armor_deflect": &"armor_impact", &"armor_pierce": &"armor_impact",
}
const REPEAT_MS := {
	&"kill": 120, &"pickup": 95, &"beast_warning": 240, &"elite_warning": 150,
	&"fissure_warning": 135, &"forest_rustle": 180, &"enemy_impact": 140, &"boss_warning": 120,
	&"armor_impact": 145,
}
const DUCK_CUES := [&"damage", &"boss_warning", &"elite_warning", &"fissure_warning"]
const DUCK_GAIN := 0.56
const DEFAULT_REPEAT_MS := 75
# Each layer specifies start and end pitch, length, peak gain, noise mix and delay.
const SOUNDS := {
	&"sling": [[190.0, 90.0, 0.080, 0.13, 0.66, 0.0], [640.0, 450.0, 0.028, 0.08, 0.83, 0.021]],
	&"dart": [[720.0, 390.0, 0.055, 0.12, 0.55, 0.0], [295.0, 170.0, 0.039, 0.08, 0.47, 0.013]],
	&"spear": [[319.0, 139.0, 0.088, 0.12, 0.64, 0.0], [890.0, 411.0, 0.039, 0.08, 0.42, 0.047]],
	&"axe": [[242.0, 130.0, 0.105, 0.14, 0.79, 0.0], [167.0, 71.0, 0.076, 0.14, 0.28, 0.037]],
	&"hammer": [[110.0, 47.0, 0.162, 0.20, 0.23, 0.018], [410.0, 208.0, 0.045, 0.11, 0.78, 0.0]],
	&"bramble": [[264.0, 349.0, 0.074, 0.10, 0.50, 0.0], [403.0, 315.0, 0.047, 0.07, 0.42, 0.029]],
	&"bramble_land": [[303.0, 100.0, 0.095, 0.11, 0.83, 0.0], [461.0, 268.0, 0.064, 0.075, 0.86, 0.025]],
	&"bramble_trigger": [[520.0, 156.0, 0.078, 0.12, 0.89, 0.0], [179.0, 84.0, 0.068, 0.09, 0.72, 0.037]],
	&"aftershock": [[87.0, 43.0, 0.144, 0.16, 0.40, 0.0]],
	&"armor_deflect": [[980.0, 610.0, 0.056, 0.095, 0.65, 0.0], [522.0, 412.0, 0.032, 0.049, 0.81, 0.036]],
	&"armor_pierce": [[600.0, 235.0, 0.065, 0.115, 0.83, 0.0], [198.0, 87.0, 0.095, 0.093, 0.51, 0.031]],
	&"kill": [[118.0, 54.0, 0.09, 0.075, 0.38, 0.0]],
	&"pickup": [[590.0, 440.0, 0.055, 0.083, 0.58, 0.0]],
	&"damage": [[144.0, 57.0, 0.195, 0.23, 0.28, 0.0], [533.0, 219.0, 0.049, 0.12, 0.71, 0.009]],
	&"beast_warning": [[440.0, 209.0, 0.114, 0.105, 0.56, 0.0]],
	&"forest_rustle": [[620.0, 430.0, 0.105, 0.10, 0.95, 0.0], [970.0, 510.0, 0.136, 0.10, 0.91, 0.052]],
	&"elite_warning": [[285.0, 168.0, 0.133, 0.17, 0.34, 0.0], [249.0, 117.0, 0.108, 0.15, 0.38, 0.084]],
	&"fissure_warning": [[862.0, 310.0, 0.169, 0.21, 0.77, 0.0], [155.0, 83.0, 0.16, 0.14, 0.38, 0.057]],
	&"boar_warning": [[126.0, 63.0, 0.28, 0.27, 0.24, 0.0], [345.0, 173.0, 0.12, 0.12, 0.47, 0.08]],
	&"ape_warning": [[220.0, 147.0, 0.14, 0.18, 0.39, 0.0], [186.0, 84.0, 0.21, 0.24, 0.46, 0.11]],
	&"greatjaw_warning": [[302.0, 102.0, 0.275, 0.21, 0.53, 0.0], [479.0, 221.0, 0.15, 0.14, 0.35, 0.049]],
	&"ashback_warning": [[89.0, 53.0, 0.32, 0.24, 0.39, 0.0], [590.0, 160.0, 0.16, 0.15, 0.71, 0.068]],
	&"enemy_leap": [[140.0, 75.0, 0.14, 0.15, 0.61, 0.0]],
	&"enemy_drop": [[164.0, 59.0, 0.17, 0.15, 0.52, 0.0], [615.0, 260.0, 0.049, 0.115, 0.72, 0.032]],
	&"enemy_sweep": [[339.0, 113.0, 0.13, 0.16, 0.81, 0.0]],
	&"trade": [[289.0, 207.0, 0.063, 0.12, 0.55, 0.0], [544.0, 413.0, 0.082, 0.10, 0.49, 0.047]],
	&"heal": [[240.0, 343.0, 0.14, 0.13, 0.24, 0.0], [345.0, 421.0, 0.16, 0.12, 0.24, 0.073]],
	&"upgrade": [[274.0, 204.0, 0.15, 0.14, 0.22, 0.0], [452.0, 410.0, 0.16, 0.13, 0.18, 0.075]],
	&"wave": [[146.0, 86.0, 0.22, 0.17, 0.13, 0.0]],
	&"win": [[236.0, 151.0, 0.45, 0.19, 0.12, 0.0]],
	&"lose": [[84.0, 46.0, 0.43, 0.21, 0.28, 0.0]],
}

var _volume := 1.0
var _music_volume := 0.45
var _region := 0
var _sounds: Dictionary[StringName, AudioStreamWAV] = {}
var _voices: Dictionary[StringName, AudioStreamPlayer] = {}
var _last_played: Dictionary[StringName, int] = {}
var _music: AudioStreamPlayer
var _music_source: AudioStreamWAV
var _duck_left := 0.0
var _music_gain := 1.0


func _ready() -> void:
	_music = AudioStreamPlayer.new()
	_music.volume_linear = _music_volume
	add_child(_music)
	for cue: StringName in SOUNDS:
		_sounds[cue] = _synthesize(SOUNDS[cue])
		var group := StringName(VOICE_GROUPS.get(cue, cue))
		if not _voices.has(group):
			var voice := AudioStreamPlayer.new()
			add_child(voice)
			_voices[group] = voice
	set_process(false)


func play(cue: StringName) -> void:
	_play_at(cue, Time.get_ticks_msec())


func play_attack(family: StringName, _direction: Vector2, _slot: int) -> void:
	play(family)


func play_pickup(_at: Vector2, amount: int) -> void:
	if amount > 0:
		play(&"pickup")


func _play_at(cue: StringName, now: int) -> void:
	if _volume <= 0.0:
		return
	var sample := StringName(BOSS_VOICES[_region]) if cue == &"boss_warning" else cue
	if not _sounds.has(sample):
		return
	var group := StringName(VOICE_GROUPS.get(sample, sample))
	var interval := int(REPEAT_MS.get(group, DEFAULT_REPEAT_MS))
	if now - _last_played.get(group, -interval) < interval:
		return
	_last_played[group] = now
	var voice := _voices[group]
	voice.stream = _sounds[sample]
	voice.play()
	if cue in DUCK_CUES:
		_duck_left = maxf(_duck_left, voice.stream.get_length() + 0.075)
		set_process(true)


func set_volume(percent: int) -> void:
	_volume = clampf(float(percent) / 100.0, 0.0, 1.0)
	for voice in _voices.values():
		voice.volume_linear = _volume
		if _volume <= 0.0:
			voice.stop()
	if _volume <= 0.0:
		_last_played.clear()
		_reset_duck()


func set_music_volume(percent: int) -> void:
	_music_volume = clampf(float(percent) / 100.0, 0.0, 1.0)
	_apply_music_gain()
	_sync_music()


func set_music_state(region: int, fighting: bool) -> void:
	_region = clampi(region, 0, HUNT_MUSIC.size() - 1)
	var source: AudioStreamWAV = CAMP_MUSIC
	if fighting and region >= 0 and region < HUNT_MUSIC.size():
		source = HUNT_MUSIC[region]
	if source != _music_source:
		if not fighting:
			_reset_duck()
		_music_source = source
		var loop := source.duplicate() as AudioStreamWAV
		loop.loop_begin = 0
		loop.loop_end = roundi(loop.get_length() * loop.mix_rate)
		loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
		_music.stream = loop
	_sync_music()


func _sync_music() -> void:
	if _music_volume <= 0.0:
		_music.stop()
	elif _music.stream != null and not _music.playing:
		_music.play()


func _process(delta: float) -> void:
	var target := DUCK_GAIN if _duck_left > 0.0 else 1.0
	var speed := 11.0 if _duck_left > 0.0 else 1.8
	_duck_left = maxf(0.0, _duck_left - delta)
	_music_gain = move_toward(_music_gain, target, speed * delta)
	_apply_music_gain()
	if _duck_left <= 0.0 and _music_gain == 1.0:
		set_process(false)


func _reset_duck() -> void:
	_duck_left = 0.0
	_music_gain = 1.0
	_apply_music_gain()
	set_process(false)


func _apply_music_gain() -> void:
	_music.volume_linear = _music_volume * _music_gain


func _synthesize(layers: Array) -> AudioStreamWAV:
	var mix := PackedFloat32Array()
	var rng := RandomNumberGenerator.new()
	rng.seed = 92
	for layer: Array in layers:
		_mix_layer(mix, layer, rng)
	var samples := PackedByteArray()
	samples.resize(mix.size() * 2)
	for i in range(mix.size()):
		samples.encode_s16(i * 2, roundi(clampf(mix[i], -1.0, 1.0) * 32767.0))
	var sample := AudioStreamWAV.new()
	sample.format = AudioStreamWAV.FORMAT_16_BITS
	sample.mix_rate = SAMPLE_RATE
	sample.data = samples
	return sample


func _mix_layer(mix: PackedFloat32Array, layer: Array, rng: RandomNumberGenerator) -> void:
	var length := roundi(SAMPLE_RATE * float(layer[2]))
	var offset := roundi(SAMPLE_RATE * float(layer[5]))
	if offset + length > mix.size():
		mix.resize(offset + length)
	var start := float(layer[0])
	var ratio := float(layer[1]) / start
	var gain := float(layer[3])
	var roughness := float(layer[4])
	var phase := 0.0
	var noise := 0.0
	for i in range(length):
		var progress := float(i) / length
		var frequency := start * pow(ratio, progress)
		phase += TAU * frequency / SAMPLE_RATE
		noise = lerpf(noise, rng.randf_range(-1.0, 1.0), 0.35)
		var tone := sin(phase) * 0.86 + sin(phase * 2.76) * 0.14
		var wave := tone * (1.0 - roughness) + noise * roughness * (1.0 - progress)
		var attack := minf(i / 65.0, 1.0)
		var envelope := attack * pow(1.0 - progress, 2.0)
		mix[offset + i] += wave * gain * envelope
