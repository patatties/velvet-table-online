extends RefCounted
## De personages van de speler, elk met een eigen uiterlijk, fichebalans en eenvoudige statistiek, in saves\characters.cfg.
## Gebruik overal de gedeelde versie: `Roster.current().chips()`, `Roster.current().changed.connect(...)`.
## Tests maken een eigen: `Roster.new("pad")`. Aanschuiven en verrekenen doet bankroll.gd.
##
## Fiches die aan tafel staan zijn van `chips` af en staan als regel in `tables` ({sid, pid, at, stack}). Die regel is de enige
## bron: verrekenen haalt hem weg en telt hem op in dezelfde keer schrijven. Daardoor kan een stapel nooit twee keer of
## nul keer terugkomen, ook niet na een crash: recover() geeft regels terug waarvan het spel niet meer draait.
## Elke wijziging leest eerst het bestand opnieuw (een tweede spel kan ernaast draaien), onder een kort slot.
## Schrijven zoals profile.gd: .tmp, oude naar .bak, .tmp op zijn plek. Kapot -> .bak -> opnieuw vanaf avatar.cfg.

signal changed

const Paths = preload("res://game/paths.gd")
const GameLog = preload("res://game/game_log.gd")
const Session = preload("res://game/session.gd")
const AvatarStore = preload("res://game/avatar/avatar_store.gd")
const App = preload("res://game/avatar/avatar_appearance.gd")
const DiskWork = preload("res://game/store/disk_work.gd")
const CreatorCatalog = preload("res://game/avatar/creator_catalog.gd")
const ItemCatalog = preload("res://game/store/item_catalog.gd")

const VERSION := 1
const MAX := 12                       # personages
const START_CHIPS := 1000             # nieuw personage, en gratis opnieuw bij 0
const MAX_CHIPS := 1_000_000_000
const STALE_SEC := 12 * 3600          # tafelregel zonder nieuwe hand: ook terug als het procesnummer weer in gebruik is
const LOCK_MS := 400

enum { WRITING, DONE, FAILED }        # _owed

const META := &"vt_roster"

## Hangt aan de wortel van de boom en niet in een static var: die zou zijn eigen script vasthouden en bij het afsluiten een
## foutmelding geven ("resources still in use at exit").
static func current() -> RefCounted:
	var root: Window = Engine.get_main_loop().root
	if not root.has_meta(META):
		var r = load("res://game/store/roster.gd").new()
		root.set_meta(META, r)
		r.recover()
	return root.get_meta(META)

## Gedeelde verzameling vervangen (tests); null = bij de volgende current() opnieuw uit het bestand.
static func use(r) -> void:
	var root: Window = Engine.get_main_loop().root
	if r != null:
		root.set_meta(META, r)
	elif root.has_meta(META):
		root.remove_meta(META)

## Mag deze sessie balansen veranderen? Testruns, autoplay en losse scripts niet, tenzij er een eigen bestand is.
static func counts() -> bool:
	if OS.get_environment("VT_ROSTER_FILE") != "":
		return true
	var args := OS.get_cmdline_args()
	return not (Session.test_mode or Session.autoplay > 0 or Session.hud_demo or args.has("--script") or args.has("-s"))

var path := ""
var _chars: Array = []                # {id, chips, tables, hands, sessions, best, look (secties van AvatarStore)}
var _active := ""
var _apps := {}                       # id -> AvatarAppearance, gemaakt uit look
var _owed: Array = []                 # afgesloten tafels die nog naar schijf moeten, zie table_close_later()
var _hands: Array = []                # handen die nog naar schijf moeten, zie table_later()
var _hands_lock := Mutex.new()
var _readonly := false                # bestand van een nieuwere versie

func _init(p_path := "") -> void:
	path = p_path if p_path != "" else Paths.roster_file()
	_load()

# ------------------------------------------------------------------ lezen

