shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
// Chão dos pousos: textura em duas escalas para não repetir, projetada de cima
// e dos lados. A malha traz na cor do vértice a variação de tom.
uniform sampler2D tom : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relevo : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 cor : source_color = vec3(0.6);
uniform vec3 cor2 : source_color = vec3(0.5);
uniform float passo = 0.16;
uniform float aspero = 1.0;
varying vec3 lugar;
varying vec3 nor;

void vertex() {
	lugar = VERTEX;
	nor = NORMAL;
	TANGENT = vec3(1.0, 0.0, 0.0);
	BINORMAL = vec3(0.0, 0.0, 1.0);
}

vec4 de_todo_lado(sampler2D t, float s) {
	vec3 w = pow(abs(normalize(nor)), vec3(4.0));
	w /= w.x + w.y + w.z;
	return texture(t, lugar.xz * s) * w.y + texture(t, lugar.zy * s) * w.x + texture(t, lugar.xy * s) * w.z;
}

void fragment() {
	float a = de_todo_lado(tom, passo).r;
	float b = texture(tom, lugar.xz * passo * 0.137).r;
	float longe = texture(tom, lugar.xz * passo * 0.021).r;
	float k = (a * 1.05 + b * 0.55 + longe * 0.4) / 1.18;
	ALBEDO = mix(cor2, cor, clamp((longe - 0.45) * 3.0 + 0.3, 0.0, 1.0)) * k * 1.0 * COLOR.r * 1.12;
	vec3 n1 = de_todo_lado(relevo, passo).rgb;
	vec3 n2 = texture(relevo, lugar.zx * passo * 0.19).rgb;
	NORMAL_MAP = vec3((n1.xy + n2.xy) * 0.5, 1.0);
	NORMAL_MAP_DEPTH = 1.5 * aspero;
	ROUGHNESS = 1.0;
}
