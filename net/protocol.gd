extends RefCounted
## Netwerkprotocol van Velvet Table (transport-agnostisch: ENet/LAN nu, later Steam of EOS).
## Berichten zijn Dictionaries met een type-veld "t". Codering: var_to_bytes zonder objecten,
## met een vaste kop (magic + protoversie). Binnenkomende berichten worden strikt gecontroleerd
## tegen een schema per type: onbekende types en velden vallen weg, verkeerde types of te grote
## waarden maken het bericht ongeldig. Zie work\notes\net.md voor de beschrijving.

const AvatarAppearance = preload("res://game/avatar/avatar_appearance.gd")
const AvatarSocial = preload("res://game/avatar/avatar_social.gd")

const PROTO := 4         # 4: tafelniveau bots, oplopende blinds (lobby), blinds per hand; 3 = realistische personages
const GAME_ID := "velvet-table"
const DEFAULT_PORT := 47610
const DISCOVERY_PORT := 47611
const MAX_SEATS := 6

const MAGIC := 0x56      # 'V'
const WIRE := 1          # codering (kop + var_to_bytes); los van PROTO, zodat een andere protoversie nog netjes geweigerd kan worden
const MAX_FROM_CLIENT := 1024      # bytes: client -> host (alleen intenties en chat)
const MAX_FROM_HOST := 32768       # bytes: host -> client (een state-snapshot is ~1-2 KB)
const MAX_BEACON := 512
const MAX_NAME := 20
const MAX_CHAT := 160
const MAX_INT := 1 << 40           # grotere getallen zijn rommel

## Tempo van de presentatie in seconden (host en client gebruiken dezelfde waarden, zodat ze gelijk lopen).
const PACE_HAND_START := 0.9
const PACE_ACTION := 0.45
const PACE_SWEEP := 0.5
const PACE_FLOP := 1.0
const PACE_STREET := 0.8
const PACE_SHOWDOWN := 1.6

## Tempo dat een client aankan (veld "pace" in hello, ontbreekt tot en met v0.5.0). Vanaf 1 speelt hij een kleine runout en de
## pauze tussen twee handen korter af. Vanaf 2 (proto 4) speelt hij ook de all-in-runout op het snellere LAN-tempo
## (net/protocol.gd: Protocol.net_runout). Zit er iemand met een oudere versie aan tafel, dan houdt de host het oude tempo aan:
## die client zou anders steeds verder achterlopen.
const PACE := 2
## Factor waarmee de all-in-runout op LAN (pace >= PACE) korter is: dezelfde volgorde en adempauzes, alleen sneller.
const NET_RUNOUT_SPEED := 1.55

## Duur van een runout-pauze op het snelle LAN-tempo.
static func net_runout(sec: float) -> float:
	return sec / NET_RUNOUT_SPEED

const ACTIONS := ["fold", "check", "call", "bet", "raise", "allin"]
const ENTRY_KINDS := ["post_sb", "post_bb", "fold", "check", "call", "bet", "raise", "allin"]
const SEAT_KINDS := ["empty", "human", "bot"]

## Schema-notatie per veld:
##   "int" | "bool" | "str:N" | "ints:N" (array van ints, max N) | "strs:N" (array van strings <= 40)
##   "list:N:sub" (array van max N dicts volgens SUB[sub]) | "dict:sub"
##   "app" = personage (AvatarAppearance, wire-vorm): alleen bekende sleutels, ints in bereik, naam <= 20; een ongeldig
##   "mc" = gezicht uit de character creator (alleen getallen; CreatorCatalog.clean controleert versie en bereik). Oudere
##   "ex" = accessoires per plek (wire-nummers uit ItemCatalog, volgorde SLOTS); onbekend nummer of verkeerde plek -> 0. Oudere
##   versies kennen die velden niet en tonen het Rocketbox-personage "md". Een ongeldig
##   personage laat het veld weg (het bericht blijft geldig). Moeten minstens "n" (naam) bevatten.
##   Een "?" vooraan betekent optioneel.
const FROM_CLIENT := {
	"hello": {"proto": "int", "game": "str:20", "name": "str:40", "token": "?str:64", "app": "?app", "buy": "?int", "pace": "?int"},
	# buy: fiches die de speler heeft; de host geeft hooguit de startstack. pace: zie PACE. Een oude host laat beide velden vallen.
	"action": {"seq": "int", "a": "str:8", "n": "?int"},
	"chat": {"text": "str:400"},
	"mood": {"m": "int"},
	"emote": {"e": "int", "lv": "?int"},       # lv: beheersing 1-3 (ontbreekt = 1)
	"peek": {},                                   # bewust opnieuw kijken (review VT-044/133): openbaar kijkgebaar
	"bye": {},
}

