shader_type spatial;
// Abstract zeegezicht als schilderij in de salon (eigen procedureel ontwerp).
#include "common.gdshaderinc"
void fragment() {
	vec2 uv = UV;
	float h = 0.55 + 0.05 * sin(uv.x * 9.0) + 0.03 * fbm(uv * vec2(8.0, 3.0));
	vec3 sky = mix(vec3(0.85, 0.55, 0.3), vec3(0.25, 0.3, 0.5), smoothstep(0.55, 0.0, uv.y));
	vec3 sea = mix(vec3(0.1, 0.18, 0.25), vec3(0.35, 0.3, 0.3), fbm(uv * vec2(20.0, 4.0)));
	vec3 c = uv.y > h ? sea : sky;
	c *= 0.85 + 0.3 * fbm(uv * 40.0);
	ALBEDO = c;
	ROUGHNESS = 0.7;
}
