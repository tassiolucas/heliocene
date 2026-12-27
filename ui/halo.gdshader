shader_type spatial;
render_mode unshaded, blend_add, cull_front, depth_draw_never, shadows_disabled;
// Ar visto de lado, por fora do disco do mundo: some com a altura, sem borda dura.
uniform vec3 cor : source_color = vec3(0.3, 0.6, 1.0);
uniform vec3 sol = vec3(0.6, 0.5, 0.6);
uniform float casca = 1.08;    // raio desta esfera em relação ao mundo
varying vec3 mundo;
varying vec3 centro;
varying float raio;

void vertex() {
	mundo = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	centro = MODEL_MATRIX[3].xyz;
	raio = length(MODEL_MATRIX[0].xyz) / casca;
}

void fragment() {
	vec3 d = normalize(mundo - CAMERA_POSITION_WORLD);
	vec3 oc = centro - CAMERA_POSITION_WORLD;
	vec3 perto = CAMERA_POSITION_WORLD + d * dot(oc, d) - centro;
	float alto = (length(perto) - raio) / (raio * (casca - 1.0));
	float dia = smoothstep(-0.35, 0.4, dot(normalize(perto), normalize(sol)));
	ALBEDO = mix(cor, vec3(1.0), 0.22 * exp(-max(alto, 0.0) * 9.0));
	ALPHA = clamp(exp(-max(alto, 0.0) * 5.5) * (1.0 - smoothstep(0.7, 1.0, alto)) * dia * 0.62, 0.0, 1.0);
}
