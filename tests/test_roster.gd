extends "case_base.gd"
## Personages en hun fichebalans: overnemen van avatar.cfg, beheren, aanschuiven en verrekenen zonder dat er fiches dubbel of
## kwijt raken (ook met een tweede spel ernaast, een kapot bestand of een afgebroken proces), en de balans in LAN.

const Roster = preload("res://game/store/roster.gd")
const Bankroll = preload("res://game/store/bankroll.gd")
const DiskWork = preload("res://game/store/disk_work.gd")
const Store = preload("res://game/avatar/avatar_store.gd")
const App = preload("res://game/avatar/avatar_appearance.gd")
const Cat = preload("res://game/avatar/creator_catalog.gd")
const Protocol = preload("res://net/protocol.gd")
const NetHost = preload("res://net/net_host.gd")
const NetClient = preload("res://net/net_client.gd")

var _file := ProjectSettings.globalize_path("user://test_roster_%d.cfg" % OS.get_process_id())
var _avatar := ProjectSettings.globalize_path("user://test_roster_avatar_%d.cfg" % OS.get_process_id())
var _env := [OS.get_environment("VT_ROSTER_FILE"), OS.get_environment("VT_AVATAR_FILE")]

func _begin():
	_wipe()
	OS.set_environment("VT_ROSTER_FILE", _file)
	OS.set_environment("VT_AVATAR_FILE", _avatar)
	Roster.use(null)
	Bankroll._seat = {}
	return Roster.current()

func _end() -> void:
	_wipe()
	OS.set_environment("VT_ROSTER_FILE", _env[0])
	OS.set_environment("VT_AVATAR_FILE", _env[1])
	Roster.use(null)
	Bankroll._seat = {}

func _wipe() -> void:
	DiskWork.settle()          # afrekenen wordt op de werkdraad geschreven
	for e in ["", ".bak", ".tmp", ".broken", ".bak.broken"]:
		if FileAccess.file_exists(_file + e):
			DirAccess.remove_absolute(_file + e)
	if DirAccess.dir_exists_absolute(_file + ".lock"):
		DirAccess.remove_absolute(_file + ".lock")
	if FileAccess.file_exists(_avatar):
		DirAccess.remove_absolute(_avatar)

## Doet alsof het spel opnieuw start: alles weer uit het bestand.
func _restart():
	Roster.use(null)
	Bankroll._seat = {}
	return Roster.current()

# ------------------------------------------------------------------ personages

func test_avatar_cfg_wordt_het_eerste_personage() -> void:
	_wipe()
	var a = App.presets()[4]
	a.name = "Oma Bea"
	a.voice = "f2"
	a.accessories = ["bril"]
	a.face = Cat.default_face(1)
	Store.save(a, _avatar)
	var bytes := FileAccess.get_file_as_bytes(_avatar)
	OS.set_environment("VT_ROSTER_FILE", _file)
	OS.set_environment("VT_AVATAR_FILE", _avatar)
	var r = _restart()
	assert_eq(r.size(), 1)
	assert_eq(r.chips(), 1000)
	assert_eq(r.look().to_dict(), a.to_dict(), "uiterlijk zonder verlies overgenomen")
	assert_eq(Store.load_current().to_dict(), a.to_dict(), "AvatarStore geeft het actieve personage")
	var b = App.presets()[2]
	assert_true(Store.save(b))
	r = _restart()
	assert_eq(r.look().to_dict(), b.to_dict(), "opslaan gaat naar het actieve personage")
	assert_eq(FileAccess.get_file_as_bytes(_avatar), bytes, "avatar.cfg is niet aangeraakt")
	_end()

func test_aanmaken_kiezen_hernoemen_verwijderen() -> void:
	var r = _begin()
	var first: String = r.active_id()
	assert_true(not r.can_remove(first) and not r.remove(first), "het laatste personage blijft")
	Bankroll.sit(600)
	Bankroll.leave(50)
	assert_eq(r.chips(first), 450)
	var second: String = r.create()
	assert_true(second != "" and r.active_id() == second, "nieuw personage is meteen actief")
	assert_eq(r.chips(), 1000, "nieuw personage begint met 1000")
	assert_true(r.look(second).model != r.look(first).model, "en ziet er anders uit")
	assert_true(r.rename(second, "  Nieuwe naam  "))
	assert_true(not r.rename(second, "   "), "lege naam niet")
	var app = r.look()
	app.face = Cat.default_face(2)
	assert_true(r.set_look(app))
	r = _restart()
	assert_eq(r.name_of(second), "Nieuwe naam")
	assert_eq(r.look(second).face, app.face)
	assert_eq(r.active_id(), second, "keuze blijft bewaard")
	assert_true(r.select(first))
	assert_true(not r.select("bestaat niet"))
	assert_eq(r.chips(), 450, "ieder zijn eigen balans")
	Bankroll.sit(100)
	assert_true(not r.can_remove(first), "niet weg zolang hij aan tafel zit")
	Bankroll.leave()
	assert_true(r.remove(first))
	assert_eq(r.active_id(), second)
	while r.create() != "":
		pass
	assert_eq(r.size(), Roster.MAX, "hooguit twaalf")
	assert_eq(_restart().size(), Roster.MAX)
	_end()