const FROM_HOST := {
	"welcome": {"proto": "int", "seat": "int", "token": "str:64", "table": "str:40", "max": "int"},
	"reject": {"code": "str:20", "reason": "str:200"},
	"lobby": {"name": "str:40", "max": "int", "sb": "int", "bb": "int", "stack": "int", "bots": "int",
		"started": "bool", "players": "list:6:player", "level": "?int", "blind_every": "?int", "peek": "?bool"},
	"state": {"you": "int", "hand_no": "int", "active": "bool", "button": "int", "sb": "int", "bb": "int",
		"board": "ints:5", "hole": "ints:2", "current": "int", "cur_bet": "int", "last_raise": "int",
		"seats": "list:6:pseat"},
	"hand": {"no": "int", "button": "int", "stacks": "ints:6", "in_hand": "ints:6", "names": "strs:6", "hole": "ints:2",
		"sb": "?int", "bb": "?int"},
	"act": {"s": "int", "a": "str:8", "n": "int", "to": "?int"},
	"board": {"ph": "int", "c": "ints:3"},
	"turn": {"s": "int", "ms": "int", "legal": "?dict:legal", "cur_bet": "?int", "last_raise": "?int"},
	"show": {"hands": "list:6:shown"},
	"result": {"payouts": "ints:6", "stacks": "ints:6", "board": "ints:5", "showdown": "bool", "desc": "strs:6", "refund": "?ints:6"},   # refund (optioneel): wat per stoel als niet-gecallde inzet terugkomt; oude clients negeren het veld, een oude host stuurt het niet
	"nack": {"seq": "int", "reason": "str:120"},
	"chat": {"s": "int", "name": "str:40", "text": "str:400"},
	"mood": {"s": "int", "m": "int"},
	"emote": {"s": "int", "e": "int", "lv": "?int"},
	"peek": {"s": "int"},
	"info": {"text": "str:200"},
	"end": {"reason": "str:40", "hands": "int", "stacks": "ints:6"},
	"closed": {"reason": "str:200"},
}

const SUB := {
	"player": {"seat": "int", "name": "str:40", "kind": "str:8", "conn": "bool", "stack": "int", "app": "?app"},
	"pseat": {"name": "str:40", "kind": "str:8", "conn": "bool", "stack": "int", "bet": "int", "total": "int",
		"in_hand": "bool", "folded": "bool", "all_in": "bool", "app": "?app"},
	"shown": {"s": "int", "c": "ints:2", "d": "str:40"},
	"legal": {"to_call": "int", "call_amount": "int", "can_check": "bool", "can_call": "bool", "can_raise": "bool",
		"kind": "str:6", "min_raise_to": "int", "max_raise_to": "int"},
	"app": {"n": "?str:20", "md": "?int", "fr": "?int", "bd": "?int", "sk": "?int", "hs": "?int", "hc": "?int", "fh": "?int", "of": "?int",
		"oc": "?int", "ac": "?int", "ey": "?int", "fs": "?int", "vc": "?int", "mc": "?ints:64", "ex": "?ints:16"},
	"beacon": {"game": "str:20", "proto": "int", "name": "str:40", "players": "int", "max": "int", "sb": "int",
		"bb": "int", "ver": "str:40", "port": "int", "started": "bool"},
}

# ------------------------------------------------------------------ codering

## Dictionary -> bytes (kop: magic, wire-versie, dan var_to_bytes).
static func encode(msg: Dictionary) -> PackedByteArray:
	var out := PackedByteArray([MAGIC, WIRE])
	out.append_array(var_to_bytes(msg))
	return out

## bytes -> Dictionary ({} bij rommel). Deserialiseert nooit objecten.
static func decode(data: PackedByteArray, max_size: int) -> Dictionary:
	if data.size() < 6 or data.size() > max_size:
		return {}
	if data[0] != MAGIC or data[1] != WIRE:
		return {}
	# het type van de variant staat in de eerste 4 bytes: alleen een Dictionary is toegestaan
	if data.decode_u32(2) & 0xFF != TYPE_DICTIONARY:
		return {}
	var v = bytes_to_var(data.slice(2))   # zonder allow_objects
	if typeof(v) != TYPE_DICTIONARY:
		return {}
	return v

## Controleert een bericht van de client (from_host=false) of van de host (from_host=true).
## Geeft een schone kopie terug met alleen bekende velden, of {} als het ongeldig is of het type onbekend.
static func validate(msg, from_host: bool) -> Dictionary:
	if typeof(msg) != TYPE_DICTIONARY:
		return {}
	var t = msg.get("t")
	if typeof(t) != TYPE_STRING:
		return {}
	var table: Dictionary = FROM_HOST if from_host else FROM_CLIENT
	if not table.has(t):
		return {}
	var clean := _check(msg, table[t])
	if clean.is_empty() and not table[t].is_empty():
		return {}
	clean["t"] = t
	return clean

