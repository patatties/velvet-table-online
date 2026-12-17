extends "case_base.gd"
## LAN-menu: recente hosts (opslaan, dedupe, limiet), hulplabels voor tafelniveau en oplopende blinds.

const LanMenu = preload("res://scenes/lan_menu.gd")

func test_recent_hosts_lijst() -> void:
	var l: Array = []
	l = LanMenu.push_recent(l, "192.168.1.20:47610", "Peters tafel")
	assert_eq(l.size(), 1)
	assert_eq(l[0]["address"], "192.168.1.20:47610")
	l = LanMenu.push_recent(l, "192.168.1.21", "")
	assert_eq(l.size(), 2)
	assert_eq(l[0]["address"], "192.168.1.21", "nieuwste vooraan")
	l = LanMenu.push_recent(l, "192.168.1.20:47610", "Nieuwe naam")
	assert_eq(l.size(), 2, "zelfde adres niet dubbel")
	assert_eq(l[0]["address"], "192.168.1.20:47610")
	assert_eq(l[0]["name"], "Nieuwe naam")
	var same: Array = LanMenu.push_recent(l, "192.168.1.5:99999", "x")
	assert_eq(same.size(), l.size(), "ongeldig adres niet opgeslagen")
	for i in 8:
		l = LanMenu.push_recent(l, "10.0.0.%d:47610" % i)
	assert_eq(l.size(), LanMenu.RECENT_MAX, "hooguit %d" % LanMenu.RECENT_MAX)
	assert_eq(l[0]["address"], "10.0.0.7:47610", "nieuwste vooraan")
	assert_true(not l.any(func(e): return e["address"] == "192.168.1.20:47610"), "oudste weggevallen")

func test_recent_hosts_opslaan_en_lezen() -> void:
	LanMenu.save_recents([])
	assert_eq(LanMenu.load_recents(), [], "leeg na wissen")
	var l := LanMenu.push_recent([], "127.0.0.1:47610", "Testtafel")
	LanMenu.save_recents(l)
	assert_eq(LanMenu.load_recents(), l, "rondreis via schijf")
	l = LanMenu.push_recent(l, "127.0.0.1:47611", "")
	LanMenu.save_recents(l)
	assert_eq(LanMenu.load_recents().size(), 2)
	LanMenu.save_recents([])        # testmap schoon achterlaten

func test_blind_en_niveau_labels() -> void:
	assert_eq(LanMenu.BLIND_EVERY, [0, 5, 8, 12])
	var m = LanMenu.new()
	assert_eq(m._blind_every_name(0), "Off")
	assert_eq(m._blind_every_name(8), "Every 8 hands")
	assert_eq(m._level_name(0), "Relaxed")
	assert_eq(m._level_name(1), "Normal")
	assert_eq(m._level_name(2), "Sharp")
	m.free()

func test_bots_to_come_zoals_voorheen() -> void:
	var lob := {"started": false, "max": 6, "bots": 2, "players": [{"seat": 0}, {"seat": 1}]}
	assert_eq(LanMenu.bots_to_come(lob), 2)
	lob["started"] = true
	assert_eq(LanMenu.bots_to_come(lob), 0)
