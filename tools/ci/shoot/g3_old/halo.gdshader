shader_type spatial;
// Пятно света вокруг огня в темноте: круглое, всегда лицом к глазу. Издали заменяет сам светильник.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;

global uniform vec4 season_b; // w - темнота
instance uniform vec4 tint : source_color = vec4(1.0, 0.8, 0.5, 1.0);

varying float power;

void vertex() {
	vec3 w = MODEL_MATRIX[3].xyz;
	vec3 eye = CAMERA_POSITION_WORLD - w;
	float d = length(eye);
	vec4 p = VIEW_MATRIX * vec4(w + eye / max(d, 0.01) * min(0.22, d * 0.3), 1.0);
	p.xy += VERTEX.xy * length(MODEL_MATRIX[0].xyz) * (0.55 + d * 0.010);
	VERTEX = p.xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
	power = season_b.w * mix(0.18, 0.80, smoothstep(3.0, 45.0, d)) * (1.0 - smoothstep(130.0, 165.0, d));
}

void fragment() {
	float r = length(UV * 2.0 - 1.0);
	float k = clamp(1.0 - r, 0.0, 1.0);
	float core = smoothstep(0.80, 0.97, k);
	ALBEDO = tint.rgb * (k * k * k * 0.8 + core) * power;
}
