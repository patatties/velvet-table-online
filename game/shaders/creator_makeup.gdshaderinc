// Character creator: make-up, sproeten, leeftijd, vlekken en littekens op het gezicht, en nagellak op de handen.
// De huidshaders (metahuman_skin, metahuman_skin_lite) roepen creator_skin() aan als laatste regel van fragment(). Met
// mk_part 0 (standaard) verandert er niets. De uniforms zet creator_makeup.gd.
// Alle hoofden delen hun UV, dus alles staat op vaste plekken: a = afstand tot de middenlijn, v = hoogte. Geen eigen maskers.
uniform int mk_part = 0;                                    // 0 = niets, 1 = gezicht, 2 = lichaam (nagels)
uniform vec3 mk_shadow_color : source_color = vec3(0.0);
uniform float mk_shadow = 0.0;
uniform float mk_liner = 0.0;
uniform vec3 mk_lip_color : source_color = vec3(0.0);
uniform float mk_lip = 0.0;
uniform float mk_gloss = 0.0;
uniform float mk_blush = 0.0;
uniform float mk_freckles = 0.0;
uniform float mk_age = 0.0;
uniform sampler2D mk_age_color : source_color, filter_linear_mipmap_anisotropic;      // huid van het oudste hoofd: plooien en vlekken
uniform sampler2D mk_age_normal : hint_normal, filter_linear_mipmap_anisotropic;
uniform int mk_mark = 0;
uniform int mk_place = 0;
uniform vec3 mk_nail_color : source_color = vec3(0.0);
uniform float mk_nails = 0.0;                               // dekking
uniform vec4 mk_nail_at[10];                                // nagel in de UV van het lichaam: midden, halve lengte, halve breedte
uniform float mk_nail_dir[10];                              // draaiing

const float MK_LIP_V = 0.5862;                              // spleet tussen de lippen
const vec2 MK_EYE = vec2(0.122, 0.3795);                    // midden van de oogspleet

float mk_hash(vec2 p) {
	p = fract(p * vec2(0.1031, 0.1137));
	p += dot(p, p.yx + 33.33);
	return fract((p.x + p.y) * p.x);
}

