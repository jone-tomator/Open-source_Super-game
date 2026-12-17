shader_type spatial;
// The bubble above a guest: a dark disc and a ring that empties while patience runs out.
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;

uniform float left : hint_range(0.0, 1.0) = 1.0;
uniform vec3 back : source_color = vec3(0.08, 0.06, 0.05);
uniform vec3 good : source_color = vec3(0.5, 0.8, 0.4);
uniform vec3 bad : source_color = vec3(0.9, 0.3, 0.25);

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

void fragment() {
	vec2 p = UV - 0.5;
	float d = length(p) * 2.0;
	float soft = fwidth(d);
	float angle = fract(atan(p.x, -p.y) / TAU + 1.0);
	float ring = smoothstep(0.80 - soft, 0.80, d) * (1.0 - smoothstep(0.98 - soft, 0.98, d));
	vec3 lit = mix(bad, good, smoothstep(0.15, 0.65, left));
	ALBEDO = mix(back, mix(back * 2.2, lit, step(angle, left)), ring);
	ALPHA = (1.0 - smoothstep(1.0 - soft, 1.0, d)) * mix(0.72, 1.0, ring);
}
