class_name ShirtNumberPicker
extends PanelContainer
## Transferde forma numarası seçimi: 1–99 arası ızgara, takımda dolu numaralar
## kapalı. Seçilince PlayerProfile'a yazılır ve number_chosen yayılır.
##
## Kullanım (transfer ekranı gelince):
##   var p := ShirtNumberPicker.new()
##   p.club = "Yeni Kulüp"
##   p.taken = [1, 4, 7, 9, 10]   # kulüpte dolu numaralar
##   add_child(p)
##   p.number_chosen.connect(func(n): ...)

signal number_chosen(number: int)

var club := ""
var taken: Array = []
## Seçim yapılınca profile kaydetsin mi (test için kapatılabilir).
var save_to_profile := true

const BG := Color("f6f3ec")
const TEXT := Color("1f2328")
const MUTED := Color("8a8f98")


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var sb := StyleBoxFlat.new()
	sb.bg_color = BG
	add_theme_stylebox_override("panel", sb)
	var margin := MarginContainer.new()
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 40)
	add_child(margin)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 20)
	margin.add_child(col)
	var title := Label.new()
	title.text = "Forma numaranı seç"
	title.add_theme_font_size_override("font_size", 48)
	title.add_theme_color_override("font_color", TEXT)
	col.add_child(title)
	var sub := Label.new()
	sub.text = "%sDolu numaralar seçilemez." % (club + " · " if club != "" else "")
	sub.add_theme_font_size_override("font_size", 28)
	sub.add_theme_color_override("font_color", MUTED)
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(sub)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 5
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 14)
	scroll.add_child(grid)
	var accent := ClubData.primary(club) if club != "" else Color("1f3a93")
	for n in range(1, 100):
		var b := Button.new()
		b.text = str(n)
		b.custom_minimum_size = Vector2(0, 96)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 36)
		var free := not taken.has(n)
		b.disabled = not free
		var st := StyleBoxFlat.new()
		st.bg_color = accent if free else Color("dcd8cf")
		st.set_corner_radius_all(16)
		for s: String in ["normal", "hover", "pressed", "disabled", "focus"]:
			b.add_theme_stylebox_override(s, st)
		var fc := ClubData.text_color(accent) if free else MUTED
		for c: String in ["font_color", "font_hover_color", "font_pressed_color", "font_disabled_color", "font_focus_color"]:
			b.add_theme_color_override(c, fc)
		b.pressed.connect(_choose.bind(n))
		grid.add_child(b)


func _choose(n: int) -> void:
	if save_to_profile:
		PlayerProfile.set_shirt_number(n)
	number_chosen.emit(n)
