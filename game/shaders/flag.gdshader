shader_type spatial;
render_mode cull_disabled, diffuse_burley;
// Vlag (rood-wit-blauw) die in de wind wappert: lopende golf vanaf de stok, sterker naar het vrije eind.

uniform float t = 0.0;
uniform float wind = 1.0;
uniform vec3 c_top : source_color = vec3(0.68, 0.11, 0.16);
uniform vec3 c_mid : source_color = vec3(0.92, 0.91, 0.88);
uniform vec3 c_bot : source_color = vec3(0.12, 0.25, 0.52);
uniform float half_w = 0.45;
uniform float half_h = 0.3;

varying float vy;

float disp(float d, float y) {
	float a = d / (2.0 * half_w);
	return (sin(d * 9.0 - t * 7.5 + y * 2.0) * 0.06 + sin(d * 17.0 - t * 12.0) * 0.018) * a * wind;
}

void vertex() {
	float d = half_w - VERTEX.z;            // afstand tot de stok
	vy = VERTEX.y;
	float x = disp(d, VERTEX.y);
	float e = 0.01;
	float dx = (disp(d + e, VERTEX.y) - x) / e;
	VERTEX.x += x;
	VERTEX.y -= d * d * 0.05 * (1.0 - 0.5 * wind);
	NORMAL = normalize(vec3(1.0, 0.0, dx));
}

void fragment() {
	float y = vy / half_h;
	vec3 c = y > 0.333 ? c_top : (y < -0.333 ? c_bot : c_mid);
	ALBEDO = c;
	ROUGHNESS = 0.85;
	BACKLIGHT = c * 0.45;
}
