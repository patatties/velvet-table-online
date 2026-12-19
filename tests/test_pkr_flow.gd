extends "case_base.gd"
## PKR-flow (WP6a): beurtklok + tijdbank + time-out/away (CLD-005 / C-03), gebeurteniswachtrij (CLD-010 / C-08),
## PKR-geluidstabel + mixregels + Terrace-omgevingsbed (CLD-011 / CLD-012).
## Alles met een gesimuleerde/versnelde klok: geen echte wachttijden. De doorlopende tafel (time-out -> away ->
## volgende hand overgeslagen) draait in tests/drivers/pkr_flow_flow.gd.

const TurnClock = preload("res://game/turn_clock.gd")
const EventQueue = preload("res://game/event_queue.gd")
const Audio = preload("res://game/audio.gd")
const Ambience = preload("res://game/ambience.gd")
const Settings = preload("res://game/settings.gd")
const Stages = preload("res://game/stages.gd")
const PokerTable = preload("res://core/poker_table.gd")
const TableController = preload("res://game/table_controller.gd")
const Session = preload("res://game/session.gd")

func _run(args: Array) -> Dictionary:
	var out: Array = []
	var full := ["--headless", "--path", ProjectSettings.globalize_path("res://")] + args
	var code := OS.execute(OS.get_executable_path(), full, out, true)
	return {"code": code, "text": "\n".join(out)}

# ------------------------------------------------------------------ beurtklok / tijdbank

func test_klok_constanten_en_tijdbank_groei() -> void:
	assert_eq(TurnClock.BASE_DEFAULT, 20.0, "standaard beurt 20 s")
	assert_eq(TurnClock.BANK_START, 30.0, "tijdbank start 30 s")
	assert_eq(TurnClock.BANK_MAX, 60.0, "tijdbank max 60 s")
	assert_eq(TurnClock.bank_cap(0), 30.0, "0 handen: 30 s")
	assert_eq(TurnClock.bank_cap(9), 30.0, "9 handen: nog 30 s")
	assert_eq(TurnClock.bank_cap(10), 35.0, "10 handen: +5 s")
	assert_eq(TurnClock.bank_cap(50), 55.0, "+5 per 10 handen")
	assert_eq(TurnClock.bank_cap(60), 60.0, "60 handen: max 60 s")
	assert_eq(TurnClock.bank_cap(500), 60.0, "nooit boven 60 s")
	var c = TurnClock.new()
	assert_eq(c.base, 20.0, "controller-constante als standaard")
	c.note_hand_played(9)
	assert_eq(c.bank_available(), 30.0, "na 9 handen nog 30 s")
	c.note_hand_played()
	assert_eq(c.bank_available(), 35.0, "na 10 handen 35 s")
	c.note_hand_played(50)
	assert_eq(c.bank_available(), 60.0, "na 60 handen 60 s (max)")
	c.note_hand_played(100)
	assert_eq(c.bank_available(), 60.0, "blijft op 60 s")

func test_beurt_is_basis_plus_bank_en_loopt_door_op_de_bank() -> void:
	var c = TurnClock.new()
	var total: float = c.begin()
	assert_eq(total, 50.0, "beurt = 20 s basis + 30 s bank")
	assert_eq(c.remaining(), 50.0, "resterend bij begin")
	assert_true(c.active(), "klok loopt")
	var r: Dictionary = c.tick(19.0)
	assert_true(absf(float(r["remaining"]) - 31.0) < 0.001, "na 19 s: 31 s over")
	assert_true(not bool(r["in_bank"]), "nog in de basisbeurt")
	r = c.tick(2.0)
	assert_eq(float(r["base_left"]), 0.0, "basisbeurt op na 20 s")
	assert_true(absf(float(r["bank_left"]) - 29.0) < 0.001, "bank aangesproken: 29 s over")
	assert_true(bool(r["in_bank"]), "nu in de tijdbank")
	assert_true(c.in_bank(), "in_bank()")
	r = c.tick(29.0)
	assert_true(bool(r["timed_out"]), "bank op: time-out")
	assert_true(not c.active(), "klok staat stil")
	assert_eq(c.remaining(), 0.0, "0 s over")

