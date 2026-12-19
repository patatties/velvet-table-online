extends CanvasLayer
## Naamplaatjes boven de spelers: klein donker glas met een gouden rand, naam (serif), stack en laatste actie.
## De laatste actie staat als label onder het plaatje ("Call 20", "Raise to 80", "Fold"); bij een nieuwe actie licht
## het plaatje kort op en springt het label even groter in beeld, zodat je ziet wie wat deed.
## Wie aan de beurt is krijgt een zacht pulserende gouden rand; wie gepast heeft vervaagt. 2D-overlay, dus
## altijd scherp en leesbaar, ook in tegenlicht. Positie volgt het hoofd van de speler via de camera.

const UiTheme = preload("ui_theme.gd")
const Mats = preload("materials.gd")
const TurnRing = preload("turn_ring.gd")
const ChipStack = preload("chip_stack.gd")
const Dims = preload("table_dims.gd")
const PkrSkin = preload("res://game/ui/pkr_skin.gd")

## Een opgetelde stack is klaar (zie count_stack).
signal stack_counted(seat: int)

const ANCHOR_Y := 1.5          # boven het hoofd (stoel-lokaal; zitting 0,48 m), als er geen personage is
const HEAD_CLEAR := 0.40        # zoveel boven het midden tussen de ogen; ruim boven hoed/kapsel (A5-A7)
const EDGE := 12.0              # veilige marge tot de schermrand (A32: min 12 px)
const PLATE_W := 92.0           # compact plaatje (A5)
const NAME_PX := 15             # naam (A5)
const STACK_PX := 13            # saldo (A5)
const BADGE_PX := 10            # D/SB/BB klein (A5)
const ACT_PX := 12              # actiepil (A5)
const BOT_CLOCK_MIN := 20.0     # seconden: de klok van een bot loopt minstens zo lang; een bot beslist veel sneller
const BASE_H := 1080.0
const ACT_HOLD_SECS := 2.0      # PKR/CLD-015: actie 2 s in het naamplaatje met groene gloed
const CLOCK_WARN_SECS := 5.0    # tijdsbalk: laatste 5 s rood
## CLD-015 gevraagde labels (PKR-termen; via een constante zodat het .pot-sjabloon Engels blijft).
const SHOW_LABEL := "TOONT"
const MUCK_LABEL := "NIET TONEN"

## Schaal van de naamplaatjes met de viewporthoogte (A31): 720p kleiner, 1440p iets groter. Buiten de boom (tests) 1.0.
func _ui_scale() -> float:
	if view == null or not is_inside_tree():
		return 1.0
	return clampf(get_viewport().get_visible_rect().size.y / BASE_H, 0.6, 1.8)

var view
var plates: Array = []         # per stoel: Dictionary
var _t := 0.0
var _leader_layer: Control
var _leaders: Array = []       # [van, naar, alpha]: lijntje van een uitgeweken plaatje naar het hoofd

func setup(p_view) -> void:
	view = p_view
	layer = 5
	var root := Control.new()
	root.name = "Plates"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_leader_layer = Control.new()
	_leader_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_leader_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_leader_layer.draw.connect(_draw_leaders)
	root.add_child(_leader_layer)
	for i in view.seats.size():
		plates.append(_make_plate(root))
	# beurt-ring rond het plaatje: met beurttijd loopt hij leeg, zonder (bots) pulseert hij; ook de tijdsbalk in het plaatje
	view.ctrl.turn_started.connect(_on_turn_started)
	view.ctrl.turn_ended.connect(_on_turn_ended)
	view.ctrl.hand_finished.connect(_on_hand_finished)
	# PKR: actie 2 s groot in het naamplaatje met groene gloed (CLD-015)
	if view.ctrl.has_signal("action_taken"):
		view.ctrl.action_taken.connect(_on_action)
	if view.ctrl.has_signal("show_choice"):
		view.ctrl.show_choice.connect(func(seat: int, shown: bool): show_choice(seat, shown))
	# PKR CLD-005: de controller-tikken zijn leidend voor de tijdbalk (basis + tijdbank, laatste 5 s rood).
	if view.ctrl.has_signal("turn_clock_tick"):
		view.ctrl.turn_clock_tick.connect(_on_turn_clock_tick)

func _on_turn_started(seat: int, _human: bool, secs: float) -> void:
	if seat < 0 or seat >= plates.size():
		return
	# bots hebben geen echte beurttijd: dezelfde klok als bij een mens laten lopen (loopt nooit af op het moment van
	# de actie, dus verraadt de uitkomst niet)
	var tt = view.ctrl.get("turn_time")
	var base: float = float(tt) if tt != null else 0.0
	var total: float = secs if secs > 0.0 else maxf(base, BOT_CLOCK_MIN)
	# Lokale mens: de controller bezit de klok (basis + tijdbank) en geeft turn_started(..., 0.0); gebruik de
	# echte resterende tijd zodat de balk de volledige beurt (20 s + bank) toont. Valt terug op turn_time als er
	# geen controller-klok loopt (bots, tests met een nep-controller).
	if secs <= 0.0 and view.ctrl.has_method("turn_clock_active") and view.ctrl.has_method("turn_clock_remaining") \
			and view.ctrl.turn_clock_active():
		var rem: float = float(view.ctrl.turn_clock_remaining())
		if rem > 0.0:
			total = rem
	plates[seat]["ring"].start(total)
	plates[seat]["clock_on"] = true
	plates[seat]["clock_total"] = total
	plates[seat]["clock_end_ms"] = Time.get_ticks_msec() + int(total * 1000.0)

## Tick van de controller-beurtklok: houd de tijdbalk exact gelijk met de controller (ook bij menu_pause/continue).
func _on_turn_clock_tick(seat: int, remaining: float, bank: float) -> void:
	if seat < 0 or seat >= plates.size():
		return
	var p: Dictionary = plates[seat]
	if not p.has("bar"):
		return
	var rem: float = maxf(remaining, 0.0)
	if not bool(p.get("clock_on", false)) or float(p.get("clock_total", 0.0)) <= 0.0:
		# eerste tik zonder (of vóór) turn_started: totale beurt = resterend bij begin (basis + bank)
		p["clock_total"] = rem if rem > 0.0 else maxf(float(bank), 1.0)
	p["clock_on"] = true
	p["clock_end_ms"] = Time.get_ticks_msec() + int(rem * 1000.0)
	_update_clock_bar(p)

func _on_turn_ended(seat: int) -> void:
	if seat < 0 or seat >= plates.size():
		return
	plates[seat]["ring"].stop()
	plates[seat]["clock_on"] = false
	if plates[seat].has("bar"):
		(plates[seat]["bar"] as Control).visible = false

func _on_hand_finished(_r) -> void:
	for p in plates:
		p["ring"].stop()
		p["clock_on"] = false
		if p.has("bar"):
			(p["bar"] as Control).visible = false

## Wordt aangeroepen als de controller een actie meldt: het naamplaatje toont die 2 s met groene gloed.
func _on_action(seat: int, entry: Dictionary) -> void:
	if seat < 0 or seat >= plates.size():
		return
	var kind: String = str(entry.get("t", ""))
	if kind == "" or kind.begins_with("post_"):
		return
	var p: Dictionary = plates[seat]
	p["act_override_kind"] = kind
	p["act_override"] = pk_action_text(kind, int(entry.get("amount", 0)), int(entry.get("to", 0)))
	p["act_hold_until"] = _t + ACT_HOLD_SECS
	p["act_expired"] = false
	p["expired_kind"] = ""
	p["act_glow"] = 1.0
	p["flash"] = 0.0
	_refresh_override_now(p, seat)

## Toont CHECK/CALL/FOLD/RAISE/ALL-IN (of TOONT/NIET TONEN bij het showdown-moment).
func _refresh_override_now(p: Dictionary, seat: int) -> void:
	if not p.has("args"):
		return
	var a: Array = p["args"]
	refresh(seat, a[0], a[1], a[2], a[3], a[4], a[5], a[6], a[7], a[8])

static func pk_action_text(kind: String, amount: int, to: int) -> String:
	match kind:
		"check": return "CHECK"
		"fold": return "FOLD"
		"call": return "CALL %s" % ChipStack.format_amount(amount) if amount > 0 else "CALL"
		"bet": return "RAISE %s" % ChipStack.format_amount(to if to > 0 else amount)
		"raise": return "RAISE TO %s" % ChipStack.format_amount(to if to > 0 else amount)
		"allin": return "ALL-IN"
		"show": return str(SHOW_LABEL).to_upper()
		"muck": return str(MUCK_LABEL).to_upper()
	return kind.to_upper()

## Showdown-keuze (toont / niet tonen): 2 s in het naamplaatje met groene gloed. Controller kan dit later aanroepen.
func show_choice(seat: int, shown: bool) -> void:
	if seat < 0 or seat >= plates.size():
		return
	var p: Dictionary = plates[seat]
	p["act_override_kind"] = "show" if shown else "muck"
	p["act_override"] = str(SHOW_LABEL).to_upper() if shown else str(MUCK_LABEL).to_upper()
	p["act_hold_until"] = _t + ACT_HOLD_SECS
	p["act_expired"] = false
	p["expired_kind"] = ""
	p["act_glow"] = 1.0
	p["flash"] = 0.0
	if p.has("args"):
		var a: Array = p["args"]
		refresh(seat, a[0], a[1], a[2], a[3], a[4], a[5], a[6], a[7], a[8])

func _tick(dt: float) -> void:
	_clock_tick(dt)

## Tijdstap voor de actie-houdtijd en de tijdsbalk (los van de 3D-projectie, zodat tests hem deterministisch kunnen sturen).
func _clock_tick(dt: float) -> void:
	_t += dt
	for i in plates.size():
		var p: Dictionary = plates[i]
		var until: float = float(p.get("act_hold_until", -1.0))
		if until >= 0.0 and _t >= until and not bool(p.get("act_expired", false)):
			p["act_expired"] = true
			p["expired_kind"] = str(p.get("act_override_kind", ""))
			p["act_glow"] = 0.0
			if p.has("pill"):
				(p["pill"] as Control).visible = false
		if p.has("bar") and bool(p.get("clock_on", false)):
			_update_clock_bar(p)

func _update_clock_bar(p: Dictionary) -> void:
	var bar_bg: Control = p["bar"]
	var fill: ColorRect = p["bar_fill"]
	var total: float = maxf(float(p.get("clock_total", 0.0)), 0.001)
	var left: float = maxf(0.0, (float(p.get("clock_end_ms", 0)) - Time.get_ticks_msec()) / 1000.0)
	var frac: float = clampf(left / total, 0.0, 1.0)
	bar_bg.visible = true
	fill.color = clock_color(left)
	var w: float = maxf(bar_bg.size.x, 40.0)
	fill.position = Vector2.ZERO
	fill.size = Vector2(round(w * frac), bar_bg.size.y if bar_bg.size.y > 0.0 else 3.0)
	p["clock_left"] = left

## Tijdsbalk-kleur: goudgeel, laatste 5 s rood.
static func clock_color(left_secs: float) -> Color:
	return Color(0.95, 0.28, 0.24) if left_secs <= CLOCK_WARN_SECS else Color(1.0, 0.84, 0.35)

static func _clock_frac(left: float, total: float) -> float:
	return clampf(left / maxf(total, 0.001), 0.0, 1.0)

