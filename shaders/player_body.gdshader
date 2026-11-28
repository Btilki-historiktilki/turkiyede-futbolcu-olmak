shader_type spatial;
// Oyuncu modelinin vücudu: ten dokusu (tonu ayarlanabilir) + tozluk bölgesi.
// Tozluk maskesi köşe renginin kırmızı kanalında (PawnModel yükleme sırasında yazar).

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap;
uniform vec4 skin_tint : source_color = vec4(1.0);
uniform vec4 sock_color : source_color = vec4(1.0);
uniform vec4 sock_trim : source_color = vec4(1.0);

varying float sock;
varying float trim;

void vertex() {
	sock = COLOR.r;
	trim = COLOR.g;
}

void fragment() {
	vec3 skin = texture(albedo_tex, UV).rgb * skin_tint.rgb;
	vec3 s = mix(sock_color.rgb, sock_trim.rgb, step(0.5, trim));
	ALBEDO = mix(skin, s, step(0.5, sock));
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	NORMAL_MAP_DEPTH = mix(1.0, 0.35, step(0.5, sock));
	ROUGHNESS = mix(0.6, 0.9, step(0.5, sock));
}
