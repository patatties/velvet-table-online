extends "case_base.gd"

const Voice = preload("res://game/voice.gd")
const Card = preload("res://core/card.gd")
const Audio = preload("res://game/audio.gd")
const Settings = preload("res://game/settings.gd")
const AvatarAppearance = preload("res://game/avatar/avatar_appearance.gd")
const Dealer = preload("res://game/dealer.gd")
const Catalog = preload("res://game/avatar/rocketbox_catalog.gd")
const TableVoices = preload("res://game/table_voices.gd")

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
	assert_eq(Voice.dealer_action_lines(0, {"t": "raise", "to": 300}), ["n3", "hundred"], "eigen stoel zonder nummer")
	assert_eq(Voice.dealer_action_lines(0, {"t": "check"}, true).size(), 1, "stemmen uit: dealer meldt de hele handeling")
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
	assert_true(text.contains("INFO DEALER: d_"), "dealer meldt het bord (versneld alleen de kop; volledig: test_all_in_runout_...)")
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

## De dealerstem is een vrouw: de dealer is altijd een vrouwenmodel en nooit hetzelfde model als een speler.
func test_dealer_is_vrouw_en_geen_speler() -> void:
	for id in Dealer.MODELS:
		assert_eq(Catalog.entry(Catalog.index_of(id)).get("frame"), "f", "dealermodel %s is vrouw" % id)
		assert_true(Catalog.available(Catalog.index_of(id)), "dealermodel %s bestaat" % id)
	var presets: Array = AvatarAppearance.presets()
	# elke tafelsamenstelling met tot 5 vrouwen (en elke losse bezette plek): dealer vrouw en vrij
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for round_i in 400:
		var used := {}
		var n := 2 + rng.randi() % 5
		var order: Array = range(presets.size())
		for k in order.size():
			var j := rng.randi() % order.size()
			var t = order[k]; order[k] = order[j]; order[j] = t
		var females := 0
		for k in n:
			var m: int = presets[order[k]].model
			used[m] = true
			if presets[order[k]].frame == "f":
				females += 1
		var pick := Dealer.pick_model(used)
		assert_true(not used.has(pick), "dealer zit niet dubbel (ronde %d)" % round_i)
		if females < Dealer.MODELS.size():
			assert_eq(Catalog.entry(pick).get("frame"), "f", "dealer is vrouw (ronde %d, %d vrouwen aan tafel)" % [round_i, females])
	# Dolores (model 0, bf01) aan tafel: was de aanleiding, de dealer werd een man in een vest
	var with_bf01 := {Catalog.index_of("bf01"): true, Catalog.index_of("bf02"): true}
	assert_eq(Catalog.entry(Dealer.pick_model(with_bf01)).get("id"), "bf04", "bf01 bezet: volgende vrouw")
	assert_eq(Catalog.entry(Dealer.pick_model({})).get("id"), "bf01", "vrije tafel: bf01")

## Bij "Everything" zegt de speler zijn handeling en voegt de dealer alleen stoel en bedrag toe: geen dubbele melding.
func test_dealer_alles_geen_dubbele_melding() -> void:
	for t in ["check", "call", "fold", "allin", "post_sb"]:
		assert_eq(Voice.dealer_action_lines(3, {"t": t, "amount": 50, "to": 50}), [], "%s: de dealer zegt niets extra" % t)
	for t in ["bet", "raise"]:
		var l := Voice.dealer_action_lines(3, {"t": t, "amount": 400, "to": 450})
		assert_eq(l, ["d_seat", "n4", "n4", "hundred", "n50"], "%s: alleen stoel en bedrag" % t)
		for w in l:
			assert_true(not str(w).begins_with(t) and not str(w).begins_with("raise_to"), "dealer herhaalt het woord %s niet" % t)
	# stemmen uit: dan meldt de dealer de hele handeling, mét bedrag
	assert_eq(Voice.dealer_action_lines(2, {"t": "raise", "to": 300}, true).slice(0, 3).size(), 3, "volledige melding als de spelers zwijgen")
	assert_true(str(Voice.dealer_action_lines(2, {"t": "raise", "to": 300}, true)[2]).begins_with("raise_to"), "raise to ...")
	# de spelers zelf blijven zonder bedrag
	for t in ["bet", "raise", "allin", "call"]:
		for l in Voice.action_lines({"t": t, "amount": 400, "to": 450}, true):
			assert_true(Voice.base_line(str(l)) in ["call", "bet", "raise", "allin"], "speler %s zegt geen bedrag (%s)" % [t, l])

