extends RefCounted
## Stemmen: welke stem bij welk personage hoort, bedragen als woordgroepen, en het laden van de clips.
## De clips zijn eigen TTS-opnamen (ElevenLabs, eigen ontworpen stemmen; tools/voices/build_voices.py), zie
## assets/voices/LICENSE.txt. Ze staan als .vox (Ogg Vorbis) in assets/voices/<stem>/, zodat Godot ze niet
## importeert; we laden de bytes zelf. Het afspelen aan tafel doet TableVoices (table_voices.gd).

const DIR := "res://assets/voices/"
const Paths = preload("paths.gd")
const Card = preload("res://core/card.gd")
const OWN := "own"
## Zinnen die je zelf kunt inspreken (Character Creator). Ontbreekt er een (of een bedrag), dan valt die clip terug
## op de automatische TTS-stem van je personage.
const OWN_LINES := ["check", "call", "fold", "bet", "raise", "allin", "greet", "win", "nice_hand"]
const OWN_CAPTIONS := ["Check.", "Call.", "Fold.", "Bet.", "Raise.", "All in!", "Good luck, everyone.", "Thank you.", "Nice hand."]

## Vaste stem voor de twaalf presets (naam zoals in AvatarAppearance.presets()). Anderen: op naam gehasht.
const PRESET_VOICES := {
	"Marlène": "f1", "Isa": "f2", "Dolores": "f3", "Yara": "f4", "Charlotte": "f5", "Elena": "f6",
	"Victor": "m1", "Bruno": "m2", "Casper": "m3", "Kenji": "m4", "Malik": "m5", "Henri": "m6",
}

static var _index: Dictionary = {}
static var _cache: Dictionary = {}     # "stem/regel" -> AudioStream (of null als hij ontbreekt)
static var _variants: Dictionary = {}  # "regel" -> ["regel_0", "regel_1", ...]

static func index() -> Dictionary:
	if _index.is_empty():
		var txt := FileAccess.get_file_as_string(DIR + "voices.json")
		var d = JSON.parse_string(txt) if txt != "" else null
		_index = d if d is Dictionary else {"voices": {}, "lines": []}
	return _index

static func available() -> bool:
	return not index().get("voices", {}).is_empty()

## Alle stem-id's van één geslacht ("m" of "f"), gesorteerd.
static func pool(gender: String) -> Array:
	var out: Array = []
	var vs: Dictionary = index().get("voices", {})
	for id in vs:
		if vs[id].get("gender", "") == gender and not vs[id].get("dealer", false):
			out.append(id)
	out.sort()
	return out

## Alle TTS-stemmen: mannen eerst, dan vrouwen.
static func all_ids() -> Array:
	return pool("m") + pool("f")

## Gekozen stem van een uiterlijk als die bestaat ("" = automatisch; "own" telt hier niet mee).
static func chosen(look) -> String:
	var v: String = str(look.voice) if look != null and "voice" in look else ""
	return v if v != "" and index().get("voices", {}).has(v) else ""

## Automatische stem voor een uiterlijk (AvatarAppearance): preset-stem, anders op naam gehasht binnen het geslacht.
static func automatic(look) -> String:
	var nm: String = str(look.name) if look != null else ""
	var frame: String = str(look.frame) if look != null else "m"
	var id: String = PRESET_VOICES.get(nm, "")
	if id != "" and index().get("voices", {}).has(id) and id.begins_with(frame):
		return id
	var p := pool(frame)
	if p.is_empty():
		p = pool("m") + pool("f")
	if p.is_empty():
		return ""
	return p[absi(hash(nm.to_lower())) % p.size()]

## Voorkeursstem: de zelf gekozen stem, anders de automatische.
static func preferred(look) -> String:
	var c := chosen(look)
	return c if c != "" else automatic(look)

## Stemmen voor alle stoelen: ieder zijn voorkeur, maar nooit twee keer dezelfde stem aan één tafel
## (zolang er genoeg stemmen van dat geslacht zijn).
static func assign(looks: Array) -> Array:
	var out: Array = []
	var used := {}
	# zelf gekozen stemmen eerst vastleggen, zodat een bot die stem niet "inpikt"
	for look in looks:
		var c := chosen(look)
		if c != "":
			used[c] = true
	for look in looks:
		var want := preferred(look)
		var id := want
		if chosen(look) != "":
			out.append(id)
			continue
		if used.has(id):
			var p := pool(str(look.frame) if look != null else "m")
			var start := p.find(want)
			for k in p.size():
				var c: String = p[(start + 1 + k) % p.size()]
				if not used.has(c):
					id = c
					break
		used[id] = true
		out.append(id)
	return out

## Een bedrag als reeks clip-namen: 450 -> n4 hundred n50; 1500 -> n15 hundred; 2000 -> n2 thousand.
static func number_keys(n: int) -> Array:
	var out: Array = []
	if n <= 0:
		return out
	if n >= 1100 and n < 10000 and (n / 100) % 10 != 0:
		out.append("n%d" % (n / 100))
		out.append("hundred")
		if n % 100 > 0:
			out.append("n%d" % (n % 100))
		return out
	var th := n / 1000
	var rest := n % 1000
	if th > 0:
		out.append_array(number_keys(th) if th >= 100 else ["n%d" % th])
		out.append("thousand")
	if rest >= 100:
		out.append("n%d" % (rest / 100))
		out.append("hundred")
	if rest % 100 > 0:
		out.append("n%d" % (rest % 100))
	return out