func test_waarschuwing_en_tikken_laatste_5_seconden() -> void:
	var plan: Array = TurnClock.cue_plan(50.0)
	assert_eq(plan.size(), 5, "waarschuwing + 4 tikken in de laatste 5 s")
	assert_eq(plan[0]["ev"], "time_warn", "eerst de waarschuwing")
	assert_eq(float(plan[0]["at"]), 45.0, "waarschuwing bij 5 s over (45 s na begin)")
	for k in [1, 2, 3, 4]:
		assert_eq(plan[k]["ev"], "time_tick", "tik %d" % k)
		assert_eq(float(plan[k]["at"]), 50.0 - float(5 - k), "tik bij %d s over" % (5 - k))
	assert_eq(TurnClock.cue_plan(4.0).size(), 0, "korte beurt (<6 s): geen tikken")
	# gesimuleerde klok: tikken vallen precies op 5,4,3,2,1 s over
	var c = TurnClock.new()
	c.begin()
	var fired: Array = []
	var dt := 0.5
	var steps := 0
	while c.active() and steps < 400:
		var r: Dictionary = c.tick(dt)
		for ev in r["cues"]:
			fired.append([ev, float(r["remaining"])])
		steps += 1
	assert_eq(fired.size(), 5, "vijf klok-geluiden")
	assert_eq(fired[0][0], "time_warn", "waarschuwing bij 5 s")
	assert_true(float(fired[0][1]) <= 5.0 and float(fired[0][1]) > 4.5, "waarschuwing in laatste 5 s (%.2f)" % float(fired[0][1]))
	for k in range(1, 5):
		assert_eq(fired[k][0], "time_tick", "tik %d" % k)
		assert_true(float(fired[k][1]) <= 5.0 - k + 0.01 and float(fired[k][1]) > 4.5 - k, "tik op %d s over" % (5 - k))

func test_timeout_check_of_fold_en_twee_op_rij_away() -> void:
	var c = TurnClock.new()
	c.begin()
	c.tick(100.0)
	assert_true(c.timed_out(), "time-out na basis + bank")
	var away: bool = c.record_timeout()
	assert_true(not away, "eerste time-out: nog niet away")
	assert_eq(c.timeouts_streak, 1, "streak 1")
	assert_true(not c.away, "nog niet away")
	c.record_action()
	assert_eq(c.timeouts_streak, 0, "een actie breekt de reeks")
	c.record_timeout()
	assert_eq(c.timeouts_streak, 1, "weer 1")
	away = c.record_timeout()
	assert_true(away, "tweede op rij: automatisch away")
	assert_true(c.away, "away-vlag gezet")
	assert_true(c.record_timeout(), "blijft away")
	# andere speler/instelling: kortere basisbeurt werkt ook (configureerbaar)
	var c2 = TurnClock.new()
	assert_eq(c2.begin(8.0), 38.0, "basis overschreven via turn_time (8 + 30)")
	c2.tick(8.0)
	assert_true(c2.in_bank(), "na 8 s op de bank")

