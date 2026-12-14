shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// Zee: som van golven in vertex (alleen dichtbij) en per pixel (analytische normaal + twee bewegende detailnormalen).
// Reflectie van lucht en zon komt uit de omgeving (sky radiance); hier alleen kleur, ruwheid en onderwater-verstrooiing.

uniform vec3 deep_color : source_color = vec3(0.004, 0.025, 0.04);
uniform vec3 scatter_color : source_color = vec3(0.02, 0.22, 0.24);
uniform float scatter_energy = 1.0;
uniform float wave_amp = 1.0;
uniform float detail_amount = 1.0;
uniform float base_rough = 0.095;
uniform sampler2D detail_normal : hint_normal, repeat_enable, filter_linear_mipmap;

varying vec3 wpos;
varying float vdist;

const int N = 5;
const vec2 DIRS[5] = vec2[5](vec2(0.95, 0.31), vec2(0.62, -0.78), vec2(-0.35, 0.94), vec2(0.18, 0.98), vec2(-0.88, -0.47));
const float LEN[5] = float[5](16.0, 9.5, 5.6, 3.3, 1.9);
const float AMP[5] = float[5](0.085, 0.055, 0.030, 0.014, 0.007);

float wave_h(vec2 p, float t, out vec2 grad) {
	float h = 0.0;
	grad = vec2(0.0);
	for (int i = 0; i < N; i++) {
		float k = 6.28318 / LEN[i];
		float w = sqrt(9.81 * k);
		float ph = k * dot(DIRS[i], p) - w * t + float(i) * 1.7;
		h += AMP[i] * sin(ph);
		grad += AMP[i] * k * cos(ph) * DIRS[i];
	}
	return h;
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vdist = length(wpos.xz - CAMERA_POSITION_WORLD.xz);
	vec2 g;
	float fade = 1.0 - smoothstep(25.0, 110.0, vdist);
	float h = wave_h(wpos.xz, TIME, g);
	VERTEX.y += h * fade * wave_amp;
}

void fragment() {
	vec2 g;
	float h = wave_h(wpos.xz, TIME, g);
	float dist = length(wpos.xz - CAMERA_POSITION_WORLD.xz);
	float nf = 1.0 / (1.0 + dist * 0.012);
	vec3 n = normalize(vec3(-g.x * wave_amp, 1.0, -g.y * wave_amp));
	vec2 d1 = texture(detail_normal, wpos.xz * 0.23 + vec2(TIME * 0.011, TIME * 0.007)).xy * 2.0 - 1.0;
	vec2 d2 = texture(detail_normal, wpos.xz * 0.61 - vec2(TIME * 0.017, -TIME * 0.012)).xy * 2.0 - 1.0;
	vec2 d3 = texture(detail_normal, wpos.xz * 1.9 + vec2(-TIME * 0.02, TIME * 0.015)).xy * 2.0 - 1.0;
	n.xz += (d1 * 0.22 + d2 * 0.16 + d3 * 0.07) * detail_amount * nf;
	n = normalize(n);
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	float crest = clamp(h / 0.12 + 0.5, 0.0, 1.0);
	ALBEDO = deep_color;
	ROUGHNESS = base_rough + 0.12 * smoothstep(40.0, 600.0, dist);
	SPECULAR = 0.5;
	EMISSION = scatter_color * scatter_energy * (0.25 + 0.75 * crest * crest) * 0.55;
}
