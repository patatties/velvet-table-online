extends CanvasLayer
## Eigen UI bovenop de 3D-scène: pot, beurt, actielog, knoppen, inzet-slider, timer, winst-melding en
## (optioneel) een kleine weergave van de eigen kaarten.

const UiTheme = preload("ui_theme.gd")
const ChipStack = preload("chip_stack.gd")
const CardArt = preload("card_art.gd")
const Settings = preload("settings.gd")
const Mats = preload("materials.gd")
const AvatarSocial = preload("res://game/avatar/avatar_social.gd")

signal menu_requested
signal restart_requested
signal camera_requested
signal mood_requested(mood: int)
signal emote_requested(emote: int)

var ctrl
var view                       # TableView (voor handnamen bij de showdown); mag null zijn
var root: Control
var pot_label: Label
var street_label: Label
var turn_label: Label
var stack_label: Label
var log_box: RichTextLabel
var timer_bar: ProgressBar
var btn_fold: Button
var btn_call: Button
var btn_raise: Button
var btn_allin: Button
var slider: HSlider
var amount_label: Label
var amount_caption: Label
var presets: Array = []
var action_panel: Control
var end_panel: PanelContainer
var end_label: Label
var emote_panel: PanelContainer
var banner: PanelContainer
var banner_title: Label
var banner_sub: Label
var _banner_tw: Tween
var preview: HBoxContainer
var _preview_cards: Array = []
var _deadline_ms := 0
var _timer_total := 1.0
var _human_turn := false
var _lg: Dictionary = {}
var _shown: Dictionary = {}

func setup(controller) -> void:
	ctrl = controller
	layer = 10
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.theme = UiTheme.make()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_build_top()
	_build_log()
	_build_actions()
	_build_end_panel()
	_build_emote_menu()
	_build_banner()
	_build_preview()
	if ctrl.get("is_network") == true:
		_build_chat()
	ctrl.hand_started.connect(_on_hand_started)
	ctrl.action_taken.connect(func(_s, _e): _update_pot())
	ctrl.bets_swept.connect(_update_pot)
	ctrl.board_dealt.connect(_on_board)
	ctrl.turn_started.connect(_on_turn_started)
	ctrl.turn_ended.connect(_on_turn_ended)
	ctrl.showdown.connect(func(h): _shown = h)
	ctrl.hand_finished.connect(_on_hand_finished)
	ctrl.log_line.connect(_on_log)
	ctrl.invalid_action.connect(func(m): _on_log("! " + m))
	ctrl.session_finished.connect(_on_session_finished)
	_set_buttons_enabled(false)

func _panel_style() -> StyleBoxFlat:
	return UiTheme.glow_box(Color(0.05, 0.038, 0.042, 0.84), Color(UiTheme.GOLD_DIM, 0.8), Color(0, 0, 0, 0.4), 10, 1, 9, 12)

func _build_top() -> void:
	# compact potpaneel linksboven
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	panel.position = Vector2(14, 12)
	panel.add_theme_stylebox_override("panel", _panel_style())
	root.add_child(panel)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	panel.add_child(h)
	var potv := VBoxContainer.new()
	potv.add_theme_constant_override("separation", -6)
	h.add_child(potv)
	var cap := UiTheme.label(tr("POT"), 11, UiTheme.GOLD_DIM)
	cap.add_theme_font_override("font", Mats.ui(500))
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	potv.add_child(cap)
	pot_label = UiTheme.heading("0", 32, UiTheme.GOLD, 700)
	pot_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pot_label.custom_minimum_size.x = 86
	potv.add_child(pot_label)
	var sep := VSeparator.new()
	h.add_child(sep)
	var infov := VBoxContainer.new()
	infov.add_theme_constant_override("separation", -2)
	h.add_child(infov)
	street_label = UiTheme.heading("", 19, UiTheme.CREAM, 600)
	infov.add_child(street_label)
	turn_label = UiTheme.label("", 14, Color(UiTheme.CREAM, 0.85))
	turn_label.custom_minimum_size.x = 190
	infov.add_child(turn_label)
	# knoppen rechtsboven
	var box := HBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	box.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	box.position = Vector2(-16, 14)
	box.add_theme_constant_override("separation", 8)
	root.add_child(box)
	var cam := _small_button(tr("Camera"), tr("Switch between seat view and overview (Tab)"))
	cam.pressed.connect(func(): camera_requested.emit())
	box.add_child(cam)
	var emo := _small_button(tr("Gestures"), tr("Moods and emotes (E)"))
	emo.pressed.connect(func(): emote_panel.visible = not emote_panel.visible)
	box.add_child(emo)
	var menu := _small_button(tr("Menu"), tr("Back to the main menu (Esc)"))
	menu.pressed.connect(func(): menu_requested.emit())
	box.add_child(menu)

