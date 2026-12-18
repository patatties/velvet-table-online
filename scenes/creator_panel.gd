extends VBoxContainer
## De bediening van een eigen personage in het avatarscherm (avatar_screen.gd, tab "Character Creator"): secties Face, Skin,
## Make-up, Hair, Body, Outfit en Accessories (CreatorRandom.SECTIONS). Werkt op `screen.current` (AvatarAppearance) en meldt elke
## wijziging aan het scherm, dat de voorvertoning ververst en Undo/Reset bijhoudt. Dubbelklik op een schuif = terug naar neutraal.
## Wordt alleen gemaakt als de MetaHuman-bestanden er zijn.

const UiTheme = preload("res://game/ui_theme.gd")
const Cat = preload("res://game/avatar/creator_catalog.gd")
const Body = preload("res://game/avatar/creator_body.gd")
const Catalog = preload("res://game/avatar/rocketbox_catalog.gd")
const CreatorRandom = preload("res://game/avatar/creator_random.gd")
const ItemCatalog = preload("res://game/store/item_catalog.gd")
const ItemGrid = preload("creator_items.gd")

const OWN := ["face", "skin", "makeup", "hair"]      # alleen met een eigen gezicht

## Een wijziging begint (het scherm bewaart dan de stand van vóór de wijziging voor Undo).
signal edit_begin
## Gewijzigd. live = de schuif is nog vast: het scherm mag de voorvertoning even uitstellen.
signal edited(live: bool)
## Andere sectie (id uit CreatorRandom.SECTIONS): het scherm kiest de camera.
signal section_changed(id: String)
## Iets om van dichtbij te zien: "hand", "face", "bust".
signal look_at_part(part: String)
## Item gepast ({} = afgedaan). Alleen accessoires; kleding en stof staan in het gezicht.
signal item_picked(slot: String, item: Dictionary)

var screen
var section := "face"
var face_buttons := {"a": [], "b": []}
var boxes := {}                  # sectie -> VBoxContainer
var _tabs := {}                  # sectie -> Button
var _sliders := {}
var _groups := {}                # veld -> Array[Button] (keuzeknoppen, index = waarde)
var _blend: HSlider
var _blend_val: Label
var _own: CheckButton
var _tools: HBoxContainer
var _quiet := false
var _held_by: HSlider            # schuif van de laatste wijziging, en wanneer: een dubbelklik is één stap voor Undo
var _held_at := 0
var _wardrobe: VBoxContainer     # kleding en kleur van het MetaHuman-lichaam
var _clothes                     # ItemGrid: kleding
var _cloths                      # ItemGrid: stoffen
var _goods                       # ItemGrid: accessoires
var _wear_more: VBoxContainer    # alleen zinvol bij een eigen outfit (kleur)
var _accent: VBoxContainer       # tweede kleur, alleen bij een patroon
var _figure: VBoxContainer       # bouw, lengte, schouders
var _figure_hint: Label          # waarom die er niet is
var classic: Array = []           # bediening van de Rocketbox-kleding (het scherm vult dit): alleen bij "Classic"
var outfit_box: VBoxContainer    # het scherm zet hier de keuze van het Rocketbox-lichaam in
var body_box: VBoxContainer      # en hier de stem

