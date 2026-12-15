extends VBoxContainer
## De bediening van een eigen gezicht in het avatarscherm (avatar_screen.gd, tab "Character Creator"): secties Face, Skin,
## Hair en Outfit. Werkt op `screen.current` (AvatarAppearance) en meldt elke wijziging aan het scherm, dat de
## voorvertoning ververst en Undo/Reset bijhoudt. Wordt alleen gemaakt als de MetaHuman-bestanden er zijn.

const UiTheme = preload("res://game/ui_theme.gd")
const Cat = preload("res://game/avatar/creator_catalog.gd")
const Body = preload("res://game/avatar/creator_body.gd")
const Catalog = preload("res://game/avatar/rocketbox_catalog.gd")

## Een wijziging begint (het scherm bewaart dan de stand van vóór de wijziging voor Undo).
signal edit_begin
## Gewijzigd. live = de schuif is nog vast: het scherm mag de voorvertoning even uitstellen.
signal edited(live: bool)
## Andere sectie: het scherm kiest de camera (0 gezicht, 1 huid, 2 haar, 3 kleding).
signal section_changed(i: int)

var screen
var section := 0
var face_buttons := {"a": [], "b": []}
var _tabs: Array = []
var _boxes: Array = []
var _sliders := {}
var _groups := {}                # veld -> Array[Button] (keuzeknoppen, index = waarde)
var _blend: HSlider
var _blend_val: Label
var _own: CheckButton
var _quiet := false
var _wardrobe: VBoxContainer     # kledingkeuze, kleur en lichaamsbouw van het MetaHuman-lichaam
var _wear: Array = []             # knoppen: 0 = klassiek (Rocketbox), 1.. = eigen outfits
var _wear_more: Array = []        # alleen zinvol bij een eigen outfit (kleur, bouw)
var classic: Array = []           # bediening van de Rocketbox-kleding (het scherm vult dit): alleen bij "Classic"
var outfit_box: VBoxContainer    # het scherm zet hier de bestaande kleding- en accessoirekeuze in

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
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	add_child(row)
	for t in [tr("Face"), tr("Skin & eyes"), tr("Hair"), tr("Outfit")]:
		var b := Button.new()
		b.text = t
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slim(b, 15)
		var i := _tabs.size()
		b.pressed.connect(func(): show_section(i))
		row.add_child(b)
		_tabs.append(b)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 5)
		_boxes.append(v)
		add_child(v)
	_build_face(_boxes[0])
	_build_skin(_boxes[1])
	_build_hair(_boxes[2])
	_build_wardrobe(_boxes[3])
	outfit_box = _boxes[3]
	show_section(0)

## Lage knop: het paneel moet ook op 16:9 (720 eenheden hoog) zoveel mogelijk schuiven tegelijk tonen.
static func slim(b: Button, font := 15) -> void:
	b.add_theme_font_size_override("font_size", font)
	for st in [["normal", UiTheme.GOLD_DIM, 1, UiTheme.INK], ["hover", UiTheme.GOLD, 1, UiTheme.BUTTON_HOVER], ["pressed", UiTheme.GOLD, 2, UiTheme.EMERALD],
			["hover_pressed", UiTheme.GOLD_BRIGHT, 2, UiTheme.EMERALD], ["disabled", Color(0.25, 0.2, 0.12), 1, UiTheme.INK]]:
		var sb: StyleBoxFlat = UiTheme.box(st[3], st[1], st[2], 6, 4)
		sb.content_margin_left = 8
		sb.content_margin_right = 8
		b.add_theme_stylebox_override(st[0], sb)

func show_section(i: int) -> void:
	section = i
	for k in _tabs.size():
		_tabs[k].set_pressed_no_signal(k == i)
		_boxes[k].visible = k == i
	section_changed.emit(i)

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
			b.add_theme_font_size_override("font_size", 12)
			for st in ["normal", "hover", "pressed"]:
				var sb := UiTheme.box(Color(0.1, 0.07, 0.075), UiTheme.GOLD if st == "pressed" else UiTheme.GOLD_DIM, 2 if st == "pressed" else 1, 6, 3)
				b.add_theme_stylebox_override(st, sb)
			var k: String = side[0]
			b.pressed.connect(func(): _pick_face(k, i))
			g.add_child(b)
			face_buttons[k].append(b)
	var r := _slider_row(v, tr("Blend"), "")
	_blend = r[0]
	_blend_val = r[1]
	_blend.tooltip_text = tr("Moves everything at once. Fine-tune each part below.")
	for i in Cat.REGIONS.size():
		_slider_row(v, tr(Cat.REGION_NAMES[i]["desc"]), Cat.REGIONS[i])

func _build_skin(v: VBoxContainer) -> void:
	_swatches(v, tr("Skin tone"), "tone", Cat.SKIN_TONES)
	_slider_row(v, tr("Skin detail"), "skin")
	_swatches(v, tr("Eye color"), "eye_color", Cat.EYE_COLORS)

