shader_type spatial;
// Oyuncu forması: kulüp rengi, desen (dikey / yatay çubuk) ve formaya basılı
// isim + numara. Desen ve baskı, ağın dinlenme pozundaki konumundan (UV2)
// hesaplanır: kumaş kıvrılınca baskı da onunla kıvrılır.
// Köşe rengi: r = sırt bölgesi, g = göğüs bölgesi (PawnModel yazar).

uniform vec4 shirt_color : source_color = vec4(1.0);
uniform vec4 pattern_color : source_color = vec4(1.0);
uniform int pattern = 0;            // 0 düz, 1 dikey çubuk, 2 yatay çubuk
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap;
uniform sampler2D print_tex : source_color, filter_linear;
// Sırt baskısı alanı (dinlenme pozunda, m): x [-W/2, W/2], y [TOP-H, TOP]
uniform float back_w = 0.34;
uniform float back_top = 1.445;
uniform float back_h = 0.40;
// Göğüs numarası: oyuncunun sağ göğsü (model -X)
uniform vec2 chest_min = vec2(-0.12, 1.23);
uniform float chest_size = 0.10;

varying vec2 rest_xy;
varying float back_mask;
varying float chest_mask;

void vertex() {
	rest_xy = UV2;
	back_mask = COLOR.r;
	chest_mask = COLOR.g;
}

void fragment() {
	vec3 base = shirt_color.rgb;
	if (pattern == 1) {
		base = mix(shirt_color.rgb, pattern_color.rgb, step(0.5, fract(rest_xy.x / 0.13 + 0.25)));
	} else if (pattern == 2) {
		base = mix(shirt_color.rgb, pattern_color.rgb, step(0.5, fract(rest_xy.y / 0.13)));
	}
	vec4 pr = vec4(0.0);
	// Sırt: arkadan bakınca okunur (model +X ekranda solda).
	vec2 bu = vec2((back_w * 0.5 - rest_xy.x) / back_w, (back_top - rest_xy.y) / back_h);
	if (back_mask > 0.5 && bu.x > 0.0 && bu.x < 1.0 && bu.y > 0.0 && bu.y < 1.0) {
		pr = texture(print_tex, vec2(bu.x, bu.y * (2.0 / 3.0)));
	}
	vec2 cu = vec2((rest_xy.x - chest_min.x) / chest_size, (chest_min.y + chest_size - rest_xy.y) / chest_size);
	if (chest_mask > 0.5 && cu.x > 0.0 && cu.x < 1.0 && cu.y > 0.0 && cu.y < 1.0) {
		pr = texture(print_tex, vec2(cu.x * 0.5, 2.0 / 3.0 + cu.y / 3.0));
	}
	ALBEDO = mix(base, pr.rgb, pr.a);
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	NORMAL_MAP_DEPTH = 0.6;
	ROUGHNESS = 0.85;
}
