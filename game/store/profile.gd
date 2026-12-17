extends RefCounted
## Het profiel van de speler: Laurels, bezit, oefening, emotewiel en winstmoment, in saves\profile.cfg.
## Gebruik overal de gedeelde versie: `Profile.current().balance()`, `Profile.current().changed.connect(...)`.
## Tests maken een eigen: `Profile.new("pad")`.
##
## Schrijven: eerst helemaal naar .tmp, dan het oude bestand naar .bak en .tmp op zijn plek. Is het bestand kapot of half
## geschreven (geen [end]), dan komt .bak terug; is die ook kapot, dan een nieuw profiel. Een kapot bestand blijft als
## .broken staan. Een profiel van een nieuwere versie wordt gelezen maar niet overschreven.

signal changed                                  # saldo, bezit, oefening, wiel of teller veranderd
signal earned(amount: int, reason: String)      # er kwamen echt Laurels bij

enum { TOO_EXPENSIVE = 1, OWNED = 2, UNKNOWN = 3 }       # uitkomst van buy(), naast OK (0)

const Paths = preload("res://game/paths.gd")
const GameLog = preload("res://game/game_log.gd")
const Session = preload("res://game/session.gd")
const Items = preload("res://game/store/item_catalog.gd")
const Social = preload("res://game/avatar/avatar_social.gd")
const DiskWork = preload("res://game/store/disk_work.gd")

const VERSION := 1
const START_BALANCE := 500
const MAX_BALANCE := 1_000_000_000
const WHEEL := 8                      # plekken op het emotewiel
const DEFAULT_LOADOUT := ["emote_nod", "emote_thumb", "emote_applaud", "emote_shake", "trick_knuckles", "", "", ""]
const MASTERY := [0, 10, 40]          # zo vaak gedaan = niveau 1, 2, 3
const PRACTICE_PER_DAY := 10          # oefenen in de store telt per truc hooguit zoveel keer per dag mee

static var _shared = null

static func current() -> RefCounted:
	if _shared == null:
		_shared = load("res://game/store/profile.gd").new()
	return _shared

## Gedeeld profiel vervangen (tests); null = bij de volgende current() opnieuw uit het bestand.
static func use(p) -> void:
	_shared = p

var path := ""
var _balance := START_BALANCE
var _owned: Array = []                # id's; ook onbekende (van een nieuwere versie) blijven bewaard
var _uses := {}                       # id -> aantal keer gedaan
var _practice := {}                   # id -> aantal vandaag in de store geoefend
var _practice_day := ""
var _loadout: Array = DEFAULT_LOADOUT.duplicate()
var _celebration := ""
var _stats := {}                      # vrije tellers (dagdoelen, mijlpalen): naam -> int of String
var _readonly := false                # bestand van een nieuwere versie

func _init(p_path := "") -> void:
	path = p_path if p_path != "" else Paths.profile_file()
	_load()

# ------------------------------------------------------------------ Laurels

func balance() -> int:
	return _balance

## Mag deze sessie Laurels en oefening opleveren? Testruns en autoplay niet, tenzij er een eigen profielbestand is.
static func counts() -> bool:
	return OS.get_environment("VT_PROFILE_FILE") != "" or not (Session.test_mode or Session.autoplay > 0)

## Laurels erbij. Geeft wat er echt bij kwam (0 in testmodus en autoplay).
func earn(amount: int, reason: String) -> int:
	if amount <= 0 or not counts():
		return 0
	var add := mini(amount, MAX_BALANCE - _balance)
	_balance += add
	_store()
	if add > 0:
		earned.emit(add, reason)
	return add

func buy(id: String) -> int:
	var it := Items.by_id(id)
	if it.is_empty():
		return UNKNOWN
	if owns(id):
		return OWNED
	var price: int = it["price"]
	if price > _balance:
		return TOO_EXPENSIVE
	_balance -= price
	_owned.append(id)
	_store()
	return OK

func owns(id: String) -> bool:
	return Items.is_house(id) or (_owned.has(id) and not Items.by_id(id).is_empty())

# ------------------------------------------------------------------ oefening

