shader_type spatial;
render_mode diffuse_burley;
// Pokerfiche: kleur met witte randstrepen (inlay) rondom, een ringlijn en een lichte middenschijf met het embleem.

uniform vec3 base_color : source_color = vec3(0.7, 0.1, 0.1);
uniform vec3 stripe_color : source_color = vec3(0.92, 0.9, 0.84);
uniform vec3 inlay_color : source_color = vec3(0.85, 0.8, 0.7);
uniform float chip_radius = 0.03;
uniform int segments = 8;
uniform sampler2D emblem_tex : hint_default_transparent, filter_linear_mipmap_anisotropic, repeat_disable;
uniform bool has_emblem = false;

varying vec3 lp;
varying vec3 ln;

void vertex() {
	lp = VERTEX;
	ln = NORMAL;
}

void fragment() {
	float r = length(lp.xz) / chip_radius;
	float ang = atan(lp.z, lp.x) / 6.28318 + 0.5;
	float seg = fract(ang * float(segments));
	vec3 col = base_color;
	float rough = 0.5;     // klei is mat: te glad en het bovenvlak spiegelt de lucht (leek een gat)
	if (abs(ln.y) > 0.8) {
		// bovenvlak
		float spot = step(0.30, seg) * step(seg, 0.70) * smoothstep(0.80, 0.83, r);
		float ring = smoothstep(0.012, 0.0, abs(r - 0.72));
		float disc = smoothstep(0.64, 0.62, r);
		float disc_ring = smoothstep(0.012, 0.0, abs(r - 0.54));
		col = mix(col, stripe_color, max(spot, ring * 0.9));
		col = mix(col, inlay_color, disc);
		col = mix(col, base_color * 0.85, disc_ring * disc);
		rough = mix(0.58, 0.66, disc);
		if (has_emblem) {
			// embleem klein in de middenschijf, in de kleur van de fiche gedrukt (onderkant gespiegeld)
			vec2 euv = vec2(lp.x, lp.z * sign(ln.y)) / (chip_radius * 1.02) + 0.5;
			float e = texture(emblem_tex, euv).a * disc;
			// op lichte fiches (1, 100000) donkerder, anders valt het embleem weg
			float lum = dot(base_color, vec3(0.3, 0.59, 0.11));
			col = mix(col, base_color * mix(0.8, 0.3, smoothstep(0.35, 0.6, lum)), e * 0.9);
		}
	} else {
		// zijkant en afschuining: strepen in de lengte
		// randinlegstukjes (edge spots): ~40% van de rand, de kleur van de waarde blijft overheersen
		float stripe = step(0.30, seg) * step(seg, 0.70);
		col = mix(base_color * 0.9, stripe_color, stripe);
	}
	ALBEDO = col;
	ROUGHNESS = rough;
	SPECULAR = 0.25;
	CLEARCOAT = 0.08;
	CLEARCOAT_ROUGHNESS = 0.45;
}
