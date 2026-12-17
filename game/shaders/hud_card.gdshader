shader_type canvas_item;
render_mode unshaded;

// Scherpe eigen kaart in de HUD (PKR-stijl): één cel uit de kaartatlas, getekend als 2D-vlak met afgeronde hoeken,
// dunne rand, zachte glans en een slagschaduw. Geen 3D-camera of SubViewport: de kaart is altijd pixelprecies,
// ook op 720p, 1080p en ultrawide.
uniform sampler2D atlas : source_color, filter_linear_mipmap, repeat_disable;
uniform vec4 cell = vec4(0.0, 0.0, 0.076923, 0.25);   // x, y, breedte, hoogte van de kaartcel in UV
uniform vec2 rect_size = vec2(128.0, 170.0);            // grootte van dit vlak (kaart + schaduwrand)
uniform vec2 card_size = vec2(104.0, 146.0);            // de kaart zelf, binnen die rand
uniform float radius = 8.0;                             // hoekstraal van de kaart
uniform float shadow_alpha = 0.58;

float sd_round_box(vec2 p, vec2 b, float r) {
	vec2 q = abs(p) - b + r;
	return min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - r;
}

void fragment() {
	vec4 tint = COLOR;                                  // modulate (fade-in, fold-dim) blijft werken
	vec2 pad = (rect_size - card_size) * 0.5;
	vec2 p = UV * rect_size - pad - card_size * 0.5;    // kaartmidden = (0,0), y omlaag
	vec2 half_c = card_size * 0.5;

	// kaartvlak
	float d = sd_round_box(p, half_c, radius);
	float aa = max(fwidth(d), 0.6);
	float card_a = clamp(0.5 - d / aa, 0.0, 1.0);

	// slagschaduw: iets omlaag, zacht verval en een strakkere contactschaduw
	float sd = sd_round_box(p - vec2(0.0, 2.5), half_c, radius);
	float soft = 1.0 - smoothstep(-1.0, 7.5, sd);
	float contact = 1.0 - smoothstep(-0.5, 2.0, sd);
	float sh_a = max(soft * soft * shadow_alpha, contact * 0.32);

	// kaartbeeld uit de atlas
	vec2 uv = clamp((p + half_c) / card_size, 0.0, 1.0);
	vec3 face = texture(atlas, cell.xy + uv * cell.zw).rgb;

	// dunne rand (iets donkerder naar de rand toe) en een zachte glans linksboven
	float rim = smoothstep(-1.6, -0.2, d);
	face *= 1.0 - 0.26 * rim;
	float gloss = smoothstep(0.62, 0.05, uv.y * 0.85 + uv.x * 0.28);
	face += vec3(1.0, 0.97, 0.90) * gloss * 0.065;

	vec3 col = mix(vec3(0.0), face, card_a);
	float out_a = card_a + (1.0 - card_a) * sh_a;
	COLOR = vec4(col, out_a) * tint;
}
