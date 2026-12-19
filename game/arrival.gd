extends CanvasLayer
## De aankomst aan tafel: een kort, overslaanbaar moment tussen Start en de eerste hand.
##   - oriëntatie (review VT-112): eerst een rustig overzicht vanaf de eigen kant, waarin de eigen lege stoel met je naam,
##     je eigen stapel en de dealerbutton te zien zijn; daarna loop je naar de stoel en ga je zitten;
##   - de tafel leeft al (VT-114): twee tafelgenoten zijn al iets aan het doen wanneer het beeld verschijnt;
##   - één klein welkom (VT-115): de dichtstbijzijnde tafelgenoot maakt kort oogcontact en knikt één keer;
##   - rustige start (VT-111): in normale games blijft het beeld bij de stoel staan met "I'm ready" tot je bevestigt
##     (Enter/klik); wie meteen wil spelen slaat het moment over (klik/toets tijdens de aankomst). Pas daarna begint het
##     delen, en wel meteen met de eerste blind en beurt (er valt niets weg);
##   - eigen houding (VT-118): als de klaar-knop er staat, toont de camera een paar seconden je eigen stoel en houding
##     vanaf de overkant (kaarten zijn nog niet gedeeld), en keert dan terug naar je stoel.
## Zonder filmisch shot (instelling uit, LAN, "opnieuw") blijft alleen het wachten op het licht over.

const Session = preload("res://game/session.gd")
const Settings = preload("res://game/settings.gd")
const Fade = preload("res://game/fade.gd")
const UiTheme = preload("res://game/ui_theme.gd")
const Voice = preload("res://game/voice.gd")
const AvatarSocial = preload("res://game/avatar/avatar_social.gd")
const Posture = preload("res://game/avatar/posture.gd")
const SeatCam = preload("res://game/seat_cam.gd")
const Mats = preload("res://game/materials.gd")

signal finished

const DURATION := 4.0             # hele moment (s), van eerste beeld tot aan de klaar-knop (of direct het delen)
const INTRO_END := 0.26           # deel van de beweging dat het oriëntatiebeeld blijft staan (VT-112)
const MOVE := Vector2(0.95, 3.75)  # review C82: rustiger aanloop en langere, vloeiende beweging naar de stoel
const CLOSE_SECS := 0.5           # na bevestigen rustig naar de stoel (s)
const GREET := [1.35, 2.05]       # wanneer de eerste en tweede speler groeten (de tweede alleen als de eerste niet kan)
const SKIP := 0.3                 # na overslaan: zo snel op de stoel
const LIGHT := 0.06               # zo donker mag de overgang nog zijn als het delen begint
const STAND := Vector3(0.28, 1.66, 2.05)      # waar je aankomt: staand, achter je eigen stoel
const STAND_LOOK := Vector3(-0.05, 0.98, -0.5)
const WALL_MAX_MS := 6500         # veiligheidsgrens op een trage machine
const READY_MAX := 14.0           # automatisch verder als er niet op "I'm ready" geklikt wordt (s)
const POSE_PREVIEW_SECS := 2.3    # hoe lang de eigen houding vanaf de overkant te zien is (VT-118)
const POSE_TURN := 0.8            # heen en terug naar dat beeld (s)

static var force_confirm := false  # tests: ook in testmodus wachten op "I'm ready"

var view
var hud
var full := true                  # met camera en begroeting; anders alleen wachten op het licht
var confirm := false              # wachten op "I'm ready" (VT-111)
var awaiting_ready := false
var t := 0.0
var done := false
var _skip_from := -1.0
var _skip_pose := Transform3D()
var _close_from := Transform3D()
var _closing := false
var _close_t := 0.0
var _greeters: Array = []
var _greeted := 0
var _ready_t := 0.0
var _box: Control
var _ready_panel: Control
var _ready_btn: Button
var _nod_btn: Button
var _seat_mark: Label3D = null    # R2-083: geen zwevende titel meer; de rugleuning licht kort op
var _seat_glow: MeshInstance3D
var _glow_mat: StandardMaterial3D
var _plates0 := true
var _portrait_t := -1.0           # vrijwillige portretweergave (R2-084): alleen op verzoek, niet vanzelf
var _posture_btns: Dictionary = {}
var _portrait_btn: Button
var intro_guard = null            # game.gd: houdt de toets/klik van de intro tegen tot loslaten (R2-089)
var _intro_choice := {"pair": -1.0, "pos": Vector3.ZERO, "look": Vector3.ZERO}
var _welcomed_name := ""
var _welcomed_seat := -1
var _t0 := 0

