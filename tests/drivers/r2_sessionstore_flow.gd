extends SceneTree
## Driver (test_r2_sessionstore, headless): bouwt het echte hoofdmenu en de winkel op 1280x720 en 2560x1440 en
## controleert de tweede reviewpunten R2-095 t/m R2-108:
##  - hoofdmenu: één personagekaart (portret, naam, saldo, beheer) binnen het scherm (R2-097);
##  - New Session: stackregel You/Bots in BB, gegroepeerd tempo, Watch bij rustig spelen, past binnen het scherm (R2-099/102);
##  - winkel: filters op één rij, titel+prijs binnen de tegel, gekozen tegel volledig in beeld ook na een laat plaatje (R2-104/106),
##    zittende passtand-knoppen en layout (R2-108);
##  - nergens tekst kleiner dan 15 px en geen zichtbare knop/label buiten het venster.
## Exitcode 0 = goed, 2 = fouten.

const Session = preload("res://game/session.gd")
const Settings = preload("res://game/settings.gd")
const GameLog = preload("res://game/game_log.gd")
const Card = preload("res://scenes/store_card.gd")
const L = preload("res://scenes/store_logic.gd")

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
	create_timer(150.0).timeout.connect(func():
		print("R2 TIMEOUT")
		quit(3))
	await process_frame
	root.size = Vector2i(1280, 720)
	await process_frame
	await process_frame
	var menu = load("res://scenes/main.tscn").instantiate()
	root.add_child(menu)
	await create_timer(0.5).timeout
	for rr in [[1280, 720], [2560, 1440]]:
		var res := Vector2i(int(rr[0]), int(rr[1]))
		root.size = res
		await process_frame
		await process_frame
		await process_frame
		menu._layout_menu()
		await process_frame
		var vis: Vector2 = root.get_visible_rect().size
		var tag := "%dx%d" % [res.x, res.y]
		# ---- hoofdmenu: één kaart met portret, naam, saldo en beheer ----
		menu._show(menu._menu_box)
		await process_frame
		await process_frame
		_check_view(menu, tag, "hoofdmenu")
		var who = menu._who
		_check(who._card.is_visible_in_tree(), "%s: personagekaart zichtbaar" % tag)
		var cr := _rect(who._card)
		_check(cr.position.x >= -0.5 and cr.position.y >= -0.5 and cr.end.x <= vis.x + 0.5 and cr.end.y <= vis.y + 0.5, "%s: personagekaart binnen het scherm %s" % [tag, str(cr)])
		for c in [who._portrait, who._name, who._chips, who._switch, who._edit_btn, who._new, who._rename_btn, who._delete]:
			_check(c != null and who._card.is_ancestor_of(c), "%s: onderdeel staat in de ene kaart" % tag)
		_check(who._card.is_ancestor_of(who._portrait) and _inside(who._portrait, who._card), "%s: portret past in de kaart" % tag)
		# ---- New Session ----
		menu._show(menu._setup_box)
		await process_frame
		await process_frame
		_check_view(menu, tag, "New Session")
		var sm: Vector2 = menu._setup_box.get_combined_minimum_size()
		_check(sm.x <= vis.x - 16.0 and sm.y <= vis.y - 12.0, "%s: New Session past binnen de veilige marges (%.0fx%.0f in %.0fx%.0f)" % [tag, sm.x, sm.y, vis.x, vis.y])
		_check(menu._stack_players.text.contains("You 1,000 · 100 BB") and menu._stack_players.text.contains("Bots 1,000 · 100 BB"), "%s: stackregel toont You en Bots (was: %s)" % [tag, menu._stack_players.text])
		_check(menu._tempo_eff.text.contains("During your hand") and menu._tempo_eff.text.contains("After your fold"), "%s: tempo gegroepeerd (was: %s)" % [tag, menu._tempo_eff.text])
		_check(not menu._watch_btn.visible, "%s: Watch-knop hoort bij rustig spelen" % tag)
		menu._tempo_opt.select(1)
		menu._tempo_opt.item_selected.emit(1)
		await process_frame
		await process_frame
		_check(menu._watch_btn.visible and menu._tempo_eff.text.contains("keep watching"), "%s: rustig tempo toont Watch en keep watching" % tag)
		_check(_inside(menu._watch_btn, menu._setup_box), "%s: Watch-knop staat binnen het paneel" % tag)
		var sm2: Vector2 = menu._setup_box.get_combined_minimum_size()
		_check(sm2.y <= vis.y - 12.0, "%s: New Session past ook met Watch (%.0f in %.0f)" % [tag, sm2.y, vis.y])
		Session.after_fold = -1
		menu._tempo_opt.select(0)
		menu._tempo_opt.item_selected.emit(0)
		await process_frame
		_check_view(menu, tag, "New Session na rustig")
		# ---- winkel ----
		menu._show(menu._store)
		menu._store.open()
		await process_frame
		await process_frame
		await process_frame
		_check_view(menu, tag, "winkel")
		_check_store(menu, tag, vis)
		# laat plaatje: gekozen tegel blijft volledig in beeld
		var s = menu._store
		s.key(KEY_END)
		await process_frame
		await process_frame
		await process_frame
		_check_visible_card(s, tag, "na End")
		s.thumbs.made.emit(s.selected)
		await process_frame
		await process_frame
		await process_frame
		_check_visible_card(s, tag, "na laat plaatje")
		# zittende passtand
		s.select("outfit_f_gown")
		await process_frame
		await process_frame
		s.set_fit_seated(true)
		await process_frame
		await process_frame
		await process_frame
		_check(s._fit_panel.visible, "%s: passtandknoppen zichtbaar" % tag)
		_check(_inside(s._fit_panel, s._left), "%s: passtandknoppen staan binnen het linkpaneel" % tag)
		_check(s.stage.view == "fit" and s.stage.seated, "%s: passtand zittend (view %s)" % [tag, s.stage.view])
		var sr := _rect(s._scroll)
		var pitch: float = Card.H + 8.0
		_check(absf(fmod(sr.size.y + 8.0, pitch)) < 1.0, "%s: schap blijft een heel aantal rijen (%.0f bij %.0f)" % [tag, sr.size.y, pitch])
		_check_view(menu, tag, "winkel passtand")
		s.set_fit_seated(false)
		await process_frame
		await process_frame
		s.close()
		menu._show(menu._menu_box)
		await process_frame
	menu.queue_free()
	await process_frame
	print("R2 SESSIONSTORE %s fouten=%d" % ["OK" if _bad.is_empty() else "FOUT", _bad.size()])
	for m in _bad:
		print("  - " + m)
	quit(0 if _bad.is_empty() else 2)