## Resterende beurttijd van een stoel in seconden (of -1 als er geen klok loopt).
func seat_time_left(seat: int) -> float:
	if seat < 0 or seat >= plates.size():
		return -1.0
	var p: Dictionary = plates[seat]
	if not bool(p.get("clock_on", false)):
		return -1.0
	return maxf(0.0, (float(p.get("clock_end_ms", 0)) - Time.get_ticks_msec()) / 1000.0)

func _make_plate(parent: Control) -> Dictionary:
	var holder := Control.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(holder)
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# PKR: donkere glaspil met zilveren bevel-rand, compact boven de stoel.
	var sb := PkrSkin.glass(0.86, 5, 8, 2)
	sb.shadow_size = 5
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 2
	sb.content_margin_bottom = 3
	panel.add_theme_stylebox_override("panel", sb)
	panel.custom_minimum_size.x = PLATE_W
	holder.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", -4)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(v)
	var name_row := HBoxContainer.new()
	name_row.alignment = BoxContainer.ALIGNMENT_CENTER
	name_row.add_theme_constant_override("separation", 5)
	name_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(name_row)
	# dealerknop / kleine blind / grote blind als rond label naast de naam
	var badge := PanelContainer.new()
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var bsb := PkrSkin.pill_box(Color(0.85, 0.88, 0.91, 0.96), PkrSkin.SILVER_BRIGHT, 9, 5, 0)
	bsb.content_margin_top = 0
	bsb.content_margin_bottom = 0
	badge.add_theme_stylebox_override("panel", bsb)
	var badge_l := Label.new()
	badge_l.add_theme_font_override("font", Mats.ui(700))
	badge_l.add_theme_font_size_override("font_size", BADGE_PX)
	badge_l.add_theme_color_override("font_color", UiTheme.INK)
	badge.add_child(badge_l)
	badge.visible = false
	name_row.add_child(badge)
	var name_l := Label.new()
	name_l.add_theme_font_override("font", PkrSkin.caps_font(600, 0.5))
	name_l.add_theme_font_size_override("font_size", NAME_PX)
	name_l.add_theme_color_override("font_color", PkrSkin.WHITE)
	name_l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	name_l.add_theme_constant_override("shadow_offset_y", 1)
	name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_row.add_child(name_l)
	var stack_l := Label.new()
	stack_l.add_theme_font_override("font", Mats.ui(600))
	stack_l.add_theme_font_size_override("font_size", STACK_PX)
	stack_l.add_theme_color_override("font_color", PkrSkin.SILVER_BRIGHT)
	stack_l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	stack_l.add_theme_constant_override("outline_size", 3)
	stack_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(stack_l)
	# tijdsbalk in het naamplaatje (beurtklok): goudgeel, laatste 5 s rood (CLD-015)
	var bar := Control.new()
	bar.name = "TimeBar"
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.custom_minimum_size = Vector2(0, 3)
	bar.visible = false
	v.add_child(bar)
	var bar_bg := ColorRect.new()
	bar_bg.color = Color(0, 0, 0, 0.55)
	bar_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bar.add_child(bar_bg)
	var bar_fill := ColorRect.new()
	bar_fill.color = Color(1.0, 0.84, 0.35)
	bar_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(bar_fill)
	# actie-label: klein pilletje onder het plaatje, altijd vast aan het plaatje (A8/A9)
	var pill := PanelContainer.new()
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var psb := PkrSkin.button_box(Color(PkrSkin.GLASS, 0.92), PkrSkin.SILVER_EDGE, 7, 6, 0)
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
	act_l.add_theme_font_size_override("font_size", ACT_PX)
	act_l.add_theme_color_override("font_color", UiTheme.CREAM)
	act_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pill.add_child(act_l)
	pill.visible = false
	return {"holder": holder, "panel": panel, "sb": sb, "name": name_l, "stack": stack_l, "bar": bar, "bar_bg": bar_bg, "bar_fill": bar_fill,
		"clock_on": false, "clock_total": 0.0, "clock_end_ms": 0, "clock_left": -1.0,
		"act_hold_until": -1.0, "act_override": "", "act_override_kind": "", "act_expired": false, "expired_kind": "", "act_glow": 0.0,
		"badge": badge, "badge_l": badge_l, "bsb": bsb, "stack_val": -1, "counting": false, "pill": pill, "psb": psb,
		"act": act_l, "ring": ring, "turn": false, "fade": 1.0, "fade_to": 1.0, "win": false, "shown": true, "last_act": "",
		"flash": 0.0}

## Een speler deed net iets: plaatje kort laten oplichten en het actielabel even groter laten opspringen.
func flash(i: int) -> void:
	if i < 0 or i >= plates.size():
		return
	var p: Dictionary = plates[i]
	p["flash"] = 1.0
	p["pop"] = true

## Laat het stackgetal van een stoel geanimeerd oplopen naar `to` (bv. na winst, parallel aan de fiches-animatie).
## Tijdens het tellen laat refresh() het getal met rust; aan het eind staat de echte waarde en komt `stack_counted`.
## `from` < 0: begin bij wat nu getoond wordt.
func count_stack(i: int, to: int, secs := 1.2, from := -1) -> void:
	if i < 0 or i >= plates.size():
		return
	var p: Dictionary = plates[i]
	var start: int = from if from >= 0 else maxi(int(p["stack_val"]), 0)
	if p.get("count_tw") != null and (p["count_tw"] as Tween).is_valid():
		(p["count_tw"] as Tween).kill()
	if _is_own_human(i):
		# R2-029: één waarde voor alle saldi: het eigen plaatje zet meteen het eindsaldo neer (zoals het kaartpaneel).
		p["counting"] = false
		p["stack_val"] = to
		p["stack"].text = ChipStack.format_amount(to)
		stack_counted.emit(i)
		return
	# R2-042: geen onverklaarde tussenstanden (994). De hoofdwaarde blijft op het oude saldo staan en wisselt pas bij
	# de afrekening van oud naar nieuw; een los "+95" animeert intussen naar de stack toe.
	p["counting"] = true
	p["stack"].text = ChipStack.format_amount(start)
	var holder: Control = p["holder"]
	if p.has("delta_l") and is_instance_valid(p["delta_l"]):
		(p["delta_l"] as Node).queue_free()
	var d: int = to - start
	var dl: Label = null
	if d != 0:
		dl = Label.new()
		dl.text = ("+%s" if d > 0 else "−%s") % ChipStack.format_amount(absi(d))
		dl.add_theme_font_override("font", Mats.ui(700))
		dl.add_theme_font_size_override("font_size", int(round(14 * _ui_scale())))
		dl.add_theme_color_override("font_color", UiTheme.GOLD_BRIGHT)
		dl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
		dl.add_theme_constant_override("outline_size", 3)
		dl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		dl.position = Vector2(holder.size.x * 0.5 - 16.0, 6.0)
		holder.add_child(dl)
		p["delta_l"] = dl
	var tw: Tween = holder.create_tween()
	p["count_tw"] = tw
	if dl != null:
		tw.tween_property(dl, "position:y", dl.position.y - 20.0, maxf(secs, 0.05)).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_property(dl, "modulate:a", 0.0, maxf(secs, 0.05)).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	else:
		tw.tween_interval(maxf(secs, 0.05))
	tw.tween_callback(func():
		p["counting"] = false
		p["stack_val"] = to
		p["stack"].text = ChipStack.format_amount(to)
		if dl != null and is_instance_valid(dl):
			dl.queue_free()
		stack_counted.emit(i))

func is_counting(i: int) -> bool:
	return i >= 0 and i < plates.size() and plates[i]["counting"]

## Is dit de eigen (menselijke) stoel? R2-029: die toont hetzelfde eindsaldo als het kaartpaneel, zonder tussentelling.
func _is_own_human(i: int) -> bool:
	if view == null or view.get("ctrl") == null:
		return false
	var c = view.ctrl
	return c.get("human_controlled") == true and c.get("human_seat") != null and int(c.human_seat) == i

## R2-030/R2-042: een stoel-ID die nog op zijn fiches wacht (ze zitten nog in de hand of moeten landen).
func _seat_pending(i: int) -> bool:
	if view == null or view.get("seats") == null or i < 0 or i >= view.seats.size():
		return false
	var w: Dictionary = view.seats[i].get("wait", {})
	return int(w.get("stack", 0)) > 0 and int(w.get("bet", 0)) > 0

## Korte opbloei van het stack-getal en het plaatje: groter, lichter goud, een warme gloed (1 = gewoon, ~1,7 = grote pot).
func bloom(i: int, strength: float) -> void:
	if i < 0 or i >= plates.size():
		return
	var p: Dictionary = plates[i]
	p["bloom"] = maxf(float(p.get("bloom", 0.0)), strength)

## Gevouwen of uitgezeten plaatjes zijn gedimd, maar de tekst ("Fold", "Sitting out") moet leesbaar blijven.
const FADE_DIM := 0.8
const FOLD_DIM := 0.55       # gevouwen: ingeklapte naamstrook, duidelijk minder aanwezig dan wie nog meedoet
const OUT_DIM := 0.5         # uitgeschakeld: idem

