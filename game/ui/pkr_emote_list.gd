extends PanelContainer
## PKR-emotelijst aan tafel: één lange, alfabetische lijst in TWEE KOLOMMEN die bijna de schermhoogte vult en
## boven de actieknoppen openklapt. De lijst gebruikt de bestaande emote/truc-catalogus (AvatarSocial.EMOTES +
## de bijbehorende wire-nummers) en vult die aan met eigen omschrijvingen en gebaren-mappings tot een ruime lijst
## (>= 40 items). Elke keuze stuurt `emote_chosen(e)` (compatibel met de bestaande controller/avatar-weg) én
## `choice_made(entry, target_seat)` (voor de groene logregel, het geluid en gerichte emotes in de HUD).
## De vijf ronde icoonknoppen openen elk hun groep; de lijst zelf is één lange lijst (groep "emotes" = alles).
## Doelkeuze: knop TARGET in de kop cyclet door de andere spelers (Anyone -> speler -> ...).

const PkrSkin = preload("pkr_skin.gd")
const Widgets = preload("pkr_widgets.gd")
const Social = preload("res://game/avatar/avatar_social.gd")
const Settings = preload("res://game/settings.gd")

signal emote_chosen(e: int)
signal mood_chosen(m: int)
signal choice_made(entry: Dictionary, target_seat: int)
signal target_changed(seat: int)

const GROUPS := [
	{"id": "emotes", "title": "Emotes", "glyph": "face"},
	{"id": "tricks", "title": "Tricks", "glyph": "trick"},
	{"id": "social", "title": "Social", "glyph": "chat"},
	{"id": "celebrations", "title": "Celebrations", "glyph": "star"},
	{"id": "moods", "title": "Moods", "glyph": "heart"},
]

const BASE_KEYS := [KEY_6, KEY_7, KEY_8, KEY_9, KEY_0]
const ROW_H := 27.0
const COL_W := 198.0
const TWO_COL_MIN := 40

