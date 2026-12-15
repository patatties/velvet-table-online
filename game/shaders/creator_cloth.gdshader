shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
// Stof van de eigen gesneden kleding (creator_body.gd). UV = plaats op de stof in meters, COLOR.r = ingebakken occlusie in de
// zithouding, UV2 = afstand (m) tot een naad: x = mouwinzet of persvouw, y = middenachternaad.
uniform vec3 color : source_color = vec3(0.05);
uniform sampler2D weave_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float tiling = 160.0;
uniform float depth = 0.6;
uniform float rough = 0.85;
uniform float spec = 0.25;
uniform float sheen = 0.2;            // waas langs de rand: wol een beetje, fluweel veel
uniform float glow = 0.0;             // gloed als de speler aan de beurt is
uniform vec3 glow_color : source_color = vec3(0.55, 0.40, 0.12);

void fragment() {
	float ao = COLOR.r;
	vec2 d = abs(UV2);
	vec2 w = max(fwidth(UV2), vec2(0.0003));
	vec2 seam = 1.0 - smoothstep(vec2(0.0005), vec2(0.0012) + w, d);
	float line = max(seam.x, seam.y) * clamp(0.0016 / max(w.x, 0.0016), 0.0, 1.0);
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float rim = pow(1.0 - facing, 3.0);
	vec3 c = color * mix(1.0, 0.45, line) * mix(0.55, 1.0, ao);
	c *= mix(1.0, 0.75 + 1.1 * pow(1.0 - facing, 2.0), sheen);      // fluweel: donker recht van voren, licht langs de rand
	ALBEDO = c + sheen * rim * (color * 0.6 + vec3(0.012)) * ao;
	NORMAL_MAP = texture(weave_tex, UV * tiling).rgb;
	vec2 fw = fwidth(UV) * tiling;
	NORMAL_MAP_DEPTH = depth * (1.0 - smoothstep(0.06, 0.22, max(fw.x, fw.y)));      // te fijn voor het scherm: weg, anders moire
	ROUGHNESS = clamp(rough + line * 0.1, 0.05, 1.0);
	SPECULAR = spec * mix(0.3, 1.0, ao);
	AO = ao;
	AO_LIGHT_AFFECT = 0.3;
	EMISSION = glow_color * glow * rim;
}
