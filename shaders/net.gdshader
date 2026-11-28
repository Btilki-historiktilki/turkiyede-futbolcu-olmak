shader_type spatial;
render_mode cull_disabled, blend_mix, depth_draw_never;
// Kale filesi: kare ağ deseni; top çarpınca vuruş noktası çevresinde dalgalanır.

uniform vec2 size = vec2(7.32, 2.44);   // panelin metre cinsinden boyu (UV 0..1 buna yayılır)
uniform float cell = 0.13;
uniform float line_width = 0.13;        // göz genişliğine oranla ip kalınlığı
uniform vec3 hit_pos = vec3(0.0, 1.0, -2.0);
uniform float shake = 0.0;
uniform float shake_time = 0.0;

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float d = distance(w, hit_pos);
	float edge = sin(3.14159 * UV.x) * sin(3.14159 * UV.y);
	float amp = 0.28 * shake * exp(-d * d / 1.1) * cos(shake_time * 24.0) * edge;
	VERTEX += NORMAL * amp;
}

void fragment() {
	vec2 g = UV * size / cell;
	vec2 f = abs(fract(g) - 0.5);
	float m = max(f.x, f.y);
	float fw = max(fwidth(g.x), fwidth(g.y));
	float l = smoothstep(0.5 - line_width - fw, 0.5 - line_width + fw * 0.5, m);
	// Uzakta ipler pikselden incelir: titremesin diye ortalama bir saydamlığa yaklaşır.
	float far = clamp((fw - 0.3) * 2.0, 0.0, 1.0);
	ALBEDO = vec3(0.96);
	ALPHA = mix(mix(0.03, 0.8, l), 0.22, far);
	ROUGHNESS = 0.9;
}
