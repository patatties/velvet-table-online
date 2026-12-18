extends Control
## Personage kiezen en character creator (vanuit het hoofdmenu). Links de basispersonages (realistische mensen) of de presets,
## rechts een 3D-voorvertoning op een draaiplateau met studiobelichting (slepen om te draaien).
## Met de MetaHuman-bestanden (assets_private, niet in git) kan de speler in de creator een eigen gezicht samenstellen
## (creator_panel.gd); zonder die bestanden kiest hij daar zoals altijd een Rocketbox-personage.
## Accessoires, kleding en stoffen uit de store zijn hier te passen; opslaan kan pas als alles van de speler is (_missing).
## Opslaan naar Documenten\My Games\Velvet Table\config\avatar.cfg (via AvatarStore).

const UiTheme = preload("res://game/ui_theme.gd")
const Session = preload("res://game/session.gd")
const GameLog = preload("res://game/game_log.gd")
const Studio = preload("res://game/avatar/avatar_studio.gd")
const AvatarAppearance = preload("res://game/avatar/avatar_appearance.gd")
const AvatarStore = preload("res://game/avatar/avatar_store.gd")
const Builder = preload("res://game/avatar/creator_avatar_builder.gd")      # gemaakt gezicht, anders Rocketbox
const CreatorCatalog = preload("res://game/avatar/creator_catalog.gd")
const CreatorPanel = preload("res://scenes/creator_panel.gd")
const ItemGrid = preload("res://scenes/creator_items.gd")
const ItemCatalog = preload("res://game/store/item_catalog.gd")
const Profile = preload("res://game/store/profile.gd")
const Actor = preload("res://game/avatar/avatar_actor.gd")
const Social = preload("res://game/avatar/avatar_social.gd")
const SocialEmotes = preload("res://game/avatar/emotes/social.gd")
const Tricks = preload("res://game/avatar/emotes/tricks.gd")
const Catalog = preload("res://game/avatar/rocketbox_catalog.gd")
const Posture = preload("res://game/avatar/posture.gd")
const Settings = preload("res://game/settings.gd")
const ChipStack = preload("res://game/chip_stack.gd")
const Dims = preload("res://game/table_dims.gd")
const VoicePanel = preload("res://scenes/voice_panel.gd")

signal back
## De speler wil een gepast item kopen (het storescherm kan hierop openen).
signal store_requested(item_id: String)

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
var _mood_box: PanelContainer
var _presets_box: Control
var _creator_box: Control
var _preset_buttons: Array = []
var _portraits: Array = []
var _status: Label
var _name_edit: LineEdit
var _controls := {}              # veld -> Control (voor synchroniseren na willekeurig/preset)
var _voice_panel                 # VoicePanel: stem kiezen of zelf inspreken
var _dragging := false
var _auto_spin := true
var _frame := 0                  # 0 hele figuur, 1 buste, 2 gezicht, 3 hand
var _panel                       # CreatorPanel, of null zonder MetaHuman-bestanden
var _undo: Array = []            # eerdere standen (to_dict), nieuwste achteraan
var _goods                       # ItemGrid: accessoires, als er geen CreatorPanel is
var _need: PanelContainer        # melding: dit heb je nog niet
var _need_text: Label
var _dirty := false              # voorvertoning moet opnieuw gebouwd worden (tijdens het schuiven)
var _build_ms := 0.0
var _next_build := 0
var _building := false
var _shot_pending := false
var _cam_tween: Tween
var _lamps := {}                 # lamp -> sterkte zoals de studio hem zet
var _mood_idx := 0
var _angle := 0.0
var _seated := false                # zittende voorvertoning met de echte stoel en tafelrand (review VT-130)
var _seat_geo: Node3D
var _choice_label: Label            # toont de twee blijvende keuzes klein bij het profiel (VT-125)
var _posture_btns := {}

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
	Profile.current().changed.connect(_on_profile)
	visibility_changed.connect(_on_visibility)

func _on_profile() -> void:
	_fill_moves()
	if is_visible_in_tree():
		_sync_controls()

func open(p_mode: int) -> void:
	current = AvatarStore.load_current().duplicate_app()
	saved_key = current.key()
	_undo.clear()
	_eye_y = 1.56
	_mood_idx = clamp(Settings.mood, 0, Social.MOOD_COUNT - 1)
	_set_mode(p_mode)
	_sync_controls()
	_rebuild_actor()
	_sync_choices()
	_render_portraits_once()

## Terug uit de store: wat de speler aan het maken was blijft staan; daar gekocht of aangetrokken telt mee.
func resume() -> void:
	_on_visibility()                      # de store zette de 3D van het menu bij het sluiten weer aan
	saved_key = AvatarStore.load_current().key()
	_sync_controls()
	_status_update()

func _on_visibility() -> void:
	if _viewport != null:
		_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if is_visible_in_tree() else SubViewport.UPDATE_DISABLED
	if is_inside_tree():                     # het jachtdek van het menu zit helemaal achter de studio
		get_viewport().disable_3d = is_visible_in_tree()

func _exit_tree() -> void:
	get_viewport().disable_3d = false

# ------------------------------------------------------------------ 3D-podium

