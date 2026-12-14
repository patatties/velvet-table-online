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

static var current := 2
static var dof_allowed := true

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
	if p["ssao"] >= 0:
		RenderingServer.environment_set_ssao_quality(p["ssao"], current < 2, 0.5, 2, 50.0, 300.0)
	if p["ssil"] >= 0:
		RenderingServer.environment_set_ssil_quality(p["ssil"], true, 0.5, 4, 50.0, 300.0)
	viewport.positional_shadow_atlas_size = p["pos_atlas"]
	viewport.scaling_3d_mode = p["scale_mode"]
	viewport.scaling_3d_scale = p["scale"]
	viewport.msaa_3d = p["msaa"]
	viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if p["fxaa"] else Viewport.SCREEN_SPACE_AA_DISABLED
	viewport.anisotropic_filtering_level = {2: Viewport.ANISOTROPY_2X, 4: Viewport.ANISOTROPY_4X, 8: Viewport.ANISOTROPY_8X, 16: Viewport.ANISOTROPY_16X}[p["aniso"]]
	_apply_resources(p, yacht)

static func _apply_resources(p: Dictionary, yacht) -> void:
	if yacht == null:
		return
	var env: Environment = yacht.env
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
	if yacht.get("dressing") != null:
		yacht.dressing.set_quality(current)
	if p["ssr"] > 0:
		env.ssr_max_steps = p["ssr"]
	env.volumetric_fog_enabled = p["vol_fog"]
	env.glow_enabled = p["glow"]
	yacht.sun.directional_shadow_mode = p["sun_shadow"]
	yacht.sun.directional_shadow_max_distance = p["dir_max"]
	yacht.table_spot.shadow_enabled = p["spot_shadow"]
	yacht.sea_mat.set_shader_parameter("detail_amount", p["sea_detail"])
	yacht.sky.radiance_size = p["sky_radiance"]
	yacht.sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
