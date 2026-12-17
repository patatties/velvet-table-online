// Haarwortels op de huid (character creator). `g` = 1 onder het haar, aflopend naar 0 vlak buiten de haarlijn. De rand
// valt uiteen in losse haartjes in plaats van een lijn; op afstand lopen die over in een zacht verloop (geen geflikker).
uniform float roots = 0.0;            // 0 = uit (MH01 gebruikt `hairline`)
uniform vec3 root_color : source_color = vec3(0.1, 0.07, 0.05);

float root_hash(vec2 p) {
	p = fract(p * vec2(0.1031, 0.1137));
	p += dot(p, p.yx + 33.33);
	return fract((p.x + p.y) * p.x);
}

float root_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(root_hash(i), root_hash(i + vec2(1.0, 0.0)), f.x), mix(root_hash(i + vec2(0.0, 1.0)), root_hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

float root_mask(vec2 uv, float g) {
	if (g <= 0.004) {
		return 0.0;
	}
	// ~0,3 mm breed en ~5 mm lang; iets golvend, zodat de haartjes niet als een streepjescode naast elkaar staan
	vec2 q = vec2(uv.x + 0.004 * root_noise(uv * 35.0), uv.y) * vec2(950.0, 52.0);
	float far = smoothstep(0.35, 1.1, length(vec2(dFdx(q.x), dFdy(q.x))));
	float n = root_noise(q) * 0.78 + root_noise(q * vec2(0.31, 0.6) + 17.0) * 0.22;
	n = clamp((n - 0.5) * 1.8 + 0.5, 0.0, 1.0);
	float sharp = smoothstep(-0.22, 0.3, g - 0.06 - n * 0.7);
	return mix(sharp, g * g * (3.0 - 2.0 * g), far) * smoothstep(0.0, 0.12, g);
}
