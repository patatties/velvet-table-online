extends SceneTree
## Driver (test_ui_scale, headless): bouwt het echte hoofdmenu en meet op 1280x720, 1920x1080, 2560x1440 en
## 3440x1440 de UI-schaal (B36), het hoofdmenu (B37-B42), New Session (B43-B50), Store (B51-B56),
## Character Creator (B57-B58), Settings (B59) en LAN (B60):
##  - elke zichtbare Control blijft binnen het virtuele scherm (geen clipping buiten de viewport);
##  - nergens staat tekst kleiner dan 15 px;
##  - de vaste footers (Back/Start, Save and Back) staan binnen hun paneel en het scherm;
##  - het schap toont alleen hele rijen items (geen halve rij onderaan);
##  - de creator-preview houdt ruimte tussen de panelen.
## Exitcode 0 = goed, 2 = fouten.

const Session = preload("res://game/session.gd")
const Settings = preload("res://game/settings.gd")
const GameLog = preload("res://game/game_log.gd")
const UiScale = preload("res://game/ui/ui_scale.gd")
const Card = preload("res://scenes/store_card.gd")

const RES := [[1280, 720], [1920, 1080], [2560, 1440], [3440, 1440]]
var _bad: Array = []
var _seen_font_bad := {}

func _check(ok: bool, msg: String) -> void:
	if not ok:
		_bad.append(msg)