func ids() -> Array:
	return _chars.map(func(c): return c["id"])

func size() -> int:
	return _chars.size()

func active_id() -> String:
	return _active

func has(id: String) -> bool:
	return not _find(id).is_empty()

## Uiterlijk (kopie) van een personage; zonder id het actieve.
func look(id := "") -> RefCounted:
	var c := _find(id)
	if c.is_empty():
		return App.presets()[0]
	if not _apps.has(c["id"]):
		_apps[c["id"]] = AvatarStore.from_sections(c["look"])
	return _apps[c["id"]].duplicate_app()

func name_of(id := "") -> String:
	return look(id).name

func chips(id := "") -> int:
	return _find(id).get("chips", 0)

## Fiches die nu aan een tafel staan (ook in een tweede spel).
func at_table(id := "") -> int:
	var n := 0
	for t in _find(id).get("tables", []):
		n += t["stack"]
	return n

func is_seated(id := "") -> bool:
	return not _find(id).get("tables", []).is_empty()

## Blut: niets meer, ook niet aan een tafel. Alleen dan zijn er gratis fiches.
func broke(id := "") -> bool:
	var c := _find(id)
	return not c.is_empty() and c["chips"] == 0 and c["tables"].is_empty()

## Koos de speler dit personage bewust (gemaakt, aangeklikt, aangepast, hernoemd of overgenomen uit avatar.cfg)? Nee: het is
## het standaardpersonage waarmee iedereen begint; over LAN geeft de host zo iemand een look die nog niemand heeft.
func chosen(id := "") -> bool:
	return _find(id).get("picked", false)

## {hands, sessions, best}
func stats(id := "") -> Dictionary:
	var c := _find(id)
	return {"hands": c.get("hands", 0), "sessions": c.get("sessions", 0), "best": c.get("best", 0)}

func _find(id := "") -> Dictionary:
	var want := id if id != "" else _active
	for c in _chars:
		if c["id"] == want:
			return c
	return {}

# ------------------------------------------------------------------ personages beheren

## Nieuw personage met START_CHIPS; wordt meteen het actieve. Zonder uiterlijk: een personage dat nog niet in gebruik is.
## Geeft het id, of "" als het vol is.
func create(app = null) -> String:
	var made := [""]
	_change(func():
		if _chars.size() >= MAX:
			return false
		var c := _new_char(AvatarStore.to_sections(app if app != null else _unused_preset()))
		c["picked"] = true
		_chars.append(c)
		_active = c["id"]
		made[0] = c["id"]
		return true)
	if made[0] != "":
		AvatarStore.override = null
	return made[0]

func _unused_preset() -> RefCounted:
	var used := {}
	for c in _chars:
		used[look(c["id"]).model] = true
	for p in App.presets():
		if not used.has(p.model):
			return p
	return App.presets()[_chars.size() % App.presets().size()]

func select(id: String) -> bool:
	if not has(id):
		return false
	AvatarStore.override = null
	if id == _active and chosen(id):
		return true
	return _change(func():
		if not has(id):
			return false
		_active = id
		_find(id)["picked"] = true
		return true)

func rename(id: String, new_name: String) -> bool:
	if new_name.strip_edges() == "" or not has(id):
		return false
	return _change(func():
		var c := _find(id)
		if c.is_empty():
			return false
		c["look"]["avatar"]["name"] = App.clean_name(new_name)
		c["picked"] = true
		_apps.erase(id)
		return true)

## Nooit het laatste personage, en niet zolang er fiches van hem aan een tafel staan.
func can_remove(id: String) -> bool:
	return _chars.size() > 1 and has(id) and not is_seated(id)

func remove(id: String) -> bool:
	return _change(func():
		if not can_remove(id):
			return false
		var i := ids().find(id)
		_chars.remove_at(i)
		_apps.erase(id)
		if _active == id:
			_active = _chars[mini(i, _chars.size() - 1)]["id"]
		return true)