## Werkt de inhoud bij. state: "normal", "turn", "folded", "out", "win". kind: soort actie (fold, call, raise, allin, ...)
## voor de kleur van het label.
## badge: "D" (dealerknop), "SB", "BB", "D/SB" (heads-up) of "". status: vaste tekst als er geen actie is (bv.
## "All-in", "Sitting out"). stack_val: het bedrag zelf (voor count_stack).
func refresh(i: int, name: String, stack_text: String, action: String, state: String, visible_on: bool, kind := "",
		badge := "", status := "", stack_val := -1) -> void:
	if i < 0 or i >= plates.size():
		return
	var p: Dictionary = plates[i]
	p["shown"] = visible_on and name != ""
	p["name"].text = name
	p["stack_val"] = stack_val
	p["args"] = [name, stack_text, action, state, visible_on, kind, badge, status, stack_val]
	var own_human := _is_own_human(i)
	# R2-029: alle saldoweergaven tonen dezelfde waarde. De eigen stoel gebruikt het echte eindsaldo, net als het
	# kaartpaneel, en telt niet met een tussenstand mee.
	if own_human and stack_val >= 0:
		if p.get("counting", false):
			if p.get("count_tw") != null and (p["count_tw"] as Tween).is_valid():
				(p["count_tw"] as Tween).kill()
			p["counting"] = false
		stack_text = ChipStack.format_amount(stack_val)
	var sitting := state == "out"
	var folded := state == "folded"
	# PKR: een verse actie staat 2 s met groene gloed in het naamplaatje (ook bij fold, i.p.v. de compacte strook).
	var holding: bool = _t < float(p.get("act_hold_until", -1.0)) and str(p.get("act_override", "")) != ""
	var folded_style: bool = folded and not holding
	var sc := _ui_scale()
	# een uitgeschakelde of gevouwen speler: klein en stil plaatje (leesbaar, maar het neemt geen ruimte in)
	p["name"].add_theme_font_size_override("font_size", int(round((12 if (sitting or folded_style) else NAME_PX) * sc)))
	(p["panel"] as Control).custom_minimum_size.x = 0.0 if (sitting or folded_style) else round(PLATE_W * sc)
	p["badge_l"].add_theme_font_size_override("font_size", int(round(BADGE_PX * sc)))
	var sl: Label = p["stack"]
	if sitting:
		# geen fiches meer: geen "0" maar een rustig, gedimd "Sitting out"
		sl.text = tr("Sitting out")
		sl.add_theme_font_size_override("font_size", int(round(11 * sc)))
		sl.add_theme_color_override("font_color", Color(UiTheme.CREAM, 0.92))
		sl.add_theme_constant_override("outline_size", 0)
	elif folded_style:
		# gevouwen: discrete naamstrook; saldo klein en gedimd (blijft afleesbaar)
		sl.add_theme_font_size_override("font_size", int(round(10 * sc)))
		sl.add_theme_color_override("font_color", Color(UiTheme.CREAM, 0.55))
		sl.add_theme_constant_override("outline_size", 0)
		if not p["counting"]:
			sl.text = stack_text
	else:
		sl.add_theme_font_size_override("font_size", int(round(STACK_PX * sc)))
		sl.add_theme_color_override("font_color", PkrSkin.SILVER_BRIGHT)
		sl.add_theme_constant_override("outline_size", 3)
		if not p["counting"]:
			sl.text = stack_text
	var bd: Control = p["badge"]
	bd.visible = badge != ""
	if badge != "":
		p["badge_l"].text = badge
		var bsb: StyleBoxFlat = p["bsb"]
		bsb.bg_color = Color(0.88, 0.91, 0.94) if badge.begins_with("D") else (Color(0.55, 0.72, 0.95) if badge == "SB" else Color(0.95, 0.72, 0.36))
	# R2-008: de eigen stoel blijft neutraal; de eigen beurtfocus is de actiebalk (en het bovenste vak).
	# CLD-015: wie aan de beurt is krijgt een goudgele rand (ook het eigen plaatje in het bovenaanzicht).
	p["turn"] = state == "turn" and not own_human
	p["win"] = state == "win"
	p["fade_to"] = FOLD_DIM if folded_style else (OUT_DIM if sitting else 1.0)
	var act := (action if action != "" else status) if not sitting else ""
	# aan de beurt: niet de vorige actie laten staan (bv. "Check" terwijl er inmiddels een inzet ligt), maar
	# "To act" of de prijs die je moet betalen (review VT-019).
	if state == "turn" and not sitting and not own_human:
		act = _turn_text(i)
		kind = "turn"
	# 2-s actie (CHECK/CALL/FOLD/RAISE/TOONT/NIET TONEN) wint van de gewone status; daarna verdwijnt hij weer.
	if holding:
		act = str(p.get("act_override", ""))
		kind = str(p.get("act_override_kind", kind))
	elif bool(p.get("act_expired", false)):
		if str(p.get("expired_kind", "")) == kind:
			act = ""
		else:
			p["act_expired"] = false
	elif float(p.get("act_hold_until", -1.0)) >= 0.0 and _t >= float(p.get("act_hold_until", -1.0)):
		p["act_expired"] = true
		p["expired_kind"] = str(p.get("act_override_kind", ""))
		act = ""
	# R2-030: een nieuwe actie verschijnt pas als de fiches van de stapel zijn (de bedragen kloppen dan ook).
	var pending := _seat_pending(i)
	p["pending_act"] = pending
	if pending and not holding:
		act = ""
	if act != p["last_act"] or p.get("pop", false):
		p["last_act"] = act
		var was_vis: bool = p["pill"].visible
		# A8: een gevouwen speler heeft geen los "Fold"-label meer op het vilt; alleen de compacte naamstrook.
		# CLD-015: tijdens de 2-s actie (ook FOLD) staat het wel in het naamplaatje.
		p["pill"].visible = act != "" and (not folded or holding)
		if act != "":
			p["act"].text = act
			# een lange handnaam met kickers ("Two Pair, Jacks and Threes, Queen kicker") iets kleiner, zodat het plaatje niet te breed wordt
			var fs := ACT_PX if act.length() <= 30 else 10
			if folded_style:
				fs = 10
			fs = int(round(fs * _ui_scale()))
			p["act"].add_theme_font_size_override("font_size", fs)
			var pill: Control = p["pill"]
			if not was_vis and pill.visible:
				# alleen infaden als de pil net verschijnt; bij een tekstwissel binnen dezelfde pil geen 1-frame flikkering (D93)
				pill.modulate.a = 0.0
				var tw := pill.create_tween()
				tw.tween_property(pill, "modulate:a", 1.0, 0.12)
			elif pill.visible:
				pill.modulate.a = 1.0
			if p.get("pop", false) and pill.visible:
				pill.scale = Vector2.ONE * 1.12
				var tw2 := pill.create_tween()
				tw2.tween_property(pill, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	p["pop"] = false
	var psb: StyleBoxFlat = p["psb"]
	if holding:
		# groene gloed bij een verse actie
		psb.bg_color = Color(0.07, 0.24, 0.12, 0.96)
		psb.border_color = Color(0.36, 0.92, 0.46)
		p["act"].add_theme_color_override("font_color", Color(0.93, 1.0, 0.95))
	elif state == "win":
		psb.bg_color = Color(0.80, 0.62, 0.26, 0.95)
		psb.border_color = PkrSkin.SILVER_BRIGHT
		p["act"].add_theme_color_override("font_color", Color(0.05, 0.06, 0.07))
	elif kind == "turn":
		psb.bg_color = Color(PkrSkin.TEAL_DARK, 0.95)
		psb.border_color = PkrSkin.TEAL_BRIGHT
		p["act"].add_theme_color_override("font_color", PkrSkin.SILVER_BRIGHT)
	elif kind == "allin" or act.to_lower().begins_with("all-in"):
		psb.bg_color = Color(PkrSkin.RED, 0.95)
		psb.border_color = PkrSkin.SILVER_BRIGHT
		p["act"].add_theme_color_override("font_color", PkrSkin.WHITE)
	elif kind == "bet" or kind == "raise":
		psb.bg_color = Color(PkrSkin.TEAL, 0.9)
		psb.border_color = PkrSkin.TEAL_BRIGHT
		p["act"].add_theme_color_override("font_color", PkrSkin.WHITE)
	elif kind == "fold":
		psb.bg_color = Color(PkrSkin.GLASS_DEEP, 0.8)
		psb.border_color = Color(PkrSkin.SILVER_DIM, 0.5)
		p["act"].add_theme_color_override("font_color", Color(PkrSkin.MUTED, 0.8))
	else:
		psb.bg_color = Color(PkrSkin.GLASS, 0.92)
		psb.border_color = PkrSkin.SILVER_EDGE
		p["act"].add_theme_color_override("font_color", PkrSkin.WHITE)
	p["name"].add_theme_color_override("font_color", PkrSkin.WHITE if not folded else Color(PkrSkin.MUTED, 0.85))
	# eigen plaatje zuid: teal accentrand zodat je eigen stoel herkenbaar is
	var pnl_sb: StyleBoxFlat = p["sb"]
	pnl_sb.border_color = PkrSkin.TEAL_BRIGHT if own_human else PkrSkin.SILVER_EDGE

## Tekst onder een plaatje als die speler aan de beurt is: "To act", of de prijs die hij moet betalen.
func _turn_text(i: int) -> String:
	var to_call := 0
	var c = view.ctrl if view != null else null
	if c != null and c.get("disp_bet") != null:
		var db: Array = c.disp_bet
		var hi := 0
		for b in db:
			hi = maxi(hi, int(b))
		var mine: int = int(db[i]) if i >= 0 and i < db.size() else 0
		to_call = maxi(0, hi - mine)
	if to_call > 0:
		return TranslationServer.translate("To call %s") % ChipStack.format_amount(to_call)
	return TranslationServer.translate("To act")

## Het ontwijken (gezichten, lijven, ringzoeken; in het bovenaanzicht ook de tafel-polygoon) kost tot enkele ms CPU per frame; het draait daarom
## om de AVOID_EVERY frames. Tussendoor krijgen de plaatjes hun vorige plek, zolang hun eigen plek nauwelijks verschoof.
const AVOID_EVERY := 4
var _label_rects: Array = []     # schermrechthoeken van de zwevende inzetgetallen (laatste avoid-ronde)
var _faces: Array = []           # gezichtsrechthoeken van de laatste avoid-ronde
var _avoid_frame := 0
var _avoid_dt := 0.0
var _body_dt := 0.0
var _dealer_rest := {}          # zie rest_head
var _avoid_cache := {}          # holder -> [plek vóór het ontwijken, plek erna, zichtbaar]

func _reuse_avoid(vis: Array) -> bool:
	if vis.size() != _avoid_cache.size():
		return false
	for v in vis:
		var hc: Control = v[0]
		var e = _avoid_cache.get(hc)
		if e == null or (e[0] as Vector2).distance_to(hc.position) > 6.0:
			return false
	for v in vis:
		var e: Array = _avoid_cache[v[0]]
		(v[0] as Control).position = e[1]
		(v[0] as Control).visible = e[2]
	return true

func _process(delta: float) -> void:
	_clock_tick(delta)
	if view == null or view.camera == null:
		return
	var cam: Camera3D = view.camera
	var vp_size: Vector2 = cam.get_viewport().get_visible_rect().size
	var cine: bool = view.cinema != null and view.cinema.active
	# in het win-shot blijft het plaatje van de winnaar staan: je ziet zijn stack oplopen ("wins X") terwijl de fiches landen
	var cine_seat: int = view.cinema.shot_seat if (cine and view.cinema._kind in ["win", "reward"]) else -1
	var close: bool = view.close_up()
	# R2-030: een actie die op zijn fiches wachtte, verschijnt zodra de fiches van de stapel zijn (bedragen kloppen dan).
	for i in plates.size():
		var pp: Dictionary = plates[i]
		if pp.get("pending_act", false) and not _seat_pending(i) and pp.has("args") and i < view.seats.size():
			var a: Array = pp["args"]
			refresh(i, a[0], a[1], a[2], a[3], a[4], a[5], a[6], a[7], a[8])
	_guard_bet_labels(cam, vp_size)
	var vis: Array = []
	for i in plates.size():
		var p: Dictionary = plates[i]
		var holder: Control = p["holder"]
		var root: Node3D = view.seats[i]["root"]
		var want: bool = p["shown"] and root.visible and (not cine or i == cine_seat)
		var world: Vector3 = _anchor(i, root, delta)
		if close and not view.close_hands.has(i):
			want = false      # runout dichtbij: alleen wie nog meedoet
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
		pos.x = _past_bar(pos, sz, vp_size.x, UiTheme.safe_rect(vp_size).end.x)
		var top := _top_for(pos.x, sz.x, vp_size)
		pos.y = clampf(pos.y, top, vp_size.y - sz.y - 210.0)
		pos = _beside_head(p, cam, pos, sz, vp_size)
		var dock: Rect2 = _own_dock() if i == 0 and view.overview and not cine and not close else Rect2()
		# een brede handnaam (pill) steekt voorbij het plaatje uit: de holder is zo breed als beide, het plaatje staat erin gecentreerd
		if p["pill"].visible:
			var act := _pill_text(p["last_act"], view.overview and not close)
			if p["act"].text != act:
				p["act"].text = act
		var pill_sz: Vector2 = (p["pill"] as Control).get_combined_minimum_size() if p["pill"].visible else Vector2.ZERO
		var pill_w := pill_sz.x
		var pad := maxf(0.0, (pill_w - sz.x) * 0.5)
		(p["panel"] as Control).position = Vector2(pad, 0.0)
		pos.x -= pad
		if dock.size.x > 0.0:
			pos = Vector2(dock.end.x + HAND_GAP, dock.position.y)      # bovenaanzicht: het eigen plaatje hoort naast het eigen kaartpaneel
		holder.position = pos.round()
		var docked := sp.x < 0.0 or sp.x > vp_size.x    # stoel buiten beeld: plaatje aan de rand
		var head_s := Vector2.INF
		if p.has("head") and not cam.is_position_behind(p["head"]):
			head_s = cam.unproject_position(p["rest"])
			# R2-086: tijdens een snelle camerawissel blijft het leider-anker bij de stoel staan (laatst rustige
			# projectie); pas als het beeld stilstaat (_calm) volgt het de nieuwe projectie.
			if _calm > CAM_CALM or not p.has("lead_s") or not p.has("rest"):
				p["lead_s"] = cam.unproject_position((p["head"] as Vector3) - cam.global_basis.y * 0.30)      # schouder: het lijntje eindigt niet in het gezicht
				p["lead_rest"] = p["rest"]
		vis.append([holder, Vector2(sz.x + 2.0 * pad, sz.y + (maxf(18.0, pill_sz.y - 3.0) if p["pill"].visible else 0.0)), docked, p, head_s, _last_spot(p, head_s if _calm > CAM_CALM else Vector2.INF), i])
		var pill: Control = p["pill"]
		if pill.visible:
			var ps: Vector2 = pill.get_combined_minimum_size()
			pill.size = ps
			pill.pivot_offset = ps * 0.5
			pill.position = Vector2(round((sz.x - ps.x) * 0.5 + pad), sz.y - 3.0)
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
			stack_l.add_theme_color_override("font_color", UiTheme.GOLD_BRIGHT.lerp(Color(1.0, 0.95, 0.8), e))
		elif stack_l.scale != Vector2.ONE:
			stack_l.scale = Vector2.ONE
			stack_l.add_theme_color_override("font_color", UiTheme.GOLD_BRIGHT)
		# vervagen bij folden, gloed bij de beurt
		p["fade"] = lerpf(p["fade"], p["fade_to"], 1.0 - exp(-6.0 * delta))
		holder.modulate.a = p["fade"] * float(p.get("amul", 1.0))
		var sb: StyleBoxFlat = p["sb"]
		var ring: Control = p["ring"]
		ring.position = Vector2(pad - 4.0, -4)
		ring.size = sz + Vector2(8, 8)
		# de ring (focusrand) moet om het hele blok heen: plaatje én het actielabel eronder, met ruimte voor de gloed.
		# Anders snijdt de onderrand door de actietekst (review VT-018).
		var rr := ring_rect(sz, pill_sz, p["pill"].visible)
		ring.position = rr.position
		ring.size = rr.size
		if p["turn"]:
			# aan de beurt: warmer glas, goudgele gloed; de ring eromheen telt de tijd af (of pulseert)
			var pulse := 0.5 + 0.5 * sin(_t * 3.6)
			sb.bg_color = Color(0.16, 0.10, 0.05, 0.92)
			sb.border_color = Color(1.0, 0.85, 0.30)
			sb.set_border_width_all(1)
			sb.shadow_color = Color(1.0, 0.80, 0.32, 0.28 + 0.14 * pulse)
			sb.shadow_size = 14
			if not ring.visible:
				ring.start(0.0)
		elif _t < float(p.get("act_hold_until", -1.0)) and str(p.get("act_override", "")) != "":
			# PKR: verse actie 2 s met groene gloed (CLD-015)
			sb.border_color = Color(0.36, 0.92, 0.46)
			sb.set_border_width_all(2)
			sb.shadow_color = Color(0.30, 0.90, 0.42, 0.48)
			sb.shadow_size = 12
			sb.bg_color = Color(0.05, 0.14, 0.08, 0.94)
			ring.visible = false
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
			var act_holding: bool = _t < float(p.get("act_hold_until", -1.0)) and str(p.get("act_override", "")) != ""
			if not act_holding:
				sb.bg_color = Color(0.016, 0.037, 0.030, 0.82).lerp(Color(0.18, 0.12, 0.05, 0.92), p["flash"])
			ring.visible = false

	var over: bool = view.overview and not cine
	var ct := cam.global_transform
	var flying := _fly >= 0.0
	if _flight([over, cine, close], ct, delta):
		_cam_last = ct
		_calm = 0.0
		for v in vis:
			var pf: Dictionary = v[3]
			pf["amul"] = maxf(0.0, float(pf.get("amul", 1.0)) - delta / FLY_OUT)
			(v[0] as Control).modulate.a = float(pf["fade"]) * float(pf["amul"])
		_leaders.clear()
		_leader_layer.queue_redraw()
		return
	if close:
		_by_hands(vis, cam, vp_size)
	else:
		_separate(vis, vp_size)
	_calm = _calm + delta if ct.origin.distance_to(_cam_last.origin) < 0.004 and ct.basis.z.distance_to(_cam_last.basis.z) < 0.002 else 0.0
	if flying:
		_calm = CAM_CALM + 0.01      # het beeld staat: de eerste plek is meteen de vaste plek
	_cam_last = ct
	_avoid_frame += 1
	if close:
		_avoid_cache.clear()
		_faces = _face_rects(cam, true)
	elif _avoid_frame % AVOID_EVERY != 0 and _reuse_avoid(vis):
		_avoid_dt += delta       # de zoekstap (duur: gezichten, lijven, polygoon) niet elk frame; tussendoor de vorige plekken
	else:
		# stoelcamera: de vasthoudtijd telt gewoon door; in het bovenaanzicht bewust trager (rustiger)
		var step_dt := delta if over else _avoid_dt + delta
		_body_dt = _avoid_dt + delta
		_avoid_dt = 0.0
		var obstacles := _face_rects(cam)
		var bodies := _body_rects(cam)
		_faces = obstacles.duplicate()      # alleen de gezichten (zonder HUD-panelen), voor de noodsprong tijdens het schuiven
		obstacles.append_array(_extra_obstacles(cam))
		var polys: Array = []
		var felt: Array = []
		if over:
			# bovenaanzicht: plaatjes buiten het vilt en de tafelrand, en niet over kaarten of fiches van iemand
			var tp := _table_poly(cam)
			if tp.size() > 2:
				polys.append(tp)
				felt.append(_table_poly(cam, 0.0))
			obstacles.append_array(_table_stuff_rects(cam))
		var natural: Array = []
		for v in vis:
			natural.append((v[0] as Control).position)
		var heads: Array = []
		for v in vis:
			if (v[4] as Vector2) != Vector2.INF:
				heads.append(v[4])
		avoid(vis, obstacles, vp_size, polys, heads, bodies, felt)
		_patience = PATIENCE_OVER if over else PATIENCE
		hold_targets(vis, obstacles, polys, step_dt, vp_size, bodies, heads)
		_avoid_cache.clear()
		for k in vis.size():
			var hc: Control = vis[k][0]
			_avoid_cache[hc] = [natural[k], hc.position, hc.visible]
	# zacht naar de plek schuiven (de zoekstap kan van frame tot frame een andere plek kiezen)
	for v in vis:
		var hd: Control = v[0]
		var pd: Dictionary = v[3]
		if not hd.visible:
			pd.erase("sm")
			pd.erase("xf")      # verborgen midden in een sprong: straks gewoon opnieuw beginnen
			continue
		pd["tgt_head"] = v[4]
		pd["tgt"] = hd.position      # de plek die avoid() koos: overlapt nooit met de doelplek van een ander
		_smooth_plate(hd, pd, delta)
	_snap_overlaps(vis, _label_rects, _faces)
	# doorzichtigheid meteen bij de nieuwe plek zetten (niet pas het volgende beeld), anders is een sprong één beeld lang zichtbaar
	for v in vis:
		if (v[0] as Control).visible:
			(v[0] as Control).modulate.a = float((v[3] as Dictionary)["fade"]) * float((v[3] as Dictionary).get("amul", 1.0))
	# een plaatje blijft altijd helemaal in beeld (ook met een brede handnaam eronder)
	for v in vis:
		if (v[0] as Control).visible:
			(v[0] as Control).position = _in_view((v[0] as Control).position, v[1], vp_size)
	# plaatje ver van zijn eigen speler (uitgeweken): een dun lijntje naar het hoofd, zodat duidelijk is van wie het is
	_leaders.clear()
	for v in vis:
		var hd2: Control = v[0]
		var hs: Vector2 = v[4]
		if not hd2.visible or hs == Vector2.INF or close:
			continue
		var r := Rect2(hd2.position, v[1])
		var le: Vector2 = (v[3] as Dictionary).get("lead_s", hs)      # eindpunt: de schouder, niet het gezicht
		var near := Vector2(clampf(le.x, r.position.x, r.end.x), clampf(le.y, r.position.y, r.end.y))
		# plaatje naast het hoofd (op hoofdhoogte): geen lijntje, dat zou dwars over het gezicht lopen
		var beside := hs.y > r.position.y and hs.y < r.end.y
		var dist := near.distance_to(le)
		if dist > 46.0 and dist <= LEAD_MAX and not beside and _line_clear(near, le):
			_leaders.append([near, le, float((v[3] as Dictionary)["fade"]) * float((v[3] as Dictionary).get("amul", 1.0))])
	_leader_layer.queue_redraw()

## Rechthoeken van alle vijf bordkaart-plekken (ook de nog niet gedeelde), plus marge: hier mag nooit een zwevend
## inzetgetal op staan (R2-004).
func _board_slot_rects(cam: Camera3D) -> Array:
	var out: Array = []
	if view == null or not view.has_method("_board_dest") or not view.has_method("_board_scale") or view.get("ship") == null:
		return out
	var sc: float = float(view._board_scale())
	if sc <= 0.0:
		return out
	for idx in 5:
		var p: Vector3 = view._board_dest(idx)
		var rect := Rect2()
		var first := true
		for dx in [-0.0315, 0.0315]:
			for dz in [-0.044, 0.044]:
				var w: Vector3 = view.ship.to_global(p + Vector3(dx * sc, 0.0, dz * sc))
				if cam.is_position_behind(w):
					continue
				var sp := cam.unproject_position(w)
				if first:
					rect = Rect2(sp, Vector2.ZERO)
					first = false
				else:
					rect = rect.expand(sp)
		if not first:
			out.append(rect.grow(6.0))
	return out

## R2-004/R2-038: een zwevend inzetgetal (3D-label) mag geen bordkaart raken en blijft niet als "actuele inzet" staan
## na een fold. Zodra dat dreigt, wordt alleen het label gedempt (de fiches blijven tot het vegen liggen); de
## actiepil bij de stoel neemt de tekst over.
func _guard_bet_labels(cam: Camera3D, vp_size: Vector2) -> void:
	if view == null or view.get("seats") == null:
		return
	var board := _board_slot_rects(cam)
	for j in view.seats.size():
		var d: Dictionary = view.seats[j]
		var bs = d.get("bet")
		if bs == null or not is_instance_valid(bs) or not bs.has_method("label_info") or not bs.has_method("mute_label"):
			continue
		if d.get("folded", false):
			bs.mute_label()       # R2-038: gevouwen speler: getal weg, fiches blijven tot binnenhalen
			continue
		if board.is_empty():
			continue
		var li: Dictionary = bs.label_info()
		if li.is_empty() or cam.is_position_behind(li["pos"]):
			continue
		var sp := cam.unproject_position(li["pos"])
		var w := (14.6 * str(li["text"]).length() + 12.0) * vp_size.y / 1080.0
		var h := 36.0 * vp_size.y / 1080.0
		var lr := Rect2(sp - Vector2(w * 0.5, h * 0.6), Vector2(w, h)).grow(4.0)
		for br in board:
			if lr.intersects(br):
				bs.mute_label()
				break

## Het eigen kaartpaneel van de HUD (leeg als het er niet is).
func _own_dock() -> Rect2:
	for n in get_tree().get_nodes_in_group("own_panel"):
		if (n as Control).is_visible_in_tree():
			return (n as Control).get_global_rect()
	return Rect2()

const HAND_GAP := 10.0

## All-in-runout van dichtbij: hoofden vallen deels buiten beeld, dus elk plaatje ligt tegen de open hand van zijn speler:
## zijwaarts aan de buitenkant, bij wie boven zit erboven, het eigen plaatje links van de eigen kaarten (rechts staan de eigen fiches). Ligt daar een
## gezicht, dan aan de andere kant van de hand.
func _by_hands(vis: Array, cam: Camera3D, vp_size: Vector2) -> void:
	var taken: Array = []
	for j in view.close_hands:
		taken.append(view.close_hand_rect(j, cam))
	taken.append(view.close_board_rect(cam))
	var hands := taken.size()
	var faces := _face_rects(cam, true)      # het eigen hoofd zit hier doorschijnend onder de camera: dat telt niet
	var mid: Vector2 = (taken[hands - 1] as Rect2).get_center()
	for v in vis:
		var hd: Control = v[0]
		var sz: Vector2 = v[1]
		var h: Rect2 = view.close_hand_rect(v[6], cam)
		var c := h.get_center()
		var left := Vector2(h.position.x - HAND_GAP - sz.x, c.y - sz.y * 0.5)
		var right := Vector2(h.end.x + HAND_GAP, c.y - sz.y * 0.5)
		var above := Vector2(c.x - sz.x * 0.5, h.position.y - HAND_GAP - sz.y)
		var below := Vector2(c.x - sz.x * 0.5, h.end.y + HAND_GAP)
		var order: Array = [left, right, above, below] if c.x < mid.x else [right, left, above, below]
		if v[6] == 0:
			order = [left, right, above]
		elif absf(c.x - mid.x) < (mid.y - c.y) * 1.6:
			order = [above, below, left if c.x < mid.x else right]
		var best: Vector2 = order[0]
		var least := INF
		for k in order.size():
			var at := _in_view(order[k], sz, vp_size)
			at.y = maxf(at.y, _top_for(at.x, sz.x, vp_size))
			var r := Rect2(at, sz).grow(3.0)
			var cost := k * 40.0
			for t in taken:
				cost += r.intersection(t).get_area()
			for f in faces:
				cost += r.intersection(f).get_area() * 2.0
			if cost < least - 1.0:
				least = cost
				best = at
		hd.position = best.round()
		taken.append(Rect2(hd.position, sz))

const HOLD_MIN := 1.5       # na een grote verplaatsing (> HOLD_JUMP) niet meteen weer van plek wisselen
const HOLD_JUMP := 40.0
const PATIENCE := 0.35      # en pas naar een andere plek als die zo lang beter blijft: wie even vooroverleunt jaagt niemand weg
const PATIENCE_BODY := 4.5  # raakt de plek alleen een arm of schouder (geen gezicht, kaarten of fiches), dan langer: wie vooroverleunt jaagt niemand weg
const PATIENCE_OVER := 1.2  # bovenaanzicht: gezichten zijn daar klein, rust gaat voor
const SNAP_FADE := 24.0
const CAM_CALM := 0.25      # zo lang staat de camera al stil; draait hij, dan gaat een plaatje wel meteen goed staan
var _calm := 0.0
var _patience := PATIENCE
var _cam_last := Transform3D()

## De camera wisselt van stand (stoel, bovenaanzicht, runout, terug uit een shot): dan zijn de plaatjes even weg en komen ze
## terug op hun nieuwe plek zodra het beeld bijna staat. Onderweg zoeken gaf tientallen sprongen per wissel.
const FLY_OUT := 0.08         # uitfaden (s)
const FLY_MAX := 1.6          # nooit langer weg dan dit
const LEAD_MAX := 140.0       # R2-086: een leiderlijntje wordt nooit langer dan dit; anders is het plaatje niet meer duidelijk bij de stoel

## R2-086: mag er een leiderlijntje tussen label en schouder staan?
static func leader_ok(dist: float) -> bool:
	return dist > 46.0 and dist <= LEAD_MAX
const FLY_MOVE := 0.1        # onder deze snelheid (m/s) en draaiing (rad/s) staat het beeld
const FLY_TURN := 0.06
var _fly := -1.0              # tijd sinds het begin van de wissel, < 0: geen wissel
var _stand: Array = []

func _flight(stand: Array, ct: Transform3D, delta: float) -> bool:
	if stand != _stand:
		if not _stand.is_empty():
			_fly = 0.0
		_stand = stand
	elif _fly >= 0.0:
		_fly += delta
		var d := maxf(delta, 0.0001)
		var still := ct.origin.distance_to(_cam_last.origin) / d < FLY_MOVE and ct.basis.z.angle_to(_cam_last.basis.z) / d < FLY_TURN
		if _fly > FLY_MAX or (still and _fly > FLY_OUT):
			_fly = -1.0
			for p in plates:
				for k in ["sm", "xf", "tgt", "hold_pos"]:
					p.erase(k)
				p["amul"] = 0.0      # en weer infaden
			_avoid_cache.clear()
	return _fly >= 0.0

## De vorige plek van een plaatje, meegeschoven met het hoofd van zijn speler.
static func _last_spot(p: Dictionary, head: Vector2) -> Vector2:
	var t: Vector2 = p.get("tgt", Vector2.INF)
	var was: Vector2 = p.get("tgt_head", Vector2.INF)
	return t if t == Vector2.INF or head == Vector2.INF or was == Vector2.INF else t + head - was

## Vasthoudtijd tegen heen-en-weer springen: kiest avoid() van beeld tot beeld afwisselend twee plekken (bv. omdat de
## volgorde van voorrang of een gezicht een paar pixels verschuift), dan blijft een plaatje na een grote verplaatsing
## HOLD_MIN seconden op zijn plek, tenzij die plek niet meer vrij is. Kleine verplaatsingen (meebewegen met het hoofd)
## volgen meteen. Houden twee vastgehouden plaatjes elkaar toch aan, dan krijgt de tweede zijn nieuwe plek.
func hold_targets(vis: Array, all_obstacles: Array, polys: Array, delta: float, vp_size := Vector2(1.0e6, 1.0e6), bodies := [], heads := []) -> void:
	for v in vis:
		var hd: Control = v[0]
		var pd: Dictionary = v[3]
		if not hd.visible:
			pd.erase("hold_pos")
			continue
		var t: Vector2 = hd.position
		var obstacles := _with_own(v, all_obstacles)
		pd["new_t"] = t
		pd["kept"] = false
		pd["hold_t"] = float(pd.get("hold_t", HOLD_MIN)) + delta
		var held = pd.get("hold_pos")
		if held != null:
			if _calm <= CAM_CALM:
				pd["hold_head"] = v[4]      # nu beweegt de camera, niet de speler
			var was: Vector2 = pd.get("hold_head", Vector2.INF)
			if _calm > CAM_CALM and was != Vector2.INF and (v[4] as Vector2) != Vector2.INF:
				held = (held as Vector2) + (v[4] as Vector2) - was      # de plek hoort bij de speler: hij beweegt met het hoofd mee
			held = _in_view(held, v[1], vp_size)
			var d: float = (held as Vector2).distance_to(t)
			pd["want_t"] = float(pd.get("want_t", 0.0)) + delta if d > HOLD_JUMP else 0.0
			if d > HOLD_JUMP:
				var want_t := float(pd["want_t"])
				if not _zone_ok((held as Vector2) + (v[1] as Vector2) * 0.5, v[4], heads) and _zone_ok(t + (v[1] as Vector2) * 0.5, v[4], heads):
					want_t = INF      # hij staat bij een buurman en kan terug naar zijn eigen speler: niet wachten
					pd["hold_t"] = INF
				if pd.get("hold_calm", false) and _calm > CAM_CALM and (want_t < _patience or (want_t < PATIENCE_BODY and _free(Rect2(held, v[1]).grow(-KEEP_SLACK), obstacles, [], polys))):
					hd.position = (held as Vector2).round()
					pd["kept"] = true
					continue
				if float(pd["hold_t"]) < HOLD_MIN and (pd.get("hold_calm", false) or _calm <= CAM_CALM) and _free(Rect2(held, v[1]).grow(-KEEP_SLACK), _obstacles_for(v, obstacles, bodies), [], polys):
					hd.position = (held as Vector2).round()
					pd["kept"] = true
					continue
				pd["hold_t"] = 0.0
				pd["want_t"] = 0.0
		pd["hold_pos"] = t
		pd["hold_head"] = v[4]
		pd["hold_calm"] = _calm > CAM_CALM      # een plek uit een camerabeweging is geen reden om te blijven staan
	for a in vis.size():
		var pa: Dictionary = vis[a][3]
		var ha: Control = vis[a][0]
		if not ha.visible:
			continue
		for b in range(a + 1, vis.size()):
			var hb: Control = vis[b][0]
			if not hb.visible:
				continue
			if Rect2(ha.position, vis[a][1]).grow(3.0).intersects(Rect2(hb.position, vis[b][1])):
				for k in [a, b]:
					var pk: Dictionary = vis[k][3]
					if pk.get("kept", false):
						(vis[k][0] as Control).position = pk["new_t"]
						pk["kept"] = false
						pk["hold_pos"] = pk["new_t"]
						pk["hold_head"] = vis[k][4]
						pk["hold_t"] = 0.0

const HOP_DIST := 140.0    # verder dan dit is geen schuiven meer maar een sprong naar een andere plek
const SLIDE_MAX := 600.0     # en nooit sneller dan dit (px/s op 1080p-hoogte): het oog kan het volgen
const SLIDE_RATE := 9.0     # hoe snel een plaatje naar zijn nieuwe plek schuift (was 16: een kleine verplaatsing was dan al meer dan 12 px per beeld)
const HOP_OUT := 0.07       # sprong: eerst zo lang uitfaden op de oude plek ...
const HOP_IN := 0.14        # ... en dan zo lang infaden op de nieuwe plek

## Zacht naar de doelplek (pd["tgt"], de positie die avoid() in hd zette) schuiven. Een grote verplaatsing wordt geen
## harde sprong maar een korte overgang: uitfaden op de oude plek, infaden op de nieuwe (pd["amul"] = extra doorzichtigheid).
func _smooth_plate(hd: Control, pd: Dictionary, delta: float) -> void:
	var tg: Vector2 = hd.position
	if pd.has("xf") and not pd.has("sm"):      # verborgen tijdens een sprong: er is geen oude plek meer
		pd.erase("xf")
		pd["amul"] = 1.0
	var xf: float = pd.get("xf", -1.0)
	if xf >= 0.0:
		xf += delta
		if xf < HOP_OUT:
			pd["xf"] = xf
			pd["amul"] = 1.0 - xf / HOP_OUT
			hd.position = (pd["sm"] as Vector2).round()      # nog even op de oude plek
			return
		if xf >= HOP_OUT + HOP_IN:
			pd.erase("xf")
			pd["amul"] = 1.0
		else:
			pd["xf"] = xf
			pd["amul"] = (xf - HOP_OUT) / HOP_IN
		pd["sm"] = tg
		hd.position = tg
		return
	var amul: float = pd.get("amul", 1.0)
	if amul < 1.0:
		pd["amul"] = minf(1.0, amul + delta / HOP_IN)      # na een noodsprong (overlap) weer inlopen
	if not pd.has("sm"):
		pd["sm"] = tg
	elif (pd["sm"] as Vector2).distance_to(tg) >= HOP_DIST:
		pd["xf"] = 0.0
		hd.position = (pd["sm"] as Vector2).round()
		return
	else:
		var sm: Vector2 = pd["sm"]
		pd["sm"] = sm + (tg - sm).limit_length(minf(sm.distance_to(tg) * (1.0 - exp(-SLIDE_RATE * delta)), SLIDE_MAX * delta))
	hd.position = (pd["sm"] as Vector2).round()

## Het zacht schuiven naar de doelplek mag plaatjes niet over elkaar laten glijden (twee plaatjes die van plek wisselen,
## of een pill die onder een buurman schuift): raken twee plaatjes elkaar tijdens het schuiven, dan springen die
## naar hun doelplek, want die zijn per definitie vrij van elkaar. vis: zie avoid().
func _snap_overlaps(vis: Array, labels: Array = [], faces: Array = []) -> void:
	for it in 3:
		var snapped := false
		for a in vis.size():
			var ha: Control = vis[a][0]
			if not ha.visible:
				continue
			for lr in labels + faces:      # zwevende inzetgetallen en gezichten: nooit schuiven over
				if Rect2(ha.position, vis[a][1]).intersects(lr as Rect2):
					var pa: Dictionary = vis[a][3]
					var tga: Vector2 = pa.get("tgt", ha.position)
					if ha.position != tga:
						_snap(ha, pa, tga)
						snapped = true
					break
			for b in range(a + 1, vis.size()):
				var hb: Control = vis[b][0]
				if not hb.visible:
					continue
				if Rect2(ha.position, vis[a][1]).grow(2.0).intersects(Rect2(hb.position, vis[b][1])):
					for k in [a, b]:
						var hc: Control = vis[k][0]
						var pc: Dictionary = vis[k][3]
						var tg: Vector2 = pc.get("tgt", hc.position)
						if hc.position != tg:
							_snap(hc, pc, tg)
							snapped = true
		if not snapped:
			return

## Meteen naar de doelplek. Alleen een echte verplaatsing begint opnieuw met infaden: een plaatje dat een paar pixels achter
## zijn doel aan schuift begon anders elk beeld opnieuw en knipperde.
static func _snap(hd: Control, pd: Dictionary, to: Vector2) -> void:
	if hd.position.distance_to(to) > SNAP_FADE:
		pd["amul"] = 0.0
	hd.position = to
	pd["sm"] = to
	pd.erase("xf")

## Een lange handnaam ("Flush in Clubs, King high") staat in het bovenaanzicht op twee regels: daar is naast de hoofden zelden
## 300 px vrij, en dan belandde het plaatje van de winnaar bij een buurman.
static func _pill_text(act: String, over: bool) -> String:
	var at := act.find(", ")
	return act if not over or at < 0 else act.substr(0, at + 1) + "\n" + act.substr(at + 2)

## Rechthoek van de focusring rond het hele blok (naamplaatje + actiepil eronder), in holder-coördinaten.
## Zo snijdt de gouden rand nooit door de actietekst (review VT-018).
static func ring_rect(sz: Vector2, pill_sz: Vector2, pill_visible: bool) -> Rect2:
	var w: float = maxf(sz.x, pill_sz.x if pill_visible else 0.0)
	var h: float = sz.y + ((maxf(0.0, pill_sz.y - 3.0)) if pill_visible else 0.0)
	return Rect2(Vector2(-4.0, -4.0), Vector2(w + 8.0, h + 8.0))

func _draw_leaders() -> void:
	for l in _leaders:
		var a: float = 0.55 * float(l[2])
		_leader_layer.draw_line(l[0], l[1], Color(UiTheme.GOLD, a), 1.5, true)
		_leader_layer.draw_circle(l[1], 3.0, Color(UiTheme.GOLD, a))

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
			plates[i]["head"] = hh.global_position
			var rest := root.to_global(rest_head(plates[i], root.to_local(hh.global_position), actor, delta))
			plates[i]["rest"] = rest
			want = rest + Vector3(0, HEAD_CLEAR, 0)
			if i == 0:
				# eigen personage (alleen in het overzicht, camera erachter): plaatje op de rug, niet midden op de tafel
				want = hh.global_position - Vector3(0, 0.42, 0)
	else:
		plates[i].erase("rest")
		plates[i].erase("head")      # van tafel: geen lijntje naar de plek waar hij wegliep
	var p: Dictionary = plates[i]
	if not p.has("anchor") or (p["anchor"] as Vector3).distance_to(want) > 0.6:
		p["anchor"] = want
	p["anchor"] = (p["anchor"] as Vector3).lerp(want, 1.0 - exp(-4.0 * delta))
	return p["anchor"]

const REST_FOLLOW := 0.12     # 1/s: zo langzaam schuift de vaste plek naar waar het hoofd meestal is

## Vaste plek van het hoofd (stoel-lokaal): waar het hoofd meestal is, zo hoog als het komt. Het plaatje hangt daaraan en
## niet aan het hoofd van dit moment: wie leunt, reikt of knikt, neemt zijn plaatje niet mee en jaagt dat van de buren niet weg.
static func rest_head(p: Dictionary, now: Vector3, actor, delta: float) -> Vector3:
	if not p.has("rest_l") or p.get("rest_of") != actor:
		p["rest_l"] = now
		p["rest_of"] = actor
	var r: Vector3 = p["rest_l"]
	var k := 1.0 - exp(-REST_FOLLOW * delta)
	r.x = lerpf(r.x, now.x, k)
	r.z = lerpf(r.z, now.z, k)
	r.y = lerpf(r.y, now.y, 1.0 - exp(-4.0 * delta) if now.y > r.y else k * 0.1)
	p["rest_l"] = r
	return r

const BESIDE := 1.5      # hoofdstralen tussen het midden van het hoofd en het plaatje ernaast: ook met een knikje nog vrij

## Moest het plaatje omlaag (camera dichtbij, hoofd tegen de bovenrand), dan niet over het gezicht: ernaast zetten.
func _beside_head(p: Dictionary, cam: Camera3D, pos: Vector2, sz: Vector2, vp_size: Vector2) -> Vector2:
	if not p.has("rest") or cam.is_position_behind(p["rest"]):
		return pos
	var head: Vector3 = p["rest"]
	var hs := cam.unproject_position(head)
	return _beside(p, hs, hs.distance_to(cam.unproject_position(head + cam.global_basis.y * 0.12)), pos, sz, vp_size)

static func _beside(p: Dictionary, hs: Vector2, r: float, pos: Vector2, sz: Vector2, vp_size: Vector2) -> Vector2:
	# eenmaal ernaast blijft het daar tot er boven ruim plek is
	var above := Rect2(pos, sz).grow(r * 0.5 if p.get("beside", false) else 0.0)
	p["beside"] = above.intersects(Rect2(hs - Vector2(r, r * 1.3), Vector2(r * 2.0, r * 2.4)))
	if not p["beside"]:
		return pos
	var right := hs.x + r * BESIDE
	var left := hs.x - r * BESIDE - sz.x
	pos.x = right if right + sz.x <= vp_size.x - EDGE - 450.0 or left < EDGE else left
	pos.y = clampf(hs.y - sz.y * 0.5, _top_for(pos.x, sz.x, vp_size), vp_size.y - sz.y - 210.0)
	return pos

## Gezichten in beeld (schermrechthoeken van haar tot kin), van alle zichtbare personages.
func _face_rects(cam: Camera3D, others := false) -> Array:
	var out: Array = []
	var actors: Array = []
	for j in view.seats.size():
		plates[j].erase("face")
		if (j > 0 or (not others and view.own_body.full())) and (view.seats[j]["root"] as Node3D).visible:
			actors.append([view.seats[j].get("actor"), j])
	if view.dealer != null:
		actors.append([view.dealer.actor, -1])      # ook het gezicht van de dealer blijft vrij
	for e in actors:
		var actor = e[0]
		if actor == null or not is_instance_valid(actor) or not actor.visible or actor.rig == null:
			continue
		var hh: Node3D = actor.rig.head_holder
		if hh == null or not hh.is_inside_tree():
			continue
		var head: Vector3 = hh.global_position
		if cam.is_position_behind(head):
			continue
		var hs := cam.unproject_position(head)
		var r := hs.distance_to(cam.unproject_position(head + cam.global_basis.y * 0.12))
		out.append(Rect2(hs.x - r * 1.15, hs.y - r * 2.0, r * 2.3, r * 3.5))
		if e[1] >= 0:
			plates[e[1]]["face"] = out[-1]
	return out

## Voor het eigen plaatje telt van het eigen gezicht alleen ogen tot kin: wie even naar voren leunt en zijn plaatje met zijn haar
## raakt, jaagt het niet weg. Voor de anderen blijft het hele hoofd vrij.
static func _with_own(v: Array, obstacles: Array) -> Array:
	if v.size() <= 3 or not v[3] is Dictionary or not v[3].has("face"):
		return obstacles
	var face: Rect2 = v[3]["face"]
	var at := obstacles.find(face)
	if at < 0:
		return obstacles
	var out := obstacles.duplicate()
	var r := face.size.x / 2.3
	out[at] = Rect2(face.position + Vector2(r * 0.45, r * 0.8), Vector2(r * 1.4, r * 2.1))
	return out

## Laatste stap: een plaatje mag nooit een gezicht, de eigen kaarten of een HUD-paneel raken, en ook geen ander
## plaatje. Raakt het er een, dan naar de dichtstbijzijnde vrije plek (rechts, links, boven of onder een hindernis);
## is er nergens plek, dan verdwijnt het plaatje zolang dat zo is. vis: [[Control, Vector2 maat, docked], ...]
## (volgorde = voorrang). Statisch en zonder boom, zodat het te testen is.
static func avoid(vis: Array, all_obstacles: Array, vp_size: Vector2, polys := [], heads := [], bodies := [], felt := []) -> void:
	var placed: Array = []
	for v in vis:
		var c: Control = v[0]
		var sz: Vector2 = v[1]
		var obstacles := _with_own(v, all_obstacles)
		# de lijven van de andere personages (en van de dealer) zijn ook hindernis: een plaatje staat nooit op of over een
		# ander personage. Alleen het eigen lijf (v[6] = eigen stoel) mag eronder liggen. Is er daardoor nergens plek,
		# dan toch alleen de gezichten ontwijken, zodat een plaatje nooit verdwijnt.
		var obs: Array = _obstacles_for(v, obstacles, bodies)
		var pos := _place_one(v, obs, placed, polys, vp_size, heads)
		if pos == Vector2.INF and obs.size() != obstacles.size():
			pos = _place_one(v, obstacles, placed, polys, vp_size, heads)
		elif obs.size() != obstacles.size() and _is_far(pos, v, heads):
			# alleen ver weg nog plek (andere kant van de tafel, of bij een buurman): dan liever over een lijf dan zo ver weg
			var near := _place_one(v, obstacles, placed, polys, vp_size, heads)
			if near != Vector2.INF and not _is_far(near, v, heads):
				pos = near
		if not felt.is_empty() and (pos == Vector2.INF or _is_far(pos, v, heads)):
			# bovenaanzicht, en bij hem is het vol: dan op zijn eigen borst, desnoods over de tafelrand, maar niet bij een buurman
			# en is ook daar geen plek, dan mag het de rand van het vilt of een haar raken: alles beter dan bij een ander
			for k in 3:
				var tight := obstacles if k < 2 else obstacles.map(func(o): return (o as Rect2).grow(-10.0))
				var chest := _place_one(v, tight, placed, felt if k == 0 else [], vp_size, heads)
				if chest != Vector2.INF and not _is_far(chest, v, heads):
					pos = chest
					break
		if pos == Vector2.INF:
			c.visible = false
		else:
			c.position = pos.round()
			placed.append(Rect2(c.position, sz))

const FAR := 260.0      # verder van zijn eigen plek hoort een plaatje zichtbaar niet meer bij zijn speler

## Staat het plaatje op deze plek te ver van zijn speler, of dichter bij het hoofd van een ander?
static func _is_far(pos: Vector2, v: Array, heads: Array) -> bool:
	var own: Vector2 = v[4] if v.size() > 4 else Vector2.INF
	return pos.distance_to((v[0] as Control).position) > FAR or not _zone_ok(pos + (v[1] as Vector2) * 0.5, own, heads)

## Beste plek voor één plaatje (Vector2.INF = nergens). Zie avoid().
static func _place_one(v: Array, obstacles: Array, placed: Array, polys: Array, vp_size: Vector2, heads: Array) -> Vector2:
	var c: Control = v[0]
	var sz: Vector2 = v[1]
	# vasthouden (hysterese): staat het plaatje al op een uitgeweken plek (>30 px van zijn natuurlijke plek), dan gaat
	# het pas terug als de natuurlijke plek ruim vrij is, en blijft het zo lang op de vorige plek als die vrij is.
	# Zo hopt een plaatje niet heen en weer als een gezicht of inzetgetal een paar pixels schuift. Een plek ver weg
	# (KEEP_NEAR) wordt alleen vastgehouden als er niets duidelijk dichterbij is: draait de camera of schakelt hij naar
	# het bovenaanzicht, dan blijft het plaatje niet achter op een plek uit het vorige beeld.
	var prev: Vector2 = v[5] if v.size() > 5 else Vector2.INF
	var walls := _walls(obstacles, placed)
	var keep := false
	if prev != Vector2.INF and not v[2]:
		prev = _in_view(prev, sz, vp_size)
		keep = prev.distance_to(c.position) > 30.0 and not _open(Rect2(c.position, sz).grow(14.0), walls, polys) \
			and _free(Rect2(prev, sz), [], placed) and _free(Rect2(prev, sz).grow(-KEEP_SLACK), obstacles, [], polys)
		if keep and prev.distance_to(c.position) < KEEP_NEAR:
			return prev
	if _open(Rect2(c.position, sz), walls, polys):
		return c.position
	var cands: Array = []
	for o in obstacles:
		var fr: Rect2 = o
		cands.append_array([
			Vector2(fr.end.x + 8.0, c.position.y), Vector2(fr.position.x - sz.x - 8.0, c.position.y),
			Vector2(c.position.x, fr.position.y - sz.y - 8.0), Vector2(c.position.x, fr.end.y + 8.0),
			Vector2(fr.end.x + 8.0, fr.end.y - sz.y), Vector2(fr.position.x - sz.x - 8.0, fr.end.y - sz.y),
			Vector2(fr.end.x + 8.0, fr.position.y), Vector2(fr.position.x - sz.x - 8.0, fr.position.y)])
	for q in placed:
		var pr: Rect2 = q
		cands.append_array([
			Vector2(pr.end.x + 6.0, c.position.y), Vector2(pr.position.x - sz.x - 6.0, c.position.y),
			Vector2(c.position.x, pr.position.y - sz.y - 6.0), Vector2(c.position.x, pr.end.y + 6.0)])
	var own: Vector2 = v[4] if v.size() > 4 else Vector2.INF
	var best := Vector2.INF
	var best_d := INF
	var hulls := _hulls(polys, sz)
	var safe_x := UiTheme.safe_rect(vp_size).end.x
	for cp in cands:
		var p: Vector2 = cp
		p.x = clampf(p.x, EDGE, vp_size.x - sz.x - EDGE)
		p.y = clampf(p.y, _top_at(p.x, sz.x, vp_size.x, safe_x), vp_size.y - sz.y - EDGE)
		var d := p.distance_squared_to(c.position)
		if d >= best_d or _hit.intersects(Rect2(p, sz)) or not _spot(p, sz, walls, hulls):
			continue
		if not _zone_ok(p + sz * 0.5, own, heads):
			d += 1.0e9      # liever een plek in de eigen zone (dichter bij het eigen hoofd dan bij een buurman)
		if d < best_d:
			best_d = d
			best = p
	if best == Vector2.INF or not polys.is_empty() or best_d >= 1.0e9:
		var rb := _ring_search(c.position, sz, walls, polys, hulls, vp_size, own, heads)
		if rb != Vector2.INF:
			var rd := rb.distance_squared_to(c.position)
			if not _zone_ok(rb + sz * 0.5, own, heads):
				rd += 1.0e9
			if best == Vector2.INF or rd < best_d:
				best = rb
	if keep and (best == Vector2.INF or prev.distance_to(c.position) < best.distance_to(c.position) + KEEP_GAIN):
		best = prev
	return best

const KEEP_SLACK := 8.0      # een plek die al in gebruik is mag zoveel px geraakt worden (de rechthoeken zijn ruim): wie even beweegt jaagt niemand weg
const KEEP_NEAR := 120.0     # zo dicht bij zijn eigen plek blijft een uitgeweken plaatje gewoon staan (220: bleef seconden lang laag op een arm hangen)
const KEEP_GAIN := 120.0     # verder weg: alleen verhuizen als het zoveel px dichterbij kan

## Plek binnen het beeld voor deze maat (een plaatje kan breder zijn geworden, bv. door een handnaam eronder).
static func _in_view(p: Vector2, sz: Vector2, vp_size: Vector2) -> Vector2:
	p.x = clampf(p.x, EDGE, maxf(EDGE, vp_size.x - sz.x - EDGE))
	p.y = clampf(p.y, _top_for(p.x, sz.x, vp_size), maxf(EDGE, vp_size.y - sz.y - EDGE))
	return p

## Eigen speler-zone: het midden van het plaatje ligt dichter bij het eigen hoofd dan bij het hoofd van een buurman.
static func _zone_ok(center: Vector2, own: Vector2, heads: Array) -> bool:
	if own == Vector2.INF:
		return true
	var d := center.distance_to(own)
	for h in heads:
		if (h as Vector2) != own and center.distance_to(h) < d:
			return false
	return true

static func _free(r: Rect2, obstacles: Array, placed: Array, polys := []) -> bool:
	return _open(r, _walls(obstacles, placed), polys)

## Alle rechthoeken die vrij moeten blijven in één lijst. Het zoeken toetst er duizenden plekken tegen.
static func _walls(obstacles: Array, placed: Array) -> Array[Rect2]:
	var out: Array[Rect2] = []
	for o in obstacles:
		out.append(o)
	for q in placed:
		out.append((q as Rect2).grow(3.0))
	_hit = NO_RECT
	return out

const NO_RECT := Rect2(-1.0e9, -1.0e9, 0.0, 0.0)
static var _hit := NO_RECT      # hindernis die de vorige plek blokkeerde: ligt meestal ook op de volgende

## De (bolle) polygonen, opgeblazen met de maat van het plaatje: het plaatje raakt de polygoon precies als zijn
## linkerbovenhoek in de opgeblazen polygoon ligt. Dat is een enkele toets in plaats van twee polygonen snijden.
static func _hulls(polys: Array, sz: Vector2) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	for pl: PackedVector2Array in polys:
		var pts := PackedVector2Array()
		for q in pl:
			pts.append_array([q, q - sz, q - Vector2(sz.x, 0.0), q - Vector2(0.0, sz.y)])
		out.append(Geometry2D.convex_hull(pts))
	return out

## Drie rechthoeken die helemaal in de bolle polygoon h liggen: daarmee zijn de meeste plekken al afgekeurd zonder de
## (tragere) toets tegen de polygoon zelf.
static func _cores(hulls: Array[PackedVector2Array]) -> Array[Rect2]:
	var out: Array[Rect2] = []
	for h in hulls:
		if h.is_empty():
			continue
		var box := Rect2(h[0], Vector2.ZERO)
		for q in h:
			box = box.expand(q)
		for k: Vector2 in [Vector2(0.9, 0.38), Vector2(0.68, 0.68), Vector2(0.38, 0.9)]:
			var c := Rect2(box.get_center() - box.size * k * 0.5, box.size * k)
			if Geometry2D.is_point_in_polygon(c.position, h) and Geometry2D.is_point_in_polygon(c.end, h) \
					and Geometry2D.is_point_in_polygon(Vector2(c.end.x, c.position.y), h) and Geometry2D.is_point_in_polygon(Vector2(c.position.x, c.end.y), h):
				out.append(c)
	return out

## Zoals _open, voor een plaatje van maat sz op p en polygonen uit _hulls.
static func _spot(p: Vector2, sz: Vector2, walls: Array[Rect2], hulls: Array[PackedVector2Array]) -> bool:
	var r := Rect2(p, sz)
	if _hit.intersects(r):
		return false
	for h in hulls:
		if Geometry2D.is_point_in_polygon(p, h):
			return false
	for w in walls:
		if w.intersects(r):
			_hit = w
			return false
	return true

static func _open(r: Rect2, walls: Array[Rect2], polys: Array) -> bool:
	if r.size.x <= 0.0 or r.size.y <= 0.0:
		return false
	if _hit.intersects(r):
		return false
	for w in walls:
		if w.intersects(r):
			_hit = w
			return false
	if not polys.is_empty():
		var rp := PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])
		for pl: PackedVector2Array in polys:
			if not Geometry2D.intersect_polygons(rp, pl).is_empty():
				return false
	return true

