extends RefCounted
## Instellingen, opgeslagen in Documenten\My Games\Velvet Table\config\settings.cfg.

const Paths = preload("paths.gd")
const GameLog = preload("game_log.gd")
const Session = preload("session.gd")
const Audio = preload("audio.gd")

const WINDOW_WINDOWED := 0
const WINDOW_BORDERLESS := 1
const WINDOW_FULLSCREEN := 2
const RESOLUTIONS := [Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(1920, 1080), Vector2i(2560, 1440), Vector2i(3440, 1440), Vector2i(3840, 2160)]
const FPS_CAPS := [0, 30, 60, 120, 144, 240]   # 0 = ongecapt
const RENDER_SCALES := [0.0, 1.0, 0.85, 0.77, 0.67, 0.5]   # "Render scale"; 0.0 = Auto (lager bij hoge resoluties, zie Graphics.auto_scale)
const VSYNC_MODES := [DisplayServer.VSYNC_ENABLED, DisplayServer.VSYNC_DISABLED, DisplayServer.VSYNC_ADAPTIVE]

static var window_mode := WINDOW_WINDOWED
static var resolution_index := 0
static var vsync_index := 0
static var fps_cap_index := 2
static var volume := 0.8             # master
static var music_volume := 0.45       # lounge-muziek
static var sfx_volume := 0.8          # fiches, kaarten, interface
static var amb_volume := 0.6          # zee, wind, meeuwen, kraken
static var voice_volume := 0.9        # stemmen van de personages
static var voice_mode := 0            # 0 handelingen + tafelpraat, 1 alleen handelingen, 2 uit
static var dealer_mode := 1           # dealerstem: 0 uit, 1 kaarten en jouw beurt, 2 ook alle handelingen en de winnaar
static var fast_anim := false         # snelle animaties (alles korter)
static var camera_shake := true       # kleine camerabeweging bij all-in
static var card_preview := true       # eigen kaarten ook groot in de HUD
static var card_camera := true         # live kaartcamera (3D) in het HUD-paneel i.p.v. de vaste kaartafbeeldingen
static var card_deck := 0              # kaartrug: 0 Laurel Royale (groen), 1 Bordeaux (= CardArt.BACKS)
static var hud_width := 0              # HUD-vlak: 0 = 16:9 rond het midden, 1 = 21:9, 2 = hele scherm
static var mute_emotes := false         # emotes van alle anderen niet tonen (per speler: EmotePlay.muted)
static var log_collapsed := false      # actielog ingeklapt
static var tempo_index := 1   # "Game speed" (0 snel, 1 normaal, 2 rustig = Pacing.Speed; denktijd van bots en pauzes)
static var tempo_pref := 1    # de bewaarde basisvoorkeur (menus en in-game paneel); tempo_index is de waarde voor de lopende sessie
static var session_tempo := -1  # tijdelijke sessieafwijking vanuit New Session (-1 = volg de basisvoorkeur), wordt niet bewaard (VT-105)
static var camera_fixed := false  # "Fixed camera": alle automatische camerabeweging uit; bewaart de eigen combinatie (VT-104)
static var cam_saved := {}    # eerder gekozen cameracombinatie terwijl Fixed camera aanstaat
static var after_fold := 1    # "After I fold": 0 kijken, 1 versneld afspelen, 2 door naar de volgende hand (= Pacing.AfterFold)
static var quality_index := 2          # 0 Laag, 1 Middel, 2 Hoog, 3 Ultra
static var render_scale_index := 0     # "Render scale": index in RENDER_SCALES (0 = Auto)
static var upscaler_index := 0         # "Upscaling": 0 FSR 1.0 (scherp, licht), 1 FSR 2.2 (temporeel, eigen anti-aliasing)
static var ship_sway := true           # schommelen van het schip (uit tegen bewegingsziekte)
static var last_stage := "terrace"       # laatst gekozen stage (id uit game/stages.gd); standaard terrace (WP4)
static var cinematic := true           # automatische filmische shots
static var time_mode := 0              # 0 langzaam, 1 sneller, 2 bevroren
static var start_time_index := 0       # 0 gouden uur, 1 zonsondergang, 2 blauw uur, 3 avond
static var turn_camera := 0            # stoelcamera bij een beurt: 0 Calm, 1 Follow, 2 Off (SeatCam)
static var breathing := true           # subtiele ademhaling van de stoelcamera
static var player_name := ""           # spelersnaam voor LAN (leeg = vragen / "Player")
static var last_address := ""          # laatst gebruikte ip:poort bij "Verbinden met IP"
static var check_on_startup := true    # "Check for updates on startup" (uit = updates uitstellen, AGENTS 6.6)
static var last_update_check := 0      # unix-tijd van de laatste geslaagde update-controle (0 = nooit)
static var last_bots := 3              # laatst gekozen aantal bots in New Session
static var last_stack := 1000          # laatst gekozen startstack in New Session
static var last_level := 1             # laatst gekozen tafelniveau van de bots (0 gezellig, 1 normaal, 2 scherp)
static var show_tips := true           # korte tips voor nieuwe spelers aan tafel
static var tips_seen := false          # de tips zijn al eens getoond (en weggeklikt)
static var social_intensity := 1       # sociale intensiteit aan tafel: 0 rustig, 1 neutraal, 2 expressief (review VT-138)
static var social_quiet := ""          # stoelen die de speler rustiger wil (komma-gescheiden, bv. "2,4")
static var posture := "social"         # eigen zithouding (review VT-121 e.v.): "recline" | "social" | "attentive"
static var mood := 0                   # eigen blijvende stemming (review VT-125): index in Social.mood_names()

