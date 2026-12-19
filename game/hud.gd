extends CanvasLayer
## Eigen UI bovenop de 3D-scène. Alles staat in een veilig vlak rond het midden (standaard 16:9, instelbaar breder),
## zodat op ultrawide niets in de verste hoeken belandt:
##   boven-midden   één grote pot, straat en wie aan de beurt is
##   boven-rechts   compacte iconknoppen: camera (C), gebaren (G), menu (Esc)
##   onder-links    actielog (inklapbaar, L), kleur per actie en kaartsymbolen
##   onder-midden   eigen kaarten groot, handsterkte-hint, stack, beurt-ring
##   onder-rechts   aan de beurt: Fold / Check of Call / Bet of Raise to / All-in met slider;
##                  niet aan de beurt: voor-acties (Check/Fold, Check, Call any, Fold to any bet)

const Later = preload("res://game/later.gd")
const UiTheme = preload("ui_theme.gd")
const ChipStack = preload("chip_stack.gd")
const CardArt = preload("card_art.gd")
const HoleCard = preload("hole_card.gd")
const Settings = preload("settings.gd")
const Session = preload("session.gd")
const Bankroll = preload("store/bankroll.gd")
const Mats = preload("materials.gd")
const HudText = preload("hud_text.gd")
const SessionStats = preload("session_stats.gd")
const Winnings = preload("res://core/winnings.gd")
const HandHint = preload("hand_hint.gd")
const PreAction = preload("pre_action.gd")
const TurnCaption = preload("turn_caption.gd")
const MenuFlow = preload("menu_flow.gd")
const GameSettingsPanel = preload("game_settings_panel.gd")
const BetSlider = preload("bet_slider.gd")
const InputGuard = preload("input_guard.gd")
const PacingRef = preload("res://core/pacing.gd")
const TurnRing = preload("turn_ring.gd")
const IconButton = preload("icon_button.gd")
const EmoteWheel = preload("emote_wheel.gd")
const AvatarSocial = preload("res://game/avatar/avatar_social.gd")
const Posture = preload("res://game/avatar/posture.gd")
const HudLayout = preload("hud_layout.gd")
const CardRef = preload("res://core/card.gd")
const PkrSkin = preload("res://game/ui/pkr_skin.gd")
const PkrWidgets = preload("res://game/ui/pkr_widgets.gd")
const PkrEmoteList = preload("res://game/ui/pkr_emote_list.gd")
const AudioRef = preload("res://game/audio.gd")

const BankNote = preload("res://game/store/bank_note.gd")      # balans en gratis fiches op het eindscherm

signal menu_requested
signal restart_requested
signal camera_requested
signal mood_requested(mood: int)
signal emote_requested(emote: int)
signal directed_emote(emote: int, target_seat: int)      # gerichte reactie (openbaar signaal voor later netwerk)

const SHORTCUTS := {
	"F": "fold", "C": "check_call", "R": "raise", "Space": "peek", "P": "peek_alias",
	"1-5": "quick_emote_groups", "Tab": "next_camera", "Enter": "chat_focus",
	"K": "check_call_alias", "A": "all_in", "N": "skip_hand", "E/G": "emote_list", "6-0": "quick_reactions",
	"L": "toggle_log", "V": "cycle_posture",
}
const MIN_LABEL := 12          # kleinste lettergrootte (virtuele ontwerppixels, 1080p-basis)
const PRE_DELAY := 0.35        # voor-actie: even zichtbaar wachten voor hij verstuurd wordt
## Dekking van de panelen onderin (eigen kaarten, acties, voor-acties, log): fiches en tafel erachter mogen de tekst niet storen.
const PANEL_ALPHA := 0.86
## Eigen kaartenhouder in het HUD-paneel: twee kaarten van 104 x 146, geschaald naar ~117 px hoog (A16).
const PREVIEW_SIZE := Vector2(228, 178)
const PREVIEW_SCALE := 0.80
## Snelreactie- en hoekpanelen staan standaard ingeklapt (A1/A3); de staat blijft binnen de sessie onthouden.
static var _presence_open := false
static var _log_expanded := false
# R2-016: rustige tafelstand onthouden per camerastand (stoel / bovenaanzicht): log dicht en reacties ingeklapt,
## tenzij de speler het in die stand zelf open zette.
static var _log_by_cam := {}
static var _presence_by_cam := {}
var _cam_was_over := false
## Cursor verstoppen na 2 s inactiviteit tijdens het spel (D90).
const CURSOR_IDLE := 2.0
## Hoe lang de eigen kaarten zichtbaar blijven na de expliciete kijkactie (P) in de stand "alleen zelf kijken".
const PEEK_SECS := 3.0

## Klein concept van de gekozen inzet: een paar fiches naast de schuif (review VT-134). Tekent alleen; de stapel,
## het bedrag en de inzet zelf veranderen hier nooit door. Verdwijnt door de waarde op 0 te zetten.
class ConceptChips extends Control:
	const ChipStack = preload("res://game/chip_stack.gd")
	const MAX_SHOWN := 4
	const R := 6.0
	var amount := 0

	func _init() -> void:
		custom_minimum_size = Vector2(38, 26)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		focus_mode = Control.FOCUS_NONE
		set_process(false)

	func set_value(v: int) -> void:
		if v != amount:
			amount = maxi(v, 0)
			queue_redraw()

	## Eerste paar fiches van de stapelverdeling van dit bedrag (hoogste waarden eerst); nooit meer dan max_n.
	static func chip_values(v: int, max_n := MAX_SHOWN) -> Array:
		var out: Array = []
		if v <= 0:
			return out
		for pair in ChipStack.display_breakdown(v):
			var d: int = int(pair[0])
			for k in int(pair[1]):
				if out.size() >= max_n:
					return out
				out.append(d)
		return out

	func _draw() -> void:
		var vals := chip_values(amount)
		if vals.is_empty():
			return
		var step := minf(8.0, (size.x - R * 2.0 - 2.0) / maxf(float(vals.size() - 1), 1.0)) if vals.size() > 1 else 0.0
		var y := size.y - R - 2.0
		for i in vals.size():
			var col: Color = ChipStack.COLORS.get(int(vals[i]), Color(0.8, 0.75, 0.6))
			var c := Vector2(R + 1.0 + i * step, y - (i % 2) * 1.5)
			draw_circle(c + Vector2(0, 1.0), R + 0.6, Color(0, 0, 0, 0.55))
			draw_circle(c, R, col)
			draw_arc(c, R, 0, TAU, 18, Color(0.95, 0.88, 0.65, 0.75), 1.0, true)
			draw_arc(c, R * 0.45, 0, TAU, 12, Color(1, 1, 1, 0.25), 1.0, true)

var ctrl
var view                       # TableView (voor handnamen bij de showdown); mag null zijn
var root: Control
var safe: Control
var pot_label: Label
var pot_panel: PanelContainer
var landing_panel: PanelContainer    # R2-090: compacte status (eigen stoel, blinds, pot) al bij landing, vóór de kaarten
var landing_label: Label
var street_label: Label
var turn_label: Label
var stack_label: Label
var my_bet_cap: Label           # eigen inzet in deze ronde (de 3D-fiches liggen onder het eigen paneel)
var my_bet_label: Label
var log_col: Control               # kolom linksonder (log + chat); R2-009: hangt aan de echte vensterrand
var log_panel: PanelContainer
var log_box: RichTextLabel       # volledige geschiedenis (alleen zichtbaar als het log is uitgeklapt)
var log_compact: RichTextLabel   # compacte weergave: de laatste 2-3 regels (standaard)
var log_toggle: Button
var last_action: RichTextLabel   # bovenaan het log: de laatste handeling, groot (ook als het log compact is)
var _compact_lines: Array = []   # laatste regels voor de compacte weergave (zonder kop/uitslag)
var _last_raw := ""
var btn_fold: Button
var btn_call: Button
var btn_raise: Button
var btn_allin: Button
var slider: HSlider
var presets: Array = []
## C-04/CLD-006: preflop min/2,5x/3x/4x BB/pot/max; postflop min/½ pot/¾ pot/pot/max. De zes knoppen krijgen per
## straat hun label, tooltip en betekenis (_preset_keys); de zesde is postflop verborgen.
const PRESETS_PREFLOP := ["min", "2.5bb", "3bb", "4bb", "pot", "max"]
const PRESETS_POSTFLOP := ["min", "half", "3q", "pot", "max"]
var _preset_keys: Array = []
var action_panel: PanelContainer
var action_box: Control            # de eigen actierij (schuif + knoppen) binnen de ene actiebalk
var action_help: Label             # R2-018: vaste uitlegregel boven de knoppen (geen muisvolgende tooltip over knoppen)
var slider_min_lbl: Label          # R2-024: uiteinden van de schuif (minimum verhoging / maximum)
var slider_max_lbl: Label
var allin_row: Control             # R2-023: All-in achter een aparte bevestigingsstap, niet naast Raise
var allin_info: Label
var btn_allin_cancel: Button
var btn_more: Button
var _help_hover := ""
var _call_limit := -1              # R2-021: begrensde belofte van "Call up to X"
var _action_serial := 0            # R2-019: elke wissel van de actiebalk verhoogt dit; een ingedrukte knop van daarvóór telt niet
var _down_btn: Button
var _down_serial := -1
var pre_panel: Control             # voor-keuze binnen dezelfde actiebalk (geen tweede paneel, A22)
var pre_buttons: Dictionary = {}   # PreAction-modus -> Button
var _pre_labels: Dictionary = {}   # modus -> laatst gezette tekst (R2-022)
var _action_sep: Control
var ff_panel: PanelContainer       # na een eigen fold: "Fast-forward" en "Skip to next hand"
var ff_label: Label
var btn_skip: Button
var me_panel: PanelContainer
var tips_panel: PanelContainer
var _tips_t := 0.0
var _tips_shown := false
var me_ring: Control
var turn_badge: PanelContainer
var turn_badge_label: Label
var my_pos_badge: PanelContainer
var my_pos_label: Label
var log_ctx: Label
var quick_bar: PanelContainer
var quick_buttons: Array = []
var reply_btn: Button
var _reply_to: Dictionary = {}
var _reply_until := 0
var _quiet_seats: Dictionary = {}
var _my_bet_is_blind := false
var _bet_cancel := false
var hint_label: Label
var draw_label: Label
var end_panel: PanelContainer
var end_info: Label
var end_again: Button
var stats := SessionStats.new()
var end_label: Label
var emote_panel
var banner: PanelContainer
var banner_title: Label
var banner_cards: HBoxContainer   # R2-039: winnaarskaarten in de uitslag
var banner_sub: Label
var banner_extra: Label
var _banner_tw: Tween
var banner_burst: TextureRect
var _burst_tw: Tween
var preview: Control
var _preview_cards: Array = []
var _human_turn := false
var _lg: Dictionary = {}
var _shown: Dictionary = {}
var pre := PreAction.new()
var turn_cap := TurnCaption.new()
var flow := MenuFlow.new()
var menu_dim: ColorRect
var menu_layer: Control
var menu_panel: PanelContainer
var confirm_panel: PanelContainer
var settings_panel: PanelContainer
var btn_resume: Button
var btn_settings: Button
var btn_leave_menu: Button
var btn_keep: Button
var _intercept_close := false      # sluiten van het venster vraagt eerst om bevestiging
var guard := InputGuard.new()      # korte ongevoeligheid na een actie of wissel van bediening
var bet_edit: LineEdit             # bedrag intypen
var _bet_lo := 0
var _bet_hi := 0
var _bet_to := 0                   # het gekozen bedrag (raise to / bet to)
var note_panel: PanelContainer
var note_label: Label
var btn_leave_go: Button
var _note_tw: Tween
var _me_in := false            # eigen stoel speelt nog mee in deze hand (niet gefold, niet all-in)
var _folded := false           # eigen stoel heeft gefold (zelf, voor-actie of tijdsoverschrijding): kaarten gedimd, geen handhint
var _preview_key := ""          # welke twee kaarten er in het kaartpaneel staan (voor de onthul-fade, R2-035)
var _hole: Array = []
var _board: Array = []
var _hand_on := false
var presence_panel: PanelContainer        # compacte popover linksboven (standaard ingeklapt, A1)
var presence_trigger: Button              # klein knopje/icoon dat de popover opent
var _reveal_nodes: Array = []             # panelen die bij aanvang gefaseerd infaden (A33)
var _ui_revealed := false                 # pas zichtbaar na de eerste gedeelde kaarten (A33)
var _reveal_token := 0
var _idle_s := 0.0                        # seconden zonder muisbeweging (D90)
var _cursor_hidden := false
var posture_buttons: Dictionary = {}      # posture-id -> Button
var mood_buttons: Array = []              # 0..4 -> Button
var gesture_btn: Button
var card_mode_btn: Button
var concept_chips                       # ConceptChips naast de schuif (VT-134)
var _concept_live := false
var _peeking := false                     # eigen kaarten even zichtbaar na de kijkactie (stand 3, VT-106)
var _peek_token := 0
var recap_panel: PanelContainer           # terugblik van de laatste hand (VT-140)
var recap_title: Label
var recap_sub: Label
var recap_box: VBoxContainer
var recap_scroll: ScrollContainer
var recap_hint: Label
# --- PKR-HUD (WP2): hoekpanelen, boardpaneel, spelerslijst, drop-downs, emoterij, Peek-PiP
var board_panel: PanelContainer
var board_slots: Array = []          # 5 kaartgleuven in het boardpaneel
var board_cards_nodes: Array = []    # 5 HoleCard-nodes (deels verborgen)
var peek_panel: PanelContainer
var peek_tex_rect: TextureRect
var peek_cards: Array = []
var peek_fallback: Control
var peek_fallback_label: Label
var _peek_req_until := 0
var _pending_cam_mode := "dynamic"
var peek_active := false
var peek_token := 0
var topleft_bar: Control
var btn_show_menu: Button
var leave_label: Label
var info_panel: PanelContainer
var info_rows: Dictionary = {}       # name/game/hand/blinds/money -> HBoxContainer
var options_panel: PanelContainer
var option_buttons: Dictionary = {}  # away/muck/uncalled/autoblinds -> Button
var options_state := {"away": false, "muck": true, "uncalled": true, "autoblinds": true}
var turn_clock_left := -1.0             # PKR CLD-005: resterende eigen beurttijd (controller-tik, voor HUD/tests)
var turn_clock_bank_left := 0.0
var show_choice_last := -1              # TOONT (1) / NIET TONEN (0) van de mens
var players_panel: PanelContainer
var player_rows: Array = []          # [{row, sb, name, stack, bar, status}]
var player_status: Dictionary = {}   # seat -> {text, kind}
var camera_btn: Button
var mood_btn: Button
var btn_look: Button
var emote_row: HBoxContainer
var emote_buttons: Array = []
var chat_more_btn: Button
var chat_options_btn: Button
var history_tab: Button
var win_amount_label: Label
var win_click_label: Label
var _banner_is_win := false
var _cam_modes: Array = []
var _cam_index := 0
## PKR-HUD-aanvullingen (pkr-hud2): chatkleuren, groene emote-logregels, opties, handgeschiedenis.
const LOG_COLORS := {"emote": "5ee06a", "chat": "c9d6e8", "info": "f2f4f6", "win": "f4f6f8", "show": "f4f6f8",
	"board": "f4f6f8", "header": "c8d0d8", "returned": "f4f6f8"}
var _hand_history: Array = []
var _history_mode := false
var recap_close: Button
var _emote_pending := {}
var _emote_tok := 0
var _emote_seen_tok := -1
var _suppress_emote_once := false
var _social_sound_last := ""
var _social_sound_count := 0
var _social_log_last := ""

func setup(controller) -> void:
	ctrl = controller
	layer = 10
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.theme = UiTheme.make()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	safe = Control.new()
	safe.name = "SafeArea"
	safe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	safe.anchor_left = 0.5
	safe.anchor_right = 0.5
	safe.anchor_top = 0.0
	safe.anchor_bottom = 1.0
	root.add_child(safe)
	root.resized.connect(_layout_safe)
	_build_topleft()
	_build_board()
	_build_board_footer()
	_build_peek()
	_build_top()
	_build_players()
	_build_landing()
	_build_log()
	_build_me()
	_build_actions()
	_build_emote_row()
	_build_end_panel()
	_load_quiet()
	_build_emote_menu()
	_build_note()
	_build_recap()
	_build_history_tab()
	_build_menu()
	_build_banner()
	_build_tips()
	if ctrl.get("is_network") == true:
		_build_chat()
	_layout_safe()
	# A33: het spelbeeld is de koning; de HUD verschijnt pas na de eerste gedeelde kaarten, gefaseerd.
	safe.visible = false
	# pot_panel doet niet mee met de fade: die heeft al een eigen wissel-tween met de uitslagbanner (A35)
	_reveal_nodes = [topleft_bar, info_panel, options_panel, players_panel, board_panel, log_panel.get_parent(), action_panel, emote_row]
	if view != null and view.get("pot_stack") != null:
		view.pot_stack.show_label = false      # één pot: de HUD toont hem, niet ook nog een label boven de fiches
	_apply_card_mode()
	if view != null:
		if view.has_signal("camera_mode_changed"):
			view.camera_mode_changed.connect(_on_camera_mode_changed)
		if view.has_signal("peek_requested"):
			view.peek_requested.connect(_on_view_peek_requested)
	ctrl.hand_started.connect(_on_hand_started)
	ctrl.action_taken.connect(_on_action)
	ctrl.bets_swept.connect(_update_pot)
	ctrl.board_dealt.connect(_on_board)
	ctrl.turn_started.connect(_on_turn_started)
	ctrl.turn_ended.connect(_on_turn_ended)
	if ctrl.has_signal("turn_clock_tick"):
		ctrl.turn_clock_tick.connect(_on_turn_clock_tick)
	if ctrl.has_signal("away_changed"):
		ctrl.away_changed.connect(_on_away_changed)
	ctrl.showdown.connect(_on_showdown)
	ctrl.hand_finished.connect(_on_hand_finished)
	if view != null and view.get("win_chips") != null:
		# eigen stack telt mee op terwijl de gewonnen fiches binnenkomen, met een korte opbloei
		view.win_chips.stack_counted.connect(func(seat: int, v: int):
			if seat == ctrl.human_seat:
				stack_label.text = ChipStack.format_amount(v))
		view.win_chips.stack_bloom.connect(func(seat: int, s: float):
			if seat == ctrl.human_seat:
				_bloom_stack(s))
	if ctrl.has_signal("emote_played"):
		ctrl.emote_played.connect(func(seat: int, e: int, _lv: int = 1):
			_emote_seen_tok = _emote_tok
			if _emote_pending.is_empty() or int(_emote_pending.get("e", -1)) != e or Time.get_ticks_msec() - int(_emote_pending.get("t", 0)) > 500 or seat != ctrl.human_seat:
				# een emote/truc van iemand anders (of buiten de lijst om): ook een groene logregel
				var cat: Dictionary = _catalog_entry(e)
				if not cat.is_empty():
					var nm: String = ctrl.seat_name(seat)
					var line: String = tr(str(cat.get("log", "%s reacts"))) % nm
					_social_log_last = line
					_add_log(line, "emote")
			if seat == ctrl.human_seat and view != null and view.own_body != null and not view.own_body.hands_seen():
				_show_note(tr("You: %s") % AvatarSocial.emote_names()[clampi(e, 0, AvatarSocial.emote_names().size() - 1)], 2.0)
			elif seat != ctrl.human_seat:
				_on_neighbour_emote(seat, e))
	ctrl.log_line.connect(_on_log)
	if _follows():
		view.revealed.connect(_on_revealed)
	ctrl.invalid_action.connect(func(m): _on_log("! " + m))
	ctrl.session_finished.connect(_on_session_finished)
	if ctrl.has_signal("peek_requested"):
		ctrl.peek_requested.connect(_on_peek)
	if ctrl.has_signal("fast_forward_changed"):
		ctrl.fast_forward_changed.connect(func(_m): _refresh_ff())
	_set_buttons_enabled(false)
	_refresh_pre()
	_refresh_ff()
	_refresh_players()
	_refresh_info()
	_apply_log_state()

## Het veilige vlak in virtuele ontwerp-coördinaten (1920x1080 bij 16:9), geschaald met de viewporthoogte (A31/A32).
## Alle panelen staan in virtuele pixels binnen dit vlak; de schaal maakt ze fysiek groter op 1440p en kleiner op 720p.
func ui_scale() -> float:
	return HudLayout.scale_for(maxf(root.size.y, 1.0))

func _layout_safe() -> void:
	var vp := root.size
	var s := HudLayout.scale_for(maxf(vp.y, 1.0))
	var virt := vp / s
	var r := UiTheme.safe_rect(virt)
	safe.anchor_left = 0.0
	safe.anchor_top = 0.0
	safe.anchor_right = 0.0
	safe.anchor_bottom = 0.0
	safe.position = r.position * s
	safe.size = r.size
	safe.scale = Vector2(s, s)
	# R2-009: het log is een optioneel paneel en gebruikt de echte vensterbreedte: het hangt aan de linkerrand
	# van het venster (op 16:9 gelijk aan de veilige marge; op ultrawide schuift het naar de vrije rand).
	# log_col hangt in de PKR-indeling rechtsonder (geen verschuiving naar de linkerrand meer).
	_place_me_panel()
	if landing_panel != null:
		landing_panel.scale = Vector2(s, s)
		landing_panel.reset_size()
		var lw: float = landing_panel.size.x * s
		landing_panel.position = Vector2(round(virt.x * 0.5 * s - lw * 0.5), round(70.0 * s))

## Eén paneelstijl voor de hele tafel-HUD (A30): donker glas, dunne gouden hairline, vaste radius/padding.
func _panel_style(alpha := 0.86, pad_x := 12, pad_y := 8) -> StyleBoxFlat:
	return HudLayout.panel_style(alpha, pad_x, pad_y)

func _focus_style(c: Control) -> void:
	if c != null:
		c.add_theme_stylebox_override("focus", HudLayout.focus_box())

func _caption(text: String, col := UiTheme.GOLD_DIM) -> Label:
	var l := UiTheme.label(text, MIN_LABEL, col)
	l.add_theme_font_override("font", Mats.ui(500))
	return l

# ------------------------------------------------------------------ opbouw

## R2-090: golf A toont de HUD pas bij de eigen kaarten; tijdens de landing (deal gestart, kaarten nog onderweg) staat
## er al een compacte status: eigen stoel/positie, blinds en pot. De rest blijft gefaseerd na de eigen kaarten komen.
func _table_title() -> String:
	if ctrl == null:
		return "Velvet Table"
	for k in ["table_name", "table_title", "title"]:
		var v = ctrl.get(k)
		if v != null and str(v) != "":
			return str(v)
	return "Velvet Table"

## Top-left (PKR): zwarte pill SHOW MENU + pill LEAVE TABLE: <naam>.
func _build_topleft() -> void:
	var bar := HBoxContainer.new()
	bar.name = "TopLeft"
	bar.set_anchors_preset(Control.PRESET_TOP_LEFT)
	bar.position = Vector2(HudLayout.ZONE_SIDE, HudLayout.ZONE_SIDE)
	bar.add_theme_constant_override("separation", 8)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	topleft_bar = bar
	safe.add_child(bar)
	btn_show_menu = PkrWidgets.button(tr("Show menu"), toggle_menu, Vector2(118, 30), 11)
	btn_show_menu.name = "ShowMenu"
	btn_show_menu.tooltip_text = tr("Open the table menu (Esc)")
	btn_show_menu.add_theme_stylebox_override("normal", PkrSkin.pill_box(PkrSkin.GLASS, PkrSkin.SILVER_EDGE, 15, 14, 5))
	btn_show_menu.add_theme_stylebox_override("hover", PkrSkin.pill_box(Color(0.06, 0.09, 0.10, 0.95), PkrSkin.SILVER_BRIGHT, 15, 14, 5))
	bar.add_child(btn_show_menu)
	var lp := PanelContainer.new()
	lp.name = "LeaveTable"
	lp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lp.add_theme_stylebox_override("panel", PkrSkin.pill_box(Color(PkrSkin.GLASS, 0.72), Color(PkrSkin.SILVER_EDGE, 0.6), 15, 14, 5))
	bar.add_child(lp)
	leave_label = PkrSkin.label(tr("Leave table: %s") % _table_title(), 11, PkrSkin.SILVER, 600, true, 0.8)
	leave_label.name = "LeaveLabel"
	lp.add_child(leave_label)