func build(p_screen) -> void:
	screen = p_screen
	add_theme_constant_override("separation", 7)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_own = CheckButton.new()
	_own.text = tr("Design my own face")
	_own.focus_mode = Control.FOCUS_NONE
	_own.toggled.connect(_toggle_own)
	slim(_own, 16)
	add_child(_own)
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 4)
	row.add_theme_constant_override("v_separation", 4)
	add_child(row)
	_tools = HBoxContainer.new()
	_tools.add_theme_constant_override("separation", 6)
	add_child(_tools)
	for s in CreatorRandom.SECTIONS:
		var id: String = s["id"]
		var b := Button.new()
		b.text = tr(s["desc"])
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slim(b, 15, 6)
		b.pressed.connect(func(): show_section(id))
		row.add_child(b)
		_tabs[id] = b
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 5)
		boxes[id] = v
		add_child(v)
	for q in [[tr("Randomize this section"), random_section], [tr("Reset this section"), reset_section]]:
		var b := Button.new()
		b.text = q[0]
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slim(b, 15)
		b.pressed.connect(q[1])
		_tools.add_child(b)
	_tools.get_child(1).tooltip_text = tr("Back to your saved look. Press again for the plain start.")
	_build_face(boxes["face"])
	_build_skin(boxes["skin"])
	_build_makeup(boxes["makeup"])
	_build_hair(boxes["hair"])
	_build_body(boxes["body"])
	_build_wardrobe(boxes["outfit"])
	_goods = ItemGrid.new()
	_goods.setup(ItemCatalog.SLOTS, tr("None"))
	_goods.picked.connect(func(slot, it): item_picked.emit(slot, it))
	boxes["accessories"].add_child(_goods)
	outfit_box = boxes["outfit"]
	body_box = boxes["body"]
	show_section("face")

## Lage knop: het paneel moet ook op 16:9 (720 eenheden hoog) zoveel mogelijk schuiven tegelijk tonen.
static func slim(b: Button, font := 15, side := 8) -> void:
	b.add_theme_font_size_override("font_size", font)
	for st in [["normal", UiTheme.GOLD_DIM, 1, UiTheme.INK], ["hover", UiTheme.GOLD, 1, UiTheme.BUTTON_HOVER], ["pressed", UiTheme.GOLD, 2, UiTheme.EMERALD],
			["hover_pressed", UiTheme.GOLD_BRIGHT, 2, UiTheme.EMERALD], ["disabled", Color(0.25, 0.2, 0.12), 1, UiTheme.INK]]:
		var sb: StyleBoxFlat = UiTheme.box(st[3], st[1], st[2], 6, 4)
		sb.content_margin_left = side
		sb.content_margin_right = side
		b.add_theme_stylebox_override(st[0], sb)

func show_section(id: String) -> void:
	section = id
	for k in _tabs:
		_tabs[k].set_pressed_no_signal(k == id)
		boxes[k].visible = k == id
	_tools_on()
	section_changed.emit(id)

func _tools_on() -> void:
	for b in _tools.get_children():
		b.disabled = not screen.current.has_face() and section != "accessories"

# ------------------------------------------------------------------ opbouw

func _cap(p: Control, t: String) -> void:
	p.add_child(UiTheme.label(t, 15, UiTheme.GOLD))

func _build_face(v: VBoxContainer) -> void:
	for side in [["a", tr("Base face")], ["b", tr("Blend with")]]:
		_cap(v, side[1])
		var g := GridContainer.new()
		g.columns = 6
		g.add_theme_constant_override("h_separation", 5)
		v.add_child(g)
		for i in Cat.FACES.size():
			var b := Button.new()
			b.toggle_mode = true
			b.focus_mode = Control.FOCUS_NONE
			b.custom_minimum_size = Vector2(62, 76)
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.text = Cat.FACES[i]["name"]
			b.expand_icon = true
			b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
			b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
			b.add_theme_font_size_override("font_size", 15)
			for st in ["normal", "hover", "pressed"]:
				var sb := UiTheme.box(UiTheme.BUTTON, UiTheme.GOLD if st == "pressed" else UiTheme.GOLD_DIM, 2 if st == "pressed" else 1, 6, 3)
				b.add_theme_stylebox_override(st, sb)
			var k: String = side[0]
			b.pressed.connect(func(): _pick_face(k, i))
			g.add_child(b)
			face_buttons[k].append(b)
	var r := _slider_row(v, tr("Blend"), "")
	_blend = r[0]
	_blend_val = r[1]
	_blend.tooltip_text = tr("Moves everything at once. Fine-tune each part below.")
	# per deel van het gezicht: aandeel van het tweede gezicht, en de vorm zelf
	for part in [["eyes", [["eye_size", tr("Eye size")], ["eye_space", tr("Eye spacing")], ["eye_tilt", tr("Eye tilt")], ["brow_height", tr("Brow height")]]],
			["nose", [["nose_width", tr("Nose width")], ["nose_length", tr("Nose length")], ["nose_bridge", tr("Nose bridge")]]],
			["mouth", [["mouth_width", tr("Mouth width")], ["lip_full", tr("Lip fullness")]]],
			["jaw", [["jaw_width", tr("Jaw width")], ["chin_length", tr("Chin length")], ["cheek", tr("Cheeks")]]],
			["head", [["face_width", tr("Face width")], ["ear_size", tr("Ear size")]]]]:
		_cap(v, tr(Cat.REGION_NAMES[Cat.REGIONS.find(part[0])]["desc"]))
		_slider_row(v, tr("Blend"), part[0])
		for s in part[1]:
			_slider_row(v, s[1], s[0])