static func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(Paths.config_file()) != OK:
		return
	window_mode = clampi(int(cfg.get_value("display", "window_mode", window_mode)), 0, 2)
	resolution_index = clampi(int(cfg.get_value("display", "resolution", resolution_index)), 0, RESOLUTIONS.size() - 1)
	vsync_index = clampi(int(cfg.get_value("display", "vsync", vsync_index)), 0, VSYNC_MODES.size() - 1)
	fps_cap_index = clampi(int(cfg.get_value("display", "fps_cap", fps_cap_index)), 0, FPS_CAPS.size() - 1)
	volume = clampf(float(cfg.get_value("audio", "volume", volume)), 0.0, 1.0)
	music_volume = clampf(float(cfg.get_value("audio", "music", music_volume)), 0.0, 1.0)
	sfx_volume = clampf(float(cfg.get_value("audio", "sfx", sfx_volume)), 0.0, 1.0)
	amb_volume = clampf(float(cfg.get_value("audio", "ambience", amb_volume)), 0.0, 1.0)
	voice_volume = clampf(float(cfg.get_value("audio", "voices", voice_volume)), 0.0, 1.0)
	voice_mode = clampi(int(cfg.get_value("audio", "voice_mode", voice_mode)), 0, 2)
	dealer_mode = clampi(int(cfg.get_value("audio", "dealer_mode", dealer_mode)), 0, 2)
	fast_anim = bool(cfg.get_value("game", "fast_anim", fast_anim))
	camera_shake = bool(cfg.get_value("graphics", "camera_shake", camera_shake))
	card_preview = bool(cfg.get_value("game", "hud_cards", card_preview))
	card_camera = bool(cfg.get_value("game", "card_camera", card_camera))
	hud_width = clampi(int(cfg.get_value("game", "hud_width", hud_width)), 0, 2)
	card_deck = clampi(int(cfg.get_value("game", "card_deck", card_deck)), 0, 1)
	log_collapsed = bool(cfg.get_value("game", "log_collapsed", log_collapsed))
	mute_emotes = bool(cfg.get_value("game", "mute_emotes", mute_emotes))
	tempo_pref = clampi(int(cfg.get_value("game", "tempo_pref", int(cfg.get_value("game", "tempo", tempo_index)))), 0, 2)
	tempo_index = tempo_pref
	session_tempo = -1
	after_fold = clampi(int(cfg.get_value("game", "after_fold", after_fold)), 0, 2)
	quality_index = clampi(int(cfg.get_value("graphics", "quality", quality_index)), 0, 3)
	render_scale_index = clampi(int(cfg.get_value("graphics", "render_scale", render_scale_index)), 0, RENDER_SCALES.size() - 1)
	upscaler_index = clampi(int(cfg.get_value("graphics", "upscaler", upscaler_index)), 0, 1)
	ship_sway = bool(cfg.get_value("graphics", "ship_sway", ship_sway))
	last_stage = str(cfg.get_value("game", "stage", last_stage)).left(40)
	if last_stage == "":
		last_stage = "terrace"
	cinematic = bool(cfg.get_value("graphics", "cinematic", cinematic))
	time_mode = clampi(int(cfg.get_value("graphics", "time_mode", time_mode)), 0, 2)
	start_time_index = clampi(int(cfg.get_value("graphics", "start_time", start_time_index)), 0, 3)
	breathing = bool(cfg.get_value("graphics", "breathing", breathing))
	turn_camera = clampi(int(cfg.get_value("graphics", "turn_camera", turn_camera)), 0, 2)
	camera_fixed = bool(cfg.get_value("graphics", "camera_fixed", camera_fixed))
	cam_saved = {}
	if camera_fixed:
		cam_saved = {
			"ship_sway": bool(cfg.get_value("graphics", "cam_sway", true)),
			"cinematic": bool(cfg.get_value("graphics", "cam_cinematic", true)),
			"breathing": bool(cfg.get_value("graphics", "cam_breathing", true)),
			"camera_shake": bool(cfg.get_value("graphics", "cam_shake", true)),
			"turn_camera": clampi(int(cfg.get_value("graphics", "cam_turn", 0)), 0, 2),
		}
		ship_sway = false
		cinematic = false
		breathing = false
		camera_shake = false
		turn_camera = 2
	player_name = str(cfg.get_value("player", "name", player_name)).left(20)
	last_address = str(cfg.get_value("player", "last_address", last_address)).left(80)
	if cfg.has_section_key("updates", "check_on_startup"):
		check_on_startup = bool(cfg.get_value("updates", "check_on_startup", check_on_startup))
	elif cfg.has_section_key("updates", "defer"):      # oudere instelling "Defer updates"
		check_on_startup = not bool(cfg.get_value("updates", "defer", false))
	last_update_check = maxi(int(cfg.get_value("updates", "last_check", last_update_check)), 0)
	last_bots = clampi(int(cfg.get_value("game", "last_bots", last_bots)), 1, 5)
	last_stack = clampi(int(cfg.get_value("game", "last_stack", last_stack)), 100, 100000)
	last_level = clampi(int(cfg.get_value("game", "last_level", last_level)), 0, 2)
	show_tips = bool(cfg.get_value("game", "show_tips", show_tips))
	tips_seen = bool(cfg.get_value("game", "tips_seen", tips_seen))
	social_intensity = clampi(int(cfg.get_value("game", "social_intensity", social_intensity)), 0, 2)
	social_quiet = str(cfg.get_value("game", "social_quiet", social_quiet)).left(64)
	var post: String = str(cfg.get_value("game", "posture", posture))
	posture = post if ["recline", "social", "attentive"].has(post) else "social"
	mood = clampi(int(cfg.get_value("game", "mood", mood)), 0, 4)