func _small_button(text: String, tip: String) -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 16)
	b.custom_minimum_size = Vector2(0, 36)
	return b

func _build_log() -> void:
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	panel.position = Vector2(16, -16)
	panel.custom_minimum_size = Vector2(300, 150)
	panel.add_theme_stylebox_override("panel", UiTheme.glow_box(Color(0.05, 0.038, 0.042, 0.66), Color(UiTheme.GOLD_DIM, 0.45), Color(0, 0, 0, 0.3), 8, 1, 9, 12))
	root.add_child(panel)
	log_box = RichTextLabel.new()
	log_box.scroll_following = true
	log_box.bbcode_enabled = false
	log_box.add_theme_font_size_override("normal_font_size", 13)
	log_box.add_theme_color_override("default_color", Color(UiTheme.CREAM, 0.85))
	log_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(log_box)

func _build_actions() -> void:
	action_panel = PanelContainer.new()
	action_panel.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	action_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	action_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	action_panel.position = Vector2(-16, -16)
	action_panel.add_theme_stylebox_override("panel", _panel_style())
	root.add_child(action_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	action_panel.add_child(v)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	v.add_child(top)
	var sc := UiTheme.label(tr("YOUR STACK"), 11, UiTheme.GOLD_DIM)
	sc.add_theme_font_override("font", Mats.ui(500))
	sc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(sc)
	stack_label = UiTheme.heading("-", 22, UiTheme.GOLD, 700)
	stack_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(stack_label)
	timer_bar = ProgressBar.new()
	timer_bar.custom_minimum_size = Vector2(200, 6)
	timer_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	timer_bar.show_percentage = false
	timer_bar.max_value = 1.0
	timer_bar.value = 0.0
	timer_bar.tooltip_text = tr("Time to act")
	top.add_child(timer_bar)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(row)
	btn_fold = _action_button(tr("Fold"), tr("Fold and discard your cards (F)"), row, _on_fold)
	btn_call = _action_button(tr("Check"), tr("Check, or call the current bet (C)"), row, _on_call)
	btn_raise = _action_button(tr("Raise"), tr("Bet or raise to the amount shown (R)"), row, _on_raise)
	btn_allin = _action_button(tr("All-in"), tr("Put all your chips in (A)"), row, _on_allin)
	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 8)
	v.add_child(row2)
	slider = HSlider.new()
	slider.custom_minimum_size = Vector2(220, 28)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.step = 1
	slider.focus_mode = Control.FOCUS_NONE
	slider.tooltip_text = tr("Choose your bet (the mouse wheel works too)")
	slider.value_changed.connect(func(_v): _update_amount_label())
	row2.add_child(slider)
	var amt := VBoxContainer.new()
	amt.add_theme_constant_override("separation", -6)
	amt.custom_minimum_size.x = 96
	row2.add_child(amt)
	amount_caption = UiTheme.label(tr("BET"), 10, UiTheme.GOLD_DIM)
	amount_caption.add_theme_font_override("font", Mats.ui(500))
	amount_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	amt.add_child(amount_caption)
	amount_label = UiTheme.heading("-", 26, UiTheme.GOLD_BRIGHT, 700)
	amount_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	amt.add_child(amount_label)
	for p in [[tr("½ pot"), 0.5, tr("Bet half the pot")], [tr("Pot"), 1.0, tr("Bet the pot")], [tr("Max"), -1.0, tr("Bet the maximum")]]:
		var b := Button.new()
		b.text = p[0]
		b.tooltip_text = p[2]
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 15)
		var frac: float = p[1]
		b.pressed.connect(func(): _preset(frac))
		row2.add_child(b)
		presets.append(b)