func test_onbekende_velden_van_een_nieuwere_versie_blijven() -> void:
	var r = _begin()
	var c := ConfigFile.new()
	c.load(_file)
	c.set_value(r.active_id() + "/creator", "version", 99)
	c.set_value(r.active_id() + "/creator", "iets_nieuws", 7)
	c.save(_file)
	r = _restart()
	assert_true(not r.look().has_face(), "gezicht van een nieuwere versie wordt niet getoond")
	Bankroll.sit(10)
	Bankroll.leave()
	c = ConfigFile.new()
	c.load(_file)
	assert_eq(c.get_value(r.active_id() + "/creator", "iets_nieuws", 0), 7, "maar blijft wel bewaard")
	_end()

# ------------------------------------------------------------------ balans

func test_aanschuiven_en_verrekenen() -> void:
	var r = _begin()
	assert_eq(Bankroll.buy_in(500), 500)
	assert_eq(Bankroll.sit(500), 500)
	assert_eq([r.chips(), r.at_table()], [500, 500])
	Bankroll.hand_done(1, 800)
	Bankroll.hand_done(1, 900)
	assert_eq(r.at_table(), 800, "zelfde hand telt een keer")
	assert_eq(r.stats()["hands"], 1)
	Bankroll.leave(750)
	Bankroll.leave(750)
	Bankroll.hand_done(2, 5000)
	assert_eq([r.chips(), r.at_table()], [1250, 0], "dubbel of te laat verrekenen verandert niets")
	assert_eq(Bankroll.buy_in(2000), 1250)
	assert_eq(Bankroll.sit(2000), 1250, "minder dan de startstack: alles")
	assert_eq(Bankroll.sit(100), 100, "opnieuw aanschuiven verrekent eerst de vorige tafel")
	assert_eq([r.chips(), r.at_table()], [1150, 100])
	Bankroll.leave(100)
	assert_eq(r.chips(), 1250)
	_end()

func test_blut_en_gratis_fiches() -> void:
	var r = _begin()
	assert_true(not r.refill(), "niet zolang er fiches zijn")
	for k in 5:
		assert_eq(Bankroll.sit(1000), 1000)
		assert_true(not r.broke() and not r.refill(), "niet zolang alles op tafel staat")
		Bankroll.hand_done(1, 0)
		assert_true(r.broke() and not Bankroll.seated(), "alles verloren: meteen blut")
		assert_eq(Bankroll.sit(1000), 0, "zonder fiches niet aanschuiven")
		assert_true(r.refill())
		assert_eq(r.chips(), 1000, "onbeperkt vaak, precies 1000")
		assert_true(not r.refill())
	_end()

func test_spel_weg_geeft_de_laatste_stand_terug() -> void:
	var r = _begin()
	Bankroll.sit(700)
	Bankroll.hand_done(1, 1234)
	r = _restart()
	assert_eq([r.chips(), r.at_table()], [300 + 1234, 0])
	assert_eq(_restart().chips(), 1534, "en maar een keer")
	_end()

func test_tweede_spel_op_hetzelfde_bestand() -> void:
	var a = _begin()
	var id: String = a.active_id()
	var b = Roster.new(_file)
	assert_eq(a.table_open(id, "A", 600), 600)
	assert_eq(b.table_open(id, "B", 600), 400, "het tweede spel ziet wat er al op tafel staat")
	a.table_update(id, "A", 900)
	b.table_close(id, "B", 100)
	b.create()
	a.table_close(id, "A", 900)
	a.table_close(id, "A", 900)
	assert_eq(Roster.new(_file).chips(id), 1000)
	assert_eq(Roster.new(_file).size(), 2, "een wijziging van het ene spel wist die van het andere niet")
	# een tafel van een ander, nog draaiend proces blijft staan
	var kid := OS.create_process(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"),
		"--script", "res://tests/drivers/roster_flow.gd"])
	b.table_open(id, "C", 50)
	b._change(func():
		b._find(id)["tables"][0]["pid"] = kid
		return true)
	assert_eq(b.recover(), 0, "proces draait nog: fiches blijven daar")
	OS.kill(kid)
	OS.delay_msec(300)
	assert_eq(b.recover(), 50, "proces weg: fiches terug")
	_end()

