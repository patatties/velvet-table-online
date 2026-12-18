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
var _seat_mark: Label3D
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
	# de tafel heeft al leven voordat je gaat zitten (VT-114): twee al lopende bezigheden, verschillend per start
	if view.director != null:
		view.director.arrival_life()
	# één welkom van de dichtstbijzijnde tafelgenoot (VT-115)
	_welcomed_seat = _nearest_guest()
	_greeters = [_welcomed_seat] if _welcomed_seat > 0 else []
	_seat_mark = _make_seat_mark()
	_build_text()
	_build_ready()

## Camera op moment `w` (0..1): eerst het oriëntatiebeeld (eigen stoel, stapel en buren), dan lopen en gaan zitten.
func pose(w: float) -> Transform3D:
	var to: Vector3 = view.SEAT_CAM_POS
	var look: Vector3 = view.SEAT_CAM_TARGET
	var walk := smoothstep(0.22, 0.86, w)
	var sit := smoothstep(0.34, 1.0, w)
	var pos := Vector3(lerpf(STAND.x, to.x, walk), lerpf(STAND.y, to.y, sit), lerpf(STAND.z, to.z, walk))
	var target := STAND_LOOK.lerp(look, smoothstep(0.3, 1.0, w))
	var seated: Transform3D = view._cam_transform(pos, target)
	var iv := intro_view()
	var k := smoothstep(0.0, INTRO_END, w)
	return view._cam_transform((iv[0] as Vector3).lerp(pos, k), (iv[1] as Vector3).lerp(target, k))

## Oriëntatiebeeld (VT-112): vanaf de eigen kant van de tafel zie je je eigen (lege) stoel, je eigen stapel, de
## dealerbutton en beide buren tegelijk, zodat duidelijk is welke plek van jou is. -> [plek, kijkpunt]
func intro_view() -> Array:
	var p0: Vector3 = view.seats[0]["root"].position
	var look := p0 + Vector3(0.0, 0.85, -0.25)
	if view.seats.size() > 1:
		look = look.lerp(Vector3(0.0, view.TOP_Y + 0.15, 0.0), 0.25)
		look.y = 0.85
	return [p0 + Vector3(0.0, 1.66, 1.55), look]

func intro_pose() -> Transform3D:
	var iv := intro_view()
	return view._cam_transform(iv[0], iv[1])

## Eigen houding vanaf de overkant (VT-118): aan de andere kant van de tafel, terugkijkend op de eigen stoel.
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

## Naamkaartje boven de eigen lege stoel tijdens de aankomst (VT-112).
func _make_seat_mark() -> Label3D:
	var l := Label3D.new()
	l.name = "SeatMark"
	var place_l: Vector3 = view.seats[0]["root"].position
	l.position = place_l + Vector3(0.0, 1.82, 0.0)
	l.text = tr("Your seat")
	l.font = Mats.serif_bold()
	l.font_size = 64
	l.pixel_size = 0.0011
	l.modulate = UiTheme.GOLD_BRIGHT
	l.outline_size = 12
	l.outline_modulate = Color(0.03, 0.02, 0.02, 0.85)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	view.ship.add_child(l)
	return l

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
	_nod_btn.text = tr("Nod back")
	_nod_btn.tooltip_text = tr("Nod back to the player who welcomed you (N)")
	_nod_btn.focus_mode = Control.FOCUS_NONE
	_nod_btn.custom_minimum_size = Vector2(130, 40)
	_nod_btn.add_theme_font_size_override("font_size", 15)
	UiTheme.ghost_button(_nod_btn)
	_nod_btn.pressed.connect(nod_back)
	row.add_child(_nod_btn)
	_nod_btn.visible = _welcomed_seat > 0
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
		_box.modulate.a = minf(_box.modulate.a, 1.0 - k)
		if k >= 1.0 and (late or Fade.darkness() <= LIGHT):
			_finish()
		return
	view.rig.transform = pose(clampf((t - MOVE.x) / (MOVE.y - MOVE.x), 0.0, 1.0))
	_box.modulate.a = smoothstep(0.7, 1.2, t) * (1.0 - smoothstep(DURATION - 0.5, DURATION, t))
	while _greeted < _greeters.size() and t >= GREET[min(_greeted, GREET.size() - 1)]:
		_greet(_greeters[_greeted], _greeted)
		_greeted += 1
	if t >= DURATION and Fade.darkness() <= LIGHT:
		if confirm:
			_enter_ready()
		else:
			_finish()

## Vanaf hier staat de camera op de stoel (en toont even de eigen houding) tot de speler bevestigt (VT-111/118).
func _enter_ready() -> void:
	awaiting_ready = true
	_ready_t = t
	_box.visible = false
	_ready_panel.visible = true
	_ready_panel.modulate.a = 0.0
	if _seat_mark != null:
		_seat_mark.visible = false
	_ready_btn.grab_focus()

func _tick_ready(delta: float) -> void:
	_ready_panel.modulate.a = minf(1.0, _ready_panel.modulate.a + delta * 3.0)
	var pt := t - _ready_t
	var seated: Transform3D = view.base_transform()
	var prev: Transform3D = pose_preview()
	var tf: Transform3D = seated
	if pt < POSE_TURN:
		tf = seated.interpolate_with(prev, smoothstep(0.0, 1.0, pt / POSE_TURN))
	elif pt < POSE_TURN + POSE_PREVIEW_SECS:
		tf = prev
	elif pt < POSE_TURN * 2.0 + POSE_PREVIEW_SECS:
		tf = prev.interpolate_with(seated, smoothstep(0.0, 1.0, (pt - POSE_TURN - POSE_PREVIEW_SECS) / POSE_TURN))
	# zolang de eigen houding in beeld is, geen kaartpaneel en geen privékaarten (die zijn hier nog niet gedeeld)
	hud.set_cinematic(true)
	view.rig.transform = tf
	if pt >= READY_MAX:
		_confirm()

## "I'm ready" (Enter, Spatie of klik): rustig naar de stoel en dan begint het delen meteen.
func _confirm() -> void:
	if done or not full or not awaiting_ready or _closing:
		return
	_closing = true
	_close_t = 0.0
	_close_from = view.rig.transform
	Fade.hurry(0.2)

## Terug knikken naar de begroeting (VT-115): één knik, lokaal en over LAN.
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

func _input(event: InputEvent) -> void:
	if done or not full or _closing:
		return
	var press: bool = (event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]) \
		or (event is InputEventKey and event.pressed and not event.echo)
	if not press:
		return
	if awaiting_ready:
		if event is InputEventKey and event.keycode == KEY_N:
			nod_back()
		elif event is InputEventKey and event.keycode == KEY_ESCAPE:
			_confirm()
		else:
			_confirm()               # Enter/Spatie/klik: "I'm ready"
		get_viewport().set_input_as_handled()
		return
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
		if _seat_mark != null and is_instance_valid(_seat_mark):
			_seat_mark.queue_free()
		if view.own_body != null:
			view.own_body.refresh()
	finished.emit()
	queue_free()