func _action_button(text: String, tip: String, parent: Control, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.custom_minimum_size = Vector2(132, 46)
	b.add_theme_font_size_override("font_size", 19)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(cb)
	parent.add_child(b)
	return b

func _build_end_panel() -> void:
	end_panel = PanelContainer.new()
	end_panel.set_anchors_preset(Control.PRESET_CENTER)
	end_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	end_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	end_panel.visible = false
	root.add_child(end_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	end_panel.add_child(v)
	end_label = UiTheme.heading("", 34, UiTheme.GOLD)
	end_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(end_label)
	var b1 := Button.new()
	b1.text = tr("New Session")
	b1.visible = ctrl.get("is_network") != true      # netwerk: alleen de host start een nieuwe tafel
	b1.pressed.connect(func(): restart_requested.emit())
	v.add_child(b1)
	var b2 := Button.new()
	b2.text = tr("Main Menu")
	b2.pressed.connect(func(): menu_requested.emit())
	v.add_child(b2)

## Emote-menu (toets E): stemming kiezen of een emote afspelen. Het personage reageert aan tafel; in LAN zien anderen het ook.
func _build_emote_menu() -> void:
	emote_panel = PanelContainer.new()
	emote_panel.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	emote_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	emote_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	emote_panel.position = Vector2(-14, 0)
	emote_panel.add_theme_stylebox_override("panel", _panel_style())
	emote_panel.visible = false
	root.add_child(emote_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	emote_panel.add_child(v)
	v.add_child(UiTheme.heading(tr("Mood"), 18, UiTheme.GOLD))
	for m in AvatarSocial.MOOD_COUNT:
		var b := Button.new()
		b.text = "%d   %s" % [m + 1, AvatarSocial.mood_names()[m]]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(210, 32)
		b.add_theme_font_size_override("font_size", 16)
		var mm: int = m
		b.pressed.connect(func(): mood_requested.emit(mm))
		v.add_child(b)
	v.add_child(UiTheme.heading(tr("Emotes"), 18, UiTheme.GOLD))
	var keys := ["6", "7", "8", "9", "0"]
	for e in AvatarSocial.EMOTE_COUNT:
		var b2 := Button.new()
		b2.text = "%s   %s" % [keys[e], AvatarSocial.emote_names()[e]]
		b2.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b2.focus_mode = Control.FOCUS_NONE
		b2.custom_minimum_size = Vector2(210, 32)
		b2.add_theme_font_size_override("font_size", 16)
		var ee: int = e
		b2.pressed.connect(func(): emote_requested.emit(ee))
		v.add_child(b2)
	var hint := UiTheme.label(tr("E: close menu"), 12, UiTheme.GOLD_DIM)
	v.add_child(hint)

## Winst-melding bovenin het midden: naam en bedrag (serif), handnaam eronder.
func _build_banner() -> void:
	banner = PanelContainer.new()
	banner.position = Vector2(0, 18)
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner.theme = root.theme
	var sb := UiTheme.glow_box(Color(0.045, 0.032, 0.036, 0.88), UiTheme.GOLD, Color(1.0, 0.78, 0.35, 0.18), 16, 1, 10, 22)
	sb.content_margin_top = 8
	sb.content_margin_bottom = 10
	banner.add_theme_stylebox_override("panel", sb)
	add_child(banner)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", -2)
	banner.add_child(v)
	banner_title = UiTheme.heading("", 30, UiTheme.GOLD_BRIGHT, 700)
	banner_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(banner_title)
	banner_sub = UiTheme.label("", 15, UiTheme.CREAM)
	banner_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(banner_sub)
	banner.visible = false

func show_banner(title: String, sub: String, secs := 3.0) -> void:
	banner_title.text = title
	banner_sub.text = sub
	banner_sub.visible = sub != ""
	banner.visible = true
	banner.reset_size()
	banner.size = banner.get_combined_minimum_size()
	banner.position.x = round((root.get_viewport_rect().size.x - banner.size.x) * 0.5)
	banner.modulate.a = 0.0
	banner.position.y = 6
	if _banner_tw != null:
		_banner_tw.kill()
	var speed := 1.0 / Settings.anim_factor()
	_banner_tw = create_tween()
	_banner_tw.tween_property(banner, "modulate:a", 1.0, 0.35 / speed).set_trans(Tween.TRANS_SINE)
	_banner_tw.parallel().tween_property(banner, "position:y", 18.0, 0.45 / speed).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_banner_tw.tween_interval(secs / speed)
	_banner_tw.tween_property(banner, "modulate:a", 0.0, 0.6 / speed)
	_banner_tw.tween_callback(func(): banner.visible = false)

## Kleine weergave van de eigen kaarten (instelling "Eigen kaarten ook in de HUD").
func _build_preview() -> void:
	preview = HBoxContainer.new()
	preview.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	preview.grow_horizontal = Control.GROW_DIRECTION_BOTH
	preview.grow_vertical = Control.GROW_DIRECTION_BEGIN
	preview.position = Vector2(-62, -112)
	preview.add_theme_constant_override("separation", 6)
	preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(preview)
	for k in 2:
		var tr := TextureRect.new()
		tr.custom_minimum_size = Vector2(58, 81)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		preview.add_child(tr)
		_preview_cards.append(tr)
	preview.visible = false

func _set_preview(cards: Array) -> void:
	var atlas = CardArt.material().get_shader_parameter("atlas")
	if not Settings.card_preview or atlas == null or cards.size() < 2 or cards[0] < 0:
		preview.visible = false
		return
	for k in 2:
		var at := AtlasTexture.new()
		at.atlas = atlas
		var cell := CardArt.cell_for(cards[k])
		at.region = Rect2(cell.x * CardArt.CW, cell.y * CardArt.CH, CardArt.CW, CardArt.CH)
		_preview_cards[k].texture = at
	preview.visible = true
	preview.modulate.a = 0.0
	create_tween().tween_property(preview, "modulate:a", 1.0, 0.4)

# ------------------------------------------------------------------ gedrag

func _process(_dt: float) -> void:
	if _human_turn:
		var left := maxf(0.0, (_deadline_ms - Time.get_ticks_msec()) / 1000.0)
		timer_bar.value = left / _timer_total
		timer_bar.modulate = Color(1, 0.4, 0.3) if left < 8.0 else Color.WHITE

func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	match event.keycode:
		KEY_TAB: camera_requested.emit()
		KEY_ESCAPE:
			if emote_panel.visible:
				emote_panel.visible = false
			else:
				menu_requested.emit()
		KEY_F: if not btn_fold.disabled: _press(btn_fold, _on_fold)
		KEY_C: if not btn_call.disabled: _press(btn_call, _on_call)
		KEY_R: if not btn_raise.disabled: _press(btn_raise, _on_raise)
		KEY_A: if not btn_allin.disabled: _press(btn_allin, _on_allin)
		KEY_E: emote_panel.visible = not emote_panel.visible
		KEY_1, KEY_2, KEY_3, KEY_4, KEY_5:
			if not emote_panel.visible:
				return
			mood_requested.emit(event.keycode - KEY_1)
		KEY_6, KEY_7, KEY_8, KEY_9:
			if not emote_panel.visible:
				return
			emote_requested.emit(event.keycode - KEY_6)
		KEY_0:
			if not emote_panel.visible:
				return
			emote_requested.emit(4)
		_: return
	get_viewport().set_input_as_handled()

## Sneltoets: dezelfde klik-animatie en hetzelfde geluid als met de muis.
func _press(b: Button, cb: Callable) -> void:
	b.pivot_offset = b.size * 0.5
	var t := b.create_tween()
	t.tween_property(b, "scale", Vector2(0.95, 0.95), 0.05)
	t.tween_property(b, "scale", Vector2.ONE, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var Audio = load("res://game/audio.gd")
	Audio.play("ui_click", -9.0, 0.03)
	cb.call()

func _set_buttons_enabled(on: bool) -> void:
	for b in [btn_fold, btn_call, btn_raise, btn_allin, slider] + presets:
		if b is Button:
			b.disabled = not on
		elif b is Slider:
			b.editable = on
	action_panel.modulate.a = 1.0 if on else 0.86
	if not on:
		timer_bar.value = 0.0
		amount_label.text = "-"

func _update_pot() -> void:
	pot_label.text = ChipStack.format_amount(ctrl.pot_display_total())
	stack_label.text = ChipStack.format_amount(ctrl.disp_stack[0])

func _on_hand_started(hand) -> void:
	street_label.text = tr("Preflop")
	turn_label.text = ""
	_shown = {}
	_update_pot()
	var hs = hand.seats[0] if hand != null and hand.seats.size() > 0 else null
	_set_preview(hs.hole if hs != null and hs.in_hand else [])

func _on_board(phase: int, _cards: Array) -> void:
	street_label.text = ["", tr("Preflop"), tr("Flop"), tr("Turn"), tr("River")][clampi(phase, 0, 4)]
	_update_pot()

func _on_turn_started(seat: int, is_human: bool, seconds: float) -> void:
	turn_label.text = tr("%s to act") % ctrl.seat_name(seat) if not is_human else tr("Your turn")
	if not is_human:
		_human_turn = false
		_set_buttons_enabled(false)
		return
	_human_turn = true
	_timer_total = seconds
	_deadline_ms = Time.get_ticks_msec() + int(seconds * 1000)
	_lg = ctrl.hand.legal_actions(seat)
	_set_buttons_enabled(true)
	btn_fold.disabled = false
	btn_call.text = tr("Check") if _lg["can_check"] else tr("Call %s") % ChipStack.format_amount(_lg["call_amount"])
	btn_call.disabled = not (_lg["can_check"] or _lg["can_call"])
	var can_raise: bool = _lg["can_raise"] and _lg["max_raise_to"] > ctrl.hand.current_bet
	btn_raise.disabled = not can_raise
	btn_allin.disabled = not (_lg["can_raise"] or _lg["can_call"])
	btn_allin.text = tr("All-in")
	btn_allin.tooltip_text = tr("Put all your chips in: %s (A)") % ChipStack.format_amount(_lg["max_raise_to"])
	slider.editable = can_raise
	for b in presets:
		b.disabled = not can_raise
	slider.min_value = _lg["min_raise_to"]
	slider.max_value = maxi(_lg["max_raise_to"], _lg["min_raise_to"])
	slider.value = _lg["min_raise_to"]
	_update_amount_label()

func _on_turn_ended(seat: int) -> void:
	if seat == ctrl.human_seat:
		_human_turn = false
		_set_buttons_enabled(false)

func _update_amount_label() -> void:
	if _human_turn and not _lg.is_empty():
		var v := int(slider.value)
		amount_label.text = ChipStack.format_amount(v)
		var word: String = tr("Bet") if _lg["kind"] == "bet" else tr("Raise")
		btn_raise.text = "%s %s" % [word, ChipStack.format_amount(v)] if v < _lg["max_raise_to"] else tr("%s all-in") % word
		amount_caption.text = tr("BET") if _lg["kind"] == "bet" else tr("RAISE TO")

func _preset(frac: float) -> void:
	if _lg.is_empty():
		return
	if frac < 0.0:
		slider.value = _lg["max_raise_to"]
		return
	var pot: int = ctrl.hand.pot_total()
	var base: int = ctrl.hand.current_bet
	var to := base + int(round(frac * (pot + _lg["call_amount"])))
	slider.value = clampi(to, _lg["min_raise_to"], _lg["max_raise_to"])

func _on_fold() -> void:
	ctrl.submit_human({"action": "fold"})

func _on_call() -> void:
	ctrl.submit_human({"action": "check" if _lg.get("can_check", false) else "call"})

func _on_raise() -> void:
	var to := int(slider.value)
	if to >= _lg["max_raise_to"]:
		ctrl.submit_human({"action": "allin"})
	else:
		ctrl.submit_human({"action": _lg["kind"], "amount": to})

func _on_allin() -> void:
	ctrl.submit_human({"action": "allin"})

func _on_hand_finished(result: Dictionary) -> void:
	_update_pot()
	turn_label.text = ""
	var payouts: Array = result.get("payouts", [])
	var winners: Array = []
	for i in payouts.size():
		if payouts[i] > 0:
			winners.append(i)
	if winners.is_empty():
		return
	var showdown: bool = result.get("showdown", false)
	var texts: Dictionary = view.hand_texts if view != null else {}
	var hand_name: String = texts.get(winners[0], "")
	if winners.size() == 1:
		var w: int = winners[0]
		var who: String = tr("You win") if w == ctrl.human_seat else tr("%s wins") % ctrl.seat_name(w)
		var sub := hand_name if showdown and hand_name != "" else (tr("Everyone folded") if not showdown else "")
		if showdown or w == ctrl.human_seat or payouts[w] >= ctrl.big_blind * 10:
			show_banner("%s %s" % [who, ChipStack.format_amount(payouts[w])], sub)
	else:
		var names: Array = []
		var amounts: Array = []
		for w in winners:
			names.append(tr("you") if w == ctrl.human_seat else ctrl.seat_name(w))
			amounts.append(ChipStack.format_amount(payouts[w]))
		var who2: String = ", ".join(names.slice(0, names.size() - 1)) + tr(" and ") + names[names.size() - 1]
		var same := true
		for a in amounts:
			same = same and a == amounts[0]
		var sub2 := tr("%s get %s each") % [who2, amounts[0]] if same else "%s: %s" % [who2, " / ".join(amounts)]
		if hand_name != "":
			sub2 += "  ·  " + hand_name
		show_banner(tr("Split pot"), sub2[0].to_upper() + sub2.substr(1), 3.6)

func _on_log(text: String) -> void:
	log_box.append_text(text + "\n")

func _on_session_finished(summary: Dictionary) -> void:
	_set_buttons_enabled(false)
	if ctrl.max_hands > 0 and not ctrl.human_controlled:
		return
	match summary.get("reason", ""):
		"winnaar": end_label.text = tr("You won all the chips!")
		"uitgeschakeld": end_label.text = tr("You have been eliminated")
		"gesloten": end_label.text = summary.get("message", tr("The table has stopped."))
		_: end_label.text = tr("Session over")
	end_panel.visible = true

# ------------------------------------------------------------------ filmische shots

var _skip_hint: Label

## Verbergt de bediening tijdens een filmisch shot en toont een kleine "overslaan"-hint.
func set_cinematic(on: bool) -> void:
	if _skip_hint == null:
		_skip_hint = UiTheme.label(tr("Click or press any key to skip"), 15, Color(1, 1, 1, 0.55))
		_skip_hint.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
		_skip_hint.grow_horizontal = Control.GROW_DIRECTION_BOTH
		_skip_hint.grow_vertical = Control.GROW_DIRECTION_BEGIN
		_skip_hint.position = Vector2(0, -22)
		_skip_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_skip_hint.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
		_skip_hint.add_theme_constant_override("shadow_offset_x", 1)
		_skip_hint.add_theme_constant_override("shadow_offset_y", 1)
		add_child(_skip_hint)
		_skip_hint.visible = false
	root.visible = not on
	_skip_hint.visible = on

# ------------------------------------------------------------------ chat (alleen netwerk)

var chat_input: LineEdit

func _build_chat() -> void:
	chat_input = LineEdit.new()
	chat_input.placeholder_text = tr("Chat (press Enter to send)")
	chat_input.max_length = 160
	chat_input.custom_minimum_size = Vector2(300, 30)
	chat_input.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	chat_input.grow_vertical = Control.GROW_DIRECTION_BEGIN
	chat_input.position = Vector2(16, -214)
	chat_input.add_theme_font_size_override("font_size", 14)
	chat_input.text_submitted.connect(func(t):
		ctrl.send_chat(t)
		chat_input.text = ""
		chat_input.release_focus())
	root.add_child(chat_input)
