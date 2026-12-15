extends CanvasLayer
## Naamplaatjes boven de spelers: klein donker glas met een gouden rand, naam (serif), stack en laatste actie.
## De laatste actie staat als label onder het plaatje ("Call 20", "Raise to 80", "Fold"); bij een nieuwe actie licht
## het plaatje kort op en springt het label even groter in beeld, zodat je ziet wie wat deed.
## Wie aan de beurt is krijgt een zacht pulserende gouden rand; wie gepast heeft vervaagt. 2D-overlay, dus
## altijd scherp en leesbaar, ook in tegenlicht. Positie volgt het hoofd van de speler via de camera.

const UiTheme = preload("ui_theme.gd")
const Mats = preload("materials.gd")
const TurnRing = preload("turn_ring.gd")

const ANCHOR_Y := 1.5          # boven het hoofd (stoel-lokaal; zitting 0,48 m), als er geen personage is
const HEAD_CLEAR := 0.2        # zoveel boven het midden tussen de ogen
const EDGE := 10.0

var view
var plates: Array = []         # per stoel: Dictionary
var _t := 0.0

func setup(p_view) -> void:
	view = p_view
	layer = 5
	var root := Control.new()
	root.name = "Plates"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	for i in view.seats.size():
		plates.append(_make_plate(root))
	# beurt-ring rond het plaatje: met beurttijd loopt hij leeg, zonder (bots) pulseert hij
	view.ctrl.turn_started.connect(func(seat: int, _h: bool, secs: float):
		if seat >= 0 and seat < plates.size():
			plates[seat]["ring"].start(secs))
	view.ctrl.turn_ended.connect(func(seat: int):
		if seat >= 0 and seat < plates.size():
			plates[seat]["ring"].stop())
	view.ctrl.hand_finished.connect(func(_r):
		for p in plates:
			p["ring"].stop())

func _make_plate(parent: Control) -> Dictionary:
	var holder := Control.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(holder)
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := UiTheme.glow_box(Color(0.035, 0.027, 0.032, 0.80), Color(UiTheme.GOLD_DIM, 0.9), Color(0, 0, 0, 0.45), 6, 1, 7, 9)
	sb.content_margin_top = 3
	sb.content_margin_bottom = 4
	panel.add_theme_stylebox_override("panel", sb)
	panel.custom_minimum_size.x = 104
	holder.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", -3)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(v)
	var name_l := Label.new()
	name_l.add_theme_font_override("font", Mats.heading(700))
	name_l.add_theme_font_size_override("font_size", 17)
	name_l.add_theme_color_override("font_color", UiTheme.CREAM)
	name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(name_l)
	var stack_l := Label.new()
	stack_l.add_theme_font_override("font", Mats.ui(500))
	stack_l.add_theme_font_size_override("font_size", 13)
	stack_l.add_theme_color_override("font_color", UiTheme.GOLD)
	stack_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(stack_l)
	# actie-label: klein pilletje onder het plaatje
	var pill := PanelContainer.new()
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var psb := UiTheme.box(Color(0.30, 0.07, 0.11, 0.92), Color(UiTheme.GOLD_DIM, 0.8), 1, 9, 8)
	psb.content_margin_top = 0
	psb.content_margin_bottom = 1
	pill.add_theme_stylebox_override("panel", psb)
	holder.add_child(pill)
	var ring := TurnRing.new()
	ring.radius = 9.0
	ring.width = 2.5
	holder.add_child(ring)
	var act_l := Label.new()
	act_l.add_theme_font_override("font", Mats.ui(600))
	act_l.add_theme_font_size_override("font_size", 14)
	act_l.add_theme_color_override("font_color", UiTheme.CREAM)
	act_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pill.add_child(act_l)
	pill.visible = false
	return {"holder": holder, "panel": panel, "sb": sb, "name": name_l, "stack": stack_l, "pill": pill, "psb": psb,
		"act": act_l, "ring": ring, "turn": false, "fade": 1.0, "fade_to": 1.0, "win": false, "shown": true, "last_act": "",
		"flash": 0.0}

