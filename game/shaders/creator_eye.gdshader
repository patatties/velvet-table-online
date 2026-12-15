shader_type spatial;
render_mode specular_schlick_ggx;
// Oog uit de character creator: de oogtextuur van MetaHuman (oogwit met de iris in het midden), met een andere
// iriskleur naar keuze. De tekening van de iris blijft; alleen de kleur verandert. Gladde, natte laag als clearcoat.
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
uniform vec3 iris : source_color = vec3(0.4, 0.23, 0.11);
uniform float recolor = 0.0;
uniform float gain = 1.0;             // lager op donkere huid, anders lijken lichte ogen licht te geven
uniform float iris_r = 0.165;        // straal van de iris in UV (work/metahuman/scripts/prep_textures.gd)

void fragment() {
	vec3 c = texture(albedo_tex, UV).rgb;
	float r = length(UV - 0.5);
	float l = dot(c, vec3(0.2126, 0.7152, 0.0722));
	float ring = 1.0 - smoothstep(iris_r * 0.93, iris_r * 1.06, r);
	// de textuur is opgelicht voor de spelverlichting; donkerbruin werd daardoor barnsteen
	c *= mix(1.0, 0.62, ring * (1.0 - recolor));
	float m = recolor * ring * smoothstep(iris_r * 0.26, iris_r * 0.36, r);
	ALBEDO = mix(c, iris * clamp(0.35 + l * 5.0, 0.0, 1.9), m) * gain;
	ROUGHNESS = 0.12;
	SPECULAR = 0.5;
	CLEARCOAT = 1.0;
	CLEARCOAT_ROUGHNESS = 0.03;
}
