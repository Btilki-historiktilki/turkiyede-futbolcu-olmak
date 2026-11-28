shader_type spatial;
// Biçilmiş çim: kale çizgisine paralel şeritler + çok hafif doku.

// Doğrusal (linear) renk değerleri.
uniform vec3 color_a = vec3(0.050, 0.200, 0.060);
uniform vec3 color_b = vec3(0.062, 0.240, 0.075);
uniform float stripe = 5.5;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float s = mod(floor(world_pos.z / stripe), 2.0);
	vec3 c = mix(color_a, color_b, s);
	float n = fract(sin(dot(floor(world_pos.xz * 6.0), vec2(12.9898, 78.233))) * 43758.5453);
	c *= 0.98 + 0.04 * n;
	ALBEDO = c;
	ROUGHNESS = 0.95;
	SPECULAR = 0.15;
}