## Hoort bij deze start een aankomst? Het menu vraagt erom (Session.arrive); anders (opnieuw, LAN) de korte vorm.
static func wanted() -> bool:
	return Session.arrive and Session.autoplay == 0 and not Session.fast and Session.screenshot_path == ""

## Meteen beginnen, zonder iets: tests en opdrachtregel-sessies die niet om een aankomst vragen.
static func none() -> bool:
	return not Session.arrive and (Session.test_mode or Session.autoplay > 0 or Session.hud_demo)

## Rustige start met bevestiging (VT-111): in normale games, tenzij de speler de tips voor nieuwe spelers uit heeft
## (dan is hij ervaren en begint de eerste hand meteen, zonder extra stap).
static func confirm_wanted() -> bool:
	if Session.test_mode and not force_confirm:
		return false
	return force_confirm or Settings.show_tips

func begin(p_view, p_hud) -> void:
	view = p_view
	hud = p_hud
	layer = 20
	_t0 = Time.get_ticks_msec()
	full = wanted() and view.cinema.enabled() and view.debug_pose == null and not view.overview and view.ctrl.get("is_network") != true
	confirm = full and confirm_wanted()
	Session.arrive = false
	if not full:
		return
	hud.set_cinematic(true)
	view.rig.transform = pose(0.0)
	if view.plates != null:
		_plates0 = view.plates.visible
	# de tafel heeft al leven voordat je gaat zitten (VT-114): twee al lopende bezigheden, verschillend per start
	if view.director != null:
		view.director.arrival_life()
	# één welkom van de tafelgenoot die vanuit het stoelbeeld goed te zien is (R2-088)
	_welcomed_seat = _choose_greeter()
	_welcomed_name = _seat_name(_welcomed_seat) if _welcomed_seat > 0 else ""
	_greeters = []                      # begroeten gebeurt pas als de camera op de stoel staat (R2-088)
	_seat_glow = _make_seat_glow()
	_build_text()
	_build_ready()

## Camera op moment `w` (0..1): eerst het oriëntatiebeeld (eigen stoel, stapel en buren), dan lopen en gaan zitten.
## R2-084/085: de baan blijft achter de eigen stoel en zakt van daar naar speelhoogte; het hoofdvolume van de eigen
## avatar wordt nooit doorsneden (geen tegenshot meer in de standaardroute).
func pose(w: float) -> Transform3D:
	var to: Vector3 = view.SEAT_CAM_POS
	var look: Vector3 = view.SEAT_CAM_TARGET
	var walk := smoothstep(0.22, 0.86, w)
	var sit := smoothstep(0.34, 1.0, w)
	var pos := Vector3(lerpf(STAND.x, to.x, walk), lerpf(STAND.y, to.y, sit), lerpf(STAND.z, to.z, walk))
	var target := STAND_LOOK.lerp(look, smoothstep(0.3, 1.0, w))
	var iv := intro_view()
	var k := smoothstep(0.0, INTRO_END, w)
	return view._cam_transform((iv[0] as Vector3).lerp(pos, k), (iv[1] as Vector3).lerp(target, k))

## NDC-projectie van een punt in een virtueel camerabeeld (x,y in -1..1, y omhoog).
func _ndc(pos: Vector3, look: Vector3, point: Vector3, fov_deg: float, aspect := 16.0 / 9.0) -> Vector2:
	var b := Basis.looking_at(look - pos, Vector3.UP)
	var q := b.inverse() * (point - pos)
	var depth := -q.z
	if depth <= 0.05:
		return Vector2(9.0, 9.0)
	var tv := tan(deg_to_rad(fov_deg) * 0.5)
	return Vector2(q.x / (depth * tv * aspect), q.y / (depth * tv))

func _intro_fov() -> float:
	if view != null and view.get("camera") != null:
		var f: float = float(view.camera.fov)
		if f > 5.0:
			return f
	return SeatCam.lens(view.seats.size()) if view != null else 54.0