## Een speler deed net iets: plaatje kort laten oplichten en het actielabel even groter laten opspringen.
func flash(i: int) -> void:
	if i < 0 or i >= plates.size():
		return
	var p: Dictionary = plates[i]
	p["flash"] = 1.0
	p["pop"] = true

## Tussenstand van het stack-getal (WinChips telt op terwijl de fiches binnenkomen).
func set_stack_text(i: int, text: String) -> void:
	if i >= 0 and i < plates.size():
		plates[i]["stack"].text = text

## Korte opbloei van het stack-getal en het plaatje: groter, lichter goud, een warme gloed (1 = gewoon, ~1,7 = grote pot).
func bloom(i: int, strength: float) -> void:
	if i < 0 or i >= plates.size():
		return
	var p: Dictionary = plates[i]
	p["bloom"] = maxf(float(p.get("bloom", 0.0)), strength)

## Werkt de inhoud bij. state: "normal", "turn", "folded", "out", "win". kind: soort actie (fold, call, raise, allin, ...)
## voor de kleur van het label.
func refresh(i: int, name: String, stack_text: String, action: String, state: String, visible_on: bool, kind := "") -> void:
	if i < 0 or i >= plates.size():
		return
	var p: Dictionary = plates[i]
	p["shown"] = visible_on and name != ""
	p["name"].text = name
	p["stack"].text = stack_text
	p["turn"] = state == "turn"
	p["win"] = state == "win"
	p["fade_to"] = 0.42 if (state == "folded" or state == "out") else 1.0
	var act := action
	if act != p["last_act"] or p.get("pop", false):
		p["last_act"] = act
		p["pill"].visible = act != ""
		if act != "":
			p["act"].text = act
			var pill: Control = p["pill"]
			pill.modulate.a = 0.0
			var tw := pill.create_tween()
			tw.tween_property(pill, "modulate:a", 1.0, 0.15)
			if p.get("pop", false):
				pill.scale = Vector2.ONE * 1.35
				tw.parallel().tween_property(pill, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	p["pop"] = false
	var psb: StyleBoxFlat = p["psb"]
	if state == "win":
		psb.bg_color = Color(0.80, 0.62, 0.26, 0.95)
		psb.border_color = UiTheme.GOLD_BRIGHT
		p["act"].add_theme_color_override("font_color", UiTheme.INK)
	elif kind == "allin" or action.to_lower().begins_with("all-in"):
		psb.bg_color = Color(0.45, 0.06, 0.10, 0.95)
		psb.border_color = UiTheme.GOLD
		p["act"].add_theme_color_override("font_color", UiTheme.GOLD_BRIGHT)
	elif kind == "bet" or kind == "raise":
		# inzetten en opzetten: warm goud, valt op
		psb.bg_color = Color(0.34, 0.22, 0.07, 0.95)
		psb.border_color = UiTheme.GOLD
		p["act"].add_theme_color_override("font_color", UiTheme.GOLD_BRIGHT)
	elif kind == "fold":
		psb.bg_color = Color(0.07, 0.06, 0.06, 0.85)
		psb.border_color = Color(UiTheme.GOLD_DIM, 0.4)
		p["act"].add_theme_color_override("font_color", Color(UiTheme.CREAM, 0.7))
	else:
		psb.bg_color = Color(0.09, 0.07, 0.07, 0.9)
		psb.border_color = Color(UiTheme.GOLD_DIM, 0.7)
		p["act"].add_theme_color_override("font_color", UiTheme.CREAM)
	p["name"].add_theme_color_override("font_color", UiTheme.GOLD_BRIGHT if state == "win" else UiTheme.CREAM)

func _process(delta: float) -> void:
	_t += delta
	if view == null or view.camera == null:
		return
	var cam: Camera3D = view.camera
	var vp_size: Vector2 = cam.get_viewport().get_visible_rect().size
	var cine: bool = view.cinema != null and view.cinema.active
	var vis: Array = []
	for i in plates.size():
		var p: Dictionary = plates[i]
		var holder: Control = p["holder"]
		var root: Node3D = view.seats[i]["root"]
		var want: bool = p["shown"] and root.visible and not cine
		var world: Vector3 = _anchor(i, root, delta)
		if not want or cam.is_position_behind(world):
			holder.visible = false
			continue
		holder.visible = true
		var sp := cam.unproject_position(world)
		var panel: Control = p["panel"]
		var sz: Vector2 = panel.get_combined_minimum_size()
		panel.size = sz
		var pos := sp - Vector2(sz.x * 0.5, sz.y)
		pos.x = clampf(pos.x, EDGE, vp_size.x - sz.x - EDGE)
		# niet onder de pot-/knoppenbalk bovenin (links en rechts), elders mag het plaatje hoger
		var top := _top_for(pos.x, sz.x, vp_size)
		pos.y = clampf(pos.y, top, vp_size.y - sz.y - 210.0)
		pos = _beside_head(p, cam, pos, sz, vp_size)
		holder.position = pos.round()
		var docked := sp.x < 0.0 or sp.x > vp_size.x    # stoel buiten beeld: plaatje aan de rand
		vis.append([holder, sz + Vector2(0, 18.0 if p["pill"].visible else 0.0), docked])
		var pill: Control = p["pill"]
		if pill.visible:
			var ps: Vector2 = pill.get_combined_minimum_size()
			pill.size = ps
			pill.pivot_offset = ps * 0.5
			pill.position = Vector2(round((sz.x - ps.x) * 0.5), sz.y - 3.0)
		p["flash"] = maxf(0.0, p["flash"] - delta / 1.4)
		# opbloei van het stack-getal bij winst (WinChips): even groter en lichter goud, dooft in ~1 s uit
		var bl: float = p.get("bloom", 0.0)
		var stack_l: Label = p["stack"]
		if bl > 0.0:
			bl = maxf(0.0, bl - delta / 0.9)
			p["bloom"] = bl
			var e := minf(bl, 1.0)
			stack_l.pivot_offset = stack_l.size * 0.5
			stack_l.scale = Vector2.ONE * (1.0 + 0.2 * e + 0.12 * clampf(bl - 1.0, 0.0, 1.0))
			stack_l.add_theme_color_override("font_color", UiTheme.GOLD.lerp(Color(1.0, 0.95, 0.8), e))
		elif stack_l.scale != Vector2.ONE:
			stack_l.scale = Vector2.ONE
			stack_l.add_theme_color_override("font_color", UiTheme.GOLD)
		# vervagen bij folden, gloed bij de beurt
		p["fade"] = lerpf(p["fade"], p["fade_to"], 1.0 - exp(-6.0 * delta))
		holder.modulate.a = p["fade"]
		var sb: StyleBoxFlat = p["sb"]
		var ring: Control = p["ring"]
		ring.position = Vector2(-4, -4)
		ring.size = sz + Vector2(8, 8)
		if p["turn"]:
			# aan de beurt: warmer glas, gouden gloed; de ring eromheen telt de tijd af (of pulseert)
			var pulse := 0.5 + 0.5 * sin(_t * 3.6)
			sb.bg_color = Color(0.16, 0.10, 0.05, 0.92)
			sb.border_color = UiTheme.GOLD
			sb.set_border_width_all(1)
			sb.shadow_color = Color(1.0, 0.78, 0.35, 0.28 + 0.14 * pulse)
			sb.shadow_size = 14
			if not ring.visible:
				ring.start(0.0)
		elif p["win"]:
			sb.border_color = UiTheme.GOLD_BRIGHT
			sb.set_border_width_all(2)
			sb.shadow_color = Color(1.0, 0.8, 0.4, 0.35 + 0.3 * minf(bl, 1.0))
			sb.shadow_size = 12 + int(12.0 * minf(bl, 1.6))
		elif p["flash"] > 0.0:
			# net iets gedaan: plaatje licht kort op (dooft in ~1,4 s uit)
			var fl: float = p["flash"]
			sb.border_color = Color(UiTheme.GOLD_DIM, 0.9).lerp(UiTheme.GOLD_BRIGHT, fl)
			sb.set_border_width_all(2 if fl > 0.4 else 1)
			sb.shadow_color = Color(0, 0, 0, 0.45).lerp(Color(1.0, 0.82, 0.45, 0.55), fl)
			sb.shadow_size = int(6 + 12 * fl)
		else:
			sb.border_color = Color(UiTheme.GOLD_DIM, 0.9)
			sb.set_border_width_all(1)
			sb.shadow_color = Color(0, 0, 0, 0.45)
			sb.shadow_size = 6
		if not p["turn"]:
			sb.bg_color = Color(0.035, 0.027, 0.032, 0.80).lerp(Color(0.18, 0.12, 0.05, 0.92), p["flash"])
			ring.visible = false

	_separate(vis, vp_size)
	_avoid_faces(vis, _face_rects(cam), vp_size)

## Plaatjes mogen elkaar niet overlappen (close-ups, stoelen aan de rand van het beeld): eerst zijwaarts uit elkaar
## duwen binnen het beeld, en wat dan nog overlapt een rij lager zetten. Plaatjes van stoelen buiten beeld blijven
## aan de rand staan (die schuiven alleen omlaag).
func _separate(vis: Array, vp_size: Vector2) -> void:
	if vis.size() < 2:
		return
	vis.sort_custom(func(a, b): return (a[0] as Control).position.x < (b[0] as Control).position.x)
	for it in 4:
		for k in range(1, vis.size()):
			var a: Control = vis[k - 1][0]
			var b: Control = vis[k][0]
			var ra := Rect2(a.position, vis[k - 1][1]).grow(4.0)
			var rb := Rect2(b.position, vis[k][1])
			if ra.intersects(rb) and not (vis[k - 1][2] and vis[k][2]):
				var push := ra.end.x - rb.position.x
				if vis[k - 1][2]:
					b.position.x += push
				elif vis[k][2]:
					a.position.x -= push
				else:
					a.position.x -= ceilf(push * 0.5)
					b.position.x += ceilf(push * 0.5)
		for v in vis:
			var c: Control = v[0]
			c.position.x = clampf(c.position.x, EDGE, vp_size.x - v[1].x - EDGE)
	for k in range(1, vis.size()):
		for m in k:
			var a2: Control = vis[m][0]
			var b2: Control = vis[k][0]
			if Rect2(a2.position, vis[m][1]).grow(3.0).intersects(Rect2(b2.position, vis[k][1])):
				b2.position.y = a2.position.y + vis[m][1].y + 4.0

## Ankerpunt boven het hoofd: het echte hoofd van het personage (zit iemand voorover of achterover, dan schuift het
## plaatje mee), zacht gevolgd zodat het niet met elke hoofdbeweging meewiebelt. Zonder personage: boven de stoel.
func _anchor(i: int, root: Node3D, delta: float) -> Vector3:
	var want := root.to_global(Vector3(0, ANCHOR_Y, 0))
	var actor = view.seats[i].get("actor")
	if actor != null and is_instance_valid(actor) and actor.visible and actor.rig != null:
		var hh: Node3D = actor.rig.head_holder
		if hh != null and hh.is_inside_tree():
			want = hh.global_position + Vector3(0, HEAD_CLEAR, 0)
			plates[i]["head"] = hh.global_position
			if i == 0:
				# eigen personage (alleen in het overzicht, camera erachter): plaatje op de rug, niet midden op de tafel
				want = hh.global_position - Vector3(0, 0.42, 0)
	var p: Dictionary = plates[i]
	if not p.has("anchor") or (p["anchor"] as Vector3).distance_to(want) > 0.6:
		p["anchor"] = want
	p["anchor"] = (p["anchor"] as Vector3).lerp(want, 1.0 - exp(-4.0 * delta))
	return p["anchor"]

## Moest het plaatje omlaag (camera dichtbij, hoofd tegen de bovenrand), dan niet over het gezicht: ernaast zetten.
func _beside_head(p: Dictionary, cam: Camera3D, pos: Vector2, sz: Vector2, vp_size: Vector2) -> Vector2:
	if not p.has("head") or cam.is_position_behind(p["head"]):
		return pos
	var head: Vector3 = p["head"]
	var hs := cam.unproject_position(head)
	var r := hs.distance_to(cam.unproject_position(head + cam.global_basis.y * 0.12))
	if not Rect2(pos, sz).intersects(Rect2(hs - Vector2(r, r * 1.3), Vector2(r * 2.0, r * 2.4))):
		return pos
	var right := hs.x + r * 1.1
	var left := hs.x - r * 1.1 - sz.x
	pos.x = right if right + sz.x <= vp_size.x - EDGE - 450.0 or left < EDGE else left
	pos.y = clampf(hs.y - sz.y * 0.5, _top_for(pos.x, sz.x, vp_size), vp_size.y - sz.y - 210.0)
	return pos

## Gezichten in beeld (schermrechthoeken van haar tot kin), van alle zichtbare personages.
func _face_rects(cam: Camera3D) -> Array:
	var out: Array = []
	for j in view.seats.size():
		var root: Node3D = view.seats[j]["root"]
		var actor = view.seats[j].get("actor")
		if not root.visible or actor == null or not is_instance_valid(actor) or not actor.visible or actor.rig == null:
			continue
		var hh: Node3D = actor.rig.head_holder
		if hh == null or not hh.is_inside_tree():
			continue
		var head: Vector3 = hh.global_position
		if cam.is_position_behind(head):
			continue
		var hs := cam.unproject_position(head)
		var r := hs.distance_to(cam.unproject_position(head + cam.global_basis.y * 0.12))
		out.append(Rect2(hs.x - r * 1.05, hs.y - r * 1.55, r * 2.1, r * 2.95))
	return out

## Laatste stap: een plaatje mag nooit een gezicht raken, ook niet in extreme close-ups of na het uit elkaar duwen.
## Raakt het er een, dan naar de dichtstbijzijnde vrije plek (rechts, links, boven of onder dat gezicht); is er
## nergens plek (gezicht vult het beeld), dan verdwijnt het plaatje zolang dat zo is.
func _avoid_faces(vis: Array, faces: Array, vp_size: Vector2) -> void:
	if faces.is_empty():
		return
	var placed: Array = []
	for v in vis:
		var c: Control = v[0]
		var sz: Vector2 = v[1]
		var rect := Rect2(c.position, sz)
		var hit := -1
		for f in faces.size():
			if (faces[f] as Rect2).intersects(rect):
				hit = f
				break
		if hit < 0:
			placed.append(rect)
			continue
		var fr: Rect2 = faces[hit]
		var cands := [
			Vector2(fr.end.x + 8.0, c.position.y), Vector2(fr.position.x - sz.x - 8.0, c.position.y),
			Vector2(c.position.x, fr.position.y - sz.y - 8.0), Vector2(c.position.x, fr.end.y + 8.0),
			Vector2(fr.end.x + 8.0, fr.end.y - sz.y), Vector2(fr.position.x - sz.x - 8.0, fr.end.y - sz.y),
		]
		var best := Vector2.INF
		var best_d := INF
		for cp in cands:
			var p: Vector2 = cp
			var top := _top_for(p.x, sz.x, vp_size)
			p.x = clampf(p.x, EDGE, vp_size.x - sz.x - EDGE)
			p.y = clampf(p.y, top, vp_size.y - sz.y - 210.0)
			var r2 := Rect2(p, sz)
			var ok := true
			for f2 in faces:
				if (f2 as Rect2).intersects(r2):
					ok = false
					break
			if ok:
				for q in placed:
					if (q as Rect2).grow(3.0).intersects(r2):
						ok = false
						break
			var d := p.distance_squared_to(c.position)
			if ok and d < best_d:
				best_d = d
				best = p
		if best == Vector2.INF:
			c.visible = false
		else:
			c.position = best.round()
			placed.append(Rect2(c.position, sz))

## Hoogste plek voor een plaatje: niet onder de pot-/knoppenbalk bovenin (links en rechts), elders mag het hoger.
static func _top_for(x: float, w: float, vp_size: Vector2) -> float:
	# pot (boven-midden) en iconknoppen (rechtsboven in het veilige HUD-vlak)
	var safe := UiTheme.safe_rect(vp_size)
	var cx := vp_size.x * 0.5
	if x + w > cx - 150.0 and x < cx + 150.0:
		return EDGE + 58.0
	if x + w > safe.end.x - 150.0:
		return EDGE + 50.0
	return EDGE + 6.0
