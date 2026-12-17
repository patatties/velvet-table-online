shader_type spatial;
render_mode diffuse_burley, cull_back;
// Speelkaart uit de kaartatlas (13 x 4 cellen). Afgeronde hoeken via een SDF, fijne papiervezel in de normaal.
// De achterkant (cel y = 4) komt uit een eigen texture in hoge resolutie (assets/brand/card_back*.png): goudfolie op een gekleurd veld,
// met een ivoren rand van hetzelfde papier als de voorkant.

uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D back_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform bool has_back = false;
uniform vec2 grid = vec2(13.0, 4.0);
uniform float corner = 0.075;      // hoekstraal in kaartbreedtes
uniform float aspect = 1.4;        // hoogte / breedte
uniform float tint = 0.72;
instance uniform vec2 cell = vec2(0.0, 0.0);
instance uniform float glow = 0.0;     // winnende kaart: warme gloed en gouden rand
instance uniform float dim = 0.0;      // niet-winnende kaart bij de showdown: iets donkerder
instance uniform float muck = 0.0;     // afgelegde kaart: gedempt en iets grauwer, zodat de muck niet op een levende hand lijkt

float hash21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void fragment() {
	vec2 p = (UV - 0.5) * vec2(1.0, aspect);
	vec2 hs = vec2(0.5, 0.5 * aspect) - vec2(corner);
	vec2 q = abs(p) - hs;
	float sdf = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - corner;
	if (sdf > 0.0) {
		discard;
	}
	float foil = 0.0;
	vec3 c;
	if (has_back && cell.y > 3.5) {
		vec3 b = texture(back_tex, UV).rgb;
		// goud lijnwerk = licht en warm; fluweel = donker. Goud wordt folie (metaal, glanzend).
		foil = smoothstep(0.30, 0.55, b.r) * smoothstep(0.05, 0.18, b.r - b.b);
		float paper = smoothstep(0.48, 0.66, b.b);      // ivoor is ook in blauw licht, goud niet
		foil *= 1.0 - paper;
		c = b * mix(mix(tint * 1.1, 1.0, foil), tint, paper);
	} else {
		vec2 auv = (cell + UV) / grid;
		c = texture(atlas, auv).rgb * tint;
	}
	float edge = smoothstep(0.0, -0.012, sdf);
	c *= mix(0.78, 1.0, edge);
	// muck: koeler en duidelijk donkerder dan een levende (green) kaart of rug
	c = mix(c, vec3(dot(c, vec3(0.3, 0.55, 0.15))) * vec3(0.80, 0.94, 0.88), muck * 0.65);
	c *= mix(1.0, 0.46, muck);
	c = mix(c, vec3(dot(c, vec3(0.3, 0.55, 0.15))), dim * 0.45);
	c *= 1.0 - dim * 0.84;
	// smal houden: de hoekcijfers beginnen op 3% van de kaartbreedte; een brede rand wist de 1 van een 10
	float rim = smoothstep(-0.034, -0.004, sdf) * glow;
	c = mix(c, vec3(0.98, 0.78, 0.34), rim * 0.95);
	ALBEDO = c;
	EMISSION = (vec3(1.0, 0.82, 0.5) * 0.05 + vec3(1.0, 0.7, 0.3) * rim * 2.6) * glow;
	ROUGHNESS = mix(0.82, 0.32, foil);   // mat papier: geen lampreflectie over de cijfers van een gekantelde kaart
	METALLIC = foil * 0.75;
	SPECULAR = mix(0.08, 0.4, foil);
	float n = hash21(floor(UV * vec2(300.0, 420.0)));
	NORMAL_MAP = vec3(0.5 + (n - 0.5) * 0.06, 0.5 + (hash21(floor(UV * 330.0) + 7.0) - 0.5) * 0.06, 1.0);
	NORMAL_MAP_DEPTH = 1.0;
	CLEARCOAT = 0.0;
	CLEARCOAT_ROUGHNESS = 0.3;
}
