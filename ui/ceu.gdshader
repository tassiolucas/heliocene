shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never, shadows_disabled, fog_disabled;
// Céu dos pousos: do horizonte ao alto, com o Sol e a claridade em volta dele.
uniform vec3 baixo : source_color = vec3(0.8, 0.6, 0.45);
uniform vec3 alto : source_color = vec3(0.45, 0.3, 0.22);
uniform vec3 clarao : source_color = vec3(1.0, 0.9, 0.8);
uniform vec3 sol = vec3(0.5, 0.4, 0.6);
varying vec3 d;
void vertex() { d = VERTEX; }
void fragment() {
	vec3 v = normalize(d);
	vec3 c = mix(baixo, alto, pow(clamp(v.y + 0.02, 0.0, 1.0), 0.55));
	float s = max(0.0, dot(v, normalize(sol)));
	c += clarao * (pow(s, 1400.0) * 3.0 + pow(s, 90.0) * 0.25 + pow(s, 8.0) * 0.12);
	ALBEDO = c;
}
