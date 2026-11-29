extends SceneTree

const Main = preload("res://main.tscn")
const Combat = preload("res://scripts/combat.gd")
const SoundBank = preload("res://scripts/sound_bank.gd")
const Store = preload("res://scripts/run_store.gd")
const WEAPON_CUES := [&"sling", &"axe", &"spear", &"dart", &"bramble", &"hammer"]

var _failures := 0
var _scene: Control
var _bank: SoundBank


func _initialize() -> void:
	_verify.call_deferred()


func _verify() -> void:
	var folder := OS.get_temp_dir().path_join("wilderness-audio-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	if DisplayServer.get_name() != "headless" or DirAccess.make_dir_absolute(folder) != OK:
		printerr("Combat audio requires a headless engine and an isolated save directory.")
		quit(1)
		return
	_scene = Main.instantiate()
	_scene.hunt_path = folder.path_join("hunt.cfg")
	_scene.score_path = folder.path_join("score.cfg")
	_scene.preferences_path = folder.path_join("preferences.cfg")
	_scene.profile_path = folder.path_join("profile.cfg")
	_scene.tutorial_path = folder.path_join("tutorial.cfg")
	root.add_child(_scene)
	_scene.set_physics_process(false)
	_bank = _scene.sound_bank
	_verify_armor_cues()
	_verify_combat_events()
	_verify_forest_arrival_sound()
	_verify_priority_and_levels()
	await _verify_peak_limit()
	for path in [_scene.hunt_path, _scene.score_path, _scene.preferences_path, _scene.profile_path, _scene.tutorial_path]:
		Store.clear(path)
	_scene.free()
	await create_timer(0.22).timeout
	DirAccess.remove_absolute(folder)
	print("Combat audio: %d failure(s)." % _failures)
	quit(0 if _failures == 0 else 1)


func _verify_armor_cues() -> void:
	var game: Combat = _scene.game
	_setup_target(game, "sling")
	game.enemies[0].angle = PI
	game._fire(0.2)
	game._update_projectiles(0.3)
	var band := _bank._voices[&"armor_impact"]
	_check(band.stream == _bank._sounds[&"armor_deflect"], "A real frontal sling hit selects the armor clack.")

	_setup_target(game, "spear")
	game.enemies[0].angle = PI
	game._fire(0.2)
	_check(band.stream == _bank._sounds[&"armor_pierce"], "A spear through frontal armor selects the crack.")
	var blocked := _bank._sounds[&"armor_deflect"]
	var pierced := _bank._sounds[&"armor_pierce"]
	_check(blocked.data != pierced.data, "The two armor sounds use different PCM clips.")

	_bank._last_played.clear()
	_bank._play_at(&"armor_deflect", 1000)
	_bank._play_at(&"armor_pierce", 1020)
	_check(band.stream == blocked and _bank._last_played[&"armor_impact"] == 1000,
		"Hits in the same burst share one bounded armor voice.")
	_bank._play_at(&"armor_pierce", 1200)
	_check(band.stream == pierced, "A new impact can play the other armor sound after the debounce.")


func _verify_combat_events() -> void:
	var game: Combat = _scene.game
	var heard := {}
	for cue: StringName in WEAPON_CUES:
		_setup_target(game, String(cue))
		game._fire(0.2)
		var sample := _bank._voices[cue].stream as AudioStreamWAV
		_check(sample != null and sample == _bank._sounds[cue] and sample.data.size() > 0,
			"A real attack selects its weapon family clip: " + cue)
		if sample != null:
			heard[hash(sample.data)] = true
	_check(heard.size() == WEAPON_CUES.size(), "All six weapon clips contain different PCM.")

	_setup_target(game, "bramble")
	game._fire(0.2)
	if _check(game.zones.size() == 1, "The bramble fixture fires a real seed."):
		var travel := game.zones[0].flight_time
		game._update_zones(travel * 0.75)
		_check(not _bank._last_played.has(&"bramble_land"), "An airborne seed stays silent after its throw.")
		game._update_zones(travel * 0.30)
		_check(_bank._last_played.has(&"bramble_land"), "The seed gets a separate real landing sound.")

	_setup_target(game, "bramble_pod")
	game._fire(0.2)
	if _check(game.zones.size() == 1, "The pouch fixture fires a real seed."):
		var pod := game.zones[0]
		game._update_zones(pod.flight_left + 0.05)
		_check(_bank._last_played.has(&"bramble_land") and not _bank._last_played.has(&"bramble_trigger"),
			"The seed lands while the separate trigger remains silent during arming.")
		game._update_zones(pod.arming + 0.01)
		var trigger := _bank._voices[&"bramble_trigger"].stream as AudioStreamWAV
		var landing := _bank._sounds[&"bramble_land"]
		_check(trigger == _bank._sounds[&"bramble_trigger"] and trigger.data != landing.data,
			"The real activation plays a different clip from landing.")

	_setup_target(game, "hammer_ripple")
	game._fire(0.2)
	_check(not _bank._last_played.has(&"aftershock"), "Queuing a hammer echo does not play it early.")
	game._update_pending_strikes(0.60)
	_check(_bank._last_played.has(&"aftershock"), "The resolved aftershock has its own sound.")

	game.drops.append(Combat.Drop.new(game.player.position, 1))
	game._collect_drops()
	_check(_bank._last_played.has(&"pickup"), "Collecting a real material plays feedback.")
	game._enter_camp()
	game.materials = 90
	var feedback: Array[StringName] = []
	game.cue_played.connect(func(cue: StringName): feedback.append(cue))
	game.player.hp -= 8
	_check(game.buy_offer(0) and not game.buy_offer(0) and game.heal() and not game.heal()
		and game.upgrade_weapon(0) and game.sell_weapon(1),
		"Camp fixture performs real transactions and rejects repeated purchases.")
	_check(feedback == [&"trade", &"heal", &"upgrade", &"trade"],
		"Only accepted transactions emit the corresponding confirmation.")


func _setup_target(game: Combat, weapon: String) -> void:
	game.start(0, 0)
	game.hazards.clear()
	game.weapons.assign([weapon, "", "", ""])
	game._spawn_enemy(game.player.position + Vector2(52, 0), Combat.EnemyKind.HORNBACK)
	_bank._last_played.clear()


func _verify_forest_arrival_sound() -> void:
	var game: Combat = _scene.game
	game.rng.seed = 27480
	game.start(0, 1)
	_bank._last_played.clear()
	game._plan_spawn()
	_check(game.spawns.size() == 1 and _bank._last_played.has(&"forest_rustle"),
		"A planned Forest arrival emits a leaf rustle before the beast enters.")
	var rustle := _bank._sounds[&"forest_rustle"]
	_check(_bank._voices[&"forest_rustle"].stream == rustle
		and rustle.data != _bank._sounds[&"beast_warning"].data,
		"The bush warning has a distinct sample and voice.")
	_bank._last_played.clear()
	_bank._play_at(&"forest_rustle", 1000)
	_bank._play_at(&"forest_rustle", 1075)
	_check(_bank._last_played[&"forest_rustle"] == 1000, "Closely spaced arrivals share a bounded rustle.")
	game.start(0, 0)
	_bank._last_played.clear()
	game._plan_spawn()
	_check(game.spawns.size() == 1 and game.spawns[0].entrance_heading == Vector2.ZERO
		and not _bank._last_played.has(&"forest_rustle"), "The Dry Valley keeps its own arrival cue.")


func _verify_priority_and_levels() -> void:
	_bank._last_played.clear()
	_bank.set_music_volume(60)
	var variants := {}
	for region in range(SoundBank.BOSS_VOICES.size()):
		_bank.set_music_state(region, true)
		_bank._play_at(&"boss_warning", 2000 + region * 600)
		var warning := _bank._voices[&"boss_warning"].stream as AudioStreamWAV
		if _check(warning == _bank._sounds[SoundBank.BOSS_VOICES[region]], "The chosen ground selects its boss warning."):
			variants[hash(warning.data)] = true
	_check(variants.size() == 4, "All four bosses have distinct warning waveforms.")

	var danger := _bank._voices[&"boss_warning"].stream
	_bank._play_at(&"fissure_warning", 4000)
	_bank._play_at(&"fissure_warning", 4010)
	_check(_bank._last_played[&"fissure_warning"] == 4000, "Simultaneous fissures produce one cue, without an amplitude pileup.")
	_bank._play_at(&"fissure_warning", 4250)
	_bank._play_at(&"damage", 4250)
	for cue in [&"sling", &"dart", &"hammer", &"bramble", &"kill", &"pickup", &"beast_warning", &"elite_warning"]:
		_bank._play_at(cue, 4250)
	_check(_bank._voices[&"boss_warning"].stream == danger and _bank._last_played[&"fissure_warning"] == 4250
		and _bank._voices[&"damage"].stream == _bank._sounds[&"damage"],
		"Weapon and crowd playback preserves boss, separately staggered terrain and injury channels.")
	_bank._process(0.06)
	_check(is_equal_approx(_bank._music.volume_linear, 0.60 * SoundBank.DUCK_GAIN),
		"A danger cue temporarily lowers music gain while preserving the slider level.")
	_bank._process(0.65)
	_bank._process(0.30)
	_check(is_equal_approx(_bank._music.volume_linear, 0.60), "Music returns to the saved level.")
	_bank._play_at(&"damage", 5000)
	_bank._process(0.06)
	_bank.set_volume(0)
	_bank._play_at(&"damage", 5125)
	_check(_bank._last_played.is_empty() and is_equal_approx(_bank._music.volume_linear, 0.60)
		and _bank._music.playing, "Muting effects stops cues and restores independent music playback.")
	_bank.set_music_volume(0)


func _verify_peak_limit() -> void:
	var effect_index := AudioServer.get_bus_effect_count(0)
	var limiter := AudioServer.get_bus_effect(0, 0) as AudioEffectHardLimiter if effect_index > 0 else null
	if not _check(limiter != null and AudioServer.is_bus_effect_enabled(0, 0), "Game output uses its enabled peak limiter."):
		return
	var capture := AudioEffectCapture.new()
	AudioServer.add_bus_effect(0, capture)
	var clip := AudioStreamWAV.new()
	clip.format = AudioStreamWAV.FORMAT_16_BITS
	clip.mix_rate = 22050
	var samples := PackedByteArray()
	samples.resize(2 * 6615)
	for index in range(6615):
		samples.encode_s16(index * 2, roundi(sin(index * TAU / 80.0) * 0.80 * 32767.0))
	clip.data = samples
	var sources: Array[AudioStreamPlayer] = []
	for _voice in range(2):
		var source := AudioStreamPlayer.new()
		source.stream = clip
		root.add_child(source)
		source.play()
		sources.append(source)
	# The silent driver supplies audio in blocks on its own thread.
	var deadline := Time.get_ticks_msec() + 2000
	while capture.get_frames_available() < 4096 and Time.get_ticks_msec() < deadline:
		await create_timer(0.04).timeout
	var frames := capture.get_buffer(capture.get_frames_available())
	var peak := 0.0
	for frame: Vector2 in frames:
		peak = maxf(peak, maxf(absf(frame.x), absf(frame.y)))
	_check(frames.size() > 1000 and peak > 0.80 and peak <= db_to_linear(limiter.ceiling_db) + 0.003,
		"Two loud voices are limited in the captured mix, peak %.4f across %d frames." % [peak, frames.size()])
	print("Captured output peak: %.4f." % peak)
	AudioServer.remove_bus_effect(0, effect_index)
	for source in sources:
		source.free()


func _check(condition: bool, message: String) -> bool:
	if not condition:
		_failures += 1
		printerr(message)
	return condition