func _head_point(i: int) -> Vector3:
	var d: Dictionary = view.seats[i]
	var a = d.get("actor")
	if a != null and "rig" in a and a.rig != null and a.rig.get("head_holder") is Node3D:
		var hh: Node3D = a.rig.head_holder
		if hh.is_inside_tree():
			return hh.global_position
	return (d["root"] as Node3D).to_global(Vector3(0.0, 1.22, 0.0))

## Oriëntatiebeeld (VT-112, R2-087): vanaf de eigen kant van de tafel zie je je eigen (lege) stoel, je eigen stapel,
## de dealerbutton en alle buren. Kies uit een kleine set kandidaten het beeld waarin alle gezichten binnen het kader
## vallen en elkaar niet bedekken (Yara niet achter Casper). -> [plek, kijkpunt]
func intro_view() -> Array:
	var p0: Vector3 = view.seats[0]["root"].position
	var look0 := p0 + Vector3(0.0, 0.85, -0.25)
	if view.seats.size() > 1:
		look0 = look0.lerp(Vector3(0.0, view.TOP_Y + 0.15, 0.0), 0.25)
		look0.y = 0.85
	var def_pos := p0 + Vector3(0.0, 1.66, 1.55)
	var fov := _intro_fov()
	var n: int = view.seats.size()
	var heads: Array = []
	for i in n:
		heads.append(_head_point(i))
	var req: Array = [p0 + Vector3(0.0, 0.9, 0.0)]
	if view.seats[0].has("stack_pos"):
		req.append(view.ship.to_global(view.seats[0]["stack_pos"] + Vector3(0.0, 0.08, 0.0)))
	if n > 1:
		req.append(heads[1])
		req.append(heads[n - 1])
	var best_score := -1.0e9
	var best_pos := def_pos
	var best_look := look0
	var best_pair := -1.0
	for dx in [-0.9, -0.45, 0.0, 0.45, 0.9]:
		for dy in [1.45, 1.75, 2.05]:
			for dz in [1.25, 1.55, 1.85]:
				var cand: Vector3 = p0 + Vector3(dx, dy, dz)
				var ok := true
				for r in req:
					var q := _ndc(cand, look0, r, fov)
					if absf(q.x) > 0.92 or absf(q.y) > 0.92:
						ok = false
						break
				if not ok:
					continue
				var proj: Array = []
				for i in n:
					var qp := _ndc(cand, look0, heads[i], fov)
					if absf(qp.x) > 0.86 or absf(qp.y) > 0.82:
						ok = false
						break
					proj.append(qp)
				if not ok:
					continue
				# kleinste afstand tussen twee gezichten op het scherm (voorkomt dat iemand achter een ander valt)
				var min_pair := 9.0
				for i in range(1, n):
					for j in range(i + 1, n):
						min_pair = minf(min_pair, (proj[i] as Vector2).distance_to(proj[j]))
				if min_pair < 0.16:
					continue
				var dist: float = cand.distance_to(def_pos)
				var score: float = min_pair - 0.02 * dist
				if score > best_score:
					best_score = score
					best_pos = cand
					best_look = look0
					best_pair = min_pair
	if best_score < -1.0e8:
		best_pos = def_pos
		best_pair = -1.0
	_intro_choice = {"pair": best_pair, "pos": best_pos, "look": best_look}
	return [best_pos, best_look]

func intro_pose() -> Transform3D:
	var iv := intro_view()
	return view._cam_transform(iv[0], iv[1])

## Eigen houding vanaf de overkant (VT-118): aan de andere kant van de tafel, terugkijkend op de eigen stoel.
## R2-084: alleen nog als vrijwillige portretweergave (knop "Seated preview"), nooit vanzelf in de aankomst.
## Ver genoeg voor het hele personage (OwnBody.FULL); de kaarten zijn nog niet gedeeld.
func pose_preview() -> Transform3D:
	var p0: Vector3 = view.seats[0]["root"].position
	var target := p0 + Vector3(0.0, 0.95, 0.0)
	var dir := (p0 - Vector3(0.0, 0.0, 0.0))
	dir.y = 0.0
	if dir.length() < 0.01:
		dir = Vector3(0, 0, 1)
	dir = dir.normalized()
	var pos := p0 - dir * 2.35 + Vector3(0.35, 1.32, 0.0)
	return view._cam_transform(pos, target)

