extends "case_base.gd"

const Voice = preload("res://game/voice.gd")
const Card = preload("res://core/card.gd")
const Audio = preload("res://game/audio.gd")
const Settings = preload("res://game/settings.gd")
const AvatarAppearance = preload("res://game/avatar/avatar_appearance.gd")

func test_bedragen_als_woorden() -> void:
	assert_eq(Voice.number_keys(0), [], "0: niets")
	assert_eq(Voice.number_keys(7), ["n7"], "7")
	assert_eq(Voice.number_keys(40), ["n40"], "40")
	assert_eq(Voice.number_keys(100), ["n1", "hundred"], "100")
	assert_eq(Voice.number_keys(450), ["n4", "hundred", "n50"], "450")
	assert_eq(Voice.number_keys(1000), ["n1", "thousand"], "1000")
	assert_eq(Voice.number_keys(1500), ["n15", "hundred"], "1500 = fifteen hundred")
	assert_eq(Voice.number_keys(2450), ["n24", "hundred", "n50"], "2450")
	assert_eq(Voice.number_keys(2000), ["n2", "thousand"], "2000")
	assert_eq(Voice.number_keys(2005), ["n2", "thousand", "n5"], "2005")
	assert_eq(Voice.number_keys(12500), ["n12", "thousand", "n5", "hundred"], "12500")
	assert_eq(Voice.number_keys(250000), ["n2", "hundred", "n50", "thousand"], "250000")

func test_stemmen_aanwezig() -> void:
	assert_true(Voice.available(), "voices.json met stemmen")
	assert_true(Voice.pool("m").size() >= 6, "minstens 6 mannenstemmen")
	assert_true(Voice.pool("f").size() >= 6, "minstens 6 vrouwenstemmen")
	var lines: Array = Voice.index()["lines"]
	for v in Voice.pool("m") + Voice.pool("f"):
		for l in lines:
			assert_true(Voice.stream(v, l) != null, "clip %s/%s laadt" % [v, l])
	Voice.clear_cache()

func test_elke_handeling_heeft_een_zin() -> void:
	for t in ["check", "call", "fold", "bet", "raise", "allin"]:
		var lines := Voice.action_lines({"t": t, "amount": 40, "to": 80}, true)
		assert_true(not lines.is_empty(), "%s heeft tekst" % t)
		for l in lines:
			assert_true(l in Voice.index()["lines"], "%s: regel %s bestaat" % [t, l])
	assert_eq(Voice.action_lines({"t": "raise", "to": 450}, false, true).slice(1), ["n4", "hundred", "n50"], "dealer meldt raise to 450")
	assert_eq(Voice.action_lines({"t": "post_sb", "amount": 5}, true), [], "blinds blijven stil")
	for k in ["greet", "win", "win_big", "nice_hand", "unlucky", "split", "fold_chat"]:
		assert_true(Voice.variant(k) != "", "tafelpraat %s" % k)

func test_presets_eigen_stem_en_geslacht() -> void:
	var looks: Array = AvatarAppearance.presets()
	var ids := Voice.assign(looks)
	var seen := {}
	for i in looks.size():
		assert_true(ids[i] != "", "%s heeft een stem" % looks[i].name)
		assert_true(str(ids[i]).begins_with(looks[i].frame), "%s: stem past bij het model" % looks[i].name)
		assert_true(not seen.has(ids[i]), "%s: stem niet dubbel" % looks[i].name)
		seen[ids[i]] = true

func test_geen_dubbele_stem_aan_tafel() -> void:
	# zes eigen personages met (mogelijk) dezelfde hash: toch allemaal verschillend
	var looks: Array = []
	for i in 6:
		looks.append(AvatarAppearance.from_dict({"name": "Gast", "frame": "m"}))
	var ids := Voice.assign(looks)
	var seen := {}
	for id in ids:
		assert_true(not seen.has(id), "stem %s maar Ã©Ã©n keer" % id)
		seen[id] = true
	assert_eq(Voice.preferred(looks[0]), Voice.preferred(looks[1]), "zelfde naam = zelfde voorkeur (ook in LAN)")

func test_stembus_en_instellingen() -> void:
	Audio.ensure_buses()
	assert_true(AudioServer.get_bus_index(Audio.BUS_VOICE) >= 0, "stembus bestaat")
	var old := Settings.voice_volume
	Settings.voice_volume = 0.3
	Settings._apply_volume()
	assert_true(absf(Audio.bus_linear(Audio.BUS_VOICE) - 0.3) < 0.001, "stemvolume uit instellingen")
	Settings.voice_volume = old
	Settings._apply_volume()
	assert_eq(Settings.voice_mode_names().size(), 3, "drie standen voor stemmen")