func _initialize() -> void:
	GameLog._opened = true
	Session.test_mode = true
	Session.mute = true
	Session.no_update = true
	Session.view_mode = "settings"
	create_timer(180.0).timeout.connect(func():
		print("UI SCALE TIMEOUT")
		quit(3))
	await process_frame
	root.size = Vector2i(1920, 1080)
	await process_frame
	await process_frame
	var menu = load("res://scenes/main.tscn").instantiate()
	root.add_child(menu)
	await create_timer(0.5).timeout
	for rr in RES:
		var res := Vector2i(int(rr[0]), int(rr[1]))
		root.size = res
		await process_frame
		await process_frame
		await process_frame
		menu._layout_menu()
		await process_frame
		var vis: Vector2 = root.get_visible_rect().size
		var want_f: float = UiScale.factor_for(float(res.y))
		_check(absf(root.content_scale_factor - want_f) < 0.001, "%s: schaalfactor %.2f (verwacht %.2f)" % [_tag(res), root.content_scale_factor, want_f])
		_check(vis.y <= 720.0 + 0.5 and vis.y >= 599.5, "%s: virtuele hoogte %.0f" % [_tag(res), vis.y])
		_check(menu.size.x <= vis.x + 1.0 and menu.size.y <= vis.y + 1.0, "%s: menu vult het virtuele vlak (%.0fx%.0f vs %.0fx%.0f)" % [_tag(res), menu.size.x, menu.size.y, vis.x, vis.y])
		# ---- hoofdmenu (B37-B42) ----
		menu._show(menu._menu_box)
		await process_frame
		await process_frame
		_check_view(menu, res, "hoofdmenu")
		var mm: Vector2 = menu._menu_box.get_combined_minimum_size()
		_check(mm.x <= vis.x and mm.y <= vis.y, "%s: hoofdmenu-kolom past (%.0fx%.0f in %.0fx%.0f)" % [_tag(res), mm.x, mm.y, vis.x, vis.y])
		_check(menu._menu_box.offset_right <= vis.x * 0.58 + 1.0, "%s: menukolom vrij van het personage (rechts %.0f van %.0f)" % [_tag(res), menu._menu_box.offset_right, vis.x])
		_check(menu._play_btn.size.x >= 400.0, "%s: Play-knop is prominent (%.0f breed)" % [_tag(res), menu._play_btn.size.x])
		var row_w: Array = []
		for ch in menu._menu_box.get_children():
			if ch is HBoxContainer and not ch.get_children().is_empty() and ch.get_child(0) is Button and ch.get_child(0).text == "Store":
				for b in ch.get_children():
					row_w.append(int(b.size.x))
		_check(row_w.size() == 2 and absf(float(row_w[0]) - float(row_w[1])) <= 1.0, "%s: secundaire knoppen even breed %s" % [_tag(res), str(row_w)])
		var vl: Label = menu.get_node("VersionLabel")
		_check(vl.get_theme_font_size("font_size") >= 15, "%s: versietekst is 15 px of groter" % _tag(res))
		# ---- New Session (B43-B50) ----
		menu._show(menu._setup_box)
		await process_frame
		await process_frame
		_check_view(menu, res, "New Session")
		var sm: Vector2 = menu._setup_box.get_combined_minimum_size()
		_check(sm.x <= vis.x - 16.0 and sm.y <= vis.y - 12.0, "%s: New Session past binnen de veilige marges (%.0fx%.0f in %.0fx%.0f)" % [_tag(res), sm.x, sm.y, vis.x, vis.y])
		_check(_inside(menu._setup_start_btn, menu._setup_panel), "%s: Start staat binnen het paneel" % _tag(res))
		var back_btn: Button = null
		for b in _all_controls(menu._setup_box):
			if b is Button and b.text == "Back" and b.is_visible_in_tree():
				back_btn = b
		_check(back_btn != null and _inside(back_btn, menu._setup_panel), "%s: Back staat binnen het paneel" % _tag(res))
		_check(menu._map.size.y >= 150.0, "%s: tafelplattegrond is groot genoeg (%.0f hoog)" % [_tag(res), menu._map.size.y])
		# ---- Settings (B59) ----
		menu._show(menu._settings_box)
		await process_frame
		await process_frame
		menu._fit_settings()
		await process_frame
		await process_frame
		_check_view(menu, res, "Settings")
		_check(absf(menu._settings_box.scale.x - 1.0) < 0.001, "%s: instellingen worden niet verkleind (schaal %.2f)" % [_tag(res), menu._settings_box.scale.x])
		var sr: Rect2 = _rect(menu._settings_box)
		_check(sr.position.x >= -0.5 and sr.position.y >= -0.5 and sr.end.x <= vis.x + 0.5 and sr.end.y <= vis.y + 0.5, "%s: Settings-paneel binnen het scherm %s" % [_tag(res), str(sr)])
		_check(_inside(menu._settings_save_btn, menu._settings_box) and _inside(menu._settings_save_btn, null, vis), "%s: Save and Back staat binnen het scherm" % _tag(res))
		_check(menu._settings_scroll.size.y <= vis.y - 120.0, "%s: Settings-scrollvlak past (%.0f hoog)" % [_tag(res), menu._settings_scroll.size.y])
		# ---- LAN (B60) ----
		menu._show(menu._lan)
		await process_frame
		menu._lan._fit_visible()
		await process_frame
		_check_view(menu, res, "LAN")
		var lh: Rect2 = _rect(menu._lan._home)
		_check(lh.position.x >= -0.5 and lh.position.y >= -0.5 and lh.end.x <= vis.x + 0.5 and lh.end.y <= vis.y + 0.5, "%s: LAN-startscherm binnen het scherm %s" % [_tag(res), str(lh)])
		_check(menu._lan._home.scale.x >= 0.8, "%s: LAN-startscherm blijft leesbaar (schaal %.2f)" % [_tag(res), menu._lan._home.scale.x])
		menu._lan._show(menu._lan._host_box)
		await process_frame
		menu._lan._fit_visible()
		await process_frame
		_check_view(menu, res, "LAN host")
		menu._lan._show(menu._lan._home)
		# ---- Store (B51-B56) ----
		menu._show(menu._store)
		menu._store.open()
		await process_frame
		await process_frame
		await process_frame
		_check_view(menu, res, "Store")
		_check_store(menu, res, vis)
		menu._store.close()
		# ---- Character Creator (B57-B58) ----
		menu._show(menu._avatar)
		menu._avatar.open(1)
		await process_frame
		await process_frame
		await process_frame
		_check_view(menu, res, "Creator")
		print("    creator-paneel: %s, creator-items: %s" % [str(menu._avatar._panel != null), str(menu._avatar._panel == null and menu._avatar._goods != null)])
		_check_creator(menu, res, vis)
		menu._avatar.open(0)
		await process_frame
		await process_frame
		_check_view(menu, res, "Characters")
	menu.queue_free()
	await process_frame
	print("UI SCALE %s fouten=%d" % ["OK" if _bad.is_empty() else "FOUT", _bad.size()])
	for m in _bad:
		print("  - " + m)
	quit(0 if _bad.is_empty() else 2)

