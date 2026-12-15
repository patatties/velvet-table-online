extends RefCounted
## Tells: kleine, leerbare lichaamssignalen per bot. Elk personage heeft vast twee "eigen" tells (afhankelijk van zijn
## naam en temperament), zodat een oplettende speler na een tijdje leert dat bv. Victor stil wordt met een sterke
## hand, of dat Isa sneller inzet als ze bluft. Het signaal is eerlijk met kans `honesty` (60-80%); anders laat het
## lichaam iets willekeurigs zien. Zo is het leerbaar maar niet uit te buiten.
## Puur rekenwerk (geen nodes): AvatarDirector vertaalt de uitkomst naar blik, tempo en friemelen van de AvatarActor.
## Werkt dus voor elk rig (Rocketbox nu, MetaHuman later) via dezelfde actor-methoden.

## Soorten tells:
##   stare_chips - sterk: kijkt bij de beurt langer en stil naar de eigen fiches;
##   stillness   - sterk: stiller (minder friemelen, trager knipperen); zwak/bluf: onrustiger;
##   quick_hands - bluf: zet sneller in (vlot gebaar); sterk: bedachtzaam, trager;
##   look_away   - bluf: kijkt na het inzetten weg (naar het uitzicht); sterk: kijkt de volgende speler aan;
##   recheck     - zwak/trekkend: kijkt na nieuwe boardkaarten vaker de eigen kaarten na; sterk: nooit;
##   sip_after   - bluf: neemt na het inzetten een slokje.
const KINDS := ["stare_chips", "stillness", "quick_hands", "look_away", "recheck", "sip_after"]

## Welke tells bij welk temperament passen (avatar_temperament.gd: zelfverzekerd, nerveus, ontspannen).
const POOL := [
	["stare_chips", "stillness", "look_away", "quick_hands"],
	["quick_hands", "recheck", "look_away", "sip_after"],
	["stillness", "sip_after", "stare_chips", "recheck"],
]

const STRONG := 0.7          # handsterkte (Bot.hand_strength) vanaf hier: sterk
const WEAK := 0.38           # hieronder: zwak; zwak en toch inzetten = bluf
const STATES := ["neutral", "strong", "weak", "bluff"]

## De vaste personages (bots heten zoals hun preset) hebben met de hand gekozen tells, zo verschillend mogelijk aan
## tafel en passend bij hun temperament (avatar_temperament.gd BY_PERSON). Andere namen: afgeleid van de naam.
const BY_PERSON := {
	"Victor": ["stare_chips", "stillness"], "Malik": ["look_away", "quick_hands"],
	"Dolores": ["quick_hands", "stare_chips"], "Kenji": ["stillness", "look_away"],
	"Casper": ["recheck", "look_away"], "Isa": ["quick_hands", "sip_after"],
	"Elena": ["recheck", "quick_hands"], "Charlotte": ["look_away", "sip_after"],
	"Bruno": ["sip_after", "stillness"], "Henri": ["stare_chips", "recheck"],
	"Yara": ["stare_chips", "sip_after"], "Marlène": ["stillness", "recheck"],
}

var person := ""
var kinds: Array = []        # de twee eigen tells
var honesty := 0.7           # kans dat het signaal de echte toestand toont
var gain := 1.0              # hoe sterk het signaal is (subtiel: 0,7-1,0)
var rng := RandomNumberGenerator.new()

## Vaste tells per personage: dezelfde naam en hetzelfde temperament geven altijd dezelfde tells. `seed_value` stuurt
## alleen de ruis (welke beslissingen eerlijk zijn); 0 = vast afgeleid van de naam.
func setup(p_person: String, temper: int, seed_value := 0) -> void:
	person = p_person
	var h := absi(("tells:" + p_person).hash())
	var pool: Array = POOL[clampi(temper, 0, POOL.size() - 1)]
	var a := h % pool.size()
	var b := (a + 1 + (h >> 3) % (pool.size() - 1)) % pool.size()
	kinds = [pool[a], pool[b]]
	if BY_PERSON.has(p_person) and pool.has(BY_PERSON[p_person][0]) and pool.has(BY_PERSON[p_person][1]):
		kinds = BY_PERSON[p_person].duplicate()
	honesty = 0.6 + float((h >> 7) % 21) / 100.0
	gain = 0.7 + float((h >> 12) % 31) / 100.0
	rng.seed = seed_value if seed_value != 0 else h

func has(kind: String) -> bool:
	return kinds.has(kind)

## Werkelijke toestand van de bot: sterk, zwak, bluf (zwak maar inzetten) of neutraal.
static func state_of(strength: float, aggressive: bool) -> String:
	if strength >= STRONG:
		return "strong"
	if strength < WEAK:
		return "bluff" if aggressive else "weak"
	return "neutral"

## Wat het lichaam laat zien: met kans `honesty` de echte toestand, anders iets willekeurigs (ruis).
func shown(state: String) -> String:
	if rng.randf() < honesty:
		return state
	return STATES[rng.randi() % STATES.size()]

## Signalen voor één beslissing. strength 0..1 (Bot.hand_strength), aggressive: de bot zet in of verhoogt
## (bij de beurt nog onbekend: false). Geeft:
##   state       - de echte toestand (voor tests en logs, niet zichtbaar)
##   shown       - wat het lichaam laat zien
##   calm        - -1 onrustig .. 1 stil (friemelen, knipperen, tikken)
##   chip_stare  - seconden naar de eigen fiches kijken bij de beurt (0 = niet)
##   speed       - tempo van het inzetgebaar (1 = normaal)
##   look_after  - "away", "stare" of ""
##   recheck     - extra kans om na nieuwe boardkaarten de kaarten na te kijken (kan negatief zijn)
##   sip         - kans op een slokje na het inzetten
func read(strength: float, aggressive: bool) -> Dictionary:
	var st := state_of(strength, aggressive)
	var sh := shown(st)
	var out := {"state": st, "shown": sh, "calm": 0.0, "chip_stare": 0.0, "speed": 1.0, "look_after": "",
		"recheck": 0.0, "sip": 0.0}
	var j := rng.randf_range(0.85, 1.15)      # kleine variatie, nooit twee keer precies hetzelfde
	if has("stillness"):
		out["calm"] = {"strong": 0.8, "weak": -0.35, "bluff": -0.7}.get(sh, 0.0) * gain * j
	if has("stare_chips") and sh == "strong":
		out["chip_stare"] = (1.6 + 0.8 * gain) * j
	if has("quick_hands"):
		out["speed"] = {"strong": 1.0 - 0.18 * gain, "bluff": 1.0 + 0.38 * gain}.get(sh, 1.0)
	if has("look_away"):
		out["look_after"] = {"strong": "stare", "bluff": "away"}.get(sh, "")
	if has("recheck"):
		out["recheck"] = {"strong": -1.0, "weak": 0.45 * gain, "bluff": 0.3 * gain}.get(sh, 0.0)
	if has("sip_after") and sh == "bluff":
		out["sip"] = 0.6 * gain
	return out
