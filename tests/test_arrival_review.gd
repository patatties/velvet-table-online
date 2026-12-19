extends "case_base.gd"
## Review VT-111 t/m VT-120 + VT-044/VT-133 (werkstroom review-aankomst): aankomst, camera/stoel, sociale opening,
## netwerk-broadcast van opnieuw kijken en de afspraken rond spieken/kaartleesbaarheid.

const Arrival = preload("res://game/arrival.gd")
const SeatPlace = preload("res://game/seat_place.gd")
const PaceRules = preload("res://game/pace_rules.gd")
const PeekRules = preload("res://game/peek_rules.gd")
const SeatCam = preload("res://game/seat_cam.gd")
const Pacing = preload("res://core/pacing.gd")
const Protocol = preload("res://net/protocol.gd")
const NetHost = preload("res://net/net_host.gd")
const NetClient = preload("res://net/net_client.gd")
const AvatarAppearance = preload("res://game/avatar/avatar_appearance.gd")

func _run(script: String) -> Dictionary:
	var out: Array = []
	var code := OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", script], out, true)
	return {"code": code, "text": "\n".join(out)}

func _no_script_errors(text: String) -> void:
	for line in text.split("\n"):
		if line.contains("SCRIPT ERROR") or line.contains("Parse Error"):
			assert_true(false, "fout in uitvoer: " + line)

## VT-111/112/114/115/116/118/119/120: de echte tafel, headless (driver).
func test_aankomst_review_flow() -> void:
	var r := _run("res://tests/drivers/arrival_review_flow.gd")
	_no_script_errors(r["text"])
	assert_eq(r["code"], 0, "exitcode van arrival_review_flow: " + r["text"].right(2500))
	assert_true(r["text"].contains("ARRIVAL REVIEW OK"), "aankomst, houding, leven, welkom, hints en tempo: " + r["text"].right(2500))

## VT-113: gekozen sociale plek verandert de werkelijke buren; de rest van de tafel blijft gelijk.
func test_gekozen_stoel_verandert_de_buren() -> void:
	var names := ["Casper", "Isa", "Kenji", "Victor", "Bruno"]
	var a := SeatPlace.arrange(names, "Isa")
	assert_eq(a[0], "Isa", "gekozen speler zit links naast je (stoel 1)")
	assert_eq(a.size(), names.size(), "iedereen blijft aan tafel")
	for n in names:
		assert_true(a.has(n), "niemand verdwijnt: " + n)
	assert_eq(SeatPlace.arrange(names, ""), names, "geen keuze: volgorde blijft")
	assert_eq(SeatPlace.arrange(names, "Onbekend"), names, "onbekende naam verandert niets")
	assert_eq(SeatPlace.neighbours(a), ["Isa", "Casper"], "buren links en rechts")
	assert_true(SeatPlace.opposite(a) != "", "tegenover de speler zit iemand")

## VT-117: rustiger stoelcamera — smaller beeld, verder terug, bord even groot.
func test_rustiger_stoelcamera() -> void:
	for n in range(2, 7):
		assert_true(SeatCam.lens(n) <= 56.0, "%d spelers: kleinere beeldhoek (%.1f)" % [n, SeatCam.lens(n)])
		assert_true(SeatCam.comfortable_back(n) >= 0.16, "%d spelers: camera schuift terug (%.2f m)" % [n, SeatCam.comfortable_back(n)])
		assert_true(SeatCam.FIT_EDGE <= 0.84, "hoofden houden ruimte aan de rand")
	# bordgrootte op het scherm: kaartschaal * tan(hoek/2) * afstand blijft nagenoeg gelijk aan de oude stand
	var old_lens := {2: 54.0, 3: 54.0, 4: 60.0, 5: 60.0, 6: 63.0}
	# PKR-tafel (1,65 x 1,30 m): bordmaten herijkt op het kleinere blad (1,95 / 2,25 / 2,45); de rest van de
	# controle (zelfde schermgrootte bij kleinere lens en teruggeschoven camera) blijft gelijk.
	var old_board := {2: 1.95, 3: 1.95, 4: 1.97, 5: 1.97, 6: 2.03}
	for n in range(2, 7):
		var old_factor: float = old_board[n] * tan(deg_to_rad(old_lens[n]) * 0.5) * (SeatCam.REF_DIST + 0.16)
		var new_factor: float = SeatCam.board_scale(n) * tan(deg_to_rad(SeatCam.lens(n)) * 0.5) * (SeatCam.REF_DIST + SeatCam.comfortable_back(n))
		assert_true(absf(new_factor / old_factor - 1.0) < 0.08, "%d spelers: bord blijft even groot (%.2f vs %.2f)" % [n, new_factor, old_factor])
		# de dichtstbijzijnde buur wordt minder zwaar t.o.v. de verre: afstandsverhouding daalt
		if n >= 4:
			var near_old := 1.1 + 0.16
			var far_old := 2.6 + 0.16
			var near_new := 1.1 + SeatCam.comfortable_back(n)
			var far_new := 2.6 + SeatCam.comfortable_back(n)
			assert_true(far_new / near_new < far_old / near_old, "%d spelers: verhouding dichtbij/ver weg rustiger" % n)

