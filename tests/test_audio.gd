extends "case_base.gd"

const Audio = preload("res://game/audio.gd")
const Settings = preload("res://game/settings.gd")
const Ambience = preload("res://game/ambience.gd")

func test_bussen_en_volumes() -> void:
	Audio.ensure_buses()
	for b in [Audio.BUS_MUSIC, Audio.BUS_SFX, Audio.BUS_AMB]:
		assert_true(AudioServer.get_bus_index(b) >= 0, "bus %s bestaat" % b)
		assert_eq(AudioServer.get_bus_send(AudioServer.get_bus_index(b)), &"Master", "bus %s gaat naar Master" % b)
	Audio.set_bus_linear(Audio.BUS_MUSIC, 0.5)
	assert_true(absf(Audio.bus_linear(Audio.BUS_MUSIC) - 0.5) < 0.001, "muziekvolume 0.5")
	Audio.set_bus_linear(Audio.BUS_SFX, 0.0)
	assert_eq(Audio.bus_linear(Audio.BUS_SFX), 0.0, "volume 0 = gedempt")
	# instellingen zetten alle bussen
	var old := [Settings.music_volume, Settings.sfx_volume, Settings.amb_volume]
	Settings.music_volume = 0.25
	Settings.sfx_volume = 0.75
	Settings.amb_volume = 0.4
	Settings._apply_volume()
	assert_true(absf(Audio.bus_linear(Audio.BUS_MUSIC) - 0.25) < 0.001, "muziek uit instellingen")
	assert_true(absf(Audio.bus_linear(Audio.BUS_SFX) - 0.75) < 0.001, "effecten uit instellingen")
	assert_true(absf(Audio.bus_linear(Audio.BUS_AMB) - 0.4) < 0.001, "omgeving uit instellingen")
	Settings.music_volume = old[0]
	Settings.sfx_volume = old[1]
	Settings.amb_volume = old[2]
	Settings._apply_volume()

func test_geluiden_aanwezig_en_loops() -> void:
	for n in ["chip_click", "chip_stack", "chip_slide", "chip_collect", "card_deal", "card_flip", "card_slide", "shuffle", "chip_bet", "chip_call", "chip_push", "chips_land", "chip_pile",
			"card_muck", "turn_cue", "time_warn", "time_tick", "amb_hull", "amb_rigging", "amb_lounge",
			"knock", "ui_hover", "ui_click", "ui_turn", "ui_win", "allin", "gull", "creak", "lantern", "amb_sea", "amb_wind", "music_lounge"]:
		assert_true(Audio.stream(n) != null, "geluid %s" % n)
	for n in ["amb_sea", "amb_wind", "amb_hull", "amb_rigging", "amb_lounge", "lantern", "music_lounge"]:
		var s: AudioStreamWAV = Audio.stream(n)
		assert_eq(s.loop_mode, AudioStreamWAV.LOOP_FORWARD, "%s loopt" % n)
	assert_true(Audio.stream("bestaat_niet") == null, "onbekend geluid geeft null")

func test_snelle_animaties() -> void:
	var old := Settings.fast_anim
	Settings.fast_anim = false
	assert_eq(Settings.anim_factor(), 1.0)
	Settings.fast_anim = true
	assert_true(Settings.anim_factor() < 0.7, "snelle animaties zijn korter")
	Settings.fast_anim = old

# ------------------------------------------------------------------ geluidslagen (audio-layers)

const REQUIRED_EVENTS := ["deal", "card_flip", "card_muck", "shuffle", "chip_bet", "chip_call", "chip_allin", "chip_sweep",
		"chip_collect", "chips_land", "chip_pile", "chip_fiddle", "knock", "turn_cue", "time_warn", "time_tick", "allin_sting", "win"]

