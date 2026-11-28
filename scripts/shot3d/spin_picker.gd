class_name SpinPicker
extends Control
## Nişan alındıktan sonra ekrana gelen büyük top: oyuncu topun neresine
## vuracağını seçer. Sonuç birim daire içinde bir nokta (x sağa, y yukarı):
##   sağdan vuruş → top sola kıvrılır, soldan vuruş → sağa kıvrılır,
##   alttan vuruş → top yükselir (aşırtma), üstten vuruş → top düşer (sert, alçak).

signal picked(contact: Vector2)

const BALL_RADIUS := 150.0     # taban çözünürlükte (720 genişlik) piksel
const PANEL_HEIGHT := 470.0

## Üst ve alt ipucu yazıları (pas sahnesi kendi anlamlarını yazar).
var top_label := "alçak, sert"
var bottom_label := "yükselen / aşırtma"
var _contact := Vector2.INF
var _flash := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false


func open() -> void:
	_contact = Vector2.INF
	visible = true
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.15)
	queue_redraw()


func close() -> void:
	visible = false


func _center() -> Vector2:
	return Vector2(size.x * 0.5, size.y - PANEL_HEIGHT * 0.5 - 40.0)


func _gui_input(event: InputEvent) -> void:
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	var pos := Vector2.INF
	if event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed:
		pos = (event as InputEventScreenTouch).position
	elif event is InputEventMouseButton and (event as InputEventMouseButton).pressed \
			and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		pos = (event as InputEventMouseButton).position
	if pos == Vector2.INF or _contact != Vector2.INF:
		return
	var d := (pos - _center()) / BALL_RADIUS
	if d.length() > 1.0:
		return
	accept_event()
	choose(Vector2(d.x, -d.y))


## Seçimi uygular (testler de doğrudan çağırabilir).
func choose(contact: Vector2) -> void:
	_contact = contact.limit_length(1.0)
	queue_redraw()
	# İşaret kısa bir an görünsün, sonra şut başlasın.
	get_tree().create_timer(0.18).timeout.connect(func() -> void:
		close()
		picked.emit(_contact))


func _draw() -> void:
	var c := _center()
	var r := BALL_RADIUS
	var font := ThemeDB.fallback_font
	# Alt panel
	draw_rect(Rect2(0, size.y - PANEL_HEIGHT - 150.0, size.x, PANEL_HEIGHT + 150.0), Color(0, 0, 0, 0.45))
	var title := "Topun neresine vuracaksın?"
	draw_string_outline(font, Vector2(0, c.y - r - 70.0), title, HORIZONTAL_ALIGNMENT_CENTER, size.x, 34, 6, Color(0, 0, 0, 0.5))
	draw_string(font, Vector2(0, c.y - r - 70.0), title, HORIZONTAL_ALIGNMENT_CENTER, size.x, 34, Color.WHITE)
	# Top: gölge, gövde, yamalar
	draw_circle(c + Vector2(6, 8), r, Color(0, 0, 0, 0.3))
	draw_circle(c, r, Color(0.97, 0.97, 0.97))
	var pent := PackedVector2Array()
	for k in 5:
		pent.append(c + Vector2.from_angle(k * TAU / 5.0 - PI * 0.5) * r * 0.3)
	draw_colored_polygon(pent, Color(0.1, 0.1, 0.1))
	for k in 5:
		var a := k * TAU / 5.0 + PI * 0.5
		var p := c + Vector2.from_angle(a) * r * 0.78
		var patch := PackedVector2Array()
		for j in 5:
			patch.append(p + Vector2.from_angle(a + j * TAU / 5.0) * r * 0.2)
		draw_colored_polygon(patch, Color(0.1, 0.1, 0.1))
	draw_arc(c, r, 0, TAU, 64, Color(0.15, 0.15, 0.15), 4.0, true)
	# Yardımcı artı işareti
	var guide := Color(1.0, 0.85, 0.2, 0.55)
	draw_line(c - Vector2(r * 0.92, 0), c + Vector2(r * 0.92, 0), guide, 2.0, true)
	draw_line(c - Vector2(0, r * 0.92), c + Vector2(0, r * 0.92), guide, 2.0, true)
	# Kenar ipuçları
	var tip := Color(1, 1, 1, 0.85)
	draw_string(font, Vector2(c.x - r - 190.0, c.y + 10.0), "sağa falso", HORIZONTAL_ALIGNMENT_RIGHT, 170.0, 26, tip)
	draw_string(font, Vector2(c.x + r + 20.0, c.y + 10.0), "sola falso", HORIZONTAL_ALIGNMENT_LEFT, 170.0, 26, tip)
	draw_string(font, Vector2(0, c.y - r - 22.0), top_label, HORIZONTAL_ALIGNMENT_CENTER, size.x, 24, tip)
	draw_string(font, Vector2(0, c.y + r + 40.0), bottom_label, HORIZONTAL_ALIGNMENT_CENTER, size.x, 24, tip)
	# Seçilen nokta
	if _contact != Vector2.INF:
		var p := c + Vector2(_contact.x, -_contact.y) * r
		draw_circle(p, 20.0, Color(1.0, 0.3, 0.24, 0.9))
		draw_arc(p, 26.0, 0, TAU, 32, Color.WHITE, 3.0, true)
