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
uniform float base_rough = 0.12;
uniform sampler2D detail_normal : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D foam_noise : repeat_enable, filter_linear_mipmap;
uniform float flow_speed = 2.2;
uniform float foam_amount = 1.0;
uniform float whitecap = 0.5;            // witkoppen op open zee (meer bij wind/schemering)
uniform vec3 foam_color : source_color = vec3(0.9, 0.9, 0.88);
uniform float stern_z = -5.4;
uniform float hull_x = 7.2;
uniform float bow_z = 23.4;
uniform float uw_light = 0.0;           // onderwaterlampen (0 overdag)
uniform vec3 uw_color : source_color = vec3(0.1, 0.75, 1.0);

varying vec3 wpos;
varying vec2 bpos;            // onverplaatste positie (voor de golfnormaal)
uniform vec3 sun_dir_w = vec3(0.4, 0.2, -0.9);
uniform vec3 haze_color : source_color = vec3(0.85, 0.8, 0.74);
uniform float horizon_haze = 0.55;

const int N = 8;
// Gerstner-golven: een lange deining, een windzee en korte golfjes; richtingen gespreid rond de wind.
const vec2 DIRS[8] = vec2[8](vec2(0.95, 0.31), vec2(0.80, -0.60), vec2(0.99, 0.12), vec2(0.62, 0.78),
		vec2(0.30, -0.95), vec2(0.88, 0.47), vec2(-0.20, 0.98), vec2(0.70, -0.71));
const float LEN[8] = float[8](42.0, 23.0, 13.5, 9.0, 6.2, 4.1, 2.7, 1.8);
const float AMP[8] = float[8](0.16, 0.10, 0.065, 0.040, 0.026, 0.016, 0.009, 0.005);
const float STEEP = 0.55;           // Gerstner-steilheid (0 = sinus, 1 = scherpe kammen)

// hoogte, horizontale verplaatsing en de analytische normaal (Gerstner, GPU Gems 1 hfst. 1)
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

vec3 gerstner(vec2 p, float t, float dist, out vec3 nrm) {
	vec3 d = vec3(0.0);
	vec3 n = vec3(0.0, 1.0, 0.0);
	for (int i = 0; i < N; i++) {
		float k = 6.28318 / LEN[i];
		float w = sqrt(9.81 * k);
		float ph = k * dot(DIRS[i], p) - w * t + float(i) * 1.7;
		// korte golven vervagen met de afstand (geen glinster-aliasing of harde zonvlek aan de horizon)
		float a = AMP[i] * (1.0 - smoothstep(LEN[i] * 5.0, LEN[i] * 40.0, dist));
		float q = STEEP / (k * AMP[i] * float(N));
		float c = cos(ph);
		float s = sin(ph);
		d.xz += q * a * DIRS[i] * c;
		d.y += a * s;
		float wa = k * a;
		n.xz -= DIRS[i] * wa * c;
		n.y -= q * wa * s;
	}
	nrm = normalize(n);
	return d;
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
	bpos = wpos.xz;
	float vdist = length(wpos.xz - CAMERA_POSITION_WORLD.xz);
	vec3 gn;
	float fade = 1.0 - smoothstep(30.0, 115.0, vdist);
	vec3 d = gerstner(flowp(wpos.xz), TIME, vdist, gn);
	VERTEX += d * fade * wave_amp;
	wpos += d * fade * wave_amp;
}

void fragment() {
	vec2 fp = flowp(bpos);
	float dist = length(wpos.xz - CAMERA_POSITION_WORLD.xz);
	vec3 gn;
	vec3 gd = gerstner(fp, TIME, dist, gn);
	float h = gd.y;
	float nf = 1.0 / (1.0 + dist * 0.012);
	vec3 n = normalize(vec3(gn.x * wave_amp, gn.y, gn.z * wave_amp));
	vec2 d1 = texture(detail_normal, fp * 0.23 + vec2(TIME * 0.011, TIME * 0.007)).xy * 2.0 - 1.0;
	vec2 d2 = texture(detail_normal, fp * 0.61 - vec2(TIME * 0.017, -TIME * 0.012)).xy * 2.0 - 1.0;
	vec2 d3 = texture(detail_normal, fp * 1.9 + vec2(-TIME * 0.02, TIME * 0.015)).xy * 2.0 - 1.0;
	n.xz += (d1 * 0.16 + d2 * 0.12 + d3 * 0.06) * detail_amount * nf;
	// schuim en kielzog
	float crest = clamp(h / 0.22 + 0.5, 0.0, 1.0);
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
	// witkoppen op de golftoppen buiten het kielzog
	float capn = texture(foam_noise, fp * 0.34 + vec2(TIME * 0.006, -TIME * 0.004)).r;
	float cap = smoothstep(0.78, 1.0, crest * (0.55 + 0.8 * capn)) * whitecap * (1.0 - smoothstep(40.0, 500.0, dist) * 0.6);
	cap *= 1.0 - foam;
	foam = clamp(foam + cap * 0.75, 0.0, 1.0);
	n = normalize(n);
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ALBEDO = mix(deep_color, foam_color, foam);
	// ruwer naar de verte: de zon wordt een zachte, brede glinsterbaan in plaats van een harde vlek
	ROUGHNESS = mix(base_rough + 0.2 * smoothstep(30.0, 900.0, dist), 0.7, foam);
	SPECULAR = mix(0.45, 0.2, foam);
	vec3 em = scatter_color * scatter_energy * (0.25 + 0.75 * crest * crest) * 0.55;
	// licht dat door een golfkam schijnt (tegenlicht van de zon)
	vec3 vdir = normalize(wpos - CAMERA_POSITION_WORLD);
	float back = pow(max(dot(vdir, normalize(vec3(sun_dir_w.x, 0.0, sun_dir_w.z))), 0.0), 3.0);
	em += scatter_color * scatter_energy * back * crest * crest * 0.6 * smoothstep(-0.05, 0.1, sun_dir_w.y);
	em += scatter_color * scatter_energy * clamp(wake_amount(wpos.xz), 0.0, 1.0) * 0.6;
	// horizonnevel: het water loopt zacht over in de nevel boven de horizon
	float hz = smoothstep(250.0, 5000.0, dist) * horizon_haze;
	em = mix(em, haze_color * 0.22 * scatter_energy, hz);
	ROUGHNESS = mix(ROUGHNESS, 0.45, hz * 0.6);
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