## EIGEN omschrijvingen/gebaar-mappings (Engelse brontaal, vertaling via tr()); geen PKR-teksten.
## Elk item: id, e (bestaand wire-nummer -> animatie), name, kind, group, directed, sound (bestaand Audio-event),
## log (zonder doel), log_to (gericht op speler).
const EXTRA := [
	{"id": "yes", "e": 0, "name": "Yes", "kind": "emote", "group": "emotes", "directed": false, "sound": "knock", "log": "%s agrees", "log_to": "%s agrees with %s"},
	{"id": "no", "e": 3, "name": "No", "kind": "emote", "group": "emotes", "directed": false, "sound": "knock", "log": "%s disagrees", "log_to": "%s disagrees with %s"},
	{"id": "bravo", "e": 2, "name": "Bravo", "kind": "emote", "group": "emotes", "directed": true, "sound": "chips_land", "log": "%s applauds the table", "log_to": "%s gives %s an ovation"},
	{"id": "nice_one", "e": 2, "name": "Nice one", "kind": "emote", "group": "emotes", "directed": true, "sound": "chips_land", "log": "%s applauds", "log_to": "%s supports %s with applause"},
	{"id": "good_job", "e": 1, "name": "Good job", "kind": "emote", "group": "emotes", "directed": true, "sound": "knock", "log": "%s gives a thumbs up", "log_to": "%s supports %s with a thumbs up"},
	{"id": "okay", "e": 0, "name": "Okay", "kind": "emote", "group": "emotes", "directed": false, "sound": "knock", "log": "%s nods along", "log_to": "%s nods at %s"},
	# trucs: eigen namen op bestaande truc-animaties
	{"id": "warm_up", "e": 100, "name": "Warm up", "kind": "trick", "group": "tricks", "directed": false, "sound": "shuffle", "log": "%s warms up the chips", "log_to": "%s shows %s a warm-up"},
	{"id": "lucky_flip", "e": 101, "name": "Lucky flip", "kind": "trick", "group": "tricks", "directed": false, "sound": "chip_fiddle", "log": "%s flips a lucky chip", "log_to": "%s flips a chip for %s"},
	{"id": "spinning_chip", "e": 102, "name": "Spinning chip", "kind": "trick", "group": "tricks", "directed": true, "sound": "chip_fiddle", "log": "%s spins a chip", "log_to": "%s spins a chip for %s"},
	{"id": "split_stack", "e": 103, "name": "Split the stack", "kind": "trick", "group": "tricks", "directed": false, "sound": "chips_land", "log": "%s cuts the stack", "log_to": "%s cuts the stack for %s"},
	{"id": "rally", "e": 104, "name": "Rally", "kind": "trick", "group": "tricks", "directed": true, "sound": "chip_fiddle", "log": "%s passes a chip", "log_to": "%s passes a chip to %s"},
	{"id": "show_off", "e": 105, "name": "Show off", "kind": "trick", "group": "tricks", "directed": true, "sound": "chip_fiddle", "log": "%s tosses a chip and catches it", "log_to": "%s shows off to %s"},
	{"id": "magic_trick", "e": 106, "name": "Magic trick", "kind": "trick", "group": "tricks", "directed": true, "sound": "chip_fiddle", "log": "%s makes a chip vanish", "log_to": "%s performs a trick for %s"},
	# social: eigen namen op bestaande sociale gebaren (200-299)
	{"id": "say_hello", "e": 201, "name": "Say hello", "kind": "emote", "group": "social", "directed": true, "sound": "knock", "log": "%s waves hello", "log_to": "%s waves hello to %s"},
	{"id": "good_game", "e": 201, "name": "Good game", "kind": "emote", "group": "social", "directed": true, "sound": "knock", "log": "%s wishes everyone a good game", "log_to": "%s wishes %s a good game"},
	{"id": "thank_you", "e": 209, "name": "Thank you", "kind": "emote", "group": "social", "directed": true, "sound": "card_flip", "log": "%s bows in thanks", "log_to": "%s thanks %s"},
	{"id": "nice_hand", "e": 205, "name": "Nice hand", "kind": "emote", "group": "social", "directed": true, "sound": "knock", "log": "%s raises a glass", "log_to": "%s toasts %s on a nice hand"},
	{"id": "cheers_to_you", "e": 205, "name": "Cheers to you", "kind": "emote", "group": "social", "directed": true, "sound": "knock", "log": "%s raises a glass", "log_to": "%s drinks to %s"},
	{"id": "good_luck", "e": 201, "name": "Good luck", "kind": "emote", "group": "social", "directed": true, "sound": "knock", "log": "%s wishes everyone good luck", "log_to": "%s wishes %s good luck"},
	{"id": "no_way", "e": 202, "name": "No way", "kind": "emote", "group": "social", "directed": false, "sound": "card_flip", "log": "%s cannot believe it", "log_to": "%s cannot believe %s"},
	{"id": "well_played", "e": 204, "name": "Well played", "kind": "emote", "group": "social", "directed": true, "sound": "card_flip", "log": "%s tips the hat", "log_to": "%s tips the hat to %s"},
	{"id": "quiet_please", "e": 206, "name": "Quiet please", "kind": "emote", "group": "social", "directed": false, "sound": "knock", "log": "%s asks for quiet", "log_to": "%s shushes %s"},
	{"id": "so_boring", "e": 207, "name": "So boring", "kind": "emote", "group": "social", "directed": false, "sound": "card_muck", "log": "%s yawns", "log_to": "%s yawns at %s"},
	{"id": "your_turn", "e": 203, "name": "Your turn", "kind": "emote", "group": "social", "directed": true, "sound": "knock", "log": "%s points ahead", "log_to": "%s points at %s"},
	{"id": "wake_up", "e": 208, "name": "Wake up", "kind": "emote", "group": "social", "directed": true, "sound": "knock", "log": "%s knocks on the table", "log_to": "%s knocks to wake up %s"},
	{"id": "thats_poker", "e": 200, "name": "That's poker", "kind": "emote", "group": "social", "directed": false, "sound": "card_muck", "log": "%s shrugs", "log_to": "%s shrugs at %s"},
	{"id": "show_respect", "e": 209, "name": "Show respect", "kind": "emote", "group": "social", "directed": true, "sound": "card_flip", "log": "%s takes a bow", "log_to": "%s salutes %s"},
	{"id": "over_here", "e": 203, "name": "Over here", "kind": "emote", "group": "social", "directed": true, "sound": "knock", "log": "%s points", "log_to": "%s points %s over"},
	{"id": "too_funny", "e": 202, "name": "Too funny", "kind": "emote", "group": "social", "directed": false, "sound": "card_flip", "log": "%s laughs behind a hand", "log_to": "%s laughs at %s"},
	# winstmomenten: eigen namen op bestaande celebration-animaties (300-399)
	{"id": "victory", "e": 300, "name": "Victory", "kind": "celebration", "group": "celebrations", "directed": false, "sound": "chips_land", "log": "%s pumps a fist", "log_to": "%s celebrates with %s"},
	{"id": "big_win", "e": 301, "name": "Big win", "kind": "celebration", "group": "celebrations", "directed": false, "sound": "chips_land", "log": "%s hugs the pot", "log_to": "%s shares the win with %s"},
	{"id": "party_time", "e": 302, "name": "Party time", "kind": "celebration", "group": "celebrations", "directed": false, "sound": "chips_land", "log": "%s makes it rain", "log_to": "%s showers %s with chips"},
	{"id": "stay_cool", "e": 303, "name": "Stay cool", "kind": "celebration", "group": "celebrations", "directed": false, "sound": "knock", "log": "%s nods coolly", "log_to": "%s nods coolly at %s"},
]

