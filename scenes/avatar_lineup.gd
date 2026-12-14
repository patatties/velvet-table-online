extends Node3D
## Testscène: de acht personages naast elkaar in de studio (of een enkel personage met --preset N), met screenshot.
## Opdrachtregel (na --): --screen lineup [--preset N] [--screenshot pad] [--pose seated|standing] [--frame full|bust|portrait]
##   [--mood N] [--emote soort] [--angle graden]

const Session = preload("res://game/session.gd")
const GameLog = preload("res://game/game_log.gd")
const Studio = preload("res://game/avatar/avatar_studio.gd")
const AvatarAppearance = preload("res://game/avatar/avatar_appearance.gd")
const Builder = preload("res://game/avatar/rocketbox_avatar_builder.gd")
const Actor = preload("res://game/avatar/avatar_actor.gd")
const Social = preload("res://game/avatar/avatar_social.gd")

func _ready() -> void:
	var studio := Studio.new()
	add_child(studio)
	studio.build()
	var presets := AvatarAppearance.presets()
	var builder := Builder.new()
	var only := Session.preset_index
	var sit := Session.pose == "seated"
	var actors: Array = []
	if only >= 0:
		var a := Actor.new()
		studio.turntable.add_child(a)
		a.setup(builder.build(presets[only % presets.size()]), sit, 5)
		a.set_rest_gaze(studio.camera.global_position)
		studio.turntable.rotation.y = deg_to_rad(Session.angle_deg)
		actors.append(a)
		match Session.frame_mode:
			"bust": studio.frame_bust()
			"portrait": studio.frame_portrait()
			_: studio.frame_full()
	else:
		var n := presets.size()
		var gap := 0.95 if n <= 8 else 0.68     # iedereen naast elkaar, bij veel personages iets dichter op elkaar
		for i in n:
			var a := Actor.new()
			add_child(a)
			a.setup(builder.build(presets[i]), sit, i + 1)
			a.position = Vector3((i - (n - 1) * 0.5) * gap, 0, 0.0)
			a.set_rest_gaze(studio.camera.global_position)
			actors.append(a)
		studio.frame_wide(n * gap * 0.5 * 1.25 + 0.3)
	if Session.mood_demo >= 0:
		for a in actors:
			a.set_mood(Session.mood_demo)
	if Session.emote_demo != "":
		for a in actors:
			a.play_emote(Social.emote_index(Session.emote_demo))
	if Session.screenshot_path != "":
		await get_tree().create_timer(2.2 if Session.emote_demo != "" else 1.6).timeout
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		DirAccess.make_dir_recursive_absolute(Session.screenshot_path.get_base_dir())
		img.save_png(Session.screenshot_path)
		GameLog.info("screenshot %s %dx%d" % [Session.screenshot_path, img.get_width(), img.get_height()])
		get_tree().quit(0)
