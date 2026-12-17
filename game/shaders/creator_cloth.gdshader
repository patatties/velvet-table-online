shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
// Stof van de eigen gesneden kleding (creator_body.gd). UV = plaats op de stof in meters, COLOR.r = ingebakken occlusie in de
// zithouding, UV2 = afstand (m) tot een naad: x = mouwinzet of persvouw, y = middenachternaad.
// Patronen (pattern, zie CreatorCatalog.PATTERNS) worden hier berekend, in echte maten; wat te fijn is voor het scherm
// loopt over in de gemiddelde kleur, anders flikkert het.
uniform vec3 color : source_color = vec3(0.05);
uniform sampler2D weave_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float tiling = 160.0;
uniform float depth = 0.6;
uniform float rough = 0.85;
uniform float spec = 0.25;
uniform float sheen = 0.2;            // waas langs de rand: wol een beetje, fluweel veel
uniform float metal = 0.0;            // gesp
uniform int pattern = 0;              // 0 effen, 1 krijtstreep, 2 ruit, 3 visgraat, 4 brokaat, 5 stippen
uniform vec3 accent : source_color = vec3(0.5);
uniform float glow = 0.0;             // gloed als de speler aan de beurt is
uniform vec3 glow_color : source_color = vec3(0.55, 0.40, 0.12);

// Deel van de pixel (0-1) dat op een streep van breedte w om elke `step` ligt; fw = maat van de pixel op de stof.
float stripe(float x, float step, float w, float fw) {
	float d = abs(fract(x / step) - 0.5) * step;
	float f = max(fw, 0.0001);
	float s = clamp((w * 0.5 - (0.5 * step - d)) / f + 0.5, 0.0, 1.0) * min(1.0, w / f);
	return mix(s, w / step, smoothstep(0.35, 0.7, f / step));
}

float fill(float d, float fw) {           // d < 0 = binnen de vorm
	return clamp(0.5 - d / max(fw, 0.0001), 0.0, 1.0);
}

// Aandeel tweede kleur op plek p (meters).
float motif(vec2 p, vec2 f) {
	float fw = max(f.x, f.y);
	if (pattern == 1) {
		return stripe(p.x, 0.017, 0.0011, f.x) * 0.8;
	} else if (pattern == 2) {
		// dubbele lijn over een fijn blokje, zoals geweven: waar ketting en inslag kruisen telt het op
		float a = max(stripe(p.x, 0.046, 0.0022, f.x), stripe(p.x + 0.006, 0.046, 0.0012, f.x));
		float b = max(stripe(p.y, 0.054, 0.0022, f.y), stripe(p.y + 0.006, 0.054, 0.0012, f.y));
		float broad = stripe(p.x + 0.026, 0.046, 0.018, f.x) + stripe(p.y + 0.030, 0.054, 0.021, f.y);
		return min(0.62 * (a + b) + 0.13 * broad, 1.0);
	} else if (pattern == 3) {
		float col = p.x / 0.011;
		float side = mod(floor(col), 2.0) < 0.5 ? 1.0 : -1.0;
		float t = p.y + side * (fract(col) - 0.5) * 0.011 + (side > 0.0 ? 0.0 : 0.0016);
		return 0.75 * stripe(t, 0.0042, 0.0019, f.x + f.y);
	} else if (pattern == 4) {
		// damast: ogen van twee om en om verspringende ranken, met in elk oog een bloem of een blad
		vec2 q = p / vec2(0.052, 0.078);
		float o = cos(TAU * q.x) + cos(TAU * q.y);
		float g = 4.0 * fw / 0.052;
		float vine = fill(abs(abs(o) - 0.16 - 0.05 * cos(TAU * q.y * 4.0)) - 0.085, g);
		vec2 c = o > 0.0 ? fract(q + 0.5) - 0.5 : fract(q) - 0.5;
		c.y *= 1.35;
		float r = length(c);
		float an = atan(c.x, c.y);
		float m;
		if (o > 0.0) {
			m = fill(r - 0.15 - 0.065 * cos(an * 6.0), g * 0.3) * (1.0 - fill(abs(r - 0.075) - 0.014, g * 0.3));
		} else {
			float leaf = abs(c.x) - 0.17 * cos(clamp(c.y * 3.6, -1.57, 1.57)) * (0.72 + 0.28 * cos(c.y * 46.0));
			m = fill(leaf, g * 0.3) * (1.0 - fill(abs(abs(c.x) - 0.05) - 0.011, g * 0.3));
		}
		return mix(max(vine, m), 0.36, smoothstep(0.10, 0.28, fw / 0.052));
	} else if (pattern == 5) {
		vec2 q = p / 0.0135;
		q.x += mod(floor(q.y), 2.0) * 0.5;
		float d = (length(fract(q) - 0.5) - 0.155) * 0.0135;
		return mix(fill(d, fw), 0.0755, smoothstep(0.3, 0.65, fw / 0.0135));
	}
	return 0.0;
}

void fragment() {
	vec3 base = color;
	float rg = rough;
	float sp = spec;
	if (pattern > 0) {
		float m = motif(UV, fwidth(UV));
		base = mix(color, accent, m);
		if (pattern == 4) {               // zijden draad op een matte grond
			rg = mix(rough, 0.42, m * 0.8);
			sp = mix(spec, 0.5, m);
		}
	}
	float ao = COLOR.r;
	vec2 d = abs(UV2);
	vec2 w = max(fwidth(UV2), vec2(0.0003));
	vec2 seam = 1.0 - smoothstep(vec2(0.0005), vec2(0.0012) + w, d);
	float line = max(seam.x, seam.y) * clamp(0.0016 / max(w.x, 0.0016), 0.0, 1.0);
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float rim = pow(1.0 - facing, 3.0);
	vec3 c = base * mix(1.0, 0.45, line) * mix(0.55, 1.0, ao);
	c *= mix(1.0, 0.75 + 1.1 * pow(1.0 - facing, 2.0), sheen);      // fluweel: donker recht van voren, licht langs de rand
	ALBEDO = c + sheen * rim * (base * 0.6 + vec3(0.012)) * ao;
	NORMAL_MAP = texture(weave_tex, UV * tiling).rgb;
	vec2 fw = fwidth(UV) * tiling;
	NORMAL_MAP_DEPTH = depth * (1.0 - smoothstep(0.06, 0.22, max(fw.x, fw.y)));      // te fijn voor het scherm: weg, anders moire
	ROUGHNESS = clamp(rg + line * 0.1, 0.05, 1.0);
	METALLIC = metal;
	SPECULAR = sp * mix(0.3, 1.0, ao);
	AO = ao;
	AO_LIGHT_AFFECT = 0.3;
	EMISSION = glow_color * glow * rim;
}
