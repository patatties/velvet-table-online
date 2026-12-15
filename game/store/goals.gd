extends RefCounted
## Dagdoelen en mijlpalen. Alles belonen gewoon spelen: nooit roekeloos inzetten, bluffen of bewust folden. Een doel gaat
## over handen die je gedeeld krijgt of die je uitspeelt, niet over hoe je ze speelt. Elke dag drie doelen van 50 Laurels,
## vast gekozen uit DAILY (zelfde doelen de hele dag, elke dag andere); mijlpalen zijn eenmalig, van 100 tot 1.000.
##
## Alles staat in het profiel (Profile.stat / set_stats), dus in hetzelfde bestand als de Laurels:
##   gd = datum van de dagtellers, gc_<teller> = tellers van vandaag, gdone = afgeronde doelen van vandaag ("id,id"),
##   lt_<naam> = tellers over alle dagen, ms = binnengehaalde mijlpalen ("id,id").
## Pure logica op een profiel dat je meegeeft (tests: Profile.new("pad")); geen nodes, geen uitbetaling: record() geeft de
## regels terug en de aanroeper (hand_awards.gd) betaalt ze uit.

const Card = preload("res://core/card.gd")

const REWARD := 50
const PER_DAY := 3

## Dagdoelen: id, teller (zie facts()), doel. Hooguit een doel per teller per dag, zodat er geen "speel 8" en "speel 15" samen komen.
const DAILY := [
	{"id": "play_8", "counter": "played", "target": 8},
	{"id": "play_15", "counter": "played", "target": 15},
	{"id": "play_25", "counter": "played", "target": 25},
	{"id": "win_2", "counter": "won", "target": 2},
	{"id": "win_3", "counter": "won", "target": 3},
	{"id": "win_5", "counter": "won", "target": 5},
	{"id": "showdown_win_1", "counter": "sd_won", "target": 1},
	{"id": "showdown_win_2", "counter": "sd_won", "target": 2},
	{"id": "pair_1", "counter": "pair", "target": 1},
	{"id": "pair_2", "counter": "pair", "target": 2},
	{"id": "suited_3", "counter": "suited", "target": 3},
	{"id": "suited_5", "counter": "suited", "target": 5},
	{"id": "ace_2", "counter": "ace", "target": 2},
	{"id": "ace_4", "counter": "ace", "target": 4},
	{"id": "broadway_2", "counter": "broadway", "target": 2},
	{"id": "made_2", "counter": "made", "target": 2},
	{"id": "strong_1", "counter": "strong", "target": 1},
	{"id": "knockout_1", "counter": "ko", "target": 1},
	{"id": "button_2", "counter": "button", "target": 2},
]

## Mijlpalen: id, teller (lt_...), doel, beloning.
const MILESTONES := [
	{"id": "hands_25", "stat": "hands", "target": 25, "reward": 100},
	{"id": "hands_100", "stat": "hands", "target": 100, "reward": 150},
	{"id": "hands_300", "stat": "hands", "target": 300, "reward": 250},
	{"id": "hands_1000", "stat": "hands", "target": 1000, "reward": 500},
	{"id": "hands_3000", "stat": "hands", "target": 3000, "reward": 1000},
	{"id": "pots_10", "stat": "pots", "target": 10, "reward": 100},
	{"id": "pots_75", "stat": "pots", "target": 75, "reward": 200},
	{"id": "pots_300", "stat": "pots", "target": 300, "reward": 500},
	{"id": "ko_3", "stat": "ko", "target": 3, "reward": 100},
	{"id": "ko_15", "stat": "ko", "target": 15, "reward": 250},
	{"id": "ko_60", "stat": "ko", "target": 60, "reward": 600},
	{"id": "days_3", "stat": "days", "target": 3, "reward": 150},
	{"id": "days_10", "stat": "days", "target": 10, "reward": 400},
	{"id": "days_30", "stat": "days", "target": 30, "reward": 1000},
	{"id": "strong_1", "stat": "strong", "target": 1, "reward": 100},
	{"id": "strong_10", "stat": "strong", "target": 10, "reward": 400},
]

const COUNTERS := ["played", "won", "sd_won", "pair", "suited", "ace", "broadway", "made", "strong", "ko", "button"]

