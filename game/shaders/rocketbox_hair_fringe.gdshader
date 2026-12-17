shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_never, diffuse_burley, specular_schlick_ggx;
// Tweede pas van het haar: alleen de zachte, halfdoorzichtige randen die de alpha-scissor-pas weggooit.
// Zonder deze pas zien haarlokken eruit als harde, platte kaarten. Schrijft geen diepte, dus geen sorteerproblemen
// met de kern; de kern (eerste pas) staat al in de dieptebuffer en dekt alles wat erachter ligt af.
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
uniform float alpha_cut = 0.42;
uniform float alpha_low = 0.04;
uniform float rough = 0.8;
uniform float spec = 0.07;      // laag: anders spiegelen de haarkaarten de lucht als witte banen
uniform float albedo_gain = 1.0;
uniform vec3 dye : source_color = vec3(1.0);   // haarkleur voor grijze haartexturen (character creator)
instance uniform float gone = 0.0;  // 0 = gewoon, 1 = weg (AvatarLeave: van tafel weglopen)
uniform float hair_tail_top = 0.0;
uniform float hair_tail_bot = 0.0;
uniform float hair_back_y = 0.0;
uniform float hair_break = 0.0;
instance uniform vec3 hair_sway = vec3(0.0);

void vertex() {
	if (hair_tail_top > 0.0) {
		float w = (1.0 - smoothstep(hair_tail_bot, hair_tail_top, VERTEX.z)) * smoothstep(hair_back_y, hair_back_y + 0.07, VERTEX.y);
		VERTEX += hair_sway * w;
	}
	if (hair_break > 0.0) {
		float n = sin(VERTEX.x * 41.0 + VERTEX.y * 27.0) * sin(VERTEX.z * 33.0 + VERTEX.y * 47.0);
		float n2 = sin(VERTEX.x * 79.0 - VERTEX.y * 61.0 + VERTEX.z * 57.0);
		VERTEX += NORMAL * ((n * 0.0085 + n2 * 0.0035) * hair_break);
		VERTEX.z += n2 * 0.0035 * hair_break;
	}
}

void fragment() {
	vec4 c = texture(albedo_tex, UV);
	if (c.a >= alpha_cut || c.a < alpha_low) {
		discard;
	}
	// kaarten die we bijna van opzij zien iets donkerder: verbergt de platte "plank" van een haarkaart
	float facing = abs(dot(normalize(NORMAL), VIEW));
	c.rgb *= dye;
	ALBEDO = c.rgb * albedo_gain * mix(0.62, 1.0, smoothstep(0.05, 0.55, facing));
	ALPHA = smoothstep(alpha_low, alpha_cut, c.a) * 0.9 * (1.0 - gone);
	ROUGHNESS = rough;
	SPECULAR = spec;
	BACKLIGHT = c.rgb * 0.25;
}