func _tag(res: Vector2i) -> String:
	return "%dx%d" % [res.x, res.y]

func _rect(c: Control) -> Rect2:
	return c.get_global_transform() * Rect2(Vector2.ZERO, c.size)

func _inside(c: Control, box: Control, vis = null) -> bool:
	var r := _rect(c)
	if box != null:
		var br := _rect(box)
		if r.position.x < br.position.x - 1.0 or r.position.y < br.position.y - 1.0 or r.end.x > br.end.x + 1.0 or r.end.y > br.end.y + 1.0:
			return false
	if vis != null:
		if r.position.x < -1.0 or r.position.y < -1.0 or r.end.x > vis.x + 1.0 or r.end.y > vis.y + 1.0:
			return false
	return true

## Diepgaande controle: geen controle buiten het virtuele scherm en geen tekst kleiner dan 15 px.
func _check_view(menu: Control, res: Vector2i, label: String) -> void:
	var vis: Vector2 = root.get_visible_rect().size
	var stack: Array = [menu]
	var n_checked := 0
	var min_fs := 999
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is CanvasLayer or n is Window or n is SubViewport:
			continue
		if n is Control:
			var c: Control = n
			if not c.is_visible_in_tree():
				continue
			n_checked += 1
			var in_scroll := _in_scroll(c)
			if not in_scroll and c.size.x > 0.5 and c.size.y > 0.5:
				var r := _rect(c)
				if r.position.x < -0.6 or r.position.y < -0.6 or r.end.x > vis.x + 0.6 or r.end.y > vis.y + 0.6:
					_check(false, "%s/%s: %s '%s' valt buiten het scherm %s (scherm %.0fx%.0f)" % [_tag(res), label, c.get_class(), _name_of(c), str(r), vis.x, vis.y])
			if c is Label or c is BaseButton:
				if not (c is Label and c.text == ""):
					var fs: int = c.get_theme_font_size("font_size")
					min_fs = mini(min_fs, fs)
					if fs < UiScale.MIN_FONT:
						var key := "%s:%s" % [c.get_class(), c.get_theme_font("font").resource_path if c.has_theme_font_override("font") else ""]
						if not _seen_font_bad.has(key + str(fs)):
							_seen_font_bad[key + str(fs)] = true
							_check(false, "%s/%s: %s '%s' heeft lettergrootte %d (< 15): %s" % [_tag(res), label, c.get_class(), _name_of(c), fs, _text_of(c)])
		for ch in n.get_children():
			stack.append(ch)
	print("  [%s/%s] %d zichtbare controles, kleinste letter %d px" % [_tag(res), label, n_checked, min_fs])

func _text_of(c: Control) -> String:
	if c is Label:
		return c.text
	if c is Button:
		return c.text
	return ""

func _name_of(c: Control) -> String:
	var s := c.name
	if s == "" or s.begins_with("@"):
		var t := _text_of(c)
		if t != "":
			return t.left(24)
	return String(s)

func _in_scroll(c: Control) -> bool:
	var p := c.get_parent()
	while p != null:
		if p is ScrollContainer:
			return p != c
		p = p.get_parent()
	return false

func _all_controls(from: Node) -> Array:
	var out: Array = []
	var stack: Array = [from]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Control:
			out.append(n)
		for ch in n.get_children():
			stack.append(ch)
	return out