func _build_skin(v: VBoxContainer) -> void:
	_swatches(v, tr("Skin tone"), "tone", Cat.SKIN_TONES)
	_slider_row(v, tr("Skin detail"), "skin")
	_slider_row(v, tr("Age"), "age")
	_slider_row(v, tr("Freckles"), "freckles")
	_swatches(v, tr("Eye color"), "eye_color", Cat.EYE_COLORS)
	_swatches(v, tr("Right eye"), "eye_color2", [{"desc": "Same"}] + Cat.EYE_COLORS.slice(1))
	_options(v, tr("Mark"), "mark", 4, Cat.MARKS)
	_options(v, tr("Place of the mark"), "mark_place", 3, Cat.MARK_PLACES)

func _build_makeup(v: VBoxContainer) -> void:
	_swatches(v, tr("Eye shadow"), "shadow_color", Cat.SHADOW_COLORS)
	_slider_row(v, tr("Shadow strength"), "shadow")
	_slider_row(v, tr("Eyeliner"), "liner")
	_swatches(v, tr("Lipstick"), "lip_color", Cat.LIP_COLORS)
	_slider_row(v, tr("Lip gloss"), "lip_gloss")
	_slider_row(v, tr("Blush"), "blush")
	_swatches(v, tr("Nail polish"), "nails", Cat.NAIL_COLORS)

func _build_hair(v: VBoxContainer) -> void:
	var like_hair := [{"desc": "Like hair"}] + Cat.HAIR_COLORS
	_options(v, tr("Hairstyle"), "hair", 3)
	_swatches(v, tr("Hair color"), "hair_color", Cat.HAIR_COLORS)
	_swatches(v, tr("Highlights"), "highlight_color", Cat.HAIR_COLORS)
	_slider_row(v, tr("Amount"), "highlight")
	_options(v, tr("Eyebrows"), "brows", 5)
	_swatches(v, tr("Eyebrow color"), "brow_color", like_hair)
	_options(v, tr("Beard"), "beard", 3)
	_options(v, tr("Moustache"), "moustache", 3)
	_slider_row(v, tr("Stubble"), "stubble")
	_swatches(v, tr("Beard color"), "beard_color", like_hair)

func _build_body(v: VBoxContainer) -> void:
	_figure = VBoxContainer.new()
	_figure.add_theme_constant_override("separation", 5)
	v.add_child(_figure)
	_slider_row(_figure, tr("Build"), "build")[0].tooltip_text = tr("Slim on the left, broad on the right.")
	_slider_row(_figure, tr("Height"), "height")
	_slider_row(_figure, tr("Shoulders"), "shoulders")
	_figure_hint = UiTheme.label(tr("Classic clothing has a fixed figure. Pick other clothing under Outfit to change it."), 15, UiTheme.GOLD_SOFT)
	_figure_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_figure_hint)

