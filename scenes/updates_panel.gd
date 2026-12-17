extends VBoxContainer
## Instellingen > Updates: huidige versie, "Check for updates", status, "Download & install" met voortgang,
## "Restart to update", het vinkje "Check for updates on startup" en het tijdstip van de laatste controle.
## De logica zit in UpdateManager (en daaronder Updater); dit is alleen de weergave.

const UpdateManager = preload("res://game/update_manager.gd")
const BuildInfo = preload("res://game/build_info.gd")
const UiTheme = preload("res://game/ui_theme.gd")
const Settings = preload("res://game/settings.gd")
const Session = preload("res://game/session.gd")
const GameLog = preload("res://game/game_log.gd")

const CTRL_W := 210
const STATUS_W := 300
const STATUS_H := 46

var manager: Node
var _status: Label
var _last: Label
var _check_btn: Button
var _action_btn: Button
var _bar: ProgressBar

func _ready() -> void:
	add_theme_constant_override("separation", 4)
	manager = UpdateManager.get_instance(get_tree())
	_build()
	manager.changed.connect(_refresh)
	_refresh()
	if Session.update_hook:
		_run_hook.call_deferred()

func _build() -> void:
	# een compacte rij onder de drie kolommen: kop, versie, laatste controle, knoppen, voortgang, status
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 20)
	add_child(h)
	var head := UiTheme.overline(tr("Updates"), 13, UiTheme.GOLD_SOFT)
	head.custom_minimum_size.x = 78
	head.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(head)
	h.add_child(_pair(tr("Version"), BuildInfo.version_string(), UiTheme.GOLD, null))
	_last = UiTheme.label("", 16, UiTheme.GOLD_SOFT)
	h.add_child(_pair(tr("Last checked"), "", UiTheme.GOLD_SOFT, _last))
	# De statustekst heeft een vaste plek: altijd twee regels hoog en minstens STATUS_W breed, langere tekst wordt
	# afgekapt. Zo verandert de hoogte van de rij niet, en dus ook niet de schaal van het scherm (_fit_settings).
	_status = UiTheme.label("", 15, UiTheme.CREAM)
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.custom_minimum_size = Vector2(STATUS_W, STATUS_H)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.max_lines_visible = 2
	_status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_status.add_theme_constant_override("line_spacing", -4)
	_status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(_status)
	_check_btn = _button(h, tr("Check for updates"), _on_check)
	# De actieknop en de voortgangsbalk delen een vaste plek (nooit allebei zichtbaar): de rij blijft even breed.
	var slot := VBoxContainer.new()
	slot.custom_minimum_size = Vector2(CTRL_W, 38)
	slot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slot.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(slot)
	_action_btn = _button(slot, tr("Download & install"), _on_action)
	_bar = ProgressBar.new()
	_bar.custom_minimum_size = Vector2(120, 12)
	_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_bar.max_value = 1.0
	_bar.step = 0.001
	_bar.show_percentage = false
	_bar.visible = false
	slot.add_child(_bar)

## Bijschrift + waarde naast elkaar. Is `value_label` gegeven, dan wordt dat label gebruikt (later te vullen).
func _pair(caption: String, value: String, col: Color, value_label: Label) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	var cap := UiTheme.label(caption, 16, UiTheme.TEXT_DIM)
	cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(cap)
	var l := value_label if value_label != null else UiTheme.label(value, 16, col)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if value_label == null:
		l.text = value
	else:
		l.text = l.text
	h.add_child(l)
	return h