func _check_store(menu: Control, res: Vector2i, vis: Vector2) -> void:
	var s = menu._store
	var lr := _rect(s._left)
	var dr: Rect2 = _rect(s.detail)
	_check(lr.position.x >= 0.0 and lr.end.x <= vis.x and lr.position.y >= 0.0 and lr.end.y <= vis.y + 0.5, "%s: schap binnen het scherm %s" % [_tag(res), str(lr)])
	_check(dr.position.x >= 0.0 and dr.end.x <= vis.x and dr.position.y >= 0.0 and dr.end.y <= vis.y + 0.5, "%s: infopaneel binnen het scherm %s" % [_tag(res), str(dr)])
	_check(lr.end.x <= dr.position.x, "%s: schap en infopaneel overlappen niet" % _tag(res))
	var sc := _rect(s._scroll)
	var ch: float = float(Card.H)
	var pitch: float = ch + 8.0
	_check(absf(s._scroll.custom_minimum_size.y - sc.size.y) < 1.0, "%s: scrollhoogte volgt de rijhoogte (klasse %.0f, echt %.0f)" % [_tag(res), s._scroll.custom_minimum_size.y, sc.size.y])
	_check(absf(fmod(sc.size.y + 8.0, pitch)) < 1.0, "%s: scrollvlak is een heel aantal rijen hoog (%.0f bij pitch %.0f)" % [_tag(res), sc.size.y, pitch])
	# geen enkele kaart is half afgesneden: elke kaart is óf helemaal in het schapvlak, óf helemaal erbuiten
	var partial := 0
	var full_in := 0
	for c in s.cards:
		var r := _rect(c)
		var inter := r.intersection(sc)
		if inter.size.x > 0.5 and inter.size.y > 0.5:
			if absf(inter.size.y - r.size.y) > 1.0:
				partial += 1
			else:
				full_in += 1
	_check(partial == 0, "%s: %d itemkaarten half afgesneden onderin het schap" % [_tag(res), partial])
	_check(full_in >= 4, "%s: minstens vier hele itemkaarten zichtbaar (%d)" % [_tag(res), full_in])
	# tabs even hoog en leesbaar saldo
	var hs: Array = []
	for k in ["shop", "goals", "wheel"]:
		var b: Button = s._tabs[k]
		if b.visible:
			hs.append(int(round(b.size.y)))
	if hs.size() > 1:
		for h in hs:
			_check(absf(float(h) - float(hs[0])) <= 1.0, "%s: tabs ongelijke hoogte %s" % [_tag(res), str(hs)])
	# categorie-actieve knop: vaste hoogte en de tekst past (geen afgekapt label)
	for c in s._depts.get_children():
		if c is Button:
			_check(c.size.y >= 30.0 and c.size.y <= 40.0, "%s: categorieknop heeft consistente hoogte (%.0f)" % [_tag(res), c.size.y])
			break
	# infopaneel verticaal gecentreerd in de beschikbare ruimte
	var top_space: float = dr.position.y - (62.0)
	var bot_space: float = vis.y - 12.0 - dr.end.y
	_check(absf(top_space - bot_space) < 8.0 or dr.size.y >= vis.y - 62.0 - 12.0 - 2.0, "%s: infopaneel staat gecentreerd (boven %.0f, onder %.0f)" % [_tag(res), top_space, bot_space])

func _check_creator(menu: Control, res: Vector2i, vis: Vector2) -> void:
	var a = menu._avatar
	var lr := _rect(a._left)
	var mr := _rect(a._mood_box)
	_check(lr.position.x >= 0.0 and lr.position.y >= 0.0 and lr.end.y <= vis.y + 0.5, "%s: creator-linkerpaneel binnen het scherm %s" % [_tag(res), str(lr)])
	_check(mr.position.x >= 0.0 and mr.end.x <= vis.x + 0.5 and mr.position.y >= -0.5 and mr.end.y <= vis.y + 0.5, "%s: stemming-paneel binnen het scherm %s" % [_tag(res), str(mr)])
	var free_w: float = mr.position.x - lr.end.x
	_check(free_w >= 280.0, "%s: preview houdt ruimte tussen de panelen (%.0f px)" % [_tag(res), free_w])
	_check(lr.end.x <= mr.position.x, "%s: panelen overlappen elkaar niet" % _tag(res))
	if a._panel != null:
		var tabs: int = a._panel._tabs.size()
		var vis_tabs := 0
		for k in a._panel._tabs:
			if a._panel._tabs[k].is_visible_in_tree() and _inside(a._panel._tabs[k], a._left):
				vis_tabs += 1
		_check(vis_tabs == tabs, "%s: alle %d creator-sectietabs zichtbaar binnen het paneel (%d)" % [_tag(res), tabs, vis_tabs])
		var sl: Control = a._panel._sliders.values()[0] if not a._panel._sliders.is_empty() else null
		_check(sl != null, "%s: creator heeft schuiven" % _tag(res))
