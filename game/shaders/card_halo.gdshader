shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Warme gouden gloed rondom een winnende kaart (vlak boven de kaart, alleen buiten de kaartrand zichtbaar).
// Het vlak is `scale` x zo groot als de kaart; instance-parameter `glow` (0..1) = sterkte.

uniform float aspect = 1.4;        // hoogte / breedte van de kaart
uniform float scale = 1.7;         // vlak t.o.v. de kaart
uniform float corner = 0.075;
uniform vec3 tint : source_color = vec3(1.0, 0.70, 0.26);
instance uniform float glow = 0.0;

void fragment() {
	vec2 p = (UV - 0.5) * vec2(1.0, aspect) * scale;
	vec2 hs = vec2(0.5, 0.5 * aspect) - vec2(corner);
	vec2 q = abs(p) - hs;
	float sdf = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - corner;
	// buiten de kaart: sterk bij de rand, zacht uitlopend; binnen de kaart niets
	float a = exp(-max(sdf, 0.0) * 11.0) * smoothstep(0.0, 0.012, sdf);
	float edge_fade = 1.0 - smoothstep(0.30, 0.46, max(abs(UV.x - 0.5), abs(UV.y - 0.5) * 1.0) );
	ALBEDO = tint * a * glow * edge_fade * 1.5;
	ALPHA = 1.0;
}