func test_kapot_of_vergrendeld_bestand() -> void:
	var r = _begin()
	Bankroll.sit(400)
	Bankroll.leave(700)
	assert_eq(r.chips(), 1300)
	r.rename(r.active_id(), "Laatste")      # .bak is nu de stand hiervoor, met dezelfde balans
	var f := FileAccess.open(_file, FileAccess.WRITE)
	f.store_string("[roster]\nversion=1\nact")
	f.close()
	r = _restart()
	assert_eq(r.chips(), 1300, "reservekopie")
	assert_true(FileAccess.file_exists(_file + ".broken"))
	DirAccess.make_dir_absolute(_file + ".lock")     # achtergebleven slot van een crash
	assert_true(r.rename(r.active_id(), "Toch"))
	assert_eq(_restart().name_of(), "Toch")
	# van een nieuwere versie: lezen mag, overschrijven niet
	var c := ConfigFile.new()
	c.load(_file)
	c.set_value("roster", "version", Roster.VERSION + 1)
	c.save(_file)
	var bytes := FileAccess.get_file_as_bytes(_file)
	r = _restart()
	Bankroll.sit(100)
	Bankroll.leave(0)
	assert_eq(FileAccess.get_file_as_bytes(_file), bytes)
	_end()

func test_testmodus_laat_balansen_met_rust() -> void:
	var r = _begin()
	OS.set_environment("VT_ROSTER_FILE", "")
	assert_true(not Roster.counts(), "test zonder eigen bestand telt niet")
	assert_eq(Bankroll.sit(5000), 5000, "dan gewoon de gevraagde startstack")
	Bankroll.hand_done(1, 1)
	Bankroll.leave(1)
	assert_true(not r.refill())
	assert_eq(Bankroll.offer(), 0)
	assert_eq(Roster.new(_file).chips(), 1000)
	_end()

# ------------------------------------------------------------------ echte tafel, afgebroken op een willekeurig moment

func _driver(args: Array) -> Dictionary:
	return OS.execute_with_pipe(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"),
		"--script", "res://tests/drivers/roster_flow.gd", "--"] + args, false)

func _drain(p: Dictionary) -> String:
	var out := ""
	while true:
		var buf: PackedByteArray = p["stdio"].get_buffer(4096)
		if buf.is_empty():
			return out
		out += buf.get_string_from_utf8()
	return out

func _last(text: String, words: Array) -> Array:
	var found: Array = []
	var lines := text.split("\n")
	if not text.ends_with("\n"):
		lines.remove_at(lines.size() - 1)
	for l in lines:
		var p := l.strip_edges().split(" ")
		if p.size() == 3 and words.has(p[0]):
			found = [p[0], int(p[1]), int(p[2])]
	return found

func test_proces_afgebroken_midden_in_een_sessie() -> void:
	var r = _begin()
	var hands := 0
	for k in 5:
		var start: int = r.chips()
		var p := _driver(["--rng", str(40 + k)])
		var out := ""
		var t0 := Time.get_ticks_msec()
		while out.count("HAND ") < 3 + k * 4 and OS.is_process_running(p["pid"]) and Time.get_ticks_msec() - t0 < 120000:
			out += _drain(p)
			OS.delay_msec(5)
		OS.delay_msec(37 * k)                  # niet steeds vlak na een hand
		OS.kill(p["pid"])
		OS.delay_msec(200)
		out += _drain(p)
		hands += out.count("HAND ")
		assert_true(not out.contains("FOUT") and not out.contains("SCRIPT ERROR"), out.right(500))
		# op schijf staat precies de laatst bevestigde stand, of een daarna aangekondigde die niet meer bevestigd werd
		var seen := _last(out, ["START", "HAND", "EINDE"])
		var plan := _last(out.substr(maxi(out.rfind("START "), maxi(out.rfind("HAND "), out.rfind("EINDE ")))), ["PLAN"])
		var raw = Roster.new(_file)
		var total: int = raw.chips() + raw.at_table()
		assert_true(not seen.is_empty() and (total == seen[1] + seen[2] or (not plan.is_empty() and total == plan[1] + plan[2])),
			"ronde %d: gemeld %s, aangekondigd %s, op schijf %d + %d" % [k, str(seen), str(plan), raw.chips(), raw.at_table()])
		r = _restart()
		assert_eq([r.chips(), r.at_table()], [total, 0], "alles van tafel terug op de balans (begon met %d)" % start)
		if r.broke():
			r.refill()
	assert_gt(hands, 15, "er is echt gespeeld")
	_end()

