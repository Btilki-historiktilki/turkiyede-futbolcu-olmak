shader_type canvas_item;
// Olay kartı portresi: resmin bir bölgesini (region: x, y, w, h; 0–1) yuvarlak
// kırpar, kenarına renkli halka çizer.

uniform vec4 region = vec4(0.13, 0.04, 0.74, 0.74);
uniform vec4 ring_color : source_color = vec4(1.0);
uniform float ring_width = 0.05;

void fragment() {
	float r = length(UV - vec2(0.5));
	float aa = max(fwidth(r), 0.002);
	vec4 tex = texture(TEXTURE, region.xy + UV * region.zw);
	float inner = 0.5 - ring_width;
	vec4 col = mix(tex, ring_color, smoothstep(inner - aa, inner + aa, r));
	col.a *= 1.0 - smoothstep(0.5 - aa * 1.5, 0.5, r);
	COLOR = col;
}