func uses(id: String) -> int:
	return _uses.get(id, 0)

## Een keer gedaan. practice = in de store geoefend: telt maar PRACTICE_PER_DAY keer per dag. Geeft true als het meetelde.
func add_use(id: String, practice := false) -> bool:
	if not owns(id) or not counts():
		return false
	if practice:
		var day := Time.get_date_string_from_system()
		if day != _practice_day:
			_practice_day = day
			_practice = {}
		if _practice.get(id, 0) >= PRACTICE_PER_DAY:
			return false
		_practice[id] = _practice.get(id, 0) + 1
	_uses[id] = uses(id) + 1
	_store()
	return true

## Hoe vaak deze truc vandaag in de store geoefend is (telt mee tot PRACTICE_PER_DAY).
func practised_today(id: String) -> int:
	return _practice.get(id, 0) if _practice_day == Time.get_date_string_from_system() else 0

## Beheersing: 1 beginner, 2 geoefend, 3 meester.
func mastery(id: String) -> int:
	var u := uses(id)
	var m := 1
	for i in MASTERY.size():
		if u >= MASTERY[i]:
			m = i + 1
	return m

## Voor de spelbesturing: mag de speler emote `e` (wire-nummer) doen? Geeft het niveau (1-3), of 0 als hij hem niet heeft.
func emote_level(e: int) -> int:
	var it := Items.for_emote(Social.emote(e).get("key", ""))
	return mastery(it["id"]) if not it.is_empty() and owns(it["id"]) else 0

## Emote `e` is echt uitgevoerd: telt als oefening.
func count_emote(e: int) -> void:
	add_use(Items.for_emote(Social.emote(e).get("key", "")).get("id", ""))

# ------------------------------------------------------------------ emotewiel en winstmoment

## Acht item-id's; "" = lege plek.
func loadout() -> Array:
	return _loadout.duplicate()

## Plek i vullen met een eigen truc of emote, of leegmaken met "". Geeft false als dat niet kan.
func set_loadout(i: int, id: String) -> bool:
	if i < 0 or i >= WHEEL or not (id == "" or _fits_wheel(id)):
		return false
	_loadout[i] = id
	_store()
	return true

func _fits_wheel(id: String) -> bool:
	return Items.by_id(id).get("kind", "") in ["trick", "emote"] and owns(id)

## Winstmoment dat speelt na een grote pot; "" = geen.
func celebration() -> String:
	return _celebration

func set_celebration(id: String) -> bool:
	if id != "" and not (Items.by_id(id).get("kind", "") == "celebration" and owns(id)):
		return false
	_celebration = id
	_store()
	return true

# ------------------------------------------------------------------ tellers (dagdoelen, mijlpalen; pakket P1)

func stat(key: String, fallback = 0):
	return _stats.get(key, fallback)

## Meerdere tellers in een keer opslaan. Waarden: int of String.
func set_stats(d: Dictionary) -> void:
	for k in d:
		if typeof(d[k]) in [TYPE_INT, TYPE_STRING]:
			_stats[str(k)] = d[k]
	_store()

# ------------------------------------------------------------------ bestand

func _store() -> void:
	if _held:
		_unsaved = true
	else:
		save()
	changed.emit()

var _held := false
var _unsaved := false

## Meer wijzigingen achter elkaar (het einde van een hand): een keer schrijven, en niet op de hoofddraad.
func together(f: Callable) -> void:
	_held = true
	f.call()
	_held = false
	if _unsaved and not _readonly:
		DiskWork.later(path, _write.bind(_file()), true)
	_unsaved = false

func save() -> bool:
	if _readonly:
		return false
	if not DiskWork.settle(path):
		DiskWork.later(path, _write.bind(_file()), true)      # zit vast: achteraan in de rij
		return false
	return _write(_file())

func _file() -> ConfigFile:
	var c := ConfigFile.new()
	c.set_value("profile", "version", VERSION)
	c.set_value("profile", "balance", _balance)
	c.set_value("profile", "owned", _owned.duplicate())
	c.set_value("profile", "loadout", _loadout.duplicate())
	c.set_value("profile", "celebration", _celebration)
	c.set_value("profile", "uses", _uses.duplicate())
	c.set_value("profile", "practice_day", _practice_day)
	c.set_value("profile", "practice", _practice.duplicate())
	c.set_value("profile", "stats", _stats.duplicate())
	c.set_value("end", "complete", true)
	return c