## Laatste redmiddel: in ringen om de huidige plek zoeken naar de dichtstbijzijnde vrije plek. Bij een tafel-polygoon
## eerst de richting van het midden van de tafel af (naar buiten). INF = niets gevonden.
static func _ring_search(pos: Vector2, sz: Vector2, walls: Array[Rect2], polys: Array, hulls: Array[PackedVector2Array], vp_size: Vector2, own := Vector2.INF, heads := []) -> Vector2:
	var out_dir := Vector2.DOWN
	if not polys.is_empty():
		var cen := Vector2.ZERO
		for pt in (polys[0] as PackedVector2Array):
			cen += pt
		cen /= float((polys[0] as PackedVector2Array).size())
		var d := pos + sz * 0.5 - cen
		if d.length() > 1.0:
			out_dir = d.normalized()
	var base := out_dir.angle()
	var dirs := PackedVector2Array()
	for k in 24:
		var off := (float(k) / 2.0 if k % 2 == 0 else -float(k + 1) / 2.0) * TAU / 24.0     # 0, -1, 1, -2, 2, ... stappen om `base`
		dirs.append(Vector2(cos(base + off), sin(base + off)))
	var lo := Vector2(EDGE, EDGE)
	var hi := vp_size - sz - Vector2(EDGE, EDGE)
	var safe_x := UiTheme.safe_rect(vp_size).end.x
	var fallback := Vector2.INF
	var last := Vector2.INF
	var hit := NO_RECT
	var cores := _cores(hulls)
	for rad in range(8, 480, 8):
		# van de gewenste richting af naar beide kanten: de eerste vrije plek in de eigen zone is de beste van deze ring
		for dir in dirs:
			var p := pos + dir * float(rad)
			p.x = clampf(p.x, lo.x, hi.x)
			p.y = minf(p.y, hi.y)
			if p.y < EDGE + 58.0:
				p.y = clampf(p.y, _top_at(p.x, sz.x, vp_size.x, safe_x), hi.y)
			# uitgeschreven en niet via _spot: dit loopt duizenden keren per beeld als de camera beweegt (bovenaanzicht bij de
			# showdown); daar kostte het zoeken eerst 20 tot 35 ms per beeld en haperde het spel
			var r := Rect2(p, sz)
			if p == last or hit.intersects(r):
				continue
			last = p
			if fallback != Vector2.INF and not _zone_ok(p + sz * 0.5, own, heads):
				continue
			var open := true
			for c in cores:
				if c.has_point(p):
					open = false
					break
			if not open:
				continue
			for h in hulls:
				if Geometry2D.is_point_in_polygon(p, h):
					open = false
					break
			if not open:
				continue
			for w in walls:
				if w.intersects(r):
					hit = w
					open = false
					break
			if open:
				if _zone_ok(p + sz * 0.5, own, heads):
					return p
				fallback = p
	return fallback