static func save_settings() -> void:
	if session_tempo < 0 and tempo_index != tempo_pref:
		tempo_pref = clampi(tempo_index, 0, 2)      # oude route: code zet tempo_index direct
	var cfg := ConfigFile.new()
	cfg.set_value("display", "window_mode", window_mode)
	cfg.set_value("display", "resolution", resolution_index)
	cfg.set_value("display", "vsync", vsync_index)
	cfg.set_value("display", "fps_cap", fps_cap_index)
	cfg.set_value("audio", "volume", volume)
	cfg.set_value("audio", "music", music_volume)
	cfg.set_value("audio", "sfx", sfx_volume)
	cfg.set_value("audio", "ambience", amb_volume)
	cfg.set_value("audio", "voices", voice_volume)
	cfg.set_value("audio", "voice_mode", voice_mode)
	cfg.set_value("audio", "dealer_mode", dealer_mode)
	cfg.set_value("game", "fast_anim", fast_anim)
	cfg.set_value("graphics", "camera_shake", camera_shake)
	cfg.set_value("game", "hud_cards", card_preview)
	cfg.set_value("game", "card_camera", card_camera)
	cfg.set_value("game", "hud_width", hud_width)
	cfg.set_value("game", "card_deck", card_deck)
	cfg.set_value("game", "log_collapsed", log_collapsed)
	cfg.set_value("game", "mute_emotes", mute_emotes)
	cfg.set_value("game", "tempo", tempo_pref)
	cfg.set_value("game", "tempo_pref", tempo_pref)
	cfg.set_value("game", "after_fold", after_fold)
	cfg.set_value("graphics", "quality", quality_index)
	cfg.set_value("graphics", "render_scale", render_scale_index)
	cfg.set_value("graphics", "upscaler", upscaler_index)
	cfg.set_value("graphics", "ship_sway", ship_sway)
	cfg.set_value("game", "stage", last_stage)
	cfg.set_value("graphics", "cinematic", cinematic)
	cfg.set_value("graphics", "time_mode", time_mode)
	cfg.set_value("graphics", "start_time", start_time_index)
	cfg.set_value("graphics", "breathing", breathing)
	cfg.set_value("graphics", "turn_camera", turn_camera)
	cfg.set_value("graphics", "camera_fixed", camera_fixed)
	if camera_fixed and not cam_saved.is_empty():
		cfg.set_value("graphics", "cam_sway", bool(cam_saved.get("ship_sway", true)))
		cfg.set_value("graphics", "cam_cinematic", bool(cam_saved.get("cinematic", true)))
		cfg.set_value("graphics", "cam_breathing", bool(cam_saved.get("breathing", true)))
		cfg.set_value("graphics", "cam_shake", bool(cam_saved.get("camera_shake", true)))
		cfg.set_value("graphics", "cam_turn", int(cam_saved.get("turn_camera", 0)))
	cfg.set_value("player", "name", player_name)
	cfg.set_value("player", "last_address", last_address)
	cfg.set_value("updates", "check_on_startup", check_on_startup)
	cfg.set_value("updates", "last_check", last_update_check)
	cfg.set_value("game", "last_bots", last_bots)
	cfg.set_value("game", "last_stack", last_stack)
	cfg.set_value("game", "last_level", last_level)
	cfg.set_value("game", "show_tips", show_tips)
	cfg.set_value("game", "tips_seen", tips_seen)
	cfg.set_value("game", "social_intensity", social_intensity)
	cfg.set_value("game", "social_quiet", social_quiet)
	cfg.set_value("game", "posture", posture)
	cfg.set_value("game", "mood", mood)
	var err := cfg.save(Paths.config_file())
	if err != OK:
		GameLog.warn("instellingen opslaan mislukt (%d)" % err)