func _rect(c: Control) -> Rect2:
	return c.get_global_transform() * Rect2(Vector2.ZERO, c.size)

func _inside(c: Control, box: Control) -> bool:
	if c == null or box == null:
		return false
	var r := _rect(c)
	var br := _rect(box)
	return r.position.x >= br.position.x - 1.2 and r.position.y >= br.position.y - 1.2 and r.end.x <= br.end.x + 1.2 and r.end.y <= br.end.y + 1.2

func _check_store(menu: Control, tag: String, vis: Vector2) -> void:
	var s = menu._store
	var lr := _rect(s._left)
	for b in [s._mine, s._fits, s._afford, s._sort]:
		_check(_inside(b, s._left), "%s: filter past in het linkpaneel %s" % [tag, str(_rect(b))])
	# titel en prijs binnen dezelfde zichtbare tegel
	var c = s.cards[0]
	var cr := _rect(c)
	var name_ok := false
	var price_ok := false
	var want_name: String = L.name_of(c.item)
	var want_price: String = L.num(L.price(c.item))
	for n in c.find_children("*", "Label", true, false):
		var l: Label = n
		var r := _rect(l)
		var within := r.position.y >= cr.position.y - 0.5 and r.end.y <= cr.end.y + 0.5 and r.position.x >= cr.position.x - 0.5 and r.end.x <= cr.end.x + 0.5
		if within and l.text == want_price:
			price_ok = true
		if within and l.text == want_name:
			name_ok = true
	_check(name_ok, "%s: naam '%s' staat binnen de tegel (boven %.0f, onder %.0f)" % [tag, want_name, cr.position.y, cr.end.y])
	_check(price_ok, "%s: prijs '%s' staat binnen dezelfde tegel" % [tag, want_price])

func _check_visible_card(s, tag: String, when: String) -> void:
	var i: int = s.index_of(s.selected)
	_check(i >= 0, "%s: gekozen tegel bestaat (%s)" % [tag, when])
	if i < 0:
		return
	var r := _rect(s.cards[i])
	var sr := _rect(s._scroll)
	var inter := r.intersection(sr)
	_check(inter.size.y >= r.size.y - 1.0 and r.position.y >= sr.position.y - 1.0 and r.end.y <= sr.end.y + 1.0, "%s: gekozen tegel volledig in beeld %s (kaart %.0f..%.0f, schap %.0f..%.0f)" % [tag, when, r.position.y, r.end.y, sr.position.y, sr.end.y])

func _check_view(menu: Control, tag: String, label: String) -> void:
	var vis: Vector2 = root.get_visible_rect().size
	var stack: Array = [menu]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is CanvasLayer or n is Window or n is SubViewport:
			continue
		if n is Control:
			var c: Control = n
			if not c.is_visible_in_tree():
				continue
			if not _in_scroll(c) and c.size.x > 0.5 and c.size.y > 0.5:
				var r := _rect(c)
				if r.position.x < -0.6 or r.position.y < -0.6 or r.end.x > vis.x + 0.6 or r.end.y > vis.y + 0.6:
					_check(false, "%s/%s: %s valt buiten het scherm %s (scherm %.0fx%.0f)" % [tag, label, _name_of(c), str(r), vis.x, vis.y])
			if c is Label or c is BaseButton:
				if not (c is Label and c.text == ""):
					var fs: int = c.get_theme_font_size("font_size")
					if fs < 15:
						var key := "%s:%s:%d" % [tag, label, fs]
						if not _seen_font_bad.has(key + _name_of(c)):
							_seen_font_bad[key + _name_of(c)] = true
							_check(false, "%s/%s: %s '%s' heeft lettergrootte %d (< 15)" % [tag, label, c.get_class(), _name_of(c), fs])
		for ch in n.get_children():
			stack.append(ch)

func _name_of(c: Control) -> String:
	if c is Label:
		return (c as Label).text.left(24)
	if c is BaseButton:
		return (c as Button).text.left(24)
	return String(c.name)

func _in_scroll(c: Control) -> bool:
	var p := c.get_parent()
	while p != null:
		if p is ScrollContainer:
			return p != c
		p = p.get_parent()
	return false
