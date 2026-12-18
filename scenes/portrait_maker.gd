extends Node
## Kleine portretten van het eigen personage voor de menu-kaart en de New Session-kop (R2-098).
## Het portret wordt opnieuw gemaakt uit dezelfde uiterlijkgegevens als het grote personage: gezicht, haar, kleding én
## accessoires (bril, hoed, ...). De studio (AvatarStudio) levert licht en achtergrond; de camera staat op ooghoogte en
## kadert hoofd en schouders met ruimte voor haar en een hoge hoed.
##
## De cache-sleutel is `App.key()`: die bevat alle velden van AvatarAppearance, inclusief de accessoires (`ac`) en de
## winkelaccessoires (`ex`). Een bril of hoed erbij geeft dus een nieuwe sleutel en een nieuw portret. De beelden blijven
## alleen in het geheugen (er zit MetaHuman-data in); nooit op schijf.
##
## Nooit bouwen terwijl FigureBuild op een werkdraad een personage bouwt: de bouwers delen statische caches.

const App = preload("res://game/avatar/avatar_appearance.gd")
const Builder = preload("res://game/avatar/creator_avatar_builder.gd")
const Actor = preload("res://game/avatar/avatar_actor.gd")
const Studio = preload("res://game/avatar/avatar_studio.gd")
const FigureBuild = preload("res://game/figure_build.gd")

signal made(key: String, tex: Texture2D)

const SIZE := Vector2i(216, 248)
const FOV := 22.0
const DIST := 2.25
const KEEP := 24

static var _cache := {}            # look.key() -> ImageTexture
static var _order: Array = []      # sleutels, oudste eerst (begrensde cache)

static func cached(key: String) -> Texture2D:
	return _cache.get(key)

static func cache_has(key: String) -> bool:
	return _cache.has(key)

static func clear_cache() -> void:
	_cache.clear()
	_order.clear()

static func possible() -> bool:
	return DisplayServer.get_name() != "headless"

var _want = null                   # AvatarAppearance die nog gemaakt moet worden
var _want_key := ""
var _busy := false
var _vp: SubViewport
var _studio: Node3D
var _cam: Camera3D
var _actor: Node3D
var _make_key := ""
var _wait := 0

func _ready() -> void:
	set_process(true)

## Vraag een portret voor dit uiterlijk; al in de cache of headless = niets doen.
func request(app) -> void:
	if app == null or not possible():
		return
	var key: String = app.key()
	if _cache.has(key):
		return
	_want = app.duplicate_app()
	_want_key = key

func _process(_dt: float) -> void:
	if not possible():
		return
	if _busy:
		if _wait > 0:
			_wait -= 1
			return
		_keep()
		return
	if _want == null or _cache.has(_want_key) or FigureBuild.busy():
		return
	_start()

## Eén portret per keer, op de hoofddraad (alleen als er geen menupersonage op een werkdraad gebouwd wordt).
func _start() -> void:
	_build_studio()
	var app = _want
	_make_key = _want_key
	_want = null
	if _actor != null:
		_actor.queue_free()
		_actor = null
	var built: Node3D = Builder.new().build(app)
	if built == null:
		return
	_actor = Actor.new()
	_studio.turntable.add_child(_actor)
	_actor.setup(built, false, 11)
	var y := 1.58
	var rig = _actor.get("rig")
	if rig != null and rig.get("eyes") != null and rig.eyes.size() > 0:
		y = (rig.eyes[0] as Node3D).global_position.y
	# portretcamera op ooghoogte; genoeg ruimte boven het hoofd voor haar en een hoge hoed
	_cam.fov = FOV
	_cam.position = Vector3(0, y, -DIST)
	_cam.look_at(Vector3(0, y - 0.08, 0), Vector3.UP)
	_actor.set_rest_gaze(_cam.global_position)
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_busy = true
	_wait = 5

func _keep() -> void:
	_busy = false
	if _vp == null:
		return
	var im := _vp.get_texture().get_image()
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	if im == null or im.is_empty():
		return
	if im.get_size() != SIZE:
		im.resize(SIZE.x, SIZE.y, Image.INTERPOLATE_BILINEAR)
	im.generate_mipmaps()
	var tex := ImageTexture.create_from_image(im)
	_cache[_make_key] = tex
	_order.append(_make_key)
	while _order.size() > KEEP:
		var old: String = _order.pop_front()
		if old != _make_key:
			_cache.erase(old)
	made.emit(_make_key, tex)

func _build_studio() -> void:
	if _vp != null:
		return
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.size = SIZE
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_vp)
	_studio = Studio.new()
	_vp.add_child(_studio)
	_studio.build(true)
	_cam = _studio.camera
	_cam.fov = FOV
	_cam.near = 0.05