const SOUND_BY_KEY := {
	"nod": "knock", "thumb": "knock", "applaud": "chips_land", "shake": "knock", "chip": "chip_fiddle",
	"chip_shuffle": "shuffle", "chip_flip": "chip_fiddle", "chip_spin": "chip_fiddle", "chip_cut": "chips_land",
	"chip_pass": "chip_fiddle", "chip_toss": "chip_fiddle", "chip_vanish": "chip_fiddle",
	"shrug": "card_muck", "wave": "knock", "facepalm": "card_flip", "point": "knock", "hat": "card_flip",
	"cheers": "knock", "hush": "knock", "yawn": "card_muck", "knock": "knock", "bow": "card_flip",
	"fist": "chips_land", "hug": "chips_land", "rain": "chips_land", "cool": "knock",
}
const DIRECTED_KEYS := ["wave", "point", "cheers", "hat", "bow", "thumb", "applaud"]
const LOG_BY_KEY := {
	"nod": ["%s nods", "%s nods at %s"],
	"thumb": ["%s gives a thumbs up", "%s supports %s with a thumbs up"],
	"applaud": ["%s applauds", "%s applauds %s"],
	"shake": ["%s shakes the head", "%s shakes the head at %s"],
	"chip": ["%s rolls a chip over the knuckles", "%s shows %s a chip trick"],
	"chip_shuffle": ["%s shuffles a stack of chips", "%s shuffles chips for %s"],
	"chip_flip": ["%s flips a chip", "%s flips a chip for %s"],
	"chip_spin": ["%s spins a chip", "%s spins a chip for %s"],
	"chip_cut": ["%s cuts the stack", "%s cuts the stack for %s"],
	"chip_pass": ["%s passes a chip from hand to hand", "%s passes a chip to %s"],
	"chip_toss": ["%s tosses a chip and catches it", "%s shows off to %s"],
	"chip_vanish": ["%s makes a chip vanish", "%s performs a trick for %s"],
	"shrug": ["%s shrugs", "%s shrugs at %s"],
	"wave": ["%s waves", "%s waves at %s"],
	"facepalm": ["%s hides the face in a hand", "%s facepalms at %s"],
	"point": ["%s points", "%s points at %s"],
	"hat": ["%s tips the hat", "%s tips the hat to %s"],
	"cheers": ["%s raises a glass", "%s toasts %s"],
	"hush": ["%s asks for quiet", "%s shushes %s"],
	"yawn": ["%s yawns", "%s yawns at %s"],
	"knock": ["%s knocks on the table", "%s knocks for %s"],
	"bow": ["%s bows", "%s bows to %s"],
	"fist": ["%s pumps a fist", "%s supports %s"],
	"hug": ["%s hugs the pot", "%s celebrates with %s"],
	"rain": ["%s makes it rain", "%s showers %s with chips"],
	"cool": ["%s nods coolly", "%s nods coolly at %s"],
}

static var _catalog_cache: Array = []

