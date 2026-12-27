shader_type spatial;
render_mode unshaded;
// Mundo visto de perto: mapa em alta resolução, relevo miúdo por ruído, nuvens,
// linha do dia e da noite suave e bruma na borda.
uniform sampler2D mapa : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nuvens : filter_linear_mipmap_anisotropic, repeat_enable, hint_default_black;
uniform vec3 sol = vec3(0.6, 0.5, 0.6);       // direção da luz, no mundo
uniform vec3 ar : source_color = vec3(0.0);
uniform float tem_ar = 0.0;
uniform float tem_nuvens = 0.0;
uniform float miudo = 0.35;
uniform float escala = 48.0;
varying vec3 objeto;
varying vec3 normal_mundo;

float acaso(vec3 p) { return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453); }
float ruido(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(acaso(i), acaso(i + vec3(1, 0, 0)), f.x), mix(acaso(i + vec3(0, 1, 0)), acaso(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(acaso(i + vec3(0, 0, 1)), acaso(i + vec3(1, 0, 1)), f.x), mix(acaso(i + vec3(0, 1, 1)), acaso(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}
float camadas(vec3 p) { return ruido(p) * 0.68 + ruido(p * 2.7) * 0.32; }

void vertex() {
	objeto = VERTEX;
	normal_mundo = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 c = texture(mapa, UV, -0.8).rgb;
	vec3 s = normalize(sol);
	float agua = tem_nuvens * smoothstep(0.02, 0.14, c.b - max(c.r, c.g) * 0.9);
	// O ruído clareia e escurece como relevo iluminado de lado.
	vec3 p = objeto * escala;
	float d = camadas(p) - camadas(p + s * 0.22);
	c *= 1.0 + d * miudo * 6.0 * (1.0 - agua);
	vec3 n = normalize(normal_mundo);
	float luz = dot(n, s);
	vec3 v = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	c += agua * vec3(1.0, 0.9, 0.7) * pow(max(0.0, dot(reflect(-s, n), v)), 60.0) * 0.5;
	if (tem_nuvens > 0.5) {
		float k = texture(nuvens, UV + vec2(TIME * 0.0004, 0.0), -0.8).r;
		k = clamp(k * 1.15 + (camadas(p * 0.8) - 0.5) * 0.35 * k, 0.0, 1.0);
		float sombra = texture(nuvens, UV + vec2(0.0016, 0.0008)).r;
		c = mix(c * (1.0 - 0.4 * sombra), vec3(1.0), k);
	}
	float dia = smoothstep(-0.10, 0.45, luz);
	float beira = 1.0 - clamp(dot(n, v), 0.0, 1.0);
	c = c * mix(0.02, 1.12, dia);
	c = mix(c, ar * mix(0.05, 1.1, dia), tem_ar * pow(beira, 3.4) * 0.5);
	ALBEDO = c;
}
