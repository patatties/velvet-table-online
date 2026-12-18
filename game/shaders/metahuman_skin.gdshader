shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, sss_mode_skin;
// Huid van een MetaHuman (hoofd): kleur, normal en SRMF uit UE, met wat de standaardhuid van Godot mist:
//   COLOR.r = ingebakken occlusie per vertex (oogkassen, onder neus, lippen en kin, achter de oren), zie
//             tools/import_metahuman.gd. Zonder dat is een gezicht in vooral hemellicht vlak;
//   COLOR.g = haarlijn: stoppelschaduw op de hoofdhuid langs het haar, zodat de overgang niet als een rand oogt;
// Geen clearcoat als tweede glanslaag: die geeft in Godot harde, natte vlekken.
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D srmf_tex : hint_default_white, filter_linear_mipmap;      // G = ruwheid
uniform sampler2D scatter_tex : hint_default_white, filter_linear_mipmap;   // sterkte van de subsurface scattering
uniform sampler2D micro_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float micro_tiling = 45.0;    // herhalingen over de UV van het hoofd (~6 mm per tegel)
uniform float micro_mix = 0.3;
uniform float normal_depth = 1.15;
uniform vec3 tint : source_color = vec3(1.0);
// character creator: tweede huid die meemengt, huidtint (lineaire versterking) en baardschaduw (COLOR.b)
uniform sampler2D albedo_b : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_b : hint_normal, filter_linear_mipmap_anisotropic;
uniform float blend = 0.0;
uniform vec3 gain = vec3(1.0);
uniform float stubble = 0.0;
uniform vec3 tone = vec3(0.0);        // gemiddelde huidkleur (lineair); 0 = onbekend
uniform float contrast = 1.0;         // kleurverschillen in de huid (blos, vlekjes) rond `tone` versterken
uniform float saturation = 1.0;
uniform float rough_mul = 0.9;
uniform float spec = 0.45;
uniform float rough_min = 0.36;
uniform float sss = 0.4;
uniform float ao_strength = 1.0;
uniform float ao_light = 0.35;        // deel van de occlusie dat ook direct licht dempt (er is geen contactschaduw)
uniform vec3 hair_color : source_color = vec3(0.09, 0.062, 0.042);
uniform float hairline = 0.75;
#include "metahuman_roots.gdshaderinc"
#include "creator_makeup.gdshaderinc"
// review R2-044: huid onder een handschoen iets naar binnen (zelfde regel als rocketbox_common.gdshaderinc)
uniform float glove_hide = 0.0;

void vertex() {
	if (glove_hide > 0.0) {
		float hw = smoothstep(0.42, 0.52, abs(VERTEX.x));
		VERTEX -= NORMAL * glove_hide * hw;
	}
}

void fragment() {
	vec3 c = texture(albedo_tex, UV).rgb;
	vec3 n = texture(normal_tex, UV).rgb;
	if (blend > 0.0) {
		c = mix(c, texture(albedo_b, UV).rgb, blend);
		n = mix(n, texture(normal_b, UV).rgb, blend);
	}
	c *= tint * gain;
	if (tone.r > 0.0)
		c = tone * pow(max(c / tone, vec3(0.0)), vec3(contrast));
	c = mix(vec3(dot(c, vec3(0.2126, 0.7152, 0.0722))), c, saturation);
	float ao = mix(1.0, COLOR.r, ao_strength);
	// holtes kleuren warm (licht dat door de huid stuitert), niet grijs
	c *= mix(vec3(1.0), vec3(1.0, 0.9, 0.86), (1.0 - ao) * 0.6);
	// lichte haren op een donkere huid: hooguit de huidkleur, anders lijkt het witte verf
	c = mix(c, c * 0.3 + min(hair_color * 0.35, c * 0.55), COLOR.b * stubble);
	ALBEDO = mix(c, c * 0.25 + min(hair_color * 0.3, c * 0.6), COLOR.g * hairline);
	float r = roots > 0.0 ? root_mask(UV, COLOR.g) * roots : 0.0;
	ALBEDO = mix(ALBEDO, root_color, r);
	vec2 m = texture(micro_tex, UV * micro_tiling).rg - 0.5;
	NORMAL_MAP = vec3(clamp(n.rg + m * micro_mix, 0.0, 1.0), n.b);
	NORMAL_MAP_DEPTH = normal_depth;
	ROUGHNESS = clamp(texture(srmf_tex, UV).g * rough_mul + COLOR.g * 0.3, rough_min, 1.0);
	float deep = smoothstep(0.15, 0.6, ao);      // neusgaten en mondholte: de gezichtslampen hebben geen schaduw
	ALBEDO *= mix(0.25, 1.0, deep);
	SPECULAR = spec * mix(0.5, 1.0, ao) * deep * (1.0 - 0.7 * r);      // ruwheid minstens 0,36: natte randen van lip en ooglid spiegelden de lucht als witte streep
	AO = ao;
	AO_LIGHT_AFFECT = ao_light;
	// donkere huid strooit minder licht (anders wordt hij rood in de zon)
	float pale = clamp(dot(c, vec3(0.2126, 0.7152, 0.0722)) * 4.0, 0.15, 1.0);
	SSS_STRENGTH = sss * texture(scatter_tex, UV).r * (1.0 - COLOR.g) * pale;
	// geen SSS_TRANSMITTANCE: dat gaf harde witte strepen langs lippen, onderste oogleden en oorlellen
	creator_skin(UV, COLOR.g, albedo_tex, ALBEDO, NORMAL_MAP, ROUGHNESS, SPECULAR);      // make-up, leeftijd, vlekken, nagels (creator_makeup.gdshaderinc)
}
