extends RefCounted
## Grafische kwaliteit-presets (Laag/Middel/Hoog/Ultra). Past schaduwen, SSAO, SSR, mist, render scale/FSR2,
## anti-aliasing en zee/lucht-detail aan. Werkt op de omgeving van het jacht (yacht.gd) en de viewport.

const PRESETS := [
	{ # Laag: bedoeld voor mobiel/Quest-achtige prestaties
		"sun_shadow": DirectionalLight3D.SHADOW_ORTHOGONAL, "sun_atlas": 2048, "soft": RenderingServer.SHADOW_QUALITY_HARD,
		"spot_shadow": false, "ssao": -1, "ssr": 0, "vol_fog": false, "vol_size": 32, "vol_depth": 32, "glow": false,
		"scale": 0.67, "scale_mode": Viewport.SCALING_3D_MODE_FSR, "msaa": Viewport.MSAA_DISABLED, "fxaa": true,
		"aniso": 2, "sea_detail": 0.5, "sky_radiance": Sky.RADIANCE_SIZE_64, "dof": false, "pos_atlas": 1024, "dir_max": 18.0, "ssil": -1, "sdfgi": false,
	},
	{ # Middel
		"sun_shadow": DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS, "sun_atlas": 2048, "soft": RenderingServer.SHADOW_QUALITY_SOFT_LOW,
		"spot_shadow": true, "ssao": RenderingServer.ENV_SSAO_QUALITY_LOW, "ssr": 0, "vol_fog": false, "vol_size": 48, "vol_depth": 48, "glow": true,
		"scale": 0.77, "scale_mode": Viewport.SCALING_3D_MODE_FSR2, "msaa": Viewport.MSAA_DISABLED, "fxaa": false,
		"aniso": 4, "sea_detail": 0.8, "sky_radiance": Sky.RADIANCE_SIZE_128, "dof": true, "pos_atlas": 2048, "dir_max": 22.0, "ssil": -1, "sdfgi": false,
	},
	{ # Hoog (standaard)
		"sun_shadow": DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS, "sun_atlas": 4096, "soft": RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM,
		"spot_shadow": true, "ssao": RenderingServer.ENV_SSAO_QUALITY_MEDIUM, "ssr": 32, "vol_fog": true, "vol_size": 64, "vol_depth": 48, "glow": true,
		"scale": 1.0, "scale_mode": Viewport.SCALING_3D_MODE_BILINEAR, "msaa": Viewport.MSAA_2X, "fxaa": false,
		"aniso": 8, "sea_detail": 1.0, "sky_radiance": Sky.RADIANCE_SIZE_256, "dof": true, "pos_atlas": 4096, "dir_max": 26.0, "ssil": RenderingServer.ENV_SSIL_QUALITY_LOW, "sdfgi": false,
	},
	{ # Ultra
		"sun_shadow": DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS, "sun_atlas": 8192, "soft": RenderingServer.SHADOW_QUALITY_SOFT_HIGH,
		"spot_shadow": true, "ssao": RenderingServer.ENV_SSAO_QUALITY_HIGH, "ssr": 64, "vol_fog": true, "vol_size": 128, "vol_depth": 96, "glow": true,
		"scale": 1.0, "scale_mode": Viewport.SCALING_3D_MODE_BILINEAR, "msaa": Viewport.MSAA_4X, "fxaa": false,
		"aniso": 16, "sea_detail": 1.25, "sky_radiance": Sky.RADIANCE_SIZE_256, "dof": true, "pos_atlas": 4096, "dir_max": 30.0, "ssil": RenderingServer.ENV_SSIL_QUALITY_MEDIUM, "sdfgi": true,
	},
]

const Settings = preload("settings.gd")
const Session = preload("session.gd")

## "Render scale" Auto: zoveel pixels rendert de 3D-scene hoogstens (daarboven schaalt FSR op naar de schermresolutie).
## Hoog: ~1,15x 1080p (3440x1440 -> 69%, 2560x1440 -> 80%, 4K -> 53%); 1080p en kleiner blijven 100%.
## Ultra mag tot 2560x1440 native. Gemeten in work\notes\perf2.md.
const AUTO_BUDGET := [1.6e6, 2.1e6, 2.4e6, 3.7e6]
const AUTO_MIN := 0.5
## Boven zoveel gerenderde pixels SSAO op halve resolutie (bij die pixeldichtheid niet te zien, scheelt ~0,7 ms op 3440x1440).
const SSAO_HALF_ABOVE := 2.3e6

static var current := 2
static var dof_allowed := true
static var _vp: Viewport
static var _last_logged := -1.0
static var _resize_cb := Callable()

## Gevraagde 3D-schaal: 0 = Auto, anders de vaste waarde uit de instellingen (of --render-scale).
static func scale_setting() -> float:
	if Session.render_scale >= 0.0:
		return Session.render_scale
	return Settings.RENDER_SCALES[Settings.render_scale_index]

static func upscaler_setting() -> int:
	return Session.upscaler if Session.upscaler >= 0 else Settings.upscaler_index

## Auto-schaal voor een uitvoerresolutie: 1.0 tot het pixelbudget van de preset, daarboven zo dat de gerenderde
## pixels ongeveer het budget zijn (afgerond op 0,01).
static func auto_scale(size: Vector2i, quality: int) -> float:
	var px := float(maxi(size.x, 1) * maxi(size.y, 1))
	var budget: float = AUTO_BUDGET[clampi(quality, 0, AUTO_BUDGET.size() - 1)]
	if px <= budget:
		return 1.0
	return clampf(floorf(sqrt(budget / px) * 100.0) / 100.0, AUTO_MIN, 1.0)

