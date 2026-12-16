extends "case_base.gd"
## Winst-animatie: stack-weergave per grootte (game/chip_stack.gd), fiche-behoud bij het uitbetalen van gedeelde en
## zijpotten (game/win_chips.gd) en het binnenkomen van de fiches op de stack (ChipStack.grow_to).

const ChipStack = preload("res://game/chip_stack.gd")
const WinChips = preload("res://game/win_chips.gd")
const Hand = preload("res://core/poker_hand.gd")
const Bot = preload("res://core/bot.gd")
const Table = preload("res://core/poker_table.gd")

func _value(pairs: Array) -> int:
	var v := 0
	for p in pairs:
		v += p[0] * p[1]
	return v

func _top_denom(v: int) -> int:
	var pairs := ChipStack.display_breakdown(v)
	return pairs[0][0] if not pairs.is_empty() else 0

# ---------------------------------------------------------------- stack-weergave per grootte

func test_stack_groeit_merkbaar_met_het_bedrag() -> void:
	var old := ChipStack.unit
	ChipStack.unit = 10
	# een dubbele stack (onder het plafond) heeft merkbaar meer fiches: minstens 25% meer
	for v in [50, 100, 250, 500, 1000]:
		var a := ChipStack.chip_count(v)
		var b := ChipStack.chip_count(v * 2)
		assert_true(b >= int(a * 1.25), "%d -> %d: %d -> %d fiches (minstens 25%% meer)" % [v, v * 2, a, b])
	# start-stack (100 grote blinds) is een flinke stapel, geen handvol fiches
	assert_true(ChipStack.chip_count(1000) >= 60, "100 bb = minstens 60 fiches (%d)" % ChipStack.chip_count(1000))
	# meer geld = meer fiches tot het plafond; daarboven blijft de stapel (bijna) op het plafond staan
	var cap := ChipStack.MAX_COLUMN * ChipStack.MAX_COLUMNS
	var prev := 0
	for v in [5, 20, 75, 200, 600, 1500, 3000]:
		var n := ChipStack.chip_count(v)
		assert_true(n > prev, "%d: meer fiches dan een kleiner bedrag (%d <= %d)" % [v, n, prev])
		prev = n
	for v in [6000, 12000, 50000, 250000]:
		assert_true(ChipStack.chip_count(v) >= int(cap * 0.85), "%d: stapel blijft groot boven het plafond (%d)" % [v, ChipStack.chip_count(v)])
	ChipStack.unit = old

func test_stack_heeft_een_plafond_en_wisselt_naar_hogere_waarden() -> void:
	var old := ChipStack.unit
	ChipStack.unit = 10
	var cap := ChipStack.MAX_COLUMN * ChipStack.MAX_COLUMNS
	for v in [6000, 20000, 99999, 400000]:
		var n := ChipStack.chip_count(v)
		assert_true(n <= cap, "%d: hoogstens %d fiches (%d)" % [v, cap, n])
		var cols := 0
		for pair in ChipStack.display_breakdown(v):
			cols += ceili(pair[1] / float(ChipStack.MAX_COLUMN))
		assert_true(cols <= ChipStack.MAX_COLUMNS, "%d: past in %d kolommen (%d)" % [v, ChipStack.MAX_COLUMNS, cols])
		assert_eq(_value(ChipStack.display_breakdown(v)), v, "%d: waarde klopt" % v)
	# boven het plafond: hogere waarden (andere kleuren) in plaats van meer fiches
	assert_gt(_top_denom(6000), _top_denom(1000), "6.000 heeft hogere fiches dan 1.000")
	assert_gt(_top_denom(60000), _top_denom(6000), "60.000 heeft hogere fiches dan 6.000")
	assert_true(ChipStack.chip_count(4000) >= int(cap * 0.85), "400 bb zit tegen het plafond (%d)" % ChipStack.chip_count(4000))
	ChipStack.unit = old

func test_stackgrootte_in_verhouding_tot_de_blinds() -> void:
	var old := ChipStack.unit
	ChipStack.unit = 10
	var a := ChipStack.chip_count(1000)
	ChipStack.unit = 100
	var b := ChipStack.chip_count(10000)
	assert_true(absi(a - b) <= 3, "100 bb ziet er even groot uit, ook bij hogere blinds (%d vs %d)" % [a, b])
	ChipStack.unit = old