## Eigen outfits op het MetaHuman-lichaam, of de klassieke Rocketbox-kleding.
func _build_wardrobe(v: VBoxContainer) -> void:
	_wardrobe = VBoxContainer.new()
	_wardrobe.add_theme_constant_override("separation", 5)
	v.add_child(_wardrobe)
	_clothes = ItemGrid.new()
	_clothes.setup(["outfit"], tr("Classic"))
	_clothes.accept = func(it): return Body.available(it["fit"], _outfit_at(it["fit"], it["data"]["outfit"]))
	_clothes.picked.connect(func(_k, it): _pick("outfit", 0 if it.is_empty() else _outfit_at(it["fit"], it["data"]["outfit"])))
	_wardrobe.add_child(_clothes)
	_wear_more = VBoxContainer.new()
	_wear_more.add_theme_constant_override("separation", 5)
	_wardrobe.add_child(_wear_more)
	_swatches(_wear_more, tr("Outfit color"), "outfit_color", Cat.OUTFIT_COLORS)
	_cloths = ItemGrid.new()
	_cloths.setup(["pattern"], tr("Plain"))
	_cloths.picked.connect(func(_k, it): _pick("pattern", 0 if it.is_empty() else it["data"]["pattern"]))
	_wear_more.add_child(_cloths)
	_accent = VBoxContainer.new()
	_accent.add_theme_constant_override("separation", 5)
	_wear_more.add_child(_accent)
	_swatches(_accent, tr("Pattern color"), "accent_color", Cat.OUTFIT_COLORS)

## Plek (1..) van kledingstuk `id` in de lijst van dit geslacht, 0 = hoort daar niet.
static func _outfit_at(fr: String, id: String) -> int:
	for i in Cat.OUTFITS[fr].size():
		if Cat.OUTFITS[fr][i]["id"] == id:
			return i + 1
	return 0

func _sync_wardrobe() -> void:
	var own: bool = screen.current.has_face()
	var fr: String = Cat.frame_of(screen.current.face) if own else screen.current.frame
	var any: bool = own and range(1, Cat.OUTFITS[fr].size() + 1).any(func(i): return Body.available(fr, i))
	var f := _face() if own else {}
	var cur: int = f["outfit"] if own else 0
	_wardrobe.visible = any
	_figure.visible = any and cur > 0
	_figure_hint.visible = any and cur == 0
	if any:
		var worn := {}
		for id in ItemCatalog.worn(screen.current):
			worn[ItemCatalog.by_id(id)["kind"]] = id
		_clothes.sync(fr, worn)
		_cloths.sync(fr, worn)
	_wear_more.visible = any and cur > 0
	_accent.visible = own and int(f["pattern"]) > 0
	for c in classic:
		c.visible = not any or cur == 0

## Accessoires: ook zonder eigen gezicht.
func _sync_goods() -> void:
	var worn := {}
	for slot in ItemCatalog.SLOTS:
		worn[slot] = ItemCatalog.by_n(screen.current.extra(slot)).get("id", "")
	_goods.blocked = {"glasses": true} if Catalog.entry(screen.current.model).get("glasses", false) and not screen.current.has_face() else {}
	_goods.sync(screen.current.frame, worn)

func _slider_row(v: VBoxContainer, text: String, field: String) -> Array:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	v.add_child(h)
	var l := UiTheme.label(text, 16)
	l.custom_minimum_size.x = 130
	h.add_child(l)
	var s := HSlider.new()
	s.min_value = 0
	s.max_value = 100
	s.step = 1
	s.focus_mode = Control.FOCUS_NONE
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.tooltip_text = tr("Double-click for neutral.")
	h.add_child(s)
	var n := UiTheme.label("0", 15, UiTheme.GOLD_SOFT)
	n.custom_minimum_size.x = 34
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	h.add_child(n)
	s.set_meta("label", n)
	var held := [false]
	s.drag_started.connect(func():
		held[0] = true
		_begin(s))
	s.drag_ended.connect(func(_c):
		held[0] = false
		edited.emit(false))
	s.value_changed.connect(func(x):
		n.text = str(int(x))
		if _quiet:
			return
		if not held[0]:
			_begin(s)
		var keys: Array = Cat.BLEND_KEYS if field == "" else [field]
		var f := _face()
		for k in keys:
			f[k] = int(x)
		_store(f)
		if field == "":
			_sync_sliders()
		edited.emit(held[0]))
	s.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.double_click and ev.button_index == MOUSE_BUTTON_LEFT and s.editable:
			s.accept_event()
			s.value = neutral_of(field))
	if field != "":
		_sliders[field] = s
	return [s, n]

