extends Node3D
## Het actieve personage in 3D op het dek van het hoofdmenu (MenuBackdrop), met een eigen rustige camerabaan eromheen.
## Het personage wordt op een werkdraad gebouwd (figure_build.gd), zodat camera en knoppen blijven lopen; het vorige blijft staan
## tot het nieuwe klaar is. main.gd wacht per beeld op een lopende bouw voor het naar iets anders gaat.

signal shown                     # het gevraagde personage staat er

const Build = preload("res://game/figure_build.gd")
const Builder = preload("res://game/avatar/creator_avatar_builder.gd")
const Actor = preload("res://game/avatar/avatar_actor.gd")
const Social = preload("res://game/avatar/avatar_social.gd")

const SPOT := Vector3(1.28, 0.0, 1.62)      # naast de tafel, tussen twee stoelen
const SIDE := 0.62                           # zoveel staat hij rechts van het midden van het beeld (m)
const DIST := 2.05

var actor: Node3D
var build_ms := 0.0
var elsewhere := Callable()       # () -> bool: bouwt de hoofddraad nu zelf personages (portretten)? Dan ook hier op de hoofddraad
var _backdrop
var _key := ""                    # wat er staat
var _want = null                  # AvatarAppearance die er moet komen
var _want_key := ""
var _job = null                   # Build
var hold := false                 # niets nieuws beginnen
var _light: SpotLight3D

func setup(backdrop) -> void:
	_backdrop = backdrop
	backdrop.view.ship.add_child(self)
	backdrop.path = _camera_at
	position = SPOT
	rotation.y = PI + 0.12         # personages kijken naar -Z; de camera staat aan de +Z-kant
	# zacht warm licht van voren: de zon staat achter hem
	_light = SpotLight3D.new()
	_light.light_color = Color(1.0, 0.87, 0.72)
	_light.light_energy = 5.5
	_light.spot_range = 5.0
	_light.spot_angle = 26.0
	_light.spot_angle_attenuation = 1.6
	_light.shadow_enabled = false
	add_child(_light)
	_light.look_at_from_position(global_transform * Vector3(0.9, 2.3, -2.2), global_transform * Vector3(0, 1.2, 0), Vector3.UP)

## Camera voor MenuBackdrop: trage boog van een paar graden, het personage blijft op zijn plek in beeld.
func _camera_at(t: float) -> Array:
	var w := TAU * t / 90.0
	var a := deg_to_rad(5.0) * sin(w) + deg_to_rad(1.6) * sin(w * 2.3 + 1.0)
	var b := Basis(Vector3.UP, a)
	var pos := SPOT - b.x * SIDE + b.z * (DIST + 0.10 * sin(w * 1.3 + 0.4))
	pos.y = 1.40 + 0.03 * sin(w * 0.9 + 2.0)
	return [pos, pos - b.z * 3.0 + Vector3(0, -0.56, 0)]

func show_look(app) -> void:
	_want = app
	_want_key = app.key()
	_next()

## Wat er gevraagd is bouwen, als dat nog niet loopt of staat. Niet zolang `hold` (het menu gaat net weg).
func _next() -> void:
	if hold or _want == null or _want_key == _key or _job != null or Build.busy():
		return
	if elsewhere.is_valid() and elsewhere.call():
		_place(Builder.new().build(_want), _want_key)
	else:
		_job = Build.start(_want)

func is_busy() -> bool:
	return _job != null

func _process(_dt: float) -> void:
	if _job != null and _job.done():
		var made: Node3D = _job.take()
		build_ms = _job.ms
		var key: String = _job.key
		_job = null
		if key == _want_key:
			_place(made, key)
		elif made != null:
			made.free()             # achterhaald: niet nog even laten zien
	_next()
	if actor != null and _backdrop != null:
		actor.set_rest_gaze(_backdrop.view.camera.global_position)

func _place(made: Node3D, key: String) -> void:
	_key = key
	if made == null:
		return
	if actor != null:
		actor.queue_free()
	actor = Actor.new()
	add_child(actor)
	actor.setup(made, false, 77)
	actor.set_mood(1)
	actor.set_rest_gaze(_backdrop.view.camera.global_position)
	shown.emit()

func greet() -> void:
	if actor != null:
		actor.play_emote(Social.emote_index("nod"))

func _exit_tree() -> void:
	if _job != null:
		_job.drop(get_tree())       # niet wachten: hij loopt los af, zie figure_build.gd
		_job = null
