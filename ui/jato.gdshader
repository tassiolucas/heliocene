shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
// Jato de motor num cilindro de raio 1: nasce no bocal (y = +0,5) e some no fim.
// No vácuo o gás se abre em leque; com ar em volta fica estreito, com losangos de choque.
uniform vec3 cor : source_color = vec3(1.0, 0.6, 0.2);
uniform float forca = 1.0;
uniform float corte = 2.0;    // fração do jato até o chão
uniform float vacuo = 1.0;    // 0 = dentro do ar, 1 = vácuo
uniform float nucleo = 0.0;   // 1 = miolo quente, 0 = véu de fora
varying float t;

float ruido(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	vec4 h = fract(sin(vec4(dot(i, vec2(127.1, 311.7)), dot(i + vec2(1, 0), vec2(127.1, 311.7)), dot(i + vec2(0, 1), vec2(127.1, 311.7)), dot(i + vec2(1, 1), vec2(127.1, 311.7)))) * 43758.5);
	return mix(mix(h.x, h.y, f.x), mix(h.z, h.w, f.x), f.y);
}

void vertex() {
	t = 0.5 - VERTEX.y;
	float veu = 1.0 + mix(0.35 * sin(3.14159 * min(1.0, t * 1.15)) - 0.65 * t, 3.4 * pow(t, 0.62), vacuo);
	float miolo = 0.82 * mix(1.0 - 0.75 * t, 1.0 + 0.9 * t, vacuo);
	VERTEX.xz *= mix(veu, miolo, nucleo);
}

void fragment() {
	float borda = abs(dot(normalize(NORMAL), VIEW));
	float macio = pow(borda, mix(2.4, 1.5, nucleo));
	float fluxo = ruido(vec2(UV.x * 9.0, t * 7.0 - TIME * 16.0)) * 0.55 + ruido(vec2(UV.x * 21.0, t * 17.0 - TIME * 31.0)) * 0.45;
	float some = pow(clamp(1.0 - t, 0.0, 1.0), mix(1.8, 2.6, vacuo));
	float choque = pow(0.5 + 0.5 * cos(t * 30.0), 5.0) * (1.0 - t) * (1.0 - vacuo) * nucleo;
	vec3 c = mix(cor, vec3(1.0, 0.97, 0.9), clamp(nucleo * (0.55 + 0.45 * some) + choque * 0.6, 0.0, 1.0));
	float a = some * macio * mix(0.62, 1.0, fluxo) * mix(mix(0.55, 0.30, vacuo), 0.95, nucleo) + choque * macio * 0.8;
	a *= smoothstep(0.0, 0.03, t) * 0.6 + 0.4;
	a *= 1.0 - smoothstep(corte * 0.9, corte, t);
	ALBEDO = c;
	ALPHA = clamp(a * forca, 0.0, 1.0);
}