## Het tafelblad (rand inbegrepen) als polygoon in schermcoördinaten, met een ruime marge. Leeg als iets achter de camera ligt.
func _table_poly(cam: Camera3D, rim := Dims.RAIL_R + 0.07) -> PackedVector2Array:
	var out := PackedVector2Array()
	var ax: float = view.A + rim
	var bz: float = view.B + rim
	for k in 32:
		var t := TAU * k / 32.0
		var w: Vector3 = view.ship.to_global(Vector3(cos(t) * ax, Dims.RAIL_Y + 0.03, sin(t) * bz))
		if cam.is_position_behind(w):
			return PackedVector2Array()
		out.append(cam.unproject_position(w))
	return out

## Kaarten en fiches (stack en inzet) van alle zichtbare spelers als schermrechthoeken, voor het bovenaanzicht.
func _table_stuff_rects(cam: Camera3D) -> Array:
	var out: Array = []
	for j in view.seats.size():
		var d: Dictionary = view.seats[j]
		if not (d["root"] as Node3D).visible:
			continue
		for card in d["cards"]:
			var n3 := card as Node3D
			if n3 != null and n3.is_inside_tree() and n3.visible:
				out.append(_rect_around(cam, n3.global_position, 0.06))
		for key in ["stack_pos", "bet_pos"]:
			out.append(_rect_around(cam, view.ship.to_global(d[key]), 0.05))
	return out