func _build_stage() -> void:
	_container = SubViewportContainer.new()
	_container.stretch = true
	_container.set_anchors_preset(Control.PRESET_FULL_RECT)
	_container.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_container)
	_viewport = SubViewport.new()
	_viewport.own_world_3d = true
	_viewport.msaa_3d = Viewport.MSAA_4X
	_viewport.anisotropic_filtering_level = Viewport.ANISOTROPY_8X
	_viewport.handle_input_locally = false
	_viewport.size = Vector2i(1280, 720)
	_container.add_child(_viewport)
	# De preview rendert op de echte vensterresolutie (eerder vast 1280x720 en daardoor zichtbaar wazig op 1440p).
	_container.resized.connect(_fit_viewport)
	_fit_viewport()
	_studio = Studio.new()
	_viewport.add_child(_studio)
	_studio.build(true)
	_build_seat_preview()
	_studio.camera.fov = 28.0
	for l in [_studio.key, _studio.fill, _studio.rim_l, _studio.rim_r]:
		_lamps[l] = l.light_energy
	_apply_frame(false)
	_container.gui_input.connect(_on_stage_input)

## SubViewport op de fysieke pixels van het venster (content-schaal meegerekend), zodat de 3D-preview scherp blijft.
func _fit_viewport() -> void:
	if _viewport == null or _container == null:
		return
	var win := get_window()
	var k: float = win.content_scale_factor if win != null else 1.0
	var sz := Vector2i((_container.size * maxf(k, 1.0)).round())
	sz.x = clampi(sz.x, 1280, 3840)
	sz.y = clampi(sz.y, 720, 2160)
	if _viewport.size != sz:
		_viewport.size = sz

## Echte stoel en leren rand rond de babbel (review VT-130): dezelfde maten als aan tafel (table_dims.gd), zodat
## de pasvorm van een gekozen zithouding al in de voorvertoning klopt. Alleen zichtbaar in de zittende voorvertoning.
func _build_seat_preview() -> void:
	_seat_geo = Node3D.new()
	_seat_geo.name = "SeatPreview"
	_seat_geo.visible = false
	_studio.turntable.add_child(_seat_geo)
	var leather := StandardMaterial3D.new()
	leather.albedo_color = Color(0.17, 0.055, 0.07)
	leather.roughness = 0.5
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.06, 0.035, 0.025)
	wood.roughness = 0.4
	var box := func(sz: Vector3, pos: Vector3, mat: Material):
		var m := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = sz
		m.mesh = b
		m.material_override = mat
		m.position = pos
		_seat_geo.add_child(m)
		return m
	var sh: float = Dims.SEAT_TOP - 0.055
	box.call(Vector3(0.54, 0.11, 0.52), Vector3(0, sh, 0.1), leather)           # zitting
	box.call(Vector3(0.52, 0.6, 0.1), Vector3(0, sh + 0.355, 0.36), leather)   # rugleuning
	box.call(Vector3(0.06, 0.045, 0.4), Vector3(0.29, 0.64, 0.15), leather)    # armlegger rechts
	box.call(Vector3(0.06, 0.045, 0.4), Vector3(-0.29, 0.64, 0.15), leather)   # armlegger links
	# de leren rand van de tafel, op dezelfde afstand en hoogte als aan tafel
	var rail := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = Dims.RAIL_R
	cyl.bottom_radius = Dims.RAIL_R
	cyl.height = 1.2
	cyl.radial_segments = 24
	rail.mesh = cyl
	rail.material_override = wood
	rail.rotation.z = PI * 0.5
	rail.position = Vector3(0, Dims.RAIL_Y, -Dims.SEAT_RIM)
	_seat_geo.add_child(rail)
	# vloer onder de stoel (de vloer van de studio staat op y = 0)
	box.call(Vector3(1.6, 0.02, 1.6), Vector3(0, -0.01, 0.08), wood)

## Zittende voorvertoning aan/uit (review VT-121/130). Met de echte stoel en rand; het personage zit in de gekozen houding.
func _set_seated_preview(on: bool) -> void:
	_seated = on
	if _seat_geo != null:
		_seat_geo.visible = on
	if on:
		_auto_spin = false
		_turn_to(0.55)
	_rebuild_actor()
	_apply_frame(true)
	_sync_choices()

## Kiest een zithouding in de voorvertoning en bewaart hem bij het profiel (Settings, review VT-121/125/130).
func _pick_posture(id: String) -> void:
	Settings.posture = Posture.clean(id)
	if not _seated:
		_set_seated_preview(true)
	elif _actor != null:
		_actor.set_posture(Settings.posture, true)
	_sync_choices()
	Settings.save_settings()

func _pick_mood(m: int) -> void:
	_mood_idx = clampi(m, 0, Social.MOOD_COUNT - 1)
	Settings.mood = _mood_idx
	if _actor != null:
		_actor.set_mood(_mood_idx)
	_sync_choices()
	Settings.save_settings()

## Kleine regel met de twee blijvende keuzes (zithouding en stemming) naast de voorvertoning; een emote is eenmalig.
func _sync_choices() -> void:
	if _choice_label != null:
		_choice_label.text = "%s: %s  ·  %s: %s" % [tr("Sitting"), tr(Posture.title(Settings.posture)),
			tr("Mood"), Social.mood_names()[clampi(Settings.mood, 0, Social.MOOD_COUNT - 1)]]
	for k in _posture_btns:
		_posture_btns[k].set_pressed_no_signal(k == Settings.posture)