func _write(c: ConfigFile) -> bool:
	var err := c.save(path + ".tmp")
	if err == OK and FileAccess.file_exists(path):
		if FileAccess.file_exists(path + ".bak"):
			DirAccess.remove_absolute(path + ".bak")
		err = DirAccess.rename_absolute(path, path + ".bak")
	if err == OK:
		err = DirAccess.rename_absolute(path + ".tmp", path)
	if err != OK:
		GameLog.warn.call_deferred("profiel opslaan mislukt (%d)" % err)
	return err == OK

func _load() -> void:
	if not DiskWork.settle(path):
		_readonly = true                 # half geschreven lijkt op kapot: dan liever niets aanraken
		return
	var damaged := false
	for p in [path, path + ".bak"]:
		if not FileAccess.file_exists(p):
			continue
		var c := _read(p)
		if c != null:
			_apply(c)
			if p != path:
				GameLog.warn("profiel hersteld uit de reservekopie (%s)" % p.get_file())
				save()
			return
		damaged = true
		GameLog.warn("profiel is beschadigd: %s (bewaard als .broken)" % p.get_file())
		if FileAccess.file_exists(p + ".broken"):
			DirAccess.remove_absolute(p + ".broken")
		DirAccess.rename_absolute(p, p + ".broken")
	if damaged:
		GameLog.warn("nieuw profiel gemaakt: ook de reservekopie was niet bruikbaar")

## Leest een profielbestand; null als het kapot of onvolledig is.
static func _read(p: String) -> ConfigFile:
	# half geschreven of vol rommel: herkennen voor ConfigFile erover struikelt
	if not FileAccess.get_file_as_bytes(p).get_string_from_utf8().contains("complete=true"):
		return null
	var c := ConfigFile.new()
	if c.load(p) != OK or not c.get_value("end", "complete", false) is bool:
		return null
	var v = c.get_value("profile", "version", 0)
	var b = c.get_value("profile", "balance", -1)
	if typeof(v) != TYPE_INT or v < 1 or typeof(b) != TYPE_INT or b < 0:
		return null
	return c

func _apply(c: ConfigFile) -> void:
	if c.get_value("profile", "version") > VERSION:
		_readonly = true
		GameLog.warn("profiel is van een nieuwere versie: wijzigingen worden niet opgeslagen")
	_balance = mini(c.get_value("profile", "balance"), MAX_BALANCE)
	for id in _typed(c, "owned", []):
		if typeof(id) == TYPE_STRING and not _owned.has(id):
			_owned.append(id)
	_uses = _counts_of(_typed(c, "uses", {}))
	_practice = _counts_of(_typed(c, "practice", {}))
	_practice_day = _typed(c, "practice_day", "")
	var st: Dictionary = _typed(c, "stats", {})
	for k in st:
		if typeof(k) == TYPE_STRING and typeof(st[k]) in [TYPE_INT, TYPE_STRING]:
			_stats[k] = st[k]
	var lo: Array = _typed(c, "loadout", DEFAULT_LOADOUT)
	for i in WHEEL:
		var id = lo[i] if i < lo.size() else ""
		_loadout[i] = id if typeof(id) == TYPE_STRING and _fits_wheel(id) else ""
	var cel: String = _typed(c, "celebration", "")
	_celebration = cel if Items.by_id(cel).get("kind", "") == "celebration" and owns(cel) else ""

static func _typed(c: ConfigFile, key: String, fallback):
	var v = c.get_value("profile", key, fallback)
	return v if typeof(v) == typeof(fallback) else fallback

static func _counts_of(d: Dictionary) -> Dictionary:
	var out := {}
	for k in d:
		if typeof(k) == TYPE_STRING and typeof(d[k]) == TYPE_INT and d[k] > 0:
			out[k] = d[k]
	return out