func _rect_around(cam: Camera3D, world: Vector3, radius: float) -> Rect2:
	if cam.is_position_behind(world):
		return Rect2()
	var s := cam.unproject_position(world)
	var rr := s.distance_to(cam.unproject_position(world + cam.global_basis.y * radius))
	return Rect2(s - Vector2(rr, rr), Vector2(rr, rr) * 2.0)

## Schermrechthoeken die plaatjes moeten vrijlaten buiten de gezichten: HUD-panelen (groep "plate_avoid") en de eigen
## kaarten op tafel (alleen zichtbaar in het overzicht).
func _extra_obstacles(cam: Camera3D) -> Array:
	var out: Array = []
	_label_rects.clear()
	for n in get_tree().get_nodes_in_group("plate_avoid"):
		var c := n as Control
		if c != null and c.is_visible_in_tree() and c.size.x > 1.0:
			var r := c.get_global_rect()
			if c.has_meta("plate_margin"):
				var m := float(c.get_meta("plate_margin"))
				r = r.grow_individual(m, 0.0, m, 0.0)
			out.append(r)
	# zwevende inzetgetallen (3D-label): een plaatje mag er niet overheen komen, ook niet bij hele grote bedragen
	var vp_h := float(get_viewport().get_visible_rect().size.y)
	for j in view.seats.size():
		var bs = view.seats[j].get("bet")
		if bs == null or not bs.has_method("label_info"):
			continue
		var li: Dictionary = bs.label_info()
		if li.is_empty() or cam.is_position_behind(li["pos"]):
			continue
		var sp := cam.unproject_position(li["pos"])
		var w := (14.6 * str(li["text"]).length() + 12.0) * vp_h / 1080.0
		var h := 36.0 * vp_h / 1080.0
		var lrect := Rect2(sp - Vector2(w * 0.5, h * 0.6), Vector2(w, h))
		out.append(lrect.grow(6.0))      # kleine marge: de breedte van het getal is een schatting
		_label_rects.append(lrect)
	if view.seats.size() > 0 and view.own_body.full():
		var rect := Rect2()
		var first := true
		for card in view.seats[0]["cards"]:
			var n3 := card as Node3D
			if n3 == null or not n3.is_inside_tree() or cam.is_position_behind(n3.global_position):
				continue
			var s := cam.unproject_position(n3.global_position)
			var rr := s.distance_to(cam.unproject_position(n3.global_position + cam.global_basis.y * 0.05)) * 1.6
			var cr := Rect2(s - Vector2(rr, rr), Vector2(rr, rr) * 2.0)
			rect = cr if first else rect.merge(cr)
			first = false
		if not first:
			out.append(rect)
	return out