func test_dealer() -> void:
	assert_true(Voice.has_dealer(), "dealerstem aanwezig")
	assert_true(not Voice.pool("m").has(Voice.DEALER) and not Voice.pool("f").has(Voice.DEALER), "dealer niet in de personage-stemmen")
	for c in 52:
		assert_true(Voice.stream(Voice.DEALER, Voice.card_line(c)) != null, "kaart %d" % c)
	assert_eq(Voice.card_line(51), "c_As", "laatste kaart = schoppen aas")
	for l in ["d_flop", "d_turn", "d_river", "d_your_turn", "d_seat", "d_wins", "d_win_you", "d_split"]:
		assert_true(Voice.stream(Voice.DEALER, l) != null, "dealer %s" % l)
	var lines := Voice.dealer_action_lines(2, {"t": "raise", "to": 300})
	assert_eq(lines.slice(0, 2), ["d_seat", "n3"], "stoel 2 heet 'seat three'")
	assert_eq(Voice.dealer_action_lines(0, {"t": "check"}).size(), 1, "eigen stoel zonder nummer")
	Voice.clear_cache()

## De dealer noemde tot en met 0.3.1 de verkeerde kaart: card_line rekende met rang = c / 4, kleur = c % 4, terwijl
## core/card.gd kaarten codeert als kleur * 13 + rang - 2. Hier per kaart (alle 52) de juiste clip.
func test_dealer_noemt_de_juiste_kaart() -> void:
	var seen := {}
	var dealer_lines: Array = Voice.index().get("dealer_lines", [])
	for c in 52:
		var line := Voice.card_line(c)
		assert_eq(line, "c_" + Card.to_str(c), "kaart %d (%s): clip volgt de kaartcodering" % [c, Card.to_str(c)])
		assert_eq(Card.from_str(line.substr(2)), c, "clip %s hoort terug bij kaart %d" % [line, c])
		assert_true(line in dealer_lines, "%s staat in voices.json" % line)
		assert_true(not seen.has(line), "%s maar voor één kaart" % line)
		seen[line] = true
	assert_eq(seen.size(), 52, "52 verschillende kaartclips")
	# vaste ijkpunten: rang en kleur los gecontroleerd (de oude fout gaf hier 2c/2d/2h/... door elkaar)
	var fixed := {[2, 0]: "c_2c", [3, 0]: "c_3c", [14, 0]: "c_Ac", [2, 1]: "c_2d", [10, 1]: "c_Td", [12, 2]: "c_Qh",
		[11, 2]: "c_Jh", [13, 3]: "c_Ks", [14, 3]: "c_As", [7, 3]: "c_7s"}
	for k in fixed:
		assert_eq(Voice.card_line(Card.make(k[0], k[1])), fixed[k], "rang %d kleur %d" % [k[0], k[1]])
	assert_eq(Voice.card_line(-1), "", "gebrande/onbekende kaart: geen clip")
	assert_eq(Voice.card_line(52), "", "buiten bereik: geen clip")

## De bordmelding noemt precies de kaarten die op tafel komen, in dezelfde volgorde, met de juiste kop.
func test_dealer_bordmelding() -> void:
	var flop := Card.parse("Ah 7c 2s")
	assert_eq(Voice.board_lines(2, flop), ["d_flop", "c_Ah", "c_7c", "c_2s"], "flop")
	assert_eq(Voice.board_lines(3, Card.parse("Td")), ["d_turn", "c_Td"], "turn")
	assert_eq(Voice.board_lines(4, Card.parse("Qh")), ["d_river", "c_Qh"], "river")
	# met een echte hand: wat de dealer zegt = wat PokerHand op het bord legt
	var PokerTable = preload("res://core/poker_table.gd")
	var rng := RandomNumberGenerator.new()
	for s in 20:
		rng.seed = 1000 + s
		var t = PokerTable.new(rng, 5, 10)
		for i in 3:
			t.add_seat("p%d" % i, 1000)
		var h = t.begin_hand()
		var guard := 0
		while not h.is_over() and guard < 100:
			guard += 1
			if not h.act(h.current, "check"):
				h.act(h.current, "call")
		for e in h.action_log:
			if e["t"] != "street":
				continue
			var lines := Voice.board_lines(e["phase"], e["cards"])
			var n := 3 if e["phase"] == 2 else (4 if e["phase"] == 3 else 5)
			var shown: Array = h.board.slice(n - e["cards"].size(), n)
			for k in shown.size():
				assert_eq(lines[k + 1], "c_" + Card.to_str(shown[k]), "seed %d fase %d kaart %d" % [s, e["phase"], k])
	for c in 52:
		assert_true(Voice.stream(Voice.DEALER, Voice.card_line(c)) != null, "clip %s laadt" % Voice.card_line(c))
	Voice.clear_cache()

