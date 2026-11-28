extends Node
## Ekstra odaklı antrenman: oynanabilir antrenman sahneleri. Başarıya göre özellik artar.
##   Şut:       5 şut (ceza sahası, dar açı, uzaktan, kontra)
##   Pas:       5 pas (ileri pas, kanat, kanat değiştirme, ceza sahası önü)
##   Duran top: serbest vuruş, penaltı, korner
##   Kondisyon: topla koşu ve çalım (5 senaryo; sprint ve çalım kondisyon barını tüketir)
## Kariyer ekranı Career.training = {"attr": ...} verip bu sahneye geçer.

const CAREER_SCENE := "res://scenes/career.tscn"
const SHOT_SCENE := preload("res://scenes/shot3d.tscn")
const PASS_SCENE := preload("res://scenes/pass3d.tscn")
const DRIBBLE_SCENE := preload("res://scenes/dribble.tscn")

const DRILLS := {
	"sut": [["shot", 1], ["shot", 2], ["shot", 3], ["shot", 7], ["shot", 5]],
	"pas": [["pass", 1], ["pass", 7], ["pass", 8], ["pass", 2], ["pass", 5]],
	"duran_top": [["shot", 4], ["shot", 6], ["shot", 4], ["pass", 6], ["shot", 4]],
}
const DRIBBLE_REPS := 5

const BG := Color("e9e7e1")
const PANEL := Color("f6f5f1")
const TEXT := Color("2a2a2a")
const MUTED := Color("6e6c66")
const ACCENT := Color("2f9e4f")
const GOOD := Color("1e7b45")
const BAD := Color("b03a2e")

var attr := "sut"
var idx := 0
var score := 0
var total := 5
var sfx: Sfx
var node: Shot3D
var hud: CanvasLayer
var hud_label: Label
var result_layer: CanvasLayer

var dribble: Dribble3D


func _ready() -> void:
	attr = String(Career.training.get("attr", "sut")) if Career.training is Dictionary else "sut"
	sfx = Sfx.new()
	add_child(sfx)
	hud = CanvasLayer.new()
	hud.layer = 20
	add_child(hud)
	hud_label = _label(30, Color.WHITE, 6)
	hud_label.position = Vector2(24, 24 + _safe_top())
	hud.add_child(hud_label)
	if attr == "kondisyon":
		total = DRIBBLE_REPS
		_start_dribble()
	else:
		total = (DRILLS[attr] as Array).size()
		_next_attempt()
	_update_hud()


func _update_hud() -> void:
	hud_label.text = "%s ANTRENMANI · %d/%d · Başarılı %d" % [Life.ATTR_NAMES[attr].to_upper(), mini(idx + 1, total), total, score]


# ================================================================== 3D denemeler

func _next_attempt() -> void:
	var spec: Array = DRILLS[attr][idx]
	var scene: PackedScene = SHOT_SCENE if spec[0] == "shot" else PASS_SCENE
	node = scene.instantiate()
	node.moment_mode = true
	node.external_sfx = sfx
	var club := String(Career.data.get("club", ClubData.HOME_TEAM))
	var home := ClubData.kit(club)
	# Antrenmanda rakipler fosforlu yelekli takım arkadaşları.
	var bib := ClubData._complete({"shirt": Color("d9f02c"), "shorts": home.shorts, "socks": home.socks, "trim": Color("1a1a1a")})
	node.match_ctx = {
		"league": int(Career.data.get("tier", 1)),
		"fan_support": 0.05,
		"home_kit": ClubData.colors(club),
		"away_kit": [bib.shirt, bib.shorts],
		"home_kit_full": home,
		"away_kit_full": bib,
		"attrs": Career.data.get("attrs", {}),
	}
	add_child(node)
	node.moment_done.connect(_on_attempt_done.bind(String(spec[0])))
	node.start_moment(int(spec[1]), int(Career.data.get("tier", 1)), "")