func _on_stage_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton:
		if ev.button_index == MOUSE_BUTTON_LEFT:
			_dragging = ev.pressed
			if ev.pressed:
				_auto_spin = false
				if _turn != null:
					_turn.kill()
		elif ev.pressed and ev.button_index == MOUSE_BUTTON_WHEEL_UP:
			_set_frame(mini(_frame + 1, 2 if _panel != null else 1))
		elif ev.pressed and ev.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_set_frame(maxi(_frame - 1, 0))
	elif ev is InputEventMouseMotion and _dragging:
		_angle += ev.relative.x * 0.011
		_studio.turntable.rotation.y = _angle

## De studio vult het hele scherm; het personage staat midden in wat de panelen vrijlaten.
func _center() -> void:
	var cam: Camera3D = _studio.camera
	var free := (_left.get_global_rect().end.x + _mood_box.get_global_rect().position.x) * 0.5
	var per_px := 2.0 * cam.position.distance_to(_look_at) * tan(deg_to_rad(cam.fov * 0.5)) / maxf(size.y, 1.0)
	cam.h_offset = -(free - size.x * 0.5) * per_px

func _apply_frame(animate := true) -> void:
	for l in _lamps:                            # dicht op een witte handschoen is de volle studiolamp te veel
		l.light_energy = _lamps[l] * (0.6 if _frame == 3 else 1.0)
	var cam: Camera3D = _studio.camera
	var tgt := _cam_target()
	var standing := [Vector3(0, 1.1, -5.0), Vector3(0, 1.5, -2.2), tgt + Vector3(0, 0.02, -1.02), tgt + Vector3(0, 0.42, -0.62)]
	var sitting := [Vector3(0, 0.95, -4.3), Vector3(0, 1.15, -2.2), tgt + Vector3(0, 0.02, -1.02), tgt + Vector3(0, 0.42, -0.62)]
	var pos: Vector3 = (sitting if _seated else standing)[_frame]
	if _cam_tween != null:
		_cam_tween.kill()
	if not animate:
		cam.position = pos
		cam.look_at(tgt, Vector3.UP)
		_look_at = tgt
		return
	var start_pos := cam.position
	var start_t := _look_at
	_cam_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_cam_tween.tween_method(func(w: float):
		cam.position = start_pos.lerp(pos, w)
		_look_at = start_t.lerp(tgt, w)
		cam.look_at(_look_at, Vector3.UP), 0.0, 1.0, 0.5)

var _look_at := Vector3(0, 0.93, 0)

## Waar de camera naar kijkt; het gezicht staat per lichaam op een andere hoogte.
func _cam_target() -> Vector3:
	if _frame == 2:
		return Vector3(0, _eye_y - 0.03, 0)
	if _frame == 3:
		return _hand_at()
	if _seated:
		return Vector3(0, 0.78, 0) if _frame == 0 else Vector3(0, 1.05, 0)
	return Vector3(0, 0.93, 0) if _frame == 0 else Vector3(0, 1.43, 0)

## Hand voor de borst, rug naar boven: zo zie je nagels, horloge en ring (staand hangen de armen deels in de kleding).
const HAND_SHOW := Vector3(-0.15, 1.12, -0.36)
const HAND_ANGLE := 0.35
## Ring en armband zitten rechts, horloge en nagels bekijk je links.
const RIGHT_HAND := ["ring", "bracelet"]
var _hand_up := false
var _hand_side := "L"            # welke hand in beeld komt

func _hand_sign() -> float:
	return 1.0 if _hand_side == "L" else -1.0

func _hand_at() -> Vector3:
	var sg := _hand_sign()
	return Basis(Vector3.UP, HAND_ANGLE * sg) * ((HAND_SHOW + Vector3(0.03, 0, -0.04)) * Vector3(sg, 1, 1))

## Hand omhoog, en wat niet (meer) in beeld hoort terug langs het lichaam.
func _raise_hand(on: bool, time := 0.45) -> void:
	_hand_up = on
	if _actor == null:
		return
	for side: String in ["L", "R"]:
		var up: bool = on and side == _hand_side
		_actor.rig.set_hand_pose(side, "open" if up else "relaxed")
		var to: Vector3 = HAND_SHOW * Vector3(_hand_sign(), 1, 1) if up else _actor.rest_target(side)
		var hand := "hand_" + side.to_lower()
		var pron := "pron_" + side.to_lower()
		if time <= 0.0:
			_actor.set(hand, to)
			_actor.set(pron, 0.95 if up else 0.1)
			continue
		var t: Tween = _actor.create_tween().set_trans(Tween.TRANS_CUBIC).set_parallel()
		t.tween_property(_actor, hand, to, time)
		t.tween_property(_actor, pron, 0.95 if up else 0.1, time)

var _eye_y := 1.56

func _read_eye_height() -> void:
	var rig = Builder.rig_of(_actor.avatar) if _actor != null else null
	if rig == null or rig.get("eyes") == null or rig.eyes.is_empty():
		return
	var y: float = rig.eyes[0].global_position.y
	if y > 1.2 and y < 2.0 and absf(y - _eye_y) > 0.012:
		_eye_y = y
		if _frame == 2:
			_apply_frame(true)

func _set_frame(f: int) -> void:
	if f == _frame:
		return
	_frame = f
	_apply_frame(true)
	_raise_hand(f == 3)