## De schuif begint te bewegen. Meteen na een vorige beweging van dezelfde schuif (dubbelklik) telt het als dezelfde stap.
func _begin(s: HSlider) -> void:
	var now := Time.get_ticks_msec()
	if _held_by != s or now - _held_at > 700:
		edit_begin.emit()
	_held_by = s
	_held_at = now

func neutral_of(field: String) -> int:
	return Cat.DEFAULT_BUILD[Cat.frame_of(screen.current.face)] if field == "build" else (Cat.neutral(field) if field != "" else 0)

func _options(v: VBoxContainer, title: String, field: String, cols: int, list := []) -> void:
	_cap(v, title)
	var g := GridContainer.new()
	g.columns = cols
	g.add_theme_constant_override("h_separation", 5)
	g.add_theme_constant_override("v_separation", 5)
	v.add_child(g)
	_groups[field] = []
	var l := list if not list.is_empty() else Cat.list_of(field)
	for i in l.size():
		var b := Button.new()
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.text = tr(l[i]["desc"])
		b.clip_text = true
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slim(b, 15)
		b.pressed.connect(func(): _pick(field, i))
		g.add_child(b)
		_groups[field].append(b)

func _swatches(v: VBoxContainer, title: String, field: String, list: Array) -> void:
	_cap(v, title)
	var g := HFlowContainer.new()
	g.add_theme_constant_override("h_separation", 5)
	g.add_theme_constant_override("v_separation", 5)
	v.add_child(g)
	_groups[field] = []
	for i in list.size():
		var b := Button.new()
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.tooltip_text = tr(list[i]["desc"])
		var natural: bool = list[i].get("c", Color(0, 0, 0)) == Color(0, 0, 0)      # geen kleur: een woord
		b.custom_minimum_size = Vector2(86 if natural else 34, 32)
		if natural:
			b.text = tr(list[i]["desc"])
			slim(b, 15)
		else:
			for st in ["normal", "hover", "pressed", "hover_pressed"]:
				var on: bool = st.contains("pressed")
				b.add_theme_stylebox_override(st, UiTheme.box(list[i]["c"], UiTheme.GOLD_BRIGHT if on else Color(0, 0, 0, 0.6), 3 if on else 1, 6, 2))
		b.pressed.connect(func(): _pick(field, i))
		g.add_child(b)
		_groups[field].append(b)

# ------------------------------------------------------------------ wijzigen

func _face() -> Dictionary:
	return Cat.unpack(screen.current.face)

func _store(f: Dictionary) -> void:
	screen.current.face = Cat.pack(f)

func _pick(field: String, i: int) -> void:
	edit_begin.emit()
	var f := _face()
	f[field] = i
	for q in [["shadow_color", "shadow", 50], ["highlight_color", "highlight", 40]]:      # kleur gekozen: meteen iets zien
		if field == q[0] and int(f[q[1]]) == 0 and (i > 0 or field == "highlight_color"):
			f[q[1]] = q[2]
	_store(f)
	sync()
	edited.emit(false)
	if section == "makeup":
		look_at_part.emit("hand" if field == "nails" else "face")

## Een sectie op de gok; de rest blijft staan. Kleding alleen uit wat van de speler is.
func random_section() -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	if section == "accessories":
		edit_begin.emit()
		screen.random_extras(screen.current, rng)
	elif screen.current.has_face():
		edit_begin.emit()
		screen.current.face = CreatorRandom.section(rng, section, screen.current.face)
		if section == "outfit":
			screen.random_outfit(screen.current, rng)
	sync()
	edited.emit(false)

