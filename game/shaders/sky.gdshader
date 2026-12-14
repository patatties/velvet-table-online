shader_type sky;
// Eigen luchtshader voor zonsondergang: kleurverloop op basis van zonshoogte, zonneschijf en halo, wolken in twee lagen, sterren.

uniform vec3 sun_dir = vec3(0.25, 0.12, -0.96);
uniform float cloud_time = 0.0;
uniform float cover = 0.52;
uniform float cloud_scale = 0.28;
uniform sampler2D cloud_noise : repeat_enable, filter_linear_mipmap;

const float KE[6] = float[6](14.0, 6.0, 0.0, -5.0, -10.0, -18.0);
const vec3 ZEN[6] = vec3[6](vec3(0.17, 0.38, 0.78), vec3(0.18, 0.36, 0.68), vec3(0.14, 0.24, 0.52), vec3(0.07, 0.12, 0.34), vec3(0.025, 0.04, 0.15), vec3(0.004, 0.007, 0.028));
const vec3 MID[6] = vec3[6](vec3(0.42, 0.60, 0.84), vec3(0.55, 0.57, 0.70), vec3(0.55, 0.38, 0.50), vec3(0.30, 0.25, 0.45), vec3(0.08, 0.10, 0.26), vec3(0.014, 0.022, 0.07));
const vec3 HOR[6] = vec3[6](vec3(1.00, 0.80, 0.55), vec3(1.00, 0.62, 0.30), vec3(1.00, 0.45, 0.15), vec3(0.80, 0.38, 0.35), vec3(0.30, 0.22, 0.38), vec3(0.05, 0.07, 0.15));
const vec3 SUN[6] = vec3[6](vec3(1.00, 0.86, 0.62), vec3(1.00, 0.70, 0.35), vec3(1.00, 0.50, 0.20), vec3(1.00, 0.40, 0.20), vec3(0.8, 0.4, 0.3), vec3(0.5, 0.5, 0.6));

vec3 lin(vec3 c) { return pow(c, vec3(2.2)); }

void pick(float e, out vec3 zen, out vec3 mid, out vec3 hor, out vec3 sunc) {
	int i = 0;
	for (int k = 0; k < 5; k++) {
		if (e < KE[k + 1]) i = k + 1;
	}
	i = min(i, 5);
	int a = max(i - 1, 0);
	int b = i;
	float t = 0.0;
	if (e >= KE[0]) { a = 0; b = 0; }
	else if (e <= KE[5]) { a = 5; b = 5; }
	else { t = clamp((KE[a] - e) / (KE[a] - KE[b]), 0.0, 1.0); t = t * t * (3.0 - 2.0 * t); }
	zen = lin(mix(ZEN[a], ZEN[b], t));
	mid = lin(mix(MID[a], MID[b], t));
	hor = lin(mix(HOR[a], HOR[b], t));
	sunc = lin(mix(SUN[a], SUN[b], t));
}

float hash31(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

float cloud_density(vec2 uv, float t) {
	float n = texture(cloud_noise, uv + vec2(t * 0.004, t * 0.0015)).r * 0.56;
	n += texture(cloud_noise, uv * 2.3 + vec2(0.31, 0.77) + vec2(t * 0.007, 0.0)).r * 0.30;
	n += texture(cloud_noise, uv * 5.1 + vec2(0.6, 0.2) + vec2(t * 0.01, 0.0)).r * 0.14;
	return n;
}

void sky() {
	vec3 d = EYEDIR;
	vec3 sd = normalize(sun_dir);
	float e = degrees(asin(clamp(sd.y, -1.0, 1.0)));
	vec3 zen, mid, hor, sunc;
	pick(e, zen, mid, hor, sunc);
	float y = max(d.y, 0.0);
	float sdot = max(dot(d, sd), 0.0);
	vec2 hd = normalize(d.xz + vec2(0.0001));
	vec2 hs = normalize(sd.xz + vec2(0.0001));
	float az = max(dot(hd, hs), 0.0);
	// kleurverloop
	vec3 col = mix(hor, mid, smoothstep(0.0, 0.22, y));
	col = mix(col, zen, smoothstep(0.12, 0.85, y));
	// gloed rond de zon, sterker nabij de horizon
	float sunlow = clamp(1.0 - abs(e) / 22.0, 0.0, 1.0);
	col += hor * pow(az, 3.0) * exp(-y * 7.0) * 0.9 * sunlow;
	col += sunc * pow(sdot, 5.0) * 0.10 * (0.4 + sunlow);
	col += sunc * pow(sdot, 48.0) * 0.5;
	col += sunc * smoothstep(0.99996, 0.99999, sdot) * 9.0;
	// onder de horizon: donker, zodat omgevingslicht niet te fel is
	if (d.y < 0.0) {
		col = mix(hor, hor * 0.08, smoothstep(0.0, -0.3, d.y));
	}
	// sterren
	float night = smoothstep(-6.0, -15.0, e);
	vec3 stars = vec3(0.0);
	if (night > 0.001 && d.y > 0.0) {
		vec3 sp = d * 260.0;
		vec3 cell = floor(sp);
		float h = hash31(cell);
		vec3 f = fract(sp) - 0.5 - (vec3(hash31(cell + 1.7), hash31(cell + 5.3), hash31(cell + 9.1)) - 0.5) * 0.5;
		float s = smoothstep(0.22, 0.0, length(f)) * step(0.9955, h);
		stars = vec3(1.0, 0.95, 0.9) * s * night * smoothstep(0.02, 0.3, d.y) * (0.5 + 1.5 * hash31(cell + 3.1));
	}
	// wolken
	float alpha = 0.0;
	vec3 ccol = vec3(0.0);
	if (d.y > 0.01) {
		vec2 uv = d.xz / (d.y + 0.05) * cloud_scale;
		float n = cloud_density(uv, cloud_time);
		float dens = smoothstep(cover, cover + 0.2, n);
		vec2 toward = hs * 0.035;
		float n2 = cloud_density(uv + toward, cloud_time);
		float lit = clamp(0.55 + (n - n2) * 7.0, 0.0, 1.0);
		float hfade = smoothstep(0.0, 0.22, d.y);
		vec3 shadow = mix(zen, hor, 0.25) * 0.5 + hor * 0.05;
		vec3 bright = sunc * (1.05 + 1.0 * sunlow);
		float sunside = az * 0.5 + 0.5;
		ccol = mix(shadow, bright, lit * (0.25 + 0.75 * sunside));
		ccol = mix(ccol, hor * 1.5, (1.0 - smoothstep(0.0, 0.3, d.y)) * 0.5 * sunlow);
		// ijle sluierwolken
		vec2 uv2 = vec2(uv.x * 0.45, uv.y * 1.9) + vec2(7.3, 1.1);
		float c2 = smoothstep(0.50, 0.78, cloud_density(uv2, cloud_time * 0.5));
		vec3 c2col = mix(shadow * 1.4, sunc * 1.2, 0.35 + 0.65 * sunside);
		float a1 = dens * hfade * 0.95;
		float a2 = c2 * hfade * 0.35 * (1.0 - a1);
		ccol = (ccol * a1 + c2col * a2) / max(a1 + a2, 0.0001);
		alpha = clamp(a1 + a2, 0.0, 1.0);
	}
	col = mix(col + stars, ccol, alpha);
	COLOR = col;
}
