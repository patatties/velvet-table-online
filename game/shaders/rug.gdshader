shader_type spatial;
render_mode diffuse_burley;
#include "common.gdshaderinc"
// Ovaal vloerkleed met effen veld, bies en dubbele rand. UV (0..1) loopt over het hele vlak.

uniform vec3 field_color : source_color = vec3(0.46, 0.40, 0.31);
uniform vec3 border_color : source_color = vec3(0.70, 0.52, 0.22);
uniform vec3 accent_color : source_color = vec3(0.05, 0.08, 0.15);
uniform vec2 size = vec2(8.6, 5.8);

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float edge_m = (1.0 - r) * min(size.x, size.y) * 0.5;   // afstand tot de rand in meters (bij benadering)
	vec3 col = field_color;
	float weave = vnoise(UV * size * 220.0) * 0.5 + vnoise(UV * size * 90.0) * 0.5;
	col *= 0.85 + 0.3 * weave;
	float b1 = smoothstep(0.025, 0.02, abs(edge_m - 0.10));
	float b2 = smoothstep(0.012, 0.009, abs(edge_m - 0.22));
	float b3 = smoothstep(0.05, 0.045, abs(edge_m - 0.36));
	col = mix(col, accent_color, b3);
	col = mix(col, border_color * (0.85 + 0.25 * weave), max(b1, b2));
	ALPHA = smoothstep(0.0, 0.01, edge_m + 0.02);
	ALBEDO = col;
	ROUGHNESS = 1.0;
	SPECULAR = 0.05;
	RIM = 0.3;
	RIM_TINT = 0.6;
}