func test_layout_klopt_met_de_waarde() -> void:
	for v in [1, 37, 965, 3075, 25000]:
		var layout := ChipStack.layout(v)
		var total := 0
		for e in layout:
			total += e[0]
		assert_eq(total, v, "alle fiches samen zijn %d waard" % v)
		assert_eq(layout.size(), ChipStack.chip_count(v), "evenveel fiches als chip_count (%d)" % v)
		for e in layout:
			assert_true(e[1].origin.y > 0.0 and e[1].origin.y < ChipStack.CHIP_H * ChipStack.MAX_COLUMN, "fiche ligt op het vilt, in een kolom")

# ---------------------------------------------------------------- fiche-behoud bij uitbetalen

func _sums(list: Array) -> Dictionary:
	var s := {}
	for e in list:
		s[e["seat"]] = s.get(e["seat"], 0) + e["amount"]
	return s

func test_gedeelde_pot_met_oneven_fiche() -> void:
	var res := {"payouts": [51, 0, 50], "pots": [{"amount": 101, "eligible": [0, 1, 2], "winners": [0, 2]}]}
	var list := WinChips.streams(res)
	assert_eq(list.size(), 2, "twee stromen: één per winnaar")
	var s := _sums(list)
	assert_eq(s.get(0, 0), 51, "eerste winnaar krijgt de oneven fiche")
	assert_eq(s.get(2, 0), 50)
	assert_eq(list[0]["wave"], list[1]["wave"], "zelfde pot, zelfde moment")

func test_zijpotten_als_eigen_stromen_zijpot_eerst() -> void:
	# hoofdpot 150 (0 wint), zijpot 200 (2 wint), nog een zijpot 50 (3 krijgt zijn eigen overschot terug)
	var res := {"payouts": [150, 0, 200, 50], "pots": [
		{"amount": 150, "eligible": [0, 1, 2, 3], "winners": [0]},
		{"amount": 200, "eligible": [1, 2, 3], "winners": [2]},
		{"amount": 50, "eligible": [3], "winners": [3]}]}
	var list := WinChips.streams(res)
	assert_eq(list.size(), 3, "drie stromen")
	assert_eq(list[0]["seat"], 3, "de hoogste zijpot eerst")
	assert_eq(list[-1]["seat"], 0, "de hoofdpot als laatste")
	assert_true(list[0]["wave"] < list[1]["wave"] and list[1]["wave"] < list[2]["wave"], "elke pot een eigen moment")
	var s := _sums(list)
	for i in res["payouts"].size():
		assert_eq(s.get(i, 0), res["payouts"][i], "stoel %d krijgt precies zijn uitbetaling" % i)

func test_zonder_potten_een_stroom_per_winnaar() -> void:
	var list := WinChips.streams({"payouts": [0, 340, 0]})
	assert_eq(list.size(), 1)
	assert_eq(list[0]["seat"], 1)
	assert_eq(list[0]["amount"], 340)
	# klopt de potverdeling niet met de payouts, dan toch precies de payouts
	var bad := WinChips.streams({"payouts": [100, 0], "pots": [{"amount": 90, "winners": [0]}]})
	assert_eq(_sums(bad).get(0, 0), 100, "terugval op de payouts")

func test_fiche_behoud_over_veel_echte_handen() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026
	var table := Table.new(rng, 10, 20)
	var bots: Array = []
	for i in 5:
		table.add_seat("Bot%d" % i, 400 + i * 150)     # ongelijke stacks: veel all-ins en zijpotten
		var br := RandomNumberGenerator.new()
		br.seed = 77 + i
		bots.append(Bot.new(i % 3, br))
	var chooser := func(hand, i: int) -> Dictionary: return bots[i].decide(hand, i)
	var multi := 0
	var hands := 0
	for n in 400:
		if table.players_with_chips() < 2:
			for k in table.seats.size():
				table.seats[k].stack = 400 + k * 150
		var hand = table.play_hand(chooser)
		if hand == null:
			break
		hands += 1
		var res: Dictionary = hand.result
		var list := WinChips.streams(res)
		var s := _sums(list)
		var ok := true
		for i in res["payouts"].size():
			if int(s.get(i, 0)) != int(res["payouts"][i]):
				ok = false
		assert_true(ok, "hand %d: stromen tellen op tot de payouts %s" % [n, str(res["payouts"])])
		if list.size() > 1:
			multi += 1
	assert_true(hands > 100, "genoeg handen gespeeld (%d)" % hands)
	assert_true(multi > 0, "er zaten gedeelde of zijpotten tussen (%d)" % multi)

# ---------------------------------------------------------------- fiches komen binnen

func _instances(st) -> int:
	var n := 0
	for d in st._mmis:
		n += st._mmis[d].multimesh.instance_count
	return n

func _all_in_place(st) -> bool:
	for d in st._xfs:
		for q in st._xfs[d].size():
			if not (st._cur[d][q] as Transform3D).is_equal_approx(st._xfs[d][q]):
				return false
	return true