func test_controller_klok_en_away_api() -> void:
	var ctrl = TableController.new()
	assert_eq(ctrl.turn_time, 20.0, "controller default beurt 20 s (was 30)")
	ctrl.num_bots = 2
	ctrl.rng_seed = 4
	ctrl.speed = 40.0
	ctrl.wait_for_presentation = false
	ctrl.clock_manual = true
	ctrl.setup()
	assert_eq(ctrl.turn_clock_base(), 20.0, "API: basisbeurt")
	assert_eq(ctrl.turn_clock_bank(), 30.0, "API: bank")
	# Handmatig een beurt starten op de controller (zonder de loop): klok loopt en time-out geeft check/fold
	ctrl.hand = ctrl.table.begin_hand()
	ctrl.hand.current = 0
	ctrl._awaiting_human = true
	ctrl._turn_token += 1
	ctrl._clock_seat = 0
	ctrl.turn_clock.begin(ctrl.turn_time)
	var away_events: Array = []
	ctrl.away_changed.connect(func(seat, flag): away_events.append([seat, flag]))
	var timeout_events: Array = []
	ctrl.turn_timeout.connect(func(seat): timeout_events.append(seat))
	var got_choice: Array = []
	ctrl.human_decided.connect(func(c): got_choice.append(c))
	var cues: Array = []
	Audio.reset_audio_state()
	Audio.tracing = true
	for k in 50:
		var r: Dictionary = ctrl.advance_clock(1.0)
		for ev in r["cues"]:
			cues.append(ev)
		if r.get("timed_out", false):
			break
	assert_eq(got_choice.size(), 1, "time-out gaf een beslissing")
	assert_true(got_choice[0].get("action", "") in ["check", "fold"], "time-out actie is check of fold: %s" % str(got_choice[0]))
	assert_eq(timeout_events, [0], "time-out-signaal voor HUD")
	assert_eq(cues.size(), 5, "controller speelt waarschuwing + 4 tikken")
	assert_eq(cues[0], "time_warn", "time_warn bij 5 s")
	assert_true(Audio.trace.has("time_warn") and Audio.trace.has("time_tick"), "tikken in Audio-trace")
	Audio.tracing = false
	ctrl.free()
	# away instellen (HUD-optie Away from table) en weer terug
	var c2 = TableController.new()
	c2.num_bots = 1
	c2.rng_seed = 4
	c2.setup()
	var ev2: Array = []
	c2.away_changed.connect(func(seat, flag): ev2.append([seat, flag]))
	assert_true(not c2.is_away(), "standaard niet away")
	c2.set_away(true)
	assert_true(c2.is_away(), "is_away na set_away(true)")
	assert_true(c2.table.seats[0].sit_out, "stoel 0 sat-out")
	assert_eq(ev2, [[0, true]], "away_changed gemeld")
	c2.set_away(false)
	assert_true(not c2.is_away() and not c2.table.seats[0].sit_out, "weer terug aan tafel")
	c2.free()

func test_sat_out_doet_niet_mee_in_core() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var t = PokerTable.new(rng, 5, 10)
	t.add_seat("You", 1000)
	t.add_seat("A", 1000)
	t.add_seat("B", 1000)
	assert_eq(t.players_ready(), 3, "drie spelers klaar")
	t.seats[0].sit_out = true
	assert_eq(t.players_ready(), 2, "sat-out telt niet mee")
	assert_eq(t.players_with_chips(), 3, "fiches blijven op tafel")
	var h = t.begin_hand()
	assert_true(h != null, "hand gaat door met de overige twee")
	assert_true(not h.seats[0].in_hand, "sat-out krijgt geen kaarten")
	assert_eq(h.seats[0].hole.size(), 0, "geen hole cards")
	assert_true(h.seats[1].in_hand and h.seats[2].in_hand, "andere twee doen mee")
	# knop slaat de sat-out-speler over
	t.button = 2
	t._advance_button()
	assert_true(t.button != 0, "knop gaat niet naar een sat-out-speler")
	# met maar 1 actieve speler begint er geen hand
	t.seats[2].stack = 0
	assert_eq(t.players_ready(), 1, "nog 1 speler over")
	assert_true(t.begin_hand() == null, "geen hand met <2 actieve spelers")

# ------------------------------------------------------------------ gebeurteniswachtrij

func _ev(name: String, dur: float, kind := "anim", extra := {}) -> Dictionary:
	var e := {"name": name, "dur": dur, "kind": kind}
	e.merge(extra, true)
	return e

