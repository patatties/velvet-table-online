// Haar van een MetaHuman: donkere wortel, verschil per lok en glans langs de streng (twee lobben, Kajiya-Kay).
// Gedeeld door de kern (metahuman_hair, alpha-scissor) en de zachte randen (metahuman_hair_fringe).
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
uniform vec3 dye : source_color = vec3(1.0);   // haarkleur voor grijze haartexturen (character creator)
uniform vec3 streak_dye : source_color = vec3(1.0);      // highlights: tweede kleur voor een deel van de lokken
uniform float streak = 0.0;           // 0 = geen, 1 = bijna de helft
uniform float alpha_cut = 0.42;
instance uniform float gone = 0.0;    // 0 = gewoon, 1 = weg (AvatarLeave: van tafel weglopen)
uniform float lock_var = 0.3;        // helderheidsverschil tussen lokken
uniform float lock_size = 26.0;       // lokken over de hoofdhuid (UV2 = wortelplaats)
uniform float shine = 0.006;         // witte glans; meer geeft onder het beurtlicht grijze vlekken
uniform float shine_tint = 0.4;      // gekleurde glans, iets verschoven

varying vec3 strand;                  // richting wortel -> punt (view-ruimte)
varying float lock_id;
varying float streak_id;

float hash21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	strand = normalize((MODELVIEW_MATRIX * vec4(BINORMAL, 0.0)).xyz);
	vec2 q = UV2 * lock_size;
	vec2 i = floor(q);
	vec2 f = smoothstep(0.0, 1.0, fract(q));
	streak_id = hash21(floor(UV2 * 95.0) + 0.5) * 0.6 + hash21(floor(UV2 * 34.0) + 7.5) * 0.4;      // smalle plukken, in groepjes
	lock_id = mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
			mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x), f.y);
}

vec3 hair_albedo(vec3 c, vec3 n, vec3 v) {
	// kaarten die we bijna van opzij zien iets donkerder: verbergt de platte "plank" van een haarkaart
	float facing = abs(dot(normalize(n), v));
	vec3 d = mix(dye, streak_dye, streak > 0.0 ? 0.72 * (1.0 - smoothstep(0.42 * streak + 0.02, 0.42 * streak + 0.16, streak_id)) : 0.0);
	return c * d * mix(1.0 - lock_var, 1.0 + lock_var, lock_id) * mix(0.7, 1.0, smoothstep(0.05, 0.55, facing));
}

float strand_spec(vec3 t, vec3 h, float power) {
	float th = dot(t, h);
	return pow(max(1.0 - th * th, 0.0), power * 0.5) * smoothstep(-1.0, 0.0, th);
}

void light() {
	vec3 t = normalize(strand);
	float nl = dot(NORMAL, LIGHT);
	float tl = dot(t, LIGHT);
	float wrap = clamp((nl + 0.35) / 1.35, 0.0, 1.0);
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * wrap * mix(1.0, sqrt(max(1.0 - tl * tl, 0.0)), 0.5) / PI;
	vec3 h = normalize(LIGHT + VIEW);
	float shift = (lock_id - 0.5) * 0.1;
	float s1 = strand_spec(normalize(t + NORMAL * (shift - 0.08)), h, 70.0);
	float s2 = strand_spec(normalize(t + NORMAL * (shift + 0.14)), h, 18.0);
	SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * SPECULAR_AMOUNT * wrap * (s1 * shine + s2 * shine_tint * ALBEDO) ;
}
