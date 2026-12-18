extends SceneTree
## Driver (test_hud_layout, headless): meet de nieuwe tafel-HUD op 720p, 1080p, 1440p en 3440x1440.
##  - A1/A2: PresencePanel standaard ingeklapt, klein trigger; open popover compact en binnen beeld.
##  - A5-A7: naamplaatjes compact en niet over hoofden/gezichten.
##  - A11-A15: log compact standaard, uitklapbaar, geen clipping.
##  - A16-A21/A24-A26: kleiner kaartpaneel, één actiebalk, knoppen >= 44 px, knoppen niet afgeknipt.
##  - A27-A32: pot/iconen/emote binnen marges; HUD schaalt met de hoogte; veilige marges >= 12 px.
##  - A34/A35: dimmen in bovenaanzicht; banner niet over de bordkaarten.
##  - D89-D94: focusring, Esc sluit elk paneel, cursor verborgen na 2 s, tooltips, geen flits.

const Session = preload("res://game/session.gd")
const Settings = preload("res://game/settings.gd")
const GameLog = preload("res://game/game_log.gd")
const HudLayout = preload("res://game/hud_layout.gd")
const Mats = preload("res://game/materials.gd")

const SIZES := [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2560, 1440), Vector2i(3440, 1440)]
var _hidden_start := false

const MIN_MARGIN := 11.5
var _bad: Array = []
var _checks := 0
var _done := false
var _first_done := false
var _ready_for_board := false
var _ctrl
var _view
var _hud

func _initialize() -> void:
	GameLog._opened = true
	Session.test_mode = true
	Session.mute = true
	Session.no_update = true
	Session.num_bots = 2
	Session.rng_seed = 5
	Session.start_stack = 1000
	Session.after_fold = -1
	Session.arrive = false
	Settings.show_tips = false
	Settings.cinematic = false
	Settings.set_card_mode(0)
	create_timer(90.0).timeout.connect(func():
		print("HUD LAYOUT TIMEOUT %s" % "\n  ".join(_bad.slice(0, 8)))
		quit(3))
	await process_frame
	root.size = Vector2i(1280, 720)
	var scn = load("res://scenes/table.tscn").instantiate()
	root.add_child(scn)
	_ctrl = scn.ctrl
	_view = scn.view
	_hud = scn.hud
	_hidden_start = not _hud.safe.visible and not _hud._ui_revealed
	_ctrl.speed = 5.0
	_ctrl.max_hands = 1
	# A33: bij de start (vóór de eerste gedeelde kaarten) is de HUD nog niet zichtbaar
	_expect(_hud.safe != null, "HUD heeft een veilig vlak")
	_ctrl.turn_started.connect(func(seat: int, human: bool, _secs: float):
		if not human:
			return
		if not _first_done:
			_first_done = true
			_run_human(_hud, _view, _ctrl)
		elif _ready_for_board:
			await create_timer(0.05).timeout
			if _ctrl.hand != null and not _ctrl.hand.is_over() and _ctrl.hand.current == seat:
				var lg: Dictionary = _ctrl.hand.legal_actions(seat)
				_ctrl.submit_human({"action": "check" if lg.get("can_check", false) else "call"}))
	var t0 := Time.get_ticks_msec()
	while not _done and Time.get_ticks_msec() - t0 < 80000:
		await process_frame
	print("HUD LAYOUT %s controles=%d fouten=%d %s" % ["OK" if _bad.is_empty() else "FOUT", _checks, _bad.size(), "\n  ".join(_bad.slice(0, 14))])
	quit(0 if _bad.is_empty() else 2)

func _expect(ok: bool, msg: String) -> void:
	_checks += 1
	if not ok:
		_bad.append(msg)

func _rect(c: Control) -> Rect2:
	return c.get_global_rect()

## Rechthoek in virtuele ontwerp-coördinaten (1920x1080 bij 16:9), los van de engine-stretch.
## Sinds R2-009 hangt het log aan de echte vensterrand: virtueel = logische positie / HUD-schaal (niet safe-relatief).
func _vr(c: Control, hud) -> Rect2:
	var r := c.get_global_rect()
	var s: Vector2 = hud.safe.scale
	return Rect2(r.position / s, r.size / s)

