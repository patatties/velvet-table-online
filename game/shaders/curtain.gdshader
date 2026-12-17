shader_type spatial;
render_mode cull_disabled, diffuse_burley;
// Fluweelgordijn met plooien (vertex-vervorming) en zachte glans. PlaneMesh met onderverdeling, UV.x = breedte.
#include "common.gdshaderinc"

uniform vec3 color : source_color = vec3(0.26, 0.04, 0.055);
uniform float pleats = 7.0;
uniform float depth = 0.09;
uniform float t = 0.0;

void vertex() {
	float s = sin(UV.x * pleats * 6.28318 + sin(UV.y * 2.0) * 0.35);
	float s2 = sin(UV.x * pleats * 12.566 + 1.3) * 0.3;
	VERTEX.z += (s + s2) * depth * (0.75 + 0.25 * UV.y);
	// kleine ademende beweging
	VERTEX.z += sin(t * 0.6 + UV.x * 5.0 + UV.y * 1.5) * 0.012 * UV.y;
	NORMAL = normalize(vec3(-cos(UV.x * pleats * 6.28318) * depth * pleats * 2.0, 0.0, 1.0));
}

void fragment() {
	float hill = 0.5 + 0.5 * sin(UV.x * pleats * 6.28318);
	vec3 c = color * (0.68 + 0.5 * hill);
	c *= 0.9 + 0.2 * fbm(UV * vec2(60.0, 24.0));
	ALBEDO = c;
	ROUGHNESS = 0.88;
	SPECULAR = 0.25;
	RIM = 0.45;
	RIM_TINT = 0.45;
	BACKLIGHT = color * 0.3;
}