## live: tijdens het slepen aan een schuif. De accessoires houden dan hun vorige passing; pas als de schuif stilstaat of is
## losgelaten worden ze opnieuw aangemeten (dat kost meer tijd dan de rest samen).
func _rebuild_actor(live := false) -> void:
	if _studio == null:
		return
	_dirty = false
	_builder.wear_made = _actor.avatar.get_meta("wear_made", {}) if live and _actor != null else {}
	_old_fit = not _builder.wear_made.is_empty()
	var t0 := Time.get_ticks_usec()
	var keep_angle: float = _studio.turntable.rotation.y
	if _actor != null:
		_actor.queue_free()
		_actor = null
	var a := Actor.new()
	_studio.turntable.add_child(a)
	a.setup(_builder.build(current), _seated, 77)
	if _seated:
		var rim := PackedFloat32Array()
		for k in 13:
			rim.append(Dims.SEAT_RIM)
		a.set_rim(rim)
		a.set_posture(Settings.posture, true)
		a.set_mood(Settings.mood)
	_builder.wear_made = {}
	a.set_rest_gaze(_studio.camera.global_position + Vector3(0, 0.0, 0))
	if not _seated:
		a.set_mood(_mood_idx)
	_actor = a
	if _hand_up:
		_raise_hand(true, 0.0)
	_studio.turntable.rotation.y = keep_angle
	_build_ms = (Time.get_ticks_usec() - t0) / 1000.0
	_next_build = Time.get_ticks_msec() + int(_build_ms * 0.6) + 60
	_status_update()

func _process(dt: float) -> void:
	if _studio == null or not is_visible_in_tree():
		return
	_center()
	if _dirty and Time.get_ticks_msec() >= _next_build:
		_rebuild_actor(_live)
	elif _old_fit and not _dirty and Time.get_ticks_msec() >= _still_at:
		_rebuild_actor()
	if _frame == 2:
		_read_eye_height()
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
	_left.offset_left = 14
	_left.offset_top = 14
	_left.offset_bottom = -14
	_left.custom_minimum_size.x = 470      # zelfde breedte in elke sectie
	_left.offset_right = 484
	_left.add_theme_stylebox_override("panel", UiTheme.box(Color(UiTheme.PANEL, 0.92), UiTheme.GOLD_DIM, 1, 10, 14))
	add_child(_left)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	_left.add_child(v)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	v.add_child(tabs)
	var b1 := Button.new()
	b1.text = tr("Characters")
	b1.toggle_mode = true
	b1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b1.pressed.connect(func(): _set_mode(MODE_PRESETS))
	tabs.add_child(b1)
	var b2 := Button.new()
	b2.text = tr("Character Creator")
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
	_status = UiTheme.label("", 16, UiTheme.GOLD_SOFT)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_build_need())
	v.add_child(_status)
	_edit_bar = HBoxContainer.new()
	_edit_bar.add_theme_constant_override("separation", 8)
	v.add_child(_edit_bar)
	for q in [["undo", tr("Undo"), _undo_last], ["reset", tr("Reset"), _reset], ["random", tr("Random"), _randomize]]:
		var eb := Button.new()
		eb.text = q[1]
		eb.focus_mode = Control.FOCUS_NONE
		eb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		eb.pressed.connect(q[2])
		CreatorPanel.slim(eb, 16)
		_edit_bar.add_child(eb)
		_controls[q[0]] = eb
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 8)
	v.add_child(bar)
	var bk := Button.new()
	bk.text = tr("Back")
	bk.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bk.pressed.connect(func(): back.emit())
	bar.add_child(bk)
	var bs := Button.new()
	bs.text = tr("Save")
	bs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bs.pressed.connect(_save)
	bar.add_child(bs)
	_controls["save"] = bs
	# stemming/emote-voorbeeld rechts (alleen weergave)
	var mood_box := PanelContainer.new()
	_mood_box = mood_box
	mood_box.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	mood_box.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	mood_box.grow_vertical = Control.GROW_DIRECTION_BOTH
	mood_box.offset_right = -14
	mood_box.add_theme_stylebox_override("panel", UiTheme.box(Color(UiTheme.PANEL, 0.86), Color(UiTheme.GOLD_DIM, 0.85), 1, 8, 10))
	add_child(mood_box)
	var mh := VBoxContainer.new()
	mh.add_theme_constant_override("separation", 5)
	mood_box.add_child(mh)
	mh.add_child(UiTheme.label(tr("Mood"), 15, UiTheme.GOLD_SOFT))
	for m in Social.MOOD_COUNT:
		var mb := Button.new()
		mb.text = Social.mood_names()[m]
		mb.focus_mode = Control.FOCUS_NONE
		CreatorPanel.slim(mb, 15, 8)
		var mi: int = m
		mb.pressed.connect(func(): _pick_mood(mi))
		mh.add_child(mb)
	# zithouding (review VT-121/125/130): drie duidelijke silhouetten, apart van stemming en emote
	mh.add_child(UiTheme.label(tr("How are you sitting?"), 15, UiTheme.GOLD_SOFT))
	for pid in Posture.IDS:
		var pb := Button.new()
		pb.text = tr(Posture.title(pid))
		pb.toggle_mode = true
		pb.focus_mode = Control.FOCUS_NONE
		CreatorPanel.slim(pb, 15, 8)
		var pi: String = pid
		pb.pressed.connect(func(): _pick_posture(pi))
		mh.add_child(pb)
		_posture_btns[pid] = pb
	var sb := Button.new()
	sb.text = tr("Seated preview")
	sb.toggle_mode = true
	sb.focus_mode = Control.FOCUS_NONE
	sb.pressed.connect(func(): _set_seated_preview(not _seated))
	CreatorPanel.slim(sb, 15, 8)
	mh.add_child(sb)
	_choice_label = UiTheme.label("", 15, UiTheme.CREAM)
	_choice_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_choice_label.custom_minimum_size.x = 200
	mh.add_child(_choice_label)
	_sync_choices()
	mh.add_child(UiTheme.label(tr("Your wheel"), 15, UiTheme.GOLD_SOFT))
	_moves_box = GridContainer.new()
	_moves_box.columns = 2
	_moves_box.add_theme_constant_override("h_separation", 4)
	_moves_box.add_theme_constant_override("v_separation", 4)
	_moves_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mh.add_child(_moves_box)
	_fill_moves()