func _seat_name(i: int) -> String:
	if i <= 0 or view == null or view.ctrl == null:
		return ""
	if view.ctrl.has_method("seat_name"):
		return String(view.ctrl.seat_name(i))
	return ""

## Dichtstbijzijnde tafelgenoot met een zichtbaar personage (deze begroet je als eerste).
func _nearest_guest() -> int:
	var best := -1
	var best_d := 1.0e9
	var p0: Vector3 = view.seats[0]["root"].position
	for i in range(1, view.seats.size()):
		if view.seats[i].get("actor") == null:
			continue
		var d: float = p0.distance_to((view.seats[i]["root"] as Node3D).position)
		if d < best_d:
			best_d = d
			best = i
	return best

## R2-088: kies een buur die vanuit het stoelbeeld duidelijk in kader staat (niet achter de dealer of buiten beeld).
func _choose_greeter() -> int:
	if view == null or view.seats.size() <= 1:
		return -1
	var cam: Camera3D = view.camera
	if cam == null or not cam.is_inside_tree():
		return _nearest_guest()
	var b: Transform3D = view.base_transform()
	var cands: Array = []
	for i in range(1, view.seats.size()):
		if view.seats[i].get("actor") == null or not (view.seats[i]["avatar"] as Node3D).is_visible_in_tree():
			continue
		var q := _ndc(b.origin, b.origin - b.basis.z, _head_point(i), _intro_fov())
		var d: float = (view.seats[i]["root"] as Node3D).position.distance_to((view.seats[0]["root"] as Node3D).position)
		var inside: bool = absf(q.x) <= 0.82 and absf(q.y) <= 0.8
		cands.append([inside, -d, i])
	if cands.is_empty():
		return _nearest_guest()
	# zichtbare buren eerst, daarna de dichtstbijzijnde
	cands.sort_custom(func(a, c):
		if a[0] != c[0]:
			return a[0]
		return float(a[1]) < float(c[1]))
	return int(cands[0][2])

## R2-083: in plaats van een zwevende "Your seat"-titel licht de eigen rugleuning kort op (het eigen naamplaatje
## staat al op de stoel). De rest van de bovenruimte blijft leeg.
func _make_seat_glow() -> MeshInstance3D:
	var root: Node3D = view.seats[0]["root"]
	var mi := MeshInstance3D.new()
	mi.name = "SeatBackGlow"
	var bm := BoxMesh.new()
	var lift: float = 0.48 - 0.5
	bm.size = Vector3(0.55, 0.63, 0.115)
	mi.mesh = bm
	mi.position = Vector3(0.0, 0.8 + lift, 0.365)
	mi.rotation_degrees = Vector3(8.0, 0.0, 0.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(UiTheme.GOLD_BRIGHT.r, UiTheme.GOLD_BRIGHT.g, UiTheme.GOLD_BRIGHT.b, 0.0)
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_glow_mat = m
	mi.material_override = m
	root.add_child(mi)
	return mi

func _build_text() -> void:
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	v.grow_horizontal = Control.GROW_DIRECTION_BOTH
	v.grow_vertical = Control.GROW_DIRECTION_BEGIN
	v.position = Vector2(0, -96)
	v.add_theme_constant_override("separation", 2)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiTheme.glow_box(Color(UiTheme.PANEL, 0.82), Color(UiTheme.GOLD_DIM, 0.6), Color(0, 0, 0, 0.3), 10, 1, 8, 22))
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var head := UiTheme.heading(tr("Welcome to the table"), 34, UiTheme.GOLD)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(head)
	var sub := UiTheme.label(tr("Blinds %d/%d") % [view.ctrl.small_blind, view.ctrl.big_blind], 17, UiTheme.CREAM)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(sub)
	panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	panel.position = Vector2(0, -72)
	panel.add_child(v)
	panel.modulate.a = 0.0
	add_child(panel)
	_box = panel

