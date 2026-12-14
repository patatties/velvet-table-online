extends CanvasLayer
## Eigen UI bovenop de 3D-scène: pot, beurt, actielog, knoppen, inzet-slider, timer.

const UiTheme = preload("ui_theme.gd")
const ChipStack = preload("chip_stack.gd")
const AvatarSocial = preload("res://game/avatar/avatar_social.gd")

signal menu_requested
signal restart_requested
signal camera_requested
signal mood_requested(mood: int)
signal emote_requested(emote: int)

var ctrl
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
var presets: Array = []
var action_panel: Control
var end_panel: PanelContainer
var end_label: Label
var emote_panel: PanelContainer
var _deadline_ms := 0
var _timer_total := 1.0
var _human_turn := false
var _lg: Dictionary = {}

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
	if ctrl.get("is_network") == true:
		_build_chat()
	ctrl.hand_started.connect(_on_hand_started)
	ctrl.action_taken.connect(func(_s, _e): _update_pot())
	ctrl.bets_swept.connect(_update_pot)
	ctrl.board_dealt.connect(_on_board)
	ctrl.turn_started.connect(_on_turn_started)
	ctrl.turn_ended.connect(_on_turn_ended)
	ctrl.hand_finished.connect(_on_hand_finished)
	ctrl.log_line.connect(_on_log)
	ctrl.invalid_action.connect(func(m): _on_log("! " + m))
	ctrl.session_finished.connect(_on_session_finished)
	_set_buttons_enabled(false)

func _build_top() -> void:
	# compact potpaneel linksboven: één lage balk zodat het geen naamlabels in beeld overlapt
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	panel.position = Vector2(14, 12)
	panel.add_theme_stylebox_override("panel", UiTheme.box(Color(0.075, 0.055, 0.06, 0.82), UiTheme.GOLD_DIM, 1, 8, 12))
	root.add_child(panel)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	panel.add_child(h)
	var potv := VBoxContainer.new()
	potv.add_theme_constant_override("separation", -4)
	h.add_child(potv)
	var cap := UiTheme.label("POT", 12, UiTheme.GOLD_DIM)
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	potv.add_child(cap)
	pot_label = UiTheme.label("0", 28, UiTheme.GOLD)
	pot_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pot_label.custom_minimum_size.x = 86
	potv.add_child(pot_label)
	var sep := VSeparator.new()
	h.add_child(sep)
	var infov := VBoxContainer.new()
	infov.add_theme_constant_override("separation", -2)
	h.add_child(infov)
	street_label = UiTheme.label("", 15)
	infov.add_child(street_label)
	turn_label = UiTheme.label("", 15, UiTheme.CREAM)
	turn_label.custom_minimum_size.x = 190
	infov.add_child(turn_label)
	# knoppen rechtsboven
	var box := HBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	box.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	box.position = Vector2(-16, 14)
	box.add_theme_constant_override("separation", 8)
	root.add_child(box)
	var cam := Button.new()
	cam.text = "Camera (Tab)"
	cam.focus_mode = Control.FOCUS_NONE
	cam.pressed.connect(func(): camera_requested.emit())
	box.add_child(cam)
	var menu := Button.new()
	menu.text = "Menu (Esc)"
	menu.focus_mode = Control.FOCUS_NONE
	menu.pressed.connect(func(): menu_requested.emit())
	box.add_child(menu)

func _build_log() -> void:
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	panel.position = Vector2(16, -16)
	panel.custom_minimum_size = Vector2(330, 170)
	root.add_child(panel)
	log_box = RichTextLabel.new()
	log_box.scroll_following = true
	log_box.bbcode_enabled = false
	log_box.add_theme_font_size_override("normal_font_size", 15)
	log_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(log_box)

