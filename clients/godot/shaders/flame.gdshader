shader_type spatial;
// A flame on a flat card that always faces the camera but stays upright.
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, shadows_disabled;

uniform vec3 color : source_color = vec3(1.0, 0.5, 0.15);
uniform float energy = 2.0;
uniform float flicker = 1.0;
uniform float offset = 0.0;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(normalize(cross(vec3(0.0, 1.0, 0.0), INV_VIEW_MATRIX[2].xyz)) * length(MODEL_MATRIX[0].xyz), 0.0), vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(normalize(vec3(INV_VIEW_MATRIX[2].x, 0.0, INV_VIEW_MATRIX[2].z)), 0.0), MODEL_MATRIX[3]);
}

void fragment() {
	float t = TIME * mix(0.12, 0.9, flicker) + offset;
	vec2 p = vec2(UV.x - 0.5, 1.0 - UV.y); // 0 at the bottom.
	p.x += (texture(noise, vec2(UV.x * 0.4 + offset, UV.y * 0.5 + t)).r - 0.5) * 0.5 * p.y;
	float width = 0.42 * (1.0 - p.y) * smoothstep(0.0, 0.16, p.y + 0.05);
	float body = smoothstep(width, width * 0.2, abs(p.x)) * smoothstep(1.0, 0.35, p.y);
	body *= 0.55 + 0.75 * texture(noise, vec2(UV.x * 0.7, UV.y * 0.6 + t * 1.3)).r;
	ALBEDO = mix(color, vec3(1.0, 0.93, 0.72), body * body) * energy;
	ALPHA = clamp(body * 1.3, 0.0, 1.0);
}
