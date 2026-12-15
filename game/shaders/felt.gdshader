shader_type spatial;
render_mode diffuse_burley;
#include "common.gdshaderinc"
// Pokervilt: gefotografeerde vervilte wol (Poly Haven "Caban", CC0) als vezelstructuur en normaal, op twee schalen
// gemengd tegen herhaling; diep, licht gedempt casinogroen; een vignet naar de leren rand; lichte slijtage waar
// kaarten en fiches schuiven (ruwer, iets lichter, platgedrukte nap) en een zachte anisotrope glans langs de nap.
// De lichtpoel zelf komt van de echte hanglamp boven de tafel (yacht.gd).

uniform vec3 felt_color : source_color = vec3(0.024, 0.126, 0.085);
uniform sampler2D fiber_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D fiber_nrm : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool has_fiber = false;
uniform float tile_m = 0.32;            // meter per tegel van de wolfoto
uniform float fiber_contrast = 2.2;
uniform float normal_depth = 1.4;
uniform float fiber_scale = 160.0;      // procedurele terugval zonder textuur
uniform float cloud_scale = 5.0;
uniform float vignette = 0.42;          // donkerder naar de rand
uniform float wear = 0.55;
uniform float sheen = 0.32;
uniform float nap = 0.42;               // geborstelde nap: banen die je ook vanuit de stoel ziet
uniform float pool = 0.55;              // zachte lichtvlek in het midden, bovenop de lamp
// Goudopdruk van het logo, "ingeweven": de vezels van het vilt lopen door de opdruk heen.
uniform sampler2D print_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform bool has_print = false;
uniform vec4 print_rect = vec4(0.0, -0.66, 0.5, 0.19);   // midden x, midden z, halve breedte, halve diepte (m)
uniform vec3 print_gold : source_color = vec3(0.80, 0.63, 0.32);
uniform float print_strength = 0.85;

varying vec3 lpos;
varying float rnorm;   // 0 in het midden, 1 aan de rand (ellips)

void vertex() {
	lpos = VERTEX * model_scale(MODEL_MATRIX);
	rnorm = length(VERTEX.xz);
}

void fragment() {
	vec2 p = lpos.xz;
	float r = clamp(rnorm, 0.0, 1.0);
	float cloud = fbm(p * cloud_scale);
	float fine;
	vec3 nm;
	if (has_fiber) {
		vec2 uv1 = p / tile_m;
		vec2 uv2 = vec2(p.y, -p.x) / (tile_m * 2.7) + 0.37;
		float l1 = dot(texture(fiber_tex, uv1).rgb, vec3(0.3, 0.59, 0.11));
		float l2 = dot(texture(fiber_tex, uv2).rgb, vec3(0.3, 0.59, 0.11));
		// foto is oranje wol: alleen de helderheidsvariatie gebruiken, genormaliseerd rond 1
		float lm = max(dot(textureLod(fiber_tex, vec2(0.5), 12.0).rgb, vec3(0.3, 0.59, 0.11)), 0.05);
		fine = clamp(1.0 + ((l1 * 0.65 + l2 * 0.35) / lm - 1.0) * fiber_contrast, 0.6, 1.4);
		vec3 n1 = texture(fiber_nrm, uv1).rgb * 2.0 - 1.0;
		vec3 n2 = texture(fiber_nrm, uv2).rgb * 2.0 - 1.0;
		n2.xy = vec2(-n2.y, n2.x);
		nm = normalize(vec3((n1.xy * 0.7 + n2.xy * 0.45) * normal_depth, 1.0));
	} else {
		float f = vnoise(p * fiber_scale) * 0.6 + vnoise(p * fiber_scale * 2.3 + 11.0) * 0.4;
		fine = 0.9 + 0.2 * f;
		float e = 0.0015;
		float hx = vnoise((p + vec2(e, 0.0)) * fiber_scale) - vnoise((p - vec2(e, 0.0)) * fiber_scale);
		float hz = vnoise((p + vec2(0.0, e)) * fiber_scale) - vnoise((p - vec2(0.0, e)) * fiber_scale);
		nm = normalize(vec3(-hx * 0.35, -hz * 0.35, 1.0));
	}
	// nap: het vilt is in lange, licht golvende banen geborsteld; plus vlokjes van enkele mm die op afstand wegvallen
	vec2 np = p + 0.05 * vec2(fbm(p * 3.0), fbm(p * 3.0 + 9.0));
	float band = fbm(np * vec2(3.5, 16.0) + 2.0) - 0.5;
	float px = max(fwidth(p.x), fwidth(p.y));
	float fleck = (vnoise(p * vec2(190.0, 420.0)) - 0.5) * clamp(1.0 - px * 260.0, 0.0, 1.0);
	fine *= 1.0 + nap * (band * 1.5 + fleck * 0.8);
	// slijtage: een brede ring waar handen, kaarten en fiches schuiven, plus het bord in het midden
	float ring = smoothstep(0.48, 0.66, r) * smoothstep(0.93, 0.74, r);
	float board = smoothstep(0.42, 0.12, length(p * vec2(0.8, 1.6)));
	float wn = smoothstep(0.35, 0.85, fbm(p * 2.2 + 3.1) * 0.7 + vnoise(p * 9.0) * 0.3);
	float w = clamp((ring * 0.8 + board * 0.5) * wn * wear, 0.0, 1.0);
	vec3 col = felt_color * (0.88 + 0.24 * cloud) * fine;
	col = mix(col, col * vec3(1.12, 1.16, 1.10) + vec3(0.004, 0.006, 0.005), w * 0.55);
	// vignet: de rand ligt dieper in de schaduw van de leren rail
	float vig = smoothstep(0.55, 1.0, r);
	col *= 1.0 - vignette * vig * vig;
	float glow = 1.0 - smoothstep(0.0, 0.85, r);
	col *= 1.0 + pool * glow * glow * (3.0 - 2.0 * glow);
	float pr = 0.0;
	if (has_print) {
		vec2 puv = (p - (print_rect.xy - print_rect.zw)) / (2.0 * print_rect.zw);
		if (puv.x > 0.0 && puv.x < 1.0 && puv.y > 0.0 && puv.y < 1.0) {
			vec4 t = texture(print_tex, puv);
			pr = t.a * print_strength * clamp(0.72 + 0.28 * fine, 0.0, 1.0);
			vec3 gold = print_gold * mix(0.75, 1.15, dot(t.rgb, vec3(0.33))) * (0.85 + 0.25 * cloud);
			col = mix(col, gold, pr);
		}
	}
	ALBEDO = col;
	ROUGHNESS = mix(mix(0.96, 0.88, w), 0.55, pr);
	METALLIC = pr * 0.55;
	SPECULAR = mix(mix(0.18, 0.26, w), 0.5, pr);
	// zachte nap-glans langs de lange as van de tafel
	ANISOTROPY = 0.45 * (1.0 - pr);
	ANISOTROPY_FLOW = vec2(1.0, 0.0);
	RIM = sheen * (1.0 - w * 0.5);
	RIM_TINT = 0.6;
	// platgedrukte nap: minder reliëf waar het vilt gesleten is
	nm.xy *= 1.0 - 0.45 * w;
	NORMAL_MAP = normalize(nm) * 0.5 + 0.5;
}