## VT-119: na een eigen fold blijft kijken de standaard in de sociale stand en op LAN; sneller mag nog.
func test_after_fold_in_sociale_stand_en_lan() -> void:
	assert_eq(PaceRules.after_fold_effective(-1, Pacing.AfterFold.FAST_FORWARD, Pacing.Speed.RELAXED, false), Pacing.AfterFold.WATCH, "relaxed: blijven kijken")
	assert_eq(PaceRules.after_fold_effective(-1, Pacing.AfterFold.FAST_FORWARD, Pacing.Speed.NORMAL, false), Pacing.AfterFold.FAST_FORWARD, "normaal: oude stand")
	assert_eq(PaceRules.after_fold_effective(-1, Pacing.AfterFold.FAST_FORWARD, Pacing.Speed.NORMAL, true), Pacing.AfterFold.WATCH, "LAN: echte tafel loopt door")
	assert_eq(PaceRules.after_fold_effective(-1, Pacing.AfterFold.SKIP, Pacing.Speed.NORMAL, false), Pacing.AfterFold.SKIP, "eigen keuze blijft")
	assert_eq(PaceRules.after_fold_effective(Pacing.AfterFold.SKIP, Pacing.AfterFold.WATCH, Pacing.Speed.NORMAL, false), Pacing.AfterFold.SKIP, "--after-fold wint")

## VT-120: rustige adempauze tussen twee handen; snelle route houdt de korte pauze.
func test_adempauze_tussen_handen() -> void:
	assert_true(PaceRules.hand_pause(Pacing.Speed.RELAXED, false, false) > PaceRules.hand_pause(Pacing.Speed.NORMAL, false, false), "relaxed heeft meer adempauze")
	assert_true(PaceRules.hand_pause(Pacing.Speed.NORMAL, false, false) > PaceRules.HAND_PAUSE_BASE, "ook normaal een korte adempauze")
	assert_eq(PaceRules.hand_pause(Pacing.Speed.FAST, false, false), PaceRules.HAND_PAUSE_BASE, "snel: geen extra pauze")
	assert_eq(PaceRules.hand_pause(Pacing.Speed.RELAXED, true, false), PaceRules.HAND_PAUSE_BASE, "snelle animaties: geen extra pauze")
	assert_eq(PaceRules.hand_pause(Pacing.Speed.RELAXED, false, true), PaceRules.HAND_PAUSE_BASE, "--fast: geen extra pauze")

## VT-044/133: spieken en kaartleesbaarheid zijn apart; alleen de bewuste kijkactie is openbaar, gelijk voor iedereen.
func test_spieken_en_kaartleesbaarheid_apart() -> void:
	assert_eq(PeekRules.signal_for("peek"), "peek", "bewuste kijkactie geeft signaal")
	assert_eq(PeekRules.signal_for(""), "", "niets doen geeft niets")
	assert_eq(PeekRules.signal_for("dealt"), "", "kaarten krijgen is geen openbare blik")
	# twee clients met andere weergave (grote kaarten/live camera/HUD-breedte) sturen bij dezelfde invoer hetzelfde
	for cfg in [[true, true, 0], [false, false, 2], [true, false, 1]]:
		assert_eq(PeekRules.signal_for("peek", cfg[0], cfg[1], cfg[2]), "peek", "weergave-instellingen veranderen niets aan de blik")
		assert_eq(PeekRules.signal_for("", cfg[0], cfg[1], cfg[2]), "", "grote kaarten wel/niet: nooit een signaal")
	assert_eq(PeekRules.public_signal(false, "peek"), "", "privétafel: geen openbaar kijkgebaar")
	assert_true(PeekRules.table_note(true) != PeekRules.table_note(false), "de tafelregel wordt uitgelegd")