static func today() -> String:
	return Time.get_date_string_from_system()

# ------------------------------------------------------------------ welke doelen vandaag

## De drie doelen van een dag (datum "JJJJ-MM-DD"): altijd dezelfde voor dezelfde dag, nooit twee op dezelfde teller.
static func for_day(day: String) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("velvet-table-goals-" + day)
	var pool: Array = DAILY.duplicate()
	var out: Array = []
	var used := {}
	while out.size() < PER_DAY and not pool.is_empty():
		var i := rng.randi_range(0, pool.size() - 1)
		var g: Dictionary = pool[i]
		pool.remove_at(i)
		if used.has(g["counter"]):
			continue
		used[g["counter"]] = true
		out.append(g)
	return out

# ------------------------------------------------------------------ tekst

static func text(g: Dictionary) -> String:
	var t: int = g["target"]
	match g["counter"]:
		"played": return TranslationServer.translate("Play %d hands") % t
		"won": return TranslationServer.translate("Win %d pots") % t
		"sd_won":
			return TranslationServer.translate("Win a pot at showdown") if t == 1 else TranslationServer.translate("Win %d pots at showdown") % t
		"pair":
			return TranslationServer.translate("Be dealt a pocket pair") if t == 1 else TranslationServer.translate("Be dealt %d pocket pairs") % t
		"suited": return TranslationServer.translate("Be dealt %d suited hands") % t
		"ace": return TranslationServer.translate("Be dealt an ace %d times") % t
		"broadway": return TranslationServer.translate("Be dealt two cards of ten or higher %d times") % t
		"made": return TranslationServer.translate("Show a pair or better %d times") % t
		"strong": return TranslationServer.translate("Win a pot with two pair or better")
		"ko": return TranslationServer.translate("Knock out an opponent")
		"button": return TranslationServer.translate("Play %d hands on the dealer button") % t
	return str(g["id"])

static func milestone_text(m: Dictionary) -> String:
	var t: int = m["target"]
	match m["stat"]:
		"hands": return TranslationServer.translate("Play %d hands") % t
		"pots": return TranslationServer.translate("Win %d pots") % t
		"ko": return TranslationServer.translate("Knock out %d opponents") % t
		"days": return TranslationServer.translate("Play on %d different days") % t
		"strong":
			return TranslationServer.translate("Win with a straight or better") if t == 1 else TranslationServer.translate("Win %d times with a straight or better") % t
	return str(m["id"])

# ------------------------------------------------------------------ lezen

static func _ids(s) -> Array:
	return Array(str(s).split(",", false))

## Telwaarde van vandaag; een teller van een eerdere dag telt als 0.
static func counter(profile, name: String, day := "") -> int:
	if day == "":
		day = today()
	return int(profile.stat("gc_" + name, 0)) if profile.stat("gd", "") == day else 0

## Voor het paneel: [{id, text, progress, target, done, reward}] van vandaag.
static func state(profile, day := "") -> Array:
	if day == "":
		day = today()
	var done: Array = _ids(profile.stat("gdone", "")) if profile.stat("gd", "") == day else []
	var out: Array = []
	for g in for_day(day):
		var p := mini(counter(profile, g["counter"], day), g["target"])
		out.append({"id": g["id"], "text": text(g), "progress": p, "target": g["target"], "done": done.has(g["id"]), "reward": REWARD})
	return out

## Mijlpalen met voortgang: [{id, stat, text, progress, target, done, reward}], in volgorde van de lijst.
static func milestones(profile) -> Array:
	var got := _ids(profile.stat("ms", ""))
	var out: Array = []
	for m in MILESTONES:
		var p := mini(int(profile.stat("lt_" + m["stat"], 0)), m["target"])
		out.append({"id": m["id"], "stat": m["stat"], "text": milestone_text(m), "progress": p, "target": m["target"],
			"done": got.has(m["id"]), "reward": m["reward"]})
	return out

## De eerstvolgende openstaande mijlpaal per soort (voor het paneel: niet alle zestien tonen).
static func next_milestones(profile) -> Array:
	var seen := {}
	var out: Array = []
	for m in milestones(profile):
		if m["done"] or seen.has(m["stat"]):
			continue
		seen[m["stat"]] = true
		out.append(m)
	return out

