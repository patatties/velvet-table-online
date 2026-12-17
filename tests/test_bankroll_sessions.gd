extends "case_base.gd"
## Fichebalans over hele sessies: wat het personage heeft is op elk moment balans + tafel, en verandert alleen door wat er aan
## tafel gebeurt. Speelt honderden sessies die op elk denkbaar punt eindigen (uitgespeeld, blut, tussendoor weg, midden in een
## hand weg, spel afgebroken) met Play Again erachteraan, tegen bots en over LAN. Ook: het gekozen personage over LAN.

const Roster = preload("res://game/store/roster.gd")
const Bankroll = preload("res://game/store/bankroll.gd")
const BankNote = preload("res://game/store/bank_note.gd")
const Session = preload("res://game/session.gd")
const Store = preload("res://game/avatar/avatar_store.gd")
const App = preload("res://game/avatar/avatar_appearance.gd")
const Cat = preload("res://game/avatar/creator_catalog.gd")
const PokerTable = preload("res://core/poker_table.gd")
const NetHost = preload("res://net/net_host.gd")
const NetClient = preload("res://net/net_client.gd")
const NetSession = preload("res://net/net_session.gd")
const DiskWork = preload("res://game/store/disk_work.gd")

var _file := ProjectSettings.globalize_path("user://test_bank_%d.cfg" % OS.get_process_id())
var _avatar := ProjectSettings.globalize_path("user://test_bank_avatar_%d.cfg" % OS.get_process_id())
var _env := [OS.get_environment("VT_ROSTER_FILE"), OS.get_environment("VT_AVATAR_FILE")]

## Zo sluit game.gd een tafel aan (TableController), maar dan zonder wachten.
class Ctrl extends Node:
	signal hand_finished(r)
	signal session_finished(s)
	var table
	var hands_played := 0
	var human_seat := 0

func _begin():
	_wipe()
	OS.set_environment("VT_ROSTER_FILE", _file)
	OS.set_environment("VT_AVATAR_FILE", _avatar)
	return _restart()

func _restart():
	DiskWork.settle()
	Roster.use(null)
	Bankroll._seat = {}
	return Roster.current()

func _end() -> void:
	DiskWork.settle()
	_wipe()
	for i in 2:
		OS.set_environment(["VT_ROSTER_FILE", "VT_AVATAR_FILE"][i], _env[i])
	Roster.use(null)
	Bankroll._seat = {}

func _wipe() -> void:
	DiskWork.settle()          # afrekenen wordt op de werkdraad geschreven
	for f in [_file, _avatar]:
		for e in ["", ".bak", ".tmp"]:
			if FileAccess.file_exists(f + e):
				DirAccess.remove_absolute(f + e)

func _wild(rng: RandomNumberGenerator, hand, i: int) -> void:
	var lg: Dictionary = hand.legal_actions(i)
	var x := rng.randf()
	if x < 0.16 and hand.act(i, "allin"):
		return
	if x < 0.4 and hand.act(i, "fold"):
		return
	if not hand.act(i, "check" if lg["can_check"] else "call") and not hand.act(i, "allin"):
		hand.act(i, "fold")

# ------------------------------------------------------------------ tegen bots