## Geen afgekapte woorden: nieuwe bordmeldingen breken niets af en gooien niets weg.
func test_dealer_kapt_niets_af() -> void:
	var tv = TableVoices.new()
	TableVoices.force = true
	tv._dealer_busy = true                          # de dealer is aan het woord
	tv._dealer_queue = ["d_flop", "c_Ah", "c_7c"]
	var p := AudioStreamPlayer3D.new()
	tv._players = [p]
	tv._queue = [["fold_0"]]
	tv._talking = [true]                            # en een speler ook
	tv.dealer_say(["d_turn", "c_Td"], 0.0, true)     # interrupt = true was de oorzaak
	assert_eq(tv._dealer_queue, ["d_flop", "c_Ah", "c_7c", "d_turn", "c_Td"], "alle bordregels blijven, in volgorde")
	assert_true(tv._dealer_busy, "de dealer wordt niet gestopt")
	assert_true(tv._talking[0] and tv._queue[0] == ["fold_0"], "de speler wordt niet gestopt")
	assert_true(tv.dealer_pending(), "dealer heeft nog te zeggen: het bord wacht")
	tv._dealer_busy = false
	tv._dealer_queue.clear()
	assert_true(not tv.dealer_pending(), "klaar: het bord mag door")
	TableVoices.force = false
	p.free()
	tv.free()

## Fiches en stings wijken voor de stem.
func test_fiches_wijken_voor_stem() -> void:
	Audio.speech_active = func() -> bool: return true
	assert_true(Audio._duck("chip_fiddle") <= -6.0, "fichetik zachter tijdens spraak")
	assert_true(Audio._duck("allin_sting") <= -9.0 and Audio._duck("chip_allin") <= -9.0, "all-in-sting en chip_push wijken")
	assert_eq(Audio._duck("knock"), 0.0, "andere geluiden blijven")
	Audio.speech_active = func() -> bool: return false
	assert_eq(Audio._duck("chip_fiddle"), 0.0, "stil: geen demping")
	Audio.speech_active = Callable()
	assert_eq(Audio._duck("allin_sting"), 0.0, "zonder stemlaag: geen demping")

func _tone_wav(amp: float, lead_s: float, tone_s: float, trail_s: float, stereo := false) -> AudioStreamWAV:
	var rate := 44100
	var n_lead := int(lead_s * rate)
	var n_tone := int(tone_s * rate)
	var n_trail := int(trail_s * rate)
	var ch := 2 if stereo else 1
	var d := PackedByteArray()
	d.resize((n_lead + n_tone + n_trail) * ch * 2)
	for i in n_tone:
		var v := int(sin(float(i) * 0.05) * amp * 32767.0)
		for c in ch:
			d.encode_s16(((n_lead + i) * ch + c) * 2, v)
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.stereo = stereo
	w.data = d
	return w