func test_queue_nominale_volgorde_en_direct() -> void:
	var q = EventQueue.new()
	assert_eq(q.enqueue(_ev("log", 0.0, "log")), "direct", "log/HUD gaan direct")
	assert_eq(q.enqueue(_ev("hud", 0.0, "hud")), "direct", "hud direct")
	assert_eq(q.size(), 0, "directe gebeurtenissen komen niet in de rij")
	assert_eq(q.enqueue(_ev("deal", 0.4, "anim")), "queued", "animatie in de rij")
	assert_eq(q.enqueue(_ev("chips", 0.6, "audio")), "queued", "audio in de rij")
	assert_eq(q.size(), 2, "twee in de rij")
	var out: Array = q.tick(0.5)
	assert_true(out.any(func(r): return r["phase"] == "start" and r["event"]["name"] == "deal"), "deal start")
	assert_true(out.any(func(r): return r["phase"] == "done" and r["event"]["name"] == "deal"), "deal klaar")
	assert_eq(q.current_name(), "chips", "volgende loopt")
	out = q.tick(0.7)
	assert_true(out.any(func(r): return r["phase"] == "done" and r["event"]["name"] == "chips"), "chips klaar")
	assert_true(q.is_empty(), "rij leeg")
	assert_eq(q.rate(), 1.0, "geen achterstand: 1x")

func test_queue_inhalen_2x_bij_1_5_s_en_springen_bij_4_s() -> void:
	var q = EventQueue.new()
	q.enqueue(_ev("a", 0.8))
	q.enqueue(_ev("b", 0.8))
	q.enqueue(_ev("c", 0.4))
	assert_true(q.backlog() > 1.5, "achterstand > 1,5 s (%.1f)" % q.backlog())
	assert_eq(q.rate(), 2.0, "2x tempo bij >1,5 s achterstand")
	assert_true(q.should_rush(), "inhaalstand aan")
	# 2x tempo: een gebeurtenis van 0,4 s duurt 0,2 s echte tijd
	var q2 = EventQueue.new()
	q2.enqueue(_ev("x", 1.0))
	q2.enqueue(_ev("y", 0.75))     # backlog 1.75 > 1.5 -> 2x
	assert_eq(q2.rate(), 2.0, "2x")
	# exact: in 0,5 s echte tijd is een gebeurtenis van 1,0 s klaar (2x tempo)
	var q3 = EventQueue.new()
	q3.enqueue(_ev("x", 1.0))
	q3.enqueue(_ev("y", 0.75))
	q3.tick(0.49)
	assert_eq(q3.current_name(), "x", "na 0,49 s (0,98 nominaal) nog bezig")
	var out: Array = q3.tick(0.02)
	assert_true(out.any(func(r): return r["phase"] == "done" and r["event"]["name"] == "x"), "na 0,5 s echte tijd klaar (2x tempo)")
	# >4 s achterstand: spring naar eindtoestand, end-callable aangeroepen, rij leeg
	var q4 = EventQueue.new()
	var ended: Array = []
	for i in 5:
		q4.enqueue(_ev("e%d" % i, 1.0, "anim", {"end": func(): ended.append(i)}))
	assert_true(q4.should_jump(), "achterstand >4 s (%.1f)" % q4.backlog())
	out = q4.tick(0.016)
	assert_true(out.any(func(r): return r["phase"] == "jump"), "jump-record")
	assert_eq(out.filter(func(r): return r["phase"] == "skip").size(), 5, "alle vijf overgeslagen")
	assert_eq(ended.size(), 5, "eindtoestand van elke gebeurtenis toegepast")
	assert_true(q4.is_empty(), "rij leeg na sprong")

func test_queue_eigen_beurt_wacht_nooit() -> void:
	var q = EventQueue.new()
	var ended: Array = []
	for i in 6:
		q.enqueue(_ev("anim%d" % i, 1.0, "anim", {"end": func(): ended.append(i)}))
	assert_true(q.should_jump(), "lange rij (>4 s)")
	assert_eq(q.push_urgent(_ev("own_turn", 0.05, "own")), "queued", "urgente gebeurtenis vooraan")
	assert_true(q.should_jump() == false, "na urgent is de oude rij weg: geen sprong meer nodig")
	var out: Array = q.tick(0.0)
	assert_true(out.any(func(r): return r["phase"] == "urgent"), "oude presentaties overgeslagen")
	assert_eq(ended.size(), 6, "eindtoestand van de overgeslagen presentaties toegepast")
	assert_true(out.any(func(r): return r["phase"] == "start" and r["event"]["name"] == "own_turn"), "eigen beurt start meteen (zelfde frame)")
	# begin_own_turn breekt de rij direct af (< 100 ms) en geeft de actiebalk vrij
	var q2 = EventQueue.new()
	q2.enqueue(_ev("long", 3.5))
	q2.enqueue(_ev("more", 0.5))
	var t0 := Time.get_ticks_usec()
	var skipped: Array = q2.begin_own_turn()
	var ms := (Time.get_ticks_usec() - t0) / 1000.0
	assert_eq(skipped.size(), 2, "twee presentaties vervallen")
	assert_eq(q2.size(), 0, "rij leeg: actiebalk wacht op niets")
	assert_true(ms < 100.0, "eigen beurt vrij in <100 ms (%.3f ms)" % ms)
	# directe soorten blijven direct, ook urgent
	assert_eq(q2.push_urgent(_ev("timeout", 0.0, "hud")), "direct", "eigen beurt/time-out zijn direct")

