shader_type spatial;
// Órbita ou trajetória: fita de largura constante na tela. O trecho já
// percorrido (UV2.x < feito) fica cheio; o que falta, tracejado.
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec4 cor : source_color = vec4(0.5, 0.6, 0.8, 0.6);
uniform float largura = 2.0;
uniform float altura = 900.0;
uniform float feito = 1.0;
uniform float tracos = 60.0;
varying float lado;

void vertex() {
	vec4 a = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	vec4 b = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX + NORMAL * 0.05, 1.0);
	float prop = VIEWPORT_SIZE.x / VIEWPORT_SIZE.y;
	vec2 d = b.xy / b.w - a.xy / a.w;
	d.x *= prop;
	d = length(d) > 1e-7 ? normalize(d) : vec2(1.0, 0.0);
	vec2 n = vec2(-d.y, d.x);
	n.x /= prop;
	lado = UV.x;
	a.xy += n * UV.x * (largura + 1.5) / altura * a.w;
	POSITION = a;
}

void fragment() {
	float cheio = step(UV2.x, feito);
	float traco = smoothstep(0.42, 0.5, abs(fract(UV2.x * tracos) - 0.5) + 0.2);
	ALBEDO = cor.rgb;
	ALPHA = cor.a * smoothstep(1.0, 0.45, abs(lado)) * mix(0.55 * traco, 1.0, cheio);
}