## Bottom-left (PKR): boardpaneel met de vijf community cards (2D, teal vlak, zilveren rand, 430x215),
## met daarin de compacte pot/straat-regel. Géén eigen hole-cards-paneel.
func _build_board() -> void:
	board_panel = PanelContainer.new()
	board_panel.name = "BoardPanel"
	board_panel.add_to_group("plate_avoid")
	board_panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	board_panel.position = Vector2(HudLayout.ZONE_SIDE, -(215.0 + 18.0 + 32.0 + 6.0))
	board_panel.custom_minimum_size = Vector2(430, 215)
	board_panel.size = Vector2(430, 215)
	board_panel.add_theme_stylebox_override("panel", PkrSkin.board_box())
	safe.add_child(board_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	board_panel.add_child(v)
	# pot/straat/beurt compact bovenaan het boardpaneel (midden van het scherm blijft vrij)
	pot_panel = PanelContainer.new()
	pot_panel.name = "PotPanel"
	pot_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pot_panel.add_theme_stylebox_override("panel", PkrSkin.pill_box(Color(0, 0, 0, 0.42), Color(PkrSkin.SILVER_EDGE, 0.45), 11, 10, 2))
	v.add_child(pot_panel)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pot_panel.add_child(h)
	var cap := PkrSkin.label(tr("Pot"), 9, PkrSkin.SILVER, 600, true, 0.9)
	cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(cap)
	pot_label = PkrSkin.label("0", 18, PkrSkin.WHITE, 700, false, 0.4)
	pot_label.name = "PotLabel"
	pot_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pot_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pot_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.7))
	pot_label.add_theme_constant_override("shadow_offset_y", 1)
	h.add_child(pot_label)
	street_label = PkrSkin.label("", 10, PkrSkin.TEAL_BRIGHT, 700, true, 1.0)
	street_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(street_label)
	var sep := VSeparator.new()
	sep.add_theme_stylebox_override("separator", PkrSkin.button_box(Color(PkrSkin.SILVER_EDGE, 0.5), Color(0, 0, 0, 0), 0, 0, 0))
	sep.custom_minimum_size = Vector2(1, 16)
	sep.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(sep)
	turn_label = PkrSkin.label("", 10, PkrSkin.WHITE, 500, false, 0.3)
	turn_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	turn_label.clip_text = true
	h.add_child(turn_label)
	# de vijf community cards
	var center := CenterContainer.new()
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(center)
	var cards := HBoxContainer.new()
	cards.name = "BoardCards"
	cards.add_theme_constant_override("separation", 5)
	cards.alignment = BoxContainer.ALIGNMENT_CENTER
	cards.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(cards)
	for k in 5:
		var slot := PkrWidgets.card_slot(Vector2(76, 104))
		slot.name = "BoardSlot%d" % k
		cards.add_child(slot)
		board_slots.append(slot)
		var hc = HoleCard.new()
		hc.name = "BoardCard%d" % k
		var k_scale := 0.62
		hc.scale = Vector2(k_scale, k_scale)
		hc.position = Vector2(-1.6, 0.5)
		hc.visible = false
		slot.add_child(hc)
		board_cards_nodes.append(hc)
	_refresh_board()

## Footer linksonder (PKR): LOOK AT CARDS (oogknop) boven het boardpaneel + camera- en mood-dropdown eronder.
func _build_board_footer() -> void:
	# oogknop + label LOOK AT CARDS, linksboven het boardpaneel
	btn_look = Button.new()
	btn_look.name = "LookAtCards"
	btn_look.tooltip_text = tr("Look at your cards (Space or P)")
	btn_look.focus_mode = Control.FOCUS_ALL
	btn_look.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	btn_look.position = Vector2(HudLayout.ZONE_SIDE, -(215.0 + 18.0 + 32.0 + 6.0 + 8.0 + 30.0))
	btn_look.custom_minimum_size = Vector2(140, 30)
	btn_look.size = Vector2(140, 30)
	btn_look.add_theme_stylebox_override("normal", PkrSkin.pill_box(PkrSkin.GLASS, PkrSkin.SILVER_EDGE, 15, 8, 4))
	btn_look.add_theme_stylebox_override("hover", PkrSkin.pill_box(Color(0.06, 0.09, 0.10, 0.95), PkrSkin.SILVER_BRIGHT, 15, 8, 4))
	btn_look.add_theme_stylebox_override("pressed", PkrSkin.pill_box(Color(PkrSkin.TEAL_DARK, 0.97), PkrSkin.TEAL_BRIGHT, 15, 8, 4))
	btn_look.add_theme_stylebox_override("focus", PkrSkin.bevel(15, 2, PkrSkin.TEAL_BRIGHT))
	btn_look.pressed.connect(_request_peek)
	safe.add_child(btn_look)
	var lr := HBoxContainer.new()
	lr.set_anchors_preset(Control.PRESET_FULL_RECT)
	lr.offset_left = 9
	lr.offset_right = -8
	lr.alignment = BoxContainer.ALIGNMENT_CENTER
	lr.add_theme_constant_override("separation", 6)
	lr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn_look.add_child(lr)
	var eye := PkrWidgets.glyph("eye", PkrSkin.SILVER_BRIGHT, PkrSkin.TEAL_BRIGHT)
	eye.custom_minimum_size = Vector2(16, 16)
	eye.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	lr.add_child(eye)
	var lt := PkrSkin.label(tr("Look at cards"), 10, PkrSkin.WHITE, 600, true, 0.8)
	lt.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	lr.add_child(lt)
	# camera- en mood-dropdown onder het boardpaneel
	var row := HBoxContainer.new()
	row.name = "BoardFooter"
	row.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	row.position = Vector2(HudLayout.ZONE_SIDE, -(HudLayout.ZONE_SIDE + 32.0))
	row.add_theme_constant_override("separation", 6)
	safe.add_child(row)
	_cam_modes = [["overview", tr("Overview")], ["orbit", tr("Orbit")], ["first_person", tr("First person")],
		["dynamic", tr("Dynamic")], ["west", tr("West")], ["south", tr("South")], ["north", tr("North")], ["east", tr("East")]]
	_pending_cam_mode = _current_camera_mode()
	camera_btn = PkrWidgets.dropdown("camera", _camera_label(_pending_cam_mode), _cam_modes, _on_camera_choice, 186.0)
	camera_btn.name = "CameraDrop"
	row.add_child(camera_btn)
	var moods: Array = []
	for m in AvatarSocial.MOOD_COUNT:
		moods.append([m, String(AvatarSocial.mood_names()[m])])
	mood_btn = PkrWidgets.dropdown("heart", String(AvatarSocial.mood_names()[clampi(int(Settings.mood), 0, AvatarSocial.MOOD_COUNT - 1)]), moods, _on_mood_choice, 150.0)
	mood_btn.name = "MoodDrop"
	row.add_child(mood_btn)

func _camera_label(mode: String) -> String:
	for m in _cam_modes:
		if str(m[0]) == mode:
			return String(m[1])
	return str(mode).capitalize()

func _current_camera_mode() -> String:
	if view != null:
		var cm = view.get("camera_mode") if view.get("camera_mode") != null else ""
		if str(cm) != "":
			return str(cm)
	return _pending_cam_mode

func _on_camera_choice(mode) -> void:
	_apply_camera_mode(str(mode))

func _apply_camera_mode(mode: String) -> void:
	_pending_cam_mode = mode
	PkrWidgets.set_dropdown_text(camera_btn, _camera_label(mode))
	if view != null and view.has_method("set_camera_mode"):
		view.set_camera_mode(mode)
	# camera-agent nog niet aanwezig: de keuze staat klaar en wordt bij integratie doorgegeven

func _on_camera_mode_changed(mode) -> void:
	_pending_cam_mode = str(mode)
	PkrWidgets.set_dropdown_text(camera_btn, _camera_label(_pending_cam_mode))

## Toets C/Tab: PKR-cyclus door alle camerastanden (dynamic -> first_person -> overview -> orbit -> compass ...).
## Tab is de PKR-toets (volgende camera); C blijft in deze tussenstap ook de camera cyclet vanwege bestaande tests en
## spelergewoonte. Zonder camera-API valt de HUD terug op de oude camera_requested-wissel.
func _cycle_camera() -> void:
	if view != null and view.has_method("cycle_camera_mode"):
		view.cycle_camera_mode()
		_on_camera_mode_changed(_current_camera_mode())
		return
	if view != null and view.has_method("set_camera_mode") and view.get("CAMERA_CYCLE") != null:
		var order: Array = view.CAMERA_CYCLE
		var cur := _current_camera_mode()
		var i := order.find(cur)
		_apply_camera_mode(str(order[(i + 1) % order.size()]))
		return
	camera_requested.emit()

func _on_mood_choice(m) -> void:
	_set_mood(int(m))
	PkrWidgets.set_dropdown_text(mood_btn, String(AvatarSocial.mood_names()[clampi(int(m), 0, AvatarSocial.MOOD_COUNT - 1)]))

# ------------------------------------------------------------------ Peek-PiP

## Bewuste kijkactie (oogknop of P): openbaar peek-signaal via de controller; de controller meldt terug via peek_requested.
func _request_peek() -> void:
	if ctrl == null:
		return
	var now := Time.get_ticks_msec()
	if now < _peek_req_until:
		return      # dubbele klik/toets (ook view.peek_requested + toets P) telt één keer
	_peek_req_until = now + 280
	if ctrl.has_method("human_peek"):
		ctrl.human_peek()
	else:
		_on_peek(ctrl.human_seat)

func _on_view_peek_requested(seat: int) -> void:
	if ctrl != null and seat == ctrl.human_seat:
		_request_peek()

func _peek_texture():
	if view == null:
		return null
	if view.has_method("get_peek_texture"):
		var t = view.get_peek_texture()
		if t is Texture2D:
			return t
	var pc = view.get("peek_cam")
	if pc != null and pc is Node and pc.has_method("get_texture"):
		return pc.get_texture()
	return null

func _start_peek() -> void:
	peek_active = true
	peek_token += 1
	var tok := peek_token
	# Vul altijd de eigen kaarten: de terugval (en tests/andere HUD-delen) lezen peek_cards, ook als de 3D-PiP actief is.
	var ord: Array = preview_order(_hole)
	for k in 2:
		if k < ord.size() and int(ord[k]) >= 0:
			peek_cards[k].set_card(int(ord[k]))
	# Start eerst de peek-camera en lees daarna pas de tekstuur: de viewport van de peek-cam bestaat altijd
	# (get_peek_texture() is nooit null), maar is pas geldig als de peek-cam echt draait met de eigen kaarten.
	if view != null and view.has_method("start_peek_cam"):
		view.start_peek_cam(ctrl.human_seat)
	var tex = _peek_texture()
	var tex_ok: bool = tex != null
	if view != null and view.has_method("peek_active"):
		tex_ok = tex_ok and bool(view.peek_active())
	if tex_ok:
		peek_tex_rect.texture = tex
		peek_tex_rect.visible = true
		if peek_fallback != null:
			peek_fallback.visible = false
	else:
		peek_tex_rect.visible = false
		if peek_fallback != null:
			peek_fallback.visible = true
	board_panel.visible = false
	peek_panel.visible = true
	Later.run(self, PEEK_SECS, func():
		if tok == peek_token:
			_end_peek())

func _end_peek() -> void:
	peek_active = false
	peek_token += 1
	if peek_panel != null:
		peek_panel.visible = false
	if board_panel != null:
		board_panel.visible = _hand_on
	if view != null and view.has_method("stop_peek_cam"):
		view.stop_peek_cam()

func _on_peek(seat: int) -> void:
	if ctrl == null or seat != ctrl.human_seat or _folded:
		return
	if _hole.size() < 2 or int(_hole[0]) < 0:
		return
	_start_peek()

## Opties top-right (sessiegebonden, geen nieuwe instellingen): AWAY FROM TABLE, ALWAYS MUCK LOSING HANDS,
## NEVER SHOW UNCALLED HANDS, AUTO POST BLINDS. Ze werken echt: HUD-gedrag (SAT OUT, muck/uncalled-regels,
## blinds altijd automatisch) plus een dunne controller-API met guards (set_option/set_away/set_muck_losing/
## set_never_show_uncalled/set_auto_post_blinds) wanneer de controller die later levert.
func _toggle_option(id: String) -> void:
	set_option(id, not bool(options_state.get(id, false)))

func set_option(id: String, on: bool) -> void:
	options_state[id] = on
	if option_buttons.has(id):
		PkrWidgets.set_option(option_buttons.get(id), on)
	_apply_option(id, on)
	_refresh_players()

func _apply_option(id: String, on: bool) -> void:
	if ctrl == null:
		return
	if ctrl.has_method("set_option"):
		ctrl.set_option(id, on)
	match id:
		"away":
			if ctrl.has_method("set_away"):
				ctrl.set_away(on)
		"muck":
			if ctrl.has_method("set_muck_losing"):
				ctrl.set_muck_losing(on)
		"uncalled":
			if ctrl.has_method("set_never_show_uncalled"):
				ctrl.set_never_show_uncalled(on)
		"autoblinds":
			if ctrl.has_method("set_auto_post_blinds"):
				ctrl.set_auto_post_blinds(on)

func option_on(id: String) -> bool:
	return bool(options_state.get(id, false))

## TOONT / NIET TONEN vanuit de HUD: naar de controller als die de keuze-API heeft (naamplaatje + logregel),
## anders veilig als UI-status met een duidelijke logregel.
func choose_show(shown: bool) -> void:
	show_choice_last = 1 if shown else 0
	if ctrl != null and ctrl.has_method("choose_show"):
		ctrl.choose_show(shown)
	elif ctrl != null:
		var who: String = tr("You")
		_add_log((tr("%s shows the hand.") % who) if shown else (tr("%s mucks the hand.") % who), "info")

## Gedragsregels die de HUD zelf toepast (en tests/controller kunnen gebruiken).
func should_muck_losing(seat: int, result: Dictionary) -> bool:
	if not option_on("muck") or ctrl == null or seat != ctrl.human_seat:
		return false
	if _folded:
		return false
	if not bool(result.get("showdown", false)):
		return false
	return not Winnings.winners(result).has(seat)

func should_show_uncalled(result: Dictionary) -> bool:
	## NEVER SHOW UNCALLED HANDS: een niet-gecallde inzet/ongeziene hand blijft verborgen.
	if not option_on("uncalled"):
		return true
	if bool(result.get("showdown", false)):
		return true
	var refunds: Array = Winnings.refunds(result)
	if ctrl != null and ctrl.human_seat < refunds.size() and int(refunds[ctrl.human_seat]) > 0:
		return false
	return not Winnings.winners(result).has(ctrl.human_seat) if ctrl != null else true

func auto_post_blinds() -> bool:
	return option_on("autoblinds")

func _catalog_entry(e: int) -> Dictionary:
	for it in PkrEmoteList.catalog():
		if int(it["e"]) == e and bool(it.get("base", false)):
			return it
	return {}

## Groene logregel + geluid + animatie voor een keuze uit de emotelijst.
func _on_emote_choice(entry: Dictionary, target_seat: int) -> void:
	if ctrl == null:
		return
	_clear_reply()
	var seat: int = ctrl.human_seat
	var who: String = ctrl.seat_name(seat)
	var e: int = int(entry.get("e", -1))
	var directed: bool = bool(entry.get("directed", false)) and target_seat >= 0 and target_seat != seat
	var text := ""
	if directed:
		text = tr(str(entry.get("log_to", "%s reacts to %s"))) % [who, ctrl.seat_name(target_seat)]
	else:
		text = tr(str(entry.get("log", "%s reacts"))) % who
	_social_log_last = text
	_add_log(text, "emote")
	_play_social_sound(str(entry.get("sound", "knock")))
	_emote_pending = {"e": e, "t": Time.get_ticks_msec()}
	_suppress_emote_once = false
	if directed:
		directed_emote.emit(e, target_seat)
		if view != null and view.get("director") != null and view.director.has_method("on_emote_to"):
			_suppress_emote_once = true
			view.director.on_emote_to(seat, e, target_seat)
			_emote_seen_tok = _emote_tok

func _play_social_sound(ev: String) -> void:
	if ev == "":
		return
	_social_sound_last = ev
	_social_sound_count += 1
	if AudioRef != null:
		AudioRef.event(ev)

func _on_emote_chosen(e: int) -> void:
	if _suppress_emote_once:
		_suppress_emote_once = false
		return
	_emote_tok += 1
	var tok := _emote_tok
	emote_requested.emit(e)
	if _emote_seen_tok != tok:
		# de controller weigerde (niet in bezit/wachttijd) of er is geen controller-weg: de lijst zelf zorgt dat
		# de emote/truc toch speelt (animatie via de avatar/director).
		_fallback_emote(e)

func _fallback_emote(e: int) -> void:
	if ctrl == null:
		return
	if view != null and view.get("director") != null:
		var d = view.director
		if d.has_method("on_emote_to") and not _emote_pending.is_empty() and int(_emote_pending.get("e", -1)) == e:
			d.on_emote_to(ctrl.human_seat, e, -1)
		elif d.has_method("on_emote"):
			d.on_emote(ctrl.human_seat, e, 1)
	elif view != null and view.get("seats") != null and ctrl.human_seat < view.seats.size():
		var a = view.seats[ctrl.human_seat].get("actor")
		if a != null and is_instance_valid(a) and a.has_method("play_emote"):
			a.play_emote(e, 1)

## Vijf ronde emote-knoppen openen elk hun groep in de verticale emotelijst.
func _open_emote_group(gid: String) -> void:
	if emote_panel == null:
		return
	emote_panel.open_group(gid)
	_place_emote_wheel()

## Hertekent de vijf bordkaarten uit `_board` (2D, HoleCard-atlas).
func _refresh_board() -> void:
	for k in board_cards_nodes.size():
		var hc = board_cards_nodes[k]
		var slot: Panel = board_slots[k]
		if k < _board.size() and int(_board[k]) >= 0:
			hc.set_card(int(_board[k]))
			hc.visible = true
			var empty := StyleBoxEmpty.new()
			slot.add_theme_stylebox_override("panel", empty)
		else:
			hc.visible = false
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color(0, 0, 0, 0.24)
			sb.border_color = Color(PkrSkin.SILVER_BRIGHT, 0.32)
			sb.set_border_width_all(1)
			sb.set_corner_radius_all(4)
			sb.anti_aliasing = true
			slot.add_theme_stylebox_override("panel", sb)

## Spelerslijst links bijwerken: naam, status (CHECK/CALL/FOLD/SB/BB/SAT OUT), stack en actieve speler.
func _refresh_players() -> void:
	if players_panel == null or ctrl == null:
		return
	var n := 0
	if ctrl.get("table") != null and ctrl.table.get("seats") != null:
		n = ctrl.table.seats.size()
	var box := players_panel.get_node_or_null("PlayerRows")
	if box == null:
		return
	while player_rows.size() < n:
		var pr := PkrWidgets.player_row()
		box.add_child(pr["row"])
		player_rows.append(pr)
	while player_rows.size() > n:
		var last: Dictionary = player_rows.pop_back()
		(last["row"] as Node).queue_free()
	var cur := -1
	var hand_over := true
	if ctrl.hand != null and not ctrl.hand.is_over():
		hand_over = false
		cur = int(ctrl.hand.current)
	for i in player_rows.size():
		var pr: Dictionary = player_rows[i]
		var nm: String = ctrl.seat_name(i)
		if i == ctrl.human_seat and ctrl.human_controlled:
			nm = tr("You")
		(pr["name"] as Label).text = nm.to_upper()
		var st := 0
		if view != null and view.has_method("shown_stack"):
			st = int(view.shown_stack(i))
		elif i < ctrl.disp_stack.size():
			st = int(ctrl.disp_stack[i])
		(pr["stack"] as Label).text = ChipStack.format_amount(st)
		var info: Dictionary = player_status.get(i, {})
		var txt: String = str(info.get("text", ""))
		var is_away_now: bool = bool(options_state.get("away", false)) \
			or (ctrl.has_method("is_away") and ctrl.is_away(ctrl.human_seat))
		if is_away_now and i == ctrl.human_seat and ctrl.human_controlled:
			txt = "SAT OUT"
		var folded := txt == "FOLD"
		var active := (not hand_over) and i == cur
		(pr["status"] as Label).text = txt
		(pr["status"] as Label).visible = txt != ""
		# PKR: gevouwen spelers verdwijnen uit de spelerslijst (CLD-015). De rij blijft bestaan voor de index/status.
		(pr["row"] as Control).visible = not folded
		var barc: Color = PkrSkin.SILVER_DIM if txt == "" else (PkrSkin.GREEN if not folded else Color(PkrSkin.MUTED, 0.7))
		(pr["bar"] as ColorRect).color = barc
		var sb: StyleBoxFlat = pr["sb"]
		if active:
			sb.bg_color = Color(0.05, 0.16, 0.15, 0.88)
			sb.border_color = PkrSkin.TEAL_BRIGHT
			sb.set_border_width_all(1)
			sb.shadow_size = 8
			sb.shadow_color = Color(PkrSkin.TEAL_BRIGHT, 0.28)
			(pr["name"] as Label).add_theme_color_override("font_color", PkrSkin.SILVER_BRIGHT)
		else:
			sb.bg_color = Color(PkrSkin.GLASS.r, PkrSkin.GLASS.g, PkrSkin.GLASS.b, 0.72)
			sb.border_color = Color(PkrSkin.SILVER_EDGE, 0.35)
			sb.shadow_size = 3
			sb.shadow_color = Color(0, 0, 0, 0.35)
			(pr["name"] as Label).add_theme_color_override("font_color", PkrSkin.WHITE if not folded else Color(PkrSkin.MUTED, 0.8))
		(pr["row"] as Control).modulate.a = 0.62 if folded else 1.0

## Infopaneel top-right: tafelnaam, spel, vorige hand, blinds en geldsoort.
func _refresh_info() -> void:
	if info_panel == null or ctrl == null:
		return
	PkrWidgets.set_info_value(info_rows.get("name"), _table_title())
	PkrWidgets.set_info_value(info_rows.get("game"), tr("No Limit Hold'em"))
	var hp: int = int(ctrl.get("hands_played")) if ctrl.get("hands_played") != null else 0
	var prev: int = maxi(0, hp - (1 if _hand_on else 0))
	PkrWidgets.set_info_value(info_rows.get("hand"), str(prev) if prev > 0 else "—")
	var bb: int = int(ctrl.get("big_blind")) if ctrl.get("big_blind") != null else 0
	var sb: int = int(ctrl.get("small_blind")) if ctrl.get("small_blind") != null else 0
	if bb > 0:
		PkrWidgets.set_info_value(info_rows.get("blinds"), "%d / %d" % [sb, bb])
	PkrWidgets.set_info_value(info_rows.get("money"), tr("Play money"))

