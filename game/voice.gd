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

## Wat de dealer zegt bij een nieuw bord. Alleen als het precies de nieuwe kaarten zijn (flop 3, turn en river 1): na herverbinden
## midden in een hand komt het hele bord in een keer binnen ("The turn" met vier kaarten), dan blijft de dealer stil. `fast`:
## versneld afspelen, dan alleen de kop ("The flop.") in plaats van een halve opsomming.
static func board_announcement(phase: int, cards: Array, fast := false) -> Array:
	var expected := 3 if phase == 2 else 1
	if cards.size() != expected:
		return []
	var lines := board_lines(phase, cards)
	return lines.slice(0, 1) if fast else lines

## Dealer meldt bij een inzet het bedrag: "Seat three, four hundred." (de eigen stoel: zonder stoelnummer). De handeling
## zelf ("Raise.") zegt de speler al; de dealer herhaalt die niet, anders klinkt elke actie dubbel. Alleen bij
## bet en raise (daar staat een bedrag bij). with_action: de spelers zijn stil (stemmen uit), dan zegt de dealer het hele
## "Seat three, raise to four hundred." en ook check, call, fold en all-in.
static func dealer_action_lines(seat: int, entry: Dictionary, with_action := false) -> Array:
	var t := str(entry.get("t", ""))
	var out: Array = [] if seat == 0 else ["d_seat", "n%d" % (seat + 1)]
	if with_action:
		var act := action_lines(entry, false, true)
		return [] if act.is_empty() else out + act
	if t != "bet" and t != "raise":
		return []
	var amount := number_keys(int(entry.get("to", entry.get("amount", 0))))
	return [] if amount.is_empty() else out + amount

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

## Tafelpraat die je zelf niet inspreekt: bij een eigen stem blijft die stil (of valt terug op je "Fold."/"Thank you.") in
## plaats van ineens met een vreemde stem te klinken. Handelingen (Check, Call, ...) vallen wel terug op je automatische stem.
const OWN_ALIAS := {"fold_chat": "fold", "win_big": "win"}
const CHATTER := ["fold_chat", "win", "win_big", "split", "nice_hand", "unlucky", "bust", "think", "greet"]
## Doelniveau van eigen opnames (RMS over de spraak, dBFS): gelijk aan de TTS-clips.
const OWN_TARGET_DB := -21.5

static func is_chatter(line: String) -> bool:
	return CHATTER.has(base_line(line))

## Eigen opname voor een regel, of null.
static func own_stream(line: String) -> AudioStream:
	var b := base_line(line)
	b = OWN_ALIAS.get(b, b)
	if not OWN_LINES.has(b):
		return null
	var key := OWN + "/" + b
	if _cache.has(key):
		return _cache[key]
	var s: AudioStream = null
	var path := own_path(b)
	if FileAccess.file_exists(path):
		s = normalize_wav(AudioStreamWAV.load_from_file(path))
	_cache[key] = s
	return s

## Eigen opname op gelijk volume en zonder stilte voor en na: stilte (meer dan 30 dB onder het luidste stuk) wordt eraf
## geknipt (met 20 ms marge), het spraakdeel krijgt RMS `target_db`, zonder dat de piek boven -1 dBFS komt
## (max. +24 dB versterking). Alleen 16-bit; ander formaat of stilte blijft ongewijzigd.
static func normalize_wav(s: AudioStreamWAV, target_db := OWN_TARGET_DB) -> AudioStreamWAV:
	if s == null or s.format != AudioStreamWAV.FORMAT_16_BITS:
		return s
	var d := s.data
	var ch := 2 if s.stereo else 1
	var n := d.size() / (2 * ch)
	var win := maxi(int(s.mix_rate * 0.01), 16)
	if n < win * 3:
		return s
	var mono := PackedFloat32Array()
	mono.resize(n)
	for i in n:
		var v := 0.0
		for c in ch:
			v += float(d.decode_s16((i * ch + c) * 2)) / 32768.0
		mono[i] = v / ch
	var nw := n / win
	var wr := PackedFloat32Array()
	wr.resize(nw)
	var top := 0.0
	for k in nw:
		var acc := 0.0
		for i in win:
			acc += mono[k * win + i] * mono[k * win + i]
		wr[k] = sqrt(acc / win)
		top = maxf(top, wr[k])
	if top < 0.0005:
		return s
	var thr := top * 0.0316
	var first := -1
	var last := -1
	var acc2 := 0.0
	var cnt := 0
	for k in nw:
		if wr[k] > thr:
			if first < 0:
				first = k
			last = k
			acc2 += wr[k] * wr[k]
			cnt += 1
	var pad := int(s.mix_rate * 0.02)
	var a := maxi(first * win - pad, 0)
	var b := mini((last + 1) * win + pad, n)
	var rms := sqrt(acc2 / maxf(cnt, 1))
	var peak := 0.0
	for i in range(a, b):
		peak = maxf(peak, absf(mono[i]))
	var gain := minf(db_to_linear(target_db) / rms, 0.891 / maxf(peak, 0.0001))
	gain = minf(gain, db_to_linear(24.0))
	var out := PackedByteArray()
	out.resize((b - a) * ch * 2)
	for i in range(a, b):
		for c in ch:
			var v := clampf(float(d.decode_s16((i * ch + c) * 2)) / 32768.0 * gain, -1.0, 1.0)
			out.encode_s16(((i - a) * ch + c) * 2, int(round(v * 32767.0)))
	var r := AudioStreamWAV.new()
	r.format = AudioStreamWAV.FORMAT_16_BITS
	r.mix_rate = s.mix_rate
	r.stereo = s.stereo
	r.data = out
	return r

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