func _vpv() -> Vector2:
	return HudLayout.virtual_size(Vector2(root.size))

func _inside_margin(r: Rect2, vp: Vector2, m := MIN_MARGIN) -> bool:
	return r.position.x >= m - 0.5 and r.position.y >= m - 0.5 and r.end.x <= vp.x - m + 0.5 and r.end.y <= vp.y - m + 0.5

func _key(hud, code: int) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.pressed = true
	hud._unhandled_key_input(ev)

func _run_human(hud, view, ctrl) -> void:
	# wachten tot de HUD is ingefaded
	await create_timer(0.6).timeout
	_expect(_hidden_start, "A33: HUD begint verborgen tot de eerste gedeelde kaarten")
	_expect(hud._ui_revealed and hud.safe.visible, "A33: HUD zichtbaar na de deal")
	_expect(not hud.presence_panel.visible, "A1: PresencePanel standaard ingeklapt")
	_expect(hud.presence_trigger.visible and hud.presence_trigger.is_visible_in_tree(), "A1: klein trigger-icoon zichtbaar")
	# A29: emotewiel standaard dicht
	_expect(not hud.emote_panel.visible, "A29: emotewiel standaard dicht")
	# D89: focusring + focus_mode op alle bedienbare HUD-knoppen
	var focusables: Array = [hud.btn_fold, hud.btn_call, hud.btn_raise, hud.btn_allin, hud.btn_more, hud.presence_trigger,
		hud.card_mode_btn, hud.quick_buttons[0], hud.quick_buttons[1], hud.quick_buttons[2],
		hud.presets[0], hud.presets[1], hud.presets[2], hud.presets[3], hud.log_toggle]
	for m in hud.pre_buttons:
		focusables.append(hud.pre_buttons[m])
	for id in hud.posture_buttons:
		focusables.append(hud.posture_buttons[id])
	for c in hud.safe.get_node("Icons").get_children():
		if c is Button:
			focusables.append(c)
	for c in focusables:
		if c == null:
			continue
		_expect(c.focus_mode == Control.FOCUS_ALL, "D89: focus_mode op %s" % c.name)
		_expect(c.get_theme_stylebox("focus") != null, "D89: focusring op %s" % c.name)
		# R2-018: actieknoppen hebben geen muisvolgende tooltip meer maar een uitlegregel (meta "help")
		_expect(str(c.tooltip_text).length() > 0 or c.has_meta("help"), "D91/R2-018: tooltip of uitleg op %s" % c.name)
	# tooltips op de snelreacties en statusknoppen
	for b in hud.quick_buttons:
		_expect(str(b.tooltip_text).length() > 0, "D91: tooltip op snelreactie")
	_expect(hud.quick_buttons[0].text.contains("6") and hud.quick_buttons[0].text.to_lower().contains("nod"), "D92: toets+label samen (%s)" % hud.quick_buttons[0].text)
	# A30: één paneelstijl (zelfde radius/border op de panelen)
	for p in [hud.pot_panel, hud.log_panel, hud.me_panel, hud.action_panel, hud.presence_panel]:
		var sb: StyleBoxFlat = p.get_theme_stylebox("panel")
		_expect(sb != null and sb.border_width_left == 1, "A30: dunne rand op %s" % p.name)
		_expect(sb != null and sb.corner_radius_top_left == 12, "A30: vaste radius op %s" % p.name)
	# A20/A25: knoppen minstens 44 px hoog en gelijke maten
	var bh := 0.0
	for b in [hud.btn_fold, hud.btn_call, hud.btn_raise, hud.btn_allin]:
		if (b as Button).visible:
			var br := _vr(b, hud)
			_expect(br.size.y >= 43.5, "A25: actieknop %s >= 44 px (%s)" % [b.name, str(br.size.y)])
			if bh == 0.0:
				bh = br.size.y
			else:
				_expect(absf(br.size.y - bh) < 1.0, "A24: actieknoppen gelijke hoogte (%s vs %s)" % [str(br.size.y), str(bh)])
	# A19: YOUR TURN los van het kaartbeeld (niet over de kaarten)
	if hud.turn_badge.visible:
		_expect(not _rect(hud.turn_badge).intersects(_rect(hud.preview)), "A19: YOUR TURN niet over de kaarten")
	# D90: cursor verbergen na 2 s inactiviteit tijdens het spel
	hud._idle_s = 2.5
	hud._update_cursor(0.0)
	_expect(hud._cursor_hidden, "D90: cursor verborgen na 2 s")
	hud._input(InputEventMouseMotion.new())
	hud._update_cursor(0.0)
	_expect(not hud._cursor_hidden and hud._idle_s == 0.0, "D90: muisbeweging toont de cursor weer")
	_expect(HudLayout.cursor_should_hide(2.0, true) and not HudLayout.cursor_should_hide(1.9, true) and not HudLayout.cursor_should_hide(5.0, false), "D90: drempel 2 s")

	var logical_h := 0.0
	for sz in SIZES:
		root.size = sz
		await process_frame
		await process_frame
		await process_frame
		var vp := _vpv()
		logical_h = float(hud.root.size.y)
		var cs: float = float(sz.y) / maxf(logical_h, 1.0)      # engine canvas-stretch
		var eff: float = hud.ui_scale() * cs                     # ontwerp-px -> fysieke px
		_expect(absf(eff - float(sz.y) / 1080.0) < 0.02, "A31: effectieve schaal %s = hoogte/1080 (%.3f)" % [str(sz), eff])
		# A2: popover open voor de meting
		if not hud.presence_panel.visible:
			hud._set_presence_open(true)
		await process_frame
		await process_frame
		var pr := _vr(hud.presence_panel, hud)
		_expect(pr.size.x <= 330.0 + 2.0, "A2: popover max ~320 breed (%s op %s)" % [str(pr.size.x), str(sz)])
		_expect(_inside_margin(pr, vp, 17.8), "A32: popover binnen marge (%s, %s)" % [str(pr), str(sz)])
		# A1: popover dekt geen spelerhoofd
		for i in range(1, view.seats.size()):
			var actor = view.seats[i].get("actor")
			if actor == null or not is_instance_valid(actor) or actor.rig == null:
				continue
			var hh: Node3D = actor.rig.head_holder
			if hh == null or not hh.is_inside_tree() or view.camera.is_position_behind(hh.global_position):
				continue
			var hpl: Vector2 = view.camera.unproject_position(hh.global_position)
			var hp: Vector2 = hpl / hud.safe.scale
			_expect(not pr.grow(-2.0).has_point(hp), "A1: popover niet over speler %d (%s op %s)" % [i, str(hp), str(sz)])
		# zones binnen marges en zonder overlap
		var zones: Array = [hud.pot_panel, hud.safe.get_node("Icons"), hud.quick_bar, hud.presence_trigger, hud.presence_panel, hud.log_panel, hud.me_panel, hud.action_panel]
		var vis: Array = []
		for c in zones:
			if c != null and c.is_visible_in_tree():
				var r := _vr(c, hud)
				vis.append([c, r])
				_expect(_inside_margin(r, vp, 17.8), "A32: %s binnen 12 px marge op %s (%s)" % [c.name, str(sz), str(r)])
		for i in vis.size():
			for j in range(i + 1, vis.size()):
				_expect(not (vis[i][1] as Rect2).intersects(vis[j][1] as Rect2), "D97: geen overlap %s/%s op %s (%s vs %s)" % [vis[i][0].name, vis[j][0].name, str(sz), str(vis[i][1]), str(vis[j][1])])
		# A16/A17: eigen kaartpaneel compact onderin
		var mr := _vr(hud.me_panel, hud)
		var pvr := _vr(hud.preview, hud)
		_expect(mr.size.y <= 230.0 and mr.size.x <= 240.0, "A16: kaartpaneel compact op %s (%s)" % [str(sz), str(mr.size)])
		_expect(pvr.size.y <= 140.0, "A16: kaarten ~117 px hoog op 1080p (%s op %s)" % [str(pvr.size.y), str(sz)])
		_expect(mr.end.y >= vp.y - 40.0, "A17: kaartpaneel gedockt onderin op %s (%s vs %s)" % [str(sz), str(mr.end.y), str(vp.y)])
		# A11-A13: log compact, en uitgeklapt past het
		_expect(hud.log_compact.visible and not hud.log_box.visible, "A11: log standaard compact op %s" % str(sz))
		var lr := _vr(hud.log_panel, hud)
		_expect(lr.size.y <= 170.0, "A11: log compact laag op %s (%s)" % [str(sz), str(lr.size.y)])
		hud._toggle_log()
		await process_frame
		await process_frame
		_expect(hud.log_box.visible and not hud.log_compact.visible, "A13: log uitgeklapt met L/klik op %s" % str(sz))
		var lr2 := _vr(hud.log_panel, hud)
		_expect(_inside_margin(lr2, vp, 17.8), "A32: uitgeklapt log binnen marge op %s" % str(sz))
		_expect(lr2.size.y <= 360.0, "A11: log niet 600 px hoog op %s (%s)" % [str(sz), str(lr2.size.y)])
		hud._toggle_log()
		await process_frame
		# A21/A22: actiebalk niet over kaartpaneel; voor-keuze in dezelfde balk
		_expect(not _vr(hud.action_panel, hud).intersects(mr), "A21: actiebalk niet over kaartpaneel op %s" % str(sz))
		_expect(hud.pre_panel.get_parent() == hud.action_box.get_parent(), "A22: voor-keuze in dezelfde actiebalk op %s" % str(sz))
		# voor-keuze tonen en knoppen meten
		var box_vis: bool = hud.action_box.visible
		hud.action_box.visible = false
		hud.pre_panel.visible = true
		hud.action_panel.visible = true
		await process_frame
		await process_frame
		var apr := _vr(hud.action_panel, hud)
		_expect(_inside_margin(apr, vp, 17.8), "A32: actiebalk binnen marge op %s (%s)" % [str(sz), str(apr)])
		for m in hud.pre_buttons:
			var pb: Button = hud.pre_buttons[m]
			if pb.visible:
				var brt := _vr(pb, hud)
				_expect(brt.size.y >= 43.5, "A24: voor-actieknop >= 44 px op %s (%s)" % [str(sz), str(brt.size.y)])
				_expect(apr.grow(1.0).encloses(brt), "A24: voor-actieknop past in de balk op %s (%s)" % [str(sz), pb.text])
		hud.action_box.visible = box_vis
		hud.pre_panel.visible = false
		hud.action_panel.visible = box_vis
		await process_frame
		# A29: emotewiel past binnen venster en raakt niets
		hud._toggle_emotes()
		await process_frame
		await process_frame
		var er := _vr(hud.emote_panel, hud)
		_expect(_inside_margin(er, vp, 17.8), "A29: emotewiel binnen marge op %s (%s)" % [str(sz), str(er)])
		for c in [hud.pot_panel, hud.action_panel, hud.me_panel, hud.log_panel, hud.safe.get_node("Icons"), hud.quick_bar, hud.presence_trigger]:
			if c.visible:
				_expect(not er.intersects(_vr(c, hud)), "A29: emotewiel raakt %s niet op %s" % [c.name, str(sz)])
		hud._toggle_emotes()
		await process_frame
		hud._set_presence_open(false)
		await process_frame
	# 1080p: controleer expliciete maten (virtueel = fysiek op 1080p)
	root.size = Vector2i(1920, 1080)
	await process_frame
	await process_frame
	var mr1080 := _vr(hud.me_panel, hud)
	var pv1080 := _vr(hud.preview, hud)
	_expect(mr1080.size.x <= 230.0 and mr1080.size.y <= 225.0, "A16: kaartpaneel 1080p ~%s" % str(mr1080.size))
	_expect(pv1080.size.y <= 130.0, "A16: eigen kaarten ~117 px hoog op 1080p (%s)" % str(pv1080.size.y))
	# D89: Esc sluit elk HUD-paneel (en opent niet het menu)
	hud._set_presence_open(true)
	await process_frame
	_key(hud, KEY_ESCAPE)
	_expect(not hud.presence_panel.visible and not hud.flow.is_open(), "D89: Esc sluit de presence-popover")
	hud._toggle_emotes()
	await process_frame
	_key(hud, KEY_ESCAPE)
	_expect(not hud.emote_panel.visible and not hud.flow.is_open(), "D89: Esc sluit het emotewiel")
	hud._toggle_log()
	_key(hud, KEY_ESCAPE)
	_expect(not hud.log_box.visible and not hud.flow.is_open(), "D89: Esc klapt het log in")
	# A27: straat- en pottekst hoog contrast
	_expect(hud.street_label.get_theme_color("font_color").get_luminance() > 0.6, "A27: straatnaam hoog contrast")
	_expect(hud.pot_label.get_theme_font_size("font_size") >= 24, "A27: pot groot en leesbaar")
	# A34: bovenaanzicht dimt kaartpaneel en log
	view.set_camera(true, true)
	await create_timer(0.7).timeout
	_expect(hud.me_panel.modulate.a < 0.6, "A34: kaartpaneel gedimd in bovenaanzicht (%.2f)" % hud.me_panel.modulate.a)
	_expect(hud.log_panel.modulate.a < 0.6, "A34: log gedimd in bovenaanzicht (%.2f)" % hud.log_panel.modulate.a)
	view.set_camera(false, true)
	await create_timer(0.7).timeout
	_expect(hud.me_panel.modulate.a > 0.85, "A34: kaartpaneel terug in stoelcamera (%.2f)" % hud.me_panel.modulate.a)
	# verder spelen tot het bord open ligt, voor de bannercontrole (A35)
	_ready_for_board = true
	var lg: Dictionary = ctrl.hand.legal_actions(ctrl.human_seat)
	ctrl.submit_human({"action": "check" if lg.get("can_check", false) else "call"})
	var t0 := Time.get_ticks_msec()
	while view.board_open < 3 and Time.get_ticks_msec() - t0 < 25000:
		await process_frame
	_expect(view.board_open >= 3, "bord gedeeld voor de bannercontrole (%d)" % view.board_open)
	ctrl.hold = true
	view.set_camera(true, true)
	await create_timer(0.7).timeout
	await _check_banner(hud, view)
	_done = true

