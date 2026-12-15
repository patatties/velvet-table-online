shader_type spatial;
// Alle accessoires in een materiaal (zie wear_geo.gd). COLOR = kleur (lineair), CUSTOM0 = metaal, ruwheid, soort, parameter,
// CUSTOM1 = plek in het stuk zelf (m): patronen schuiven dus niet als het personage beweegt.
render_mode diffuse_burley, specular_schlick_ggx;

varying flat int kind;
varying vec4 mat;
varying vec3 loc;

void vertex() {
	mat = CUSTOM0;
	loc = CUSTOM1.xyz;
	kind = int(CUSTOM0.z + 0.5);
}

float hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}
float noise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}
// hoogte -> normaal, met schermafgeleiden; vervaagt als het patroon kleiner wordt dan een beeldpunt
vec3 bump(vec3 n, vec3 pos, float h, float amount) {
	vec3 dx = dFdx(pos);
	vec3 dy = dFdy(pos);
	vec3 a = cross(dy, n);
	vec3 b = cross(n, dx);
	float d = dot(dx, a);
	vec3 g = sign(d) * (dFdx(h) * a + dFdy(h) * b);
	vec3 r = abs(d) * n - amount * g;
	return dot(r, r) > 1e-24 ? normalize(r) : n;
}

void fragment() {
	vec3 c = COLOR.rgb;
	float metal = mat.x;
	float rough = mat.y;
	float spec = 0.5;
	vec3 glint = vec3(0.0);                  // een steen vangt ook in het donker nog wat licht
	vec3 n = NORMAL;
	float px = length(fwidth(loc));          // meter per beeldpunt
	float fres = pow(1.0 - clamp(dot(n, VIEW), 0.0, 1.0), 4.0);
	if (kind == 1) {                         // leer
		float k = 1.0 - smoothstep(0.0003, 0.0012, px);
		if (k > 0.0) {
			float h = noise(loc * 1500.0) * 0.6 + noise(loc * 3100.0) * 0.4;
			n = bump(n, VERTEX, h * 0.00012, k);
			c *= 0.86 + 0.28 * h * k;
		}
		rough += 0.08 * (noise(loc * 160.0) - 0.5);
		spec = 0.42;
	} else if (kind == 2) {                  // vilt, suede
		float k = 1.0 - smoothstep(0.0004, 0.002, px);
		float h = noise(loc * 900.0) * 0.5 + noise(loc * 2300.0) * 0.5;
		n = bump(n, VERTEX, h * 0.00014, k);
		c *= 0.8 + 0.3 * mix(0.6, h, k) + 0.16 * noise(loc * 60.0);
		c += (c * 1.1 + 0.012) * fres * 0.9;
		spec = 0.16;
	} else if (kind == 3) {                  // stro: gevlochten banen (UV in meter)
		vec2 q = UV * 420.0;
		float k = 1.0 - smoothstep(0.0005, 0.0022, px);
		float o = step(0.5, fract((floor(q.x) + floor(q.y)) * 0.5));
		vec2 f = fract(q) - 0.5;
		float h = mix(cos(f.x * 3.14) * (0.6 + 0.4 * cos(f.y * 6.0)), cos(f.y * 3.14) * (0.6 + 0.4 * cos(f.x * 6.0)), o);
		n = bump(n, VERTEX, h * 0.0005, k);
		c *= mix(0.86, 0.55 + 0.5 * h, k) * (0.9 + 0.2 * hash(vec3(floor(q), o)));
		spec = 0.3;
	} else if (kind == 4) {                  // geslepen steen: elk facet kaatst een ander stukje licht terug
		vec3 r = refract(-VIEW, n, 0.42);
		vec3 w = (INV_VIEW_MATRIX * vec4(r, 0.0)).xyz;
		vec3 cell = floor(w * 5.0 + loc * 260.0 + 0.5);
		float s = hash(cell);
		float s2 = hash(cell.yzx + 7.0);
		c *= mix(0.35, 1.5, s) * mat.w;
		c *= mix(vec3(1.0), vec3(0.75 + 0.5 * s2, 0.95, 1.25 - 0.5 * s2), 0.35);      // zweem van kleurschifting
		c += vec3(0.9) * fres * 0.4;
		rough = mix(0.14, 0.3, s2);
		glint = c * s * s * 0.22;
		spec = 1.0;
	} else if (kind == 5) {                  // parel
		c = mix(c, c * vec3(1.02, 0.9, 0.95), smoothstep(0.1, 0.8, fres));
		c += vec3(0.1, 0.12, 0.13) * fres;
		spec = 0.7;
	} else if (kind == 6) {                  // geweven stof, gebreid katoen
		float k = 1.0 - smoothstep(0.0003, 0.0014, px);
		vec3 q = loc * 2600.0;
		float h = sin(q.x) * sin(q.y) * 0.5 + sin(q.z + q.y) * 0.5;
		n = bump(n, VERTEX, h * 0.00009, k);
		c *= 0.94 + 0.1 * h * k;
		c += c * fres * 0.3;
		spec = 0.2;
	} else if (kind == 7) {                  // ribslint
		float k = 1.0 - smoothstep(0.0003, 0.0015, px);
		float h = sin(UV.x * 5200.0);
		n = bump(n, VERTEX, h * 0.00012, k);
		spec = 0.45;
	} else if (kind == 8) {                  // schildpad: vlekken in het materiaal
		float h = noise(loc * vec3(170.0, 230.0, 170.0)) * 0.65 + noise(loc * 520.0) * 0.35;
		c = mix(c, vec3(0.42, 0.17, 0.035), smoothstep(0.46, 0.66, h));
		spec = 0.55;
	} else if (kind == 9) {                  // geborsteld metaal
		float h = noise(vec3(UV.x * 300.0, UV.y * 9000.0, 1.0));
		rough += 0.14 * (h - 0.4) * (1.0 - smoothstep(0.0004, 0.002, px));
	} else if (kind == 10) {                 // gegraveerde ribbels rondom (UV.x langs de rand)
		float k = 1.0 - smoothstep(0.0003, 0.0011, px);
		n = bump(n, VERTEX, sin(UV.x * 6283.0) * 0.00022, k);
	}
	ALBEDO = c;
	EMISSION = glint;
	METALLIC = metal;
	ROUGHNESS = clamp(rough, 0.03, 1.0);
	SPECULAR = spec;
	NORMAL = n;
	AO = COLOR.a;
}