var _moves_box: GridContainer
var _moves_of: Array = []

## Wat er op het emotewiel van de speler staat, om te proberen. Trucs op het vilt niet: hier is geen tafel.
func _fill_moves() -> void:
	var ids: Array = Profile.current().loadout().filter(func(id): return id != "" and not Tricks.ON_FELT.has(_move_key(id)))
	if _moves_box == null or (ids == _moves_of and _moves_box.get_child_count() > 0):
		return
	_moves_of = ids
	for c in _moves_box.get_children():
		_moves_box.remove_child(c)
		c.queue_free()
	for id in ids:
		var b := Button.new()
		b.text = tr(ItemCatalog.by_id(id)["name"])
		b.focus_mode = Control.FOCUS_NONE
		CreatorPanel.slim(b, 15, 6)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.x = 0
		b.clip_text = true
		b.pressed.connect(func():
			if _actor != null:
				_actor.set_meta(SocialEmotes.AT, _studio.camera.global_position)      # wijzen en proosten naar de kijker
				_actor.play_emote(Social.emote_index(_move_key(id)), maxi(2, Profile.current().mastery(id))))      # 2: staand geen gevallen fiche
		_moves_box.add_child(b)

static func _move_key(id: String) -> String:
	return ItemCatalog.by_id(id).get("data", {}).get("emote", "")

func _set_mode(m: int) -> void:
	mode = m
	_presets_box.visible = (m == MODE_PRESETS)
	_creator_box.visible = (m == MODE_CREATOR)
	if _edit_bar != null:
		_edit_bar.visible = (m == MODE_CREATOR)
	if _panel != null and m == MODE_CREATOR and current.has_face():
		_face_view()
	_controls["tab_presets"].button_pressed = (m == MODE_PRESETS)
	_controls["tab_creator"].button_pressed = (m == MODE_CREATOR)
	_status_update()

func _status_update() -> void:
	if _status == null:
		return
	var dirty: bool = current.key() != saved_key
	if _controls.has("undo"):
		_controls["undo"].disabled = _undo.is_empty()
		_controls["reset"].disabled = not dirty
	_need_update()
	_status.text = "%s%s" % [current.name, tr("  (unsaved)") if dirty else tr("  (saved)")]

func _save() -> void:
	if not _missing().is_empty():
		_flash_need()
		return
	AvatarStore.save(current)
	AvatarStore.override = null
	saved_key = current.key()
	_status_update()
	GameLog.info("personage opgeslagen: %s" % current.name)

## Het personage zoals het bewaard is.
func saved_look():
	return AvatarStore.load_current()

# ------------------------------------------------------------------ wat nog niet van de speler is

## Gepaste items (id's) die de speler niet heeft. Alleen als deze lijst leeg is, kan het personage bewaard worden.
func _missing() -> Array:
	var p = Profile.current()
	return ItemCatalog.worn(current).filter(func(id): return not p.owns(id))

func _build_need() -> Control:
	_need = PanelContainer.new()
	_need.add_theme_stylebox_override("panel", UiTheme.box(Color(UiTheme.DANGER, 0.35), UiTheme.GOLD, 1, 8, 8))
	_need.visible = false
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	_need.add_child(v)
	_need_text = UiTheme.label("", 15)
	_need_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_need_text)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	v.add_child(row)
	for q in [[tr("Take it off"), take_off], [tr("To the store"), func(): store_requested.emit(_missing()[0])]]:
		var b := Button.new()
		b.text = q[0]
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		CreatorPanel.slim(b, 15)
		b.pressed.connect(q[1])
		row.add_child(b)
	_controls["to_store"] = row.get_child(1)
	return _need

func _need_update() -> void:
	if _need == null:
		return
	var l := _missing()
	_need.visible = not l.is_empty()
	_controls["to_store"].visible = not store_requested.get_connections().is_empty()
	if l.is_empty():
		return
	var names := []
	var sum := 0
	for id in l:
		var it: Dictionary = ItemCatalog.by_id(id)
		names.append("%s (%s)" % [tr(it["name"]), ChipStack.format_amount(int(it["price"]))])
		sum += int(it["price"])
	_need_text.text = tr("Not yours yet: %s. Buy it in the store or take it off before you save.") % ", ".join(names) \
		+ "\n" + tr("Needed: %s Laurels. You have %s.") % [ChipStack.format_amount(sum), ChipStack.format_amount(Profile.current().balance())]

func _flash_need() -> void:
	_need_update()
	var t := create_tween()
	for k in 2:
		t.tween_property(_need, "modulate", Color(1.7, 1.5, 1.2), 0.1)
		t.tween_property(_need, "modulate", Color.WHITE, 0.25)