func test_grow_to_laat_fiches_landen_en_eindigt_netjes() -> void:
	var old_unit := ChipStack.unit
	ChipStack.unit = 10
	var pot := ChipStack.new(false)
	pot.pile = true
	pot.position = Vector3(0.0, 0.0, -0.3)
	pot.set_amount(600)
	var st := ChipStack.new(false)
	st.set_amount(1000)
	var before := ChipStack.chip_count(1000)
	var landed := [0]
	var done := [0]
	st.chip_landed.connect(func(_p, _n): landed[0] += 1)
	st.grown.connect(func(): done[0] += 1)
	var sources := pot.chip_transforms_global()
	assert_eq(sources.size(), ChipStack.chip_count(600), "de pot levert al zijn fiches")
	var dur := st.grow_to(1600, sources)
	assert_eq(st.amount, 1600, "stack staat meteen op het nieuwe bedrag")
	assert_true(dur > 0.3 and dur < 3.0, "duur redelijk (%.2f s)" % dur)
	assert_true(st.animating(), "animatie loopt")
	assert_true(ChipStack.chip_count(1600) > before, "de stack is groter geworden")
	assert_true(not _all_in_place(st), "nieuwe fiches zijn eerst nog onderweg")
	var t := 0.0
	while st.animating() and t < 10.0:
		st._process(1.0 / 60.0)
		t += 1.0 / 60.0
	assert_true(not st.animating(), "animatie stopt vanzelf")
	assert_true(absf(t - dur) < 0.1, "stopt na de opgegeven duur (%.2f vs %.2f)" % [t, dur])
	assert_eq(done[0], 1, "grown precies één keer")
	assert_eq(landed[0], sources.size(), "elke potfiche landt (%d)" % landed[0])
	assert_true(_all_in_place(st), "alle fiches liggen op hun plek")
	assert_eq(_instances(st), ChipStack.chip_count(1600), "geen fiches te veel of te weinig")
	assert_true(st._fly_root == null, "geen vliegende fiches meer")
	# sneller tempo (Game speed / Fast animations): korter
	st.anim_speed = 2.0
	var dur2 := st.grow_to(2400, pot.chip_transforms_global())
	var t2 := 0.0
	while st.animating() and t2 < 10.0:
		st._process(1.0 / 60.0)
		t2 += 1.0 / 60.0
	assert_true(t2 < dur2 * 0.6, "op dubbel tempo ongeveer half zo lang (%.2f van %.2f)" % [t2, dur2])
	# halverwege afbreken (nieuwe hand): alles meteen op zijn plek
	st.grow_to(3000, pot.chip_transforms_global())
	st._process(0.1)
	st.finish_now()
	assert_true(not st.animating() and _all_in_place(st), "finish_now rondt af")
	assert_eq(st.amount, 3000)
	st.free()
	pot.free()
	ChipStack.unit = old_unit

func test_grow_to_vanaf_lege_stack_en_zonder_bron() -> void:
	var st := ChipStack.new(false)
	st.grow_to(250, [])
	var t := 0.0
	while st.animating() and t < 10.0:
		st._process(1.0 / 30.0)
		t += 1.0 / 30.0
	assert_true(_all_in_place(st), "ook zonder pot-fiches komt alles op zijn plek")
	assert_eq(_instances(st), ChipStack.chip_count(250))
	st.free()

# ---------------------------------------------------------------- tempo2: uitbetaling strak

func test_uitbetaling_getal_begint_snel() -> void:
	# van de uitslag tot het stackgetal begint te tellen: <= 1,2 s, ook bij een showdown, een lange schuif en harken
	for showdown in [true, false]:
		for dist in [0.3, 0.6, 0.9]:
			for raked in [true, false]:
				var t: float = WinChips.first_count_delay(showdown, dist, raked)
				assert_true(t <= 1.2, "showdown=%s dist=%.1f geharkt=%s: %.2f s <= 1,2 s" % [showdown, dist, raked, t])
	# volgorde blijft: eerst de winnende kaarten laten zien, dan de pot, dan de fiches
	assert_true(WinChips.SHOW_WAIT > WinChips.FOLD_WAIT, "na een showdown eerst even de winnende kaarten laten zien")
	assert_true(WinChips.slide_duration(0.6) > WinChips.slide_duration(0.3), "verder schuiven duurt langer")
	assert_true(WinChips.RAKE_RELEASE < 0.4, "de fiches vertrekken tijdens het harken, niet erna")

# ---------------------------------------------------------------- rijke stapels: hogere waarden (f20-art, punt 15)

