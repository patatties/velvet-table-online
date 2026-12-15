shader_type spatial;
// Brillenglas en klep: kleur en dekking per punt (COLOR), spiegelend aan de rand.
render_mode blend_mix, depth_draw_opaque, cull_disabled, specular_schlick_ggx;

varying vec4 mat;

void vertex() {
	mat = CUSTOM0;
}

void fragment() {
	vec3 n = FRONT_FACING ? NORMAL : -NORMAL;
	float f = pow(1.0 - clamp(abs(dot(n, VIEW)), 0.0, 1.0), 3.0);
	NORMAL = n;
	ALBEDO = COLOR.rgb;
	METALLIC = mat.x * 0.4;
	ROUGHNESS = max(mat.y, 0.2);          // scherper geeft een uitgebeten witte vlek van de lamp
	SPECULAR = 0.35;
	ALPHA = clamp(COLOR.a + f * 0.35, 0.0, 1.0);
}