## Volledige catalogus (bestaande AvatarSocial-emotes/trucs + eigen aanvullingen), één lange lijst, alfabetisch.
static func catalog() -> Array:
	if not _catalog_cache.is_empty():
		return _catalog_cache
	var out: Array = []
	for d in Social.EMOTES:
		var key: String = str(d.get("key", ""))
		var e: int = int(d.get("e", 0))
		var kind: String = str(d.get("kind", "emote"))
		var group := "emotes"
		if e >= 100 and e <= 199:
			group = "tricks"
		elif e >= 200 and e <= 299:
			group = "social"
		elif e >= 300 and e <= 399:
			group = "celebrations"
		var logs: Array = LOG_BY_KEY.get(key, ["%s reacts", "%s reacts to %s"])
		out.append({
			"id": key, "e": e, "name": String(d.get("name", key)), "kind": kind, "group": group,
			"directed": DIRECTED_KEYS.has(key), "sound": String(SOUND_BY_KEY.get(key, "knock")),
			"log": str(logs[0]), "log_to": str(logs[1]), "base": true,
		})
	for x in EXTRA:
		var it: Dictionary = (x as Dictionary).duplicate()
		it["base"] = false
		out.append(it)
	out.sort_custom(func(a, b): return _sort_key(a).naturalnocasecmp_to(_sort_key(b)) < 0)
	_catalog_cache = out
	return out

static func _sort_key(it: Dictionary) -> String:
	return String(TranslationServer.translate(str(it.get("name", ""))))

## Items van een groep. "emotes" = de volledige lange lijst (>= 40); de andere groepen filteren.
static func entries_for(gid: String) -> Array:
	var all := catalog()
	if gid == "moods":
		return []
	if gid == "emotes":
		return all.duplicate()
	var out: Array = []
	for it in all:
		if str(it["group"]) == gid:
			out.append(it)
	return out

var others := Callable()          # optionele terugval: () -> Array van namen (oud contract)
var targets := Callable()         # () -> Array van {"seat": int, "name": String} (andere spelers)
var group := "emotes"
var target_seat := -1
var bottom_reserve := 150.0
var header: Label
var target_btn: Button
var list_box: GridContainer
var left_box: VBoxContainer
var right_box: VBoxContainer
var scroll: ScrollContainer
var _cool_until := {}
var _rows: Array = []
var _targets: Array = []

func _init() -> void:
	name = "EmoteList"
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(446, 0)
	add_theme_stylebox_override("panel", PkrSkin.glass(0.94, 6, 10, 8))
	visible = false
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 5)
	add_child(v)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	v.add_child(head)
	header = PkrSkin.label(tr("Emotes"), 11, PkrSkin.SILVER_BRIGHT, 700, true, 1.2)
	header.name = "Header"
	header.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(header)
	var close_b := Widgets.button("✕", Callable(), Vector2(24, 22), 10)
	close_b.tooltip_text = tr("Close (E or Esc)")
	close_b.pressed.connect(close)
	head.add_child(close_b)
	var trow := HBoxContainer.new()
	trow.add_theme_constant_override("separation", 6)
	v.add_child(trow)
	target_btn = Button.new()
	target_btn.name = "TargetButton"
	target_btn.focus_mode = Control.FOCUS_NONE
	target_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	target_btn.custom_minimum_size = Vector2(0, 24)
	target_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	target_btn.tooltip_text = tr("Choose who the reaction is aimed at")
	target_btn.add_theme_font_override("font", PkrSkin.caps_font(600, 0.7))
	target_btn.add_theme_font_size_override("font_size", 10)
	target_btn.add_theme_color_override("font_color", PkrSkin.SILVER)
	target_btn.add_theme_color_override("font_hover_color", PkrSkin.SILVER_BRIGHT)
	target_btn.add_theme_stylebox_override("normal", PkrSkin.button_box(Color(PkrSkin.GLASS, 0.8), Color(PkrSkin.SILVER_EDGE, 0.55), 4, 7, 3))
	target_btn.add_theme_stylebox_override("hover", PkrSkin.button_box(Color(0.06, 0.09, 0.10, 0.95), PkrSkin.SILVER_BRIGHT, 4, 7, 3))
	target_btn.add_theme_stylebox_override("pressed", PkrSkin.button_box(Color(PkrSkin.TEAL_DARK, 0.97), PkrSkin.TEAL_BRIGHT, 4, 7, 3))
	target_btn.pressed.connect(_cycle_target)
	trow.add_child(target_btn)
	var rule := ColorRect.new()
	rule.color = Color(PkrSkin.SILVER_EDGE, 0.5)
	rule.custom_minimum_size = Vector2(0, 1)
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(rule)
	scroll = ScrollContainer.new()
	scroll.name = "Scroll"
	scroll.custom_minimum_size = Vector2(426, 0)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	v.add_child(scroll)
	list_box = GridContainer.new()
	list_box.name = "Columns"
	list_box.columns = 2
	list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_box.add_theme_constant_override("h_separation", 8)
	list_box.add_theme_constant_override("v_separation", 1)
	scroll.add_child(list_box)
	left_box = null
	right_box = null
	visibility_changed.connect(func():
		if visible:
			refresh())

