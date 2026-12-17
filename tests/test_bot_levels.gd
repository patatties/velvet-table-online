extends "case_base.gd"
## Tafelniveau van de bots: normaal is de basis, gezellig speelt strakker en voorspelbaarder, scherp drukt meer.

const Bot = preload("res://core/bot.gd")
const Profiles = preload("res://core/bot_profiles.gd")

func _rng(v: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = v
	return r

func test_level_profile_gezellig_en_scherp() -> void:
	for st in Profiles.PROFILES.size():
		var base: Dictionary = Profiles.profile(st)
		var mid: Dictionary = Profiles.level_profile(base, 1)
		assert_eq(mid, base, "normaal laat het profiel ongemoeid (stijl %d)" % st)
		var easy: Dictionary = Profiles.level_profile(base, 0)
		var sharp: Dictionary = Profiles.level_profile(base, 2)
		assert_gt(easy["margin"], base["margin"], "gezellig foldt sneller (stijl %d)" % st)
		assert_gt(easy["value"], base["value"], "gezellig zet alleen voor waarde in (stijl %d)" % st)
		assert_gt(base["river_bluff"], easy["river_bluff"], "gezellig bluft minder op de river (stijl %d)" % st)
		assert_true(easy["learn"] < base["learn"], "gezellig let minder op de tegenstander (stijl %d)" % st)
		assert_true(sharp["margin"] < base["margin"], "scherp callt lichter (stijl %d)" % st)
		assert_true(sharp["value"] < base["value"], "scherp zet dunner voor waarde in (stijl %d)" % st)
		assert_true(sharp["river_bluff"] >= base["river_bluff"], "scherp bluft minstens zoveel (stijl %d)" % st)
		assert_true(sharp["learn"] >= base["learn"], "scherp let minstens zoveel op de tegenstander (stijl %d)" % st)
		assert_true(easy["vpip"] <= 0.3001, "gezellig blijft strak (stijl %d)" % st)
		assert_true(sharp["vpip"] <= 0.4601 and sharp["pfr"] <= 0.3601, "scherp blijft binnen de band (stijl %d)" % st)

func test_bot_krijgt_het_niveau_mee() -> void:
	var r_easy := _rng(5)
	var r_mid := _rng(5)
	var r_sharp := _rng(5)
	var easy := Bot.new(Profiles.Style.CAUTIOUS, r_easy, "Casper", 0)
	var mid := Bot.new(Profiles.Style.CAUTIOUS, r_mid, "Casper", 1)
	var sharp := Bot.new(Profiles.Style.CAUTIOUS, r_sharp, "Casper", 2)
	assert_eq(mid.prof, Profiles.profile(Profiles.Style.CAUTIOUS, "Casper"), "zonder niveau is het profiel het oude")
	assert_gt(easy.prof["margin"], mid.prof["margin"], "gezellig: strengere call-drempel")
	assert_true(sharp.prof["margin"] < mid.prof["margin"], "scherp: lossere call-drempel")
	assert_eq(easy.style, Profiles.style_of("Casper", -1), "de persoon houdt zijn stijl")