## Doet af wat niet van de speler is.
func take_off() -> void:
	_push_undo()
	keep_owned(current)
	var p = Profile.current()
	for slot in ItemCatalog.SLOTS:
		var id: String = ItemCatalog.by_n(current.extra(slot)).get("id", "")
		if id != "" and not p.owns(id):
			current.set_extra(slot, 0)
	_sync_controls()
	_rebuild_actor()

## Kleding en stof die niet van de speler zijn, vervangen door iets dat hij heeft.
func keep_owned(look) -> void:
	if not look.has_face():
		return
	var p = Profile.current()
	var f: Dictionary = CreatorCatalog.unpack(look.face)
	for id in ItemCatalog.worn(look):
		if p.owns(id):
			continue
		var kind: String = ItemCatalog.by_id(id)["kind"]
		if kind == "outfit":
			f["outfit"] = 0
			var list: Array = CreatorCatalog.OUTFITS[CreatorCatalog.frame_of(look.face)]
			for i in list.size():
				var it: Dictionary = ItemCatalog.find_data("outfit", "outfit", list[i]["id"])
				if not it.is_empty() and p.owns(it["id"]):
					f["outfit"] = i + 1
					break
		elif kind == "pattern":
			f["pattern"] = 0
	look.face = CreatorCatalog.pack(f)

## Kleding en stof op de gok uit alles wat van de speler is (Random). De kleur blijft zoals hij was.
func random_outfit(look, rng: RandomNumberGenerator) -> void:
	if not look.has_face():
		return
	var p = Profile.current()
	var fr: String = CreatorCatalog.frame_of(look.face)
	var f: Dictionary = CreatorCatalog.unpack(look.face)
	var own: Array = range(CreatorCatalog.OUTFITS[fr].size()).filter(func(i):
		return p.owns(ItemCatalog.find_data("outfit", "outfit", CreatorCatalog.OUTFITS[fr][i]["id"]).get("id", "")))
	f["outfit"] = own[rng.randi() % own.size()] + 1 if not own.is_empty() else 0
	var pats: Array = range(1, CreatorCatalog.PATTERNS.size()).filter(func(i):
		return p.owns(ItemCatalog.find_data("pattern", "pattern", i).get("id", "")))
	f["pattern"] = pats[rng.randi() % pats.size()] if not pats.is_empty() and rng.randf() < 0.5 else 0
	f["accent_color"] = 0
	look.face = CreatorCatalog.pack(f)

## Hooguit een paar accessoires, en alleen wat van de speler is.
func random_extras(look, rng: RandomNumberGenerator) -> void:
	var p = Profile.current()
	for slot in ItemCatalog.SLOTS:
		var own: Array = ItemCatalog.slot_items(slot, look.frame).filter(func(it): return p.owns(it["id"]))
		look.set_extra(slot, own[rng.randi() % own.size()]["n"] if not own.is_empty() and rng.randf() < 0.22 else 0)

# ------------------------------------------------------------------ presets

func _build_presets() -> Control:
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(v)
	v.add_theme_constant_override("separation", 10)
	v.add_child(UiTheme.label(tr("Choose a character. You can customize it afterwards."), 15, UiTheme.GOLD_SOFT))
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
	ed.text = tr("Customize This Character")
	ed.pressed.connect(func(): _set_mode(MODE_CREATOR))
	v.add_child(ed)
	return sc

func _pick_preset(i: int) -> void:
	var presets := AvatarAppearance.presets()
	_push_undo()
	current = presets[i]
	for k in _preset_buttons.size():
		_preset_buttons[k].button_pressed = (k == i)
	_sync_controls()
	_rebuild_actor()

const PORTRAIT := Vector2i(460, 184)

## Kleine portretten van de presets (eenmalig, offscreen gerenderd).
func _render_portraits_once() -> void:
	if not _portraits.is_empty() or DisplayServer.get_name() == "headless":
		return
	var presets := AvatarAppearance.presets()
	var vp := SubViewport.new()
	vp.own_world_3d = true
	vp.size = PORTRAIT
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var st := Studio.new()
	vp.add_child(st)
	st.build(true)
	st.camera.fov = 24.0
	if _panel != null:
		await _render_faces(vp, st)
	st.camera.fov = 10.5
	for i in presets.size():
		var a := Actor.new()
		st.turntable.add_child(a)
		a.setup(_builder.build(presets[i]), false, 11)
		var rig = Builder.rig_of(a.avatar)
		var y: float = rig.eyes[0].global_position.y if rig != null and not rig.eyes.is_empty() else 1.6
		st.camera.position = Vector3(0, y, -2.5)           # hoofd en schouders: op een kleine knop telt het gezicht
		st.camera.look_at(Vector3(0, y - 0.05, 0), Vector3.UP)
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

## Portretten van de basisgezichten voor het creatorpaneel, een per paar frames zodat het scherm blijft reageren.
func _render_faces(vp: SubViewport, st: Node3D) -> void:
	vp.size = Vector2i(150, 150)
	for i in CreatorCatalog.FACES.size():
		var look = AvatarAppearance.new()
		look.face = CreatorCatalog.default_face(i)
		_dress(look, CreatorCatalog.FACES[i]["frame"])
		var a := Actor.new()
		st.turntable.add_child(a)
		a.setup(_builder.build(look), false, 11)
		await get_tree().process_frame
		var rig = Builder.rig_of(a.avatar)
		var y: float = rig.eyes[0].global_position.y
		st.camera.position = Vector3(0, y + 0.02, -0.72)
		st.camera.look_at(Vector3(0, y + 0.01, 0), Vector3.UP)
		a.set_rest_gaze(st.camera.global_position)
		for k in 6:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var tex := ImageTexture.create_from_image(vp.get_texture().get_image())
		for side in _panel.face_buttons:
			_panel.face_buttons[side][i].icon = tex
		a.queue_free()
	vp.size = PORTRAIT

