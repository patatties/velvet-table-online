extends "case_base.gd"
## Render scale / upscaling (game/graphics.gd): Auto verlaagt de 3D-schaal alleen bij hoge resoluties.

const Graphics = preload("res://game/graphics.gd")
const Settings = preload("res://game/settings.gd")
const Session = preload("res://game/session.gd")

func _reset() -> void:
	Session.render_scale = -1.0
	Session.upscaler = -1
	Settings.render_scale_index = 0
	Settings.upscaler_index = 0

func test_auto_schaal_per_resolutie() -> void:
	_reset()
	assert_eq(Graphics.auto_scale(Vector2i(1920, 1080), 2), 1.0, "1080p Hoog blijft native")
	assert_eq(Graphics.auto_scale(Vector2i(1280, 720), 2), 1.0, "720p native")
	var uw := Graphics.auto_scale(Vector2i(3440, 1440), 2)
	assert_true(uw >= 0.66 and uw <= 0.74, "3440x1440 Hoog rond 69%% (is %.2f)" % uw)
	var qhd := Graphics.auto_scale(Vector2i(2560, 1440), 2)
	assert_true(qhd > uw and qhd < 1.0, "2560x1440 tussen ultrawide en native (is %.2f)" % qhd)
	assert_true(Graphics.auto_scale(Vector2i(7680, 4320), 2) >= Graphics.AUTO_MIN, "nooit onder het minimum")
	assert_eq(Graphics.auto_scale(Vector2i(2560, 1440), 3), 1.0, "Ultra: 1440p nog native")

func test_upscaler_en_vaste_schaal() -> void:
	_reset()
	var r := Graphics.resolve_scale(2, Vector2i(1920, 1080))
	assert_eq(r[1], Viewport.SCALING_3D_MODE_BILINEAR, "native: geen upscaler")
	r = Graphics.resolve_scale(2, Vector2i(3440, 1440))
	assert_eq(r[1], Viewport.SCALING_3D_MODE_FSR, "Auto op ultrawide: FSR 1")
	Settings.upscaler_index = 1
	r = Graphics.resolve_scale(2, Vector2i(3440, 1440))
	assert_eq(r[1], Viewport.SCALING_3D_MODE_FSR2, "Upscaling FSR 2")
	Settings.render_scale_index = 1     # 100%
	r = Graphics.resolve_scale(2, Vector2i(3440, 1440))
	assert_eq(r[0], 1.0, "vaste 100%")
	Settings.render_scale_index = 3     # 77%
	r = Graphics.resolve_scale(2, Vector2i(1920, 1080))
	assert_eq(r[0], 0.77, "vaste 77% ook op 1080p")
	_reset()
	r = Graphics.resolve_scale(0, Vector2i(1920, 1080))
	assert_eq(r[0], 0.67, "Laag houdt zijn eigen schaal")
	assert_eq(Settings.render_scale_names().size(), Settings.RENDER_SCALES.size(), "namen per stap")
	_reset()