func set_look(app, id := "") -> bool:
	var ok := _change(func():
		var c := _find(id)
		if c.is_empty():
			return false
		c["look"] = AvatarStore.to_sections(app)
		c["picked"] = true
		_apps.erase(c["id"])
		return true)
	if path == "" and ok and id == "" and OS.get_environment("VT_AVATAR_FILE") != "":
		return AvatarStore.save(app, Paths.avatar_file())
	return ok

## Gratis START_CHIPS, alleen voor wie blut is. Zo vaak als nodig.
func refill(id := "") -> bool:
	if not counts():
		return false
	return _change(func():
		if not broke(id):
			return false
		_find(id)["chips"] = START_CHIPS
		return true)

# ------------------------------------------------------------------ tafels (via bankroll.gd)

## Haalt hooguit `want` van de balans en zet dat aan tafel `sid`. Geeft wat er echt ging; een bekende sid verandert niets.
func table_open(id: String, sid: String, want: int) -> int:
	var got := [0]
	_change(func():
		var c := _find(id)
		if c.is_empty():
			return false
		for t in c["tables"]:
			if t["sid"] == sid:
				got[0] = t["stack"]
				return false
		got[0] = clampi(want, 0, c["chips"])
		if got[0] == 0:
			return false
		c["chips"] -= got[0]
		c["sessions"] += 1
		c["tables"].append({"sid": sid, "pid": OS.get_process_id(), "at": int(Time.get_unix_time_from_system()), "stack": got[0]})
		return true)
	return got[0] if _find(id).get("tables", []).any(func(t): return t["sid"] == sid) else 0      # niet opgeslagen: niet aangeschoven

## Stand na een hand.
func table_update(id: String, sid: String, stack: int) -> bool:
	return _change(func(): return _after_hand(_find(id), sid, stack))

static func _after_hand(c: Dictionary, sid: String, stack: int) -> bool:
	for t in c.get("tables", []):
		if t["sid"] == sid:
			t["stack"] = clampi(stack, 0, MAX_CHIPS)
			t["at"] = int(Time.get_unix_time_from_system())
			c["hands"] += 1
			c["best"] = maxi(c["best"], t["stack"])
			return true
	return false

## Als table_update(), maar het schrijven gebeurt buiten de hoofddraad, door een tweede verzameling op hetzelfde bestand (die
## leest onder het slot, net als een tweede spel). Hier verandert meteen alleen het geheugen.
func table_later(id: String, sid: String, stack: int) -> void:
	if path == "" or _readonly:
		table_update(id, sid, stack)
		return
	if not _after_hand(_find(id), sid, stack):
		return
	_hands_lock.lock()
	_hands.append([id, sid, stack])
	_hands_lock.unlock()
	DiskWork.later(path, _write_hands.bind(path))
	changed.emit()

## Op de werkdraad: alle handen die er nu liggen in een keer, zodat de rij nooit oploopt.
func _write_hands(file: String) -> void:
	_hands_lock.lock()
	var list := _hands
	_hands = []
	_hands_lock.unlock()
	if list.is_empty():
		return
	var r = load("res://game/store/roster.gd").new(file)
	r._change(func():
		var any := false
		for h in list:
			any = _after_hand(r._find(h[0]), h[1], h[2]) or any
		return any)

## Als table_close(), maar het schrijven gebeurt op de werkdraad: van tafel gaan wacht nooit op de schijf. In het geheugen klopt de
## balans meteen. Wat nog niet op schijf staat blijft in _owed en wordt opnieuw geprobeerd; ook elke andere wijziging neemt het mee.
func table_close_later(id: String, sid: String, stack := -1) -> void:
	if path == "" or _readonly:
		table_close(id, sid, stack)
		return
	for t in _find(id).get("tables", []):
		if t["sid"] == sid:
			var o := {"id": id, "sid": sid, "stack": stack if stack >= 0 else t["stack"], "state": WRITING, "warned": false}
			_close(_find(id), sid, o["stack"])
			_owed.append(o)
			_write_owed(o)
			_watch_owed(1.0)
			changed.emit()
			return

