extends SceneTree
## Emotewiel en winstmoment aan de echte tafel, met beelden. De speler gaat elke hand all-in (dan komt er vanzelf een grote pot).
##   godot --path . --windowed --position 10000,10000 --audio-driver Dummy --script tests/drivers/emote_table.gd \
##     -- --out map [--res 1920x1080] [--win rain] [--hands 8] [--seed 5]
## Meldt ook of het wiel ergens over de actieknoppen, de kaarten of de iconen valt, en hoe lang na de uitslag het
## winstmoment en de volgende hand komen.

const Session = preload("res://game/session.gd")
const GameLog = preload("res://game/game_log.gd")
const Settings = preload("res://game/settings.gd")
const Social = preload("res://game/avatar/avatar_social.gd")

var opt := {"out": "", "res": "1920x1080", "win": "rain", "hands": "8", "seed": "5", "view": ""}
var t_result := -1.0
var t_emote := -1.0
var shots := 0
var scn

func _init() -> void:
	var a := OS.get_cmdline_user_args()
	for k in a.size():
		if a[k].begins_with("--") and opt.has(a[k].substr(2)) and k + 1 < a.size():
			opt[a[k].substr(2)] = a[k + 1]
	_run.call_deferred()

func now() -> float:
	return Time.get_ticks_msec() / 1000.0

func shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s_%s.png" % [opt["out"], n, opt["res"]])

func overlap(hud, what: String) -> void:
	var w: Rect2 = hud.emote_panel.get_global_rect()
	for c in [hud.action_panel, hud.me_panel, hud.pot_panel, hud.log_panel, hud.safe.get_node("Icons")]:
		if c.visible and w.intersects(c.get_global_rect()):
			print("OVERLAP %s: wiel %s met %s %s" % [what, w, c.name, c.get_global_rect()])
	print("WIEL %s %s %s beeld %s" % [opt["res"], what, w, hud.root.size])

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(opt["out"])
	GameLog._opened = true
	Session.test_mode = true
	Session.mute = true
	Session.no_update = true
	Session.start_stack = 1000
	Session.num_bots = 5
	Session.rng_seed = int(opt["seed"])
	var Profile = load("res://game/store/profile.gd")
	var Items = load("res://game/store/item_catalog.gd")
	var p = Profile.current()
	p.earn(20000, "test")
	for id in ["emote_wave", "emote_cheers", "emote_knock", "emote_bow", "emote_hat"]:
		p.buy(id)
	var win: String = Items.for_emote(opt["win"])["id"]
	p.buy(win)
	p.set_celebration(win)
	p.set_loadout(5, "emote_wave")
	p.set_loadout(6, "emote_knock")
	p.set_loadout(7, "emote_cheers")
	p.set_loadout(3, "emote_hat")
	var s: PackedStringArray = opt["res"].split("x")
	root.size = Vector2i(int(s[0]), int(s[1]))
	root.content_scale_size = Vector2i(1280, 720)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	scn = load("res://scenes/table.tscn").instantiate()
	root.add_child(scn)
	var ctrl = scn.ctrl
	var hud = scn.hud
	ctrl.turn_started.connect(func(_seat, human, _s):
		if human:
			_my_turn(ctrl, hud))
	ctrl.hand_finished.connect(func(_r):
		print("HAND klaar: ", _r.get("payouts"), " inzet terug: ", load("res://core/winnings.gd").won(_r))
		t_result = now()
		t_emote = -1.0)
	ctrl.hand_started.connect(func(_h):
		if t_result > 0.0:
			print("HAND volgende na %.2f s%s" % [now() - t_result, "" if t_emote < 0.0 else " (winstmoment na %.2f s)" % (t_emote - t_result)]))
	ctrl.emote_played.connect(func(seat, e, lv):
		print("EMOTE stoel %d %s niveau %d, %.2f s na de uitslag" % [seat, Social.emote(e)["key"], lv, now() - t_result])
		if seat == ctrl.human_seat and e >= 300:
			t_emote = now()
			for k in 5:
				await create_timer(0.5).timeout
				var a = scn.view.director.actor(seat)
				if a != null:
					print("EMOTE gezicht ", a._p["smile"], " stemming ", a.mood, " bs ", a.rig._bs.size(), " ", a.rig._bs_val.get(a.rig._bs.get("MouthSmileLeft", -1)), " ", a.rig.face.get_path())
				await shot("win_%s_%d_%d" % [opt["win"], shots, k])
			shots += 1)
	await create_timer(3.0).timeout
	hud.emote_panel.visible = true
	hud.emote_panel.dial._set_hot(7)
	await process_frame
	await process_frame
	overlap(hud, "open")
	await shot("wiel")
	hud.emote_panel.show_mutes(true)
	await process_frame
	await process_frame
	overlap(hud, "uitzetten")
	await shot("wiel_uitzetten")
	hud.emote_panel.visible = false
	while ctrl.hands_played <= int(opt["hands"]) and shots < 1 and now() < 170.0:
		await create_timer(0.5).timeout
	await create_timer(1.0).timeout
	quit()

var _turns := 0
func _my_turn(ctrl, hud) -> void:
	_turns += 1
	if _turns == 1:
		await create_timer(0.6).timeout
		print("BEURT: wiel dicht=%s" % (not hud.emote_panel.visible))
		hud.emote_panel.visible = true
		await process_frame
		await process_frame
		overlap(hud, "eigen beurt")
		await shot("wiel_beurt")
		hud.emote_panel.visible = false
	else:
		await create_timer(0.2).timeout
	ctrl.submit_human({"action": "allin"})
	await create_timer(0.4).timeout
	scn.view.director._invested[ctrl.human_seat] = 0      # ook zonder caller een "grote pot": het gaat hier om het beeld