func group_of(id: String) -> Dictionary:
	for g in GROUPS:
		if g["id"] == id:
			return g
	return GROUPS[0]

func open_group(id := "emotes") -> void:
	group = id if group_of(id)["id"] == id else "emotes"
	refresh()
	visible = true
	_fit()

func close() -> void:
	visible = false

func toggle(id := "") -> void:
	if visible:
		close()
	else:
		open_group(id if id != "" else group)

func column_rows() -> Array:
	## [links, rechts] — de oneven/even knoppen uit het 2-koloms raster (voor tests/controle).
	var l: Array = []
	var r: Array = []
	var kids := list_box.get_children()
	for i in kids.size():
		if i % 2 == 0:
			l.append(kids[i])
		else:
			r.append(kids[i])
	return [l, r]

func row_count() -> int:
	return list_box.get_child_count()

## _fit: de lijst vult het beschikbare vlak tot bijna de schermhoogte (boven de actieknoppen).
func _fit() -> void:
	var parent_h := 1080.0
	var p := get_parent()
	if p is Control and (p as Control).size.y > 0.0:
		parent_h = (p as Control).size.y
	var max_h: float = clampf(parent_h - bottom_reserve - 110.0, 140.0, parent_h - 160.0)
	var rows := int(ceil(float(list_box.get_child_count()) / 2.0))
	var content := 0.0
	if list_box.get_child_count() > 0 and list_box.get_child(0) is Control:
		content = float(rows) * (list_box.get_child(0) as Control).get_combined_minimum_size().y
	content += maxf(0.0, rows - 1) * 1.0
	var want: float = max_h if content >= max_h * 0.8 else clampf(content, 60.0, max_h)
	scroll.custom_minimum_size.y = want
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO if content > want else ScrollContainer.SCROLL_MODE_DISABLED
	reset_size()

func _refresh_targets() -> void:
	_targets = []
	if targets.is_valid():
		var arr = targets.call()
		if arr is Array:
			for t in arr:
				if t is Dictionary and t.has("seat"):
					_targets.append({"seat": int(t["seat"]), "name": str(t.get("name", ""))})
	elif others.is_valid():
		var names = others.call()
		if names is Array:
			for i in (names as Array).size():
				_targets.append({"seat": i + 1, "name": str(names[i])})
	if target_seat >= 0:
		var ok := false
		for t in _targets:
			if int(t["seat"]) == target_seat:
				ok = true
		if not ok:
			target_seat = -1
	_update_target_text()

func _target_name(seat: int) -> String:
	for t in _targets:
		if int(t["seat"]) == seat:
			return str(t["name"])
	return ""

func _update_target_text() -> void:
	if target_btn == null:
		return
	if target_seat >= 0 and _target_name(target_seat) != "":
		target_btn.text = (tr("TARGET: %s") % _target_name(target_seat)).to_upper() + "  ▾"
	else:
		target_btn.text = tr("TARGET: ANYONE").to_upper() + "  ▾"

func set_target(seat: int) -> void:
	target_seat = seat
	_refresh_targets()
	_update_target_text()
	target_changed.emit(target_seat)

func _cycle_target() -> void:
	# 0 = Anyone, 1..n = speler; steeds één verder (en na de laatste weer Anyone).
	var cur := 0
	for i in _targets.size():
		if int(_targets[i]["seat"]) == target_seat:
			cur = i + 1
			break
	var next := (cur + 1) % (_targets.size() + 1)
	target_seat = -1 if next == 0 else int(_targets[next - 1]["seat"])
	_refresh_targets()
	_update_target_text()
	target_changed.emit(target_seat)

