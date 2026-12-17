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
