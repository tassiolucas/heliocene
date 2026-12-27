shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
// Lençol de poeira que o jato empurra rente ao chão, num disco de raio 1.
uniform vec3 cor : source_color = vec3(0.6);
uniform vec3 brilho : source_color = vec3(1.0, 0.7, 0.4);
uniform float forca = 1.0;
uniform float fogo = 0.0;
varying vec2 p;
float ruido(vec2 q) {
	vec2 i = floor(q);
	vec2 f = fract(q);
	f = f * f * (3.0 - 2.0 * f);
	vec4 h = fract(sin(vec4(dot(i, vec2(127.1, 311.7)), dot(i + vec2(1, 0), vec2(127.1, 311.7)), dot(i + vec2(0, 1), vec2(127.1, 311.7)), dot(i + vec2(1, 1), vec2(127.1, 311.7)))) * 43758.5);
	return mix(mix(h.x, h.y, f.x), mix(h.z, h.w, f.x), f.y);
}
void vertex() { p = VERTEX.xz; }
void fragment() {
	float r = length(p);
	vec2 d = p / max(r, 0.001);
	float raios = ruido(d * 11.0 + vec2(r * 3.0 - TIME * 5.0)) * 0.6 + ruido(d * 27.0 + vec2(r * 7.0 - TIME * 9.0)) * 0.4;
	float a = smoothstep(0.02, 0.16, r) * pow(max(0.0, 1.0 - r), 1.5) * mix(0.25, 1.15, raios);
	float quente = fogo * exp(-r * 9.0);
	ALBEDO = mix(cor, brilho, clamp(quente * 1.4, 0.0, 1.0));
	ALPHA = clamp(a * forca * 0.95 + quente * 0.85, 0.0, 1.0);
}
