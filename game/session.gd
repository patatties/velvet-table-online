extends RefCounted
## Gegevens die van het hoofdmenu (of de opdrachtregel) naar de tafelscene gaan.
## Opdrachtregel (na `--`): --test --windowed --mute --no-input-capture --no-update --foreground --autoplay N
##   --bots K --stack S --seed N --fast --screenshot pad --maxtime SEC
##   --quality 0..3 --render-scale 0..1 (0 = Auto) --upscaler fsr|fsr2 --time 0..1 --freeze-time --no-sway --no-cinematic --view seat|overview|cine --res BxH --fps-report
##   LAN: --host [--port P --bind IP --min-players K --table-name T] | --join ip:poort; --name spelersnaam

static var num_bots := 3
const STACKS := [500, 1000, 2000, 5000, 10000]      # keuzes voor de startstack
static var start_stack := 1000
static var bot_level := 1              # tafelniveau van de bots: 0 gezellig, 1 normaal, 2 scherp
static var tempo := 1.0          # 1.0 = normaal; kleiner = snellere bots
static var test_mode := false
static var windowed := false
static var mute := false
static var sound := false          # --sound: geluid aan in testmodus (standaard is testmodus stil)
static var no_input_capture := false
static var no_update := false      # --no-update: nooit op updates controleren
static var update_hook := false     # --update-hook: testmodus, Instellingen > Updates drukt zelf op controleren en installeren (daarna afsluiten); mag installeren ondanks --test/--no-update
static var foreground := false     # --foreground: testvenster bewust zichtbaar (standaard blijft het buiten beeld, zonder focus)
static var autoplay := 0
static var fast := false
static var rng_seed := -1
static var screenshot_path := ""
static var max_time := 0.0
static var quality := -1          # -1 = uit instellingen
static var render_scale := -1.0   # --render-scale 0.5..1 (0 = Auto); -1 = uit instellingen
static var upscaler := -1         # --upscaler fsr|fsr2; -1 = uit instellingen
static var time_override := -1.0  # 0..1; -1 = uit instellingen
static var freeze_time := false
static var no_sway := false
static var stage_id := "terrace"    # stage (locatie), zie game/stages.gd; standaard terrace (WP4); --stage <id>
static var stage_from_cli := false  # --stage is meegegeven (testmodus / scripts)
static var cinematic_off := false
static var window_size := Vector2i.ZERO
static var view_mode := ""        # "", "seat", "overview", "cine"
static var fps_report := false
static var screenshot_quit := false
static var shots := 1              # --shots K: reeks van K screenshots (naam_0..naam_K-1)
static var shot_interval := 0.5    # --shot-interval SEC
static var shot_live := false      # --shot-live: spel loopt door tijdens de reeks (gebaren vastleggen)
static var no_hud := false         # --no-hud: geen HUD en naamplaatjes (schone screenshots)
static var speed_override := 0.0
static var paced := false         # --paced: autoplay in het echte tempo (Game speed, wachten op stem en gebaar), voor tempotests
static var card_deck := -1        # --card-deck 0|1: kaartrug voor deze run (screenshots)
static var after_fold := -1       # --after-fold watch|ff|skip: "After I fold" voor deze run (ook bij autoplay: tests)
# LAN (zie net/): --host, --join ip:poort, --name N, --port P, --bind IP, --min-players K, --table-name T
static var net_mode := ""          # "", "host", "join"
static var net_address := ""
static var net_port := 47610
static var net_bind := "*"
static var player_name := ""       # leeg = uit instellingen
static var min_players := 2        # host met --host: start vanzelf zodra zoveel mensen aan tafel zitten
static var table_name := ""
# Personages: --screen lineup|creator|presets, --preset N, --pose seated|standing, --frame full|bust|portrait, --avatar NAAM, --emote soort, --angle graden
static var screen := ""
static var preset_index := -1
static var pose := "standing"
static var frame_mode := "full"
static var avatar_name := ""
static var emote_demo := ""
static var rest_demo := ""        # testmodus: vaste rusthouding van de handen (rail, fold, cards, mocap)
static var gesture_demo := ""     # testmodus: gebaar met fiches bij het screenshot (bet, allin, rake)
static var win_demo := ""         # testmodus: uitbetaling bij het screenshot (small, big, split, side), zie TableView.demo_win
static var no_guests := false     # geen gasten in de lounge (sfeer) bouwen
static var angle_deg := 0.0
static var mood_demo := -1
static var opponents: Array = []   # namen die het menu al heeft laten zien (Lineup); leeg = de tafel schudt zelf
static var arrive := false         # aankomst aan tafel voor de eerste hand (Arrival): gezet door het menu, of met --arrival
static var seat_left := ""        # gekozen linkerbuur (naam) in een botsessie: wie naast de speler zit (review VT-113)
static var peek_public := true    # bewust opnieuw kijken (P) is zichtbaar voor de tafel (review VT-044/133)
static var hud_demo := false      # --hud-demo: tafel met menselijke stoel (geen autoplay), preflop vanzelf "Call any"
static var voice_test := false    # --voice-test: stemmen ook headless "afspelen" en loggen (tests)
static var turn_time := 0.0          # --turn-time SEC: beurttijd van de mens (testmodus; 0 = standaard 30 s). In --hud-demo speelt de mens dan niet vanzelf
static var spot_demo := -2          # --spot N: testmodus, spot vast op stoel N bij het screenshot (-1 = spot uit), om te vergelijken
static var shot_turn := ""        # --shot-turn human|other: screenshot alleen als de mens / een ander aan de beurt is
# MetaHuman-proef: --metahuman-seat N geeft stoel N een MetaHuman (als de assets er zijn, anders Rocketbox);
# --metahuman ID kiest welke (standaard de eerste beschikbare, zie metahuman_catalog.gd)
static var metahuman_seat := -1
static var creator_bots := 0         # --creator-bots N: testmodus, de eerste N bots krijgen een willekeurig gemaakt gezicht (screenshots, FPS)
static var metahuman_id := ""
# --metahuman-body RBID: MetaHuman-hoofd op dat Rocketbox-lichaam (pak); "mh" = het eigen MetaHuman-lichaam met outfit.
# Standaard: het lichaam uit metahuman_catalog.gd ("body").
static var metahuman_body := ""
static var shot_at := ""           # --shot-at deal|board|sweep|push[:sec[:n]]: screenshot sec s na de n-de keer dat dit gebeurt (dealergebaren)
static var dealer_id := ""         # --dealer bf01|bm04|...: testmodus, vast personage als dealer (screenshots)