func test_geen_chips_erbij_of_weg_over_honderden_sessies() -> void:
	var r = _begin()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var own: int = r.chips()              # wat het personage hoort te hebben, uitgerekend uit de tafel zelf
	var ends := {"uit": 0, "blut": 0, "tussendoor": 0, "midden": 0, "afgebroken": 0, "kleiner": 0}
	var want: int = 1000
	for k in 260:
		if r.broke():
			assert_eq(Bankroll.sit(want), 0, "blut: niet aanschuiven")
			assert_true(r.refill() and not r.refill(), "precies een keer 1000")
			own += Roster.START_CHIPS
		if k % 5 == 0:
			want = Session.STACKS[rng.randi() % Session.STACKS.size()]
		var fit := Bankroll.fit(want, Session.STACKS)      # Play Again
		ends["kleiner"] += int(fit < want)
		assert_true(fit <= want and (fit * 3 <= r.chips() * 4 or fit == Session.STACKS[0]), "past bij %d: %d" % [r.chips(), fit])
		want = fit
		var c := Ctrl.new()
		c.table = PokerTable.new(rng, maxi(5, want / 200), maxi(10, want / 100))
		c.table.add_seat("Ik", Bankroll.sit(want))
		for b in rng.randi_range(1, 5):
			c.table.add_seat("Bot", want)
		Bankroll.follow(c)
		var me = c.table.seats[0]
		var all: int = c.table.total_chips()
		assert_eq([r.chips() + r.at_table(), r.at_table()], [own, me.stack], "aangeschoven")
		var stop_hand := rng.randi_range(1, 14)
		var how := rng.randi() % 4                       # 0 = uitspelen
		while c.table.players_with_chips() > 1 and me.stack > 0:
			var before: int = own
			var start: int = me.stack                     # voor de blinds: een hand kan daar al mee beslist zijn
			var hand = c.table.begin_hand()
			c.hands_played += 1
			var stop := how > 0 and c.hands_played == stop_hand
			var acts := rng.randi_range(0, 5)
			while not hand.is_over() and not (stop and how != 1 and acts <= 0):
				_wild(rng, hand, hand.current)
				acts -= 1
			if stop and how == 3:
				break                                     # afgebroken: de hand telt niet
			own = before - start + me.stack               # ook bij weggaan: wat is ingezet blijft achter
			if stop and how == 2:
				break
			c.hand_finished.emit(hand.result)
			if rng.randf() < 0.1:
				c.hand_finished.emit(hand.result)          # dubbele melding
			assert_eq(r.chips() + r.at_table(), own, "na een hand")
			assert_eq(c.table.total_chips(), all)
			if stop:
				break
		if how == 3 and c.hands_played == stop_hand and me.stack + me.total > 0 and Bankroll.seated():
			ends["afgebroken"] += 1
			c.free()
			r = _restart()
		else:
			ends["blut" if me.stack == 0 else ("uit" if c.table.players_with_chips() < 2 else ("midden" if how == 2 else "tussendoor"))] += 1
			if c.table.players_with_chips() < 2 or me.stack == 0:
				c.session_finished.emit({})
			Bankroll.leave_table(c)                        # Main Menu of Play Again
			Bankroll.leave_table(c)                        # en nog eens als de scene weggaat
			c.session_finished.emit({})
			c.free()
		assert_eq([r.chips(), r.at_table()], [own, 0], "sessie %d klaar" % k)
		if k % 10 == 0:
			DiskWork.settle()
			var raw = Roster.new(_file)
			assert_eq([raw.chips(), raw.at_table()], [own, 0], "op schijf")
	for e in ends:
		assert_gt(ends[e], 4, "kwam voor: %s %s" % [e, str(ends)])
	_end()

func test_tafel_past_bij_het_saldo() -> void:
	var r = _begin()
	var all: Array = Session.STACKS
	for q in [[10000, 1000], [2000, 1000], [1000, 1000], [500, 500]]:
		assert_eq(Bankroll.fit(q[0], all), q[1], "1000 fiches, gevraagd %d" % q[0])
	Bankroll.sit(1000)
	Bankroll.leave(980)
	assert_eq([Bankroll.fit(1000, all), Bankroll.buy_in(1000)], [1000, 980], "20 fiches tekort: dezelfde tafel, met alles")
	Bankroll.sit(1000)
	Bankroll.leave(740)
	assert_eq(Bankroll.fit(1000, all), 500)
	Bankroll.sit(1000)
	Bankroll.leave(120)
	assert_eq(Bankroll.fit(5000, all), 500, "minder dan de kleinste tafel: de kleinste, met alles wat er is")
	assert_eq(Bankroll.sit(Bankroll.fit(5000, all)), 120)
	Bankroll.leave(0)
	assert_eq(Bankroll.fit(5000, all), 5000, "blut: eerst gratis fiches")
	r.refill()
	Bankroll.sit(1000)
	Bankroll.leave(7000)
	assert_eq(Bankroll.fit(2000, all), 2000, "meer dan genoeg: gewoon dezelfde tafel")
	OS.set_environment("VT_ROSTER_FILE", "")
	assert_eq(Bankroll.fit(10000, all), 10000, "testmodus telt niet")
	_end()

func test_eindscherm_zegt_hoe_het_verder_gaat() -> void:
	var r = _begin()
	Bankroll.sit(1000)
	Bankroll.leave(600)
	var go := Button.new()
	var n := BankNote.new(func(): return Bankroll.fit(2000, Session.STACKS), [go])
	n.usual = func(): return 2000
	n.refresh()
	assert_true(n._text.text.contains("500") and n._text.text.contains("\n"), "kleinere tafel staat erbij: " + n._text.text)
	assert_true(not go.disabled and not n._free.visible)
	Bankroll.sit(600)
	Bankroll.leave(0)
	n.refresh()
	assert_true(go.disabled and n._free.visible, "blut: eerst gratis fiches, dan pas Play Again")
	r.refill()
	n.refresh()
	assert_true(not go.disabled and not n._free.visible)
	n.free()
	go.free()
	_end()