## Eigen opnames komen op gelijk volume (RMS -21,5 dBFS) zonder stilte ervoor en erna, ook als ze veel te zacht of te hard zijn.
func test_eigen_opname_gelijk_volume() -> void:
	for amp in [0.02, 0.1, 0.6]:
		for stereo in [false, true]:
			var src := _tone_wav(amp, 0.4, 0.6, 0.5, stereo)
			var out := Voice.normalize_wav(src)
			assert_true(out.get_length() < src.get_length() * 0.6, "stilte eraf (amp %.2f)" % amp)
			var ch := 2 if stereo else 1
			var n := out.data.size() / (2 * ch)
			var acc := 0.0
			var cnt := 0
			var peak := 0.0
			for i in n:
				var v := float(out.data.decode_s16(i * ch * 2)) / 32768.0
				peak = maxf(peak, absf(v))
				if absf(v) > 0.0001:
					acc += v * v
					cnt += 1
			var rms_db := 20.0 * log(sqrt(acc / maxf(cnt, 1))) / log(10.0)
			assert_true(absf(rms_db - Voice.OWN_TARGET_DB) < 1.0, "RMS %.1f dBFS bij amp %.2f (doel %.1f)" % [rms_db, amp, Voice.OWN_TARGET_DB])
			assert_true(peak <= 0.9, "piek onder -1 dBFS (%.2f)" % peak)
	var silent := _tone_wav(0.0, 0.5, 0.5, 0.5)
	assert_eq(Voice.normalize_wav(silent), silent, "stilte blijft ongemoeid")
	assert_eq(Voice.normalize_wav(null), null, "geen opname")

## Eigen stem: tafelpraat die je niet insprak blijft stil (of gebruikt je "Fold."/"Thank you."), handelingen vallen terug op je TTS-stem.
func test_eigen_stem_valt_niet_terug_op_vreemde_stem() -> void:
	for l in ["fold_chat_0", "win_big_1", "win_2", "split_0", "nice_hand_1", "unlucky_0", "bust_1", "think_0", "greet_2"]:
		assert_true(Voice.is_chatter(l), "%s is tafelpraat" % l)
	for l in ["check_0", "call_2", "fold_1", "bet_0", "raise_1", "allin_0", "raise_to_0"]:
		assert_true(not Voice.is_chatter(l), "%s is een handeling" % l)
	assert_eq(Voice.OWN_ALIAS.get("fold_chat"), "fold", "fold_chat gebruikt je eigen Fold.")
	assert_eq(Voice.OWN_ALIAS.get("win_big"), "win", "win_big gebruikt je eigen Thank you.")
	assert_true(Voice.own_stream("split_0") == null and Voice.own_stream("unlucky_1") == null, "geen eigen opname voor split/unlucky")

## All-in runout op gewoon tempo: de dealer noemt elke bordkaart volledig en in volgorde, de volgende straat komt pas als
## hij klaar is, en er wordt niets afgekapt. Echte sessie (headless, stemmen "spelen" naar de dummy-driver): de mens gaat
## elke hand all-in met een kleine stack, zodat er runouts komen.
func test_all_in_runout_dealer_noemt_alle_kaarten() -> void:
	var out: Array = []
	var code := OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script",
		"res://tests/drivers/voice_flow.gd", "--", "T", "2", "31", "3", "1", "-", "400", "allin", "0"], out, true)
	var text := "\n".join(out)
	assert_eq(code, 0, "exitcode: " + text.right(300))
	assert_true(not text.contains("SCRIPT ERROR"), "geen scriptfouten")
	var line := ""
	for l in text.split("\n"):
		if l.begins_with("VOICEFLOW"):
			line = l
	assert_true(line != "", "driver meldt een resultaat: " + text.right(300))
	assert_true(line.contains("runouts=1") or line.contains("runouts=2"), "er was een all-in runout: " + line)
	assert_true(line.contains("ontbrekend=0"), "geen bordkaart overgeslagen: " + line)
	assert_true(line.contains("verkeerd=0"), "geen verkeerde kaart: " + line)
	assert_true(line.contains("straten_onaf=0"), "dealer was klaar voor de volgende straat: " + line)
	assert_true(line.contains("afgekapt=0"), "geen afgekapte woorden: " + line)

func _stub(src: String):
	var g := GDScript.new()
	g.source_code = src
	g.reload()
	return g.new()