static func parse_args(args: PackedStringArray) -> void:
	var i := 0
	while i < args.size():
		var a := args[i]
		match a:
			"--test": test_mode = true
			"--windowed": windowed = true
			"--mute": mute = true
			"--sound": sound = true
			"--voice-test": voice_test = true
			"--no-input-capture": no_input_capture = true
			"--no-update": no_update = true
			"--update-hook": update_hook = true
			"--foreground": foreground = true
			"--fast": fast = true
			"--autoplay": autoplay = _int_arg(args, i); i += 1
			"--bots": num_bots = clampi(_int_arg(args, i), 1, 5); i += 1
			"--bot-level": bot_level = clampi(_int_arg(args, i), 0, 2); i += 1
			"--stack": start_stack = maxi(_int_arg(args, i), 100); i += 1
			"--seed": rng_seed = _int_arg(args, i); i += 1
			"--screenshot": screenshot_path = args[i + 1] if i + 1 < args.size() else ""; i += 1
			"--maxtime": max_time = float(_int_arg(args, i)); i += 1
			"--quality": quality = clampi(_int_arg(args, i), 0, 3); i += 1
			"--render-scale": render_scale = clampf(float(args[i + 1]) if i + 1 < args.size() else 0.0, 0.0, 1.0); i += 1
			"--upscaler": upscaler = 1 if (args[i + 1] if i + 1 < args.size() else "") == "fsr2" else 0; i += 1
			"--time": time_override = clampf(float(args[i + 1]) if i + 1 < args.size() else 0.0, 0.0, 1.0); i += 1
			"--freeze-time": freeze_time = true
			"--no-sway": no_sway = true
			"--stage": stage_id = _str_arg(args, i); stage_from_cli = true; i += 1
			"--no-cinematic": cinematic_off = true
			"--fps-report": fps_report = true
			"--screenshot-quit": screenshot_quit = true
			"--shots": shots = clampi(_int_arg(args, i), 1, 60); i += 1
			"--shot-interval": shot_interval = clampf(float(_str_arg(args, i)), 0.02, 10.0); i += 1
			"--shot-live": shot_live = true
			"--paced": paced = true
			"--card-deck": card_deck = clampi(_int_arg(args, i), 0, 1); i += 1
			"--after-fold": after_fold = ["watch", "ff", "skip"].find(_str_arg(args, i)); i += 1
			"--no-hud": no_hud = true
			"--speed": speed_override = float(args[i + 1]) if i + 1 < args.size() else 0.0; i += 1
			"--view": view_mode = args[i + 1] if i + 1 < args.size() else ""; i += 1
			"--host": net_mode = "host"
			"--join": net_mode = "join"; net_address = _str_arg(args, i); i += 1
			"--name": player_name = _str_arg(args, i); i += 1
			"--data-dir": i += 1      # alleen voor Paths (leest de opdrachtregel zelf): eigen opslagmap voor deze run
			"--port": net_port = clampi(_int_arg(args, i), 1024, 65535); i += 1
			"--bind": net_bind = _str_arg(args, i); i += 1
			"--min-players": min_players = clampi(_int_arg(args, i), 1, 6); i += 1
			"--table-name": table_name = _str_arg(args, i); i += 1
			"--screen": screen = _str_arg(args, i); i += 1
			"--preset": preset_index = _int_arg(args, i); i += 1
			"--pose": pose = _str_arg(args, i); i += 1
			"--frame": frame_mode = _str_arg(args, i); i += 1
			"--avatar": avatar_name = _str_arg(args, i); i += 1
			"--emote": emote_demo = _str_arg(args, i); i += 1
			"--creator-bots": creator_bots = int(_str_arg(args, i)); i += 1
			"--rest": rest_demo = _str_arg(args, i); i += 1
			"--gesture": gesture_demo = _str_arg(args, i); i += 1
			"--win-demo": win_demo = _str_arg(args, i); i += 1
			"--no-guests": no_guests = true
			"--angle": angle_deg = float(_str_arg(args, i)); i += 1
			"--mood": mood_demo = _int_arg(args, i); i += 1
			"--arrival": arrive = true
			"--seat-left": seat_left = _str_arg(args, i); i += 1
			"--peek-public": peek_public = _int_arg(args, i) != 0; i += 1
			"--hud-demo": hud_demo = true
			"--shot-turn": shot_turn = _str_arg(args, i); i += 1
			"--metahuman-seat": metahuman_seat = _int_arg(args, i); i += 1
			"--metahuman": metahuman_id = _str_arg(args, i); i += 1
			"--metahuman-body": metahuman_body = _str_arg(args, i); i += 1
			"--shot-at": shot_at = _str_arg(args, i); i += 1
			"--dealer": dealer_id = _str_arg(args, i); i += 1
			"--turn-time": turn_time = clampf(float(_str_arg(args, i)), 0.0, 600.0); i += 1
			"--spot": spot_demo = _int_arg(args, i); i += 1
			"--res":
				var parts := (args[i + 1] if i + 1 < args.size() else "").split("x")
				if parts.size() == 2:
					window_size = Vector2i(int(parts[0]), int(parts[1]))
				i += 1
		i += 1