## Een eigen proces, zoals het spel: de scene wisselt echt, en elke scriptfout telt.
func test_weg_op_elk_moment() -> void:
	_begin()
	var out: Array = []
	var code := OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"),
		"--script", "res://tests/drivers/leave_anytime.gd"], out, true)
	assert_eq(code, 0, str(out[0]).right(900))
	_end()

# ------------------------------------------------------------------ LAN

func test_lan_sessies_achter_elkaar() -> void:
	var r = _begin()
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	var ends := {"blut": 0, "weg": 0, "host": 0, "gewonnen": 0}
	for k in 24:
		if r.broke():
			r.refill()
		var had: int = r.chips()
		var c := NetClient.new()
		var h := NetHost.new()
		h.speed = 400.0
		h.hand_pause = 0.1
		h.rng_seed = 100 + k
		h.open(null)
		h.set_settings([500, 1000, 5000][k % 3], 1 + k % 4)
		c.autoplay = true
		c.buy = Bankroll.offer()
		Bankroll.watch(c)
		c.connect_local(h)
		h.tick(0.01)
		assert_true(h.start_game())
		var mine: int = h.table.seats[0].stack
		assert_eq([r.chips() + r.at_table(), r.at_table()], [had, mine], "aangeschoven met wat hij heeft")
		var limit := 600 if k % 4 == 0 else rng.randi_range(1, 12)       # 600 = tot iemand alles heeft
		var by_host := k % 3 == 1
		while h.state == NetHost.State.PLAYING and Bankroll.seated() and h.hands_played <= limit:
			h.tick(0.02)
			assert_eq(h.chip_violations, 0)
		if not Bankroll.seated():
			ends["blut" if r.chips() == had - mine else "gewonnen"] += 1
		elif by_host:
			var fixed: int = r.at_table()
			h.close("weg")
			assert_eq(r.chips(), had - mine + fixed, "host weg: de laatste afgeronde hand telt")
			ends["host"] += 1
		else:
			var front := Bankroll._net_stack(c)
			Bankroll._leave_net(c, true)
			Bankroll._leave_net(c, true)
			assert_eq(r.chips(), had - mine + front, "zelf weg: wat er voor hem staat")
			ends["weg"] += 1
		h.close()
		assert_eq(r.at_table(), 0)
		assert_eq(Roster.new(_file).chips(), r.chips())
	for e in ["blut", "weg", "host"]:
		assert_gt(ends[e], 1, str(ends))
	_end()

func test_gekozen_personage_blijft_over_lan() -> void:
	var r = _begin()
	assert_true(not r.chosen() and NetSession.own_look().is_empty(), "nooit gekozen: de host geeft een vrije look")
	assert_eq(_restart().chosen(), false, "ook na een herstart")
	r = Roster.current()
	var first: String = r.active_id()
	# eigen gezicht, en gelijk aan de look van een gast die er zelf geen koos
	var mine = App.presets()[3]
	mine.name = "Nora"
	mine.face = Cat.default_face(1)
	r.create(mine)
	r = _restart()
	assert_true(r.chosen())
	assert_eq(NetSession.own_look(), mine.to_wire(), "uit de roster, zonder avatar.cfg")
	assert_true(not FileAccess.file_exists(_avatar))
	var h := NetHost.new()
	h.speed = 400.0
	h.hand_pause = 0.1
	h.rng_seed = 3
	h.open(null)
	h.set_settings(1000, 3)
	var c := NetClient.new()
	c.appearance = NetSession.own_look()
	c.connect_local(h)
	h.tick(0.01)
	h.meta[4].merge({"kind": "human", "name": "Gast", "conn": true, "app": {}}, true)
	h._give_look(4)
	assert_true(h.meta[4]["app"]["md"] != mine.to_wire()["md"], "de gast krijgt een andere look")
	assert_true(h.start_game())
	for k in 200:
		h.tick(0.02)
	assert_eq(h.meta[0]["app"], mine.to_wire(), "de host verandert niets")
	assert_eq(h.meta[0]["given"], false)
	assert_eq(App.from_wire(c.model.seats[0].get("app") if c.model.seats[0].get("app") != null else h.meta[0]["app"]).face, mine.face)
	h.close()
	# terug naar het eerste personage: aanklikken is ook kiezen
	r.select(first)
	assert_eq(NetSession.own_look(), App.presets()[0].to_wire(), "bewust de standaard")
	# oud bestand zonder het veld
	r.rename(first, App.presets()[0].name)
	var f := ConfigFile.new()
	DiskWork.settle()
	f.load(_file)
	for id in r.ids():
		f.erase_section_key(id, "picked")
	f.save(_file)
	assert_true(_restart().chosen(), "meer personages: gekozen")
	_end()