## Peek-PiP: zelfde footprint als het boardpaneel, linksonder. Toont de kaartcamera (view.get_peek_texture())
## gedurende 3,0 s; zonder kaartcamera de eigen 2D-kaarten als terugval.
func _build_peek() -> void:
	peek_panel = PanelContainer.new()
	peek_panel.name = "PeekPip"
	peek_panel.add_to_group("plate_avoid")
	peek_panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	peek_panel.position = Vector2(HudLayout.ZONE_SIDE, -(215.0 + 18.0 + 32.0 + 6.0))
	peek_panel.custom_minimum_size = Vector2(430, 215)
	peek_panel.size = Vector2(430, 215)
	var psb := PkrSkin.glass(0.94, 8, 8, 6)
	psb.border_color = PkrSkin.SILVER_BRIGHT
	psb.set_border_width_all(2)
	psb.bg_color = PkrSkin.TEAL_DARK
	peek_panel.add_theme_stylebox_override("panel", psb)
	peek_panel.visible = false
	safe.add_child(peek_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	peek_panel.add_child(v)
	var head := PkrSkin.label(tr("Looking at your cards"), 10, PkrSkin.TEAL_BRIGHT, 700, true, 1.0)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(head)
	peek_tex_rect = TextureRect.new()
	peek_tex_rect.name = "PeekTexture"
	peek_tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	peek_tex_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	peek_tex_rect.size_flags_vertical = Control.SIZE_EXPAND_FILL
	peek_tex_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	peek_tex_rect.visible = false
	v.add_child(peek_tex_rect)
	var fb := Control.new()
	fb.name = "PeekFallback"
	fb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	fb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(fb)
	peek_fallback = fb
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fb.add_child(row)
	for k in 2:
		var hc = HoleCard.new()
		hc.name = "PeekCard%d" % k
		hc.scale = Vector2(0.72, 0.72)
		row.add_child(hc)
		peek_cards.append(hc)
	peek_fallback_label = null

## Top-right (PKR): donker glaspaneel NAME / GAME / HAND (PREV) / BLINDS / MONEY en daaronder het optiespaneel.
func _build_top() -> void:
	var col := VBoxContainer.new()
	col.name = "TopRight"
	col.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	col.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	col.position = Vector2(-HudLayout.ZONE_SIDE, HudLayout.ZONE_SIDE)
	col.add_theme_constant_override("separation", 6)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	safe.add_child(col)
	info_panel = PkrWidgets.panel("InfoPanel", 0.86, 5, 10, 6)
	info_panel.custom_minimum_size = Vector2(300, 0)
	col.add_child(info_panel)
	var iv := VBoxContainer.new()
	iv.add_theme_constant_override("separation", 1)
	iv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_panel.add_child(iv)
	for spec in [["name", tr("Name"), _table_title()], ["game", tr("Game"), "No Limit Hold'em"],
			["hand", tr("Hand (prev)"), "—"], ["blinds", tr("Blinds"), "—"], ["money", tr("Money"), tr("Play money")]]:
		var row := PkrWidgets.info_row(str(spec[1]), str(spec[2]))
		iv.add_child(row)
		info_rows[str(spec[0])] = row
	options_panel = PkrWidgets.panel("OptionsPanel", 0.86, 5, 8, 6)
	options_panel.custom_minimum_size = Vector2(300, 0)
	options_panel.add_to_group("plate_avoid")
	col.add_child(options_panel)
	var ov := VBoxContainer.new()
	ov.add_theme_constant_override("separation", 2)
	ov.mouse_filter = Control.MOUSE_FILTER_IGNORE
	options_panel.add_child(ov)
	var specs := [["away", tr("Away from table")], ["muck", tr("Always muck losing hands")],
		["uncalled", tr("Never show uncalled hands")], ["autoblinds", tr("Auto post blinds")]]
	for sp in specs:
		var id: String = str(sp[0])
		var b := PkrWidgets.option_row(str(sp[1]), bool(options_state.get(id, false)), func(): _toggle_option(id))
		b.name = "Option_%s" % id
		ov.add_child(b)
		option_buttons[id] = b

## Spelerslijst links (PKR): naam, groene statusbalk (CHECK/CALL/FOLD/SB/BB/SAT OUT), stack; actieve speler licht op.
func _build_players() -> void:
	players_panel = PkrWidgets.panel("PlayersPanel", 0.78, 5, 6, 6)
	players_panel.add_to_group("plate_avoid")
	players_panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	players_panel.position = Vector2(HudLayout.ZONE_SIDE, 156.0)
	players_panel.custom_minimum_size = Vector2(288, 0)
	players_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	safe.add_child(players_panel)
	var v := VBoxContainer.new()
	v.name = "PlayerRows"
	v.add_theme_constant_override("separation", 3)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	players_panel.add_child(v)
	player_rows = []

## Rij ronde emote-knoppen midden-onder (5 stuks met pijltje): elk opent een submenu-groep in de emotelijst.
func _build_emote_row() -> void:
	emote_row = HBoxContainer.new()
	emote_row.name = "EmoteRow"
	emote_row.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	emote_row.grow_horizontal = Control.GROW_DIRECTION_BOTH
	emote_row.grow_vertical = Control.GROW_DIRECTION_BEGIN
	emote_row.position = Vector2(0, -HudLayout.ZONE_SIDE)
	emote_row.alignment = BoxContainer.ALIGNMENT_CENTER
	emote_row.add_theme_constant_override("separation", 8)
	safe.add_child(emote_row)
	var groups := [["emotes", "face", tr("Emotes")], ["tricks", "trick", tr("Tricks")],
		["social", "chat", tr("Social")], ["celebrations", "star", tr("Celebrations")],
		["moods", "heart", tr("Moods")]]
	for g in groups:
		var gid: String = str(g[0])
		var b := PkrWidgets.round_button(str(g[1]), str(g[2]), 40.0, true)
		b.name = "EmoteGroup_%s" % gid
		b.pressed.connect(func(): _open_emote_group(gid))
		emote_row.add_child(b)
		emote_buttons.append(b)
func _build_landing() -> void:
	landing_panel = PanelContainer.new()
	landing_panel.name = "LandingStatus"
	landing_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	landing_panel.theme = root.theme
	var sb := _panel_style(0.78, 12, 4)
	sb.border_color = Color(UiTheme.GOLD, 0.55)
	sb.set_corner_radius_all(18)
	landing_panel.add_theme_stylebox_override("panel", sb)
	landing_label = UiTheme.label("", 14, UiTheme.CREAM)
	landing_label.add_theme_font_override("font", Mats.ui(600))
	landing_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	landing_panel.add_child(landing_label)
	landing_panel.visible = false
	root.add_child(landing_panel)

## Tekst van de landingsstatus: "You · BB · Pot 15 · Blinds 5/10" (pot via dezelfde getoonde waarde als de potbalk).
func _refresh_landing() -> void:
	if landing_panel == null or ctrl == null:
		return
	var base: String = tr("Pot %s · Blinds %s/%s") % [ChipStack.format_amount(_shown_pot_value()), ChipStack.format_amount(ctrl.small_blind), ChipStack.format_amount(ctrl.big_blind)]
	var pos := _my_position()
	if pos != "":
		landing_label.text = "%s · %s · %s" % [tr("You"), pos, base]
	else:
		landing_label.text = base
	landing_panel.reset_size()
	if landing_panel.visible:
		_layout_safe()

## Pot: groot en centraal bovenin, met de straat en wie aan de beurt is ernaast.
## Zithouding kiezen (blijvend; overleeft een inzet en de volgende hand): Settings + director.on_posture.
func _set_posture(id: String) -> void:
	var pid := Posture.clean(id)
	Settings.posture = pid
	if not Session.test_mode:
		Settings.save_settings()
	if ctrl != null and view != null and view.get("director") != null and view.director.has_method("on_posture"):
		view.director.on_posture(ctrl.human_seat, pid)

## Stemming kiezen (blijvend, los van houding en gebaar): Settings + AvatarDirector.user_set_mood; via de controller
## gaat de keuze ook over LAN naar de andere spelers.
func _set_mood(m: int) -> void:
	if not AvatarSocial.mood_ok(m):
		return
	Settings.mood = m
	if not Session.test_mode:
		Settings.save_settings()
	if view != null and view.get("director") != null and view.director.has_method("user_set_mood"):
		view.director.user_set_mood(m)
	mood_requested.emit(m)

## Eén gebaar (knikken): eenmalig, via de bestaande emoteweg (controller regelt tempo en netwerk).
func _do_gesture() -> void:
	emote_requested.emit(AvatarSocial.NOD)

func _cycle_posture() -> void:
	var i := Posture.index(Settings.posture)
	_set_posture(Posture.IDS[(i + 1) % Posture.IDS.size()])

## Kaartweergave-wissel in de HUD: dezelfde keuze als Settings.card_mode (0..3), inclusief alleen zelf kijken (P).
## Midden in een hand slaan we stand 2 (omhoog op het vilt) over: die werkt pas vanaf de volgende deal.
## Kaartweergave-stand is vervallen als UI-keuze (PKR): de eigen kaarten liggen altijd dicht op het vilt en zijn alleen
## via de kijkactie (P, oogknop of klik op eigen kaarten) in het Peek-PiP te zien.
func set_card_mode(_m: int) -> void:
	_apply_card_mode()

func _apply_card_mode() -> void:
	# Settings.card_camera blijft bestaan voor de 3D-kaarten op het vilt; de HUD schakelt nooit meer tussen standen.
	if view != null:
		if view.get("lift_human_cards") != null:
			view.lift_human_cards = false
		if view.get("open_own_3d") != null:
			view.open_own_3d = false

## --- terugblik (VT-140): presentatie van AvatarDirector.last_recap, alleen openbare gebeurtenissen ---

func _build_recap() -> void:
	recap_panel = PanelContainer.new()
	recap_panel.name = "RecapPanel"
	recap_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	recap_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	recap_panel.grow_vertical = Control.GROW_DIRECTION_END
	recap_panel.position = Vector2(-HudLayout.ZONE_SIDE, 300)
	recap_panel.add_to_group("plate_avoid")
	recap_panel.add_theme_stylebox_override("panel", _panel_style(0.95, 12, 8))
	recap_panel.visible = false
	safe.add_child(recap_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	recap_panel.add_child(v)
	recap_title = UiTheme.heading("", 18, UiTheme.GOLD_BRIGHT, 700)
	recap_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(recap_title)
	recap_sub = UiTheme.label("", 13, UiTheme.GOLD)
	recap_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	recap_sub.custom_minimum_size.x = 300
	recap_sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(recap_sub)
	var rule := HSeparator.new()
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(rule)
	recap_scroll = ScrollContainer.new()
	recap_scroll.custom_minimum_size = Vector2(320, 0)
	recap_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	recap_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	v.add_child(recap_scroll)
	recap_box = VBoxContainer.new()
	recap_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	recap_box.add_theme_constant_override("separation", 3)
	recap_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	recap_scroll.add_child(recap_box)
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 8)
	foot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(foot)
	recap_hint = UiTheme.label(tr("R: hide · Esc: close"), 10, Color(UiTheme.GOLD_DIM, 0.85))
	recap_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	recap_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	foot.add_child(recap_hint)
	recap_close = PkrWidgets.button(tr("Close"), Callable(), Vector2(70, 24), 9)
	recap_close.name = "HistoryClose"
	recap_close.add_theme_stylebox_override("normal", PkrSkin.button_box(Color(PkrSkin.GLASS, 0.8), Color(PkrSkin.SILVER_EDGE, 0.55), 4, 6, 2))
	recap_close.add_theme_stylebox_override("hover", PkrSkin.button_box(Color(0.06, 0.09, 0.10, 0.95), PkrSkin.SILVER_BRIGHT, 4, 6, 2))
	recap_close.pressed.connect(func(): close_recap())
	foot.add_child(recap_close)

func _recap_can_open() -> bool:
	if view == null or view.get("director") == null:
		return false
	var r: Dictionary = view.director.last_recap
	return not r.is_empty() and not (r.get("events", []) as Array).is_empty()

func recap_open() -> bool:
	return recap_panel != null and recap_panel.visible

func open_recap() -> void:
	if not _recap_can_open():
		return
	_history_mode = false
	recap_hint.text = tr("R: hide · Esc: close")
	var r: Dictionary = view.director.last_recap
	var names := _seat_names()
	recap_title.text = tr("Last hand · Hand %d") % int(r.get("hand", 0))
	recap_sub.text = recap_winner_text(r, names)
	for c in recap_box.get_children():
		recap_box.remove_child(c)
		c.queue_free()
	for row in recap_rows(r, names):
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 8)
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var t := UiTheme.label(str(row["t"]), 11, UiTheme.GOLD_DIM)
		t.custom_minimum_size.x = 40
		t.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.add_child(t)
		var l := UiTheme.label(str(row["text"]), 13, UiTheme.CREAM)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = 270
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.add_child(l)
		recap_box.add_child(line)
	recap_panel.visible = true
	emote_panel.visible = false
	recap_panel.reset_size()
	recap_panel.size = Vector2(360, minf(recap_panel.get_combined_minimum_size().y, 420.0))
	# de lijst scrollt binnen de vaste hoogte; de knoppen en het spel blijven gewoon bruikbaar
	recap_scroll.custom_minimum_size.y = clampf(recap_panel.size.y - 84.0, 40.0, 320.0)
	_place_recap_panel(recap_panel.size.y, false)

func close_recap() -> void:
	if recap_panel != null:
		recap_panel.visible = false
	_history_mode = false

func _toggle_recap() -> void:
	if recap_open() and not _history_mode:
		close_recap()
	else:
		open_recap()

## HAND HISTORY-tab: schuift het paneel met de handgeschiedenis uit (huidige + afgelopen handen, winnaar/pot/handnaam).
func _history_can_open() -> bool:
	return not _hand_history.is_empty() or _hand_on

func _toggle_history() -> void:
	if recap_open() and _history_mode:
		close_recap()
	else:
		open_history()

## Zet het terugblik/geschiedenis-paneel rechts-midden in het veilige vlak (anchors top-right; schuift van rechts in).
func _place_recap_panel(h: float, slide_in := false) -> void:
	var pw := 360.0
	var ph: float = minf(maxf(h, 120.0), 460.0)
	recap_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	recap_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	recap_panel.grow_vertical = Control.GROW_DIRECTION_END
	var x0: float = -HudLayout.ZONE_SIDE
	if slide_in:
		recap_panel.offset_left = x0 - pw + 26.0
		recap_panel.offset_right = x0 + 26.0
		recap_panel.offset_top = 260.0
		recap_panel.offset_bottom = 260.0 + ph
		var tw := recap_panel.create_tween()
		tw.tween_property(recap_panel, "offset_left", x0 - pw, 0.18).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_property(recap_panel, "offset_right", x0, 0.18).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	else:
		recap_panel.offset_left = x0 - pw
		recap_panel.offset_right = x0
		recap_panel.offset_top = 260.0
		recap_panel.offset_bottom = 260.0 + ph

func open_history() -> void:
	if not _history_can_open():
		close_recap()
		return
	_history_mode = true
	recap_hint.text = tr("Esc: close · click Close or the tab")
	recap_title.text = tr("Hand history")
	recap_sub.text = tr("%d hands this session") % _hand_history.size()
	for c in recap_box.get_children():
		recap_box.remove_child(c)
		c.queue_free()
	if _hand_on and ctrl != null:
		var cur_no: int = int(ctrl.hands_played) if ctrl.get("hands_played") != null else _hand_history.size() + 1
		var parts: Array = [tr("HAND %d") % cur_no, tr("CURRENT"), tr("Pot %s") % ChipStack.format_amount(_shown_pot_value())]
		if not _board.is_empty() or _board_all > 0:
			parts.append(tr("%d cards on the board") % _board_all)
		recap_box.add_child(_history_row(" / ".join(parts), tr("Hand in progress"), true))
	for hi in range(_hand_history.size() - 1, -1, -1):
		var h: Dictionary = _hand_history[hi]
		var who: String = tr("No winner")
		var wn: Array = h.get("winners", [])
		if wn.size() == 1:
			who = str(wn[0])
		elif wn.size() > 1:
			who = tr("%s split") % " + ".join(wn)
		var line: String = tr("HAND %d") % int(h.get("hand", 0)) + " · " + who
		var bits: Array = [tr("Pot %s") % ChipStack.format_amount(int(h.get("pot", 0)))]
		if str(h.get("hand_name", "")) != "":
			bits.append(str(h["hand_name"]))
		elif not bool(h.get("showdown", false)):
			bits.append(tr("Everyone folded"))
		if bool(h.get("mucked", false)):
			bits.append(tr("not shown"))
		recap_box.add_child(_history_row(line, "  ·  ".join(bits), false))
	# openen schuift het paneel uit (rechts-midden)
	recap_panel.visible = true
	emote_panel.visible = false
	recap_panel.reset_size()
	var hh: float = recap_panel.get_combined_minimum_size().y
	recap_panel.size = Vector2(360, minf(hh, 460.0))
	recap_scroll.custom_minimum_size.y = clampf(recap_panel.size.y - 84.0, 60.0, 360.0)
	_place_recap_panel(recap_panel.size.y, true)

func _history_row(title: String, sub: String, current: bool) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 1)
	var t := UiTheme.label(title, 13, UiTheme.GOLD_BRIGHT if current else PkrSkin.SILVER_BRIGHT)
	t.add_theme_font_override("font", PkrSkin.caps_font(600, 0.5))
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(t)
	var s := UiTheme.label(sub, 11, PkrSkin.SILVER)
	s.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	s.custom_minimum_size.x = 280
	s.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(s)
	return box

func _seat_names() -> Array:
	var out: Array = []
	if ctrl == null:
		return out
	var n := 0
	if ctrl.get("table") != null and ctrl.table.get("seats") != null:
		n = ctrl.table.seats.size()
	for i in n:
		out.append(ctrl.seat_name(i))
	return out

## Eén openbare gebeurtenis als leesbare regel: wie, wat en (als er een ontvanger is) naar wie. Nooit kaarten.
static func recap_kind_text(kind: String) -> String:
	if kind.begins_with("emote_"):
		var e := int(kind.substr(6))
		return TranslationServer.translate("Emote: %s") % AvatarSocial.emote_name(e)
	if kind.begins_with("board_"):
		return TranslationServer.translate("Board: %d cards") % int(kind.substr(6))
	match kind:
		"hand_start": return TranslationServer.translate("Hand dealt")
		"hand_end": return TranslationServer.translate("Hand ended")
		"turn": return TranslationServer.translate("Turn")
		"peek": return TranslationServer.translate("Looks at cards")
		"welcome": return TranslationServer.translate("Welcome")
		"fold": return TranslationServer.translate("Folds")
		"check": return TranslationServer.translate("Checks")
		"call": return TranslationServer.translate("Calls")
		"bet": return TranslationServer.translate("Bets")
		"raise": return TranslationServer.translate("Raises")
		"allin": return TranslationServer.translate("All-in")
		"post_sb": return TranslationServer.translate("Posts the small blind")
		"post_bb": return TranslationServer.translate("Posts the big blind")
		_: return TranslationServer.translate("Action")

## Regels van de laatste hand voor de terugblik: [{"t": "4.2s", "text": "Isa: Raises → Kenji"}, ...].
static func recap_rows(recap: Dictionary, names: Array) -> Array:
	var out: Array = []
	for e in recap.get("events", []):
		var seat := int(e.get("seat", -1))
		var who: String = TranslationServer.translate("Table") if seat < 0 else (str(names[seat]) if seat < names.size() else "Seat %d" % seat)
		var text := "%s: %s" % [who, recap_kind_text(str(e.get("kind", "")))]
		var target := int(e.get("target", -1))
		if target >= 0:
			text += "  →  %s" % (str(names[target]) if target < names.size() else "Seat %d" % target)
		out.append({"t": "%.1fs" % float(e.get("t", 0.0)), "text": text})
	return out

static func recap_winner_text(recap: Dictionary, names: Array) -> String:
	var w := int(recap.get("winner", -1))
	if w < 0 or w >= names.size():
		return TranslationServer.translate("No winner")
	return TranslationServer.translate("Winner: %s · %s chips") % [str(names[w]), ChipStack.format_amount(int(recap.get("won", 0)))]

## Eén bewuste klik/toets: stuur de reactie en ruim een eventuele "Reply"-vraag op.
func _quick_emote(e: int) -> void:
	_clear_reply()
	emote_requested.emit(e)

func _clear_reply() -> void:
	_reply_to = {}
	_reply_until = 0
	if reply_btn != null:
		reply_btn.visible = false

## Een buur reageerde: toon één "Reply"-knop voor die buur (review VT-137). Geen automatische antwoorden, geen keten;
## wie rustig is gezet (VT-138) of te snel achter elkaar reageert, krijgt geen prompt.
func _on_neighbour_emote(seat: int, e: int) -> void:
	if _quiet_seats.has(seat) or reply_btn == null:
		return
	var now := Time.get_ticks_msec()
	if not _reply_to.is_empty() and int(_reply_to.get("seat", -1)) == seat and now - int(_reply_to.get("t", 0)) < 4000:
		return
	var reply: int = [AvatarSocial.NOD, AvatarSocial.THUMB, AvatarSocial.APPLAUD, AvatarSocial.NOD, AvatarSocial.THUMB][clampi(e, 0, 4)]
	_reply_to = {"seat": seat, "emote": e, "reply": reply, "t": now}
	_reply_until = now + 6000
	reply_btn.text = tr("Reply to %s") % ctrl.seat_name(seat)
	reply_btn.tooltip_text = tr("Reply to %s with %s") % [ctrl.seat_name(seat), AvatarSocial.emote_names()[reply]]
	reply_btn.visible = true

func _reply_emote() -> void:
	if _reply_to.is_empty():
		return
	var r: int = int(_reply_to.get("reply", AvatarSocial.NOD))
	_clear_reply()
	emote_requested.emit(r)

func _load_quiet() -> void:
	_quiet_seats = {}
	for part in Settings.social_quiet.split(",", false):
		var s := part.strip_edges()
		if s.is_valid_int():
			_quiet_seats[int(s)] = true

func _save_quiet() -> void:
	var ids: Array = _quiet_seats.keys()
	ids.sort()
	var parts: Array = []
	for i in ids:
		parts.append(str(i))
	Settings.social_quiet = ",".join(parts)

func _set_quiet(seat: int, on: bool) -> void:
	if on:
		_quiet_seats[seat] = true
	else:
		_quiet_seats.erase(seat)
	if not _reply_to.is_empty() and int(_reply_to.get("seat", -1)) == seat:
		_clear_reply()
	_save_quiet()
	if not Session.test_mode:
		Settings.save_settings()
	_apply_social()

## Sociale intensiteit (VT-138): rustig/neutraal/expressief per tafel, en per buur dempen. Past de rust van de
## personages aan via hun publieke actor-API (set_calm); de pokeracties en naamplaatjes blijven ongewijzigd.
func _apply_social() -> void:
	if view == null or ctrl == null:
		return
	var level: int = Settings.social_intensity
	for i in view.seats.size():
		if i == ctrl.human_seat:
			continue
		var a = view.seats[i].get("actor")
		if a == null or not is_instance_valid(a):
			continue
		var quiet: bool = _quiet_seats.has(i)
		var calm := 0.0
		var speed := 1.0
		if quiet or level == 0:
			calm = 0.9
			speed = 0.7
		elif level == 2:
			calm = -0.35
			speed = 1.25
		if a.has_method("set_calm"):
			a.set_calm(calm, 3600.0)
		if a.has_method("next_gesture_speed"):
			a.next_gesture_speed(speed)