func _on_attempt_done(_kind: String, result: int, _info: Dictionary, kind: String) -> void:
	var ok := false
	if kind == "shot":
		ok = result == Shot3D.Outcome.GOAL
	else:
		ok = result in [Pass3D.PassResult.COMPLETE, Pass3D.PassResult.ASSIST, Pass3D.PassResult.CHANCE,
			Pass3D.PassResult.GOAL, Pass3D.PassResult.SHOT_GOAL]
	if ok:
		score += 1
	if node:
		node.queue_free()
		node = null
	idx += 1
	_update_hud()
	if idx < total:
		_next_attempt()
	else:
		_finish()


# ================================================================== Çalım (kondisyon)

## Kondisyon antrenmanı: çalım sahnesinde 5 senaryo, yelekli takım arkadaşlarına karşı.
func _start_dribble() -> void:
	hud.visible = false
	dribble = DRIBBLE_SCENE.instantiate()
	dribble.training_mode = true
	dribble.tier = int(Career.data.get("tier", 1))
	dribble.attrs = Career.data.get("attrs", {})
	add_child(dribble)
	dribble.attempt_done.connect(_on_dribble_done)


func _on_dribble_done(ok: bool) -> void:
	if ok:
		score += 1
	idx += 1
	if idx < total:
		dribble.next_attempt()
	else:
		dribble.queue_free()
		dribble = null
		_finish()


# ================================================================== Sonuç

func _finish() -> void:
	var success := float(score) / float(total)
	var before := Life.attr(attr)
	var gain := Life.finish_extra(attr, success)
	hud.visible = false
	result_layer = CanvasLayer.new()
	result_layer.layer = 30
	add_child(result_layer)
	var bg := ColorRect.new()
	bg.color = BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	result_layer.add_child(bg)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.25)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	result_layer.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(600, 0)
	panel.add_theme_stylebox_override("panel", _panel_style(PANEL, 32, 40))
	center.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 20)
	panel.add_child(col)
	var kicker := _label(28, MUTED, 0)
	kicker.text = "ANTRENMAN BİTTİ"
	kicker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(kicker)
	var title := _label(48, GOOD if success >= 0.5 else TEXT, 0)
	title.text = "%s +%.1f" % [Life.ATTR_NAMES[attr], gain]
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(title)
	var text := _label(30, TEXT, 0)
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.custom_minimum_size.x = 520
	text.text = "Başarı: %d/%d\n%s: %d → %d\n\n%s" % [score, total, Life.ATTR_NAMES[attr], roundi(before), roundi(before + gain),
		"Hoca seni izledi, memnun kaldı." if success >= 0.6 else "Daha çok çalışman lazım."]
	col.add_child(text)
	var back := _button("Kariyere dön", ACCENT, 40, 100)
	back.pressed.connect(func() -> void:
		Career.log_line("Ekstra %s antrenmanı: %d/%d başarı, %s +%.1f." % [Life.ATTR_NAMES[attr].to_lower(), score, total, Life.ATTR_NAMES[attr], gain])
		Career.training = {}
		get_tree().change_scene_to_file(CAREER_SCENE))
	col.add_child(back)


# ================================================================== Yardımcılar

func _label(size: int, color: Color, outline: int) -> Label:
	var label := Label.new()
	var settings := LabelSettings.new()
	settings.font_size = size
	settings.font_color = color
	settings.outline_size = outline
	settings.outline_color = Color(0, 0, 0, 0.7)
	label.label_settings = settings
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _panel_style(color: Color, radius: int, margin: float) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(margin)
	return sb


func _button(text: String, color: Color, font_size: int, height: float) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, height)
	b.add_theme_font_size_override("font_size", font_size)
	b.add_theme_stylebox_override("normal", _panel_style(color, 22, 12))
	b.add_theme_stylebox_override("hover", _panel_style(color.lightened(0.08), 22, 12))
	b.add_theme_stylebox_override("pressed", _panel_style(color.darkened(0.12), 22, 12))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	for c: String in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(c, Color.WHITE)
	return b


func _safe_top() -> float:
	if not OS.has_feature("mobile"):
		return 0.0
	var win := DisplayServer.window_get_size()
	if win.y <= 0:
		return 0.0
	return maxf(0.0, float(DisplayServer.get_display_safe_area().position.y)) * get_viewport().get_visible_rect().size.y / float(win.y)
