// Particelle di fuoco (scia del meteorite ed esplosione): billboard additivo
// con colore HDR, così il glow dell'Environment le fa risplendere.
shader_type spatial;
// fog_disabled: con il blend additivo la nebbia verrebbe sommata anche agli angoli trasparenti dei quad
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D sprite : source_color, filter_linear, repeat_disable;
uniform float energy = 4.0;
uniform float soft_distance = 2.0;   // sfuma i quad dove toccano il terreno
uniform sampler2D depth_texture : hint_depth_texture, filter_nearest;

void vertex() {
	// billboard rivolto alla camera, mantenendo la scala della particella
	mat4 bb = mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	bb = bb * mat4(
			vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
			vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
			vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0),
			vec4(0.0, 0.0, 0.0, 1.0));
	// rotazione della particella (angle_min / angle_max del ParticleProcessMaterial)
	float a = INSTANCE_CUSTOM.x;
	vec2 r = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * VERTEX.xy;
	VERTEX.xy = r;
	MODELVIEW_MATRIX = VIEW_MATRIX * bb;
}

void fragment() {
	vec4 tex = texture(sprite, UV);
	float depth = texture(depth_texture, SCREEN_UV).r;
	vec4 ndc = vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	vec4 view = INV_PROJECTION_MATRIX * ndc;
	view.xyz /= view.w;
	float soft = clamp((VERTEX.z - view.z) / soft_distance, 0.0, 1.0);
	ALBEDO = COLOR.rgb * tex.rgb * energy * tex.a * COLOR.a * soft;
}
