extends VBoxContainer
## Stem kiezen in de Character Creator: automatisch, een van de TTS-stemmen (met "Listen"), of je eigen stem.
## Eigen stem: per zin opnemen met de microfoon (Record / Stop, maximaal 4 s), terugluisteren, opnieuw doen.
## Opnames: Documenten\My Games\Velvet Table\voice\<regel>.wav (Voice.own_path). Ontbrekende zinnen en bedragen
## spreekt je automatische TTS-stem. In LAN horen anderen (nog) je gekozen TTS-stem, niet je opnames.

const UiTheme = preload("res://game/ui_theme.gd")
const Voice = preload("res://game/voice.gd")
const Audio = preload("res://game/audio.gd")
const AvatarAppearance = preload("res://game/avatar/avatar_appearance.gd")
const Session = preload("res://game/session.gd")
const GameLog = preload("res://game/game_log.gd")

const REC_BUS := "Opname"
const MAX_REC := 4.0

signal changed                            # de stem van het personage is veranderd

var look                                  # AvatarAppearance die bewerkt wordt (gedeeld met het creator-scherm)
var _option: OptionButton
var _ids: Array = []                      # index in _option -> stem ("" automatisch, "m1", ..., "own")
var _own_box: VBoxContainer
var _own_status: Label
var _player: AudioStreamPlayer
var _queue: Array = []
var _queue_voice := ""
var _mic: AudioStreamPlayer
var _rec: AudioEffectRecord
var _rec_line := ""
var _rec_time := 0.0
var _rec_buttons := {}

func _ready() -> void:
	add_theme_constant_override("separation", 6)
	Audio.ensure_buses()
	_player = AudioStreamPlayer.new()
	_player.bus = Audio.BUS_VOICE
	add_child(_player)
	_player.finished.connect(_play_next)
	var hint := UiTheme.label(tr("Your character says its actions out loud at the table."), 14, UiTheme.GOLD_DIM)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(hint)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	add_child(row)
	_option = OptionButton.new()
	_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_option.fit_to_longest_item = false
	row.add_child(_option)
	_option.item_selected.connect(_on_pick)
	var listen := Button.new()
	listen.text = tr("Listen")
	listen.focus_mode = Control.FOCUS_NONE
	listen.pressed.connect(preview)
	row.add_child(listen)
	_own_box = VBoxContainer.new()
	_own_box.add_theme_constant_override("separation", 4)
	add_child(_own_box)
	_build_own()
	set_process(false)

func _fill_options() -> void:
	_option.clear()
	_ids = [""]
	_option.add_item(tr("Automatic (%s)") % _label(Voice.automatic(look)))
	for id in Voice.all_ids():
		_ids.append(id)
		_option.add_item(_label(id))
	_ids.append(Voice.OWN)
	_option.add_item(tr("My own voice (recorded)"))

func _label(id: String) -> String:
	var v: Dictionary = Voice.index().get("voices", {}).get(id, {})
	if v.is_empty():
		return tr("none")
	var g := tr("Male") if v.get("gender") == "m" else tr("Female")
	return "%s %s - %s" % [g, id.substr(1), TranslationServer.translate(str(v.get("label", "")))]

## Zet het paneel gelijk met een (nieuw) uiterlijk.
func set_look(a) -> void:
	look = a
	if _option == null:
		return
	_fill_options()
	var k := _ids.find(str(look.voice) if look != null else "")
	_option.select(maxi(k, 0))
	_own_box.visible = look != null and look.voice == Voice.OWN
	_update_own_status()

func _on_pick(k: int) -> void:
	if look == null or k < 0 or k >= _ids.size():
		return
	look.voice = _ids[k]
	_own_box.visible = look.voice == Voice.OWN
	_update_own_status()
	changed.emit()
	if look.voice != Voice.OWN:
		preview()

## Voorbeeldzin in de gekozen stem: "Raise to four hundred." (eigen stem: alles wat je hebt opgenomen).
func preview() -> void:
	if look == null:
		return
	_queue.clear()
	if look.voice == Voice.OWN:
		for l in Voice.OWN_LINES:
			if FileAccess.file_exists(Voice.own_path(l)):
				_queue.append("own:" + l)
		if _queue.is_empty():
			return
	else:
		_queue = [Voice.variant("raise_to")] + Voice.number_keys(400) + [Voice.variant("nice_hand")]
	_queue_voice = Voice.preferred(look)
	_player.stop()
	_play_next()

func _play_next() -> void:
	while not _queue.is_empty():
		var l: String = _queue.pop_front()
		var s: AudioStream = Voice.own_stream(l.substr(4)) if l.begins_with("own:") else Voice.stream(_queue_voice, l)
		if s != null:
			_player.stream = s
			_player.play()
			return

# ------------------------------------------------------------------ eigen stem opnemen