func _write_owed(o: Dictionary) -> void:
	o["state"] = WRITING
	var file := path
	DiskWork.later(path, func():
		var r = load("res://game/store/roster.gd").new(file)
		r.table_close(o["id"], o["sid"], o["stack"])
		o["state"] = FAILED if r._find(o["id"]).get("tables", []).any(func(t): return t["sid"] == o["sid"]) else DONE)

func _watch_owed(secs: float) -> void:
	var me: WeakRef = weakref(self)
	Engine.get_main_loop().create_timer(secs, true, false, true).timeout.connect(func():
		var r = me.get_ref()
		if r != null:
			r._check_owed())

func _check_owed() -> void:
	var was := _owed.size()
	_owed = _owed.filter(func(o): return o["state"] != DONE)
	for o in _owed:
		if not o["warned"]:
			GameLog.warn("fiches staan nog niet op schijf (%d), nieuwe poging volgt" % o["stack"])
			o["warned"] = true
			was = -1
		if o["state"] == FAILED:
			_write_owed(o)
	if not _owed.is_empty():
		_watch_owed(2.0)
	if was != _owed.size():
		changed.emit()

## Staat er een afgeloopen tafel nog niet op schijf, terwijl dat al had gemoeten?
func unsaved() -> bool:
	return _owed.any(func(o): return o["warned"] and o["state"] != DONE)

## Terug naar de balans: `stack`, of de laatst vastgelegde stand bij -1. Tweede keer: niets.
func table_close(id: String, sid: String, stack := -1) -> bool:
	return _change(func(): return _close(_find(id), sid, stack))

func _close(c: Dictionary, sid: String, stack: int) -> bool:
	for t in c.get("tables", []):
		if t["sid"] == sid:
			c["tables"].erase(t)
			c["chips"] = clampi(c["chips"] + (stack if stack >= 0 else t["stack"]), 0, MAX_CHIPS)
			return true
	return false

## Fiches terug van tafels waarvan het spel niet meer draait (crash, stroom weg, hard afgesloten): de laatst vastgelegde stand.
## keep: tafel waar dit spel nu zelf aan zit.
func recover(keep := "") -> int:
	if not counts():
		return 0
	var back := [0]
	var find := func() -> Array:
		var out: Array = []
		for c in _chars:
			for t in c["tables"]:
				if t["sid"] != keep and _gone(t):
					out.append([c["id"], t["sid"], t["stack"]])
		return out
	if find.call().is_empty():
		return 0
	_change(func():
		var list: Array = find.call()
		for e in list:
			_close(_find(e[0]), e[1], -1)
			back[0] += e[2]
		return not list.is_empty())
	GameLog.info("fiches terug van een tafel die niet netjes sloot: %d" % back[0])
	return back[0]

static func _gone(t: Dictionary) -> bool:
	if t["pid"] == OS.get_process_id() or not OS.is_process_running(t["pid"]):
		return true
	return absf(Time.get_unix_time_from_system() - t["at"]) > STALE_SEC

# ------------------------------------------------------------------ bestand

## Voert f uit op de verse stand; f geeft true als er iets veranderde. Lukt het schrijven niet, dan verandert er niets.
func _change(f: Callable) -> bool:
	var disk := path != "" and not _readonly
	if disk:
		if not DiskWork.settle(path):
			GameLog.warn("personagebestand zit vast: wijziging niet uitgevoerd")
			return false
		_lock()
		_reload()
		for o in _owed:                   # wat het bestand nog niet weet (al geschreven: dan is de tafel daar weg, en gebeurt er niets)
			_close(_find(o["id"]), o["sid"], o["stack"])
	var before := [_chars.duplicate(true), _active]
	var ok: bool = f.call()
	if ok and disk and not _save():
		_chars = before[0]
		_active = before[1]
		_apps.clear()
		ok = false
	elif ok and disk:
		_owed.clear()
	if disk:
		DirAccess.remove_absolute(path + ".lock")
	if ok:
		changed.emit()
	return ok

