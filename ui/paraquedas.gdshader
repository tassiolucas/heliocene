shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap, specular_disabled;
// Velame de faixa e fenda: gomos, uma fenda perto da borda e o tecido estufado.
varying vec3 p;
void vertex() {
	p = VERTEX;
	float a = atan(VERTEX.x, VERTEX.z);
	float gomo = abs(sin(a * 10.0));
	float r = length(VERTEX.xz);
	VERTEX.xz *= 1.0 + 0.035 * gomo * r + 0.012 * r * sin(TIME * 9.0 + a * 3.0);
	VERTEX.y -= 0.05 * (1.0 - gomo) * r;
}
void fragment() {
	float r = length(p.xz);
	if (r < 0.07 || (r > 0.74 && r < 0.80)) { discard; }
	float gomo = step(0.5, fract((atan(p.x, p.z) / 6.28318 + 0.5) * 10.0));
	vec3 c = mix(vec3(0.93, 0.91, 0.87), vec3(0.86, 0.30, 0.13), gomo);
	if (r > 0.80) { c = mix(c.bgr * 0.2 + vec3(0.75, 0.73, 0.70), c, 0.35); }
	ALBEDO = c;
	ROUGHNESS = 1.0;
	EMISSION = c * (FRONT_FACING ? 0.05 : 0.16);
}
