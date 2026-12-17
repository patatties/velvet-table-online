// Gedeeld door rocketbox_skin(.lite).gdshader: huid en kleding van de realistische personages (Rocketbox-texturen).
// albedo + normal map + specular map (grijswaarde) -> PBR: ruwheid en specular per pixel, subsurface scattering alleen op huid.
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D spec_tex : hint_default_white, filter_linear_mipmap;
uniform float normal_depth = 1.0;
uniform float skin_rough = 0.62;      // ruwheid van huid bij spec = 0
uniform float skin_rough_spec = 0.4;  // ruwheid van huid bij spec = 1
uniform float cloth_rough = 0.86;     // niet-huid (kleding; op het hoofd: haar, ogen, tanden) bij spec = 0
uniform float cloth_rough_spec = 0.42;
uniform float skin_min_bright = 0.12; // donkerder dan dit is geen huid (haar op de hoofdtextuur)
uniform float skin_sss = 0.5;
uniform float albedo_gain = 1.0;
uniform vec3 tint : source_color = vec3(1.0);   // tint van kleding (niet op huid)
uniform vec3 skin_gain = vec3(1.0);   // huidtint (lineaire versterking): handen gelijk aan een gemaakt gezicht
uniform vec3 skin_gain_more = vec3(1.0);   // idem voor hals, armen en benen (op de textuur vaak een andere kleur dan de handen)
uniform float glow = 0.0;             // gloed als de speler aan de beurt is
uniform vec3 glow_color : source_color = vec3(0.55, 0.40, 0.12);

// Elleboog-correctie (review VT-063/075): de geschilderde huid/sleeve verliest volume en knikt hard als de arm
// buigt. In rustruimte van de mesh (Z omhoog) liggen de ellebogen op vaste plekken; de rig geeft per frame de
// richting (in rustruimte) en grootte van de correctie. 0 = uit.
uniform vec3 elbow_l_pos = vec3(0.0);
uniform vec3 elbow_r_pos = vec3(0.0);
uniform float elbow_radius = 0.0;
instance uniform vec3 elbow_l_dir = vec3(0.0);
instance uniform vec3 elbow_r_dir = vec3(0.0);

void vertex() {
	if (elbow_radius > 0.0) {
		float wl = 1.0 - smoothstep(0.0, elbow_radius, distance(VERTEX, elbow_l_pos));
		float wr = 1.0 - smoothstep(0.0, elbow_radius, distance(VERTEX, elbow_r_pos));
		VERTEX += elbow_l_dir * wl + elbow_r_dir * wr;
	}
}

// Handen gelijk met het gezicht (zie skin_match.gd): de kledingtextuur heeft een andere huidkleur dan de hoofdtextuur.
uniform vec3 face_skin = vec3(0.0);   // lineaire huidkleur van het gezicht; 0 = uit
uniform vec3 hand_skin = vec3(1.0);   // idem van de handen in deze textuur
uniform sampler2D hand_mask : hint_default_black, filter_linear_mipmap;   // wit = hand
uniform float bare_arms = 0.0;        // 1 = ook de huid buiten de handen (blote armen)

// Zelfde kleur als het gezicht, met behoud van tekening (aders, plooien, nagels) en een iets lichtere handpalm.
vec3 match_face(vec3 c) {
	const vec3 LUM = vec3(0.2126, 0.7152, 0.0722);
	vec3 g = c * face_skin / hand_skin;
	float y = dot(face_skin, LUM) * pow(max(dot(c, LUM), 0.0001) / dot(hand_skin, LUM), 0.75);
	// handen liggen in het warme licht van de tafellamp, het gezicht niet: een fractie minder verzadigd
	// een bruine huid (weinig blauw, zoals die van de dealer) wordt onder die lamp het snelst oranje: daar meer, en iets minder rood
	float brown = smoothstep(4.4, 6.0, face_skin.r / max(face_skin.b, 0.0001));
	vec3 hue = mix(g / max(dot(g, LUM), 0.0001), face_skin / dot(face_skin, LUM), 0.6);
	return y * mix(vec3(1.0), hue, mix(0.92, 0.78, brown)) * mix(vec3(1.0), vec3(0.88, 0.97, 1.0), brown);
}

// Huidmasker uit de kleur: warme tinten (r > g > b) met matige verzadiging.
float skin_mask(vec3 c) {
	float mx = max(c.r, max(c.g, c.b));
	float mn = min(c.r, min(c.g, c.b));
	float sat = (mx - mn) / max(mx, 0.0001);
	float rg = c.r - c.g;
	float gb = c.g - c.b;
	// huid: rood boven groen minstens zoveel als groen boven blauw (blond haar is geler), matige verzadiging
	float hue = smoothstep(-0.01, 0.03, rg - gb * 0.8) * smoothstep(0.0, 0.03, rg) * smoothstep(-0.03, 0.01, gb);
	return hue * smoothstep(0.1, 0.2, sat) * (1.0 - smoothstep(0.68, 0.8, sat)) * smoothstep(skin_min_bright, skin_min_bright + 0.08, mx);
}

void fragment() {
	vec3 c = texture(albedo_tex, UV).rgb * albedo_gain;
	float sk = skin_mask(c);
	if (face_skin.r > 0.0) {
		float hand = texture(hand_mask, UV).r;
		c = mix(c, match_face(c), max(hand, sk * bare_arms));
		sk = max(sk, hand);
	}
	// gekozen huidtint: alleen in de huidzones (UV2, zie _skin_zone) en alleen op warme kleuren (niet op schoenen of sieraden)
	float warm = UV2.x * smoothstep(0.0, 0.03, c.r - c.g) * smoothstep(-0.005, 0.02, c.g - c.b) * smoothstep(0.08, 0.16, c.r);
	ALBEDO = mix(c * tint, c, sk) * mix(vec3(1.0), mix(skin_gain, skin_gain_more, UV2.y), warm);
	// Zwarte stof (bv. het smokingjasje, review VT-082) blijft zwart maar krijgt net genoeg niveau om revers,
	// mouw en romp van elkaar te scheiden; huid blijft ongemoeid.
	float dark = 1.0 - smoothstep(0.0, 0.10, dot(ALBEDO, vec3(0.3333)));
	ALBEDO += vec3(0.011, 0.012, 0.015) * dark * (1.0 - sk);
	float s = texture(spec_tex, UV).r;
#ifndef LITE
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	NORMAL_MAP_DEPTH = normal_depth;
	SSS_STRENGTH = skin_sss * sk * mix(1.0, clamp(skin_gain.g, 0.0, 1.0), UV2.x);      // donkere huid strooit minder: anders te rood
#endif
	ROUGHNESS = mix(mix(cloth_rough, cloth_rough_spec, s), mix(skin_rough, skin_rough_spec, s), sk);
	SPECULAR = mix(0.34 + 0.46 * s, 0.3 + 0.16 * s, sk);
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	// zachte stofglans langs de randen (wol/satijn krijgen een eigen glansbreedte, los van de huid)
	float sheen = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.2);
	EMISSION = glow_color * glow * rim * (1.0 - sk) + vec3(0.40, 0.43, 0.50) * sheen * 0.055 * (1.0 - sk);
}
