extends "case_base.gd"
## Grote pot, uitschakeling en spanning: wanneer, hoe lang, en dat gewone handen er niets van merken.

const BigMoment = preload("res://core/big_moment.gd")
const Tension = preload("res://game/tension.gd")
const Ambience = preload("res://game/ambience.gd")
const Audio = preload("res://game/audio.gd")
const LogText = preload("res://game/log_text.gd")
const HudText = preload("res://game/hud_text.gd")
const SessionStats = preload("res://game/session_stats.gd")
const RewardMoment = preload("res://game/reward_moment.gd")
const AvatarLeave = preload("res://game/avatar/avatar_leave.gd")

func _read(payouts: Array, put: Array, stacks: Array, refunds := []) -> Dictionary:
	return BigMoment.read({"payouts": payouts, "refunds": refunds}, put, stacks, 10)

func test_gewone_hand_is_geen_moment() -> void:
	var m := _read([390, 0, 0], [190, 190, 10], [1200, 800, 990])
	assert_true(not BigMoment.is_moment(m), "39 bb is gewoon")
	assert_eq(BigMoment.estimate(m, true), 0.0)

func test_grote_pot_en_verliezer() -> void:
	var m := _read([0, 800, 0], [380, 400, 20], [620, 1400, 980])
	assert_true(m["big"])
	assert_eq(m["winner"], 1)
	assert_eq(m["loser"], 0, "wie het meeste kwijt is")
	assert_eq(m["busts"], [])

func test_gedeelde_pot_is_geen_groot_moment() -> void:
	# allebei all-in en gelijk: ieder krijgt zijn eigen fiches terug (stoel 0 ook nog 500 die niemand betaalde)
	assert_true(not BigMoment.read({"payouts": [1500, 1000], "refunds": [500, 0]}, [1500, 1000], [1500, 1000], 10)["big"])
	assert_true(not BigMoment.read({"payouts": [1005, 1005, 0], "refunds": [0, 0, 0]}, [1000, 1000, 10], [1005, 1005, 900], 10)["big"])
	assert_true(BigMoment.read({"payouts": [2000, 0], "refunds": [0, 0]}, [1000, 1000], [2000, 0], 10)["big"])

func test_teruggave_telt_niet() -> void:
	# stoel 1 zette 1000 in, niemand ging mee: 990 terug, 30 gewonnen
	var m := _read([0, 1020, 0], [10, 1000, 10], [990, 1020, 990], [0, 990, 0])
	assert_eq(m["won"], 30)
	assert_true(not BigMoment.is_moment(m))

func test_uitschakeling() -> void:
	# kleine stapel eruit in een gewone pot: wel een moment, ook al verloor een ander meer
	var m := _read([200, 0, 0], [90, 80, 30], [1100, 900, 0])
	assert_true(not m["big"])
	assert_eq(m["busts"], [2])
	assert_eq(m["loser"], 2)
	assert_true(BigMoment.is_moment(m))
	# wie al langer uitligt telt niet opnieuw
	assert_eq(_read([40, 0, 0], [20, 20, 0], [1020, 980, 0])["busts"], [])

func test_grotere_pot_duurt_langer_en_bot_korter() -> void:
	var last := 0.0
	for pot in [400, 800, 1600, 2000]:
		var m := _read([pot, 0], [pot / 2, pot / 2], [3000, 500])
		var own := BigMoment.estimate(m, true)
		assert_gt(own, last, "pot %d" % pot)
		assert_gt(own, BigMoment.estimate(m, false), "eigen winst krijgt meer tijd")
		last = own
	assert_gt(10.0, last, "nooit eindeloos")

func test_logregel_uitgeschakeld() -> void:
	assert_eq(LogText.out("Malik", false), "Malik is out of chips and leaves the table")
	assert_eq(HudText.classify(LogText.out("Malik", false)), "out")
	assert_eq(HudText.classify(LogText.out("", true)), "out")

func test_spanning_alleen_als_het_ergens_om_gaat() -> void:
	assert_eq(Tension.wanted(390, 10, false, 3, 1.0), 0.0)
	assert_gt(Tension.wanted(400, 10, false, 3, 1.0), 0.0)
	assert_eq(Tension.wanted(190, 10, true, 2, 1.0), 0.0, "all-in van een kleine stapel")
	assert_eq(Tension.wanted(200, 10, true, 2, 1.0), 1.0)
	assert_eq(Tension.wanted(2000, 10, true, 1, 1.0), 0.0, "niemand meer om tegen te spelen")
	assert_eq(Tension.wanted(2000, 10, true, 2, 2.5), 0.0, "doorgespoeld na een eigen fold")

func test_spanning_laat_snel_los_en_muziek_komt_rustig_terug() -> void:
	var t = Tension.new()
	t.target = 1.0
	for k in 20:
		t.step(0.1)
	assert_eq(t.duck, 1.0)
	assert_eq(t.pulse, 1.0)
	t.target = 0.0
	for k in 5:
		t.step(0.1)
	assert_eq(t.pulse, 0.0, "hartslag binnen een halve seconde weg")
	assert_gt(t.duck, 0.5, "muziek komt langzamer terug")
	for k in 30:
		t.step(0.1)
	assert_eq(t.duck, 0.0)
	t.free()