## Actielog linksonder: standaard compact (laatste regel + 2 eerdere regels, A11/A13), uitklapbaar met L of klik.
## Vaste hoogte is een geheel aantal regels, zodat de onderste regel nooit half wordt afgeknipt (A12).
func _build_log() -> void:
	# Bottom-right (PKR): chatlog met gekleurde namen en systeemregels, daaronder MORE CHIPS en CHAT OPTIONS.
	var col := VBoxContainer.new()
	col.name = "LogColumn"
	col.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	col.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	col.grow_vertical = Control.GROW_DIRECTION_BEGIN
	col.position = Vector2(-HudLayout.ZONE_SIDE, -HudLayout.ZONE_SIDE)
	col.add_theme_constant_override("separation", 4)
	log_col = col
	safe.add_child(col)
	log_panel = PanelContainer.new()
	log_panel.name = "LogPanel"
	log_panel.add_to_group("plate_avoid")
	log_panel.custom_minimum_size.x = 340
	log_panel.add_theme_stylebox_override("panel", PkrSkin.glass(0.84, 5, 10, 6))
	col.add_child(log_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	log_panel.add_child(v)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	v.add_child(head)
	log_toggle = Button.new()
	log_toggle.name = "LogToggle"
	log_toggle.flat = true
	log_toggle.focus_mode = Control.FOCUS_ALL
	log_toggle.add_theme_stylebox_override("focus", PkrSkin.bevel(4, 2, PkrSkin.TEAL_BRIGHT))
	log_toggle.alignment = HORIZONTAL_ALIGNMENT_LEFT
	log_toggle.add_theme_font_override("font", PkrSkin.caps_font(600, 0.9))
	log_toggle.add_theme_font_size_override("font_size", 10)
	log_toggle.add_theme_color_override("font_color", PkrSkin.SILVER)
	log_toggle.add_theme_color_override("font_hover_color", PkrSkin.SILVER_BRIGHT)
	for st in ["normal", "hover", "pressed", "hover_pressed"]:
		log_toggle.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	log_toggle.tooltip_text = tr("Show or hide the table log (L)")
	log_toggle.pressed.connect(_toggle_log)
	head.add_child(log_toggle)
	log_ctx = PkrSkin.label("", 9, Color(PkrSkin.SILVER, 0.85), 600, true, 0.8)
	log_ctx.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	log_ctx.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(log_ctx)
	last_action = RichTextLabel.new()
	last_action.name = "LastAction"
	last_action.bbcode_enabled = true
	last_action.fit_content = true
	last_action.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	last_action.scroll_active = false
	last_action.custom_minimum_size = Vector2(320, 0)
	last_action.add_theme_font_override("normal_font", Mats.ui(600))
	last_action.add_theme_font_override("bold_font", Mats.ui(700))
	last_action.add_theme_font_size_override("normal_font_size", 13)
	last_action.add_theme_font_size_override("bold_font_size", 13)
	last_action.mouse_filter = Control.MOUSE_FILTER_IGNORE
	last_action.visible = false
	v.add_child(last_action)
	log_compact = RichTextLabel.new()
	log_compact.name = "LogCompact"
	log_compact.bbcode_enabled = true
	log_compact.fit_content = true
	log_compact.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	log_compact.scroll_active = false
	log_compact.custom_minimum_size = Vector2(320, 0)
	log_compact.add_theme_font_override("normal_font", Mats.ui(400))
	log_compact.add_theme_font_override("bold_font", Mats.ui(600))
	log_compact.add_theme_font_size_override("normal_font_size", 12)
	log_compact.add_theme_font_size_override("bold_font_size", 12)
	log_compact.add_theme_constant_override("line_separation", 1)
	log_compact.add_theme_color_override("default_color", Color(0.90, 0.93, 0.96, 0.9))
	log_compact.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(log_compact)
	log_box = RichTextLabel.new()
	log_box.name = "LogFull"
	log_box.scroll_following = true
	log_box.bbcode_enabled = true
	log_box.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var pitch := float(ceili(Mats.ui(400).get_height(12) + 1.0))
	log_box.custom_minimum_size = Vector2(320, floorf(11.0 * pitch))
	log_box.add_theme_font_override("normal_font", Mats.ui(400))
	log_box.add_theme_font_override("bold_font", Mats.ui(600))
	log_box.add_theme_font_size_override("normal_font_size", 12)
	log_box.add_theme_font_size_override("bold_font_size", 12)
	log_box.add_theme_constant_override("line_separation", 1)
	log_box.add_theme_color_override("default_color", Color(0.90, 0.93, 0.96, 0.9))
	log_box.mouse_filter = Control.MOUSE_FILTER_PASS
	log_box.get_v_scroll_bar().modulate.a = 0.0
	log_box.visible = false
	v.add_child(log_box)
	# knoppen onder de chat: MORE CHIPS en CHAT OPTIONS
	var foot := HBoxContainer.new()
	foot.name = "LogFooter"
	foot.add_theme_constant_override("separation", 6)
	col.add_child(foot)
	chat_more_btn = PkrWidgets.button(tr("More chips"), Callable(), Vector2(167, 30), 10)
	chat_more_btn.name = "MoreChips"
	chat_more_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chat_more_btn.tooltip_text = tr("Buy more play chips from the store")
	chat_more_btn.pressed.connect(func(): _show_note(tr("More chips: open the store from the main menu."), 4.0))
	foot.add_child(chat_more_btn)
	chat_options_btn = PkrWidgets.button(tr("Chat options"), Callable(), Vector2(167, 30), 10)
	chat_options_btn.name = "ChatOptions"
	chat_options_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chat_options_btn.tooltip_text = tr("Hide or show chat and reactions")
	chat_options_btn.pressed.connect(func():
		Settings.mute_emotes = not Settings.mute_emotes
		_show_note(tr("Reactions from others: %s") % (tr("hidden") if Settings.mute_emotes else tr("shown")), 3.0))
	foot.add_child(chat_options_btn)
	_apply_log_state()

## Verticale tab HAND HISTORY aan de rechterrand: opent de terugblik van de laatste hand.
func _build_history_tab() -> void:
	history_tab = Button.new()
	history_tab.name = "HandHistoryTab"
	history_tab.tooltip_text = tr("Hand history (R)")
	history_tab.focus_mode = Control.FOCUS_ALL
	history_tab.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	history_tab.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	history_tab.position = Vector2(-44.0, -66.0)
	history_tab.custom_minimum_size = Vector2(26, 132)
	history_tab.size = Vector2(26, 132)
	history_tab.add_theme_stylebox_override("normal", PkrSkin.pill_box(PkrSkin.GLASS, PkrSkin.SILVER_EDGE, 6, 3, 6))
	history_tab.add_theme_stylebox_override("hover", PkrSkin.pill_box(Color(0.06, 0.09, 0.10, 0.95), PkrSkin.SILVER_BRIGHT, 6, 3, 6))
	history_tab.add_theme_stylebox_override("pressed", PkrSkin.pill_box(Color(PkrSkin.TEAL_DARK, 0.97), PkrSkin.TEAL_BRIGHT, 6, 3, 6))
	history_tab.add_theme_stylebox_override("focus", PkrSkin.bevel(6, 2, PkrSkin.TEAL_BRIGHT))
	safe.add_child(history_tab)
	var l := Label.new()
	l.text = tr("Hand history").to_upper()
	l.add_theme_font_override("font", PkrSkin.caps_font(600, 0.8))
	l.add_theme_font_size_override("font_size", 10)
	l.add_theme_color_override("font_color", PkrSkin.WHITE)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.size = Vector2(132, 26)
	l.position = Vector2(-53, 53)
	l.pivot_offset = Vector2(66, 13)
	l.rotation = -PI * 0.5
	history_tab.add_child(l)
	history_tab.pressed.connect(_toggle_history)

func _toggle_log() -> void:
	_log_expanded = not _log_expanded
	Settings.log_collapsed = not _log_expanded
	_apply_log_state()
	if not Session.test_mode:
		Settings.save_settings()

func _apply_log_state() -> void:
	if log_box == null:
		return
	log_box.visible = _log_expanded
	log_compact.visible = not _log_expanded
	if last_action != null:
		last_action.visible = not _log_expanded and last_action.text != ""
	log_toggle.text = ("▾  " if _log_expanded else "▸  ") + tr("TABLE LOG")

## R2-013: compacte log = de laatste korte regels, zonder de regel die bovenaan al groot staat (niet twee keer).
static func compact_tail(lines: Array, last_raw: String, n := 2) -> Array:
	var older: Array = lines.duplicate()
	if last_raw != "" and not older.is_empty() and older[-1] == last_raw:
		older.pop_back()
	return older.slice(maxi(0, older.size() - n))

## R2-036: de twee eigen kaarten in leesvolgorde: hoogste rang links, zodat links-rechts lezen en het onderschrift
## ("King-Four") dezelfde volgorde hebben. De 3D-kaartobjecten blijven op hun eigen plek.
static func preview_order(cards: Array) -> Array:
	if cards.size() < 2:
		return cards.duplicate()
	var a: int = int(cards[0])
	var b: int = int(cards[1])
	if a < 0 or b < 0:
		return [a, b]
	var ra: int = CardRef.rank(a)
	var rb: int = CardRef.rank(b)
	if rb > ra or (rb == ra and b > a):
		return [b, a]
	return [a, b]

## R2-041: de uitslagregel noemt de eigenaar van de netto winst en zet de eigen verandering op één vaste plek:
## "Kenji · Net +95  ·  You −45 · 945 left".
static func win_extra_own(extra: String, owner: String, result: Dictionary, human: int, stacks: Array, fmt: Callable) -> String:
	var out: String = extra
	if owner != "" and out.begins_with("Net "):
		out = owner + " · " + out
	var net := Winnings.net(result)
	if human >= 0 and human < net.size() and human < stacks.size() and not Winnings.winners(result).has(human):
		var own: String = HudLayout.own_result_line(int(net[human]), int(stacks[human]), fmt)
		out = own if out == "" else (out + "  ·  " + own)
	return out

## R2-039: de hole cards van de winnaars (uit de getoonde handen) voor in de uitslag.
static func winner_hands(result: Dictionary, shown: Dictionary) -> Array:
	var out: Array = []
	for w in Winnings.winners(result):
		if shown.has(w):
			var cards: Array = shown[w]
			if cards is Array and cards.size() >= 2:
				out.append([w, preview_order(cards)])
	return out

## Chatkleuren (CLD-017): systeemregels wit, emote/truc groen, getypte chat lichtblauw, handresultaten wit.
static func log_bbcode(text: String, kind := "") -> String:
	if kind == "":
		kind = HudText.classify(text)
	var safe := text.replace("[", "[lb]")
	if kind in ["board", "show", "win"]:
		safe = HudText.card_symbols(safe)
	var col: String = str(LOG_COLORS.get(kind, str(HudText.KIND_COLORS.get(kind, "f2f4f6"))))
	if kind == "header":
		return "[font_size=11][color=#%s]%s[/color][/font_size]" % [col, safe.trim_prefix("--- ").trim_suffix(" ---").to_upper()]
	if kind == "win":
		return "[b][color=#%s]%s[/color][/b]" % [col, safe]
	return "[color=#%s]%s[/color]" % [col, safe]

func _update_compact_log() -> void:
	if log_compact == null:
		return
	var out := ""
	for s in compact_tail(_compact_lines, _last_raw, 2):
		out += log_bbcode(str(s)) + "\n"
	log_compact.text = out.strip_edges(false, true)

## Eigen kaarten: klein en rustig gedockt onderin het midden (A16/A17), met handsterkte, stack en de beurt-ring.
## Vaste stroken (badge, kaarten, hint, draw, stack) zodat het paneel niet springt en niets wordt afgeknipt (A20).
## Midden-onder (PKR): YOU FOLDED-paneel met de twee eigen hole cards. Dit is het enige moment (behalve de
## Peek-PiP) dat de HUD je eigen kaarten toont; er is geen permanent eigen-kaartpaneel meer.
func _build_me() -> void:
	me_panel = PanelContainer.new()
	me_panel.name = "YouFoldedPanel"
	me_panel.add_to_group("plate_avoid")
	me_panel.add_to_group("own_panel")
	me_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	me_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	me_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	me_panel.position.y = -76.0      # boven de emoterij onderin
	me_panel.add_theme_stylebox_override("panel", PkrSkin.glass(0.88, 6, 10, 6))
	me_panel.visible = false
	safe.add_child(me_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	me_panel.add_child(v)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(top)
	var fold_title := PkrSkin.label(tr("You folded"), 12, PkrSkin.SILVER_BRIGHT, 700, true, 1.2)
	fold_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	fold_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(fold_title)
	ff_label = PkrSkin.label("", 10, PkrSkin.TEAL_BRIGHT, 600, true, 0.8)
	ff_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(ff_label)
	preview = Control.new()
	preview.name = "HoleCards"
	preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	preview.custom_minimum_size = Vector2(176, 112)
	preview.size = Vector2(176, 112)
	v.add_child(preview)
	for k in 2:
		var hc = HoleCard.new()
		hc.name = "HoleCard%d" % k
		hc.scale = Vector2(0.70, 0.70)
		hc.position = Vector2(4.0, 2.0) if k == 0 else Vector2(64.0, 2.0)
		hc.rotation = deg_to_rad(-3.0 if k == 0 else 3.0)
		preview.add_child(hc)
		_preview_cards.append(hc)
	# kleine onzichtbare regels voor bestaande koppelingen (handhint/draw); nooit permanent zichtbaar
	hint_label = PkrSkin.label("", 11, PkrSkin.WHITE, 500)
	hint_label.visible = false
	v.add_child(hint_label)
	draw_label = PkrSkin.label("", 10, PkrSkin.TEAL_BRIGHT, 600)
	draw_label.visible = false
	v.add_child(draw_label)
	var st := HBoxContainer.new()
	st.alignment = BoxContainer.ALIGNMENT_CENTER
	st.add_theme_constant_override("separation", 6)
	v.add_child(st)
	my_pos_badge = PanelContainer.new()
	my_pos_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	my_pos_badge.visible = false
	my_pos_badge.add_theme_stylebox_override("panel", PkrSkin.pill_box(Color(PkrSkin.SILVER, 0.92), PkrSkin.SILVER_BRIGHT, 8, 5, 0))
	my_pos_label = PkrSkin.label("", 9, Color(0.05, 0.06, 0.07), 700)
	my_pos_label.add_theme_font_override("font", Mats.ui(700))
	my_pos_badge.add_child(my_pos_label)
	st.add_child(my_pos_badge)
	stack_label = PkrSkin.label("", 12, PkrSkin.SILVER_BRIGHT, 700, false, 0.4)
	stack_label.visible = false
	st.add_child(stack_label)
	my_bet_cap = PkrSkin.label("", 10, PkrSkin.MUTED, 600, true, 0.8)
	my_bet_cap.visible = false
	st.add_child(my_bet_cap)
	my_bet_label = PkrSkin.label("", 12, PkrSkin.WHITE, 700)
	my_bet_label.visible = false
	st.add_child(my_bet_label)
	btn_skip = PkrWidgets.button(tr("Skip to next hand"), _on_skip, Vector2(0, 28), 10)
	btn_skip.name = "SkipButton"
	btn_skip.tooltip_text = tr("Play out the rest of this hand at once (N)")
	btn_skip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_skip.visible = false
	v.add_child(btn_skip)
	ff_panel = me_panel
	me_ring = TurnRing.new()
	me_ring.radius = 12.0
	me_ring.width = 3.0
	me_ring.visible = false
	safe.add_child(me_ring)
	_set_preview([])

## Actiebalk midden-onder (PKR): alleen tijdens de eigen beurt. FOLD, CHECK/CALL, RAISE met bedrag, schuif en presets;
## All-in achter de aparte bevestigingsstap. Buiten de eigen beurt staat hier de rij ronde emote-knoppen.
func _build_actions() -> void:
	action_panel = PanelContainer.new()
	action_panel.add_to_group("plate_avoid")
	action_panel.name = "ActionPanel"
	action_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	action_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	action_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	action_panel.position = Vector2(0, -HudLayout.ZONE_SIDE)
	action_panel.add_theme_stylebox_override("panel", PkrSkin.glass(0.88, 6, 12, 7))
	action_panel.visible = false
	safe.add_child(action_panel)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 2)
	outer.custom_minimum_size = Vector2(580, 0)
	action_panel.add_child(outer)
	action_help = PkrSkin.label("", 10, Color(PkrSkin.SILVER, 0.95), 500, false, 0.3)
	action_help.name = "ActionHelp"
	action_help.custom_minimum_size = Vector2(560, 15)
	action_help.clip_text = true
	action_help.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	outer.add_child(action_help)
	var v := VBoxContainer.new()
	v.name = "ActionBox"
	action_box = v
	v.add_theme_constant_override("separation", 5)
	outer.add_child(v)
	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 4)
	v.add_child(row2)
	slider_min_lbl = PkrSkin.label("", 9, PkrSkin.SILVER, 600)
	slider_min_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row2.add_child(slider_min_lbl)
	slider = HSlider.new()
	slider.custom_minimum_size = Vector2(120, 22)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.step = 1
	slider.scrollable = false
	slider.focus_mode = Control.FOCUS_NONE
	slider.tooltip_text = tr("Choose your bet (mouse wheel: one big blind per click)")
	slider.value_changed.connect(_on_slider_moved)
	row2.add_child(slider)
	slider_max_lbl = PkrSkin.label("", 9, PkrSkin.SILVER, 600)
	slider_max_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row2.add_child(slider_max_lbl)
	concept_chips = null
	bet_edit = LineEdit.new()
	bet_edit.custom_minimum_size = Vector2(56, 26)
	bet_edit.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	bet_edit.max_length = 15
	bet_edit.select_all_on_focus = true
	bet_edit.add_theme_font_override("font", PkrSkin.caps_font(600, 0.4))
	bet_edit.add_theme_font_size_override("font_size", 12)
	bet_edit.add_theme_color_override("font_color", PkrSkin.WHITE)
	bet_edit.add_theme_stylebox_override("normal", PkrSkin.button_box(Color(0, 0, 0, 0.4), PkrSkin.SILVER_EDGE, 4, 6, 3))
	bet_edit.add_theme_stylebox_override("focus", PkrSkin.bevel(4, 2, PkrSkin.TEAL_BRIGHT))
	bet_edit.tooltip_text = tr("Type an amount and press Enter")
	bet_edit.text_submitted.connect(_on_bet_typed)
	bet_edit.text_changed.connect(func(t: String):
		var digits := ""
		for ch in t:
			if ch >= "0" and ch <= "9":
				digits += ch
		if digits != t:
			var caret := bet_edit.caret_column
			bet_edit.text = digits
			bet_edit.caret_column = mini(caret, digits.length()))
	bet_edit.gui_input.connect(func(e: InputEvent):
		if e is InputEventKey and e.pressed and e.keycode == KEY_ESCAPE:
			_bet_cancel = true
			bet_edit.text = str(_bet_to)
			bet_edit.release_focus()
			bet_edit.accept_event())
	bet_edit.focus_exited.connect(func():
		if _bet_cancel:
			_bet_cancel = false
			bet_edit.text = str(_bet_to)
			return
		_on_bet_typed(bet_edit.text))
	row2.add_child(bet_edit)
	for i in 6:
		var b := PkrWidgets.button("", Callable(), Vector2(40, 26), 9)
		b.name = "Preset%d" % i
		b.add_theme_stylebox_override("normal", PkrSkin.button_box(Color(PkrSkin.GLASS, 0.85), Color(PkrSkin.SILVER_EDGE, 0.6), 4, 5, 3))
		b.add_theme_stylebox_override("hover", PkrSkin.button_box(Color(0.06, 0.09, 0.10, 0.95), PkrSkin.SILVER_BRIGHT, 4, 5, 3))
		b.add_theme_stylebox_override("pressed", PkrSkin.button_box(Color(PkrSkin.TEAL_DARK, 0.97), PkrSkin.TEAL_BRIGHT, 4, 5, 3))
		b.pressed.connect(func(): _preset_key(i))
		row2.add_child(b)
		presets.append(b)
	_apply_presets(true)
	var row := HBoxContainer.new()
	row.name = "ActionRow"
	row.add_theme_constant_override("separation", 6)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.custom_minimum_size.y = 46
	v.add_child(row)
	btn_fold = _money_button(tr("Fold"), tr("Fold and give up this hand (F)"), row, _on_fold)
	btn_call = _money_button(tr("Check"), tr("Check, or call the current bet (C or K)"), row, _on_call)
	btn_raise = _money_button(tr("Raise to"), tr("Bet or raise to the amount shown (R)"), row, _on_raise)
	btn_more = PkrWidgets.button("⋯", Callable(), Vector2(46, 46), 18)
	btn_more.name = "MoreButton"
	btn_more.tooltip_text = tr("More actions: all-in")
	btn_more.pressed.connect(func(): _show_allin_confirm(allin_row != null and not allin_row.visible))
	row.add_child(btn_more)
	var ar := HBoxContainer.new()
	ar.name = "AllinRow"
	ar.add_theme_constant_override("separation", 6)
	ar.visible = false
	allin_row = ar
	v.add_child(ar)
	allin_info = PkrSkin.label("", 11, PkrSkin.WHITE, 600)
	allin_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	allin_info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ar.add_child(allin_info)
	btn_allin = PkrWidgets.button(tr("All-in"), Callable(), Vector2(150, 40), 11)
	btn_allin.tooltip_text = tr("Put all your chips in (A)")
	btn_allin.pressed.connect(_on_allin)
	btn_allin.add_theme_stylebox_override("normal", PkrSkin.button_box(Color(PkrSkin.RED, 0.9), PkrSkin.SILVER_BRIGHT, 5, 12, 6))
	btn_allin.add_theme_stylebox_override("hover", PkrSkin.button_box(Color(0.95, 0.36, 0.32, 0.97), PkrSkin.SILVER_BRIGHT, 5, 12, 6))
	ar.add_child(btn_allin)
	btn_allin_cancel = PkrWidgets.button(tr("Cancel"), Callable(), Vector2(70, 40), 11)
	btn_allin_cancel.pressed.connect(func(): _show_allin_confirm(false))
	ar.add_child(btn_allin_cancel)
	# actiekleuren: fold koud grijs, call/check teal accent, raise donker met teal rand; all-in rood
	btn_fold.add_theme_stylebox_override("normal", PkrSkin.button_box(Color(0.05, 0.055, 0.06, 0.9), Color(PkrSkin.SILVER_EDGE, 0.7), 5, 14, 7))
	btn_fold.add_theme_stylebox_override("hover", PkrSkin.button_box(Color(0.10, 0.11, 0.12, 0.95), PkrSkin.SILVER_BRIGHT, 5, 14, 7))
	btn_call.add_theme_stylebox_override("normal", PkrSkin.button_box(Color(PkrSkin.TEAL_DARK, 0.95), PkrSkin.TEAL_BRIGHT, 5, 14, 7))
	btn_call.add_theme_stylebox_override("hover", PkrSkin.button_box(Color(PkrSkin.TEAL, 0.96), PkrSkin.SILVER_BRIGHT, 5, 14, 7))
	btn_raise.add_theme_stylebox_override("normal", PkrSkin.button_box(Color(0.04, 0.06, 0.07, 0.95), PkrSkin.SILVER, 5, 14, 7))
	btn_raise.add_theme_stylebox_override("hover", PkrSkin.button_box(Color(0.06, 0.09, 0.10, 0.97), PkrSkin.SILVER_BRIGHT, 5, 14, 7))
	action_panel.gui_input.connect(_on_action_panel_input)

## Zet de presetknoppen op de straat: preflop (min, 2,5xBB, 3xBB, 4xBB, pot, max) of postflop (min, ½ pot, ¾ pot, pot, max).
func _apply_presets(preflop: bool) -> void:
	var spec: Array = PRESETS_PREFLOP if preflop else PRESETS_POSTFLOP
	_preset_keys = spec
	for i in presets.size():
		var b: Button = presets[i]
		if i < spec.size():
			b.visible = true
			b.text = _preset_label(str(spec[i]))
			b.tooltip_text = ""
			b.set_meta("help", _preset_help(str(spec[i])))
		else:
			b.visible = false

func _preset_label(key: String) -> String:
	match key:
		"min": return tr("Min")
		"2.5bb": return "2.5xBB"
		"3bb": return "3xBB"
		"4bb": return "4xBB"
		"half": return tr("½ Pot")
		"3q": return tr("¾ Pot")
		"pot": return tr("Pot")
		"max": return tr("Max")
	return key

func _preset_help(key: String) -> String:
	match key:
		"min": return tr("Minimum raise")
		"2.5bb": return tr("Raise to 2.5x the big blind")
		"3bb": return tr("Raise to 3x the big blind")
		"4bb": return tr("Raise to 4x the big blind")
		"half": return tr("Half the pot")
		"3q": return tr("Three quarters of the pot")
		"pot": return tr("The size of the pot")
		"max": return tr("All your chips")
	return ""

## Eén presetknop (met zijn straat-sleutel) toepassen.
func _preset_key(i: int) -> void:
	if i < 0 or i >= _preset_keys.size():
		return
	_preset_name(str(_preset_keys[i]))

