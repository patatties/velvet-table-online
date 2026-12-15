shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "common.gdshaderinc"
// Teakhouten scheepsdek: smalle planken in de lengterichting (z), zwarte kitnaden, verspringende kopse naden.
// De nerf komt uit een gefotografeerde teak-textuur (Poly Haven "teak_veneer", CC0); elke plank pakt een eigen
// stuk van de textuur. Het hout is verweerd: de rode veneerfoto wordt grotendeels ontkleurd tot grijzig teak, met grote,
// zachte weersvlekken over de planken heen zodat het patroon van ver niet herhaalt. Werkt in objectruimte, zodat het dek meeschommelt.

uniform sampler2D teak_albedo : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D teak_normal : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D teak_rough : hint_roughness_r, repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 tint : source_color = vec3(0.76, 0.63, 0.52);
uniform vec3 weathered : source_color = vec3(0.86, 0.80, 0.60);   // kleur van het verweerde hout
uniform float weathering = 0.66;
uniform vec3 seam_color : source_color = vec3(0.02, 0.018, 0.016);
uniform float plank_width = 0.085;
uniform float plank_length = 2.4;
uniform float seam_width = 0.0045;
uniform float tex_scale = 0.8;           // meter per textuurherhaling
uniform float wetness = 0.0;

varying vec3 lpos;

void vertex() {
	lpos = VERTEX;
}

float plank_mask(vec2 p, float aa, out float plank_id, out vec2 puv) {
	float col = floor(p.x / plank_width);
	float off = hash11(col * 7.31) * plank_length;
	float q = p.y + off;
	float row = floor(q / plank_length);
	plank_id = hash21(vec2(col, row));
	float along = fract(q / plank_length);
	float fx = fract(p.x / plank_width);
	float edge_x = min(fx, 1.0 - fx) * plank_width;
	float edge_z = min(along, 1.0 - along) * plank_length;
	float sw = seam_width + aa;
	float g1 = smoothstep(sw, seam_width * 0.35 - aa, edge_x);
	float g2 = smoothstep(sw * 0.9, seam_width * 0.2 - aa, edge_z);
	// te kleine naden vervagen naar een gemiddelde (geen moire in de verte)
	float fade = clamp(1.0 - aa / (seam_width * 2.5), 0.25, 1.0);
	g1 *= fade;
	g2 *= fade;
	puv = vec2(fx * plank_width + plank_id * 7.13, q + plank_id * 31.7) / tex_scale;
	return max(g1, g2);
}

void fragment() {
	vec2 p = lpos.xz;
	float id;
	vec2 puv;
	float aa = max(fwidth(p.x), fwidth(p.y)) * 0.75;
	float g = plank_mask(p, aa, id, puv);
	vec3 tex = texture(teak_albedo, puv).rgb;
	vec3 base = tex * tint * 1.3;
	// per plank iets lichter/donkerder/grijzer (verwering)
	float lum = dot(base, vec3(0.30, 0.55, 0.15));
	float patch_big = fbm(p * 0.55 + 4.7);
	float grey = clamp(weathering + (hash11(id * 91.7) - 0.5) * 0.22 + (patch_big - 0.5) * 0.35, 0.0, 1.0);
	base = mix(base, lum * weathered * 1.75, grey);
	base *= (0.92 + 0.16 * id) * (0.84 + 0.32 * patch_big);
	vec3 col = mix(base, seam_color, g);
	ALBEDO = col * (1.0 - wetness * 0.3);
	float r = texture(teak_rough, puv).r;
	ROUGHNESS = mix(clamp(0.55 + 0.35 * r, 0.0, 1.0), 0.2, wetness);
	ROUGHNESS = mix(ROUGHNESS, 0.5, g);
	SPECULAR = 0.45;
	AO = 1.0 - g * 0.7;
	AO_LIGHT_AFFECT = 0.6;
	vec3 nm = texture(teak_normal, puv).rgb;
	// groeven: de naad iets laten wegzakken
	float e = 0.0015;
	float i2;
	vec2 u2;
	float hx = plank_mask(p + vec2(e, 0.0), aa, i2, u2) - plank_mask(p - vec2(e, 0.0), aa, i2, u2);
	float hz = plank_mask(p + vec2(0.0, e), aa, i2, u2) - plank_mask(p - vec2(0.0, e), aa, i2, u2);
	vec3 n = normalize(vec3((nm.xy * 2.0 - 1.0) * 0.6 + vec2(-hx, hz) * 0.5, 1.0));
	NORMAL_MAP = n * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = 1.0;
}