static func _str_arg(args: PackedStringArray, i: int) -> String:
	return args[i + 1] if i + 1 < args.size() else ""

static func _int_arg(args: PackedStringArray, i: int) -> int:
	return int(args[i + 1]) if i + 1 < args.size() else 0

static func blinds() -> Vector2i:
	var bb := maxi(10, int(round(start_stack / 100.0 / 5.0)) * 5)
	return Vector2i(maxi(5, bb / 2), bb)

## Opties na `--`. In een export mogen ze ook zonder `--` (bv. `"Velvet Table.exe" --test --no-update`).
static func cmdline_options() -> PackedStringArray:
	var user := OS.get_cmdline_user_args()
	if user.is_empty() and not OS.has_feature("editor"):
		return OS.get_cmdline_args()
	return user

## --maxtime SEC: het hele proces stopt na SEC seconden (exitcode 3), in elke modus: autoplay, --hud-demo,
## hoofdmenu, avatar-scherm, LAN of gewoon spelen. Eén timer op de SceneTree (overleeft scènewissels en herstarts
## van de tafel), eenmalig gezet vanuit het hoofdmenu na het lezen van de opdrachtregel.
static var _max_time_armed := false

static func arm_max_time(tree: SceneTree) -> bool:
	if max_time <= 0.0 or _max_time_armed or tree == null:
		return false
	_max_time_armed = true
	tree.create_timer(max_time, true, false, true).timeout.connect(_max_time_hit.bind(tree))
	return true

static func _max_time_hit(tree: SceneTree) -> void:
	preload("res://game/game_log.gd").error("maximale testtijd bereikt (--maxtime %.0f s); afgebroken" % max_time)
	tree.quit(3)