func test_spel_gesloten_midden_in_een_hand() -> void:
	for turns in [2, 7]:
		_begin()
		var p := _driver(["--scene", "--rng", str(7 + turns), "--quit-after-turns", str(turns)])
		var out := ""
		var t0 := Time.get_ticks_msec()
		while OS.is_process_running(p["pid"]) and Time.get_ticks_msec() - t0 < 160000:
			out += _drain(p)
			OS.delay_msec(5)
		out += _drain(p)
		var q := _last(out, ["QUIT"])
		assert_true(not q.is_empty(), "afgesloten: " + out.right(400))
		if not q.is_empty():
			var raw = Roster.new(_file)
			assert_eq([raw.chips(), raw.at_table()], [q[1] + q[2], 0], "verrekend met wat er nog voor hem stond")
			var before := _last(out, ["START", "HAND"])
			assert_true(q[1] + q[2] <= before[1] + before[2], "wat al was ingezet blijft achter")
	_end()

# ------------------------------------------------------------------ LAN

func test_veld_buy_wordt_gecontroleerd() -> void:
	var hello := {"t": "hello", "proto": Protocol.PROTO, "game": Protocol.GAME_ID, "name": "A"}
	assert_true(not Protocol.validate(hello, false).has("buy"), "oudere client: veld ontbreekt, bericht geldig")
	for bad in ["1000", 1.5, 1 << 50, [1]]:
		assert_true(Protocol.validate(hello.merged({"buy": bad}), false).is_empty(), "onzin geweigerd: " + str(bad))
	var h := NetHost.new()
	h.open(null)
	h.set_settings(2000, 0)
	for q in [[-1, 2000], [0, 1], [1, 1], [350, 350], [2000, 2000], [999999, 2000], [-50, 2000]]:
		h.meta[0]["buy"] = q[0]
		assert_eq(h.stack_for(0), q[1], "buy %d" % q[0])

func _lan_host(client, bots := 2, stack := 2000):
	var h := NetHost.new()
	h.speed = 400.0
	h.hand_pause = 0.1
	h.rng_seed = 11
	h.open(null)
	h.set_settings(stack, bots)
	client.autoplay = true
	client.buy = Bankroll.offer()
	Bankroll.watch(client)
	client.connect_local(h)
	h.tick(0.01)
	return h

func test_lan_balans_van_de_speler() -> void:
	var r = _begin()
	var c := NetClient.new()
	var h = _lan_host(c)
	assert_eq(h.lobby_msg()["players"][0]["stack"], 1000, "wachtkamer laat zien waarmee hij aanschuift")
	assert_true(h.start_game())
	assert_eq(h.table.seats[0].stack, 1000)
	assert_eq([r.chips(), r.at_table()], [0, 1000])
	for k in 4000:
		h.tick(0.02)
		if not Bankroll.seated() or h.hands_played > 12:
			break
		if h.hand != null and h.hand.is_over():
			assert_eq(r.at_table(), h.table.seats[0].stack, "na elke hand vastgelegd")
			assert_eq(h.chip_violations, 0)
	# zelf weg, midden in een hand of niet: precies wat er op dat moment voor hem staat
	var left: int = h.table.seats[0].stack
	var was_in := Bankroll.seated()
	Bankroll._leave_net(c, true)
	h.close()
	assert_eq([r.chips(), r.at_table()], [left if was_in else 0, 0])
	_end()

func test_lan_host_weg_midden_in_een_hand() -> void:
	var r = _begin()
	var c := NetClient.new()
	var h = _lan_host(c)
	h.start_game()
	var mid := false
	for k in 4000:
		h.tick(0.02)
		if h.hand != null and not h.hand.is_over() and h.table.seats[0].total > 0:
			mid = true
			break
	assert_true(mid, "inzet van de speler ligt op tafel")
	var fixed: int = r.at_table()
	h.close("weg")
	assert_eq([r.chips(), r.at_table()], [fixed, 0], "de afgebroken hand telt niet")
	_end()

func test_lan_oude_host_geeft_de_volle_stack() -> void:
	var r = _begin()
	var c := NetClient.new()
	c.autoplay = false
	var h = _lan_host(c)
	h.meta[0]["buy"] = -1                # zo gedraagt een oudere host zich: het veld bestaat daar niet
	h.start_game()
	assert_eq(h.table.seats[0].stack, 2000)
	assert_eq([r.chips(), r.at_table()], [0, 1000], "maar er staan maar 1000 eigen fiches op het spel")
	Bankroll.hand_done(1, 2600)
	assert_eq(r.at_table(), 1600, "winst is van de speler")
	Bankroll.hand_done(2, 700)
	assert_eq(r.at_table(), 0, "eerst gaan de eigen fiches")
	Bankroll.leave(2000)
	assert_eq(r.chips(), 1000, "gelijk gespeeld: geen gratis fiches")
	h.close()
	_end()
