shader_type spatial;
// Klasik top: ikosahedronun 12 köşesine siyah yamalar (yamalar topla birlikte döner).

varying vec3 obj_normal;

void vertex() {
	obj_normal = normalize(VERTEX);
}

void fragment() {
	float p = 0.5257311;
	float q = 0.8506508;
	vec3 v[12] = {
		vec3(0.0, p, q), vec3(0.0, p, -q), vec3(0.0, -p, q), vec3(0.0, -p, -q),
		vec3(p, q, 0.0), vec3(p, -q, 0.0), vec3(-p, q, 0.0), vec3(-p, -q, 0.0),
		vec3(q, 0.0, p), vec3(-q, 0.0, p), vec3(q, 0.0, -p), vec3(-q, 0.0, -p)
	};
	vec3 n = normalize(obj_normal);
	float m = 0.0;
	for (int i = 0; i < 12; i++) {
		m = max(m, dot(n, v[i]));
	}
	float black = smoothstep(0.928, 0.938, m);
	ALBEDO = mix(vec3(0.96), vec3(0.07), black);
	ROUGHNESS = 0.4;
}
