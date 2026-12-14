extends Control
## Personage kiezen en character creator (vanuit het hoofdmenu). Links opties of acht kant-en-klare personages,
## rechts een 3D-voorvertoning op een draaiplateau met studiobelichting (slepen om te draaien).
## Opslaan naar Documenten\My Games\Velvet Table\config\avatar.cfg (via AvatarStore).

const UiTheme = preload("res://game/ui_theme.gd")
const Session = preload("res://game/session.gd")
const GameLog = preload("res://game/game_log.gd")
const Studio = preload("res://game/avatar/avatar_studio.gd")
const AvatarAppearance = preload("res://game/avatar/avatar_appearance.gd")
const AvatarStore = preload("res://game/avatar/avatar_store.gd")
const Builder = preload("res://game/avatar/procedural_avatar_builder.gd")
const Actor = preload("res://game/avatar/avatar_actor.gd")
const Social = preload("res://game/avatar/avatar_social.gd")

signal back

const MODE_PRESETS := 0
const MODE_CREATOR := 1

var mode := MODE_PRESETS
var current                      # AvatarAppearance die wordt getoond/bewerkt
var saved_key := ""
var _studio: Node3D
var _viewport: SubViewport
var _container: SubViewportContainer
var _actor: Node3D
var _builder
var _left: PanelContainer
var _presets_box: Control
var _creator_box: Control
var _preset_buttons: Array = []
var _portraits: Array = []
var _status: Label
var _name_edit: LineEdit
var _controls := {}              # veld -> Control (voor synchroniseren na willekeurig/preset)
var _dragging := false
var _auto_spin := true
var _frame := 0                  # 0 hele figuur, 1 buste
var _building := false
var _shot_pending := false
var _cam_tween: Tween
var _mood_idx := 0
var _angle := 0.0

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_builder = Builder.new()
	current = AvatarStore.load_current().duplicate_app()
	saved_key = current.key()
	_build_stage()
	_build_left()
	_set_mode(MODE_PRESETS)
	_rebuild_actor()
	visibility_changed.connect(_on_visibility)

func open(p_mode: int) -> void:
	current = AvatarStore.load_current().duplicate_app()
	saved_key = current.key()
	_set_mode(p_mode)
	_sync_controls()
	_rebuild_actor()
	_render_portraits_once()

func _on_visibility() -> void:
	if _viewport != null:
		_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if is_visible_in_tree() else SubViewport.UPDATE_DISABLED

# ------------------------------------------------------------------ 3D-podium

func _build_stage() -> void:
	_container = SubViewportContainer.new()
	_container.stretch = true
	_container.set_anchors_preset(Control.PRESET_FULL_RECT)
	_container.offset_left = 490
	_container.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_container)
	_viewport = SubViewport.new()
	_viewport.own_world_3d = true
	_viewport.msaa_3d = Viewport.MSAA_4X
	_viewport.handle_input_locally = false
	_viewport.size = Vector2i(1280, 720)
	_container.add_child(_viewport)
	_studio = Studio.new()
	_viewport.add_child(_studio)
	_studio.build(true)
	_studio.camera.fov = 28.0
	_apply_frame(false)
	_container.gui_input.connect(_on_stage_input)

func _on_stage_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton:
		if ev.button_index == MOUSE_BUTTON_LEFT:
			_dragging = ev.pressed
			if ev.pressed:
				_auto_spin = false
		elif ev.pressed and ev.button_index == MOUSE_BUTTON_WHEEL_UP:
			_set_frame(1)
		elif ev.pressed and ev.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_set_frame(0)
	elif ev is InputEventMouseMotion and _dragging:
		_angle += ev.relative.x * 0.011
		_studio.turntable.rotation.y = _angle

func _apply_frame(animate := true) -> void:
	var cam: Camera3D = _studio.camera
	var pos: Vector3
	var tgt: Vector3
	if _frame == 0:
		pos = Vector3(0, 1.1, -5.0)
		tgt = Vector3(0, 0.93, 0)
	else:
		pos = Vector3(0, 1.5, -2.2)
		tgt = Vector3(0, 1.43, 0)
	if _cam_tween != null:
		_cam_tween.kill()
	if not animate:
		cam.position = pos
		cam.look_at(tgt, Vector3.UP)
		return
	var start_pos := cam.position
	var start_t := _cam_target()
	_cam_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_cam_tween.tween_method(func(w: float):
		cam.position = start_pos.lerp(pos, w)
		cam.look_at(start_t.lerp(tgt, w), Vector3.UP), 0.0, 1.0, 0.5)

func _cam_target() -> Vector3:
	return Vector3(0, 0.93, 0) if _frame == 1 else Vector3(0, 1.43, 0)

func _set_frame(f: int) -> void:
	if f == _frame:
		return
	_frame = f
	_apply_frame(true)