func test_rijker_geeft_hogere_kleuren() -> void:
	var old := ChipStack.unit
	ChipStack.unit = 10
	# start-stack: een paar zwarte; vanaf ~400 bb paars; daarna goud en blauw
	assert_eq(_top_denom(500), 25)
	assert_eq(_top_denom(1000), 100)
	assert_eq(_top_denom(1860), 100)
	assert_eq(_top_denom(6000), 500)
	assert_true(_top_denom(20000) >= 1000)
	assert_true(_top_denom(50000) >= 5000)
	# in een volle stapel is dat geen enkel fiche, maar een flink stuk van het bedrag, en geen muur van een kleur
	for v in [3000, 5000, 10000, 20000]:
		var hi := 0
		var pairs := ChipStack.display_breakdown(v)
		for p in pairs:
			if p[0] > pairs[pairs.size() - 1][0] * 4:
				hi += p[0] * p[1]
		assert_true(hi >= v * 0.35, "%d: een flink deel in hoge waarden (%d)" % [v, hi])
		assert_true(pairs.filter(func(p): return p[1] >= 5).size() >= 3, "%d: minstens drie kleuren (%s)" % [v, pairs])
	# meer zwart tussen de start-stack en het dubbele
	assert_gt(ChipStack.counts(1860)[100], ChipStack.counts(1000)[100])
	ChipStack.unit = old

func test_elke_stapel_klopt_en_past() -> void:
	var old := ChipStack.unit
	for u in [10, 20, 40, 100]:
		ChipStack.unit = u
		for v in range(u / 2, u * 1200, maxi(u * 7 / 2, 5)):
			var pairs := ChipStack.display_breakdown(v)
			assert_eq(_value(pairs), v, "waarde bij %d (bb %d)" % [v, u])
			assert_true(ChipStack.column_list(pairs).size() <= ChipStack.MAX_COLUMNS, "past in de kolommen bij %d (bb %d)" % [v, u])
			if v >= u * 20:
				assert_true(ChipStack.chip_count(v) >= ChipStack.target_chips(v) * 0.8, "genoeg fiches bij %d (bb %d): %d" % [v, u, ChipStack.chip_count(v)])
	ChipStack.unit = old

func test_inwisselen_als_laatste_en_niet_langer() -> void:
	var old := ChipStack.unit
	ChipStack.unit = 10
	var pot := ChipStack.new(false)
	pot.pile = true
	pot.position = Vector3(0.0, 0.0, -0.3)
	pot.set_amount(1200)
	var src := pot.chip_transforms_global()
	var a := ChipStack.new(false)
	a.set_amount(1900)
	var plain := a.grow_to(4100, src)
	a.finish_now()
	var st := ChipStack.new(false)
	st.set_amount(1900)
	var dur := st.grow_to(4100, src, {"tray": Vector3(0.0, 0.0, -0.45)})
	assert_true(dur <= plain + 0.35, "nauwelijks langer (%.2f tegen %.2f)" % [dur, plain])
	var late: Array = st._anim["flyers"].filter(func(f): return f.has("late"))
	assert_true(late.size() >= 1 and late.size() <= ChipStack.FINALE_MAX, "een paar hoge fiches uit de bak (%d)" % late.size())
	for f in late:
		assert_eq(f["d"], 500, "de nieuwe hoogste waarde")
		for g in st._anim["flyers"]:
			if not g.has("late"):
				assert_true(f["t0"] >= g["t0"] - 0.1, "pas na de pot")
	for k in 600:
		st._process(1.0 / 60.0)
	assert_true(not st.animating() and _all_in_place(st))
	assert_eq(_instances(st), ChipStack.chip_count(4100))
	for n in [pot, a, st]:
		n.free()
	ChipStack.unit = old

func test_hoge_fiches_vooraan_bij_de_anderen() -> void:
	var old := ChipStack.unit
	ChipStack.unit = 10
	var z := {}
	for e in ChipStack.layout(5000):
		if not z.has(e[0]):
			z[e[0]] = []
		z[e[0]].append(e[1].origin.z)
	var mean := func(a: Array) -> float: return a.reduce(func(x, y): return x + y, 0.0) / a.size()
	# -z is de kant van de pot
	assert_gt(mean.call(z[z.keys().max()]), mean.call(z[z.keys().min()]), "eigen stapel: hoge waarden aan de eigen kant")
	# bij de anderen ligt alles in één rij: geen hoge fiche verdwijnt achter kleingeld
	for e in ChipStack.layout(5000, false, true):
		assert_true(absf(e[1].origin.z) < ChipStack.CHIP_R, "%d in de voorste rij" % e[0])
	ChipStack.unit = old