func test_controller_wachtrij_koppeling() -> void:
	var ctrl = TableController.new()
	assert_true(ctrl.use_event_queue, "wachtrij staat aan")
	assert_eq(ctrl.enqueue_presentation("log", 0.0, "log"), "direct", "HUD/log direct")
	assert_eq(ctrl.enqueue_presentation("deal", 0.4, "anim"), "queued", "animatie via queue")
	ctrl.queue_auto_tick = false
	ctrl.queue_auto_tick = false
	ctrl.use_event_queue = true
	ctrl.presentation_tick(0.0)
	assert_eq(ctrl.presentation_backlog(), 0.4, "backlog gemeld")
	ctrl.enqueue_presentation("a", 1.0)
	ctrl.enqueue_presentation("b", 0.8)
	assert_eq(ctrl.presentation_rate(), 2.0, "controller koppelt inhaalstand (rate 2x)")
	ctrl.presentation_tick(0.0)
	assert_true(Audio.rush, "Audio.rush aan bij inhalen (geluid overslaan)")
	for i in 4:
		ctrl.enqueue_presentation("x%d" % i, 1.0)
	assert_eq(ctrl.presentation_state(), 3, "stand 3: springen naar eindtoestand")
	ctrl.presentation_tick(0.016)
	assert_eq(ctrl.presentation_state(), 0, "na sprong rust")
	assert_true(not Audio.rush, "Audio.rush weer uit")
	Audio.rush = false
	ctrl.free()

# ------------------------------------------------------------------ geluid (CLD-011/012)

const PKR_EVENTS := ["shuffle", "deal_sweep", "peek_tick", "check_knock", "chip_tier_1", "chip_tier_2", "chip_tier_3",
	"allin_big", "fold_muck", "flop_ticks", "turn_cue", "time_warn", "time_tick", "pot_slide", "showdown_clap",
	"emote", "trick", "chat_tick", "ui_click"]

func test_pkr_geluidstabel() -> void:
	for ev in PKR_EVENTS:
		assert_true(Audio.EVENTS.has(ev), "PKR-gebeurtenis %s bestaat" % ev)
		var e: Dictionary = Audio.EVENTS.get(ev, {})
		assert_true(not e.is_empty(), "%s heeft een definitie" % ev)
		assert_true(Audio.stream(str(e.get("sound", ""))) != null, "%s heeft geluid %s" % [ev, e.get("sound", "")])
		assert_true(float(e.get("db", 0.0)) < 0.0, "%s staat onder 0 dB" % ev)
		for l in e.get("layers", []):
			assert_true(Audio.stream(str(l["sound"])) != null, "laag %s van %s bestaat" % [l["sound"], ev])
			assert_true(float(l["db"]) < 0.0, "laag van %s onder 0 dB" % ev)
	# flop = drie tikken (hoofdklank + 2 lagen), fiches 3 trappen oplopend in niveau
	assert_eq(Audio.EVENTS["flop_ticks"].get("layers", []).size(), 2, "flop: 3 tikken")
	assert_true(float(Audio.EVENTS["chip_tier_3"]["db"]) > float(Audio.EVENTS["chip_tier_2"]["db"]), "groot bedrag iets luider dan middel")
	assert_true(float(Audio.EVENTS["chip_tier_2"]["db"]) > float(Audio.EVENTS["chip_tier_1"]["db"]), "middel iets luider dan klein")
	# bestaande balans (test_audio) blijft: alle events onder 0 dB
	for ev in Audio.EVENTS:
		assert_true(float(Audio.EVENTS[ev]["db"]) < 0.0, "%s onder 0 dB" % ev)
	# nieuwe eigen klanken zijn loops/aanwezig
	for n in ["peek_tick", "chat_tick", "emote", "showdown", "amb_birds"]:
		assert_true(Audio.stream(n) != null, "eigen klank %s" % n)
	var birds: AudioStreamWAV = Audio.stream("amb_birds")
	assert_eq(birds.loop_mode, AudioStreamWAV.LOOP_FORWARD, "amb_birds loopt")