## Hoogste plek voor een plaatje: niet onder de pot-/knoppenbalk bovenin (links en rechts), elders mag het hoger.
static func _top_for(x: float, w: float, vp_size: Vector2) -> float:
	return _top_at(x, w, vp_size.x, UiTheme.safe_rect(vp_size).end.x)

const BAR_HALF := 128.0      # de potbalk is 241 breed
const BAR_ASIDE := 60.0
const ICONS_W := 142.0       # de drie iconknoppen rechtsboven
const ICONS_ASIDE := 150.0
const ASIDE_EASE := 40.0     # komt het hoofd lager, dan schuift het plaatje over zoveel px geleidelijk terug: geen sprong op de grens

## Zit iemand net naast de potbalk en is er boven zijn hoofd alleen náást die balk plek (breed beeld), dan schuift het plaatje
## een stukje opzij. Eronder zou het op zijn gezicht komen, en dan verhuisde het naar de tafel.
static func _past_bar(pos: Vector2, sz: Vector2, vp_w: float, safe_x := INF) -> float:
	var cx := vp_w * 0.5
	var over := pos.x + sz.x - (safe_x - ICONS_W)
	if over > 0.0 and over <= ICONS_ASIDE:
		return pos.x - over * clampf((EDGE + 50.0 + ASIDE_EASE - pos.y) / ASIDE_EASE, 0.0, 1.0)
	if pos.x + sz.x <= cx - BAR_HALF or pos.x >= cx + BAR_HALF:
		return pos.x
	var aside := cx - BAR_HALF - sz.x if pos.x + sz.x * 0.5 < cx else cx + BAR_HALF
	if absf(aside - pos.x) > BAR_ASIDE:
		return pos.x
	return lerpf(pos.x, aside, clampf((EDGE + 58.0 + ASIDE_EASE - pos.y) / ASIDE_EASE, 0.0, 1.0))

