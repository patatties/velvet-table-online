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
	Audio.reset_audio_state()
	Audio.tracing = true
	var played := 0
	for ev in REQUIRED_EVENTS:
		var ok: bool = Audio.event(ev)
		assert_true(ok, "event(%s) is bekend" % ev)
		if ok:
			played += 1
		ok = Audio.event_at(null, Vector3.ZERO, ev)
		assert_true(ok or Audio.MIN_GAP.has(ev), "event_at(%s) is bekend" % ev)
		if ok:
			played += 1
	# de tweede aanroep vlak na elkaar valt voor de gedoseerde geluiden (chip_fiddle, knock) af
	assert_eq(Audio.trace.size(), played, "alleen wat echt klinkt is vastgelegd")
	assert_eq(played, REQUIRED_EVENTS.size() * 2 - 2, "gedoseerde geluiden vielen de tweede keer af")
	assert_true(int(Audio.skipped.get("chip_fiddle", 0)) >= 1 and int(Audio.skipped.get("knock", 0)) >= 1, "overgeslagen geteld")
	Audio.reset_audio_state()
	assert_true(not Audio.event("bestaat_niet"), "onbekende gebeurtenis geeft false")
	assert_eq(Audio.trace.size(), 0, "onbekende gebeurtenis komt niet in de trace")
	Audio.tracing = false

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

# ------------------------------------------------------------------ geluid 2027: dosering, ducking, balans, feestmoment

func test_dosering_tikjes_en_klop() -> void:
	Audio.reset_audio_state()
	assert_true(Audio.event_at(null, Vector3.ZERO, "chip_fiddle"), "eerste friemel-tik klinkt")
	assert_true(not Audio.event_at(null, Vector3.ZERO, "chip_fiddle"), "tweede friemel-tik direct daarna valt af")
	assert_eq(int(Audio.skipped.get("chip_fiddle", 0)), 1, "overgeslagen friemel geteld")
	assert_true(Audio.event_at(null, Vector3.ZERO, "knock"), "eerste klop klinkt")
	assert_true(not Audio.event_at(null, Vector3.ZERO, "knock"), "tweede klop direct daarna valt af")
	assert_true(Audio.event_at(null, Vector3.ZERO, "chip_bet"), "inzetten worden niet gedoseerd")
	assert_true(Audio.event_at(null, Vector3.ZERO, "chip_bet"), "en blijven allemaal hoorbaar")
	# tijdens een stem is de tussenpoos voor friemelen langer (6 s i.p.v. 2,4 s)
	Audio.reset_audio_state()
	Audio.speech_active = func() -> bool: return true
	var now := Time.get_ticks_msec()
	assert_true(Audio.event_at(null, Vector3.ZERO, "chip_fiddle"), "eerste friemel tijdens stem klinkt")
	Audio._last_ms["chip_fiddle"] = now - 3000
	assert_true(not Audio.event_at(null, Vector3.ZERO, "chip_fiddle"), "na 3 s nog steeds stil tijdens stem")
	Audio._last_ms["chip_fiddle"] = now - 6500
	assert_true(Audio.event_at(null, Vector3.ZERO, "chip_fiddle"), "na 6 s mag er weer een tikje")
	assert_true(float(Audio.MIN_GAP_TALK["chip_fiddle"]) > float(Audio.MIN_GAP["chip_fiddle"]), "tijdens stem zeldzamer")
	Audio.reset_audio_state()

func test_ducking_vloeiend_met_staart() -> void:
	Audio.ensure_buses()
	Audio.reset_audio_state()
	var a = load("res://game/audio.gd").new()
	Audio.speech_active = func() -> bool: return true
	var prev := Audio.duck
	for i in 12:
		a._step_duck(0.02)
		assert_true(Audio.duck - prev <= 0.02 / Audio.DUCK_UP + 0.0001, "ducking stijgt vloeiend, geen sprong")
		prev = Audio.duck
	assert_true(absf(Audio.duck - 1.0) < 0.001, "bij een stem is de ducking vol")
	assert_true(absf(Audio._duck("chip_fiddle") - float(Audio.DUCK["chip_fiddle"])) < 0.001, "friemel wijkt volledig")
	assert_true(absf(Audio._duck("knock") - float(Audio.DUCK["knock"])) < 0.001, "klop wijkt mee")
	assert_eq(Audio._duck("win"), 0.0, "het winstmoment wijkt niet voor een stem")
	assert_eq(Audio._duck("turn_cue"), 0.0, "de beurt-cue blijft vol")
	# de omgevingsbus zakt mee (Amplify-effect op de bus) en gaat daarna weer open
	var amb := AudioServer.get_bus_index(Audio.BUS_AMB)
	assert_true(AudioServer.get_bus_effect_count(amb) >= 1, "omgevingsbus heeft het duck-effect")
	var fx := AudioServer.get_bus_effect(amb, 0) as AudioEffectAmplify
	assert_true(fx != null and absf(fx.volume_db - Audio.AMB_DUCK_DB) < 0.2, "omgeving zakt %.1f dB onder een stem" % Audio.AMB_DUCK_DB)
	# stem stopt: demping blijft nog even (staart) en zakt dan rustig terug
	Audio.speech_active = func() -> bool: return false
	a._step_duck(0.05)
	assert_true(Audio._tail > 0.0 and Audio.duck > 0.8, "na een stem blijft de demping nog even staan")
	prev = Audio.duck
	var down: bool = true
	for i in 100:
		a._step_duck(0.02)
		assert_true(Audio.duck <= prev + 0.0001, "terug naar rust gaat alleen omlaag")
		assert_true(prev - Audio.duck <= 0.02 / Audio.DUCK_DOWN + 0.0001, "terug naar rust gaat vloeiend")
		prev = Audio.duck
	assert_eq(Audio.duck, 0.0, "uiteindelijk weer volop")
	assert_true(not AudioServer.is_bus_effect_enabled(amb, 0), "omgevingsbus-effect staat weer uit")
	a.free()
	Audio.reset_audio_state()