func test_prioriteit_inhalen_en_dosering() -> void:
	for ev in ["turn_cue", "time_warn", "time_tick", "win", "ui_click", "chat_tick"]:
		assert_true(Audio.PRIORITY.has(ev), "%s is prioriteit (eigen beurt/waarschuwing/UI)" % ev)
	Audio.reset_audio_state()
	Audio.tracing = true
	Audio.rush = true
	assert_true(not Audio.event("deal"), "bij inhalen: deal overgeslagen")
	assert_true(not Audio.event("chip_bet"), "bij inhalen: fiche-geluid overgeslagen")
	assert_true(not Audio.event("shuffle"), "bij inhalen: schudden overgeslagen")
	assert_true(Audio.event("turn_cue"), "eigen beurt klinkt altijd")
	assert_true(Audio.event("time_warn"), "tijdwaarschuwing klinkt altijd")
	assert_true(Audio.event("time_tick"), "klok-tik klinkt altijd")
	assert_true(Audio.event("ui_click"), "UI-klik klinkt altijd")
	assert_true(int(Audio.skipped.get("deal", 0)) >= 1, "overgeslagen geteld")
	Audio.rush = false
	assert_true(Audio.event("deal"), "zonder inhalen klinkt deal weer")
	assert_eq(Audio.trace, ["turn_cue", "time_warn", "time_tick", "ui_click", "deal"], "alleen wat echt klonk in de trace")
	Audio.tracing = false
	Audio.reset_audio_state()

func test_meer_dan_4_fiches_oudste_weg_en_bussen() -> void:
	assert_eq(Audio.MAX_CHIP_VOICES, 4, "max 4 fiche-klanken tegelijk")
	var voices := [0, 1, 2, 3, 4, 5]
	var keep: Array = Audio.trim_voices(voices, 4)
	assert_eq(keep, [2, 3, 4, 5], "de vier nieuwste blijven; de oudste vallen weg")
	assert_eq(Audio.trim_voices([0, 1], 4), [0, 1], "minder dan 4: alles blijft")
	for ev in ["chip_bet", "chip_tier_1", "chip_tier_2", "chip_tier_3", "chips_land", "allin_big"]:
		assert_true(Audio.CHIP_EVENTS.has(ev), "%s telt mee voor de 4-stemmen-regel" % ev)
	# volumebussen: spel/stem/omgeving/UI (Interface volgt de bestaande SFX-instelling, geen nieuwe optie)
	Audio.ensure_buses()
	for b in [Audio.BUS_SFX, Audio.BUS_VOICE, Audio.BUS_AMB, Audio.BUS_UI]:
		assert_true(AudioServer.get_bus_index(b) >= 0, "bus %s bestaat" % b)
		assert_eq(AudioServer.get_bus_send(AudioServer.get_bus_index(b)), &"Master", "bus %s via Master" % b)
	var old := [Settings.sfx_volume, Settings.amb_volume, Settings.voice_volume, Settings.music_volume]
	Settings.sfx_volume = 0.55
	Settings.amb_volume = 0.3
	Settings.voice_volume = 0.85
	Settings.music_volume = 0.2
	Settings._apply_volume()
	assert_true(absf(Audio.bus_linear(Audio.BUS_SFX) - 0.55) < 0.001, "spel-bus = SFX")
	assert_true(absf(Audio.bus_linear(Audio.BUS_UI) - 0.55) < 0.001, "UI-bus volgt SFX (geen nieuwe optie)")
	assert_true(absf(Audio.bus_linear(Audio.BUS_VOICE) - 0.85) < 0.001, "stem-bus")
	assert_true(absf(Audio.bus_linear(Audio.BUS_AMB) - 0.3) < 0.001, "omgeving-bus")
	Settings.sfx_volume = old[0]
	Settings.amb_volume = old[1]
	Settings.voice_volume = old[2]
	Settings.music_volume = old[3]
	Settings._apply_volume()
	# UI-events staan op de UI-bus; ruimtelijke events blijven op Effecten/Omgeving
	assert_eq(Audio.EVENTS["ui_click"]["bus"], Audio.BUS_UI, "UI-klik op Interface")
	assert_eq(Audio.EVENTS["chat_tick"]["bus"], Audio.BUS_UI, "chat-tik op Interface")
	assert_eq(Audio.EVENTS["deal"].get("bus", Audio.BUS_SFX), Audio.BUS_SFX, "deal positioneel op Effecten")