## Uiteindelijke 3D-schaal en upscaler voor deze preset en uitvoerresolutie: [schaal, Viewport.Scaling3DMode].
static func resolve_scale(quality: int, size: Vector2i) -> Array:
	var p: Dictionary = PRESETS[clampi(quality, 0, PRESETS.size() - 1)]
	var want := scale_setting()
	var s: float = minf(p["scale"], auto_scale(size, quality)) if want <= 0.0 else want
	if s >= 0.999:
		return [1.0, Viewport.SCALING_3D_MODE_BILINEAR]
	var mode: int = Viewport.SCALING_3D_MODE_FSR2 if upscaler_setting() == 1 else Viewport.SCALING_3D_MODE_FSR
	if want <= 0.0 and s >= p["scale"] - 0.001 and p["scale"] < 1.0:
		mode = p["scale_mode"]      # Laag/Middel: hun eigen upscaler, tenzij Auto nog lager uitkomt
	return [s, mode]

static func apply(quality: int, yacht, viewport: Viewport) -> void:
	current = clampi(quality, 0, PRESETS.size() - 1)
	var p: Dictionary = PRESETS[current]
	dof_allowed = p["dof"]
	if DisplayServer.get_name() == "headless":
		# geen renderer: alleen de resource-instellingen
		_apply_resources(p, yacht)
		return
	RenderingServer.directional_shadow_atlas_set_size(p["sun_atlas"], true)
	RenderingServer.directional_soft_shadow_filter_set_quality(p["soft"])
	RenderingServer.positional_soft_shadow_filter_set_quality(p["soft"])
	RenderingServer.camera_attributes_set_dof_blur_quality(RenderingServer.DOF_BLUR_QUALITY_MEDIUM if current < 3 else RenderingServer.DOF_BLUR_QUALITY_HIGH, true)
	RenderingServer.environment_set_volumetric_fog_volume_size(p["vol_size"], p["vol_depth"])
	RenderingServer.environment_set_volumetric_fog_filter_active(p["vol_fog"] and current >= 2)
	if p["ssil"] >= 0:
		RenderingServer.environment_set_ssil_quality(p["ssil"], true, 0.5, 4, 50.0, 300.0)
	viewport.positional_shadow_atlas_size = p["pos_atlas"]
	viewport.anisotropic_filtering_level = {2: Viewport.ANISOTROPY_2X, 4: Viewport.ANISOTROPY_4X, 8: Viewport.ANISOTROPY_8X, 16: Viewport.ANISOTROPY_16X}[p["aniso"]]
	_vp = viewport
	_apply_scale()
	# Auto-schaal volgt de venstermaat (venster vergroten, borderless, fullscreen)
	if not _resize_cb.is_valid():
		_resize_cb = func(): _apply_scale()
	if not viewport.size_changed.is_connected(_resize_cb):
		viewport.size_changed.connect(_resize_cb)
	_apply_resources(p, yacht)

## 3D-schaal, upscaler, anti-aliasing en SSAO-resolutie voor de huidige viewportmaat.
static func _apply_scale() -> void:
	if _vp == null or not is_instance_valid(_vp):
		return
	var p: Dictionary = PRESETS[current]
	var size: Vector2i = _vp.size if _vp is Window else Vector2i(_vp.get_visible_rect().size)
	var r := resolve_scale(current, size)
	_vp.scaling_3d_scale = r[0]
	_vp.scaling_3d_mode = r[1]
	# FSR 2 doet zelf temporele anti-aliasing: MSAA kost dan alleen tijd
	_vp.msaa_3d = Viewport.MSAA_DISABLED if r[1] == Viewport.SCALING_3D_MODE_FSR2 else p["msaa"]
	_vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if p["fxaa"] else Viewport.SCREEN_SPACE_AA_DISABLED
	var rendered: float = float(size.x * size.y) * r[0] * r[0]
	if p["ssao"] >= 0:
		RenderingServer.environment_set_ssao_quality(p["ssao"], current < 2 or rendered > SSAO_HALF_ABOVE, 0.5, 2, 50.0, 300.0)
	if r[0] != _last_logged:
		_last_logged = r[0]
		print_verbose("Graphics: %s -> 3D-schaal %.2f %s" % [str(size), r[0], ["bilinear", "FSR 1", "FSR 2"][clampi(r[1], 0, 2)]])

static func _apply_resources(p: Dictionary, yacht) -> void:
	if yacht == null:
		return
	var env: Environment = yacht.env
	if env != null:
		env.ssao_enabled = p["ssao"] >= 0
		env.ssr_enabled = p["ssr"] > 0
		env.ssil_enabled = p["ssil"] >= 0
		env.ssil_radius = 3.0
		env.ssil_intensity = 0.8
		env.sdfgi_enabled = p["sdfgi"]
		env.sdfgi_use_occlusion = true
		env.sdfgi_cascades = 4
		env.sdfgi_min_cell_size = 0.1
		env.sdfgi_energy = 0.8
		if p["ssr"] > 0:
			env.ssr_max_steps = p["ssr"]
		env.volumetric_fog_enabled = p["vol_fog"]
		env.glow_enabled = p["glow"]
	if yacht.get("dressing") != null and yacht.dressing.has_method("set_quality"):
		yacht.dressing.set_quality(current)
	if yacht.get("sun") != null:
		yacht.sun.directional_shadow_mode = p["sun_shadow"]
		yacht.sun.directional_shadow_max_distance = p["dir_max"]
	if yacht.get("table_spot") != null:
		yacht.table_spot.shadow_enabled = p["spot_shadow"]
	if yacht.get("sea_mat") != null:
		yacht.sea_mat.set_shader_parameter("detail_amount", p["sea_detail"])
	if yacht.get("sky") != null:
		yacht.sky.radiance_size = p["sky_radiance"]
		yacht.sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
