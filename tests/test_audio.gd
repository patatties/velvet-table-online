extends "case_base.gd"

const Audio = preload("res://game/audio.gd")
const Settings = preload("res://game/settings.gd")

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
	for n in ["chip_click", "chip_stack", "chip_slide", "chip_collect", "chip_cascade", "card_deal", "card_flip", "card_slide", "shuffle",
			"knock", "ui_hover", "ui_click", "ui_turn", "ui_win", "allin", "gull", "creak", "lantern", "amb_sea", "amb_wind", "music_lounge"]:
		assert_true(Audio.stream(n) != null, "geluid %s" % n)
	for n in ["amb_sea", "amb_wind", "lantern", "music_lounge"]:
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
