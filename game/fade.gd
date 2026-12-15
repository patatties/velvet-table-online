extends RefCounted
## Zwarte overgang tussen schermen (hangt als CanvasLayer aan de root, blijft bestaan over scènewissels).

static var _layer: CanvasLayer = null
static var _rect: ColorRect = null
static var _tw: Tween = null

static func _ensure(tree: SceneTree) -> void:
	if _layer != null and is_instance_valid(_layer):
		return
	_layer = CanvasLayer.new()
	_layer.name = "Fade"
	_layer.layer = 100
	_rect = ColorRect.new()
	_rect.color = Color(0.006, 0.013, 0.010, 1.0)
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.modulate.a = 0.0
	_layer.add_child(_rect)
	tree.root.add_child.call_deferred(_layer)

## Naar zwart, dan `then` aanroepen (bv. van scène wisselen).
static func out_then(tree: SceneTree, then: Callable, secs := 0.55) -> void:
	_ensure(tree)
	if _tw != null and _tw.is_valid():
		_tw.kill()
	_rect.mouse_filter = Control.MOUSE_FILTER_STOP
	_tw = _layer.create_tween()
	_tw.tween_property(_rect, "modulate:a", 1.0, secs).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	_tw.tween_callback(then)

## Van zwart terug naar beeld (begint direct zwart als er nog geen overgang liep).
static func fade_in(tree: SceneTree, secs := 0.9, from_black := false) -> void:
	_ensure(tree)
	if from_black:
		_rect.modulate.a = 1.0
	if _tw != null and _tw.is_valid():
		_tw.kill()
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tw = _layer.create_tween()
	_tw.tween_interval(0.08)
	_tw.tween_property(_rect, "modulate:a", 0.0, secs).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

## Hoe donker is het beeld nu (0 = licht, 1 = zwart)?
static func darkness() -> float:
	return _rect.modulate.a if _rect != null and is_instance_valid(_rect) else 0.0

## Een lopende fade-in sneller afmaken (aankomst overgeslagen).
static func hurry(secs: float) -> void:
	if darkness() <= 0.0:
		return
	if _tw != null and _tw.is_valid():
		_tw.kill()
	_tw = _layer.create_tween()
	_tw.tween_property(_rect, "modulate:a", 0.0, secs)

static func clear() -> void:
	if _rect != null and is_instance_valid(_rect):
		if _tw != null and _tw.is_valid():
			_tw.kill()
		_rect.modulate.a = 0.0
		_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
