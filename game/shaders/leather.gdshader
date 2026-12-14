shader_type spatial;
render_mode diffuse_burley, cull_disabled;
#include "common.gdshaderinc"
// Leer: fijne korrel (voronoi), zachte glans en optionele stiknaden (UV-gebaseerd).

uniform vec3 leather_color : source_color = vec3(0.075, 0.035, 0.03);
uniform float grain_scale = 90.0;
uniform bool stitches = false;
uniform vec3 thread_color : source_color = vec3(0.72, 0.58, 0.32);
uniform float stitch_rows = 2.0;
uniform vec2 stitch_v = vec2(0.17, 0.33);
uniform float stitch_density = 110.0;
uniform vec2 uv_stretch = vec2(1.0, 1.0);
uniform bool triplanar = false;

varying vec3 lpos;
varying vec3 lnrm;

void vertex() {
	lpos = VERTEX * model_scale(MODEL_MATRIX);
	lnrm = NORMAL;
}

void fragment() {
	vec2 g_uv;
	if (triplanar) {
		vec3 an = abs(lnrm);
		g_uv = an.y > an.x && an.y > an.z ? lpos.xz : (an.x > an.z ? lpos.zy : lpos.xy);
		g_uv *= grain_scale * 0.35;
	} else {
		g_uv = UV * uv_stretch * grain_scale;
	}
	float v1 = voronoi(g_uv);
	float v2 = voronoi(g_uv * 2.7 + 4.0);
	float pebble = smoothstep(0.0, 0.55, v1) * 0.7 + 0.3 * v2;
	vec3 col = leather_color * (0.8 + 0.4 * pebble);
	float groove = 0.0;
	float thread = 0.0;
	if (stitches) {
		for (int k = 0; k < 2; k++) {
			float vc = k == 0 ? stitch_v.x : stitch_v.y;
			float dv = abs(UV.y - vc);
			float dash = smoothstep(0.1, 0.0, abs(fract(UV.x * stitch_density) - 0.5) - 0.28);
			float seam = smoothstep(0.014, 0.004, dv);
			thread = max(thread, seam * dash);
			groove = max(groove, smoothstep(0.03, 0.006, dv) * 0.5);
		}
	}
	col = mix(col * (1.0 - groove * 0.45), thread_color * (0.8 + 0.2 * pebble), thread);
	ALBEDO = col;
	ROUGHNESS = mix(0.42 + 0.2 * (1.0 - pebble), 0.8, thread);
	SPECULAR = 0.55;
	float e = 0.02;
	float hx = voronoi(g_uv + vec2(e, 0.0)) - voronoi(g_uv - vec2(e, 0.0));
	float hy = voronoi(g_uv + vec2(0.0, e)) - voronoi(g_uv - vec2(0.0, e));
	NORMAL_MAP = normalize(vec3(-hx * 0.45, -hy * 0.45 + groove * 0.4, 1.0)) * 0.5 + 0.5;
	CLEARCOAT = 0.1;
	CLEARCOAT_ROUGHNESS = 0.35;
}
