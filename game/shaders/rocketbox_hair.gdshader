shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, diffuse_burley, specular_schlick_ggx, alpha_to_coverage;
// Haar, wenkbrauwen en wimpers van de realistische personages: kaarten met alpha. Alpha-scissor (geen sortering nodig,
// werpt schaduw) met alpha-to-coverage voor zachte randen als MSAA aan staat.
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
uniform float alpha_cut = 0.42;
uniform float rough = 0.8;
uniform float spec = 0.07;      // laag: anders spiegelen de haarkaarten de lucht als witte banen
uniform float albedo_gain = 1.0;
uniform vec3 dye : source_color = vec3(1.0);   // haarkleur voor grijze haartexturen (character creator)
instance uniform float gone = 0.0;  // 0 = gewoon, 1 = weg (AvatarLeave: van tafel weglopen)
// Paardenstaart/beweging (review VT-079): het laatste stuk haar achter het hoofd volgt de hoofdbeweging met
// vertraging (veer, zie RocketboxRig). In rustruimte van de kop (Z omhoog, +Y = achterkant).
uniform float hair_tail_top = 0.0;   // 0 = uit
uniform float hair_tail_bot = 0.0;
uniform float hair_back_y = 0.0;
uniform float hair_break = 0.0;      // 0..1: silhouet breken met kleine plukken (krullen, review VT-078)
instance uniform vec3 hair_sway = vec3(0.0);

// review R2-045: het kapsel mag op afstand niet ineens een gladde bol worden. Bij mip-verkleining middelt de alphakan
// van de haarkaarten omlaag en verdwijnen de lokken onder de scissor-drempel; daarom de dekking met de mipstand
// compenseren (silhouet blijft gelijk, alleen zachter) en de drempel wat laten zakken. maten: tex_size = textuurmaat.
uniform vec2 tex_size = vec2(2048.0, 2048.0);
uniform float alpha_lod = 0.55;      // 0 = uit
// review R2-058: losse lok die voor het gezicht (wang/ooghoek) hangt wegknippen; modelruimte van de hoofdmesh.
uniform float trim_on = 0.0;
uniform vec4 trim_box = vec4(0.0);   // zlo, zhi, (gereserveerd), (gereserveerd)
uniform float trim_y = 1.0;          // voorbij deze diepte (y in meshruimte) weg
uniform float trim_x = 0.0;          // pas buiten |x| > dit weg (ooghoek vrij)
// review R2-057: regelmaat van de banen breken (kleur/glans ruis)
uniform float hair_grain = 0.0;      // 0..1
uniform float hair_break_amp = 0.0085;

varying vec3 v_mesh;

float hair_hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float hair_lod(vec2 uv) {
	return log2(max(max(fwidth(uv.x) * tex_size.x, fwidth(uv.y) * tex_size.y), 1.0));
}

void vertex() {
	v_mesh = VERTEX;
	if (hair_tail_top > 0.0) {
		float w = (1.0 - smoothstep(hair_tail_bot, hair_tail_top, VERTEX.z)) * smoothstep(hair_back_y, hair_back_y + 0.07, VERTEX.y);
		VERTEX += hair_sway * w;
	}
	if (hair_break > 0.0) {
		float n = sin(VERTEX.x * 41.0 + VERTEX.y * 27.0) * sin(VERTEX.z * 33.0 + VERTEX.y * 47.0);
		float n2 = sin(VERTEX.x * 79.0 - VERTEX.y * 61.0 + VERTEX.z * 57.0);
		float amp = hair_break_amp * hair_break;
		VERTEX += NORMAL * ((n * amp + n2 * amp * 0.41));
		VERTEX.z += n2 * amp * 0.41;
	}
}

void fragment() {
	if (gone > 0.0 && fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715)))) < gone) {
		discard;
	}
	// review R2-058: een losse zwarte krul midden op Yara's wang: die lok wegknippen, ooghoek blijft vrij
	if (trim_on > 0.0) {
		bool inx = abs(v_mesh.x) > trim_x;
		if (inx && v_mesh.z > trim_box.x && v_mesh.z < trim_box.y && v_mesh.y > trim_y) {
			discard;
		}
	}
	vec4 c = texture(albedo_tex, UV);
	// kaarten die we bijna van opzij zien iets donkerder: verbergt de platte "plank" van een haarkaart
	float facing = abs(dot(normalize(NORMAL), VIEW));
	c.rgb *= dye;
	// review R2-057: kleur en glans van de banen breken met fijne ruis (geen effen donkere band)
	if (hair_grain > 0.0) {
		float g = hair_hash(floor(v_mesh * 420.0)) * 0.6 + hair_hash(floor(v_mesh * 110.0) + 3.0) * 0.4;
		c.rgb *= 1.0 + (g - 0.5) * 0.55 * hair_grain;
	}
	ALBEDO = c.rgb * albedo_gain * mix(0.62, 1.0, smoothstep(0.05, 0.55, facing));
	// review 19-12: alpha-LOD-compensatie (R2-045) teruggedraaid: die maakte doorzichtige haartekstels
	// ondoorzichtig (platte platen/happen uit het kapsel op tafelafstand). Weer exact de scissor van v0.8.0.
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_cut;
	ALPHA_ANTIALIASING_EDGE = 0.25;
	ROUGHNESS = rough;
	SPECULAR = spec;
	BACKLIGHT = c.rgb * 0.25;
}