float mk_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mk_hash(i), mk_hash(i + vec2(1.0, 0.0)), f.x), mix(mk_hash(i + vec2(0.0, 1.0)), mk_hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

float mk_lum(vec3 c) {
	return dot(c, vec3(0.2126, 0.7152, 0.0722));
}

// Sproeten: in elk vakje hooguit één, met eigen plek, maat en sterkte.
float mk_spots(vec2 uv, float cells, float chance) {
	vec2 q = uv * cells;
	vec2 c = floor(q);
	float h = mk_hash(c + 3.1);
	if (h > chance) {
		return 0.0;
	}
	vec2 at = vec2(0.3) + 0.4 * vec2(mk_hash(c + 11.7), mk_hash(c + 27.3));
	vec2 d = fract(q) - at;
	d += 0.12 * (vec2(mk_noise(q * 5.0), mk_noise(q * 5.0 + 9.0)) - 0.5);
	float r = mix(0.1, 0.28, mk_hash(c + 41.9));
	return (1.0 - smoothstep(r * 0.45, r, length(d))) * mix(0.35, 1.0, mk_hash(c + 5.3));
}

float mk_seg(vec2 p, float len, out float along) {
	along = clamp(p.x / len, -1.0, 1.0);
	return length(p - vec2(along * len, 0.0));
}

void mk_face(vec2 uv, float hair, sampler2D skin_tex, inout vec3 alb, inout vec3 nm, inout float rough, inout float sheen) {
	float a = abs(uv.x - 0.5);
	float bare = 1.0 - hair;
	// --- leeftijd: de plooien en vlekken van een oud gezicht, bovenop de eigen huid
	if (mk_age > 0.0) {
		vec2 w = texture(mk_age_normal, uv).rg - 0.5;
		vec3 fine = texture(mk_age_color, uv).rgb;
		vec3 wide = textureLod(mk_age_color, uv, 5.0).rgb;
		vec3 q = clamp(fine / max(wide, vec3(0.02)), vec3(0.45), vec3(1.35));
		// lippen houden hun kleur; wallen en plooien rond het oog tellen volledig
		float lips = 1.0 - smoothstep(0.7, 1.15, length(vec2(a / 0.092, (uv.y - MK_LIP_V) / 0.046)));
		float k = mk_age * (1.0 - smoothstep(0.76, 0.86, uv.y)) * bare * (1.0 - 0.6 * lips);
		alb *= mix(vec3(1.0), q, k * 0.8);
		alb = mix(alb, vec3(mk_lum(alb)) * vec3(1.07, 0.99, 0.9), k * 0.14);
		nm.rg = clamp(nm.rg + w * k * 1.05, 0.0, 1.0);
		rough = min(1.0, rough + 0.05 * k);
	}
	// --- sproeten: dicht op neus en wangen, verspreid daarbuiten
	if (mk_freckles > 0.0) {
		float zone = smoothstep(0.35, 0.44, uv.y) * (1.0 - smoothstep(0.49, 0.6, uv.y)) * (1.0 - smoothstep(0.14, 0.27, a));
		float lips = 1.0 - smoothstep(0.9, 1.05, length(vec2(a / 0.092, (uv.y - MK_LIP_V) / 0.044)));
		float many = mk_freckles * (0.1 + 0.9 * zone) * step(0.04, uv.y) * (1.0 - lips) * (1.0 - smoothstep(0.72, 0.9, uv.y));
		many *= mix(0.45, 1.3, mk_noise(uv * 22.0));
		float s = max(mk_spots(uv, 170.0, many * 1.1), mk_spots(uv + 0.37, 105.0, many * 0.6));
		alb *= mix(vec3(1.0), vec3(0.5, 0.33, 0.25), s * bare * (0.6 + 0.4 * mk_freckles));
	}
	// --- vlek of litteken
	if (mk_mark > 0) {
		vec3 spot[6] = {vec3(0.65, 0.492, 0.5), vec3(0.35, 0.492, -0.5), vec3(0.552, 0.53, 0.5), vec3(0.468, 0.672, 0.25), vec3(0.57, 0.225, 0.6), vec3(0.615, 0.3, 1.25)};
		vec3 at = spot[mk_place];
		vec2 d = uv - at.xy;
		if (mk_mark <= 2) {                      // moedervlekjes: ~2,5 mm, iets bol
			float n = 0.0007 * (mk_noise(uv * 900.0) - 0.5);
			float r = length(d) + n;
			float s = 1.0 - smoothstep(0.0026, 0.0042, r);
			if (mk_mark == 2) {
				vec2 e = d - vec2(sign(at.x - 0.5) * 0.017, 0.013);
				s = max(s, 0.85 * (1.0 - smoothstep(0.0016, 0.003, length(e) + n)));
			}
			alb = mix(alb, min(alb * vec3(0.34, 0.22, 0.17), vec3(0.16, 0.085, 0.055)), s * 0.9);
		} else if (mk_mark == 3) {               // wijnvlek: grillige rand, egale tint
			float r = length(d * vec2(1.0, 1.25)) + 0.024 * (mk_noise(uv * 48.0 + 4.0) - 0.5) + 0.01 * (mk_noise(uv * 130.0) - 0.5);
			float s = (1.0 - smoothstep(0.017, 0.0225, r)) * mix(0.75, 1.0, mk_noise(uv * 90.0));
			alb *= mix(vec3(1.0), vec3(0.8, 0.52, 0.47), s * 0.85);
		} else {                                 // littekens: bleke, gladde streep met een dunne rand
			float an = at.z;
			vec2 p = vec2(cos(an) * d.x + sin(an) * d.y, -sin(an) * d.x + cos(an) * d.y);
			float len = mk_mark == 4 ? 0.021 : (mk_mark == 5 ? 0.044 : 0.029);
			p.y += 0.12 * p.x * p.x / len + 0.0014 * (mk_noise(vec2(p.x * 210.0, 1.0)) - 0.5);
			float along;
			float r = mk_seg(p, len, along);
			float wd = (mk_mark == 5 ? 0.0036 : 0.0029) * mix(1.0, 0.45, abs(along));
			float side = p.y;
			if (mk_mark == 6) {                  // oude hechtingen
				float c = abs(fract(p.x * 110.0) - 0.5) / 110.0;
				float st = max(c, abs(p.y) - 0.0062) * step(abs(p.x), len * 0.92);
				if (abs(p.x) < len * 0.92) {
					r = min(r, max(st, 0.0) + 0.0007);
				}
			}
			float s = 1.0 - smoothstep(wd * 0.55, wd * 1.25, r);
			float rim = (1.0 - smoothstep(wd, wd * 2.6, r)) * (1.0 - s);
			alb = mix(alb, alb * 1.15 + vec3(0.07, 0.035, 0.035), s * 0.9);
			alb *= mix(vec3(1.0), vec3(0.8, 0.56, 0.5), rim * 0.75);
			nm.rg += vec2(-sin(an), -cos(an)) * clamp(side / wd, -1.0, 1.0) * s * 0.24;
			rough = mix(rough, 0.5, s * 0.6);
		}
	}
	// --- make-up
	if (mk_blush > 0.0) {                       // schuin langs het jukbeen omhoog
		vec2 p = vec2(a - 0.165, uv.y - 0.462);
		p = vec2(p.x * 0.93 + p.y * -0.36, p.x * 0.36 + p.y * 0.93);
		float s = 1.0 - smoothstep(0.1, 1.0, length(p / vec2(0.125, 0.062)));
		float deep = 1.0 - smoothstep(0.04, 0.25, mk_lum(alb));      // op een donkere huid is alleen donkerder niet te zien
		alb = mix(alb, alb * vec3(1.06, 0.6, 0.6) + vec3(0.035, 0.0, 0.006) * deep, s * s * mk_blush * 0.6);
	}
	if (mk_shadow > 0.0 || mk_liner > 0.0) {
		vec2 p = vec2(a - MK_EYE.x, MK_EYE.y - uv.y);               // + = naar buiten, + = omhoog
		if (mk_shadow > 0.0) {
			float out_up = max(p.x - 0.03, 0.0) * 0.45;             // buitenste hoek loopt schuin omhoog
			vec2 q = vec2(p.x / (p.x > 0.0 ? 0.082 : 0.064), (p.y - out_up) / 0.06);
			float lid = (1.0 - smoothstep(0.3, 1.0, length(q))) * smoothstep(-0.004, 0.002, p.y - out_up * 0.4);
			vec2 u = vec2(p.x / 0.066, (p.y + 0.006) / 0.016);
			float low = (1.0 - smoothstep(0.3, 1.0, length(u))) * 0.4;
			float s = max(lid * mix(1.0, 0.8, smoothstep(0.0, 0.05, p.y)), low) * mk_shadow * bare;
			float tex = clamp(mk_lum(alb) / max(mk_lum(textureLod(skin_tex, uv, 5.0).rgb), 0.02), 0.6, 1.25);
			alb = mix(alb, mk_shadow_color * mix(0.85, 1.1, clamp(tex - 0.25, 0.0, 1.0)), s * 0.88);
			rough = mix(rough, 0.62, s * 0.5);
		}
		if (mk_liner > 0.0) {                  // langs de bovenste wimpers, naar buiten dikker, met een klein vleugeltje
			float x = clamp((p.x + 0.056) / 0.104, 0.0, 1.0);
			float arch = 0.0045 * sqrt(max(0.0, 1.0 - pow((p.x + 0.002) / 0.054, 2.0)));
			float thick = mix(0.0022, 0.0085, x) * (0.45 + 0.75 * mk_liner);
			float top = smoothstep(-0.0005, 0.0012, p.y - 0.0005) * (1.0 - smoothstep(arch + thick, arch + thick + 0.0024, p.y))
				* smoothstep(-0.057, -0.045, p.x) * (1.0 - smoothstep(0.046, 0.05, p.x));
			vec2 w = p - vec2(0.045, 0.004);
			float tip = 0.026 * mk_liner;
			float u = clamp(w.x / max(tip, 0.001), 0.0, 1.0);
			float wing = (1.0 - smoothstep(0.0, 0.0016, abs(w.y - w.x * 0.5) - mix(0.0048, 0.0004, u) * (0.4 + 0.6 * mk_liner))) * step(0.0, w.x) * (1.0 - smoothstep(tip * 0.9, tip + 0.001, w.x));
			float low = (1.0 - smoothstep(0.0012, 0.003, abs(p.y + 0.0042))) * smoothstep(-0.04, 0.02, p.x) * (1.0 - smoothstep(0.044, 0.05, p.x)) * 0.5 * mk_liner;
			float s = max(max(top, wing * smoothstep(0.15, 0.5, mk_liner)), low) * smoothstep(0.0, 0.2, mk_liner);
			alb = mix(alb, vec3(0.012, 0.01, 0.011), s * 0.93);
			sheen *= 1.0 - 0.6 * s;
		}
	}
	if (mk_lip > 0.0 || mk_gloss > 0.0) {
		float lw = sqrt(max(1.0 - pow(a / 0.0862, 2.0), 0.0));
		float h = uv.y < MK_LIP_V ? 0.0392 * lw - 0.0016 * exp(-pow(a / 0.009, 2.0)) : 0.0395 * lw;
		float d = h - abs(uv.y - MK_LIP_V);
		float s = smoothstep(-0.0008, 0.0024, d) * step(a, 0.0862);
		if (mk_lip > 0.0) {
			float around = mk_lum(textureLod(skin_tex, uv, 5.0).rgb);
			float tex = clamp(mk_lum(alb) / max(around, 0.02), 0.45, 1.5);
			float dim = mix(0.68, 1.0, smoothstep(0.02, 0.2, around));      // op een donkere huid lijkt dezelfde kleur lichter
			alb = mix(alb, mk_lip_color * dim * mix(0.42, 0.78, clamp(tex - 0.4, 0.0, 1.0)), s * 0.84 * mk_lip);
			rough = mix(rough, 0.55, s * 0.8 * mk_lip);
		}
		rough = mix(rough, 0.2, s * mk_gloss);
		sheen = mix(sheen, 0.55, s * mk_gloss);
	}
}

// De UV van het lichaam ligt een tegel verder (u 1..2), vandaar fract() bij de aanroep.
void mk_hands(vec2 uv, inout vec3 alb, inout vec3 nm, inout float rough, inout float sheen) {
	for (int i = 0; i < 10; i++) {
		vec2 d = uv - mk_nail_at[i].xy;
		if (abs(d.x) + abs(d.y) > 0.03) {
			continue;
		}
		float c = cos(mk_nail_dir[i]);
		float s = sin(mk_nail_dir[i]);
		vec2 p = vec2(c * d.x + s * d.y, -s * d.x + c * d.y) / mk_nail_at[i].zw;
		// afgeronde rechthoek, zoals een nagel
		float r = pow(pow(abs(p.x), 3.0) + pow(abs(p.y), 3.0), 1.0 / 3.0);
		float m = 1.0 - smoothstep(0.86, 1.0, r);
		alb = mix(alb, mk_nail_color, m * mk_nails);
		rough = mix(rough, 0.16, m);
		sheen = mix(sheen, 0.55, m);
		nm.rg = mix(nm.rg, vec2(0.5), m * 0.7);
	}
}

// De enige aanroep vanuit de huidshaders. `skin_tex` = de kleurtextuur, `hair` = haarlijn (COLOR.g).
void creator_skin(vec2 uv, float hair, sampler2D skin_tex, inout vec3 alb, inout vec3 nm, inout float rough, inout float sheen) {
	if (mk_part == 1) {
		mk_face(uv, hair, skin_tex, alb, nm, rough, sheen);
	} else if (mk_part == 2 && mk_nails > 0.0) {
		mk_hands(fract(uv), alb, nm, rough, sheen);
	}
}