## Terug naar het opgeslagen personage, alleen deze sectie. Is er niets veranderd, dan naar de gewone beginstand.
func reset_section() -> void:
	edit_begin.emit()
	var was = screen.saved_look()
	if section == "accessories":
		var same: bool = ItemCatalog.SLOTS.all(func(s): return screen.current.extra(s) == was.extra(s))
		for s in ItemCatalog.SLOTS:
			screen.current.set_extra(s, 0 if same else was.extra(s))
	elif screen.current.has_face():
		var f := _face()
		var keys: Array = CreatorRandom.fields(section)
		var plain := Cat.unpack(Cat.default_face(f["a"]))
		var old := Cat.unpack(was.face) if was.has_face() else plain
		if keys.all(func(k): return f[k] == old[k]):
			old = plain
		var fr: String = Cat.FACES[f["a"]]["frame"]
		for k in keys:
			f[k] = old[k]
		if Cat.FACES[f["a"]]["frame"] != fr:              # ander geslacht terug: haar, bouw en kleding van toen horen erbij
			for k in CreatorRandom.fields("hair") + CreatorRandom.fields("body") + CreatorRandom.fields("outfit"):
				f[k] = old[k]
		_store(f)
		screen.fit_outfit(Cat.FACES[f["a"]]["frame"])
	sync()
	edited.emit(false)

## Ander gezicht als A (basis) of B (inmenging). Wisselt de basis van geslacht, dan passen kleding en kapsel zich aan.
func _pick_face(side: String, i: int) -> void:
	edit_begin.emit()
	var f := _face()
	var was: String = Cat.FACES[f["a"]]["frame"]
	var alone: bool = f["a"] == f["b"]
	f[side] = i
	if side == "a":
		if alone:
			f["b"] = i
		if Cat.FACES[i]["frame"] != was:
			var d := Cat.unpack(Cat.default_face(i))
			for k in ["hair", "brows", "beard", "moustache", "stubble", "build"]:
				f[k] = d[k]
	elif alone and int(f["head"]) == 0:
		for k in Cat.BLEND_KEYS:              # meteen iets zien
			f[k] = 50
	_store(f)
	screen.fit_outfit(Cat.FACES[f["a"]]["frame"])
	sync()
	edited.emit(false)

var _last_face := []      # gezicht van voor het uitzetten: weer aanzetten brengt het terug

func _toggle_own(on: bool) -> void:
	if _quiet:
		return
	edit_begin.emit()
	if on:
		var fr: String = screen.current.frame
		var pick := 0
		for i in Cat.FACES.size():
			if Cat.FACES[i]["frame"] == fr:
				pick = i
				break
		screen.current.face = Cat.default_face(pick) if _last_face.is_empty() else _last_face
		screen.fit_outfit(Cat.frame_of(screen.current.face))
	else:
		_last_face = screen.current.face.duplicate()
		screen.current.face = []
	sync()
	if on:
		show_section("face")
	edited.emit(false)

# ------------------------------------------------------------------ gelijkzetten

func _sync_sliders() -> void:
	_quiet = true
	var f := _face()
	var sum := 0.0
	for k in _sliders:
		_sliders[k].value = f[k]
		(_sliders[k].get_meta("label") as Label).text = str(f[k])
	for k in Cat.BLEND_KEYS:
		sum += f[k]
	_blend.set_value_no_signal(roundf(sum / Cat.BLEND_KEYS.size()))
	_blend_val.text = str(int(_blend.value))
	_quiet = false

func sync() -> void:
	var own: bool = screen.current.has_face()
	_quiet = true
	_own.button_pressed = own
	_quiet = false
	_sync_wardrobe()
	_sync_goods()
	for k in OWN:
		_tabs[k].disabled = not own
	_tools_on()
	if not own:
		if OWN.has(section):
			show_section("outfit")
		return
	var f := _face()
	for side in ["a", "b"]:
		for i in face_buttons[side].size():
			face_buttons[side][i].set_pressed_no_signal(i == f[side])
	for k in _groups:
		for i in _groups[k].size():
			_groups[k][i].set_pressed_no_signal(i == f[k] and (k != "highlight_color" or int(f["highlight"]) > 0))
	var same: bool = f["a"] == f["b"]
	for k in Cat.BLEND_KEYS:
		_sliders[k].editable = not same
	_blend.editable = not same
	_sync_sliders()