func test_peek_berichten_protocol_en_host() -> void:
	assert_eq(Protocol.validate({"t": "peek"}, false), {"t": "peek"}, "client -> host peek")
	assert_eq(Protocol.validate({"t": "peek", "s": 2}, true), {"t": "peek", "s": 2}, "host -> client peek met stoel")
	assert_eq(Protocol.validate({"t": "peek", "extra": 1}, false), {"t": "peek"}, "onbekende velden vallen weg")
	var lob := Protocol.validate({"t": "lobby", "name": "T", "max": 6, "sb": 5, "bb": 10, "stack": 1000, "bots": 1,
		"started": false, "players": [], "peek": false}, true)
	assert_eq(lob.get("peek"), false, "lobby draagt de spiekregel")
	# host met een lokale client (de hostspeler): broadcast met stoelnummer, rate-limit, en privétafel stuurt niets
	var host := NetHost.new()
	host.max_players = 4
	host.num_bots = 1
	host.rng_seed = 3
	host.speed = 50.0
	assert_eq(host.open(null), "")
	var me := NetClient.new()
	me.player_name = "A"
	me.connect_local(host)
	host.tick(0.01)
	assert_true(host.start_game())
	var seen: Array = []
	me.record = true
	me.social.connect(func(m): seen.append(m))
	host.clock = 100.0
	me.clock = 100.0
	host._on_message(1, {"t": "peek"})
	host._on_message(1, {"t": "peek"})       # binnen de limiet: genegeerd
	host.clock += 1.5
	host._on_message(1, {"t": "peek"})
	assert_eq(seen.size(), 2, "iedereen ziet het kijkgebaar, ook de kijker")
	assert_eq(seen[0], {"t": "peek", "s": 0}, "stoel van wie keek")
	for m in seen:
		assert_eq(m.keys().size(), 2, "alleen soort en stoel, geen kaarten")
	# client rate-limit
	me.clock = 50.0
	assert_true(me.send_peek(), "eerste kijkgebaar gaat door")
	assert_true(not me.send_peek(), "direct daarna niet nog eens")
	me.clock += 1.2
	assert_true(me.send_peek(), "na de wachttijd weer")
	# privétafel: de host stuurt het kijkgebaar niet door
	seen.clear()
	host.peek_public = false
	host.clock += 5.0
	host._on_message(1, {"t": "peek"})
	assert_eq(seen.size(), 0, "privétafel: geen openbaar kijkgebaar")

## VT-111: de rustige start vraagt om bevestiging (tenzij tips uit of testmodus).
func test_rustige_start_wacht_op_bevestiging() -> void:
	const Session = preload("res://game/session.gd")
	assert_true(Arrival.DURATION <= 4.5 and Arrival.GREET[-1] < Arrival.DURATION - 1.0, "aankomst blijft kort")
	var old_mode: bool = Session.test_mode
	var old_force: bool = Arrival.force_confirm
	Session.test_mode = true
	Arrival.force_confirm = false
	assert_true(not Arrival.confirm_wanted(), "testmodus zonder dwang: geen wachtstap (tests blijven snel)")
	Arrival.force_confirm = true
	assert_true(Arrival.confirm_wanted(), "met dwang wacht de rustige start wel op bevestiging")
	Session.test_mode = false
	Arrival.force_confirm = false
	Settings_show_tips_check()
	Session.test_mode = old_mode
	Arrival.force_confirm = old_force

func Settings_show_tips_check() -> void:
	const Settings = preload("res://game/settings.gd")
	var old_tips: bool = Settings.show_tips
	Settings.show_tips = true
	assert_true(Arrival.confirm_wanted(), "normale game: rustige start wacht op I'm ready (VT-111)")
	Settings.show_tips = false
	assert_true(not Arrival.confirm_wanted(), "ervaren speler (tips uit): direct delen (VT-116)")
	Settings.show_tips = old_tips
