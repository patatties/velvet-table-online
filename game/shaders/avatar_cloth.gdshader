shader_type spatial;
render_mode diffuse_burley;
#include "common.gdshaderinc"
// Kledingstof voor personages: geweven draad (fijn), linnen (grove slub), satijn (glad met glans) of wol.
// Geen UV's nodig: het patroon staat in objectruimte (driedimensionaal projectie).

uniform vec3 cloth_color : source_color = vec3(0.05, 0.05, 0.08);
uniform int kind = 0;               // 0 wol/gabardine, 1 linnen, 2 satijn, 3 katoen (overhemd)
uniform float weave_scale = 700.0;
uniform float sheen_amount = 0.35;
uniform vec3 sheen_color : source_color = vec3(0.5, 0.5, 0.55);
uniform float glow = 0.0;           // tijdelijke gloed (aan de beurt)
uniform vec3 glow_color : source_color = vec3(0.55, 0.40, 0.10);

varying vec3 lpos;
varying vec3 lnrm;

void vertex() {
	lpos = VERTEX;
	lnrm = NORMAL;
}

void fragment() {
	vec3 an = abs(lnrm);
	vec2 p = an.y > an.x && an.y > an.z ? lpos.xz : (an.x > an.z ? lpos.zy : lpos.xy);
	vec3 col = cloth_color;
	float rough = 0.85;
	float spec = 0.35;
	if (kind == 2) {
		// satijn: bijna spiegelglad met brede glans
		float fold = vnoise(p * 9.0) * 0.5 + vnoise(p * 23.0) * 0.5;
		col *= 0.88 + 0.24 * fold;
		rough = 0.36 + 0.14 * fold;
		spec = 0.55;
	} else if (kind == 1) {
		// linnen: onregelmatige draadjes
		float warp = vnoise(vec2(p.x * 260.0, p.y * 18.0));
		float weft = vnoise(vec2(p.x * 18.0, p.y * 260.0));
		float slub = fbm(p * 60.0);
		col *= 0.84 + 0.2 * (warp * 0.5 + weft * 0.5) + 0.12 * slub;
		rough = 0.92;
		spec = 0.2;
	} else if (kind == 3) {
		float t = 0.5 + 0.5 * sin(p.x * weave_scale) * sin(p.y * weave_scale);
		col *= 0.95 + 0.06 * t;
		rough = 0.7;
		spec = 0.3;
	} else {
		float t = 0.5 + 0.5 * sin(p.x * weave_scale * 0.6) * sin(p.y * weave_scale * 0.6);
		float n = vnoise(p * 300.0);
		col *= 0.92 + 0.07 * t + 0.05 * n;
		rough = 0.82;
		spec = 0.3;
	}
	ALBEDO = col;
	ROUGHNESS = rough;
	SPECULAR = spec;
	RIM = sheen_amount;
	RIM_TINT = 0.5;
	EMISSION = glow_color * glow;
}