func _preset_name(key: String) -> void:
	if _lg.is_empty():
		return
	match key:
		"min":
			_set_amount(_bet_lo)
		"max":
			_set_amount(_bet_hi)
		"pot":
			_set_amount(BetSlider.pot_to(1.0, ctrl.hand.current_bet, ctrl.hand.pot_total(), _lg["call_amount"], _bet_lo, _bet_hi))
		"half":
			_set_amount(BetSlider.pot_to(0.5, ctrl.hand.current_bet, ctrl.hand.pot_total(), _lg["call_amount"], _bet_lo, _bet_hi))
		"3q":
			_set_amount(BetSlider.pot_to(0.75, ctrl.hand.current_bet, ctrl.hand.pot_total(), _lg["call_amount"], _bet_lo, _bet_hi))
		"2.5bb", "3bb", "4bb":
			var mult: float = 2.5 if key == "2.5bb" else (3.0 if key == "3bb" else 4.0)
			_set_amount(int(round(float(ctrl.big_blind) * mult)))

## Muiswiel/pijltjes: één big blind per stap, op een veelvoud van de big blind.
func _step_bet(dir: int) -> void:
	if not _human_turn or _lg.is_empty() or not _lg.get("can_raise", false) or _bet_hi <= _bet_lo:
		return
	_set_amount(BetSlider.wheel(_bet_to, dir, ctrl.big_blind, _bet_lo, _bet_hi))

func _show_allin_confirm(on: bool) -> void:
	if allin_row == null:
		return
	if on:
		var total: int = int(_lg.get("max_raise_to", _bet_hi)) if not _lg.is_empty() else _bet_hi
		var left: int = maxi(0, int(ctrl.disp_stack[ctrl.human_seat]) - total)
		allin_info.text = tr("All-in %s · %s left") % [ChipStack.format_amount(total), ChipStack.format_amount(left)]
		btn_allin.text = "%s %s" % [tr("Confirm all-in"), ChipStack.format_amount(total)]
	if on != allin_row.visible:
		_arm_guard()
	allin_row.visible = on

## Knop met een bijschrift en (optioneel) een groot bedrag eronder, bv. "Raise to" / "1,234".
## R2-018: de uitleg staat in meta "help" en verschijnt in de vaste uitlegregel; geen muisvolgende tooltip.
func _money_button(caption: String, tip: String, parent: Control, cb: Callable) -> Button:
	var b := Button.new()
	b.tooltip_text = ""
	b.set_meta("help", tip)
	b.custom_minimum_size = Vector2(98, 46)
	b.focus_mode = Control.FOCUS_ALL
	b.mouse_entered.connect(func():
		_help_hover = tip
		_refresh_action_help())
	b.mouse_exited.connect(func():
		if _help_hover == tip:
			_help_hover = ""
		_refresh_action_help())
	b.add_theme_stylebox_override("focus", PkrSkin.bevel(5, 2, PkrSkin.TEAL_BRIGHT))
	b.add_theme_stylebox_override("normal", PkrSkin.button_box(Color(0.03, 0.035, 0.04, 0.92), PkrSkin.SILVER_EDGE, 5, 12, 6))
	b.add_theme_stylebox_override("hover", PkrSkin.button_box(Color(0.06, 0.09, 0.10, 0.97), PkrSkin.SILVER_BRIGHT, 5, 12, 6))
	b.add_theme_stylebox_override("pressed", PkrSkin.button_box(Color(PkrSkin.TEAL_DARK, 0.97), PkrSkin.TEAL_BRIGHT, 5, 12, 6))
	b.add_theme_stylebox_override("disabled", PkrSkin.button_disabled_box(5, 12, 6))
	# R2-019: indrukken en loslaten horen bij dezelfde actie en dezelfde beurt/panneelstand; een knop die onder een
	# al ingedrukte muis of na een dubbelklik verschijnt, negeert de loslaat.
	b.button_down.connect(func():
		_down_btn = b
		_down_serial = _action_serial)
	b.pressed.connect(func(): _guarded_action(b, cb))
	parent.add_child(b)
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", -6)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(v)
	var cap := PkrSkin.label(caption, 10, PkrSkin.SILVER, 600, true, 0.9)
	cap.add_theme_font_override("font", PkrSkin.caps_font(600, 0.9))
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(cap)
	var amt := PkrSkin.label("", 17, PkrSkin.WHITE, 700, false, 0.4)
	amt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	amt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	amt.visible = false
	v.add_child(amt)
	b.set_meta("cap", cap)
	b.set_meta("amt", amt)
	return b

func _set_money(b: Button, caption: String, amount: String) -> void:
	var cap: Label = b.get_meta("cap")
	var amt: Label = b.get_meta("amt")
	cap.text = caption
	cap.add_theme_font_size_override("font_size", 11 if amount != "" else 14)
	amt.text = amount
	amt.visible = amount != ""
	b.text = ""
	b.set_meta("label", ("%s %s" % [caption, amount]).strip_edges())

## Tekst zoals op de knop staat ("Raise to 1,234"); voor tests en toegankelijkheid.
func button_text(b: Button) -> String:
	return b.get_meta("label", b.text)

## Wat de speler nu zou moeten bijleggen, volgens wat er op tafel te zien is.
func _display_to_call() -> int:
	var hi := 0
	for b in ctrl.disp_bet:
		hi = maxi(hi, b)
	var mine: int = ctrl.disp_bet[ctrl.human_seat] if ctrl.human_seat < ctrl.disp_bet.size() else 0
	return maxi(0, hi - mine)

func _refresh_pre() -> void:
	if action_panel == null or ctrl == null:
		return
	# Voor-selectie is uit de PKR-HUD: de actiebalk verschijnt alleen tijdens de eigen beurt, met de echte knoppen.
	var hand_over: bool = ctrl.hand == null or ctrl.hand.is_over()
	var show_act: bool = _ui_revealed and _hand_on and ctrl.human_controlled and _human_turn and not hand_over
	var was := action_box.visible
	action_box.visible = show_act
	action_panel.visible = show_act
	if emote_row != null:
		emote_row.visible = _ui_revealed and not show_act and not (_peek_active())
	if was != show_act:
		_action_serial += 1
		_down_btn = null
	_refresh_action_help()

## Na een eigen fold, op de plek van de voor-acties: "Fast-forward ▸▸" als de hand versneld uitspeelt, en de knop
## "Skip to next hand" (N). In LAN bepaalt de host het tempo: daar alleen de versnelde weergave, geen doorspoelknop.
## Na een eigen fold: het YOU FOLDED-paneel (me_panel) toont de eigen kaarten en, als het kan, de doorspoelknop.
func _refresh_ff() -> void:
	if ff_panel == null or ctrl == null:
		return
	var show_it: bool = _hand_on and _folded and ctrl.human_controlled and _ui_revealed
	ff_panel.visible = show_it
	if btn_skip == null:
		return
	btn_skip.visible = show_it and ctrl.has_method("can_skip") and ctrl.can_skip()
	var mult: float = ctrl.get("ff_mult") if ctrl.get("ff_mult") != null else 1.0
	if mult >= PacingRef.SKIP_SPEED:
		ff_label.text = tr("Skipping") + "  ▸▸▸"
	elif mult > 1.0:
		ff_label.text = tr("Fast-forward") + "  ▸▸"
	else:
		ff_label.text = ""

func _on_skip() -> void:
	if ctrl.has_method("skip_hand"):
		ctrl.skip_hand()
	_refresh_ff()

func _build_end_panel() -> void:
	end_panel = PanelContainer.new()
	end_panel.set_anchors_preset(Control.PRESET_CENTER)
	end_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	end_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	end_panel.visible = false
	safe.add_child(end_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	end_panel.add_child(v)
	end_label = UiTheme.heading("", 34, UiTheme.GOLD)
	end_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(end_label)
	end_info = UiTheme.label("", 19)
	end_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	end_info.visible = false
	v.add_child(end_info)
	var note := BankNote.new()
	if ctrl.get("is_network") != true:
		note.want = func() -> int: return Bankroll.fit(Session.start_stack, Session.STACKS)
		note.usual = func() -> int: return Session.start_stack
	v.add_child(note)
	var b1 := Button.new()
	end_again = b1
	b1.text = tr("New Session")
	b1.visible = ctrl.get("is_network") != true      # netwerk: alleen de host start een nieuwe tafel
	b1.pressed.connect(func(): restart_requested.emit())
	note.gate = [b1]
	v.add_child(b1)
	var b2 := Button.new()
	b2.text = tr("Main Menu")
	b2.pressed.connect(func(): menu_requested.emit())
	v.add_child(b2)

## Emotewiel (G of E): emote of stemming kiezen, zie emote_wheel.gd. Rechtsboven onder de iconen: nooit over de
## bedieningsknoppen en de slider rechtsonder, en de naamplaatjes wijken ervoor (groep "plate_avoid").
## Emotelijst (PKR): één verticale lijst, geopend met E/G of een van de vijf ronde emote-knoppen (per groep).
func _build_emote_menu() -> void:
	emote_panel = PkrEmoteList.new()
	emote_panel.add_to_group("plate_avoid")
	emote_panel.others = func() -> Array:
		return range(ctrl.table.seats.size()).filter(func(i): return i != ctrl.human_seat and ctrl.table.seats[i].name != "").map(func(i): return ctrl.table.seats[i].name)
	emote_panel.targets = func() -> Array:
		var out: Array = []
		if ctrl != null and ctrl.get("table") != null and ctrl.table.get("seats") != null:
			for i in ctrl.table.seats.size():
				if i != ctrl.human_seat and ctrl.table.seats[i].name != "":
					out.append({"seat": i, "name": ctrl.table.seats[i].name})
		return out
	emote_panel.choice_made.connect(_on_emote_choice)
	emote_panel.emote_chosen.connect(_on_emote_chosen)
	emote_panel.mood_chosen.connect(func(m): _set_mood(m))
	safe.add_child(emote_panel)
	emote_panel.visibility_changed.connect(func():
		if emote_panel.visible:
			_place_emote_wheel())
	if ctrl.has_signal("emote_played"):
		ctrl.emote_played.connect(func(s, e, _lv):
			if s == ctrl.human_seat:
				emote_panel.cool(e))

func _toggle_emotes() -> void:
	if emote_panel == null:
		return
	if emote_panel.visible:
		emote_panel.close()
	else:
		_open_emote_group("emotes")

## Emotelijst midden-onder boven de rij ronde emote-knoppen of de actiebalk; twee kolommen, vult bijna de schermhoogte.
func _place_emote_wheel() -> void:
	if emote_panel == null or not emote_panel.visible or safe == null:
		return
	var act_h := 0.0
	if action_panel != null and action_panel.visible:
		act_h = maxf(action_panel.size.y, action_panel.get_combined_minimum_size().y)
	var reserve: float = HudLayout.ZONE_SIDE + (act_h + 12.0 if act_h > 0.0 else 46.0 + 8.0)
	emote_panel.bottom_reserve = reserve
	emote_panel._fit()
	emote_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	emote_panel.reset_size()
	var w: float = maxf(emote_panel.get_combined_minimum_size().x, 446.0)
	var h: float = maxf(emote_panel.get_combined_minimum_size().y, 160.0)
	emote_panel.offset_left = -w * 0.5
	emote_panel.offset_right = w * 0.5
	emote_panel.offset_top = -(reserve + h)
	emote_panel.offset_bottom = -reserve

func _build_note() -> void:
	note_panel = PanelContainer.new()
	note_panel.name = "NotePanel"
	note_panel.add_to_group("plate_avoid")
	note_panel.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	note_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	note_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	note_panel.position = Vector2(-HudLayout.ZONE_SIDE, -(HudLayout.ZONE_SIDE + 104.0))
	note_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	note_panel.add_theme_stylebox_override("panel", _panel_style(PANEL_ALPHA, 10, 6))
	note_panel.visible = false
	safe.add_child(note_panel)
	note_label = UiTheme.label("", 14, UiTheme.CREAM)
	note_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	note_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note_label.custom_minimum_size = Vector2(300, 0)
	note_panel.add_child(note_label)

func _show_note(text: String, secs := 4.0) -> void:
	if note_panel == null:
		return
	note_label.text = text
	note_panel.visible = true
	note_panel.reset_size()
	note_panel.modulate.a = 1.0
	if _note_tw != null:
		_note_tw.kill()
	_note_tw = create_tween()
	_note_tw.tween_interval(secs)
	_note_tw.tween_property(note_panel, "modulate:a", 0.0, 0.8)
	_note_tw.tween_callback(func(): note_panel.visible = false)

## Spelmenu (Esc of het menu-icoon) over de tafel: Resume (standaard), Settings, Leave table. Alleen Leave table vraagt om
## bevestiging, met Keep playing als standaard. Esc gaat altijd een stap terug naar het spel. Zie menu_flow.gd.
## Tegen bots pauzeert het spel zolang het menu open is (bots wachten met hun actie, jouw beurtklok en -ring staan stil);
## op LAN loopt het gewoon door.
func _build_menu() -> void:
	menu_layer = Control.new()      # bovenop alles, over het hele scherm; het menu staat hierin (niet in het veilige vlak)
	menu_layer.name = "MenuLayer"
	menu_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	menu_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(menu_layer)
	menu_dim = ColorRect.new()
	menu_dim.name = "MenuDim"
	menu_dim.color = Color(0, 0, 0, 0.5)
	menu_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	menu_dim.mouse_filter = Control.MOUSE_FILTER_STOP      # niets achter het menu aanklikken
	menu_dim.visible = false
	menu_layer.add_child(menu_dim)
	menu_panel = _center_panel("MenuPanel")
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	menu_panel.add_child(v)
	var title := UiTheme.heading(tr("Game menu"), 26, UiTheme.GOLD, 700)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
	btn_resume = _menu_button(tr("Resume"), v, func(): _apply_menu(flow.choose_resume()))
	UiTheme.primary_button(btn_resume)
	btn_settings = _menu_button(tr("Settings"), v, func(): _apply_menu(flow.choose_settings()))
	btn_leave_menu = _menu_button(tr("Leave table"), v, func(): _apply_menu(flow.choose_leave()))
	UiTheme.tint_button(btn_leave_menu, UiTheme.NEUTRAL, UiTheme.NEUTRAL_HOVER, Color(0.46, 0.48, 0.46))
	var hint := UiTheme.label(tr("Esc: back to the game"), MIN_LABEL, UiTheme.GOLD_DIM)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(hint)
	settings_panel = GameSettingsPanel.new()
	settings_panel.name = "SettingsPanel"
	settings_panel.add_theme_stylebox_override("panel", _panel_style(0.97))
	settings_panel.set_anchors_preset(Control.PRESET_CENTER)
	settings_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	settings_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	settings_panel.visible = false
	menu_layer.add_child(settings_panel)
	settings_panel.back_requested.connect(func(): _apply_menu(flow.settings_back()))
	settings_panel.changed.connect(_on_settings_changed)
	confirm_panel = _center_panel("ConfirmPanel")
	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 10)
	confirm_panel.add_child(cv)
	var ct := UiTheme.heading(tr("Leave table?"), 26, UiTheme.GOLD, 700)
	ct.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cv.add_child(ct)
	var msg := UiTheme.label(leave_text(ctrl), 15, UiTheme.CREAM)
	msg.name = "LeaveText"
	msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cv.add_child(msg)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	cv.add_child(row)
	btn_keep = Button.new()
	btn_keep.text = tr("Keep playing")
	btn_keep.custom_minimum_size = Vector2(150, 42)
	btn_keep.pressed.connect(func(): _apply_menu(flow.confirm(false)))
	UiTheme.primary_button(btn_keep)
	row.add_child(btn_keep)
	btn_leave_go = Button.new()
	btn_leave_go.text = tr("Leave table")
	btn_leave_go.focus_mode = Control.FOCUS_CLICK        # alleen met de muis: Enter of spatie kan hier nooit vertrekken
	btn_leave_go.custom_minimum_size = Vector2(150, 42)
	btn_leave_go.pressed.connect(func(): _apply_menu(flow.confirm(true)))
	UiTheme.tint_button(btn_leave_go, UiTheme.NEUTRAL, UiTheme.NEUTRAL_HOVER, Color(0.46, 0.48, 0.46))
	row.add_child(btn_leave_go)
	var chint := UiTheme.label(tr("Esc: back"), MIN_LABEL, UiTheme.GOLD_DIM)
	chint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cv.add_child(chint)
	_intercept_close = not Session.test_mode and DisplayServer.get_name() != "headless"
	call_deferred("_arm_close_intercept")

## Wat vertrekken betekent. Wie de LAN-tafel host, neemt hem mee: dat moet hij weten voor hij gaat.
static func leave_text(controller) -> String:
	if controller.get("is_network") != true:
		return TranslationServer.translate("Your game ends and you go back to the main menu.")
	if controller.client.host_link != null:
		return TranslationServer.translate("You are the host: the table closes for everyone.")
	return TranslationServer.translate("The other players keep playing.")

func _center_panel(pname: String) -> PanelContainer:
	var p := PanelContainer.new()
	p.name = pname
	p.set_anchors_preset(Control.PRESET_CENTER)
	p.grow_horizontal = Control.GROW_DIRECTION_BOTH
	p.grow_vertical = Control.GROW_DIRECTION_BOTH
	p.add_theme_stylebox_override("panel", _panel_style(0.97))
	p.visible = false
	menu_layer.add_child(p)
	return p