func test_geen_muziek_aan_tafel() -> void:
	assert_true(Audio.music_allowed(true), "standaard mag menu-muziek")
	Audio.set_table_mode(true)
	assert_true(not Audio.music_allowed(true), "aan tafel geen muziek")
	Audio.music(true, 0.5)
	assert_true(not Audio.music_playing(), "music(true) start niets aan tafel")
	Audio.set_table_mode(false)
	assert_true(Audio.music_allowed(true), "na tafelstand weer toegestaan")

func test_terrace_omgevingsbed_12_tot_18_db_onder_spel() -> void:
	var kind: String = "terrace"
	var layers: Dictionary = Ambience.layers_for(kind)
	assert_true(layers.has("amb_sea"), "Terrace: water")
	assert_true(layers.has("amb_wind"), "Terrace: wind")
	assert_true(layers.has("amb_birds"), "Terrace: vogels")
	for n in layers:
		assert_true(Audio.stream(n) != null, "ambient %s bestaat" % n)
		assert_eq(Audio.stream(n).loop_mode, AudioStreamWAV.LOOP_FORWARD, "ambient %s loopt" % n)
		for day in [0.0, 0.5, 1.0]:
			var db: float = Ambience.layer_db(n, day, kind)
			var gap: float = Ambience.bed_gap_db(n, day, kind)
			assert_true(gap >= 12.0 and gap <= 18.0, "%s op dag %.1f: %.1f dB onder spel (12-18)" % [n, day, gap])
			assert_true(db < -18.0, "%s zacht (%.1f dB)" % [n, db])
	# stage Terrace gebruikt de eigen bedmix
	assert_eq(Ambience.layers_for("terrace").size(), 3, "drie lagen")
	var st: Node3D = Stages.make("terrace")
	st.build()
	assert_eq(st.get("ambience_kind"), "terrace", "Terrace-stage kiest het terrace-omgevingsbed")
	st.free()

# ------------------------------------------------------------------ doorlopende tafel (driver)

func test_doorlopende_flow_timeout_away_en_volgende_hand() -> void:
	var r := _run(["--script", "res://tests/drivers/pkr_flow_flow.gd"])
	assert_eq(r["code"], 0, "exitcode van pkr_flow_flow: " + r["text"].right(1600))
	assert_true(r["text"].contains("PKR FLOW OK"), "time-out -> check/fold, tweede -> away/SAT OUT, volgende hand overgeslagen: " + r["text"].right(1600))
	for line in r["text"].split("\n"):
		if line.contains("SCRIPT ERROR") or line.contains("Parse Error"):
			assert_true(false, "fout in uitvoer: " + line)

# ------------------------------------------------------------------ plumb: opties, show-keuze, muck (CLD-014/015)

