shader_type canvas_item;
// Logo in het hoofdmenu: een zachte lichtglans die langzaam schuin over het goud trekt, daarna een rustpauze.
// Alleen het goud glanst (lichte, warme pixels); het groene email in het medaillon blijft rustig.

uniform float period = 9.0;        // seconden per ronde (glans + pauze)
uniform float sweep = 0.38;        // deel van de periode waarin de glans beweegt
uniform float width = 0.09;        // breedte van de glansband (in UV)
uniform float strength = 0.32;
uniform vec3 glint : source_color = vec3(1.0, 0.95, 0.82);

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	float t = fract(TIME / period) / sweep;          // 0..1 tijdens de glans, > 1 in de pauze
	float pos = mix(-0.35, 1.35, t);
	float d = (UV.x * 0.8 + UV.y * 0.45) / 1.25 - pos;
	float band = exp(-(d * d) / (width * width)) * step(t, 1.0);
	float gold = smoothstep(0.28, 0.6, c.r) * smoothstep(0.04, 0.16, c.r - c.b);
	c.rgb += glint * band * strength * gold;
	COLOR = c;
}