func _rebuild_actor() -> void:
	if _studio == null:
		return
	var keep_angle: float = _studio.turntable.rotation.y
	if _actor != null:
		_actor.queue_free()
		_actor = null
	var a := Actor.new()
	_studio.turntable.add_child(a)
	a.setup(_builder.build(current), false, 77)
	a.set_rest_gaze(_studio.camera.global_position + Vector3(0, 0.0, 0))
	a.set_mood(_mood_idx)
	_actor = a
	_studio.turntable.rotation.y = keep_angle
	_status_update()

func _process(dt: float) -> void:
	if _studio == null or not is_visible_in_tree():
		return
	if _auto_spin and not _dragging:
		_angle += dt * 0.32
		_studio.turntable.rotation.y = _angle
	if _actor != null:
		_actor.set_rest_gaze(_studio.camera.global_position + Vector3(sin(Time.get_ticks_msec() * 0.0007) * 0.3, 0.1, 0))

# ------------------------------------------------------------------ linkerpaneel

func _build_left() -> void:
	_left = PanelContainer.new()
	_left.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	_left.anchor_right = 0.0
	_left.offset_left = 18
	_left.offset_top = 18
	_left.offset_bottom = -18
	_left.offset_right = 470
	_left.add_theme_stylebox_override("panel", UiTheme.box(Color(0.06, 0.045, 0.05, 0.92), UiTheme.GOLD_DIM, 1, 10, 14))
	add_child(_left)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	_left.add_child(v)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	v.add_child(tabs)
	var b1 := Button.new()
	b1.text = "Personages"
	b1.toggle_mode = true
	b1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b1.pressed.connect(func(): _set_mode(MODE_PRESETS))
	tabs.add_child(b1)
	var b2 := Button.new()
	b2.text = "Character creator"
	b2.toggle_mode = true
	b2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b2.pressed.connect(func(): _set_mode(MODE_CREATOR))
	tabs.add_child(b2)
	_controls["tab_presets"] = b1
	_controls["tab_creator"] = b2
	_presets_box = _build_presets()
	_presets_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(_presets_box)
	_creator_box = _build_creator()
	_creator_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(_creator_box)
	_status = UiTheme.label("", 15, UiTheme.GOLD_DIM)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_status)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 8)
	v.add_child(bar)
	var bk := Button.new()
	bk.text = "Terug"
	bk.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bk.pressed.connect(func(): back.emit())
	bar.add_child(bk)
	var bs := Button.new()
	bs.text = "Opslaan"
	bs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bs.pressed.connect(_save)
	bar.add_child(bs)
	_controls["save"] = bs
	# stemming/emote-voorbeeld rechts (alleen weergave)
	var mood_box := PanelContainer.new()
	mood_box.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	mood_box.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	mood_box.grow_vertical = Control.GROW_DIRECTION_BOTH
	mood_box.offset_right = -18
	mood_box.add_theme_stylebox_override("panel", UiTheme.box(Color(0.06, 0.045, 0.05, 0.8), UiTheme.GOLD_DIM, 1, 8, 10))
	add_child(mood_box)
	var mh := VBoxContainer.new()
	mh.add_theme_constant_override("separation", 5)
	mood_box.add_child(mh)
	mh.add_child(UiTheme.label("Stemming", 14, UiTheme.GOLD_DIM))
	for m in Social.MOOD_COUNT:
		var mb := Button.new()
		mb.text = Social.MOOD_NAMES[m]
		mb.focus_mode = Control.FOCUS_NONE
		mb.add_theme_font_size_override("font_size", 15)
		var mi: int = m
		mb.pressed.connect(func():
			_mood_idx = mi
			if _actor != null:
				_actor.set_mood(mi))
		mh.add_child(mb)
	mh.add_child(UiTheme.label("Emotes", 14, UiTheme.GOLD_DIM))
	for e in Social.EMOTE_COUNT:
		var eb := Button.new()
		eb.text = Social.EMOTE_NAMES[e]
		eb.focus_mode = Control.FOCUS_NONE
		eb.add_theme_font_size_override("font_size", 15)
		var ei: int = e
		eb.pressed.connect(func():
			if _actor != null:
				_actor.play_emote(ei))
		mh.add_child(eb)

func _set_mode(m: int) -> void:
	mode = m
	_presets_box.visible = (m == MODE_PRESETS)
	_creator_box.visible = (m == MODE_CREATOR)
	_controls["tab_presets"].button_pressed = (m == MODE_PRESETS)
	_controls["tab_creator"].button_pressed = (m == MODE_CREATOR)
	_status_update()

func _status_update() -> void:
	if _status == null:
		return
	var dirty: bool = current.key() != saved_key
	_status.text = "%s%s" % [current.name, "  (niet opgeslagen)" if dirty else "  (opgeslagen)"]