func test_controller_opties_en_show_keuze() -> void:
	var ctrl = TableController.new()
	ctrl.num_bots = 1
	ctrl.rng_seed = 4
	ctrl.setup()
	assert_true(ctrl.option_on("muck") and ctrl.muck_losing, "standaard: always muck losing aan")
	assert_true(ctrl.option_on("uncalled") and ctrl.never_show_uncalled, "standaard: never show uncalled aan")
	assert_true(ctrl.option_on("autoblinds") and ctrl.auto_post_blinds, "standaard: auto post blinds aan")
	assert_true(not ctrl.option_on("away"), "standaard: niet away")
	ctrl.set_option("muck", false)
	assert_true(not ctrl.muck_losing and not ctrl.option_on("muck"), "set_option muck uit")
	ctrl.set_muck_losing(true)
	assert_true(ctrl.muck_losing and ctrl.option_on("muck"), "set_muck_losing aan")
	ctrl.set_option("uncalled", false)
	assert_true(not ctrl.never_show_uncalled, "set_option uncalled uit")
	ctrl.set_option("autoblinds", false)
	assert_true(not ctrl.auto_post_blinds, "set_option autoblinds uit")
	ctrl.set_option("away", true)
	assert_true(ctrl.is_away() and ctrl.option_on("away") and ctrl.table.seats[0].sit_out, "set_option away = SAT OUT")
	ctrl.set_option("away", false)
	assert_true(not ctrl.is_away() and not ctrl.table.seats[0].sit_out, "set_option away uit")
	var shows: Array = []
	ctrl.show_choice.connect(func(seat: int, shown: bool): shows.append([seat, shown]))
	var lines: Array = []
	ctrl.log_line.connect(func(t: String): lines.append(t))
	ctrl.choose_show(true)
	assert_eq(shows, [[0, true]], "choose_show(true) meldt TOONT op de eigen stoel")
	assert_eq(ctrl.last_show_choice, 1, "laatste keuze = TOONT")
	assert_true(lines.back().contains("shows"), "logregel TOONT: " + lines.back())
	ctrl.choose_show(false, 1)
	assert_eq(shows.back(), [1, false], "choose_show(false, 1) meldt NIET TONEN op stoel 1")
	assert_true(lines.back().contains("mucks"), "logregel NIET TONEN: " + lines.back())
	ctrl.free()

func test_muck_losing_verbergt_eigen_hand_bij_showdown() -> void:
	var ctrl = TableController.new()
	ctrl.num_bots = 1
	ctrl.rng_seed = 4
	ctrl.speed = 1000.0
	ctrl.wait_for_presentation = false
	ctrl.setup()
	Engine.get_main_loop().root.add_child(ctrl)
	var hand = ctrl.table.begin_hand()
	assert_true(hand != null and hand.seats[0].in_hand and hand.seats[1].in_hand, "twee spelers in de hand")
	hand.phase = 5          # PokerHand.Phase.DONE
	hand.result = {"showdown": true, "payouts": [0, 100], "won": [0, 100], "refunds": [0, 0],
		"pots": [{"amount": 100, "winners": [1]}]}
	ctrl.hand = hand
	var got: Array = []
	ctrl.showdown.connect(func(hands: Dictionary): got.append(hands))
	ctrl.muck_losing = true
	await ctrl._open_hands(5)
	assert_eq(got.size(), 1, "showdown gemeld")
	assert_true(not got[0].has(0), "always muck losing: de verliezende eigen hand gaat niet open")
	assert_true(got[0].has(1), "de winnaar gaat wel open")
	ctrl._hands_shown = false
	ctrl.muck_losing = false
	await ctrl._open_hands(5)
	assert_true(got.back().has(0), "muck uit: de eigen hand gaat wel open")
	ctrl.queue_free()

func test_plumb_integratie_op_de_tafel() -> void:
	var r := _run(["--script", "res://tests/drivers/pkr_plumb_flow.gd"])
	assert_eq(r["code"], 0, "exitcode van pkr_plumb_flow: " + r["text"].right(2000))
	assert_true(r["text"].contains("PKR PLUMB OK"), "plumb-integratie (klok->HUD, queue->camera/audio/log, rush, opties, show): " + r["text"].right(2000))