func _button(parent: Control, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", 15)
	b.custom_minimum_size = Vector2(CTRL_W, 38)
	b.pressed.connect(cb)
	parent.add_child(b)
	return b

func _on_check() -> void:
	manager.check()

func _on_action() -> void:
	if manager.state == UpdateManager.S.AVAILABLE:
		manager.install()
	elif manager.state == UpdateManager.S.READY:
		manager.restart()

## Tijdstip van de laatste geslaagde controle, in lokale tijd.
static func format_last_check(unix: int) -> String:
	if unix <= 0:
		return TranslationServer.translate("never")
	var bias := int(Time.get_time_zone_from_system().get("bias", 0)) * 60
	return Time.get_datetime_string_from_unix_time(unix + bias, true).substr(0, 16)

## Tekst bij de huidige toestand van de UpdateManager (Engels, voor de speler).
func status_text() -> String:
	var S = UpdateManager.S
	match manager.state:
		S.IDLE: return ""
		S.CHECKING: return tr("Checking…")
		S.UP_TO_DATE: return tr("You're up to date (v%s)") % manager.latest_version
		S.AVAILABLE:
			var t := tr("Update v%s available") % manager.latest_version
			match manager.install_block_reason():
				"editor": t += "\n" + tr("(can't be installed from the editor)")
				"test": t += "\n" + tr("(installing is off in test mode)")
			return t
		S.DOWNLOADING: return tr("Downloading v%s… %d%%") % [manager.latest_version, int(manager.progress * 100.0)]
		S.READY: return tr("v%s is ready. Restart now, or it installs when you quit.") % manager.latest_version
		S.OFFLINE: return tr("Can't reach the update server. Check your internet connection.")
		S.UNSUPPORTED: return tr("Updates are installed automatically on Windows.")
	match manager.code:
		"busy":
			if manager.retry_min == 1:
				return tr("GitHub is busy, try again in 1 minute.")
			if manager.retry_min > 1:
				return tr("GitHub is busy, try again in %d minutes.") % manager.retry_min
			return tr("GitHub is busy, try again later.")
		"server": return tr("The update server reported an error (%d). Try again later.") % manager.http_code
		"bad_reply": return tr("The update server sent an unreadable answer.")
		"no_package": return tr("The latest release has no download for this platform.")
		"not_writable": return tr("The game folder isn't writable, so the update can't be installed.")
		"checksums", "no_checksum": return tr("The update's checksums are missing. Nothing was installed.")
		"download": return tr("Download failed. Nothing was installed.")
		"checksum_mismatch": return tr("Checksum (SHA-256) mismatch. The download was discarded; nothing was installed.")
		"extract": return tr("The update package is damaged. Nothing was installed.")
		"replace": return tr("Couldn't replace the game file. The old version was kept.")
	return tr("Update failed. Nothing was installed.")

func _refresh() -> void:
	var S = UpdateManager.S
	var st: int = manager.state
	_status.text = status_text()
	_last.text = format_last_check(Settings.last_update_check)
	_check_btn.disabled = manager.is_busy() or st == S.READY
	_bar.visible = st == S.DOWNLOADING
	_bar.value = manager.progress
	_action_btn.visible = st == S.AVAILABLE or st == S.READY      # tijdens het downloaden neemt de voortgangsbalk de plek over
	if st == S.READY:
		_action_btn.text = tr("Restart to update")
		_action_btn.disabled = false
	else:
		_action_btn.text = tr("Download & install")
		_action_btn.disabled = st != S.AVAILABLE or manager.install_block_reason() != ""

## --update-hook: drukt zelf op de knoppen (controleren, installeren) en sluit af. Alleen voor tests.
func _run_hook() -> void:
	GameLog.info("update-hook: start (versie %s)" % BuildInfo.version())
	manager.changed.connect(_hook_step)
	_check_btn.pressed.emit()

func _hook_step() -> void:
	var S = UpdateManager.S
	match manager.state:
		S.AVAILABLE:
			GameLog.info("update-hook: update v%s gevonden; installeren" % manager.latest_version)
			if not _action_btn.disabled:
				_action_btn.pressed.emit()
		S.READY:
			GameLog.info("update-hook: v%s klaargezet (%s)" % [manager.latest_version, manager.message])
			_hook_quit(0)
		S.UP_TO_DATE, S.OFFLINE, S.ERROR, S.UNSUPPORTED:
			GameLog.info("update-hook: eind zonder installatie (state=%d code=%s): %s" % [manager.state, manager.code, manager.message])
			_hook_quit(1 if manager.state != S.UP_TO_DATE else 0)

func _hook_quit(code: int) -> void:
	manager.changed.disconnect(_hook_step)
	GameLog.info("update-hook: klaar (exitcode %d)" % code)
	get_tree().quit(code)