## Past alles toe. In testmodus blijft het venster klein en windowed.
static func apply(test_mode := false) -> void:
	DisplayServer.window_set_vsync_mode(VSYNC_MODES[vsync_index])
	Engine.max_fps = FPS_CAPS[fps_cap_index]
	_apply_volume()
	if test_mode or DisplayServer.get_name() == "headless":
		return
	match window_mode:
		WINDOW_WINDOWED:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
			var size: Vector2i = RESOLUTIONS[resolution_index]
			var screen := DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen())
			size = Vector2i(mini(size.x, screen.size.x), mini(size.y, screen.size.y))
			DisplayServer.window_set_size(size)
			DisplayServer.window_set_position(screen.position + (screen.size - size) / 2)
		WINDOW_BORDERLESS:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
			var sc := DisplayServer.window_get_current_screen()
			DisplayServer.window_set_position(DisplayServer.screen_get_position(sc))
			DisplayServer.window_set_size(DisplayServer.screen_get_size(sc))
		WINDOW_FULLSCREEN:
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)

static func _apply_volume() -> void:
	var bus := AudioServer.get_bus_index("Master")
	if bus >= 0:
		AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(volume, 0.0001)))
	Audio.set_bus_linear(Audio.BUS_MUSIC, music_volume)
	Audio.set_bus_linear(Audio.BUS_SFX, sfx_volume)
	Audio.set_bus_linear(Audio.BUS_UI, sfx_volume)      # interface volgt de bestaande SFX-slider (geen nieuwe optie)
	Audio.set_bus_linear(Audio.BUS_AMB, amb_volume)
	Audio.set_bus_linear(Audio.BUS_VOICE, voice_volume)