func test_win_is_rijker_maar_gedoseerd() -> void:
	for ev in ["win", "win_glow"]:
		var layers: Array = Audio.EVENTS[ev].get("layers", [])
		assert_true(layers.size() >= 3, "%s heeft meerdere lagen" % ev)
		var sounds := {}
		for l in layers:
			var d: Dictionary = l
			assert_true(Audio.stream(str(d["sound"])) != null, "laag %s van %s bestaat" % [d["sound"], ev])
			assert_true(float(d["db"]) < 0.0, "laag %s van %s niet te hard" % [d["sound"], ev])
			assert_true(float(d.get("delay", 0.0)) <= 0.5, "laag %s van %s komt snel" % [d["sound"], ev])
			assert_true(not sounds.has(d["sound"]), "laag %s niet dubbel in %s" % [d["sound"], ev])
			sounds[d["sound"]] = true
		assert_true(not sounds.has(Audio.EVENTS[ev]["sound"]), "%s gebruikt de hoofdklank niet als laag" % ev)
		assert_true(float(Audio.EVENTS[ev]["db"]) <= (-7.0 if ev == "win_glow" else -10.0), "%s blijft onder de stemmen" % ev)
	Audio.reset_audio_state()
	Audio.tracing = true
	assert_true(Audio.event("win"), "win-event klinkt")
	assert_true(Audio.event("win_glow"), "win_glow-event klinkt")
	assert_eq(Audio.trace, ["win", "win_glow"], "laagjes zijn geen eigen gebeurtenissen in de trace")
	Audio.tracing = false
	Audio.reset_audio_state()

func test_mix_balans_vastgelegd() -> void:
	var e: Dictionary = Audio.EVENTS
	assert_true(float(e["chip_fiddle"]["db"]) <= -12.0, "friemel-tik zacht")
	assert_true(float(e["knock"]["db"]) <= -8.0, "klop zacht, maar hoorbaar")
	assert_true(float(e["chip_bet"]["db"]) <= -5.0 and float(e["chip_call"]["db"]) <= -5.0, "inzetten aanwezig, niet scherp")
	assert_true(float(e["chips_land"]["db"]) > float(e["chip_sweep"]["db"]), "winstfiches komen boven schuiven uit")
	assert_true(float(e["allin_sting"]["db"]) <= -11.0, "all-in-sting schreeuwt niet")
	assert_true(float(e["turn_cue"]["db"]) <= -12.0, "beurt-cue blijft onder de stem")
	assert_true(float(Audio.DUCK["chip_fiddle"]) <= -8.0, "friemel wijkt ver voor een stem")
	assert_true(float(Audio.DUCK["knock"]) < 0.0, "klop wijkt mee voor een stem")
	assert_true(Audio.AMB_DUCK_DB < 0.0 and Audio.AMB_DUCK_DB >= -6.0, "omgeving zakt subtiel mee")
	assert_true(Audio.DUCK_UP > 0.0 and Audio.DUCK_DOWN > 0.0 and Audio.DUCK_TAIL > 0.0, "ducking heeft vaste tijden")
	for ev in e:
		assert_true(float(e[ev]["db"]) < 0.0, "%s staat onder 0 dB" % ev)
		for l in e[ev].get("layers", []):
			assert_true(float(l["db"]) < 0.0, "laag van %s staat onder 0 dB" % ev)

func test_geluid_varianten_wisselen() -> void:
	Audio._last_pick.clear()
	var prev := -1
	for i in 40:
		var s := Audio.stream("chip_click")
		assert_true(s != null, "chip_click-variant")
		var id := s.get_instance_id()
		assert_true(id != prev, "nooit twee keer achter elkaar dezelfde variant")
		prev = id

func test_ontbrekend_geluid_geeft_geen_fout() -> void:
	Audio.reset_audio_state()
	assert_true(Audio.stream("bestaat_niet") == null, "onbekend bestand geeft null")
	Audio.play("bestaat_niet", -6.0)
	Audio._fire_layer({"sound": "bestaat_niet"}, -6.0, null, Vector3.ZERO)
	assert_true(not Audio.event("bestaat_niet"), "onbekend event geeft false")
	assert_true(Audio.event("win"), "win zonder spelers/plek werkt ook")
	Audio.reset_audio_state()
	assert_eq(Audio.duck, 0.0, "na reset weer rust")