## Een map maken lukt maar een proces tegelijk. Blijft het slot staan (crash tijdens het schrijven), dan na LOCK_MS toch door.
func _lock() -> void:
	var t0 := Time.get_ticks_msec()
	while DirAccess.make_dir_absolute(path + ".lock") == ERR_ALREADY_EXISTS and Time.get_ticks_msec() - t0 < LOCK_MS:
		OS.delay_msec(4)

const _KNOWN_KEYS := ["version", "active", "order", "complete", "chips", "tables", "hands", "sessions", "best", "picked",
	"name", "model", "frame", "build", "skin", "face_shape", "eye_color", "hair_style", "hair_color", "facial_hair",
	"outfit", "outfit_color", "accessories", "voice"]

static func _known_key(section: String, key: String) -> bool:
	if key in _KNOWN_KEYS:
		return true
	var s := section.trim_prefix("")
	var tail := s.get_slice("/", s.get_slice_count("/") - 1)
	if tail == "extras":
		return ItemCatalog.SLOTS.has(key)
	if tail == "creator":
		for p in CreatorCatalog.PARAMS:
			if p[0] == key:
				return true
		return false
	return false

func _reload() -> void:
	var c := _read(path) if FileAccess.file_exists(path) else null
	if c != null:
		_apply(c)

func _save() -> bool:
	var c := ConfigFile.new()
	c.set_value("roster", "version", VERSION)
	c.set_value("roster", "active", _active)
	c.set_value("roster", "order", ids())
	for ch in _chars:
		for k in ["chips", "tables", "hands", "sessions", "best", "picked"]:
			c.set_value(ch["id"], k, ch[k])
		AvatarStore.write_sections(c, ch["look"], ch["id"] + "/")
	# onbekende velden van een nieuwere versie (of een ander programma) blijven staan, ook als deze instantie ze niet
	# in zijn look had (bv. een achtergebleven schrijfactie van een eerder spel); bekende velden die bewust weg zijn
	# (bv. een gezicht weghalen) komen niet terug
	if path != "" and FileAccess.file_exists(path):
		var old := ConfigFile.new()
		if old.load(path) == OK:
			for s in old.get_sections():
				if not c.has_section(s):
					continue
				for k in old.get_section_keys(s):
					if not c.has_section_key(s, k) and not _known_key(s, k):
						c.set_value(s, k, old.get_value(s, k))
	c.set_value("end", "complete", true)
	var err := ERR_BUSY
	for attempt in 6:                  # een virusscanner of synchronisatie kan het bestand heel even vasthouden
		if attempt > 0:
			OS.delay_msec(15)
		err = c.save(path + ".tmp")
		if err == OK and FileAccess.file_exists(path):
			if FileAccess.file_exists(path + ".bak"):
				DirAccess.remove_absolute(path + ".bak")
			err = DirAccess.rename_absolute(path, path + ".bak")
		if err == OK:
			err = DirAccess.rename_absolute(path + ".tmp", path)
		if err == OK:
			return true
	if not FileAccess.file_exists(path) and FileAccess.file_exists(path + ".bak"):
		DirAccess.rename_absolute(path + ".bak", path)
	GameLog.warn("personages opslaan mislukt (%d)" % err)
	return false