func refresh() -> void:
	if list_box == null:
		return
	for c in list_box.get_children():
		list_box.remove_child(c)
		c.queue_free()
	_rows.clear()
	_refresh_targets()
	var g := group_of(group)
	header.text = tr(g["title"]).to_upper()
	if group == "moods":
		var sel: int = clampi(int(Settings.mood), 0, Social.MOOD_COUNT - 1)
		var mb: Array = []
		for m in Social.MOOD_COUNT:
			var label: String = String(Social.mood_names()[m])
			if m == sel:
				label = "✓  " + label
			var b := _row(label, m == sel)
			var mm: int = m
			b.pressed.connect(func():
				mood_chosen.emit(mm)
				refresh())
			mb.append(b)
			_rows.append({"kind": "mood", "id": m, "button": b})
		_fill_columns(mb)
	else:
		var entries := entries_for(group)
		var btns: Array = []
		for it in entries:
			var label := String(TranslationServer.translate(str(it.get("name", ""))))
			var b := _row(label, false)
			b.tooltip_text = label
			var entry_copy: Dictionary = it
			b.pressed.connect(func(): _choose(entry_copy))
			btns.append(b)
			_rows.append({"kind": "emote", "id": int(it["e"]), "entry": it, "button": b})
		_fill_columns(btns)
	_fit()

## Twee kolommen: de alfabetische lijst in een 2-koloms raster (links-rechts, boven-naar-beneden alfabetisch).
func _fill_columns(btns: Array) -> void:
	for b in btns:
		list_box.add_child(b)

func _row(text: String, active: bool) -> Button:
	var b := Button.new()
	b.text = text.to_upper()
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(COL_W, ROW_H)
	b.clip_text = true
	b.add_theme_font_override("font", PkrSkin.caps_font(500, 0.7))
	b.add_theme_font_size_override("font_size", 11)
	b.add_theme_color_override("font_color", PkrSkin.TEAL_BRIGHT if active else PkrSkin.WHITE)
	b.add_theme_color_override("font_hover_color", PkrSkin.SILVER_BRIGHT)
	b.add_theme_stylebox_override("normal", PkrSkin.button_box(Color(PkrSkin.TEAL_DARK, 0.85) if active else Color(0, 0, 0, 0.0), Color(PkrSkin.TEAL_BRIGHT, 0.6) if active else Color(0, 0, 0, 0.0), 3, 6, 3))
	b.add_theme_stylebox_override("hover", PkrSkin.button_box(Color(0.06, 0.09, 0.10, 0.95), PkrSkin.SILVER_BRIGHT, 3, 6, 3))
	b.add_theme_stylebox_override("pressed", PkrSkin.button_box(Color(PkrSkin.TEAL_DARK, 0.97), PkrSkin.TEAL_BRIGHT, 3, 6, 3))
	return b

func _choose(entry: Dictionary) -> void:
	var e: int = int(entry.get("e", -1))
	if e < 0 or cooling(e):
		return
	cool(e)
	choice_made.emit(entry.duplicate(), target_seat)
	emote_chosen.emit(e)
	close()

func cooling(e: int) -> bool:
	return _cool_until.get(e, 0.0) > Time.get_ticks_msec() / 1000.0

func cool(e: int) -> void:
	_cool_until[e] = Time.get_ticks_msec() / 1000.0 + float(Social.emote(e).get("secs", 1.0)) + 0.6

## Compatibiliteit met de oude tafelwiel-API (tests/oude koppelingen): plek i is de i-de basisemote.
func emote_at(i: int) -> int:
	return i if i >= 0 and i < Social.EMOTE_COUNT else -1

func play_slot(i: int) -> bool:
	var e := emote_at(i)
	if e < 0 or cooling(e):
		return false
	cool(e)
	var entry := {}
	for it in catalog():
		if int(it["e"]) == e and bool(it.get("base", false)):
			entry = it.duplicate()
			break
	if entry.is_empty():
		entry = {"id": "slot%d" % i, "e": e, "name": Social.emote_name(e), "kind": "emote", "group": "emotes",
			"directed": false, "sound": "knock", "log": "%s reacts", "log_to": "%s reacts to %s"}
	entry["e"] = e
	choice_made.emit(entry, target_seat)
	emote_chosen.emit(e)
	return true

## Groep openen met de ronde snelknoppen (index 0..4).
func open_group_index(i: int) -> bool:
	if i < 0 or i >= GROUPS.size():
		return false
	open_group(str(GROUPS[i]["id"]))
	return true

## Toets ingedrukt (door de HUD gemeld). true = hier afgehandeld.
func key(code: int) -> bool:
	if code in [KEY_G, KEY_E]:
		toggle("emotes" if not visible else "")
		return true
	if not visible:
		return false
	if code >= KEY_1 and code <= KEY_5:
		open_group_index(code - KEY_1)
		return true
	var i := BASE_KEYS.find(code)
	if i >= 0:
		play_slot(i)
		return true
	if code == KEY_ESCAPE:
		close()
		return true
	return false