func test_elke_gebeurtenis_heeft_een_geluid() -> void:
	for ev in REQUIRED_EVENTS:
		assert_true(Audio.EVENTS.has(ev), "gebeurtenis %s staat in EVENTS" % ev)
	for ev in Audio.EVENTS:
		var e: Dictionary = Audio.EVENTS[ev]
		assert_true(Audio.stream(e["sound"]) != null, "gebeurtenis %s heeft geluid %s" % [ev, e["sound"]])
		assert_true(float(e["db"]) < 0.0, "gebeurtenis %s niet te hard" % ev)
	Audio.tracing = true
	Audio.trace.clear()
	for ev in REQUIRED_EVENTS:
		var ok: bool = Audio.event(ev)
		assert_true(ok, "event(%s) is bekend" % ev)
		ok = Audio.event_at(null, Vector3.ZERO, ev)
		assert_true(ok, "event_at(%s) is bekend" % ev)
	assert_eq(Audio.trace.size(), REQUIRED_EVENTS.size() * 2, "elke aanroep is vastgelegd")
	assert_true(not Audio.event("bestaat_niet"), "onbekende gebeurtenis geeft false")
	Audio.tracing = false
	Audio.trace.clear()

func test_gebeurtenissen_in_tafelweergave_zijn_bekend() -> void:
	var src := FileAccess.get_file_as_string("res://game/table_view.gd")
	assert_true(src != "", "table_view.gd leesbaar")
	var re := RegEx.new()
	re.compile("\"([a-z_]+)\"")
	var found := 0
	for line in src.split("\n"):
		if not (line.contains("Audio.event") or line.contains("bet_ev :=") or line.contains("_fly(bt, burn")):
			continue
		for m in re.search_all(line):
			var name: String = m.get_string(1)
			if name == "t" or name == "call" or name == "allin" or name == "cards" or name == "bet_pos" or name == "stack_pos" or name == "theta":
				continue
			found += 1
			assert_true(Audio.EVENTS.has(name), "table_view gebruikt bekende gebeurtenis %s" % name)
	assert_true(found >= 10, "table_view roept gebeurtenissen aan (%d)" % found)

func test_mute_zet_alles_stil() -> void:
	var master := AudioServer.get_bus_index("Master")
	var was := AudioServer.is_bus_mute(master)
	Settings.apply_test_mode(true)
	assert_true(AudioServer.is_bus_mute(master), "--mute dempt de Master-bus (alle andere bussen sturen daarheen)")
	for b in [Audio.BUS_MUSIC, Audio.BUS_SFX, Audio.BUS_AMB, Audio.BUS_VOICE]:
		assert_eq(AudioServer.get_bus_send(AudioServer.get_bus_index(b)), &"Master", "bus %s via Master" % b)
	AudioServer.set_bus_mute(master, was)

func test_ambience_volgt_tijd_van_de_dag() -> void:
	assert_eq(Ambience.day_factor(-20.0), 0.0, "nacht")
	assert_eq(Ambience.day_factor(30.0), 1.0, "dag")
	assert_true(Ambience.day_factor(3.0) > 0.0 and Ambience.day_factor(3.0) < 1.0, "schemer ligt ertussen")
	for n in Ambience.LAYERS:
		assert_true(Audio.stream(n) != null, "laag %s heeft een loop" % n)
	assert_true(Ambience.layer_db("amb_lounge", 0.0) > Ambience.layer_db("amb_lounge", 1.0) + 6.0, "lounge luider bij nacht")
	assert_true(Ambience.layer_db("amb_wind", 1.0) > Ambience.layer_db("amb_wind", 0.0), "wind sterker overdag")
	assert_true(Ambience.layer_db("amb_rigging", 0.0) > Ambience.layer_db("amb_rigging", 1.0), "tuigage hoorbaarder bij nacht")
	for n in Ambience.LAYERS:
		for d in [0.0, 0.5, 1.0]:
			assert_true(Ambience.layer_db(n, d) < -5.0, "laag %s zacht genoeg" % n)

func test_geluidscode_raakt_de_microfoon_niet() -> void:
	for p in ["res://game/audio.gd", "res://game/ambience.gd", "res://tools/make_audio.gd"]:
		assert_true(not FileAccess.get_file_as_string(p).contains("Microphone"), "%s gebruikt geen microfoon" % p)