func _menu_button(text: String, parent: Control, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(240, 46)
	b.pressed.connect(cb)
	parent.add_child(b)
	return b

func _session_over() -> bool:
	return end_panel != null and end_panel.visible

## Menu-icoon: opent het spelmenu of sluit het weer (na "Session over": meteen naar het hoofdmenu).
func toggle_menu() -> void:
	if recap_open():
		close_recap()
	_apply_menu(flow.menu_icon(_session_over()))

## Sluitverzoek van het venster (kruisje, Alt+F4). Zie MenuFlow.close_request().
func on_close_request() -> void:
	if not root.visible:
		set_cinematic(false)      # tijdens een filmisch shot: de vraag moet wel te zien zijn
	_apply_menu(flow.close_request(_session_over()))

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and _intercept_close:
		on_close_request()

func _exit_tree() -> void:
	if _intercept_close and get_tree() != null:
		get_tree().set_auto_accept_quit(true)      # het hoofdmenu sluit gewoon met het kruisje

func _apply_menu(out: int) -> void:
	var was_settings := settings_panel.visible
	root.move_child(menu_layer, root.get_child_count() - 1)      # altijd boven de rest van de HUD
	menu_dim.visible = flow.is_open()
	menu_panel.visible = flow.state == MenuFlow.State.MENU
	settings_panel.visible = flow.state == MenuFlow.State.SETTINGS
	confirm_panel.visible = flow.state == MenuFlow.State.CONFIRM
	match flow.state:
		MenuFlow.State.MENU:
			btn_resume.grab_focus()           # Resume is de standaard: Enter of spatie hervat alleen het spel
		MenuFlow.State.SETTINGS:
			settings_panel.open()
		MenuFlow.State.CONFIRM:
			btn_keep.grab_focus()             # Keep playing is de standaard
	if was_settings and not settings_panel.visible:
		settings_panel.save()
	_set_game_pause(flow.is_open())
	match out:
		MenuFlow.Out.LEAVE:
			menu_requested.emit()
		MenuFlow.Out.QUIT:
			get_tree().quit()

## Tegen bots pauzeert het spel zolang het menu open is; op LAN loopt het door.
func _set_game_pause(on: bool) -> void:
	if ctrl.get("is_network") == true:
		return
	ctrl.set("hold", on)
	ctrl.set("menu_pause", on)
	me_ring.pause(on)

## Een instelling uit het spelmenu meteen doorvoeren in het lopende spel.
func _on_settings_changed(key: String) -> void:
	match key:
		"tempo":
			ctrl.tempo = Settings.tempo_index
		"after_fold":
			if ctrl.get("after_fold") != null:
				ctrl.after_fold = Settings.after_fold
		"social_intensity":
			_apply_social()

func _arm_close_intercept() -> void:
	if _intercept_close and is_inside_tree():
		get_tree().set_auto_accept_quit(false)

## Winst-melding: een smalle balk op de plek van de pot (bovenin), zodat hij geen hoofd van de overbuur en geen
## bordkaarten bedekt. De potbalk wijkt zolang de melding staat.
func _build_banner() -> void:
	banner = PanelContainer.new()
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner.theme = root.theme
	var sb := PkrSkin.glass(0.92, 10, 34, 10)
	sb.border_color = PkrSkin.SILVER_BRIGHT
	sb.set_border_width_all(2)
	sb.shadow_color = Color(0, 0, 0, 0.5)
	sb.shadow_size = 14
	banner.add_theme_stylebox_override("panel", sb)
	banner.gui_input.connect(_on_banner_input)
	# zachte gouden lichtvlek achter de banner die heel even oplaait als een uitslag verschijnt
	banner_burst = TextureRect.new()
	banner_burst.name = "BannerBurst"
	banner_burst.texture = _burst_tex()
	banner_burst.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	banner_burst.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner_burst.visible = false
	safe.add_child(banner_burst)
	safe.add_child(banner)
	# twee regels: wie wint (en hoeveel), daaronder de handnaam groot en sierlijk
	var h := VBoxContainer.new()
	h.add_theme_constant_override("separation", -4)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner.add_child(h)
	banner_title = PkrSkin.label("", 26, PkrSkin.WHITE, 700, true, 1.6)
	banner_title.add_theme_font_override("font", PkrSkin.caps_font(700, 1.6))
	banner_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	h.add_child(banner_title)
	win_amount_label = PkrSkin.label("", 34, PkrSkin.GOLD_WIN, 700, false, 0.6)
	win_amount_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	win_amount_label.visible = false
	h.add_child(win_amount_label)
	# R2-039: de getoonde kaarten van de winnaar, op leesgrootte, in de uitslag zelf.
	banner_cards = HBoxContainer.new()
	banner_cards.name = "BannerCards"
	banner_cards.alignment = BoxContainer.ALIGNMENT_CENTER
	banner_cards.add_theme_constant_override("separation", 6)
	banner_cards.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner_cards.visible = false
	h.add_child(banner_cards)
	banner_sub = PkrSkin.label("", 17, PkrSkin.SILVER, 500, false, 0.4)
	banner_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	h.add_child(banner_sub)
	# zijpot-regel(s) onder de hoofdpot: kleiner en rustiger
	banner_extra = PkrSkin.label("", 13, Color(PkrSkin.SILVER, 0.85), 500, false, 0.3)
	banner_extra.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner_extra.visible = false
	h.add_child(banner_extra)
	win_click_label = PkrSkin.label(tr("Click to continue"), 11, PkrSkin.TEAL_BRIGHT, 600, true, 1.0)
	win_click_label.name = "ClickToContinue"
	win_click_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	win_click_label.visible = false
	h.add_child(win_click_label)
	banner.visible = false
	banner.add_to_group("plate_avoid")      # naamplaatjes (en hun handnaam) niet onder de uitslag-banner
	banner.set_meta("plate_margin", 70.0)    # de handnaam onder een plaatje is breder dan het plaatje zelf

static var _burst_texture: GradientTexture2D

## Gouden radial glow voor het win-moment (een keer gemaakt).
static func _burst_tex() -> GradientTexture2D:
	if _burst_texture != null:
		return _burst_texture
	var g := Gradient.new()
	g.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CUBIC
	g.offsets = PackedFloat32Array([0.0, 0.35, 0.7, 1.0])
	g.colors = PackedColorArray([Color(1.0, 0.84, 0.48, 0.42), Color(1.0, 0.76, 0.36, 0.26), Color(0.95, 0.68, 0.30, 0.08), Color(0.9, 0.6, 0.25, 0.0)])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 256
	t.height = 128
	_burst_texture = t
	return t

## Korte uitleg voor wie voor het eerst aan tafel zit: één keer, tijdens de eerste eigen beurt, weg te klikken.
func _build_tips() -> void:
	var holder := CenterContainer.new()
	holder.name = "TipsHolder"
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.anchor_right = 1.0
	holder.offset_top = 64.0
	holder.offset_bottom = 330.0
	safe.add_child(holder)
	tips_panel = PanelContainer.new()
	tips_panel.name = "TipsPanel"
	tips_panel.add_to_group("plate_avoid")
	tips_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var sb := UiTheme.box(Color(UiTheme.PANEL, 0.94), UiTheme.GOLD_DIM, 1, 12, 16)
	sb.shadow_color = Color(0, 0, 0, 0.35)
	sb.shadow_size = 12
	tips_panel.add_theme_stylebox_override("panel", sb)
	holder.add_child(tips_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	v.custom_minimum_size.x = 520
	tips_panel.add_child(v)
	var title := UiTheme.heading(tr("New at the table?"), 22, UiTheme.GOLD_BRIGHT, 700)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
	var lines := [
		tr("Your two cards and your stack are in the panel at the bottom. When it is your turn, a gold ring and the timer run around it."),
		tr("The buttons at the lower right are Fold, Check or Call and Raise (shortcuts: F, K, R, A). The slider sets the amount; the mouse wheel moves one big blind per click."),
		tr("Esc opens the table menu. Tab or C switches the camera. G opens the moods and gestures wheel."),
	]
	for t in lines:
		var l := UiTheme.label("\u2022  " + t, 15, UiTheme.CREAM)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = 520
		v.add_child(l)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(row)
	var b := Button.new()
	b.text = tr("Got it")
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(140, 34)
	b.add_theme_font_size_override("font_size", 15)
	UiTheme.tint_button(b, UiTheme.EMERALD, UiTheme.EMERALD_HOVER, UiTheme.GOLD)
	b.pressed.connect(func(): _hide_tips())
	row.add_child(b)
	tips_panel.visible = false

func _maybe_show_tips() -> void:
	if _tips_shown or tips_panel == null or Session.test_mode:
		return
	if not Settings.show_tips or Settings.tips_seen:
		return
	_tips_shown = true
	tips_panel.visible = true
	tips_panel.modulate.a = 0.0
	_tips_t = 16.0

func _hide_tips(mark := true) -> void:
	if tips_panel == null or not tips_panel.visible:
		return
	tips_panel.visible = false
	if mark and not Session.test_mode and not Settings.tips_seen:
		Settings.tips_seen = true
		Settings.save_settings()

const BANNER_Y := 18.0
const SWAP := 0.18           # potbalk en banner wisselen na elkaar, nooit twee teksten door elkaar (s)
var _banner_low := false     # in het bovenaanzicht staat hij boven het kaartpaneel: bovenin zitten daar de overburen

## Rechthoek van de bordkaarten in schermcoördinaten (leeg als er geen open kaarten zijn).
func _board_screen_rect() -> Rect2:
	if view == null or view.get("board_cards") == null or view.get("camera") == null:
		return Rect2()
	var cam: Camera3D = view.camera
	var s := maxf(safe.scale.x, 0.01)
	var org := safe.position
	var out := Rect2()
	var first := true
	for c in view.board_cards:
		var n3 := c as Node3D
		if n3 == null or not n3.visible or not n3.is_inside_tree() or cam.is_position_behind(n3.global_position):
			continue
		var gt := n3.global_transform
		for dx in [-0.0315, 0.0315]:
			for dz in [-0.044, 0.044]:
				var sp := (cam.unproject_position(gt * Vector3(dx, 0.0, dz)) - org) / s
				if first:
					out = Rect2(sp, Vector2.ZERO)
					first = false
				else:
					out = out.expand(sp)
	return out

var _banner_locked := false  # R2-091: uitslagvak staat vast op zijn schermanker zolang hij zichtbaar is
var _banner_lock_y := BANNER_Y
var _banner_lock_low := false
var _banner_lock_shot := false

## Plek van de banner (A35): nooit over de bordkaarten. In het bovenaanzicht onder de tafel/boven het eigen paneel;
## in de stoelcamera bovenin (waar de pot stond). Schuift ooit weg van een shot.
## R2-091: één keer bij verschijnen vastgezet; latere camerawissels tijdens de uitbetaling verplaatsen hem niet.
func _banner_y() -> float:
	var shot: bool = view != null and (view.close_up() or view.cinema.active or view.debug_pose != null)
	if _banner_locked:
		if shot == _banner_lock_shot:
			_banner_low = _banner_lock_low
			return _banner_lock_y
		# een echt filmisch shot (bv. de winnaar in close-up) mag hem nog steeds met een korte fade naar boven halen;
		# alleen camerawissels van de kijker (stoel/bovenaanzicht) schuiven het anker niet meer op (R2-091)
		_banner_locked = false
	_banner_low = view != null and not shot and (view.overview or (_banner_low and banner.modulate.a > 0.0))
	if not _banner_low:
		return BANNER_Y
	var top: float = me_panel.position.y if me_panel.visible else safe.size.y
	var y: float = round(top - banner.size.y - 10.0)
	var br := _board_screen_rect()
	if br.size.y > 0.0:
		y = maxf(y, round(br.end.y + 10.0))      # onder de bordkaarten
		y = minf(y, round(top - banner.size.y - 10.0))
	return maxf(BANNER_Y, y)

var _banner_slide := 0.0     # komt een paar px aanschuiven
var _banner_a := 0.0         # dichtheid (de tween); tijdens een wissel van plek kort naar 0
var _banner_hop := 1.0
const BANNER_HOP := 0.12

## Elk beeld: begint er een shot terwijl de banner laag staat, dan gaat hij naar boven. Niet met een sprong: even weg en terug.
func _place_banner(dt := 0.0) -> void:
	if not banner.visible:
		return
	var was := _banner_low
	var y := _banner_y()
	if was != _banner_low and _banner_a * _banner_hop > 0.05:
		_banner_low = was
		_banner_hop = maxf(0.0, _banner_hop - dt / BANNER_HOP)
	else:
		_banner_hop = minf(1.0, _banner_hop + dt / BANNER_HOP)
		banner.position.y = y + _banner_slide * (1.0 if _banner_low else -1.0)
	banner.modulate.a = _banner_a * _banner_hop

func _on_banner_input(event: InputEvent) -> void:
	if not _banner_is_win:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_win_clicked = true
		fade_banner()
		get_viewport().set_input_as_handled()

var _win_clicked := false

func show_banner(title: String, sub: String, secs := 3.0, extra := "") -> void:
	_banner_is_win = title.to_lower().begins_with("you win")
	_win_clicked = false
	if _banner_is_win:
		var sp := title.rfind(" ")
		win_amount_label.text = title.substr(sp + 1) if sp >= 0 else ""
		banner_title.text = tr("You win")
	else:
		banner_title.text = title
	win_amount_label.visible = _banner_is_win
	win_click_label.visible = _banner_is_win
	banner.mouse_filter = Control.MOUSE_FILTER_STOP if _banner_is_win else Control.MOUSE_FILTER_IGNORE
	banner_extra.text = extra
	banner_extra.visible = extra != ""
	banner_sub.text = sub
	banner_sub.visible = sub != ""
	banner.visible = true
	banner.reset_size()
	banner.size = banner.get_combined_minimum_size()
	banner.position.x = round((safe.size.x - banner.size.x) * 0.5)
	banner.pivot_offset = banner.size * 0.5
	# R2-091: anker nu vastleggen (pot/kaarten/bovenlichaam liggen op dit moment stil; game.gd stelt camerawissels
	# tijdens de uitbetaling al uit) en daarna niet meer meebewegen met het beeld.
	_banner_locked = false
	_banner_lock_y = _banner_y()
	_banner_lock_low = _banner_low
	_banner_lock_shot = view != null and (view.close_up() or view.cinema.active or view.debug_pose != null)
	_banner_locked = true
	banner.position.y = _banner_lock_y + _banner_slide * (1.0 if _banner_lock_low else -1.0)
	banner.scale = Vector2(0.985, 0.985)
	if banner_burst != null:
		# D94: zachte gloed, geen felle flits
		var bs := Vector2(maxf(banner.size.x * 1.7, 560.0), maxf(banner.size.y * 2.8, 200.0))
		banner_burst.size = bs
		banner_burst.position = banner.position + banner.size * 0.5 - bs * 0.5
		banner_burst.pivot_offset = bs * 0.5
		banner_burst.scale = Vector2(0.86, 0.86)
		banner_burst.modulate = Color(1, 1, 1, 0)
		banner_burst.visible = true
		if _burst_tw != null:
			_burst_tw.kill()
		_burst_tw = create_tween()
		_burst_tw.tween_property(banner_burst, "modulate:a", 0.28, 0.22)
		_burst_tw.parallel().tween_property(banner_burst, "scale", Vector2(1.06, 1.06), 0.6).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_burst_tw.tween_property(banner_burst, "modulate:a", 0.0, 0.55).set_trans(Tween.TRANS_SINE)
		_burst_tw.tween_callback(func(): banner_burst.visible = false)
	_banner_a = 0.0
	_banner_hop = 1.0
	banner.modulate.a = 0.0
	_banner_slide = 6.0
	_place_banner()
	if _banner_tw != null:
		_banner_tw.kill()
	var speed := 1.0 / Settings.anim_factor()
	_banner_tw = create_tween()
	_banner_tw.tween_property(pot_panel, "modulate:a", 0.0, SWAP / speed)
	_banner_tw.tween_property(self, "_banner_a", 1.0, 0.32 / speed).set_trans(Tween.TRANS_SINE)
	_banner_tw.parallel().tween_property(self, "_banner_slide", 0.0, 0.45 / speed).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_banner_tw.parallel().tween_property(banner, "scale", Vector2.ONE, 0.42 / speed).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_banner_tw.tween_interval(secs / speed)
	_banner_tw.tween_property(self, "_banner_a", 0.0, 0.45 / speed)
	_banner_tw.tween_callback(func(): _hide_banner_now())
	_banner_tw.tween_property(pot_panel, "modulate:a", 1.0, 0.25 / speed)

## Nieuwe hand: een banner die nog staat gaat vlot weg (geen tekst van de vorige hand over de nieuwe kaarten).
func fade_banner() -> void:
	if not banner.visible:
		return
	if _banner_tw != null:
		_banner_tw.kill()
	_banner_tw = create_tween()
	_banner_tw.tween_property(self, "_banner_a", 0.0, SWAP)
	_banner_tw.tween_callback(func(): _hide_banner_now())
	_banner_tw.tween_property(pot_panel, "modulate:a", 1.0, 0.25)

func _hide_banner_now() -> void:
	banner.visible = false
	_banner_locked = false
	_banner_is_win = false
	if win_amount_label != null:
		win_amount_label.visible = false
	if win_click_label != null:
		win_click_label.visible = false

## De winst-banner blijft staan zolang de pot nog naar de winnaar(s) gaat (WinChips): eerst de uitslag, dan de fiches
## en de optellende stack, en pas daarna verdwijnt de banner. Zonder dit was hij bij een grote pot (dealer schuift,
## winnaar harkt) al weg voordat het getal begon op te tellen. Hoogstens 8 s extra.
func _hold_banner_for_payout(secs: float) -> void:
	var tw := _banner_tw
	if tw == null or view == null or view.get("win_chips") == null:
		return
	var speed := 1.0 / Settings.anim_factor()
	var fade_at := (SWAP + 0.45 + secs) / speed - 0.05     # net voor het uitfaden
	var t0 := Time.get_ticks_msec()
	while is_inside_tree() and tw == _banner_tw and tw.is_valid():
		var busy: bool = view.reward.holds_banner() or (view.win_chips.busy() and Time.get_ticks_msec() - t0 < int((secs + 8.0) * 1000.0))
		if busy and tw.get_total_elapsed_time() >= fade_at:
			tw.pause()
		elif not tw.is_running():
			tw.play()
			return
		elif not busy and tw.get_total_elapsed_time() >= fade_at:
			return
		await get_tree().process_frame

## Eigen kaarten in de HUD (instelling "Own cards in the HUD", standaard aan): altijd de scherpe 2D-kaarten uit
## de kaartatlas (PKR-stijl). De oude live kaartcamera (eigen viewport met 3D-camera) is vervallen; Settings.card_camera
## blijft alleen bestaan voor de 3D-kaarten op het vilt (open_own_3d).
## Eigen kaarten in het YOU FOLDED-paneel (na een eigen fold): de scherpe 2D-kaarten uit de kaartatlas. Verder staat
## er nooit een eigen-kaartpaneel; de kijkactie gebruikt het Peek-PiP linksonder.
func _set_preview(cards: Array) -> void:
	var have: bool = cards.size() >= 2 and int(cards[0]) >= 0
	if have:
		var ord: Array = preview_order(cards)
		for k in 2:
			_preview_cards[k].set_card(int(ord[k]))
		_preview_key = "%d:%d" % [int(ord[0]), int(ord[1])]
	preview.visible = _folded and have
	if preview.visible:
		preview.modulate = Color.WHITE

func _update_hint() -> void:
	# Geen permanente handhint of kaartvenster meer in de PKR-HUD; de velden blijven leeg voor bestaande koppelingen.
	if hint_label != null:
		hint_label.text = ""
	if draw_label != null:
		draw_label.text = ""

# ------------------------------------------------------------------ gedrag

func _process(dt: float) -> void:
	if not _feed.is_empty():
		_drain()
	_fit_me_panel(dt)
	_place_banner(dt)
	_update_overview_dim(dt)
	_update_cursor(dt)
	_place_t += dt
	if _place_t >= 0.1:
		_place_t = 0.0
		_place_me_panel()
		_update_own_3d_cards()
		_remember_cam_state()
		_refresh_players()
		_refresh_info()
		if emote_panel != null and emote_panel.visible:
			_place_emote_wheel()
	if tips_panel != null and tips_panel.visible:
		tips_panel.modulate.a = minf(1.0, tips_panel.modulate.a + dt * 3.5)
		_tips_t -= dt
		if _tips_t <= 0.0:
			_hide_tips()
	# R2-015: zolang de aankomst om "I'm ready" vraagt, staat er niet óók nog een overslaan-hint onder: één laag beheert
	# de tekst en de invoer.
	if _skip_hint != null and _skip_hint.visible and _arrival_ready_visible():
		_skip_hint.visible = false
	# R2-026: een beurt begint niet met gedimde knoppen: zichtbaarheid, invoer en beurtindicatie staan tegelijk aan.
	# De korte ongevoeligheid na een actie blokkeert alleen de invoer en dimt de knoppen niet.
	if pre_panel != null:
		pre_panel.modulate.a = HudLayout.turn_dim(_locked())
	action_box.modulate.a = HudLayout.turn_dim(_locked())
	# een "Reply"-vraag blijft niet eindeloos staan
	if reply_btn != null and reply_btn.visible and _reply_until > 0 and Time.get_ticks_msec() > _reply_until:
		_clear_reply()

## A34: in Watch/bovenaanzicht is de tafel de koning; kaartpaneel en log dimmen rustig weg.
var _overview_mix := 0.0
func _update_overview_dim(dt: float) -> void:
	var want := 0.0
	if view != null and _ui_revealed and view.get("overview") == true and not (view.get("cinema") != null and view.cinema.active):
		want = 1.0
	_overview_mix = lerpf(_overview_mix, want, 1.0 - exp(-8.0 * dt))
	if absf(_overview_mix - want) < 0.01:
		_overview_mix = want
	var k: float = _overview_mix
	if me_panel != null and _ui_revealed:
		me_panel.modulate.a = lerpf(1.0, 0.34, k)
	if log_panel != null:
		log_panel.modulate.a = lerpf(1.0, 0.34, k)

## D90: verberg de cursor na 2 s inactiviteit tijdens het spel; elke beweging/klik brengt hem terug.
func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion or event is InputEventMouseButton or event is InputEventKey:
		_idle_s = 0.0

func _update_cursor(dt: float) -> void:
	_idle_s += dt
	var playing: bool = _ui_revealed and root.visible and _hand_on and not flow.is_open() and not recap_open() \
		and not (presence_panel != null and presence_panel.visible) and not (emote_panel != null and emote_panel.visible) \
		and not (bet_edit != null and bet_edit.has_focus()) and not (chat_input != null and chat_input.has_focus()) \
		and not (tips_panel != null and tips_panel.visible) and (end_panel == null or not end_panel.visible)
	var hide: bool = HudLayout.cursor_should_hide(_idle_s, playing)
	if DisplayServer.get_name() == "headless":
		_cursor_hidden = hide
		return
	if hide:
		if Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
			Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
			_cursor_hidden = true
	elif _cursor_hidden:
		if Input.mouse_mode == Input.MOUSE_MODE_HIDDEN:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_cursor_hidden = false

var _fit_t := 0.0
var _fit_stand := ""
var _fit_wait := 0.0
var _fit_done := false
var _place_t := 0.0
var _hidden_own_cards: Array = []

## R2-003: de potbalk hoort nooit over het hoofd van de dealer. Zit dat (bij delen of innen, voorovergebogen) onder
## de balk, dan schuift de balk binnen het veilige vlak naar de dichtstbijzijnde vrije plek.
func _place_pot() -> void:
	if true:
		return      # de potregel zit tegenwoordig vast in het boardpaneel
	if pot_panel == null or safe == null or not pot_panel.visible:
		return
	var sz: Vector2 = pot_panel.get_combined_minimum_size()
	var obstacles: Array = []
	for n in get_tree().get_nodes_in_group("plate_avoid"):
		var c := n as Control
		if c == null or c == pot_panel or not c.is_visible_in_tree() or c.size.x < 2.0:
			continue
		var gr := c.get_global_rect()
		var s := maxf(safe.scale.x, 0.01)
		obstacles.append(Rect2((gr.position - safe.position) / s, gr.size / s))
	var hr := _dealer_head_rect()
	if hr.size.x > 0.0:
		obstacles.append(hr)
	var y := HudLayout.ZONE_TOP
	var want := (safe.size.x - sz.x) * 0.5
	var bounds := Rect2(HudLayout.ZONE_SIDE, 0.0, maxf(1.0, safe.size.x - HudLayout.ZONE_SIDE * 2.0), safe.size.y)
	pot_panel.size = sz
	pot_panel.position = Vector2(round(HudLayout.clear_x(sz, want, y, obstacles, bounds, 10.0)), y)

## Gezichtsrechthoek van de dealer in virtuele HUD-coördinaten (leeg als hij niet in beeld is).
func _dealer_head_rect() -> Rect2:
	if view == null or view.get("dealer") == null or view.get("camera") == null:
		return Rect2()
	var actor = view.dealer.get("actor")
	if actor == null or not is_instance_valid(actor) or not actor.visible or actor.rig == null:
		return Rect2()
	var hh: Node3D = actor.rig.head_holder
	if hh == null or not hh.is_inside_tree():
		return Rect2()
	var cam: Camera3D = view.camera
	if cam.is_position_behind(hh.global_position):
		return Rect2()
	var s := maxf(safe.scale.x, 0.01)
	var hs: Vector2 = (cam.unproject_position(hh.global_position) - safe.position) / s
	var r: float = hs.distance_to((cam.unproject_position(hh.global_position + cam.global_basis.y * 0.12) - safe.position) / s)
	return Rect2(hs.x - r * 1.25, hs.y - r * 2.0, r * 2.5, r * 3.4)

## R2-002: in het bovenaanzicht ligt het eigen kaartpaneel over je eigen hoofd en bovenlichaam. Het paneel wijkt dan
## zijwaarts (binnen het veilige vlak); in de stoelcamera staat het gewoon gecentreerd onderin.
func _place_me_panel() -> void:
	if me_panel == null or safe == null or not me_panel.visible or view == null or view.get("camera") == null:
		return
	var sz: Vector2 = me_panel.get_combined_minimum_size()
	if sz.x < 10.0:
		return
	var want := (safe.size.x - sz.x) * 0.5
	var x := want
	var over: bool = view.get("overview") == true and not (view.get("cinema") != null and view.cinema.active)
	if over and view.seats.size() > 0:
		var actor = view.seats[0].get("actor")
		if actor != null and is_instance_valid(actor) and actor.visible and actor.rig != null:
			var hh: Node3D = actor.rig.head_holder
			var cam: Camera3D = view.camera
			if hh != null and hh.is_inside_tree() and not cam.is_position_behind(hh.global_position):
				var s := maxf(safe.scale.x, 0.01)
				var hs: Vector2 = (cam.unproject_position(hh.global_position) - safe.position) / s
				var r: float = hs.distance_to((cam.unproject_position(hh.global_position + cam.global_basis.y * 0.12) - safe.position) / s)
				# kop + schouders: ruim om het hoofd heen
				var body := Rect2(hs.x - r * 1.9, hs.y - r * 2.0, r * 3.8, r * 4.6)
				var y: float = me_panel.position.y
				var bounds := Rect2(HudLayout.ZONE_SIDE, 0.0, maxf(1.0, safe.size.x - HudLayout.ZONE_SIDE * 2.0), safe.size.y)
				x = HudLayout.clear_x(sz, want, y, [body], bounds, 14.0)
	if absf(me_panel.position.x - x) > 0.5:
		me_panel.position.x = round(x)

## R2-007: de verdwaalde kaart naast de tegel kwam van de opgetilde 3D-kaart achter het 2D-paneel. Golf A tilt de
## eigen kaarten nog alleen in stand 2 ("On the felt"), waar het HUD-paneel uit staat (`card_preview` uit); in stand 1
## liggen ze open en plat op het vilt. Er steekt dus geen losse kaart meer naast het paneel uit; de kaarten blijven
## zichtbaar (de reveal-test eist dat de handhint pas verschijnt als de eigen kaarten er liggen).
func _update_own_3d_cards() -> void:
	_restore_own_cards()

func _restore_own_cards() -> void:
	for c in _hidden_own_cards:
		if not is_instance_valid(c):
			continue
		var n3 := c as Node3D
		if n3 != null:
			n3.visible = true
	_hidden_own_cards.clear()

## R2-016: onthoud de rustige tafelstand per camera. Wisselt de speler tussen stoel- en bovenaanzicht, dan komt in de
## nieuwe stand de stand terug die daarbij hoorde (standaard: log dicht, reacties één knop; kaarten klein).
func _remember_cam_state() -> void:
	if view == null:
		return
	var over: bool = view.get("overview") == true
	if over == _cam_was_over:
		return
	var old_key: String = "over" if _cam_was_over else "seat"
	_log_by_cam[old_key] = _log_expanded
	_cam_was_over = over
	var new_key: String = "over" if over else "seat"
	_log_expanded = bool(_log_by_cam.get(new_key, false))
	_apply_log_state()

## Het kaartpaneel dekt het bord nooit af: het paneel heeft een vaste hoogte (de draw-regel heeft altijd ruimte), en
## staat het bord toch lager dan de bovenkant van het paneel (nabije camera, weinig bots), dan wordt het paneel kleiner
## (vanaf de onderrand) tot het eronder past. Liever een klein paneel dan een afgedekt bord.
## R2-006: we meten tegen het VOLLE bord (alle vijf gereserveerde kaartrechthoeken), niet alleen de kaarten die nu
## open liggen. Zo verandert het eigen kaartpaneel niet van formaat wanneer de flop, turn of river verschijnt.
func _fit_me_panel(_dt: float) -> void:
	return      # PKR-HUD: geen eigen kaartpaneel meer dat voor de bordkaarten moet wijken

func _fit_me_panel_legacy(dt: float) -> void:
	if view == null or view.get("board_cards") == null or view.get("camera") == null:
		return
	# R2-006: één compacte maat per camerastand, gemeten op een vol bord. Niet elke 0,12 s opnieuw (en dus ook niet
	# veranderen als de flop verschijnt of de camera even meedraait met de beurt); pas bij een echte standwissel.
	var key: String = ("over" if view.get("overview") == true else ("close" if view.has_method("close_up") and view.close_up() else "seat")) + "|" + str(get_viewport().get_visible_rect().size)
	if key != _fit_stand:
		_fit_stand = key
		_fit_wait = 0.55
		_fit_done = false
		return
	if _fit_done:
		return
	if _fit_wait > 0.0:
		_fit_wait -= dt
		if _fit_wait > 0.0:
			return
	_fit_done = true
	var cam: Camera3D = view.camera
	var board_bottom := 0.0
	var reserved := _reserved_board_bottom(cam)
	if reserved > 0.0:
		board_bottom = reserved
	else:
		for c in view.board_cards:
			var n3 := c as Node3D
			if n3 == null or not n3.visible or not n3.is_inside_tree() or cam.is_position_behind(n3.global_position):
				continue
			# de echte onderrand: de vier hoeken van de kaart op het vilt (niet een schatting vanaf het hart), ook als hij
			# schuin ligt of groter is geschaald voor weinig spelers
			var gt := n3.global_transform
			# de schaal van de kaart zit al in global_transform; de halve maat is de vaste kaartmaat (63 x 88 mm)
			for dx in [-0.0315, 0.0315]:
				for dz in [-0.044, 0.044]:
					var sp := cam.unproject_position(gt * Vector3(dx, 0.0, dz))
					board_bottom = maxf(board_bottom, sp.y)
	me_panel.pivot_offset = Vector2(me_panel.size.x * 0.5, me_panel.size.y)
	var f := get_tree().root.get_final_transform()
	var k := f.get_scale().y
	var end_phys := (f * Vector2(0.0, me_panel.get_global_rect().end.y)).y
	var s := panel_fit_scale(board_bottom * k, end_phys, me_panel.size.y * k)
	me_panel.scale = Vector2(s, s)

## Onderrand van het gereserveerde bord (alle vijf kaarten, volle bordmaat) in schermpixels; 0 als niet te projecteren.
func _reserved_board_bottom(cam: Camera3D) -> float:
	if not view.has_method("_board_dest") or view.has_method("_board_scale") == false:
		return 0.0
	var sc: float = float(view._board_scale())
	if sc <= 0.0:
		return 0.0
	var bottom := 0.0
	for idx in 5:
		var p: Vector3 = view._board_dest(idx)
		for dx in [-0.0315, 0.0315]:
			for dz in [-0.044, 0.044]:
				var w: Vector3 = view.ship.to_global(p + Vector3(dx * sc, 0.0, dz * sc))
				if cam.is_position_behind(w):
					return 0.0
				bottom = maxf(bottom, cam.unproject_position(w).y)
	return bottom

## Schaal voor het kaartpaneel (1 = vol): vanaf de onderrand omhoog tot 10 px onder de bordkaarten.
## Alle maten in dezelfde eenheid (logische of fysieke pixels): bordonderkant, paneelonderkant en paneelhoogte.
static func panel_fit_scale(board_bottom: float, end_y: float, panel_h: float) -> float:
	if board_bottom <= 0.0 or panel_h <= 1.0:
		return 1.0
	return clampf((end_y - (board_bottom + 10.0)) / panel_h, 0.58, 1.0)

func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	if not root.visible:
		return      # aankomst of filmisch shot: elke toets slaat dat alleen over (Cinematic, Arrival), je speelt of opent niets onzichtbaars
	if (bet_edit != null and bet_edit.has_focus()) or (chat_input != null and chat_input.has_focus()):
		return      # aan het typen: geen sneltoetsen (en dus nooit per ongeluk een inzet of reactie)
	if flow.is_open():
		# menu open: alleen Esc (een stap terug naar het spel); de rest van de sneltoetsen doet niets
		if event.keycode == KEY_ESCAPE:
			_apply_menu(flow.escape(_session_over()))
			get_viewport().set_input_as_handled()
		return
	if tips_panel != null and tips_panel.visible and event.keycode in [KEY_ESCAPE, KEY_ENTER, KEY_SPACE]:
		_hide_tips()
		get_viewport().set_input_as_handled()
		return
	match event.keycode:
		# C-05 / CLD-007 toetsenmatrix: F fold, C check/call, R raise, Space/P peek, 1-5 snelknoppen (emote-groepen),
		# Tab volgende camera, Enter chatfocus; K blijft check-alias, A all-in, N doorspoelen, E/G emotelijst.
		KEY_TAB: _cycle_camera()
		KEY_P, KEY_SPACE: _request_peek()
		KEY_C: if _human_turn and not btn_call.disabled: _press(btn_call, _on_call)
		KEY_ENTER: _focus_chat()
		KEY_ESCAPE:
			# D89: Escape sluit elk HUD-paneel (emotelijst, terugblik, tips, uitgeklapt log) voor het menu.
			if emote_panel != null and emote_panel.visible:
				emote_panel.visible = false
			elif recap_open():
				close_recap()
			elif tips_panel != null and tips_panel.visible:
				_hide_tips()
			elif _log_expanded:
				_log_expanded = false
				_apply_log_state()
			else:
				_apply_menu(flow.escape(_session_over()))
		KEY_F: if _human_turn and not btn_fold.disabled: _press(btn_fold, _on_fold)
		KEY_K: if _human_turn and not btn_call.disabled: _press(btn_call, _on_call)
		KEY_N: if ff_panel.visible and btn_skip.visible: _press(btn_skip, _on_skip)
		KEY_R:
			if _human_turn:
				if not btn_raise.disabled:
					_press(btn_raise, _on_raise)
			elif not _hand_on and _recap_can_open():
				# tussen handen / na afloop (review VT-140): terugblik openen of sluiten
				_toggle_recap()
		KEY_A: if _human_turn and not btn_allin.disabled: _press(btn_allin, _on_allin)
		KEY_LEFT, KEY_DOWN: if action_panel != null and action_panel.visible: _step_bet(-1)
		KEY_RIGHT, KEY_UP: if action_panel != null and action_panel.visible: _step_bet(1)
		KEY_L: _toggle_log()
		KEY_V: _cycle_posture()
		KEY_1, KEY_2, KEY_3, KEY_4, KEY_5:
			# 1-5 = de vijf ronde snelknoppen: open (of wissel naar) de bijbehorende emotegroep.
			if emote_panel != null and emote_panel.key(event.keycode):
				_place_emote_wheel()
			elif emote_panel != null:
				emote_panel.open_group_index(event.keycode - KEY_1)
				_place_emote_wheel()
		KEY_6, KEY_7, KEY_8:
			# snelreacties altijd met één toets (review VT-136); nooit een inzet bevestigen
			_quick_emote(event.keycode - KEY_6)
		KEY_9:
			_quick_emote(3)
		KEY_0:
			_quick_emote(4)
		KEY_G, KEY_E:
			emote_panel.key(event.keycode)
			_place_emote_wheel()
		_: return
	get_viewport().set_input_as_handled()

func _focus_chat() -> void:
	if chat_input != null and chat_input.visible:
		chat_input.grab_focus()

## Sneltoets: dezelfde klik-animatie en hetzelfde geluid als met de muis.
func _press(b: Button, cb: Callable) -> void:
	if _locked():
		return
	b.pivot_offset = b.size * 0.5
	var t := b.create_tween()
	t.tween_property(b, "scale", Vector2(0.95, 0.95), 0.05)
	t.tween_property(b, "scale", Vector2.ONE, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var Audio = load("res://game/audio.gd")
	Audio.play("ui_click", -9.0, 0.03)
	cb.call()

## Aan de beurt: de eigen actierij binnen de actiebalk; anders weg (dan hangen er ook geen tooltips boven de knoppen).
## De actiebalk zelf blijft staan zolang de voor-keuze (andere speler aan de beurt) zichtbaar is (A22).
## R2-019: een klik telt alleen als de muis op deze knop is ingedrukt in de huidige paneelstand (geen click-through
## van Call naar een volgende Check, geen loslaten van een oude druk).
func _guarded_action(b: Button, cb: Callable) -> void:
	if b != _down_btn or _down_serial != _action_serial:
		return
	if _locked():
		return
	_down_btn = null
	cb.call()

func _set_buttons_enabled(on: bool) -> void:
	if action_box.visible != on:
		_action_serial += 1
		_down_btn = null
		if not on:
			_arm_guard()      # het paneel onder de muis wisselt; na het verschijnen van een nieuw paneel geldt een nieuwe druk
	for b in [btn_fold, btn_call, btn_raise, btn_allin, slider] + presets:
		if b is Button:
			b.disabled = not on
		elif b is Slider:
			b.editable = on
	if not on:
		_concept_live = false
		_update_concept()
	action_box.visible = on
	if not on:
		me_ring.stop()
	_refresh_pre()

## Conceptstapel naast de schuif (review VT-134): toont de fiches van het gekozen bedrag zolang de keuze vrij staat;
## zonodig weer leeg. Muteert nooit de stapel of de inzet.
func _update_concept() -> void:
	if concept_chips == null:
		return
	var show: bool = _human_turn and _concept_live and action_panel.visible and not _lg.is_empty() and _lg.get("can_raise", false) and _bet_to > 0
	concept_chips.set_value(_bet_to if show else 0)

## Staat er nu een conceptfichereeks in het actiepaneel? (voor tests en toegankelijkheid)
func concept_visible() -> bool:
	return concept_chips != null and concept_chips.amount > 0

# ------------------------------------------------------------------ nooit voorlopen op de tafel

## Log, pot, handhint en straatnaam volgen wat er op tafel al te zien is (TableView.revealed), niet het moment waarop de
## controller het weet. Het spel zelf wacht hier nergens op: tempo en actieknoppen blijven gelijk.
const FEED_MAX_MS := 5000
var _feed: Array = []            # logregels (en de winst-banner) op volgorde: [te zien? : Callable, doen: Callable, uiterlijk (ms)]
var _gates: Array = []           # voor de eerstvolgende logregels: wanneer is dat op tafel te zien?
var _board_todo: Array = []      # [aantal open kaarten, fase, kaarten]
var _board_all := 0
var _own_shown := false

func _follows() -> bool:
	return view != null and view.has_signal("revealed")

func _drain(all := false) -> void:
	while not _feed.is_empty() and (all or _feed[0][0].call() or Time.get_ticks_msec() > _feed[0][2]):
		_feed.pop_front()[1].call()

func _queue(ready: Callable, fn: Callable) -> void:
	_feed.append([ready, fn, Time.get_ticks_msec() + FEED_MAX_MS])
	_drain()

func _on_revealed() -> void:
	if _hand_on:
		_update_pot()
	_show_own()
	# R2-032: zodra de eerste kaart van een nieuwe straat open ligt maar de straat nog niet compleet is, zegt de kop
	# wat er gebeurt ("Dealing flop") in plaats van de vorige straat.
	if _follows() and not _board_todo.is_empty() and view.board_open > _board.size() and view.board_open < _board_todo[0][0]:
		var need: int = int(_board_todo[0][0])
		var st_idx: int = 1 if need <= 3 else (2 if need == 4 else 3)
		street_label.text = HudLayout.street_text(st_idx, view.board_open, false)
	while not _board_todo.is_empty() and (not _follows() or view.board_open >= _board_todo[0][0]):
		var b: Array = _board_todo.pop_front()
		street_label.text = ["", tr("PREFLOP"), tr("FLOP"), tr("TURN"), tr("RIVER")][clampi(b[1], 0, 4)]
		_board.append_array(b[2])
		_refresh_board()
		_update_hint()
	_drain()

## Eigen kaarten en handhint: zodra de dealer ze heeft neergelegd.
func _show_own() -> void:
	if _own_shown or (_follows() and view.own_dealt < _hole.size()):
		return
	_own_shown = true
	_reveal_ui()
	_set_preview(_hole)
	_update_hint()
	_refresh_pre()

## A33: de HUD verschijnt pas na de eerste gedeelde kaarten, gefaseerd (pot, iconen, log, kaarten, hoek).
func _reveal_ui() -> void:
	if _ui_revealed:
		return
	_ui_revealed = true
	_reveal_token += 1
	if landing_panel != null:
		landing_panel.visible = false
	safe.visible = true
	safe.modulate.a = 1.0
	var i := 0
	for n in _reveal_nodes:
		if n == null or not is_instance_valid(n):
			continue
		var c := n as CanvasItem
		if c == null or not c.visible:
			i += 1
			continue
		var rest: float = float(c.get_meta("rest_a", 1.0))
		c.modulate.a = 0.0
		var delay: float = 0.04 + 0.055 * float(i)
		var tw := create_tween()
		tw.tween_interval(delay)
		tw.tween_property(c, "modulate:a", rest, 0.26).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		i += 1
	_refresh_pre()

func _update_pot() -> void:
	pot_label.text = ChipStack.format_amount(view.shown_pot() if _follows() else ctrl.pot_display_total())
	stack_label.text = ChipStack.format_amount(_my_stack())
	_update_me_status(_my_bet())
	_refresh_board()
	_refresh_players()
	if landing_panel != null and landing_panel.visible:
		_refresh_landing()

## Eigen positie (D / SB / BB) en de inzetregel van het eigen paneel (review VT-020/021):
##   blind  -> "BLIND 10" (niet "BET 10")
##   bet    -> "BET 25"
##   fold   -> "FOLDED" (+ "10 in" zolang de ingelegde fiches nog op het vilt liggen)
func _update_me_status(mine: int) -> void:
	if my_pos_badge != null:
		var pos := _my_position()
		my_pos_badge.visible = pos != "" and _hand_on
		if pos != "":
			my_pos_label.text = pos
	if my_bet_cap == null:
		return
	if _folded:
		my_bet_cap.visible = true
		my_bet_cap.text = tr("FOLDED")
		my_bet_cap.add_theme_color_override("font_color", Color(UiTheme.GOLD_DIM, 0.95))
		my_bet_label.visible = mine > 0
		my_bet_label.text = (tr("%s in") % ChipStack.format_amount(mine)) if mine > 0 else ""
		my_bet_label.add_theme_color_override("font_color", Color(UiTheme.CREAM, 0.65))
	else:
		my_bet_cap.visible = mine > 0
		my_bet_label.visible = mine > 0
		my_bet_cap.text = tr("BLIND") if _my_bet_is_blind else tr("BET")
		my_bet_cap.add_theme_color_override("font_color", UiTheme.GOLD_DIM)
		my_bet_label.text = ChipStack.format_amount(mine)
		my_bet_label.add_theme_color_override("font_color", UiTheme.GOLD_BRIGHT)

func _my_position() -> String:
	if ctrl == null or ctrl.hand == null:
		return ""
	var h = ctrl.hand
	var s: int = ctrl.human_seat
	if s < 0 or s >= h.seats.size() or not h.seats[s].in_hand:
		return ""
	var sb: int = int(h.sb_seat) if "sb_seat" in h else -1
	var bb: int = int(h.bb_seat) if "bb_seat" in h else -1
	if s == h.button:
		return "D/SB" if sb == s else "D"
	if s == sb:
		return "SB"
	if s == bb:
		return "BB"
	return ""

var _told_out := false
func _on_hand_started(hand) -> void:
	street_label.text = tr("PREFLOP")
	turn_cap.clear()
	turn_label.text = ""
	_shown = {}
	_board = []
	_board_all = 0
	_board_todo.clear()
	_gates.clear()
	_own_shown = false
	_peeking = false
	if peek_active:
		_end_peek()
	_reset_player_status(hand)
	_refresh_board()
	_refresh_info()
	_refresh_players()
	# A33: pas na de eerste gedeelde kaarten zichtbaar (via _show_own); valt de deal stil, dan na 1,2 s alsnog.
	if not _ui_revealed:
		Later.run(self, 1.2, func():
			if _hand_on and not _ui_revealed:
				_reveal_ui())
	_peek_token += 1
	_concept_live = false
	if concept_chips != null:
		concept_chips.set_value(0)
	close_recap()
	preview.visible = false
	_hand_on = true
	pot_panel.visible = true
	pot_panel.modulate.a = 1.0
	board_panel.visible = true
	board_panel.modulate.a = 1.0
	# R2-090: compacte status al bij de landing zichtbaar; de gefaseerde _reveal_ui haalt hem weg bij de eigen kaarten.
	if not _ui_revealed and landing_panel != null:
		landing_panel.visible = true
		_refresh_landing()
	if turn_badge != null:
		turn_badge.visible = false
	fade_banner()
	_folded = false
	_my_bet_is_blind = false
	_clear_reply()
	pre.new_hand()
	var hs = hand.seats[ctrl.human_seat] if hand != null and hand.seats.size() > ctrl.human_seat else null
	_me_in = hs != null and hs.in_hand and ctrl.human_controlled
	_my_bet_is_blind = _my_position() in ["SB", "BB", "D/SB"]
	_update_log_ctx()
	# R2-014: de kop van de nieuwe hand begint met de nieuwe button (en blinds in de context), nooit met de uitslag van
	# de vorige hand. De vorige uitslag staat in de geschiedenis en de (ingeklapte) terugblik.
	_last_raw = ""
	if last_action != null:
		var btn_name: String = ctrl.seat_name(ctrl.hand.button) if ctrl.hand != null and ctrl.hand.seats.size() > ctrl.hand.button else ""
		last_action.text = log_bbcode(tr("--- Hand %d, button: %s ---") % [int(ctrl.hands_played if ctrl.get("hands_played") != null else 0), btn_name], "header")
		last_action.visible = not _log_expanded and last_action.text != ""
	_update_compact_log()
	_apply_social()
	_call_limit = -1
	_show_allin_confirm(false)
	if hs != null and not hs.in_hand and hs.stack == 0 and ctrl.get("is_network") == true and not _told_out:
		_told_out = true
		_show_note(tr("You are out of chips. Keep watching, or leave the table from the menu."), 8.0)
	_preview_key = ""
	_hole = hs.hole.duplicate() if hs != null and hs.in_hand else []
	_demo_pre()
	_update_pot()
	for c in _preview_cards:
		c.modulate = Color.WHITE
	_update_hint()
	_show_own()
	if hs != null and hs.in_hand and hs.folded:
		mark_folded()                  # terug aan een LAN-tafel in een hand die je al had weggelegd
	elif hs != null and hs.all_in:
		_me_in = false
	_refresh_pre()
	_refresh_ff()

## Testmodus (--hud-demo): preflop vanzelf "Call any", zodat screenshots een hand met eigen kaarten op de flop tonen.
func _demo_pre() -> void:
	if Session.hud_demo and Session.turn_time <= 0.0 and _board.is_empty() and _me_in:
		pre.mode = PreAction.CALL_ANY

const FOLD_DIM := Color(0.42, 0.42, 0.42, 0.55)

## Eigen fold, op welke manier ook (knop, sneltoets, voor-actie of "Time is up"): kaarten duidelijk gedimd, geen
## handnaam of trekkans meer (ook niet als er daarna nog bordkaarten komen).
func mark_folded() -> void:
	_folded = true
	_me_in = false
	_concept_live = false
	_update_concept()
	_set_preview(_hole)
	_update_pot()
	_refresh_pre()
	_refresh_ff()
	if emote_panel != null and emote_panel.visible:
		emote_panel.close()

func is_folded() -> bool:
	return _folded

## Statussen voor de spelerslijst bij een nieuwe hand: blinds (SB/BB), sat-out en vouwen.
func _reset_player_status(hand) -> void:
	player_status = {}
	if ctrl == null or hand == null:
		return
	var sb_seat: int = int(hand.get("sb_seat")) if "sb_seat" in hand else -1
	var bb_seat: int = int(hand.get("bb_seat")) if "bb_seat" in hand else -1
	for i in hand.seats.size():
		var hs = hand.seats[i]
		if not hs.in_hand:
			player_status[i] = {"text": "SAT OUT" if hs.stack <= 0 or hs.folded == false else "FOLD", "kind": "out"}
		elif hs.folded:
			player_status[i] = {"text": "FOLD", "kind": "fold"}
		elif hs.all_in:
			player_status[i] = {"text": "ALL-IN", "kind": "allin"}
		elif i == sb_seat:
			player_status[i] = {"text": "SB", "kind": "post_sb"}
		elif i == bb_seat:
			player_status[i] = {"text": "BB", "kind": "post_bb"}

## Wacht een stoel nog op fiches die naar zijn inzetplek moeten (of in de hand zitten)? Het log en het actielabel
## wachten daarop, zodat tekst en bedragen bij dezelfde stand horen (R2-030/R2-031).
func _seat_pending_bet(seat: int) -> bool:
	if view == null or seat < 0 or seat >= view.seats.size():
		return false
	return int(view.seats[seat].get("wait", {}).get("stack", 0)) > 0

func _gate_wait(seat: int) -> bool:
	return not _seat_pending_bet(seat)

func _gate_act(seat: int, id: int) -> bool:
	return id < 0 or view.act_seen(seat, id)

func _gate_board(n: int) -> bool:
	return view.board_open >= n

func _on_action(seat: int, entry: Dictionary) -> void:
	_update_pot()
	var t_kind: String = str(entry.get("t", ""))
	var st_txt := ""
	match t_kind:
		"check": st_txt = "CHECK"
		"call": st_txt = "CALL"
		"fold": st_txt = "FOLD"
		"bet", "raise": st_txt = "RAISE"
		"allin": st_txt = "ALL-IN"
		"post_sb": st_txt = "SB"
		"post_bb": st_txt = "BB"
	if st_txt != "":
		player_status[seat] = {"text": st_txt, "kind": t_kind}
		_refresh_players()
	if _follows():
		var id: int = view.last_act_id(seat)
		var kind: String = str(entry.get("t", ""))
		# R2-031: de geschiedenis schrijft mee met de stackwijziging (fiches van de stapel), niet met het einde van de
		# armbeweging. Voor een inzet wachten we tot de fiches van de stapel zijn; voor de rest op het actiemoment.
		if int(entry.get("amount", 0)) > 0 or kind.begins_with("post_"):
			_gates.append(_gate_wait.bind(seat))
		else:
			_gates.append(_gate_act.bind(seat, id))
	if seat == ctrl.human_seat:
		var t: String = entry.get("t", "")
		if t.begins_with("post_"):
			_my_bet_is_blind = true
		elif t in ["call", "bet", "raise", "allin", "check", "fold"]:
			_my_bet_is_blind = false
		if t == "fold" or t == "allin" or ctrl.disp_stack[seat] == 0:
			_me_in = false
			pre.new_hand()
			_call_limit = -1
			if t == "fold":
				mark_folded()
	else:
		var tc_now := _display_to_call()
		var changed: bool = pre.on_bet_changed(tc_now)
		# R2-021: "Call up to X" is een begrensde belofte. Verhoogt iemand boven X, dan vervalt de keuze en vragen we
		# opnieuw; een werkelijk onbeperkte keuze heeft eigen taal ("Fold to any bet (rest of hand)").
		if pre.mode == PreAction.CALL_ANY and PreAction.is_real_bet(entry.get("t", "")) and _call_limit >= 0 and tc_now > _call_limit:
			pre.mode = PreAction.NONE
			_call_limit = -1
			_show_note(tr("Call up to %s was cleared because someone raised.") % ChipStack.format_amount(tc_now))
		elif changed and PreAction.is_real_bet(entry.get("t", "")):
			_show_note(tr("Check was cleared because someone bet."))
	_refresh_pre()

func _on_board(phase: int, cards: Array) -> void:
	var fresh: Array = []
	for c in cards:
		if c >= 0 and not _board.has(c):
			fresh.append(c)
	_board_all += fresh.size()
	var n := _board_all
	_board_todo.append([n, phase, fresh])
	if _follows():
		_gates.append(_gate_board.bind(n))
	_on_revealed()
	_update_pot()
	_refresh_pre()

func _on_showdown(hands: Dictionary) -> void:
	_shown = hands
	_concept_live = false
	_update_concept()
	_refresh_pre()
	turn_cap.clear()
	turn_label.text = ""
	if turn_badge != null:
		turn_badge.visible = false
	_gates = []
	if _follows():
		for i in hands:
			_gates.append(func(): return view.hand_seen(i))

## Controller-klok: resterende tijd van de eigen beurt (basis + tijdbank) voor HUD/tests.
func _on_turn_clock_tick(seat: int, remaining: float, bank: float) -> void:
	if seat == ctrl.human_seat:
		turn_clock_left = remaining
		turn_clock_bank_left = bank

## Away/SAT OUT gewijzigd (HUD-optie of automatisch na twee time-outs): knop en spelerslijst volgen.
func _on_away_changed(seat: int, away: bool) -> void:
	if ctrl == null or seat != ctrl.human_seat or not ctrl.human_controlled:
		return
	options_state["away"] = away
	if option_buttons.has("away"):
		PkrWidgets.set_option(option_buttons.get("away"), away)
	_refresh_players()

func _on_turn_started(seat: int, is_human: bool, seconds: float) -> void:
	turn_cap.started(seat, is_human)
	_update_turn_label()
	_refresh_players()
	if not is_human:
		_human_turn = false
		if turn_badge != null:
			turn_badge.visible = false
		_set_buttons_enabled(false)
		return
	_human_turn = true
	_reveal_ui()
	_maybe_show_tips()
	emote_panel.close()
	# R2-008: één primaire beurtfocus. De actiebalk met de beslisknoppen is die focus; het bovenste vak noemt
	# pot, fase en "Your turn". De extra YOUR TURN-pil boven de kaarten en de tweede gouden ring eromheen vervallen.
	if turn_badge != null:
		turn_badge.visible = false
	_lg = ctrl.hand.legal_actions(seat)
	var my_stack: int = ctrl.hand.seats[seat].stack
	# R2-021: de begrensde "Call up to X" geldt alleen tot X; een latere raise vraagt opnieuw om een keuze.
	if pre.mode == PreAction.CALL_ANY and _call_limit >= 0 and not _lg.get("can_check", false) and int(_lg.get("to_call", 0)) > _call_limit:
		pre.mode = PreAction.NONE
		_show_note(tr("Call up to %s was cleared because someone raised.") % ChipStack.format_amount(_call_limit))
	var auto := pre.decide(_lg, my_stack)
	if auto.is_empty() and PreAction.needs_confirm(pre.mode, _lg, my_stack):
		# Call any zou alles kosten: niet stilletjes meecallen, maar één keer bevestigen met de gewone Call-knop
		_show_note(tr("Call any was paused: calling takes all your chips (%s). Press Call to confirm.") % ChipStack.format_amount(my_stack))
	if auto.is_empty():
		auto = PreAction.demo_auto(_lg, _board_all, Session.hud_demo and Session.turn_time <= 0.0, Session.shot_turn)
	if not auto.is_empty():
		# voor-actie: kort tonen, dan de normale actie versturen (lokaal en LAN gelijk)
		if pre_panel != null:
			pre_panel.visible = false
		_refresh_pre()
		Later.run(self, PRE_DELAY, func():
			if not _human_turn:
				return
			ctrl.submit_human(auto)
			if _human_turn:
				_enable_turn(seat))
		return
	_enable_turn(seat)

func _shown_pot_value() -> int:
	return view.shown_pot() if _follows() and view.has_method("shown_pot") else ctrl.pot_display_total()

func _enable_turn(_seat: int) -> void:
	_set_buttons_enabled(true)
	btn_fold.disabled = false
	var cp := HudText.call_parts(_lg)
	_set_money(btn_fold, tr("Fold"), "")
	_set_money(btn_call, cp[0], cp[1])
	btn_call.disabled = not (_lg["can_check"] or _lg["can_call"])
	# R2-017/R2-018: de uitleg van Call staat in de vaste uitlegregel boven de knoppen (met de potbalkwaarden),
	# niet in een muisvolgende tooltip die Raise afdekt.
	btn_call.set_meta("help", tr("Check, or call the current bet (C or K)"))
	var can_raise: bool = _lg["can_raise"] and _lg["max_raise_to"] > ctrl.hand.current_bet
	btn_raise.disabled = not can_raise
	btn_raise.visible = can_raise
	btn_more.visible = _lg["can_raise"] or _lg["can_call"]
	btn_more.disabled = not (_lg["can_raise"] or _lg["can_call"])
	_show_allin_confirm(false)
	btn_allin.disabled = not (_lg["can_raise"] or _lg["can_call"])
	btn_allin.text = "%s %s" % [tr("Confirm all-in"), ChipStack.format_amount(_lg["max_raise_to"])]
	slider.editable = can_raise
	slider.get_parent().visible = can_raise
	for b in presets:
		b.disabled = not can_raise
	_apply_presets(ctrl.hand != null and ctrl.hand.board.is_empty())
	_bet_lo = int(_lg["min_raise_to"])
	_bet_hi = maxi(int(_lg["max_raise_to"]), _bet_lo)
	if not presets.is_empty() and presets[0].visible:
		presets[0].text = ChipStack.format_amount(_bet_lo)
	# R2-024: de uiteinden van de schuif zeggen waar de kleinste verhoging begint en waar je maximum ligt.
	if slider_min_lbl != null:
		slider_min_lbl.text = ChipStack.format_amount(_bet_lo)
		slider_max_lbl.text = ChipStack.format_amount(_bet_hi)
	slider.min_value = 0
	slider.max_value = BetSlider.RESOLUTION
	bet_edit.editable = can_raise
	_concept_live = false     # R2-025: geen tweede indicator naast de schuif meer
	_set_amount(BetSlider.start_amount(_bet_lo, _bet_hi, ctrl.hand.current_bet, ctrl.hand.pot_total(), int(_lg["call_amount"]), ctrl.big_blind))

func _update_turn_label() -> void:
	turn_label.text = turn_cap.text(func(s: int): return ctrl.seat_name(s))
	# jouw beurt: licht goud, anders rustig crème
	turn_label.add_theme_color_override("font_color", UiTheme.GOLD_BRIGHT if turn_cap.human else Color(UiTheme.CREAM, 0.88))

func _on_turn_ended(seat: int) -> void:
	turn_cap.ended(seat)      # wie gehandeld heeft staat niet langer als "aan de beurt"
	_update_turn_label()
	if seat == ctrl.human_seat:
		_human_turn = false
		if turn_badge != null:
			turn_badge.visible = false
		pre.after_turn()
		_call_limit = -1
		_show_allin_confirm(false)
		_demo_pre()      # testmodus: preflop ook na een raise weer "Call any", anders foldt de demo op tijd
		_set_buttons_enabled(false)

func _update_amount_label() -> void:
	if _human_turn and not _lg.is_empty():
		var p := HudText.raise_parts(_lg["kind"], _bet_to, _lg["max_raise_to"])
		if _bet_to >= _bet_hi:
			# R2-023: de Raise-knop belooft geen stille all-in meer; die gaat via de aparte bevestigingsstap.
			p = [tr("Bet") if _lg["kind"] == "bet" else tr("Raise to"), ChipStack.format_amount(_bet_to)]
		_set_money(btn_raise, p[0], p[1])
	_refresh_action_help()

## R2-017/R2-018/R2-024: de vaste uitlegregel boven de actieknoppen. Standaard de calluitleg met de potbalkwaarden
## en het gekozen bedrag met de meerkosten; wijst de muis een knop aan, dan die knop zijn uitleg.
func _refresh_action_help() -> void:
	if action_help == null:
		return
	if _help_hover != "":
		action_help.text = _help_hover
		return
	if not _human_turn or _lg.is_empty():
		action_help.text = ""
		return
	var fmt := Callable(ChipStack, "format_amount")
	var parts: Array = []
	if not _lg.get("can_check", false) and _lg.get("can_call", false):
		parts.append(HudLayout.call_explain(int(_lg.get("call_amount", 0)), _shown_pot_value(), fmt))
	elif _lg.get("can_check", false):
		parts.append(tr("Check"))
	if _lg.get("can_raise", false) and _lg["max_raise_to"] > _lg.get("min_raise_to", 0):
		parts.append(HudLayout.bet_summary(_bet_to, _my_bet(), fmt))
	action_help.text = "  ·  ".join(parts)

## Het gekozen bedrag instellen (begrensd): schuif, invoerveld en Raise-knop volgen.
func _set_amount(a: int) -> void:
	_bet_to = clampi(a, _bet_lo, maxi(_bet_hi, _bet_lo))
	slider.set_value_no_signal(BetSlider.t_for(_bet_to, _bet_lo, _bet_hi) * BetSlider.RESOLUTION)
	if bet_edit != null and not bet_edit.has_focus():
		bet_edit.text = str(_bet_to)
	_update_amount_label()
	if _human_turn:
		_concept_live = false      # R2-025: geen tweede indicator naast de schuif (conceptfiches vervallen)
	_update_concept()

func _on_slider_moved(v: float) -> void:
	_set_amount(BetSlider.amount_for(v / float(BetSlider.RESOLUTION), _bet_lo, _bet_hi, ctrl.big_blind))

func _on_bet_typed(text: String) -> void:
	var a := BetSlider.parse_text(text, _bet_lo, _bet_hi)
	if a >= 0:
		_set_amount(a)
	bet_edit.text = str(_bet_to)
	bet_edit.release_focus()

## Muiswiel boven het actiepaneel: één big blind per tik.
func _on_action_panel_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton) or not event.pressed or not _human_turn or _bet_hi <= _bet_lo:
		return
	var dir := 0
	if event.button_index == MOUSE_BUTTON_WHEEL_UP:
		dir = 1
	elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		dir = -1
	if dir != 0:
		_set_amount(BetSlider.wheel(_bet_to, dir, ctrl.big_blind, _bet_lo, _bet_hi))
		get_viewport().set_input_as_handled()

func _preset(frac: float) -> void:
	if _lg.is_empty():
		return
	if frac <= -2.0:
		_set_amount(_bet_lo)
		return
	if frac < 0.0:
		_set_amount(_bet_hi)
		return
	# halve pot / pot volgens de pokerregels: huidige inzet + deel van (alles wat ligt + wat je moet bijleggen)
	_set_amount(BetSlider.pot_to(frac, ctrl.hand.current_bet, ctrl.hand.pot_total(), _lg["call_amount"], _bet_lo, _bet_hi))

## Net iets gedaan of van paneel gewisseld (Bet -> voor-acties): een tweede klik of toets kort negeren, zodat een
## dubbelklik nooit "Call any" of een andere knop onder de muis zet.
func _peek_active() -> bool:
	return peek_active

func _locked() -> bool:
	return guard.blocked(Time.get_ticks_msec())

func _arm_guard() -> void:
	guard.arm(Time.get_ticks_msec())

func _on_fold() -> void:
	if _locked():
		return
	_arm_guard()
	_action_serial += 1
	_down_btn = null
	_concept_live = false
	ctrl.submit_human({"action": "fold"})

func _on_call() -> void:
	if _locked():
		return
	_arm_guard()
	_action_serial += 1
	_down_btn = null
	_concept_live = false
	ctrl.submit_human({"action": "check" if _lg.get("can_check", false) else "call"})

func _on_raise() -> void:
	if _locked():
		return
	var to := _bet_to
	if to >= _lg["max_raise_to"]:
		# R2-023: een raise die je hele stack kost is een all-in: die gaat nooit stilletjes mee, maar via de
		# aparte bevestigingsstap met totaal en resterende stack.
		_show_allin_confirm(true)
		return
	_arm_guard()
	_action_serial += 1
	_down_btn = null
	ctrl.submit_human({"action": _lg["kind"], "amount": to})

func _on_allin() -> void:
	if _locked():
		return
	_arm_guard()
	_action_serial += 1
	_down_btn = null
	_concept_live = false
	ctrl.submit_human({"action": "allin"})

func _on_hand_finished(result: Dictionary) -> void:
	if ctrl.human_controlled:
		stats.add(result, ctrl.human_seat)
	_record_hand_history(result)
	if should_muck_losing(ctrl.human_seat, result):
		# ALWAYS MUCK LOSING HANDS: de verliezende hand wordt niet getoond (logregel; controller/view volgen via guard).
		var hn: String = ctrl.seat_name(ctrl.human_seat)
		_add_log(tr("%s mucks the losing hand") % hn, "info")
		if view != null and view.has_method("muck_human_hand"):
			view.muck_human_hand()
	board_panel.visible = false
	_refresh_players()
	_refresh_info()
	# de pot blijft staan tot de volgende hand (wat er gewonnen is), alleen de eigen stack telt bij
	stack_label.text = ChipStack.format_amount(_my_stack())
	turn_cap.clear()
	turn_label.text = ""
	if turn_badge != null:
		turn_badge.visible = false
	# geen actieve pot/straat meer na de afrekening (review VT-008): de uitslag-banner toont het resultaat
	pot_panel.visible = false
	if landing_panel != null:
		landing_panel.visible = false
	street_label.text = ""
	_hand_on = false
	_me_in = false
	_concept_live = false
	_update_concept()
	_clear_reply()
	_refresh_pre()
	_refresh_ff()
	var names: Array = []
	_gates = []
	var won := Winnings.won(result)
	var refunds := Winnings.refunds(result)
	for i in (result.get("payouts", []) as Array).size():
		names.append(ctrl.seat_name(i))
		# een poort per logregel, in de volgorde van de controller: eerst de winst, dan een teruggegeven inzet
		for part in [won[i], refunds[i]]:
			if int(part) > 0 and _follows():
				_gates.append(func(): return view.win_seen(i))
	var bn := HudText.win_banner(result, names, ctrl.human_seat, ctrl.big_blind, view.hand_texts if view != null else {})
	if not bn["show"]:
		return
	# R2-039/R2-040/R2-041: winnaarskaarten op leesgrootte in de uitslag, de handnaam gegroepeerd (paren + kicker),
	# de netto winst op naam van de winnaar en de eigen verandering op één vaste plek.
	var fmt := Callable(ChipStack, "format_amount")
	var wins := Winnings.winners(result)
	var owner := ""
	if wins.size() == 1:
		owner = tr("You") if int(wins[0]) == ctrl.human_seat else str(names[int(wins[0])])
	bn["extra"] = win_extra_own(str(bn["extra"]), owner, result, ctrl.human_seat, ctrl.disp_stack, fmt)
	if str(bn["sub"]).contains(","):
		bn["sub"] = HudLayout.hand_groups(str(bn["sub"]))
	var wh: Array = winner_hands(result, _shown)
	# pas na wat er nog te zien moet zijn (bv. de laatste fold bij versneld doorspelen)
	_queue(func(): return true, func():
		_set_banner_cards(wh)
		show_banner(bn["title"], bn["sub"], bn["secs"], bn["extra"])
		_hold_banner_for_payout(bn["secs"]))

## Handgeschiedenis in het geheugen (alleen deze sessie, geen nieuwe opslag): handnummer, winnaars, pot, handnaam.
func _record_hand_history(result: Dictionary) -> void:
	if ctrl == null:
		return
	var hand_no: int = int(ctrl.hands_played) if ctrl.get("hands_played") != null else _hand_history.size() + 1
	var names := _seat_names()
	var wins := Winnings.winners(result)
	var wn: Array = []
	for w in wins:
		if int(w) < names.size():
			wn.append(str(names[int(w)]))
	var descs: Dictionary = result.get("descriptions", {})
	var hand_name := ""
	for w in wins:
		if str(descs.get(w, "")) != "":
			hand_name = str(descs[w])
			break
	var pot := 0
	for p in result.get("pots", []):
		pot += int(p.get("amount", 0))
	if pot <= 0:
		for v in Winnings.won(result):
			pot += int(v)
		for v in Winnings.refunds(result):
			pot += int(v)
	var mucked: bool = false
	if not _folded:
		mucked = should_muck_losing(ctrl.human_seat, result) or (not bool(result.get("showdown", false)) and not should_show_uncalled(result))
	_hand_history.append({"hand": hand_no, "winners": wn, "pot": pot, "hand_name": hand_name,
		"showdown": bool(result.get("showdown", false)), "mucked": mucked, "human_won": wins.has(ctrl.human_seat)})
	while _hand_history.size() > 40:
		_hand_history.pop_front()

## R2-039: toont de getoonde kaarten van de winnaar(s) in de uitslagbalk, op leesgrootte.
func _set_banner_cards(hands: Array) -> void:
	if banner_cards == null:
		return
	for c in banner_cards.get_children():
		banner_cards.remove_child(c)
		c.queue_free()
	for entry in hands:
		for card in entry[1]:
			var hc = HoleCard.new()
			hc.set_card(int(card))
			hc.scale = Vector2(0.44, 0.44)
			var wrap := Control.new()
			wrap.custom_minimum_size = (HoleCard.CARD_SIZE + Vector2(HoleCard.PAD, HoleCard.PAD) * 2.0) * 0.44
			wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
			wrap.add_child(hc)
			banner_cards.add_child(wrap)
	banner_cards.visible = not hands.is_empty()

func _on_log(text: String) -> void:
	var kind := HudText.classify(text)
	if kind == "header":
		_drain(true)          # nieuwe hand: alles van de vorige staat er
		_update_log_ctx()
		return                # A14: de handkop staat al in log_ctx; niet dubbel in het log
	elif kind == "info":
		# R2-012: eenmalige uitleg en meldingen staan in de aparte notitie, niet tussen de handgebeurtenissen in het log.
		_show_note(text.trim_prefix("! "), 4.0)
		return
	elif LAST_KINDS.has(kind) or kind in ["returned", "win", "blind"]:
		# winst/teruggave ook pas na het bijbehorende tafelmoment (A35: één bron, niet voorlopen op de fiches);
		# blinds hebben sinds R2-034/R2-031 ook een poort (fiches van de stapel/beide blinds geboekt)
		_queue(_gates.pop_front() if not _gates.is_empty() else func(): return true, func(): _add_log(text))
		return
	_add_log(text)

## Vaste handcontext in de logkop: handnummer, blinds en button (review VT-027).
func _update_log_ctx() -> void:
	if log_ctx == null or ctrl == null:
		return
	var parts: Array = []
	var hand_no: int = int(ctrl.hands_played) if ctrl.get("hands_played") != null else 0
	if hand_no > 0:
		parts.append(tr("HAND %d") % hand_no)
	var bb: int = int(ctrl.big_blind) if ctrl.get("big_blind") != null else 0
	var sb: int = int(ctrl.small_blind) if ctrl.get("small_blind") != null else 0
	if bb > 0:
		parts.append(tr("BLINDS %d/%d") % [sb, bb])
	if ctrl.hand != null and ctrl.hand.seats.size() > ctrl.hand.button:
		parts.append(tr("BUTTON: %s") % ctrl.seat_name(ctrl.hand.button).to_upper())
	log_ctx.text = "  ·  ".join(parts)

func _add_log(text: String, kind_override := "") -> void:
	var kind: String = kind_override if kind_override != "" else HudText.classify(text)
	log_box.append_text(log_bbcode(text, kind) + "\n")
	# A15: de uitslag staat in de banner; het log bewaart hem wel in de geschiedenis, maar de compacte
	# weergave herhaalt hem niet.
	if kind != "win" and kind != "header":
		_compact_lines.append(text)
		if _compact_lines.size() > 40:
			_compact_lines.pop_front()
	_show_last(text, kind)
	_update_compact_log()
	_apply_log_state()

## Laatste handeling bovenaan het log ("Malik raises to 80"), met een rustige kleurovergang (geen flits, D94).
const LAST_KINDS := ["fold", "check", "call", "bet", "raise", "allin", "board", "show", "out"]
func _show_last(text: String, kind_override := "") -> void:
	if last_action == null:
		return
	var kind: String = kind_override if kind_override != "" else HudText.classify(text)
	if kind == "header":
		# nieuwe hand: de vorige actie blijft staan tot de eerste regel van de nieuwe hand hem vervangt
		# (review VT-006: de kop verdween anders even bij elke handstart)
		return
	if not LAST_KINDS.has(kind):
		return
	_last_raw = text
	last_action.text = log_bbcode(text, kind)
	last_action.visible = not _log_expanded
	# meteen leesbaar (alpha 1), alleen een zachte kleurovergang; geen felle flits
	last_action.modulate = Color(1.12, 1.08, 1.0, 1.0)
	var tw := last_action.create_tween()
	tw.tween_property(last_action, "modulate", Color(1, 1, 1, 1), 0.3)

func _on_session_finished(summary: Dictionary) -> void:
	_drain(true)
	close_recap()
	flow.state = MenuFlow.State.CLOSED
	_apply_menu(MenuFlow.Out.NONE)
	emote_panel.visible = false
	_set_buttons_enabled(false)
	_hand_on = false               # de host kan midden in een hand sluiten: geen voor-acties of "You folded" meer
	_refresh_pre()
	_refresh_ff()
	if ctrl.max_hands > 0 and not ctrl.human_controlled:
		return
	match summary.get("reason", ""):
		"winnaar": end_label.text = tr("You won all the chips!")
		"uitgeschakeld": end_label.text = tr("You have been eliminated")
		"gesloten": end_label.text = summary.get("message", tr("The table has stopped."))
		_: end_label.text = tr("Session over")
	end_info.visible = summary.get("reason", "") != "gesloten"
	end_info.text = stats.lines(summary)
	if summary.get("reason", "") in ["winnaar", "uitgeschakeld"]:
		end_again.text = tr("Play Again")
	end_panel.visible = true

# ------------------------------------------------------------------ filmische shots

var _skip_hint: Label

## R2-015: staat de aankomst op "I'm ready" (de keuze is in beeld)? Dan is de overslaan-hint niet langer actief.
func _arrival_ready_visible() -> bool:
	var p := get_parent()
	if p == null:
		return false
	for c in p.get_children():
		if c != self and c is CanvasLayer and c.get("awaiting_ready") == true:
			return true
	return false

## Verbergt de bediening tijdens een filmisch shot en toont een kleine "overslaan"-hint.
func set_cinematic(on: bool) -> void:
	if _skip_hint == null:
		_skip_hint = UiTheme.label(tr("Click or press any key to skip"), 15, Color(UiTheme.CREAM, 0.72))
		_skip_hint.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
		_skip_hint.grow_horizontal = Control.GROW_DIRECTION_BOTH
		_skip_hint.grow_vertical = Control.GROW_DIRECTION_BEGIN
		_skip_hint.position = Vector2(0, -22)
		_skip_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_skip_hint.add_theme_font_override("font", UiTheme.ui_font(450))
		_skip_hint.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.35))
		_skip_hint.add_theme_constant_override("shadow_outline_size", 10)
		_skip_hint.add_theme_constant_override("shadow_offset_x", 0)
		_skip_hint.add_theme_constant_override("shadow_offset_y", 1)
		add_child(_skip_hint)
		_skip_hint.visible = false
	# bij een grote pot blijven de uitslag en je oplopende stack in beeld
	root.visible = not on or (view != null and view.reward != null and view.reward.running)
	_skip_hint.visible = on
	# staat de HUD er nog (grote pot), dan rechtsonder in plaats van over je eigen kaarten
	var corner: bool = on and root.visible
	_skip_hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT if corner else Control.PRESET_CENTER_BOTTOM)
	_skip_hint.grow_horizontal = Control.GROW_DIRECTION_BEGIN if corner else Control.GROW_DIRECTION_BOTH
	_skip_hint.position += Vector2(-24 if corner else 0, -22)