## Klaar-knop (VT-111) met de optie om terug te knikken naar wie je begroette (VT-115).
func _build_ready() -> void:
	var p := PanelContainer.new()
	p.name = "ReadyPanel"
	p.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	p.grow_horizontal = Control.GROW_DIRECTION_BOTH
	p.grow_vertical = Control.GROW_DIRECTION_BEGIN
	p.offset_top = -132
	p.offset_bottom = -32
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	p.add_theme_stylebox_override("panel", UiTheme.glow_box(Color(UiTheme.PANEL, 0.86), Color(UiTheme.GOLD_DIM, 0.65), Color(0, 0, 0, 0.3), 10, 1, 10, 20))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	p.add_child(v)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	v.add_child(row)
	_ready_btn = Button.new()
	_ready_btn.name = "ReadyButton"
	_ready_btn.text = tr("I'm ready")
	_ready_btn.focus_mode = Control.FOCUS_NONE
	_ready_btn.custom_minimum_size = Vector2(190, 44)
	_ready_btn.add_theme_font_size_override("font_size", 19)
	UiTheme.primary_button(_ready_btn)
	_ready_btn.pressed.connect(_confirm)
	row.add_child(_ready_btn)
	_nod_btn = Button.new()
	_nod_btn.name = "NodBack"
	# R2-088: noem de afzender in de knop; los van de deal-knop ("I'm ready") zodat terugknikken niet de hand start.
	_nod_btn.text = (tr("Nod back") + " · " + _welcomed_name) if _welcomed_seat > 0 and _welcomed_name != "" else tr("Nod back")
	_nod_btn.tooltip_text = tr("Nod back to the player who welcomed you (N)")
	_nod_btn.focus_mode = Control.FOCUS_NONE
	_nod_btn.custom_minimum_size = Vector2(170, 40)
	_nod_btn.add_theme_font_size_override("font_size", 15)
	UiTheme.ghost_button(_nod_btn)
	_nod_btn.pressed.connect(nod_back)
	row.add_child(_nod_btn)
	_nod_btn.visible = _welcomed_seat > 0
	# R2-094: pose-optie bij het welkom (vóór het delen), zodat de eerste hand in de gekozen houding begint.
	var pro := HBoxContainer.new()
	pro.alignment = BoxContainer.ALIGNMENT_CENTER
	pro.add_theme_constant_override("separation", 8)
	v.add_child(pro)
	var plabel := UiTheme.label(tr("How are you sitting?"), 13, UiTheme.GOLD_SOFT)
	plabel.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	pro.add_child(plabel)
	for pid in Posture.IDS:
		var pb := Button.new()
		pb.name = "Sit_" + String(pid)
		pb.text = tr(Posture.title(String(pid)))
		pb.toggle_mode = true
		pb.focus_mode = Control.FOCUS_NONE
		pb.custom_minimum_size = Vector2(92, 30)
		pb.add_theme_font_size_override("font_size", 12)
		UiTheme.ghost_button(pb)
		pb.set_pressed_no_signal(String(pid) == Posture.clean(Settings.posture))
		pb.pressed.connect(_choose_posture.bind(String(pid)))
		pro.add_child(pb)
		_posture_btns[String(pid)] = pb
	_portrait_btn = Button.new()
	_portrait_btn.name = "SeatedPreview"
	_portrait_btn.text = tr("Seated preview")
	_portrait_btn.tooltip_text = tr("Have a look around")
	_portrait_btn.focus_mode = Control.FOCUS_NONE
	_portrait_btn.custom_minimum_size = Vector2(132, 30)
	_portrait_btn.add_theme_font_size_override("font_size", 12)
	UiTheme.ghost_button(_portrait_btn)
	_portrait_btn.pressed.connect(_toggle_portrait)
	pro.add_child(_portrait_btn)
	var tip := UiTheme.label(tr("Deals as soon as you confirm"), 13, UiTheme.GOLD_SOFT)
	tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(tip)
	p.visible = false
	add_child(p)
	_ready_panel = p