func _card_rect(card: Node3D, cam: Camera3D) -> Rect2:
	var out := Rect2()
	var first := true
	var gt: Transform3D = card.global_transform
	for dx in [-0.0315, 0.0315]:
		for dz in [-0.044, 0.044]:
			var sp: Vector2 = cam.unproject_position(gt * Vector3(dx, 0.0, dz))
			if first:
				out = Rect2(sp, Vector2.ZERO)
				first = false
			else:
				out = out.expand(sp)
	return out

func _check_banner(hud, view) -> void:
	hud.show_banner("Test wins 95", "Two Pair, Jacks and Sevens", 1.6)
	await create_timer(0.55).timeout
	_expect(hud.banner.visible and hud.banner.modulate.a > 0.7, "A35: banner zichtbaar")
	var br := _vr(hud.banner, hud)
	var vp := _vpv()
	_expect(_inside_margin(br, vp, 6.0), "A35: banner binnen beeld (%s)" % str(br))
	var hit := false
	var s: Vector2 = hud.safe.scale
	for c in view.board_cards:
		var n3 := c as Node3D
		if n3 == null or not n3.visible or not n3.is_inside_tree():
			continue
		var cr0 := _card_rect(n3, view.camera)
		var cr := Rect2(cr0.position / s, cr0.size / s)
		if br.intersects(cr):
			hit = true
			_bad.append("A35: banner over bordkaart (%s vs %s)" % [str(br), str(cr)])
	_checks += 1
	_expect(not hit, "A35: banner ligt niet over de bordkaarten")
	# D94: geen felle flits (burst houdt zich rustig)
	_expect(hud.banner_burst == null or not hud.banner_burst.visible or hud.banner_burst.modulate.a <= 0.35, "D94: zachte overgang zonder flits")