func _build_actions() -> void:
	action_panel = PanelContainer.new()
	action_panel.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	action_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	action_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	action_panel.position = Vector2(-16, -16)
	root.add_child(action_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	action_panel.add_child(v)
	var top := HBoxContainer.new()
	v.add_child(top)
	stack_label = UiTheme.label("Stack: -", 16, UiTheme.GOLD)
	stack_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(stack_label)
	timer_bar = ProgressBar.new()
	timer_bar.custom_minimum_size = Vector2(240, 10)
	timer_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	timer_bar.show_percentage = false
	timer_bar.max_value = 1.0
	timer_bar.value = 0.0
	top.add_child(timer_bar)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(row)
	btn_fold = _action_button("Fold (F)", row, _on_fold)
	btn_call = _action_button("Check (C)", row, _on_call)
	btn_raise = _action_button("Raise (R)", row, _on_raise)
	btn_allin = _action_button("All-in (A)", row, _on_allin)
	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 10)
	v.add_child(row2)
	slider = HSlider.new()
	slider.custom_minimum_size = Vector2(300, 28)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.step = 1
	slider.focus_mode = Control.FOCUS_NONE
	slider.value_changed.connect(func(_v): _update_amount_label())
	row2.add_child(slider)
	amount_label = UiTheme.label("-", 22, UiTheme.GOLD)
	amount_label.custom_minimum_size.x = 90
	amount_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row2.add_child(amount_label)
	for p in [["½ pot", 0.5], ["Pot", 1.0], ["All-in", -1.0]]:
		var b := Button.new()
		b.text = p[0]
		b.focus_mode = Control.FOCUS_NONE
		var frac: float = p[1]
		b.pressed.connect(func(): _preset(frac))
		row2.add_child(b)
		presets.append(b)