func _load() -> void:
	if not DiskWork.settle(path):
		_readonly = true                 # half geschreven lijkt op kapot: dan liever niets aanraken
	for p in ([path, path + ".bak"] if path != "" and not _readonly else []):
		if not FileAccess.file_exists(p):
			continue
		var c := _read(p)
		if c != null:
			_apply(c)
			if p != path:
				GameLog.warn("personages hersteld uit de reservekopie")
				if not _readonly:
					_save()
			return
		GameLog.warn("personagebestand is beschadigd: %s (bewaard als .broken)" % p.get_file())
		if FileAccess.file_exists(p + ".broken"):
			DirAccess.remove_absolute(p + ".broken")
		DirAccess.rename_absolute(p, p + ".broken")
	_first()

## Eerste keer: het personage uit avatar.cfg (blijft zelf staan), of het standaardpersonage.
func _first() -> void:
	var old := Paths.avatar_file()
	var secs := AvatarStore.to_sections(App.presets()[0])
	var cfg := ConfigFile.new()
	if FileAccess.file_exists(old) and cfg.load(old) == OK and cfg.has_section("avatar"):
		secs = AvatarStore.read_sections(cfg)
		if path != "":
			GameLog.info("personage uit avatar.cfg overgenomen")
	_chars = [_new_char(secs)]
	_chars[0]["picked"] = cfg.has_section("avatar")
	_active = _chars[0]["id"]
	if path != "" and not _readonly and (counts() or Session.autoplay == 0):
		_save()

static func _new_char(secs: Dictionary) -> Dictionary:
	return {"id": "c" + Crypto.new().generate_random_bytes(6).hex_encode(), "chips": START_CHIPS, "tables": [],
		"hands": 0, "sessions": 0, "best": START_CHIPS, "picked": false, "look": secs}

## Leest een personagebestand; null als het kapot of onvolledig is.
static func _read(p: String) -> ConfigFile:
	if not FileAccess.get_file_as_bytes(p).get_string_from_utf8().contains("complete=true"):
		return null
	var c := ConfigFile.new()
	if c.load(p) != OK or typeof(c.get_value("roster", "version", "")) != TYPE_INT:
		return null
	var order = c.get_value("roster", "order", null)
	if not order is Array or order.is_empty():
		return null
	for id in order:
		var n = c.get_value(str(id), "chips", -1)
		if typeof(id) != TYPE_STRING or typeof(n) != TYPE_INT or n < 0 or not c.has_section(id + "/avatar"):
			return null
	return c

func _apply(c: ConfigFile) -> void:
	_readonly = c.get_value("roster", "version") > VERSION
	if _readonly:
		GameLog.warn("personagebestand is van een nieuwere versie: wijzigingen worden niet opgeslagen")
	var old := {}
	for ch in _chars:
		old[ch["id"]] = ch["look"]
	_chars = []
	for id in c.get_value("roster", "order"):
		var ch := {"id": id, "chips": mini(c.get_value(id, "chips"), MAX_CHIPS), "tables": [], "look": AvatarStore.read_sections(c, id + "/")}
		for k in ["hands", "sessions", "best"]:
			var v = c.get_value(id, k, 0)
			ch[k] = maxi(v, 0) if typeof(v) == TYPE_INT else 0
		# bestanden van voor dit veld: alles behalve een enkel, onaangeraakt standaardpersonage is gekozen
		var pk = c.get_value(id, "picked", "")
		ch["picked"] = pk if pk is bool else c.get_value("roster", "order").size() > 1 or ch["look"] != AvatarStore.to_sections(App.presets()[0])
		var ts = c.get_value(id, "tables", [])
		for t in (ts if ts is Array else []):
			if t is Dictionary and typeof(t.get("sid")) == TYPE_STRING and typeof(t.get("pid")) == TYPE_INT \
					and typeof(t.get("at")) == TYPE_INT and typeof(t.get("stack")) == TYPE_INT and t["stack"] >= 0:
				ch["tables"].append(t)
		if old.get(id) != ch["look"]:
			_apps.erase(id)
		_chars.append(ch)
	var a = c.get_value("roster", "active", "")
	_active = a if a is String and has(a) else _chars[0]["id"]