static func dealer_mode_names() -> Array:
	return [TranslationServer.translate("Off"), TranslationServer.translate("Cards and your turn"), TranslationServer.translate("Everything (cards, actions, winner)")]

static func turn_camera_names() -> Array:
	return [TranslationServer.translate("Calm"), TranslationServer.translate("Follow"), TranslationServer.translate("Off")]

## "After I fold" in de volgorde van Pacing.AfterFold.
static func after_fold_names() -> Array:
	return [TranslationServer.translate("Watch"), TranslationServer.translate("Fast-forward"), TranslationServer.translate("Skip to next hand")]

## "Card deck" in de volgorde van CardArt.BACKS.
static func card_deck_names() -> Array:
	return [TranslationServer.translate("Laurel Royale (green)"), TranslationServer.translate("Bordeaux")]

static func voice_mode_names() -> Array:
	return [TranslationServer.translate("Actions and table talk"), TranslationServer.translate("Actions only"), TranslationServer.translate("Off")]

## Basisvoorkeur voor "Game speed" (0 snel, 1 normaal, 2 rustig). Wist een tijdelijke sessieafwijking.
static func set_tempo_pref(i: int) -> void:
	tempo_pref = clampi(i, 0, 2)
	tempo_index = tempo_pref
	session_tempo = -1

## Tempo dat deze sessie werkelijk geldt: de tijdelijke afwijking (New Session) of anders de basisvoorkeur (VT-105).
static func effective_tempo() -> int:
	return session_tempo if session_tempo >= 0 else tempo_pref

## Zet de effectieve waarde in tempo_index voor de tafel (game.gd leest Settings.tempo_index bij de start).
static func apply_session_tempo() -> void:
	tempo_index = effective_tempo()

## "Fixed camera" (VT-104): stopt alle ongevraagde camerabeweging en bewaart de eigen combinatie voor als hij weer uit gaat.
## Handmatig zoomen aan tafel blijft werken; dat leest deze vlaggen niet.
static func set_camera_fixed(on: bool) -> void:
	if on == camera_fixed:
		return
	if on:
		cam_saved = {"ship_sway": ship_sway, "cinematic": cinematic, "breathing": breathing,
			"camera_shake": camera_shake, "turn_camera": turn_camera}
		ship_sway = false
		cinematic = false
		breathing = false
		camera_shake = false
		turn_camera = 2
	else:
		ship_sway = bool(cam_saved.get("ship_sway", true))
		cinematic = bool(cam_saved.get("cinematic", true))
		breathing = bool(cam_saved.get("breathing", true))
		camera_shake = bool(cam_saved.get("camera_shake", true))
		turn_camera = clampi(int(cam_saved.get("turn_camera", 0)), 0, 2)
		cam_saved = {}
	camera_fixed = on

## Kaartweergave (VT-106): 0 = scherp HUD-paneel, 1 = HUD-paneel plus eigen kaarten open op het vilt,
## 2 = geen HUD-paneel, kaarten in 3D op het vilt (omhoog getild naar de camera), 3 = alleen zelf kijken (P):
## eigen kaarten dicht op het vilt en het kaartvenster verborgen tot de expliciete kijkactie.
static func card_mode_names() -> Array:
	return [TranslationServer.translate("HUD panel (sharp 2D cards)"), TranslationServer.translate("HUD panel + open on the felt"), TranslationServer.translate("On the felt (3D, lifted)"), TranslationServer.translate("Only you: peek with P")]

## Korte namen voor de HUD-knop die dezelfde keuze doorloopt (geen tweede schakelaar).
static func card_mode_short_names() -> Array:
	return [TranslationServer.translate("HUD panel"), TranslationServer.translate("HUD + felt"), TranslationServer.translate("On the felt"), TranslationServer.translate("Only you (P)")]

static func card_mode() -> int:
	if not card_preview:
		return 2 if card_camera else 3
	return 1 if card_camera else 0