func _action_button(text: String, parent: Control, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(150, 48)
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
	end_label = UiTheme.label("", 30, UiTheme.GOLD)
	end_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(end_label)
	var b1 := Button.new()
	b1.text = "Nieuwe sessie"
	b1.visible = ctrl.get("is_network") != true      # netwerk: alleen de host start een nieuwe tafel
	b1.pressed.connect(func(): restart_requested.emit())
	v.add_child(b1)
	var b2 := Button.new()
	b2.text = "Hoofdmenu"
	b2.pressed.connect(func(): menu_requested.emit())
	v.add_child(b2)

## Emote-menu (toets E): stemming kiezen of een emote afspelen. Het personage reageert aan tafel; in LAN zien anderen het ook.
func _build_emote_menu() -> void:
	emote_panel = PanelContainer.new()
	emote_panel.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	emote_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	emote_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	emote_panel.position = Vector2(-14, 0)
	emote_panel.add_theme_stylebox_override("panel", UiTheme.box(Color(0.075, 0.055, 0.06, 0.9), UiTheme.GOLD_DIM, 1, 8, 12))
	emote_panel.visible = false
	root.add_child(emote_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	emote_panel.add_child(v)
	v.add_child(UiTheme.label("Stemming", 14, UiTheme.GOLD_DIM))
	for m in AvatarSocial.MOOD_COUNT:
		var b := Button.new()
		b.text = "%d  %s" % [m + 1, AvatarSocial.MOOD_NAMES[m]]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(210, 32)
		b.add_theme_font_size_override("font_size", 16)
		var mm: int = m
		b.pressed.connect(func(): mood_requested.emit(mm))
		v.add_child(b)
	v.add_child(UiTheme.label("Emotes", 14, UiTheme.GOLD_DIM))
	var keys := ["6", "7", "8", "9", "0"]
	for e in AvatarSocial.EMOTE_COUNT:
		var b2 := Button.new()
		b2.text = "%s  %s" % [keys[e], AvatarSocial.EMOTE_NAMES[e]]
		b2.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b2.focus_mode = Control.FOCUS_NONE
		b2.custom_minimum_size = Vector2(210, 32)
		b2.add_theme_font_size_override("font_size", 16)
		var ee: int = e
		b2.pressed.connect(func(): emote_requested.emit(ee))
		v.add_child(b2)
	var hint := UiTheme.label("E: menu sluiten", 12, UiTheme.GOLD_DIM)
	v.add_child(hint)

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
		KEY_F: if not btn_fold.disabled: _on_fold()
		KEY_C: if not btn_call.disabled: _on_call()
		KEY_R: if not btn_raise.disabled: _on_raise()
		KEY_A: if not btn_allin.disabled: _on_allin()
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

func _set_buttons_enabled(on: bool) -> void:
	for b in [btn_fold, btn_call, btn_raise, btn_allin, slider] + presets:
		if b is Button:
			b.disabled = not on
		elif b is Slider:
			b.editable = on
	if not on:
		timer_bar.value = 0.0
		amount_label.text = "-"

func _update_pot() -> void:
	pot_label.text = ChipStack.format_amount(ctrl.pot_display_total())
	if true:
		stack_label.text = "Jouw stack: %s" % ChipStack.format_amount(ctrl.disp_stack[0])

func _on_hand_started(_hand) -> void:
	street_label.text = "Preflop"
	turn_label.text = ""
	_update_pot()

func _on_board(phase: int, _cards: Array) -> void:
	street_label.text = ["", "Preflop", "Flop", "Turn", "River"][clampi(phase, 0, 4)]
	_update_pot()

func _on_turn_started(seat: int, is_human: bool, seconds: float) -> void:
	turn_label.text = "Aan de beurt: %s" % ctrl.seat_name(seat) if not is_human else "Jouw beurt"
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
	btn_call.text = "Check (C)" if _lg["can_check"] else "Call %d (C)" % _lg["call_amount"]
	btn_call.disabled = not (_lg["can_check"] or _lg["can_call"])
	var raise_word: String = "Bet" if _lg["kind"] == "bet" else "Raise"
	btn_raise.text = "%s (R)" % raise_word
	var can_raise: bool = _lg["can_raise"] and _lg["max_raise_to"] > ctrl.hand.current_bet
	btn_raise.disabled = not can_raise
	btn_allin.disabled = not (_lg["can_raise"] or _lg["can_call"])
	btn_allin.text = "All-in %d (A)" % (_lg["max_raise_to"])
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
		amount_label.text = ChipStack.format_amount(int(slider.value))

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

func _on_hand_finished(_result: Dictionary) -> void:
	_update_pot()
	turn_label.text = ""

func _on_log(text: String) -> void:
	log_box.append_text(text + "\n")

func _on_session_finished(summary: Dictionary) -> void:
	_set_buttons_enabled(false)
	if ctrl.max_hands > 0 and not ctrl.human_controlled:
		return
	match summary.get("reason", ""):
		"winnaar": end_label.text = "Je hebt alle fiches gewonnen!"
		"uitgeschakeld": end_label.text = "Je bent uitgeschakeld"
		"gesloten": end_label.text = summary.get("message", "De tafel is gestopt.")
		_: end_label.text = "Sessie afgelopen"
	end_panel.visible = true

# ------------------------------------------------------------------ filmische shots

var _skip_hint: Label

## Verbergt de bediening tijdens een filmisch shot en toont een kleine "overslaan"-hint.
func set_cinematic(on: bool) -> void:
	if _skip_hint == null:
		_skip_hint = UiTheme.label("Klik of druk op een toets om over te slaan", 15, Color(1, 1, 1, 0.55))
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
	chat_input.placeholder_text = "Chat (Enter om te versturen)"
	chat_input.max_length = 160
	chat_input.custom_minimum_size = Vector2(330, 30)
	chat_input.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	chat_input.grow_vertical = Control.GROW_DIRECTION_BEGIN
	chat_input.position = Vector2(16, -234)
	chat_input.add_theme_font_size_override("font_size", 14)
	chat_input.text_submitted.connect(func(t):
		ctrl.send_chat(t)
		chat_input.text = ""
		chat_input.release_focus())
	root.add_child(chat_input)