func _build_hair(v: VBoxContainer) -> void:
	_options(v, tr("Hairstyle"), "hair", 3)
	_swatches(v, tr("Hair color"), "hair_color", Cat.HAIR_COLORS)
	_options(v, tr("Eyebrows"), "brows", 5)
	_options(v, tr("Beard"), "beard", 3)
	_options(v, tr("Moustache"), "moustache", 3)
	_slider_row(v, tr("Stubble"), "stubble")

## Eigen outfits op het MetaHuman-lichaam, of de klassieke Rocketbox-kleding.
func _build_wardrobe(v: VBoxContainer) -> void:
	_wardrobe = VBoxContainer.new()
	_wardrobe.add_theme_constant_override("separation", 5)
	v.add_child(_wardrobe)
	_cap(_wardrobe, tr("Clothing"))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	_wardrobe.add_child(row)
	var most := 0
	for fr in Cat.OUTFITS:
		most = maxi(most, Cat.OUTFITS[fr].size())
	for k in most + 1:
		var i: int = (k + 1) % (most + 1)          # klassiek achteraan
		var b := Button.new()
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.clip_text = true
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slim(b, 14)
		b.set_meta("outfit", i)
		b.pressed.connect(func(): _pick("outfit", i))
		row.add_child(b)
		_wear.append(b)
	var more := VBoxContainer.new()
	more.add_theme_constant_override("separation", 5)
	_wardrobe.add_child(more)
	_swatches(more, tr("Outfit color"), "outfit_color", Cat.OUTFIT_COLORS)
	_slider_row(more, tr("Build"), "build")[0].tooltip_text = tr("Slim on the left, broad on the right.")
	_wear_more.append(more)

func _sync_wardrobe() -> void:
	var own: bool = screen.current.has_face()
	var fr: String = Cat.frame_of(screen.current.face) if own else ""
	var any: bool = own and Body.available(fr, 1)
	_wardrobe.visible = any
	var cur := int(_face()["outfit"]) if own else 0
	for b in _wear:
		var i: int = b.get_meta("outfit")
		b.visible = any and i <= Cat.OUTFITS[fr].size() and (i == 0 or Body.available(fr, i))
		if b.visible:
			b.text = tr("Classic") if i == 0 else tr(Cat.OUTFITS[fr][i - 1]["desc"])
			b.set_pressed_no_signal(i == cur)
	for c in _wear_more:
		c.visible = any and cur > 0
	for c in classic:
		c.visible = not any or cur == 0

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
	h.add_child(s)
	var n := UiTheme.label("0", 15, UiTheme.GOLD_DIM)
	n.custom_minimum_size.x = 34
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	h.add_child(n)
	s.set_meta("label", n)
	var held := [false]
	s.drag_started.connect(func():
		held[0] = true
		edit_begin.emit())
	s.drag_ended.connect(func(_c):
		held[0] = false
		edited.emit(false))
	s.value_changed.connect(func(x):
		n.text = str(int(x))
		if _quiet:
			return
		if not held[0]:
			edit_begin.emit()
		var keys: Array = Cat.BLEND_KEYS if field == "" else [field]
		var f := _face()
		for k in keys:
			f[k] = int(x)
		_store(f)
		if field == "":
			_sync_sliders()
		edited.emit(held[0]))
	if field != "":
		_sliders[field] = s
	return [s, n]

func _options(v: VBoxContainer, title: String, field: String, cols: int) -> void:
	_cap(v, title)
	var g := GridContainer.new()
	g.columns = cols
	g.add_theme_constant_override("h_separation", 5)
	g.add_theme_constant_override("v_separation", 5)
	v.add_child(g)
	_groups[field] = []
	var l := Cat.list_of(field)
	for i in l.size():
		var b := Button.new()
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.text = tr(l[i]["desc"])
		b.clip_text = true
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slim(b, 14)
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
		var natural: bool = list[i]["desc"] in ["Natural", "Original"]
		b.custom_minimum_size = Vector2(78 if natural else 36, 34)
		if natural:
			b.text = tr(list[i]["desc"])
			slim(b, 14)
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
	_store(f)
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
		show_section(0)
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
	for i in 3:
		_tabs[i].disabled = not own
	if not own:
		if section != 3:
			show_section(3)
		return
	var f := _face()
	for side in ["a", "b"]:
		for i in face_buttons[side].size():
			face_buttons[side][i].set_pressed_no_signal(i == f[side])
	for k in _groups:
		for i in _groups[k].size():
			_groups[k][i].set_pressed_no_signal(i == f[k])
	var same: bool = f["a"] == f["b"]
	for k in Cat.BLEND_KEYS:
		_sliders[k].editable = not same
	_blend.editable = not same
	_sync_sliders()
