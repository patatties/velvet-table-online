extends CanvasLayer
## De aankomst aan tafel: een kort, overslaanbaar moment tussen Start en de eerste hand. De camera loopt naar de eigen
## stoel en gaat zitten, de tafel kijkt op en groet, en pas als het beeld licht is gaat `finished` af (dan begint het
## delen). Zonder filmisch shot (instelling uit, LAN, "opnieuw") blijft alleen het wachten op het licht over.

const Session = preload("res://game/session.gd")
const Fade = preload("res://game/fade.gd")
const UiTheme = preload("res://game/ui_theme.gd")
const Voice = preload("res://game/voice.gd")
const AvatarSocial = preload("res://game/avatar/avatar_social.gd")

signal finished

const DURATION := 4.0             # hele moment (s), van eerste beeld tot delen
const MOVE := Vector2(0.25, 3.55)  # de camera loopt en gaat zitten tussen deze tijden
const GREET := [1.0, 1.9]         # wanneer de eerste en tweede speler groeten
const SKIP := 0.3                 # na overslaan: zo snel op de stoel
const LIGHT := 0.06               # zo donker mag de overgang nog zijn als het delen begint
const STAND := Vector3(0.28, 1.66, 2.05)      # waar je aankomt: staand, achter je eigen stoel
const STAND_LOOK := Vector3(-0.05, 0.98, -0.5)
const WALL_MAX_MS := 6500         # veiligheidsgrens op een trage machine

var view
var hud
var full := true                  # met camera en begroeting; anders alleen wachten op het licht
var t := 0.0
var done := false
var _skip_from := -1.0
var _skip_pose := Transform3D()
var _greeters: Array = []
var _greeted := 0
var _box: Control
var _t0 := 0

## Hoort bij deze start een aankomst? Het menu vraagt erom (Session.arrive); anders (opnieuw, LAN) de korte vorm.
static func wanted() -> bool:
	return Session.arrive and Session.autoplay == 0 and not Session.fast and Session.screenshot_path == ""

## Meteen beginnen, zonder iets: tests en opdrachtregel-sessies die niet om een aankomst vragen.
static func none() -> bool:
	return not Session.arrive and (Session.test_mode or Session.autoplay > 0 or Session.hud_demo)

func begin(p_view, p_hud) -> void:
	view = p_view
	hud = p_hud
	layer = 20
	_t0 = Time.get_ticks_msec()
	full = wanted() and view.cinema.enabled() and view.debug_pose == null and not view.overview and view.ctrl.get("is_network") != true
	Session.arrive = false
	if not full:
		return
	hud.set_cinematic(true)
	view.rig.transform = pose(0.0)
	_greeters = range(1, view.seats.size()).filter(func(i): return view.seats[i]["actor"] != null)
	_greeters.shuffle()
	_greeters = _greeters.slice(0, 2)
	_build_text()

## Camera op moment `w` (0..1): eerst lopen, in het tweede deel zakken (gaan zitten).
func pose(w: float) -> Transform3D:
	var to: Vector3 = view.SEAT_CAM_POS
	var look: Vector3 = view.SEAT_CAM_TARGET
	var walk := smoothstep(0.0, 0.86, w)
	var sit := smoothstep(0.34, 1.0, w)
	var pos := Vector3(lerpf(STAND.x, to.x, walk), lerpf(STAND.y, to.y, sit), lerpf(STAND.z, to.z, walk))
	return view._cam_transform(pos, STAND_LOOK.lerp(look, smoothstep(0.1, 1.0, w)))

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

func _process(delta: float) -> void:
	if done:
		return
	t += minf(delta, 0.1)           # een hapering bij het laden slaat geen stuk van de beweging over
	var late := Time.get_ticks_msec() - _t0 > WALL_MAX_MS
	if late and full:
		skip()                     # rustig afmaken, niet springen
	if not full:
		if late or Fade.darkness() <= LIGHT:
			_finish()
		return
	if view.overview or view.cinema.active:      # iemand anders stuurt de camera
		_finish()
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
	while _greeted < _greeters.size() and t >= GREET[_greeted]:
		_greet(_greeters[_greeted], _greeted)
		_greeted += 1
	if t >= DURATION and Fade.darkness() <= LIGHT:
		_finish()

## Deze speler knikt en groet; bij de eerste kijkt de hele tafel op naar wie er aankomt.
func _greet(seat: int, k: int) -> void:
	if view.director != null:
		if k == 0:
			view.director.glance_all(view.camera.global_position, 2.2)
		view.director._look(seat, view.camera.global_position, 2.0, 2)
		var a = view.director.actor(seat)
		if a != null:
			a.play_emote(AvatarSocial.NOD)
	if view.dealer != null and k == 0:
		view.dealer.glance(view.SEAT_CAM_POS, 1.6)
	var vo = view.voices
	if vo != null and vo.enabled() and vo.chatter():
		vo._greeted = true               # niet nog eens bij de eerste hand
		vo.say(seat, [Voice.variant("greet")])

func skip() -> void:
	if not full:
		return
	if _skip_from < 0.0:
		_skip_from = t
		_skip_pose = view.rig.transform
		Fade.hurry(0.2)

func _input(event: InputEvent) -> void:
	if done or not full:
		return
	var press: bool = (event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]) \
		or (event is InputEventKey and event.pressed and not event.echo)
	if press:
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
	finished.emit()
	queue_free()