# ------------------------------------------------------------------ bijhouden

## Wat deze hand voor de tellers betekent. o is de hand-uitkomst van Rewards.for_hand plus
## hole: Array (eigen twee kaarten, [] = onbekend) en button: bool (de knop zat bij de speler).
static func facts(o: Dictionary) -> Dictionary:
	var f := {}
	if not o.get("played", false):
		return f
	var won: bool = int(o.get("won", 0)) > 0
	var sd: bool = o.get("showdown", false)
	var cat := int(o.get("category", -1))
	f["played"] = 1
	if won:
		f["won"] = 1
	if won and sd:
		f["sd_won"] = 1
	if sd and cat >= 1:
		f["made"] = 1
	if won and sd and cat >= 2:
		f["strong"] = 1
	if won and int(o.get("knockouts", 0)) > 0:
		f["ko"] = int(o["knockouts"])
	if o.get("button", false):
		f["button"] = 1
	var h: Array = o.get("hole", [])
	if h.size() == 2 and h[0] >= 0 and h[1] >= 0:
		var a: int = Card.rank(h[0])
		var b: int = Card.rank(h[1])
		if a == b:
			f["pair"] = 1
		if Card.suit(h[0]) == Card.suit(h[1]):
			f["suited"] = 1
		if a == 14 or b == 14:
			f["ace"] = 1
		if a >= 10 and b >= 10:
			f["broadway"] = 1
	return f

## Verwerkt een gespeelde hand in het profiel (tellers, doelen, mijlpalen) en geeft terug wat dat oplevert:
## {hand_of_day: int, lines: [{reason: "goal"|"milestone", amount, text}]}. Betaalt NIET uit. Een hand zonder `played` doet niets.
## Slaat alles in een keer op, voordat de aanroeper de Laurels bijschrijft: gaat er iets mis, dan is een beloning kwijt, nooit dubbel.
static func record(profile, o: Dictionary, day := "") -> Dictionary:
	var res := {"hand_of_day": 0, "lines": []}
	var f := facts(o)
	if f.is_empty():
		return res
	if day == "":
		day = today()
	var st := {}
	var done: Array = []
	var new_day: bool = profile.stat("gd", "") != day
	if new_day:
		# nieuwe dag: dagtellers terug naar nul; een speeldag erbij
		st["gd"] = day
		st["lt_days"] = int(profile.stat("lt_days", 0)) + 1
	else:
		done = _ids(profile.stat("gdone", ""))
	var today_n := {}
	for c in COUNTERS:
		var base := 0 if new_day else int(profile.stat("gc_" + c, 0))
		today_n[c] = base + int(f.get(c, 0))
		st["gc_" + c] = today_n[c]
	res["hand_of_day"] = today_n["played"]
	for g in for_day(day):
		if not done.has(g["id"]) and today_n[g["counter"]] >= g["target"]:
			done.append(g["id"])
			res["lines"].append({"reason": "goal", "amount": REWARD, "text": text(g)})
	st["gdone"] = ",".join(done)
	# over alle dagen
	var lt := {"hands": 1, "pots": int(f.get("won", 0)), "ko": int(f.get("ko", 0)), "strong": 1 if _strong_win(o) else 0}
	for k in lt:
		st["lt_" + k] = int(profile.stat("lt_" + k, 0)) + lt[k]
	var got := _ids(profile.stat("ms", ""))
	for m in MILESTONES:
		if got.has(m["id"]):
			continue
		var key: String = "lt_" + m["stat"]
		var v: int = int(st[key]) if st.has(key) else int(profile.stat(key, 0))
		if v >= m["target"]:
			got.append(m["id"])
			res["lines"].append({"reason": "milestone", "amount": m["reward"], "text": milestone_text(m)})
	st["ms"] = ",".join(got)
	profile.set_stats(st)
	return res

## Gewonnen met een straat of beter (zelfde regel als de bonus in Rewards).
static func _strong_win(o: Dictionary) -> bool:
	return o.get("played", false) and o.get("showdown", false) and int(o.get("won", 0)) > 0 and int(o.get("category", -1)) >= 4