static func set_card_mode(m: int) -> void:
	match clampi(m, 0, 3):
		0:
			card_preview = true
			card_camera = false
		1:
			card_preview = true
			card_camera = true
		2:
			card_preview = false
			card_camera = true
		_:
			card_preview = false
			card_camera = false

static func card_mode_desc(m: int) -> String:
	match clampi(m, 0, 3):
		0:
			return TranslationServer.translate("Your two cards stay in a sharp, high-contrast HUD panel. Only you see this panel; table mates see your cards face down.")
		1:
			return TranslationServer.translate("The sharp HUD panel, plus your own cards lying face up on the felt. Table mates see the 3D cards, never your HUD panel.")
		2:
			return TranslationServer.translate("No HUD panel: your cards lie on the felt and tip up toward you like at a physical table. Table mates still see your cards face down.")
		_:
			return TranslationServer.translate("Your cards stay hidden: face down on the felt and no HUD panel. Press P to look at your own cards for a moment. Table mates only see that peek when peeking is public at this table.")

## Eén concrete zin over wat het tafelniveau van de bots echt verandert (VT-101).
static func skill_desc(level: int) -> String:
	match clampi(level, 0, 2):
		0:
			return TranslationServer.translate("Relaxed: tight and predictable. Bots fold sooner, bluff less and pay less attention to what you did.")
		1:
			return TranslationServer.translate("Normal: every opponent keeps their own style, with balanced bluffing and attention.")
		_:
			return TranslationServer.translate("Sharp: calls lighter, bets thinner for value, bluffs and re-raises more, and remembers more of your play.")

## "Social intensity" (review VT-138): hoe uitbundig de personages aan tafel reageren.
static func social_intensity_names() -> Array:
	return [TranslationServer.translate("Calm"), TranslationServer.translate("Neutral"), TranslationServer.translate("Expressive")]

## Factor voor de duur van tafelanimaties (snelle animaties = korter).
static func anim_factor() -> float:
	return 0.55 if fast_anim else 1.0

## Testmodus: klein venster, windowed, nooit focus stelen, optioneel dempen.
static func apply_test_mode(mute: bool) -> void:
	if mute:
		var bus := AudioServer.get_bus_index("Master")
		if bus >= 0:
			AudioServer.set_bus_mute(bus, true)
	if DisplayServer.get_name() == "headless":
		return
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
	DisplayServer.window_set_size(Session.window_size if Session.window_size != Vector2i.ZERO else Vector2i(1280, 720))
	if not Session.foreground:
		# Achtergrond: buiten het bureaublad en zonder focus; renderen en screenshots blijven werken.
		DisplayServer.window_set_position(Vector2i(-12000, -12000))
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

static func quality_names() -> Array:
	return [TranslationServer.translate("Low"), TranslationServer.translate("Medium"), TranslationServer.translate("High"), TranslationServer.translate("Ultra")]
## "Render scale" in de volgorde van RENDER_SCALES.
static func render_scale_names() -> Array:
	var out: Array = [TranslationServer.translate("Auto (lower at high resolutions)")]
	for i in range(1, RENDER_SCALES.size()):
		out.append("%d%%" % roundi(RENDER_SCALES[i] * 100.0))
	return out
static func upscaler_names() -> Array:
	return [TranslationServer.translate("FSR 1.0 (sharp, fastest)"), TranslationServer.translate("FSR 2.2 (temporal)")]
static func time_mode_names() -> Array:
	return [TranslationServer.translate("Slow (about 45 min)"), TranslationServer.translate("Faster (about 10 min)"), TranslationServer.translate("Frozen")]
static func start_time_names() -> Array:
	return [TranslationServer.translate("Golden hour"), TranslationServer.translate("Sunset"), TranslationServer.translate("Blue hour"), TranslationServer.translate("Early evening")]

## Voortgang van het dagverloop per seconde (0 = bevroren).
static func time_rate() -> float:
	return [1.0 / 2700.0, 1.0 / 600.0, 0.0][time_mode]

## Begintijd op de dagverloop-as (0 = gouden uur ... 1 = vroege avond).
static func start_time() -> float:
	return [0.0, 0.41, 0.62, 0.9][start_time_index]
