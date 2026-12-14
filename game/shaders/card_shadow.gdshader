shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
// Zachte contactschaduw onder een kaart die op het vilt ligt (afgeronde rechthoek, randen vervagen).
uniform float aspect = 1.4;
uniform float softness = 0.10;    // in kaartbreedtes
uniform float strength = 0.55;
instance uniform float fade = 1.0;

void fragment() {
	vec2 p = (UV - 0.5) * vec2(1.0, aspect);
	vec2 hs = vec2(0.5, 0.5 * aspect) - vec2(softness + 0.06);
	vec2 q = abs(p) - hs;
	float sdf = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - 0.06;
	float a = 1.0 - smoothstep(-softness, softness, sdf);
	ALBEDO = vec3(0.0);
	ALPHA = a * strength * fade;
}