func test_stem_kiezen_en_wire() -> void:
	var a = AvatarAppearance.presets()[1].duplicate_app()
	assert_eq(a.voice, "", "standaard automatisch")
	a.voice = "f3"
	assert_eq(Voice.preferred(a), "f3", "gekozen stem wint (ook een andere dan het model)")
	var b = AvatarAppearance.from_wire(a.to_wire())
	assert_eq(b.voice, "f3", "stem gaat mee over het netwerk")
	a.voice = "own"
	assert_eq(AvatarAppearance.from_wire(a.to_wire()).voice, "own", "eigen stem over het netwerk")
	assert_eq(Voice.preferred(a), Voice.automatic(a), "eigen stem: TTS-terugval is de automatische")
	assert_eq(AvatarAppearance.clean_voice("rommel"), "", "onbekende stem = automatisch")
	assert_eq(AvatarAppearance.voice_from_wire(99), "", "niet-bestaande stem m99 over het netwerk = automatisch")
	assert_eq(AvatarAppearance.voice_from_wire(5000), "", "waarde buiten bereik = automatisch")
	assert_eq(AvatarAppearance.voice_from_wire("f1"), "", "geen int = automatisch")
	var w: Dictionary = a.to_wire()
	w.erase("vc")
	assert_eq(AvatarAppearance.from_wire(w).voice, "", "v0.2.0-client zonder vc: automatische stem")
	assert_true(not preload("res://scenes/voice_panel.gd").mic_allowed(), "geen microfoon headless/in testmodus")
	assert_eq(AvatarAppearance.from_dict(a.to_dict()).voice, "own", "stem in to_dict")
	# gekozen stem wordt niet door een ander ingepikt
	var looks: Array = AvatarAppearance.presets().slice(0, 4)
	var me = looks[1].duplicate_app()
	me.voice = Voice.preferred(looks[3])
	looks[1] = me
	var ids := Voice.assign(looks)
	assert_eq(ids[1], me.voice, "eigen keuze blijft")
	assert_true(ids[3] != me.voice, "de ander krijgt een andere stem")
	assert_eq(Voice.base_line("raise_to_1"), "raise_to", "variant naar basisregel")

func test_aan_tafel_spreken_zonder_fouten() -> void:
	# volledige game headless met --voice-test: de stemmen "spelen" naar de dummy-driver en worden gelogd
	var out: Array = []
	var code := OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--",
		"--test", "--windowed", "--mute", "--no-input-capture", "--autoplay", "3", "--fast", "--seed", "42", "--bots", "4",
		"--maxtime", "90", "--voice-test"], out, true)
	var text := "\n".join(out)
	assert_eq(code, 0, "exitcode")
	assert_true(text.contains("INFO STEM "), "personages spreken")
	assert_true(text.contains("INFO DEALER: d_flop"), "dealer meldt de flop")
	assert_true(not text.contains("SCRIPT ERROR"), "geen scriptfouten: " + text.right(400))

func test_spelers_noemen_geen_bedragen() -> void:
	# spelers zeggen alleen "Raise", "Bet", "Call", ... nooit een getal of "raise to"; alleen de dealer meldt bedragen
	var ok_base := ["check", "call", "fold", "fold_chat", "bet", "raise", "allin"]
	for t in ["check", "call", "fold", "bet", "raise", "allin"]:
		for entry in [{"t": t, "amount": 40, "to": 80}, {"t": t, "amount": 12500, "to": 250000}, {"t": t, "to": 0}]:
			for i in 60:
				for l in Voice.action_lines(entry, true):
					var b := Voice.base_line(str(l))
					assert_true(b in ok_base, "speler %s zegt %s (geen bedrag)" % [t, l])
					assert_true(not (str(l).begins_with("n") and str(l).substr(1).is_valid_int()) and l != "hundred" and l != "thousand",
						"speler %s: geen getal (%s)" % [t, l])
	assert_eq(Voice.action_lines({"t": "raise", "to": 450}, false).size(), 1, "raise: een enkele clip")
	assert_eq(Voice.action_lines({"t": "bet", "to": 450}, false).size(), 1, "bet: een enkele clip")
	assert_true(Voice.action_lines({"t": "raise", "to": 450}, false)[0].begins_with("raise_") and not Voice.action_lines({"t": "raise", "to": 450}, false)[0].begins_with("raise_to"), "raise zonder 'to'")
	assert_true(Voice.variant("raise") != "", "raise-clips bestaan")
	assert_true(Voice.OWN_LINES.has("raise") and not Voice.OWN_LINES.has("raise_to"), "eigen opname: Raise zonder bedrag")