static func _top_at(x: float, w: float, vp_w: float, safe_x: float) -> float:
	# pot (boven-midden) en iconknoppen (rechtsboven in het veilige HUD-vlak)
	var cx := vp_w * 0.5
	if x + w > cx - BAR_HALF and x < cx + BAR_HALF:
		return EDGE + 58.0
	if x + w > safe_x - ICONS_W:
		return EDGE + 50.0
	return EDGE + 6.0

## Hindernissen voor één plaatje: de gezichten en HUD-panelen, plus de lijven van de andere personages (en de dealer).
## Het eigen lijf (v[6] = eigen stoel) telt niet mee.
static func _obstacles_for(v: Array, obstacles: Array, bodies: Array) -> Array:
	if bodies.is_empty() or v.size() <= 6:
		return obstacles
	var obs: Array = obstacles.duplicate()
	for b in bodies:
		if b[1] != v[6]:
			obs.append(b[0])
	return obs

## Lijven van alle zichtbare personages (en de dealer) als schermrechthoeken, van de kruin tot de tafelrand: [[Rect2, stoel (-1 = dealer)], ...].
func _body_rects(cam: Camera3D) -> Array:
	var out: Array = []
	var list: Array = []
	for j in view.seats.size():
		if (j > 0 or view.own_body.full()) and (view.seats[j]["root"] as Node3D).visible:
			list.append([j, view.seats[j].get("actor")])
	if view.dealer != null:
		list.append([-1, view.dealer.actor])
	for it in list:
		var actor = it[1]
		if actor == null or not is_instance_valid(actor) or not actor.visible or actor.rig == null:
			continue
		var hh: Node3D = actor.rig.head_holder
		if hh == null or not hh.is_inside_tree():
			continue
		# waar het lijf meestal is, niet waar het nu is: voor een gezicht wijkt een plaatje meteen, voor een schouder niet
		var head: Vector3 = plates[it[0]].get("rest", hh.global_position) if it[0] >= 0 \
				else (actor as Node3D).to_global(rest_head(_dealer_rest, (actor as Node3D).to_local(hh.global_position), actor, _body_dt))
		if cam.is_position_behind(head):
			continue
		var hs := cam.unproject_position(head)
		var r := hs.distance_to(cam.unproject_position(head + cam.global_basis.y * 0.12))
		out.append([Rect2(hs - Vector2(2.4 * r, 1.7 * r), Vector2(4.8 * r, 7.5 * r)), it[0]])
	return out

## Het lijntje van een plaatje naar zijn speler loopt nooit over een gezicht (ook niet dat van de speler zelf: staat het
## plaatje boven zijn hoofd, dan is het lijntje overbodig); kan dat niet, dan
## geen lijntje (het plaatje staat dan bij de rand of dicht bij zijn speler).
func _line_clear(a: Vector2, b: Vector2) -> bool:
	for f in _faces:
		var fr: Rect2 = f
		for k in range(1, 16):
			if fr.has_point(a.lerp(b, float(k) / 16.0)):
				return false
	return true
