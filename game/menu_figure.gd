extends Node3D
## Het actieve personage in 3D op het dek van het hoofdmenu (MenuBackdrop), met een eigen rustige camerabaan eromheen.
## Het personage wordt op een werkdraad gebouwd (een MetaHuman-gezicht kost enkele honderden milliseconden), zodat camera en
## knoppen blijven lopen; het vorige blijft staan tot het nieuwe klaar is. finish() wacht op een lopende bouw: de bouwers
## hebben gedeelde caches, dus er mag nooit tegelijk op de hoofddraad gebouwd worden.

signal shown                     # het gevraagde personage staat er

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
var _task := -1
var _made: Node3D
var _made_key := ""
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
	if app.key() == _key or _task >= 0:
		return
	_start()

func is_busy() -> bool:
	return _task >= 0

func _start() -> void:
	var app = _want
	_made_key = app.key()
	if elsewhere.is_valid() and elsewhere.call():
		_made = Builder.new().build(app)
		_place_made()
		return
	_task = WorkerThreadPool.add_task(func():
		var t0 := Time.get_ticks_usec()
		_made = Builder.new().build(app)
		build_ms = (Time.get_ticks_usec() - t0) / 1000.0, true, "menu-personage")

func _process(_dt: float) -> void:
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		_take()
		if _want != null and _want.key() != _key:
			_start()                # intussen alweer een ander gekozen
	if actor != null and _backdrop != null:
		actor.set_rest_gaze(_backdrop.view.camera.global_position)

## Wacht op de werkdraad zonder vast te lopen. Gewoon wachten kan niet: load() op de werkdraad wacht zelf op de renderserver,
## en die wordt door deze draad afgehandeld (gemeten: het spel bleef voorgoed hangen).
func _join() -> void:
	while not WorkerThreadPool.is_task_completed(_task):
		RenderingServer.force_sync()
		OS.delay_msec(1)
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1

func _take() -> void:
	_join()
	if _want != null and _want.key() != _made_key:
		_made.free()                # achterhaald: niet nog even laten zien
		_made = null
		return
	_place_made()

func _place_made() -> void:
	if actor != null:
		actor.queue_free()
	actor = Actor.new()
	add_child(actor)
	actor.setup(_made, false, 77)
	actor.set_mood(1)
	actor.set_rest_gaze(_backdrop.view.camera.global_position)
	_made = null
	_key = _made_key
	shown.emit()

## Wacht op een lopende bouw (voor iets anders personages gaat bouwen).
func finish() -> void:
	if _task >= 0:
		_take()

func greet() -> void:
	if actor != null:
		actor.play_emote(Social.emote_index("nod"))

func _exit_tree() -> void:
	if _task >= 0:
		_join()
		if _made != null:
			_made.free()
