extends "case_base.gd"
## De echte tafel en HUD op een LAN-client die midden in een hand terugkomt, en als de host de tafel sluit.

const NEEDS_TREE := true     # zie run_tests.gd
const NetClient = preload("res://net/net_client.gd")
const NetTable = preload("res://game/net_table_controller.gd")
const TableView = preload("res://game/table_view.gd")
const Hud = preload("res://game/hud.gd")

func _state(no: int, bets: Array, totals: Array, board: Array, folded := -1) -> Dictionary:
	var ss: Array = []
	for i in bets.size():
		ss.append({"name": "S%d" % i, "kind": "human", "conn": true, "stack": 1000 - totals[i], "bet": bets[i], "total": totals[i],
			"in_hand": true, "folded": i == folded, "all_in": false})
	return {"t": "state", "you": 0, "hand_no": no, "active": true, "button": 0, "sb": 5, "bb": 10, "board": board, "hole": [1, 2],
		"current": 1, "cur_bet": bets.max(), "last_raise": 20, "seats": ss}

func _scene(st: Dictionary) -> Dictionary:
	var c := NetTable.new()
	c.client = NetClient.new()
	c.client.queue.append(st)
	c.setup()
	c.human_controlled = true
	var root := Node3D.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(root)
	root.add_child(c)
	var v := TableView.new()
	root.add_child(v)
	v.setup(c)
	var h := Hud.new()
	root.add_child(h)
	h.view = v
	h.setup(c)
	# deze proef slaat de aankomst/deal-animatie over; de HUD is pas na de deal zichtbaar (A33)
	h._reveal_ui()
	h._own_shown = true
	h._refresh_pre()
	return {"root": root, "ctrl": c, "view": v, "hud": h}

func test_inzetten_van_de_straat_liggen_er_meteen() -> void:
	var s := _scene(_state(3, [0, 5, 10], [0, 5, 10], []))
	var v = s["view"]
	# weggevallen op de flop, terug na een bet van 40 en een raise naar 120; de kleine blind is al weg
	s["ctrl"]._apply_state(_state(3, [0, 0, 40], [30, 5, 70], [3, 9, 20], 1), true)
	assert_eq(v.seats.map(func(d): return d["bet"].amount), [0, 0, 40], "fiches van deze straat")
	assert_eq(v.seats.map(func(d): return v.shown_bet(d["index"] if d.has("index") else v.seats.find(d))), [0, 0, 40])
	assert_eq(v.pot_stack.amount, 65, "alleen eerdere straten in de pot")
	assert_eq(v.shown_pot(), 105, "potbedrag")
	assert_eq(s["hud"]._display_to_call(), 40, "wat je moet bijleggen")
	assert_true(v.seats[1]["folded"] and v.seats[1]["cards"].is_empty(), "wie foldde heeft geen kaarten")
	assert_eq(v.seats[2]["cards"].size(), 2)
	# daarna verhoogt iemand: gewoon verder vanaf dat bedrag
	s["ctrl"].disp_bet[2] = 0
	s["ctrl"].disp_pot = 105
	s["ctrl"].bets_swept.emit()
	assert_eq(int(v.seats[2]["bet_want"]), 0, "na de straat naar de pot")
	s["root"].free()

func test_host_sluit_midden_in_een_hand_geen_vooracties_meer() -> void:
	var s := _scene(_state(1, [0, 5, 10], [0, 5, 10], []))
	s["ctrl"]._show_running()
	var h = s["hud"]
	h._own_shown = true      # synthetische netwerkstand: de kaarten zijn al gedeeld (geen deal-animatie)
	h._refresh_pre()
	# PKR-HUD: de preselectie-balk is uit de interface; alleen de eigen actiebalk bestaat nog.
	assert_true(h.pre_panel == null, "geen preselectie-balk meer in de PKR-HUD")
	s["ctrl"]._on_closed("The host closed the table.")
	assert_true(h.end_panel.visible, "eindscherm")
	assert_true((h.pre_panel == null or not h.pre_panel.visible) and not h.ff_panel.visible, "actie-/foldpaneel weg na sluiten")
	s["root"].free()

## Als de host de tafel verlaat: duidelijke melding, en daarna automatisch terug naar het menu (geen eeuwig eindscherm).
func test_host_weg_keert_vanzelf_terug_naar_menu() -> void:
	var Session = preload("res://game/session.gd")
	var s := _scene(_state(1, [0, 5, 10], [0, 5, 10], []))
	var c = s["ctrl"]
	var old_autoplay: int = Session.autoplay
	Session.autoplay = 0
	c.menu_return_delay = 99.0          # test: niet echt wachten
	var called := [false]
	c.return_hook = func(): called[0] = true
	c._on_closed("The host left the table.")
	assert_eq(c.summary.get("reason"), "gesloten")
	assert_eq(c.summary.get("message"), "The host left the table.", "melding dat de host weg is")
	assert_true(c._menu_return_scheduled, "terugkeer naar het menu gepland")
	c._return_to_menu()
	assert_true(called[0], "menu-terugkeer aangeroepen")
	Session.autoplay = old_autoplay
	s["root"].free()

func test_handen_tellen_vanaf_je_komst() -> void:
	var st := _state(7, [0, 5, 10], [0, 5, 10], [])
	st["seats"][0]["in_hand"] = false          # net aangeschoven, hand 7 loopt al
	var s := _scene(st)
	var c = s["ctrl"]
	assert_eq(c._my_hands, 0)
	for no in [8, 9]:
		c._apply_state(_state(no, [0, 0, 0], [0, 0, 0], []), false)
	c._apply_state(_state(9, [0, 0, 10], [0, 0, 10], []), false)      # opnieuw verbonden in dezelfde hand
	c._on_hand({"t": "hand", "no": 10, "button": 1, "stacks": [1000, 1000, 1000], "in_hand": [1, 1, 1], "names": ["a", "b", "c"], "hole": [1, 2]})
	c._on_hand({"t": "hand", "no": 11, "button": 1, "stacks": [0, 1000, 2000], "in_hand": [0, 1, 1], "names": ["a", "b", "c"], "hole": []})
	c._on_closed("dicht")
	assert_eq(c.summary["mine"], 3, "8, 9 en 10; niet 7 en niet 11")
	assert_true(s["hud"].stats.lines(c.summary).contains("Hands played: 3"), s["hud"].stats.lines(c.summary))
	s["root"].free()