func _save() -> void:
	AvatarStore.save(current)
	AvatarStore.override = null
	saved_key = current.key()
	_status_update()
	GameLog.info("personage opgeslagen: %s" % current.name)

# ------------------------------------------------------------------ presets

func _build_presets() -> Control:
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(v)
	v.add_theme_constant_override("separation", 10)
	v.add_child(UiTheme.label("Kies een personage. Je kunt het daarna nog aanpassen.", 15, UiTheme.GOLD_DIM))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	v.add_child(grid)
	var presets := AvatarAppearance.presets()
	for i in presets.size():
		var b := Button.new()
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(190, 125)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.text = presets[i].name
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		b.expand_icon = true
		b.add_theme_font_size_override("font_size", 18)
		var idx: int = i
		b.pressed.connect(func(): _pick_preset(idx))
		grid.add_child(b)
		_preset_buttons.append(b)
	var ed := Button.new()
	ed.text = "Dit personage aanpassen"
	ed.pressed.connect(func(): _set_mode(MODE_CREATOR))
	v.add_child(ed)
	return sc

func _pick_preset(i: int) -> void:
	var presets := AvatarAppearance.presets()
	current = presets[i]
	for k in _preset_buttons.size():
		_preset_buttons[k].button_pressed = (k == i)
	_sync_controls()
	_rebuild_actor()

## Kleine portretten van de presets (eenmalig, offscreen gerenderd).
func _render_portraits_once() -> void:
	if not _portraits.is_empty() or DisplayServer.get_name() == "headless":
		return
	var presets := AvatarAppearance.presets()
	var vp := SubViewport.new()
	vp.own_world_3d = true
	vp.size = Vector2i(300, 240)
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var st := Studio.new()
	vp.add_child(st)
	st.build(true)
	st.camera.fov = 24.0
	st.camera.position = Vector3(0, 1.5, -2.5)
	st.camera.look_at(Vector3(0, 1.47, 0), Vector3.UP)
	for i in presets.size():
		var a := Actor.new()
		st.turntable.add_child(a)
		a.setup(_builder.build(presets[i]), false, 11)
		a.set_rest_gaze(st.camera.global_position)
		for k in 6:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img := vp.get_texture().get_image()
		_portraits.append(ImageTexture.create_from_image(img))
		if i < _preset_buttons.size():
			_preset_buttons[i].icon = _portraits[i]
		a.queue_free()
	vp.queue_free()

# ------------------------------------------------------------------ creator

func _build_creator() -> Control:
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 7)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(v)
	# naam
	v.add_child(_cap("Naam"))
	_name_edit = LineEdit.new()
	_name_edit.max_length = AvatarAppearance.MAX_NAME
	_name_edit.text_changed.connect(func(t):
		current.name = AvatarAppearance.clean_name(t)
		_status_update())
	v.add_child(_name_edit)
	_controls["name"] = _name_edit
	v.add_child(_cap("Lichaam"))
	_opt(v, "frame", "Model", AvatarAppearance.FRAME_NAMES, AvatarAppearance.FRAMES)
	_opt(v, "build", "Bouw", AvatarAppearance.BUILD_NAMES, AvatarAppearance.BUILDS)
	_swatches(v, "skin", "Huidskleur", AvatarAppearance.SKIN_COLORS, AvatarAppearance.SKIN_NAMES)
	v.add_child(_cap("Gezicht en haar"))
	_opt(v, "face_shape", "Gezichtsvorm", AvatarAppearance.FACE_SHAPE_NAMES, AvatarAppearance.FACE_SHAPES)
	_swatches(v, "eye_color", "Ogen", AvatarAppearance.EYE_COLORS, AvatarAppearance.EYE_COLOR_NAMES)
	_opt(v, "hair_style", "Haarstijl", AvatarAppearance.HAIR_STYLE_NAMES, AvatarAppearance.HAIR_STYLES)
	_swatches(v, "hair_color", "Haarkleur", AvatarAppearance.HAIR_COLORS, AvatarAppearance.HAIR_COLOR_NAMES)
	_opt(v, "facial_hair", "Gezichtsbeharing", AvatarAppearance.FACIAL_HAIR_NAMES, AvatarAppearance.FACIAL_HAIR)
	v.add_child(_cap("Kleding"))
	_opt(v, "outfit", "Outfit", AvatarAppearance.OUTFIT_NAMES, AvatarAppearance.OUTFITS)
	_swatches(v, "outfit_color", "Kleur", AvatarAppearance.OUTFIT_COLORS, AvatarAppearance.OUTFIT_COLOR_NAMES)
	v.add_child(_cap("Accessoires"))
	var acc := GridContainer.new()
	acc.columns = 2
	v.add_child(acc)
	for i in AvatarAppearance.ACCESSORIES.size():
		var c := CheckButton.new()
		c.text = AvatarAppearance.ACCESSORY_NAMES[i]
		c.focus_mode = Control.FOCUS_NONE
		var aid: String = AvatarAppearance.ACCESSORIES[i]
		c.toggled.connect(func(on):
			var list: Array = current.accessories.duplicate()
			if on and not list.has(aid):
				list.append(aid)
			elif not on:
				list.erase(aid)
			var d: Dictionary = current.to_dict()
			d["accessories"] = list
			current.apply_dict(d)
			_rebuild_actor())
		acc.add_child(c)
		_controls["acc_" + aid] = c
	var rnd := Button.new()
	rnd.text = "Willekeurig"
	rnd.pressed.connect(func():
		var rng := RandomNumberGenerator.new()
		rng.randomize()
		current = AvatarAppearance.random_look(rng, current.name)
		_sync_controls()
		_rebuild_actor())
	v.add_child(rnd)
	return sc