# ------------------------------------------------------------------ creator

func _build_creator() -> Control:
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var pad := MarginContainer.new()            # ruimte voor de schuifbalk
	pad.add_theme_constant_override("margin_right", 10)
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(pad)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	pad.add_child(v)
	# naam
	var nr := HBoxContainer.new()
	nr.add_theme_constant_override("separation", 10)
	v.add_child(nr)
	nr.add_child(_cap(tr("Name")))
	_name_edit = LineEdit.new()
	_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_edit.add_theme_font_size_override("font_size", 17)
	_name_edit.max_length = AvatarAppearance.MAX_NAME
	_name_edit.text_changed.connect(func(t):
		current.name = AvatarAppearance.clean_name(t)
		_status_update())
	nr.add_child(_name_edit)
	_controls["name"] = _name_edit
	# basispersonage: de realistische mensen (Rocketbox); kleding en gezicht horen bij het model
	if Builder.creator_available():
		_panel = CreatorPanel.new()
		v.add_child(_panel)
		_panel.build(self)
		_panel.edit_begin.connect(_push_undo)
		_panel.edited.connect(_on_face_edited)
		_panel.section_changed.connect(_on_section)
		_panel.look_at_part.connect(_look_at_part)
		_panel.item_picked.connect(_on_item)
		v = _panel.outfit_box
	var mcap := _cap(tr("Character") if _panel == null else tr("Outfit"))
	v.add_child(mcap)
	var hint := UiTheme.label(tr("Pick a base character. Face, hair and clothing come with the model.") if _panel == null else tr("Body and clothing. Without your own face you get this character as is."), 15, UiTheme.GOLD_SOFT)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(hint)
	var nav := HBoxContainer.new()
	nav.add_theme_constant_override("separation", 6)
	v.add_child(nav)
	var prev := Button.new()
	prev.text = "<"
	prev.focus_mode = Control.FOCUS_NONE
	prev.pressed.connect(func(): _step_model(-1))
	nav.add_child(prev)
	var o := OptionButton.new()
	o.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	o.fit_to_longest_item = false
	for i in Catalog.count():
		o.add_item(_model_label(i), i)
	o.item_selected.connect(func(k): _set_model(o.get_item_id(k)))
	nav.add_child(o)
	_controls["model"] = o
	var nxt := Button.new()
	nxt.text = ">"
	nxt.focus_mode = Control.FOCUS_NONE
	nxt.pressed.connect(func(): _step_model(1))
	nav.add_child(nxt)
	var desc := UiTheme.label("", 15)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(desc)
	_controls["model_desc"] = desc
	if _panel != null:
		_panel.classic = [mcap, hint, nav, desc]
	if _panel == null:
		_goods = ItemGrid.new()
		_goods.setup(ItemCatalog.SLOTS, tr("None"))
		_goods.picked.connect(_on_item)
		v.add_child(_goods)
	else:
		v = _panel.body_box
	# stem: automatisch, een TTS-stem, of zelf ingesproken
	v.add_child(_cap(tr("Voice")))
	_voice_panel = VoicePanel.new()
	v.add_child(_voice_panel)
	_voice_panel.changed.connect(_status_update)
	return sc

# ------------------------------------------------------------------ eigen gezicht, Undo, Reset, Random

const UNDO_MAX := 60
var _edit_bar: HBoxContainer

func _push_undo() -> void:
	var d: Dictionary = current.to_dict()
	if not _undo.is_empty() and _undo.back() == d:
		return
	_undo.append(d)
	if _undo.size() > UNDO_MAX:
		_undo.pop_front()

func _undo_last() -> void:
	while not _undo.is_empty():
		var d: Dictionary = _undo.pop_back()
		if d != current.to_dict():
			_show(AvatarAppearance.from_dict(d))
			return
	_status_update()

## Terug naar het opgeslagen personage (zelf ook ongedaan te maken).
func _reset() -> void:
	_push_undo()
	_show(AvatarStore.load_current().duplicate_app())

func _randomize() -> void:
	_push_undo()
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var look = AvatarAppearance.random_look(rng, current.name)
	if _panel != null and (current.has_face() or not current.is_realistic()):
		look.face = CreatorCatalog.random_face(rng)
		_dress(look, CreatorCatalog.frame_of(look.face))
		random_outfit(look, rng)
	random_extras(look, rng)
	look.voice = current.voice if look.frame == current.frame else ""
	_show(look)

func _show(look) -> void:
	current = look
	_sync_controls()
	_rebuild_actor()

const STILL := 300                # ms zonder verandering: de schuif staat stil
var _live := false
var _old_fit := false             # de accessoires zitten nog naar de vorige stand van de schuif
var _still_at := 0

func _on_face_edited(live: bool) -> void:
	_dirty = true
	_live = live
	_still_at = Time.get_ticks_msec() + STILL
	if not live:
		_next_build = 0
		_sync_controls()

## Accessoire gepast of afgedaan.
func _on_item(slot: String, it: Dictionary) -> void:
	_push_undo()
	current.set_extra(slot, it.get("n", 0))
	_sync_controls()
	_rebuild_actor()
	if slot != "card_guard":                  # ligt op tafel, hier niet te zien
		_look_at_part(PART_OF.get(slot, "hand"), "R" if slot in RIGHT_HAND else "L")