func _process(delta: float) -> void:
	if done:
		return
	t += minf(delta, 0.1)           # een hapering bij het laden slaat geen stuk van de beweging over
	var late := Time.get_ticks_msec() - _t0 > WALL_MAX_MS
	if late and full and not awaiting_ready:
		skip()                      # rustig afmaken, niet springen
	if not full:
		if late or Fade.darkness() <= LIGHT:
			_finish()
		return
	if view.overview or view.cinema.active:      # iemand anders stuurt de camera
		_finish()
		return
	if _closing:
		_close_t += delta
		var ck := smoothstep(0.0, 1.0, _close_t / CLOSE_SECS)
		view.rig.transform = _close_from.interpolate_with(view.base_transform() if not view.overview else _close_from, ck)
		_update_plates(true)
		if _box != null:
			_box.modulate.a = minf(_box.modulate.a, 1.0 - ck)
		if _ready_panel != null:
			_ready_panel.modulate.a = minf(_ready_panel.modulate.a, 1.0 - ck)
		if ck >= 1.0:
			_finish()
		return
	if awaiting_ready:
		_tick_ready(delta)
		return
	if _skip_from >= 0.0:
		var k := smoothstep(0.0, 1.0, (t - _skip_from) / SKIP)
		view.rig.transform = _skip_pose.interpolate_with(view.base_transform(), k)
		_update_plates(true)
		_box.modulate.a = minf(_box.modulate.a, 1.0 - k)
		if k >= 1.0 and (late or Fade.darkness() <= LIGHT):
			_finish()
		return
	var w := clampf((t - MOVE.x) / (MOVE.y - MOVE.x), 0.0, 1.0)
	view.rig.transform = pose(w)
	# R2-086: tijdens de snelle intro-beweging geen naamkaarten met lange verbindingslijnen; rustig beeld wel.
	_update_plates(w > INTRO_END and w < 0.999)
	_tick_glow()
	_box.modulate.a = smoothstep(0.7, 1.2, t) * (1.0 - smoothstep(DURATION - 0.5, DURATION, t))
	if t >= DURATION and Fade.darkness() <= LIGHT:
		if confirm:
			_enter_ready()
		else:
			_finish()

## R2-083: de rugleuning van de eigen stoel licht kort op bij het binnenkomen.
func _tick_glow() -> void:
	if _glow_mat == null:
		return
	var a: float = 0.24 * smoothstep(0.0, 0.25, t) * (1.0 - smoothstep(1.5, 2.4, t))
	_glow_mat.albedo_color = Color(UiTheme.GOLD_BRIGHT.r, UiTheme.GOLD_BRIGHT.g, UiTheme.GOLD_BRIGHT.b, a)

func _update_plates(moving: bool) -> void:
	if view == null or view.plates == null or not _plates0:
		return
	view.plates.visible = not moving

## Vanaf hier staat de camera op de stoel (zonder automatisch tegenshot, R2-084) tot de speler bevestigt.
func _enter_ready() -> void:
	awaiting_ready = true
	_ready_t = t
	_box.visible = false
	_ready_panel.visible = true
	_ready_panel.modulate.a = 0.0
	_update_plates(false)
	_tick_glow()
	# R2-088: begroet nu pas, met de camera rustig op de stoel en een zichtbare buur als afzender
	if _welcomed_seat > 0:
		_greet(_welcomed_seat, 0)
		_greeted = 1
	_ready_btn.grab_focus()

func _tick_ready(delta: float) -> void:
	_ready_panel.modulate.a = minf(1.0, _ready_panel.modulate.a + delta * 3.0)
	var pt := t - _ready_t
	var seated: Transform3D = view.base_transform()
	var tf: Transform3D = seated
	# R2-084/085: de camera blijft op de stoel staan; het tegenshot is alleen een vrijwillige portretweergave.
	if _portrait_t >= 0.0:
		_portrait_t += delta
		var prev: Transform3D = pose_preview()
		if _portrait_t < POSE_TURN:
			tf = seated.interpolate_with(prev, smoothstep(0.0, 1.0, _portrait_t / POSE_TURN))
		elif _portrait_t < POSE_TURN + POSE_PREVIEW_SECS:
			tf = prev
		elif _portrait_t < POSE_TURN * 2.0 + POSE_PREVIEW_SECS:
			tf = prev.interpolate_with(seated, smoothstep(0.0, 1.0, (_portrait_t - POSE_TURN - POSE_PREVIEW_SECS) / POSE_TURN))
		else:
			_portrait_t = -1.0
	hud.set_cinematic(true)
	_tick_glow()
	view.rig.transform = tf
	if pt >= READY_MAX:
		_confirm()

## Vrijwillige portretweergave (R2-084): even vanaf de overkant naar de eigen stoel kijken; de camera keert daarna
## terug naar de stoel. Alleen op verzoek (knop), nooit automatisch.
func _toggle_portrait() -> void:
	if not awaiting_ready or _closing:
		return
	_portrait_t = 0.0