## Willekeurige variant van een regel ("check" -> "check_2"); "" als die regel niet bestaat.
static func variant(line: String) -> String:
	if not _variants.has(line):
		var list: Array = []
		for l in index().get("lines", []):
			if l == line or (str(l).begins_with(line + "_") and str(l).substr(line.length() + 1).is_valid_int()):
				list.append(l)
		_variants[line] = list
	var v: Array = _variants[line]
	return "" if v.is_empty() else v[randi() % v.size()]

const DEALER := "dealer"

static func has_dealer() -> bool:
	return index().get("voices", {}).has(DEALER)

## Dealer: een kaart ("c_As"). Volgt de kaartcodering van core/card.gd (kleur * 13 + rang - 2). Tot en met 0.3.1
## rekende dit met rang = c / 4 en kleur = c % 4: dan noemde de dealer bij bijna elke kaart een andere kaart.
static func card_line(c: int) -> String:
	if c < 0 or c > 51:
		return ""
	return "c_" + Card.to_str(c)

## Dealer meldt het bord: "Flop. Ace of hearts. Seven of clubs. Two of spades." (phase 2 flop, 3 turn, 4 river), in
## dezelfde volgorde als de kaarten op tafel komen.
static func board_lines(phase: int, cards: Array) -> Array:
	var head: String = {2: "d_flop", 3: "d_turn", 4: "d_river"}.get(phase, "")
	var out: Array = [head] if head != "" else []
	for c in cards:
		var l := card_line(int(c))
		if l != "":
			out.append(l)
	return out

## Dealer meldt een handeling: "Seat three, raise to four hundred." (de eigen stoel: zonder stoelnummer).
static func dealer_action_lines(seat: int, entry: Dictionary) -> Array:
	var act := action_lines(entry, false, true)
	if act.is_empty():
		return act
	var out: Array = [] if seat == 0 else ["d_seat", "n%d" % (seat + 1)]
	return out + act

## Wat een stoel zegt bij een handeling uit het actielog ({"t": ..., "amount": ..., "to": ...}).
## chatter: soms een losse zin in plaats van "Fold.".
## Spelers noemen nooit een bedrag ("Bet", "Raise", ...); alleen de dealer (amounts = true) meldt het bedrag.
static func action_lines(entry: Dictionary, chatter: bool, amounts := false) -> Array:
	match str(entry.get("t", "")):
		"check": return [variant("check")]
		"call": return [variant("call")]
		"fold":
			if chatter and randf() < 0.18:
				return [variant("fold_chat")]
			return [variant("fold")]
		"bet":
			return [variant("bet")] + (number_keys(int(entry.get("to", entry.get("amount", 0)))) if amounts else [])
		"raise":
			var to := int(entry.get("to", 0))
			return ([variant("raise_to")] + number_keys(to)) if (amounts and to > 0) else [variant("raise")]
		"allin": return [variant("allin")]
	return []

## Map voor je eigen opnames (Documenten\My Games\Velvet Table\voice\<regel>.wav).
static func own_dir() -> String:
	return Paths.sub_dir("voice")

static func own_path(base_line: String) -> String:
	return own_dir().path_join(base_line + ".wav")

static func own_count() -> int:
	var n := 0
	for l in OWN_LINES:
		if FileAccess.file_exists(own_path(l)):
			n += 1
	return n

## "check_2" -> "check"; "raise_to_1" -> "raise_to".
static func base_line(line: String) -> String:
	var i := line.rfind("_")
	return line.substr(0, i) if i > 0 and line.substr(i + 1).is_valid_int() else line

## Eigen opname voor een regel, of null.
static func own_stream(line: String) -> AudioStream:
	var b := base_line(line)
	if not OWN_LINES.has(b):
		return null
	var key := OWN + "/" + b
	if _cache.has(key):
		return _cache[key]
	var s: AudioStream = null
	var path := own_path(b)
	if FileAccess.file_exists(path):
		s = AudioStreamWAV.load_from_file(path)
	_cache[key] = s
	return s

static func forget_own(line := "") -> void:
	if line == "":
		for l in OWN_LINES:
			_cache.erase(OWN + "/" + l)
	else:
		_cache.erase(OWN + "/" + base_line(line))

static func stream(voice: String, line: String) -> AudioStream:
	var key := voice + "/" + line
	if _cache.has(key):
		return _cache[key]
	var s: AudioStream = null
	var path := DIR + key + ".vox"
	if FileAccess.file_exists(path):
		var bytes := FileAccess.get_file_as_bytes(path)
		if not bytes.is_empty():
			s = AudioStreamOggVorbis.load_from_buffer(bytes)
	_cache[key] = s
	return s

static func clear_cache() -> void:
	_cache.clear()