static func validate_beacon(msg) -> Dictionary:
	if typeof(msg) != TYPE_DICTIONARY:
		return {}
	return _check(msg, SUB["beacon"])

## {} bij een fout; anders de schone kopie.
static func _check(d: Dictionary, schema: Dictionary) -> Dictionary:
	var out := {}
	for key in schema:
		var spec: String = schema[key]
		var optional := spec.begins_with("?")
		if optional:
			spec = spec.substr(1)
		if spec == "app":
			# personage: lenient (ongeldig -> veld weglaten), daarna gladgestreken door AvatarAppearance
			if d.has(key) and typeof(d[key]) == TYPE_DICTIONARY:
				var ac := _check_loose(d[key], SUB["app"])
				if not ac.is_empty():
					var clean := AvatarAppearance.sanitize_wire(ac)
					if not clean.is_empty():
						out[key] = clean
			continue
		if not d.has(key):
			if optional:
				continue
			return {}
		var ok := [true]
		var v = _value(d[key], spec, ok)
		if not ok[0]:
			return {}
		out[key] = v
	if out.is_empty() and not schema.is_empty():
		return {}
	return out

## Zoals _check, maar alle velden zijn optioneel en een fout veld wordt genegeerd (geen fout voor het hele object).
static func _check_loose(d: Dictionary, schema: Dictionary) -> Dictionary:
	var out := {}
	for key in schema:
		if not d.has(key):
			continue
		var spec: String = schema[key]
		if spec.begins_with("?"):
			spec = spec.substr(1)
		var ok := [true]
		var v = _value(d[key], spec, ok)
		if ok[0]:
			out[key] = v
	return out

static func _value(v, spec: String, ok: Array):
	var parts := spec.split(":")
	match parts[0]:
		"int":
			if typeof(v) != TYPE_INT or absi(v) > MAX_INT:
				ok[0] = false
			return v
		"bool":
			if typeof(v) != TYPE_BOOL:
				ok[0] = false
			return v
		"str":
			if typeof(v) != TYPE_STRING or v.length() > int(parts[1]):
				ok[0] = false
			return v
		"ints":
			if not (typeof(v) == TYPE_ARRAY or typeof(v) == TYPE_PACKED_INT32_ARRAY or typeof(v) == TYPE_PACKED_INT64_ARRAY) \
					or v.size() > int(parts[1]):
				ok[0] = false
				return null
			var arr: Array = []
			for x in v:
				if typeof(x) != TYPE_INT or absi(x) > MAX_INT:
					ok[0] = false
					return null
				arr.append(x)
			return arr
		"strs":
			if not (typeof(v) == TYPE_ARRAY or typeof(v) == TYPE_PACKED_STRING_ARRAY) or v.size() > int(parts[1]):
				ok[0] = false
				return null
			var sa: Array = []
			for x in v:
				if typeof(x) != TYPE_STRING or x.length() > 40:
					ok[0] = false
					return null
				sa.append(x)
			return sa
		"list":
			if typeof(v) != TYPE_ARRAY or v.size() > int(parts[1]):
				ok[0] = false
				return null
			var la: Array = []
			for x in v:
				if typeof(x) != TYPE_DICTIONARY:
					ok[0] = false
					return null
				var c := _check(x, SUB[parts[2]])
				if c.is_empty():
					ok[0] = false
					return null
				la.append(c)
			return la
		"dict":
			if typeof(v) != TYPE_DICTIONARY:
				ok[0] = false
				return null
			var c2 := _check(v, SUB[parts[1]])
			if c2.is_empty():
				ok[0] = false
			return c2
	ok[0] = false
	return null

# ------------------------------------------------------------------ hulpjes

## Spelersnaam opschonen: geen stuurtekens, max lengte, nooit leeg.
static func clean_name(s: String) -> String:
	var out := clean_text(s, MAX_NAME)
	return out if out != "" else "Player"

static func clean_text(s: String, max_len: int) -> String:
	var out := ""
	for ch in s:
		var c := ch.unicode_at(0)
		if c < 32 or c == 127 or (c >= 0x200B and c <= 0x200F) or (c >= 0x202A and c <= 0x202E):
			continue
		out += ch
	return out.strip_edges().left(max_len)

static func card_ok(c: int) -> bool:
	return c >= 0 and c < 52

## "ip:poort" -> ["ip", poort]; poort standaard DEFAULT_PORT. [] bij ongeldige invoer.
static func parse_address(s: String) -> Array:
	s = s.strip_edges()
	if s == "":
		return []
	var host := s
	var port := DEFAULT_PORT
	var idx := s.rfind(":")
	if idx > 0 and s.count(":") == 1:
		host = s.substr(0, idx)
		var p := s.substr(idx + 1)
		if not p.is_valid_int():
			return []
		port = int(p)
	if port < 1 or port > 65535 or host == "":
		return []
	return [host, port]