# ------------------------------------------------------------------ chat (alleen netwerk)

var chat_input: LineEdit

func _build_chat() -> void:
	chat_input = LineEdit.new()
	chat_input.placeholder_text = tr("Chat (press Enter to send)")
	chat_input.max_length = 160
	chat_input.custom_minimum_size = Vector2(290, 30)
	chat_input.add_theme_font_size_override("font_size", 14)
	chat_input.text_submitted.connect(func(t):
		ctrl.send_chat(t)
		chat_input.text = ""
		chat_input.release_focus())
	var col: Control = log_panel.get_parent()
	col.add_child(chat_input)
	col.move_child(chat_input, 0)

## Eigen stack zoals hij nu getoond wordt (tijdens de uitbetaling de optellende tussenstand, zie WinChips).
func _my_stack() -> int:
	if view != null and view.has_method("shown_stack"):
		return view.shown_stack(ctrl.human_seat)
	return ctrl.disp_stack[ctrl.human_seat]

## Eigen inzet die op het vilt ligt. STACK daalt als de hand de fiches pakt, BET stijgt als ze liggen; net als het naamplaatje.
func _my_bet() -> int:
	if view != null and view.has_method("shown_bet"):
		return view.shown_bet(ctrl.human_seat)
	return ctrl.disp_bet[ctrl.human_seat] if ctrl.human_seat < ctrl.disp_bet.size() else 0

## Korte opbloei van het eigen stack-getal (winst): even groter en lichter goud.
func _bloom_stack(strength: float) -> void:
	stack_label.pivot_offset = stack_label.size * 0.5
	var t := stack_label.create_tween()
	t.tween_property(stack_label, "scale", Vector2.ONE * (1.0 + 0.16 * minf(strength, 1.7)), 0.14).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(stack_label, "modulate", Color(1.25, 1.18, 1.0), 0.14)
	t.tween_property(stack_label, "scale", Vector2.ONE, 0.5 + 0.3 * strength).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	t.parallel().tween_property(stack_label, "modulate", Color.WHITE, 0.5 + 0.3 * strength)