func test_stilte_bij_allin_en_spanning_zijn_een_demping() -> void:
	# kleine all-in (geen spanning): kort stil en dan terug naar helemaal niets
	var t = Tension.new()
	t.hush()
	for k in 5:
		t.step(0.1)
	assert_eq(t.duck, 1.0, "meteen stil")
	assert_eq(t.pulse, 0.0, "zonder hartslag")
	for k in 50:
		t.step(0.1)
	assert_eq(t.duck, 0.0, "het volume komt altijd terug")
	# grote all-in: dezelfde demping, niet dieper dan vol, en weg na de uitslag
	t.target = 1.0
	t.hush()
	for k in 60:
		t.step(0.1)
	assert_eq(t.duck, 1.0)
	t.hush()
	t.target = 0.0
	for k in 50:
		t.step(0.1)
	assert_eq(t.duck, 0.0)
	t.free()

func test_volume_instelling_blijft_staan() -> void:
	Audio.ensure_buses()
	var i := AudioServer.get_bus_index(Audio.BUS_MUSIC)
	var was := AudioServer.get_bus_volume_db(i)
	AudioServer.set_bus_volume_db(i, -7.0)
	Tension.set_duck(1.0)
	assert_eq(AudioServer.get_bus_volume_db(i), -7.0, "de schuif van de speler blijft van de speler")
	assert_true(AudioServer.is_bus_effect_enabled(i, 1))
	assert_eq(Ambience.tension, 1.0)
	Tension.set_duck(0.0)
	assert_true(not AudioServer.is_bus_effect_enabled(i, 0))
	assert_true(not AudioServer.is_bus_effect_enabled(i, 1))
	AudioServer.set_bus_volume_db(i, was)

func test_geluiden_bestaan() -> void:
	for s in ["tension_drone", "tension_heart", "win_glow"]:
		assert_true(ResourceLoader.exists(Audio.DIR + s + ".wav"), s)
	assert_true(Audio.LOOPS.has("tension_drone") and Audio.LOOPS.has("tension_heart"))

func test_eindscherm_regels() -> void:
	var st := SessionStats.new()
	st.add({"payouts": [300, 0, 0]}, 0)
	st.add({"payouts": [0, 900, 0]}, 0)
	st.add({"payouts": [1200, 0, 0]}, 0)
	var s := st.lines({"reason": "uitgeschakeld", "hands": 9, "stacks": [{"stack": 0}, {"stack": 500}, {"stack": 0}, {"stack": 2500}]})
	assert_true(s.contains("You finished 3rd of 4"), s)
	assert_true(s.contains("Hands played: 9") and s.contains("Hands won: 2") and s.contains("Biggest pot: 1,200"), s)

func test_paden() -> void:
	# de camera blijft aan de tafelkant, draait niet om iemand heen en komt nooit in een hoofd
	for th in [0.0, 1.1, 2.4, 4.0, 5.3]:
		var root := Vector3(sin(th) * 1.6, 0, cos(th) * 1.25)
		var sp := root * 0.6 + Vector3(0, 0.78, 0)
		var head := root + Vector3(0, 1.16, 0)
		for k in 20:
			var t := k * 0.5
			for p in [RewardMoment.winner_path(sp, root, t), RewardMoment.face_path(root, t, false, 0.0), RewardMoment.face_path(root, t, true, 1.0)]:
				assert_gt((p[0] as Vector3).distance_to(head), 0.6, "afstand tot het hoofd")
				assert_gt(Vector2(root.x, root.z).length(), Vector2(p[0].x, p[0].z).length(), "aan de tafelkant")
	var a := AvatarLeave.path(-1.0, 0.0)
	assert_eq(a[0], Vector3.ZERO)
	assert_gt(AvatarLeave.path(-1.0, AvatarLeave.WALK)[0].z, 1.0, "hij loopt van de tafel weg")

func test_geen_ander_hoofd_groot_in_het_shot() -> void:
	# iemand schuin voor de verliezer: de camera gaat naar de andere kant, met weinig of niets van dat hoofd in beeld
	var root := Vector3(-1.5, 0.0, 0.3)
	var half := deg_to_rad(35.0)
	var path := func(x: float) -> Array: return RewardMoment.face_path(root, 1.5, true, 0.0, x)
	for h in [Vector3(-0.9, 1.16, -0.7), Vector3(-0.8, 1.16, 0.8)]:
		var way := RewardMoment.clear_way(path, [h], half, 1.0)
		var least := RewardMoment.heads_in_view(path.call(way), [h], half)
		assert_true(least <= RewardMoment.heads_in_view(path.call(1.0), [h], half))
		assert_true(least <= RewardMoment.heads_in_view(path.call(-1.0), [h], half))
	assert_eq(RewardMoment.clear_way(path, [], half, -1.0), -1.0, "niemand in de weg: de gewone kant")