func _build_own() -> void:
	var hint := UiTheme.label(tr("Record each line with your microphone (max. 4 seconds). Amounts and lines you skip are spoken by your automatic voice. Other players hear your automatic voice for now."), 13, UiTheme.GOLD_DIM)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_own_box.add_child(hint)
	for i in Voice.OWN_LINES.size():
		var line: String = Voice.OWN_LINES[i]
		var r := HBoxContainer.new()
		r.add_theme_constant_override("separation", 6)
		_own_box.add_child(r)
		var cap := UiTheme.label(Voice.OWN_CAPTIONS[i], 15)
		cap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r.add_child(cap)
		var rec := Button.new()
		rec.text = tr("Record")
		rec.focus_mode = Control.FOCUS_NONE
		rec.pressed.connect(func(): _toggle_record(line))
		r.add_child(rec)
		var play := Button.new()
		play.text = tr("Play")
		play.focus_mode = Control.FOCUS_NONE
		play.pressed.connect(func():
			var s := Voice.own_stream(line)
			if s != null:
				_queue.clear()
				_player.stream = s
				_player.play())
		r.add_child(play)
		var del := Button.new()
		del.text = "x"
		del.tooltip_text = tr("Delete this recording")
		del.focus_mode = Control.FOCUS_NONE
		del.pressed.connect(func():
			DirAccess.remove_absolute(Voice.own_path(line))
			Voice.forget_own(line)
			_update_own_status())
		r.add_child(del)
		_rec_buttons[line] = [rec, play, del]
	_own_status = UiTheme.label("", 14, UiTheme.GOLD_DIM)
	_own_box.add_child(_own_status)

func _update_own_status() -> void:
	if _own_status == null:
		return
	if not mic_allowed():
		_own_status.text = tr("Microphone input is not available.")
	else:
		_own_status.text = tr("%d of %d lines recorded") % [Voice.own_count(), Voice.OWN_LINES.size()]
	for line in _rec_buttons:
		var has := FileAccess.file_exists(Voice.own_path(line))
		_rec_buttons[line][1].disabled = not has
		_rec_buttons[line][2].disabled = not has
		_rec_buttons[line][0].text = tr("Stop") if _rec_line == line else (tr("Record again") if has else tr("Record"))

## Mag de microfoon open? Alleen in een gewone (niet-test, niet-gedempte, niet-headless) sessie met invoer aan.
static func mic_allowed() -> bool:
	return not Audio.silent() and not Session.test_mode and not Session.mute \
		and bool(ProjectSettings.get_setting("audio/driver/enable_input", false))

func _ensure_mic() -> bool:
	if _rec != null:
		return true
	var bi := AudioServer.get_bus_index(REC_BUS)
	if bi < 0:
		AudioServer.add_bus()
		bi = AudioServer.bus_count - 1
		AudioServer.set_bus_name(bi, REC_BUS)
		AudioServer.set_bus_mute(bi, true)     # opnemen, niet terug laten horen (geen rondzingen)
		AudioServer.add_bus_effect(bi, AudioEffectRecord.new())
	for k in AudioServer.get_bus_effect_count(bi):
		if AudioServer.get_bus_effect(bi, k) is AudioEffectRecord:
			_rec = AudioServer.get_bus_effect(bi, k)
	if _rec == null:
		return false
	_rec.format = AudioStreamWAV.FORMAT_16_BITS
	_mic = AudioStreamPlayer.new()
	_mic.stream = AudioStreamMicrophone.new()
	_mic.bus = REC_BUS
	add_child(_mic)
	return true

func _toggle_record(line: String) -> void:
	if _rec_line == line:
		_stop_record()
		return
	if _rec_line != "":
		_stop_record()
	# De microfoon gaat alleen open als de speler zelf op Record drukt; nooit headless, in testmodus of met --mute.
	if not mic_allowed() or not _ensure_mic():
		return
	_player.stop()
	_rec_line = line
	_rec_time = 0.0
	GameLog.info("Microfoon geopend (opname '%s')" % line)
	_mic.play()
	_rec.set_recording_active(true)
	set_process(true)
	_update_own_status()

func _stop_record() -> void:
	if _rec_line == "" or _rec == null:
		return
	var line := _rec_line
	_rec_line = ""
	set_process(false)
	_rec.set_recording_active(false)
	var wav: AudioStreamWAV = _rec.get_recording()
	_mic.stop()
	GameLog.info("Microfoon gesloten")
	if wav != null and wav.get_length() > 0.15:
		wav.save_to_wav(Voice.own_path(line))
		Voice.forget_own(line)
	_update_own_status()

func _process(dt: float) -> void:
	_rec_time += dt
	if _rec_line != "" and _rec_time >= MAX_REC:
		_stop_record()

func _exit_tree() -> void:
	if _rec_line != "":
		_stop_record()