## Waar je een accessoire ziet; wat hier niet staat zit aan de hand.
const PART_OF := {"glasses": "face", "hat": "face", "earrings": "face", "necklace": "bust", "brooch": "bust"}

## Camera bij de sectie: gezicht van dichtbij en stil, kleding als buste, lichaam helemaal.
func _on_section(id: String) -> void:
	if _creator_box is ScrollContainer:
		_creator_box.scroll_vertical = 0
	if mode != MODE_CREATOR or (not current.has_face() and id != "accessories"):
		return
	_look_at_part({"body": "full", "outfit": "bust"}.get(id, "face"))

func _look_at_part(part: String, side := "L") -> void:
	var to: int = {"full": 0, "bust": 1, "face": 2, "hand": 3}[part]
	if to == 2 and _panel == null:
		to = 1
	var other: bool = to == 3 and side != _hand_side
	if to == 3:
		_hand_side = side
	if to >= 2 and to == _frame and not other:
		return
	if to == 0 or to == 1:
		_set_frame(to)
		if not _auto_spin:
			_turn_to(0.25)
		return
	_auto_spin = false
	_turn_to(0.3 if to == 2 else HAND_ANGLE * _hand_sign())
	if other and to == _frame:
		_apply_frame(true)
		_raise_hand(true)
	_set_frame(to)

func _face_view() -> void:
	_look_at_part("face")

func _turn_to(a: float) -> void:
	if _turn != null:
		_turn.kill()
	_turn = create_tween().set_trans(Tween.TRANS_CUBIC)
	_turn.tween_method(func(x: float):
		_angle = x
		_studio.turntable.rotation.y = x, wrapf(_angle, -PI, PI), a, 0.5)

var _turn: Tween

## Zorgt dat het lichaam bij het gekozen gezicht past (man/vrouw); de speler kan daarna elk lichaam kiezen.
func fit_outfit(frame: String) -> void:
	if current.frame != frame:
		_dress(current, frame)
		current.voice = ""
		for slot in ItemCatalog.SLOTS:           # wat alleen het andere geslacht past, gaat af
			if not ItemCatalog.by_n(current.extra(slot)).get("fit", "") in ["", frame]:
				current.set_extra(slot, 0)

## Eerste lichaam met een hoge kraag voor dit geslacht: daar sluit de hals het mooist aan.
static func _dress(look, frame: String) -> void:
	var m: int = look.model
	if Catalog.entry(m).get("frame", "") != frame:
		m = Catalog.index_of("bf02" if frame == "f" else "bm01")
	var d: Dictionary = AvatarAppearance.preset_for_model(m).to_dict()
	for k in ["name", "voice", "accessories", "extras"]:
		d[k] = look.to_dict()[k]
	d["face"] = look.face
	look.apply_dict(d)

func _model_label(i: int) -> String:
	var p = AvatarAppearance.preset_for_model(i)
	var e: Dictionary = Catalog.entry(i)
	return "%s (%s)" % [p.name if p != null else e["id"], tr("female") if e["frame"] == "f" else tr("male")]

func _step_model(dirn: int) -> void:
	var m: int = current.model if current.model >= 0 else 0
	_set_model(posmod(m + dirn, Catalog.count()))

## Ander basispersonage: neem ook de bijbehorende fallback-velden van de preset over (naam en accessoires blijven).
func _set_model(m: int) -> void:
	_push_undo()
	var p = AvatarAppearance.preset_for_model(m)
	var d: Dictionary = p.to_dict() if p != null else current.to_dict()
	d["name"] = current.name
	d["model"] = m
	d["voice"] = current.voice
	d["face"] = current.face
	var acc: Array = []
	for a in current.accessories:
		if AvatarAppearance.REAL_ACCESSORIES.has(a):
			acc.append(a)
	d["accessories"] = acc
	d["extras"] = current.extras
	current = AvatarAppearance.from_dict(d)
	_sync_controls()
	_rebuild_actor()

func _cap(t: String) -> Label:
	var l := UiTheme.label(t, 15, UiTheme.GOLD)
	return l

## Zet de bedieningselementen gelijk met `current`.
func _sync_controls() -> void:
	if _name_edit == null:
		return
	_name_edit.text = current.name
	var o: OptionButton = _controls["model"]
	var m: int = current.model
	o.select(o.get_item_index(m) if m >= 0 else -1)
	var e: Dictionary = Catalog.entry(m)
	var desc: Label = _controls["model_desc"]
	var dtext: String = e.get("desc", "")
	desc.text = TranslationServer.translate(dtext) if dtext != "" else tr("Procedural character (legacy style)")
	if _goods != null:                      # heeft het model zelf al een bril, dan geen tweede
		var worn := {}
		for slot in ItemCatalog.SLOTS:
			worn[slot] = ItemCatalog.by_n(current.extra(slot)).get("id", "")
		_goods.blocked = {"glasses": true} if e.get("glasses", false) else {}
		_goods.sync(current.frame, worn)
	var pk := -1
	var presets := AvatarAppearance.presets()
	for i in presets.size():
		if presets[i].key() == current.key():
			pk = i
	for k in _preset_buttons.size():
		_preset_buttons[k].set_pressed_no_signal(k == pk)
	if _panel != null:
		_panel.sync()
	if _voice_panel != null:
		_voice_panel.set_look(current)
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
