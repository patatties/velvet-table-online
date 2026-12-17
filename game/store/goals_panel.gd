extends PanelContainer
## Herbruikbaar paneel met de dagdoelen van vandaag (en op verzoek de eerstvolgende mijlpalen). Gebruik in het storescherm:
##
##     var p := GoalsPanel.new()
##     p.setup(Profile.current())          # optioneel: p.show_milestones = false vóór setup
##     parent.add_child(p)
##
## Ververst zichzelf als het profiel verandert (na elke hand). Geeft geen invoer; zet zelf een minimumbreedte met
## custom_minimum_size als het in een smalle kolom moet. Huisstijl: groen paneel, goud voor bedragen.

const UiTheme = preload("res://game/ui_theme.gd")
const Goals = preload("res://game/store/goals.gd")
const Mats = preload("res://game/materials.gd")

var show_milestones := true
var max_milestones := 3
var profile
var _box: VBoxContainer

func setup(p) -> void:
	profile = p
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_stylebox_override("panel", UiTheme.glow_box(Color(UiTheme.PANEL, 0.93), Color(UiTheme.GOLD_DIM, 0.9), Color(0, 0, 0, 0.4), 10, 1, 9, 14))
	custom_minimum_size.x = maxf(custom_minimum_size.x, 300.0)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 5)
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_box)
	if profile.has_signal("changed") and not profile.changed.is_connected(refresh):
		profile.changed.connect(refresh)
	refresh()

func _exit_tree() -> void:
	if profile != null and profile.changed.is_connected(refresh):
		profile.changed.disconnect(refresh)

func refresh() -> void:
	if _box == null:
		return
	for c in _box.get_children():
		_box.remove_child(c)
		c.queue_free()
	_box.add_child(_title(TranslationServer.translate("DAILY GOALS")))
	for g in Goals.state(profile):
		_box.add_child(_row(g))
	if show_milestones:
		var next := Goals.next_milestones(profile)
		if not next.is_empty():
			var sep := HSeparator.new()
			sep.add_theme_stylebox_override("separator", UiTheme.box(Color(UiTheme.GOLD_DIM, 0.5), Color(UiTheme.GOLD_DIM, 0.5), 0, 0, 0))
			sep.custom_minimum_size.y = 1
			_box.add_child(sep)
			_box.add_child(_title(TranslationServer.translate("NEXT MILESTONES")))
			for m in next.slice(0, max_milestones):
				_box.add_child(_row(m))

func _title(t: String) -> Label:
	var l := UiTheme.label(t, 12, UiTheme.GOLD_DIM)
	l.add_theme_font_override("font", Mats.ui(500))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

func _row(g: Dictionary) -> Control:
	var done: bool = g["done"]
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(h)
	var t := UiTheme.label(str(g["text"]), 15, Color(UiTheme.CREAM, 0.55) if done else UiTheme.CREAM)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(t)
	var r := UiTheme.label(TranslationServer.translate("Done") if done else "%d / %d" % [g["progress"], g["target"]], 13,
		UiTheme.GOLD_DIM if done else Color(UiTheme.CREAM, 0.75))
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(r)
	var amt := UiTheme.label("+%d" % int(g["reward"]), 15, UiTheme.GOLD_DIM if done else UiTheme.GOLD_BRIGHT)
	amt.custom_minimum_size.x = 44
	amt.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	amt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(amt)
	var bar := ProgressBar.new()
	bar.min_value = 0
	bar.max_value = maxi(1, int(g["target"]))
	bar.value = g["progress"]
	bar.show_percentage = false
	bar.custom_minimum_size.y = 4
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if done:
		bar.modulate = Color(1, 1, 1, 0.4)
	v.add_child(bar)
	return v