## R2-094: kies de zithouding al bij het welkom; de eerste hand begint in dezelfde houding. De camera blijft staan;
## de director toont het bovenlichaam kort in de optionele inset (R2-079).
func _choose_posture(id: String) -> void:
	var pid := Posture.clean(id)
	Settings.posture = pid
	if not Session.test_mode:
		Settings.save_settings()
	if view != null and view.director != null and view.director.has_method("on_posture"):
		view.director.on_posture(0, pid)
	for k in _posture_btns:
		(_posture_btns[k] as Button).set_pressed_no_signal(String(k) == pid)

## "I'm ready" (Enter, Spatie of klik): rustig naar de stoel en dan begint het delen meteen.
func _confirm() -> void:
	if done or not full or not awaiting_ready or _closing:
		return
	_closing = true
	_close_t = 0.0
	_close_from = view.rig.transform
	Fade.hurry(0.2)

## Terug knikken naar de begroeting (VT-115): één knik, lokaal en over LAN. Start nooit de deal (R2-088).
func nod_back() -> void:
	if _nod_btn != null:
		_nod_btn.visible = false
	if view.ctrl != null and view.ctrl.has_method("human_emote"):
		view.ctrl.human_emote(AvatarSocial.NOD)
	elif view.director != null:
		view.director.on_emote(0, AvatarSocial.NOD)

## Deze speler knikt en groet; bij de eerste kijkt de dealer even op (de rest doet zijn eigen ding, VT-114/115).
func _greet(seat: int, k: int) -> void:
	if seat <= 0:
		return
	if view.director != null:
		if k == 0:
			view.director.welcome(seat)
		else:
			view.director.on_emote(seat, AvatarSocial.NOD)
	if view.dealer != null and k == 0:
		view.dealer.glance(view.SEAT_CAM_POS, 1.6)
	var vo = view.voices
	if vo != null and vo.enabled() and vo.chatter():
		vo._greeted = true               # niet nog eens bij de eerste hand
		vo.say(seat, [Voice.variant("greet")])

func skip() -> void:
	if not full or _closing:
		return
	if awaiting_ready:
		_confirm()                       # direct spelen: geen blind of beurt missen
		return
	if _skip_from < 0.0:
		_skip_from = t
		_skip_pose = view.rig.transform
		Fade.hurry(0.2)

## Afsluitende invoer van de intro doorgeven aan game.gd, zodat dezelfde (ingehouden) toets of muisklik niet meteen
## in de speellaag doorwerkt; andere invoer blijft gewoon beschikbaar (R2-089).
func _note_input(event: InputEvent) -> void:
	if intro_guard != null and intro_guard.has_method("note_intro_input"):
		intro_guard.note_intro_input(event)

func _input(event: InputEvent) -> void:
	if done or not full or _closing:
		return
	var press: bool = (event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]) \
		or (event is InputEventKey and event.pressed and not event.echo)
	if not press:
		return
	if awaiting_ready:
		if event is InputEventMouseButton and _ready_panel != null and _ready_panel.get_global_rect().has_point(event.position):
			return                   # klik op de knoppen (houding, voorvertoning, knikken, klaar): GUI handelt dit af
		_note_input(event)
		if event is InputEventKey and event.keycode == KEY_N:
			nod_back()
		elif event is InputEventKey and event.keycode == KEY_ESCAPE:
			_confirm()
		else:
			_confirm()               # Enter/Spatie/klik buiten het paneel: "I'm ready"
		get_viewport().set_input_as_handled()
		return
	_note_input(event)
	skip()
	get_viewport().set_input_as_handled()

func _finish() -> void:
	if done:
		return
	done = true
	if full:
		if not view.overview and not view.cinema.active:
			view.rig.transform = view.base_transform()
		hud.set_cinematic(view.cinema.active)
		if _seat_glow != null and is_instance_valid(_seat_glow):
			_seat_glow.queue_free()
		if view.plates != null and _plates0:
			view.plates.visible = true
		if view.own_body != null:
			view.own_body.refresh()
	if view.director != null and view.director.has_method("set_quiet"):
		view.director.set_quiet(true)      # PKR-stille rust vanaf het einde van de aankomst (ook de korte vorm)
	finished.emit()
	queue_free()
