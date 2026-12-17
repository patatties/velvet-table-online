shader_type spatial;
// Huid van een gemaakt gezicht op kwaliteit Laag: zonder subsurface scattering en poriën, wel met haarwortels. Zonder die
// wortels zie je op Laag (minder haarkaarten) blote huid bij de scheiding.
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap;
uniform sampler2D srmf_tex : hint_default_white, filter_linear_mipmap;
uniform vec3 gain = vec3(1.0);
#include "metahuman_roots.gdshaderinc"
#include "creator_makeup.gdshaderinc"

void fragment() {
	float r = root_mask(UV, COLOR.g) * roots;
	ALBEDO = mix(texture(albedo_tex, UV).rgb * gain, root_color, r);
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	ROUGHNESS = clamp(texture(srmf_tex, UV).g * 0.82 + r * 0.35, 0.56, 1.0);
	SPECULAR = 0.3 * (1.0 - 0.7 * r);
	creator_skin(UV, COLOR.g, albedo_tex, ALBEDO, NORMAL_MAP, ROUGHNESS, SPECULAR);      // make-up, leeftijd, vlekken, nagels (creator_makeup.gdshaderinc)
}
