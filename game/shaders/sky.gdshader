shader_type sky;
// Lucht: drie gefotografeerde HDRI's (Poly Haven, CC0; zie assets/environment/LICENSE.txt) die met de zonshoogte
// in elkaar overvloeien: gouden uur -> zonsondergang -> schemering. Elke HDRI is gedraaid zodat zijn zon op onze
// zonsrichting staat. De gebakken zon wordt afgetopt en vervangen door een eigen zonneschijf en halo, zodat
// zonlicht, schaduwen en lucht altijd kloppen. Sterren en een warme horizonnevel komen er procedureel bij.

uniform vec3 sun_dir = vec3(0.25, 0.12, -0.96);
uniform float sun_az = 0.4189;          // radialen, azimut van onze zon (atan(x, -z))
uniform sampler2D sky_a : repeat_enable, filter_linear_mipmap;
uniform sampler2D sky_b : repeat_enable, filter_linear_mipmap;
uniform sampler2D sky_c : repeat_enable, filter_linear_mipmap;
uniform vec3 sun_u = vec3(0.6138, 0.6050, 0.6030);   // u-coordinaat van de zon in elke HDRI
uniform vec3 weights = vec3(1.0, 0.0, 0.0);          // overvloeien a/b/c (som = 1)
uniform vec3 gains = vec3(1.0, 1.0, 1.0);            // belichting per HDRI
uniform vec3 tint_a : source_color = vec3(1.0);
uniform vec3 tint_b : source_color = vec3(1.0);
uniform vec3 tint_c : source_color = vec3(1.0);
uniform float below_deg = 8.0;                       // hoeveel graden onder de horizon de uitsnede doorloopt
uniform float sun_cap = 4.0;                         // aftoppen van de gebakken zon
uniform vec3 sun_color : source_color = vec3(1.0, 0.7, 0.4);
uniform float sun_disc = 1.0;                        // 0 = zon onder
uniform vec3 haze_color : source_color = vec3(1.0, 0.6, 0.35);
uniform float haze_amount = 0.5;
uniform float night = 0.0;
uniform float saturation = 1.0;
uniform float drift = 0.0;                           // langzaam draaien van de wolken (radialen)

float hash31(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

vec3 sample_sky(sampler2D tex, float su, vec3 d, float lod) {
	float phi = atan(d.x, -d.z) + drift;
	float u = su - (phi - sun_az) / 6.2831853;
	float theta = acos(clamp(d.y, -1.0, 1.0));             // 0 = zenit
	float v = theta / radians(90.0 + below_deg);
	v = min(v, 0.999);
	vec3 c = textureLod(tex, vec2(fract(u), v), lod).rgb;
	// gebakken zon aftoppen (wij tekenen hem zelf)
	float l = dot(c, vec3(0.2126, 0.7152, 0.0722));
	c *= min(1.0, sun_cap / max(l, 1e-4));
	return c;
}

void sky() {
	vec3 d = EYEDIR;
	vec3 sd = normalize(sun_dir);
	vec3 dd = d;
	// onder de horizon: de horizonrij herhalen (zee dekt dit af; alleen voor omgevingslicht en reflecties)
	if (dd.y < -0.12) {
		dd = normalize(vec3(d.x, -0.12, d.z));
	}
	float lod = AT_CUBEMAP_PASS ? 3.5 : 0.0;
	vec3 col = vec3(0.0);
	if (weights.x > 0.001) col += sample_sky(sky_a, sun_u.x, dd, lod) * gains.x * tint_a * weights.x;
	if (weights.y > 0.001) col += sample_sky(sky_b, sun_u.y, dd, lod) * gains.y * tint_b * weights.y;
	if (weights.z > 0.001) col += sample_sky(sky_c, sun_u.z, dd, lod) * gains.z * tint_c * weights.z;
	float lum = dot(col, vec3(0.2126, 0.7152, 0.0722));
	col = mix(vec3(lum), col, saturation);
	// warme nevel langs de horizon, sterker richting de zon
	float y = max(d.y, 0.0);
	vec2 hd = normalize(d.xz + vec2(0.0001));
	vec2 hs = normalize(sd.xz + vec2(0.0001));
	float az = max(dot(hd, hs), 0.0);
	float band = exp(-y * 14.0);
	col += haze_color * band * haze_amount * (0.35 + 0.65 * pow(az, 4.0));
	// eigen zon: schijf, corona en brede gloed
	float sdot = max(dot(d, sd), 0.0);
	col += sun_color * pow(sdot, 900.0) * 1.6 * sun_disc;
	col += sun_color * pow(sdot, 90.0) * 0.45 * sun_disc;
	col += sun_color * pow(sdot, 9.0) * 0.12 * sun_disc;
	col += sun_color * smoothstep(0.99996, 0.999985, sdot) * 14.0 * sun_disc * smoothstep(-0.012, 0.004, d.y);
	// sterren
	if (night > 0.001 && d.y > 0.0) {
		vec3 sp = d * 260.0;
		vec3 cell = floor(sp);
		float h = hash31(cell);
		vec3 f = fract(sp) - 0.5 - (vec3(hash31(cell + 1.7), hash31(cell + 5.3), hash31(cell + 9.1)) - 0.5) * 0.5;
		float s = smoothstep(0.22, 0.0, length(f)) * step(0.9955, h);
		col += vec3(1.0, 0.95, 0.9) * s * night * smoothstep(0.02, 0.3, d.y) * (0.5 + 1.5 * hash31(cell + 3.1));
	}
	COLOR = max(col, vec3(0.0));
}