func _cap(t: String) -> Label:
	var l := UiTheme.label(t, 15, UiTheme.GOLD)
	return l

func _opt(parent: Control, field: String, caption: String, names: Array, ids: Array) -> void:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	parent.add_child(h)
	var l := UiTheme.label(caption, 17)
	l.custom_minimum_size.x = 130
	h.add_child(l)
	var o := OptionButton.new()
	for n in names:
		o.add_item(n)
	o.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	o.item_selected.connect(func(i):
		var d: Dictionary = current.to_dict()
		d[field] = ids[i]
		current.apply_dict(d)
		_rebuild_actor())
	h.add_child(o)
	_controls[field] = o

func _swatches(parent: Control, field: String, caption: String, colors: Array, names: Array) -> void:
	var l := UiTheme.label(caption, 17)
	parent.add_child(l)
	var fl := HFlowContainer.new()
	fl.add_theme_constant_override("h_separation", 6)
	fl.add_theme_constant_override("v_separation", 6)
	parent.add_child(fl)
	var buttons: Array = []
	for i in colors.size():
		var b := Button.new()
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(34, 34)
		b.tooltip_text = names[i]
		b.focus_mode = Control.FOCUS_NONE
		var sb := UiTheme.box(colors[i], UiTheme.GOLD_DIM, 2, 6, 0)
		var sh := UiTheme.box(colors[i], UiTheme.GOLD, 3, 6, 0)
		b.add_theme_stylebox_override("normal", sb)
		b.add_theme_stylebox_override("hover", sh)
		b.add_theme_stylebox_override("pressed", sh)
		b.add_theme_stylebox_override("focus", sb)
		var idx: int = i
		b.pressed.connect(func():
			var d: Dictionary = current.to_dict()
			d[field] = idx
			current.apply_dict(d)
			for k in buttons.size():
				buttons[k].button_pressed = (k == idx)
			_rebuild_actor())
		fl.add_child(b)
		buttons.append(b)
	_controls[field] = buttons

## Zet de bedieningselementen gelijk met `current`.
func _sync_controls() -> void:
	if _name_edit == null:
		return
	_name_edit.text = current.name
	var d: Dictionary = current.to_dict()
	var lists := {"frame": AvatarAppearance.FRAMES, "build": AvatarAppearance.BUILDS, "face_shape": AvatarAppearance.FACE_SHAPES,
		"hair_style": AvatarAppearance.HAIR_STYLES, "facial_hair": AvatarAppearance.FACIAL_HAIR, "outfit": AvatarAppearance.OUTFITS}
	for f in lists:
		_controls[f].select(lists[f].find(d[f]))
	for f in ["skin", "eye_color", "hair_color", "outfit_color"]:
		var bl: Array = _controls[f]
		for k in bl.size():
			bl[k].button_pressed = (k == d[f])
	for aid in AvatarAppearance.ACCESSORIES:
		_controls["acc_" + aid].set_pressed_no_signal(d["accessories"].has(aid))
	var pk := -1
	var presets := AvatarAppearance.presets()
	for i in presets.size():
		if presets[i].key() == current.key():
			pk = i
	for k in _preset_buttons.size():
		_preset_buttons[k].set_pressed_no_signal(k == pk)
	_status_update()

# ------------------------------------------------------------------ testmodus

## --screen creator|presets met --screenshot: scherm opslaan en afsluiten.
func screenshot_and_quit(path: String) -> void:
	await get_tree().create_timer(2.6).timeout
	await RenderingServer.frame_post_draw
	if DisplayServer.get_name() != "headless":
		var img := get_viewport().get_texture().get_image()
		DirAccess.make_dir_recursive_absolute(path.get_base_dir())
		img.save_png(path)
		GameLog.info("screenshot %s %dx%d" % [path, img.get_width(), img.get_height()])
	get_tree().quit(0)
