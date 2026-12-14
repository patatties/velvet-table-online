shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// Zee: som van golven in vertex (alleen dichtbij) en per pixel (analytische normaal + twee bewegende detailnormalen).
// Reflectie van lucht en zon komt uit de omgeving (sky radiance); hier kleur, ruwheid, onderwater-verstrooiing,
// schuim langs de romp, een kielzog (schroefwater + Kelvin-golven) en onderwaterlampen aan de spiegel.
// Het jacht vaart langzaam: het water stroomt met `flow_speed` m/s van voor naar achter (-z).

uniform vec3 deep_color : source_color = vec3(0.004, 0.025, 0.04);
uniform vec3 scatter_color : source_color = vec3(0.02, 0.22, 0.24);
uniform float scatter_energy = 1.0;
uniform float wave_amp = 1.0;
uniform float detail_amount = 1.0;
uniform float base_rough = 0.095;
uniform sampler2D detail_normal : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D foam_noise : repeat_enable, filter_linear_mipmap;
uniform float flow_speed = 2.2;
uniform float foam_amount = 1.0;
uniform vec3 foam_color : source_color = vec3(0.9, 0.9, 0.88);
uniform float stern_z = -5.4;
uniform float hull_x = 7.2;
uniform float bow_z = 23.4;
uniform float uw_light = 0.0;           // onderwaterlampen (0 overdag)
uniform vec3 uw_color : source_color = vec3(0.1, 0.75, 1.0);

varying vec3 wpos;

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

vec2 flowp(vec2 p) {
	return p + vec2(0.0, flow_speed * TIME);
}

// hoeveelheid schuim (0..1) door romp en kielzog
float wake_amount(vec2 p) {
	float ax = abs(p.x);
	float behind = stern_z - p.y;
	float w = 0.0;
	if (behind > 0.0) {
		// schroefwater: breed, turbulent, dooft langzaam uit
		float ww = 4.2 + behind * 0.07;
		w += exp(-behind / 140.0) * smoothstep(ww, ww * 0.25, ax) * (0.55 + 0.45 * exp(-behind / 12.0));
		// Kelvin-armen
		float arm = hull_x - 0.3 + behind * 0.34;
		float s = 0.7 + behind * 0.035;
		w += 0.75 * exp(-behind / 160.0) * exp(-pow(ax - arm, 2.0) / (2.0 * s * s)) * smoothstep(0.0, 6.0, behind);
		// direct achter de spiegel: kolkend wit
		w += smoothstep(5.0, 0.0, behind) * smoothstep(hull_x + 0.5, hull_x - 1.5, ax) * 0.8;
	} else if (p.y < bow_z) {
		// langs de romp
		float d = ax - hull_x;
		w += smoothstep(1.6, 0.0, d) * step(-0.2, d) * 0.7;
	}
	return clamp(w, 0.0, 1.2);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float vdist = length(wpos.xz - CAMERA_POSITION_WORLD.xz);
	vec2 g;
	float fade = 1.0 - smoothstep(25.0, 110.0, vdist);
	float h = wave_h(flowp(wpos.xz), TIME, g);
	VERTEX.y += h * fade * wave_amp;
}

void fragment() {
	vec2 g;
	vec2 fp = flowp(wpos.xz);
	float h = wave_h(fp, TIME, g);
	float dist = length(wpos.xz - CAMERA_POSITION_WORLD.xz);
	float nf = 1.0 / (1.0 + dist * 0.012);
	vec3 n = normalize(vec3(-g.x * wave_amp, 1.0, -g.y * wave_amp));
	vec2 d1 = texture(detail_normal, fp * 0.23 + vec2(TIME * 0.011, TIME * 0.007)).xy * 2.0 - 1.0;
	vec2 d2 = texture(detail_normal, fp * 0.61 - vec2(TIME * 0.017, -TIME * 0.012)).xy * 2.0 - 1.0;
	vec2 d3 = texture(detail_normal, fp * 1.9 + vec2(-TIME * 0.02, TIME * 0.015)).xy * 2.0 - 1.0;
	n.xz += (d1 * 0.22 + d2 * 0.16 + d3 * 0.07) * detail_amount * nf;
	// schuim en kielzog
	float wk = wake_amount(wpos.xz) * foam_amount;
	float foam = 0.0;
	if (wk > 0.001) {
		float f1 = texture(foam_noise, vec2(fp.x * 0.16, fp.y * 0.045) + vec2(TIME * 0.004, 0.0)).r;
		float f2 = texture(foam_noise, fp * 0.5 - vec2(0.0, TIME * 0.03)).r;
		float f = f1 * 0.55 + f2 * 0.45;
		foam = smoothstep(1.0 - wk, 1.25 - wk, f) * clamp(wk * 1.6, 0.0, 1.0);
		// het kielzog maakt het water ook vlakker en lichter
		n.xz *= 1.0 - 0.5 * clamp(wk, 0.0, 1.0);
		n.xz += (vec2(f2, f1) - 0.5) * wk * 0.3;
	}
	n = normalize(n);
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	float crest = clamp(h / 0.12 + 0.5, 0.0, 1.0);
	ALBEDO = mix(deep_color, foam_color, foam);
	ROUGHNESS = mix(base_rough + 0.12 * smoothstep(40.0, 600.0, dist), 0.7, foam);
	SPECULAR = mix(0.5, 0.2, foam);
	vec3 em = scatter_color * scatter_energy * (0.25 + 0.75 * crest * crest) * 0.55;
	em += scatter_color * scatter_energy * clamp(wake_amount(wpos.xz), 0.0, 1.0) * 0.6;
	// onderwaterlampen aan de spiegel
	if (uw_light > 0.001) {
		float gl = 0.0;
		for (int i = 0; i < 4; i++) {
			vec2 c = vec2(-3.0 + 2.0 * float(i), stern_z - 1.6);
			vec2 dd = wpos.xz - c;
			gl += exp(-dot(dd, dd) / 3.0);
		}
		em += uw_color * gl * uw_light * (1.0 - foam * 0.7);
	}
	EMISSION = em;
}