## "Your action." klinkt niet meer nadat de speler al gehandeld heeft.
func test_your_turn_vervalt_na_handelen() -> void:
	var tv = TableVoices.new()
	tv._your_turn = true
	tv._dealer_queue = ["d_flop", "d_your_turn"]
	tv._on_turn_ended(0)
	assert_eq(tv._dealer_queue, ["d_flop"], "wacht-regel gewist zodra de mens handelt")
	assert_true(not tv._your_turn, "niet meer aan de beurt")
	tv._dealer_queue = ["d_your_turn"]
	tv._dealer_next()          # speler al klaar: overslaan, niets afspelen
	assert_true(tv._dealer_queue.is_empty() and not tv._dealer_busy, "oude regel wordt niet afgespeeld")
	tv._on_turn_ended(3)
	assert_true(not tv._your_turn, "andere stoel doet niets")
	tv.free()

## Oude spraak vervalt (te oud, vorige hand, na de uitslag), maar een verse handeling blijft hoorbaar.
func test_oude_stemmen_vervallen() -> void:
	var tv = TableVoices.new()
	tv.view = _stub("extends RefCounted\nfunc spd():\n\treturn 1.0\n")
	tv._hand_serial = 4
	var now := Time.get_ticks_msec()
	assert_true(not tv._stale([1, ["call_0"], now, 4, true]), "vers: hoorbaar")
	assert_true(not tv._stale([1, ["call_0"], now - 2000, 4, true]), "2 s achter: nog hoorbaar")
	assert_true(tv._stale([1, ["call_0"], now - 5000, 4, true]), "5 s achter: vervalt")
	assert_true(tv._stale([1, ["call_0"], now, 3, true]), "vorige hand: vervalt")
	assert_true(tv._stale([1, ["call_0"], now, 3, false]), "tafelpraat uit de vorige hand ook")
	assert_true(not tv._stale([1, ["win_0"], now - 4000, 4, false]), "tafelpraat na de uitslag blijft")
	tv._hand_over = true
	assert_true(tv._stale([1, ["check_0"], now, 4, true]), "'Check.' na de uitslag vervalt")
	assert_true(not tv._stale([1, ["win_0"], now, 4, false]), "'Thank you.' na de uitslag mag")
	tv.free()

## LAN: lege stoelen groeten niet.
func test_lege_stoelen_groeten_niet() -> void:
	var tv = TableVoices.new()
	var table = _stub("extends RefCounted\nvar kinds = ['human', 'empty', 'bot', 'empty', 'human']\n")
	var ctrl = _stub("extends RefCounted\nvar table = null\n")
	ctrl.table = table
	tv.view = _stub("extends RefCounted\nvar ctrl = null\n")
	tv.view.ctrl = ctrl
	assert_true(tv._occupied(0) and tv._occupied(2) and tv._occupied(4), "bezette stoelen")
	assert_true(not tv._occupied(1) and not tv._occupied(3), "lege stoelen zijn stil")
	tv.free()

## Herverbinden midden in een hand: het hele bord komt in een keer binnen; de dealer noemt dat niet als "The turn".
func test_dealer_herverbinden_geen_hele_bord_als_turn() -> void:
	var board := Card.parse("Ah 7c 2s Td Qh")
	assert_eq(Voice.board_announcement(2, board.slice(0, 3)), ["d_flop", "c_Ah", "c_7c", "c_2s"], "flop: kop en drie kaarten")
	assert_eq(Voice.board_announcement(3, board.slice(3, 4)), ["d_turn", "c_Td"], "turn: een kaart")
	assert_eq(Voice.board_announcement(4, board.slice(4, 5)), ["d_river", "c_Qh"], "river: een kaart")
	assert_eq(Voice.board_announcement(3, board.slice(0, 4)), [], "herverbinden bij de turn: vier kaarten, geen melding")
	assert_eq(Voice.board_announcement(4, board), [], "herverbinden bij de river: vijf kaarten, geen melding")
	assert_eq(Voice.board_announcement(2, board.slice(0, 3), true), ["d_flop"], "versneld: alleen de kop")
	assert_eq(Voice.board_announcement(3, board.slice(3, 4), true), ["d_turn"], "versneld: alleen de kop")
