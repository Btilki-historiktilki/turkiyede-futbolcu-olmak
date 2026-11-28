class_name ShotScene
extends Node2D
## Dikey mobil futbol şut oyunu: gerçekçi kale, kaleci ve 10 şutluk tur.
## Fare ve dokunmatik aynı şut mantığına gider (bkz. _unhandled_input); gerçek fare
## ve gerçek dokunma ayrı ayrı dinlenir, Godot'un öykünülmüş olayları yok sayılır.
##
## Derinlik: top zeminde (ball_pos) ilerler, ayrıca bir yüksekliği (ball_z) vardır.
## Ekrandaki konumu = zemin konumu - yükseklik * derinlik ölçeği.

enum State { READY, AIMING, MOVING, RESULT, GAME_OVER }
enum Outcome { NONE, GOAL, SAVE, OUT }

## Maç anı modunda tek şut bitince (sonuç yazısı gösterildikten sonra) yayılır.
signal moment_finished(result: Outcome)

const TOTAL_SHOTS := 10

## true: sahne bir maçın içinde tek şutluk "an" olarak kullanılır (bkz. start_moment).
## false: tek başına çalışan 10 şutluk antrenman turu.
var moment_mode := false
var _moment_spot := Vector2.INF
var _moment_title := ""

# --- Şut (birim = 720 genişlikli taban çözünürlük pikseli) ---
const MIN_DRAG := 40.0          # Bundan kısa çekiş şut sayılmaz
const MAX_DRAG := 260.0         # Bundan uzun çekiş gücü artırmaz
const MIN_SPEED := 900.0        # px/sn
const MAX_SPEED := 2400.0       # px/sn (maksimum şut gücü)
const AIM_LINE_MIN := 30.0
const AIM_LINE_MAX := 130.0
const GRAB_RADIUS_FACTOR := 2.0
const MOUSE_POINTER := 1000      # fare için parmak numarası (dokunma 0, 1, 2…)

# --- Top fiziği ---
const GRAVITY := 600.0
const LOFT_MIN := 0.12          # kale çizgisindeki yükseklik / üst direk (zayıf şut)
const LOFT_MAX := 0.62          # en güçlü şut; top her zaman üst direğin altında kalır
const BOUNCE := 0.45
const ROLL_FRICTION := 0.4      # yerde yuvarlanırken saniyede kalan hız oranı
const POST_RESTITUTION := 0.6
const STOP_SPEED := 15.0
const MAX_FLIGHT_TIME := 5.0    # güvenlik: tur asla takılmasın
const SUBSTEP := 6.0            # hızlı şutlarda çarpışmayı kaçırmamak için alt adım (px)
const FAR_SCALE := 0.72         # kale çizgisindeki perspektif ölçeği
const KEEPER_DEPTH := 16.0      # topun kaleciyle aynı derinlikte sayıldığı bant

# --- Top başlangıç noktaları ---
# Her turda 10 bölge (5 yatay × yakın/uzak) karıştırılıp birer kez kullanılır,
# her bölgenin içinde de rastgele kaydırılır: iki şut aynı yerden atılmaz.
const SPOT_COLUMNS := [-1.0, -0.5, 0.0, 0.5, 1.0]
const SPOT_SIDE_RANGE := 0.30   # orta çizgiden en fazla birim genişliğin bu kadarı
const SPOT_NEAR := Vector2(0.45, 0.62)  # kale çizgisine uzaklık / saha ölçüsü
const SPOT_FAR := Vector2(0.78, 1.0)

# --- Kale oranları ---
const GOAL_WIDTH_RATIO := 0.46
const POST_HEIGHT_RATIO := 0.33   # gerçek kale: 2,44 / 7,32
const NET_DEPTH_RATIO := 0.10
const NET_INSET_RATIO := 0.03
const NET_BACK_HEIGHT := 0.85

# --- Sonuç / arayüz ---
const RESULT_DURATION := 1.4
const NET_SHAKE_DECAY := 1.8
const HUD_HEIGHT := 92.0

# --- Renkler ---
const GRASS_A := Color("2e8b3e")
const GRASS_B := Color("33994a")
const BEHIND_GOAL := Color("1f5f2a")
const GOAL_GROUND := Color("287a36")
const LINE := Color(1, 1, 1, 0.85)
const NET_FILL := Color(1, 1, 1, 0.06)
const NET_LINE := Color(1, 1, 1, 0.42)
const NET_BAR := Color(0.78, 0.8, 0.84)
const POST_WHITE := Color(0.98, 0.98, 1.0)
const POST_SHADE := Color(0.78, 0.8, 0.86)
const POST_OUTLINE := Color(0, 0, 0, 0.45)
const SHADOW := Color(0, 0, 0, 0.22)
const BALL_DARK := Color("222222")
const GOAL_COLOR := Color("ffe14d")
const SAVE_COLOR := Color("5ad1ff")
const OUT_COLOR := Color("ff5a4d")

@onready var back_layer: PaintLayer = $BackLayer
@onready var frame_layer: PaintLayer = $FrameLayer
@onready var mid_layer: PaintLayer = $MidLayer
@onready var keeper: Goalkeeper = $Goalkeeper
@onready var front_layer: PaintLayer = $FrontLayer
@onready var ui: CanvasLayer = $UI
@onready var sfx: Sfx = $Sfx

# --- Yerleşim ---
var screen := Vector2.ZERO
var unit := 720.0
var field_ref_y := 0.0   # saha çizgileri ve perspektif için sabit referans (eski top noktası)
var hud_top := 0.0
var ball_r0 := 23.0
var line_width := 4.0
var ball_start := Vector2.ZERO
var goal_line_y := 0.0
var goal_left := 0.0    # sol direğin iç kenarı
var goal_right := 0.0   # sağ direğin iç kenarı
var post_r := 7.0
var post_h := 110.0
var back_dy := 30.0
var back_inset := 10.0
var back_h := 90.0
var keeper_y := 0.0
# Kale köşe noktaları: f = ön (direk), b = arka; l/r = sol/sağ; _b = zemin, _t = üst
var fl_b := Vector2.ZERO
var fr_b := Vector2.ZERO
var fl_t := Vector2.ZERO
var fr_t := Vector2.ZERO
var bl_b := Vector2.ZERO
var br_b := Vector2.ZERO
var bl_t := Vector2.ZERO
var br_t := Vector2.ZERO

# --- Oyun durumu ---
var state := State.READY
var outcome := Outcome.NONE
var shots_taken := 0
var goals := 0
var result_timer := 0.0
var touch_index := -1
var drag_start := Vector2.ZERO
var drag_current := Vector2.ZERO

# --- Top ---
var ball_pos := Vector2.ZERO   # zemindeki konum
var ball_vel := Vector2.ZERO
var ball_z := 0.0
var ball_vz := 0.0
var ball_spin := 0.0
var flight_time := 0.0
var in_net := false
var ball_caught := false

# --- Başlangıç noktası ---
var rng := RandomNumberGenerator.new()
var spot_bag: Array[Vector2] = []
var spot := Vector2(0.0, 1.0)   # bkz. _spot_to_pos

# --- File titremesi ---
var net_shake := 0.0
var net_hit_x := 0.0
var net_time := 0.0

# --- Arayüz düğümleri ---
var hud_bar: ColorRect
var shots_label: Label
var goals_label: Label
var result_label: Label
var overlay: ColorRect
var summary_label: Label
var replay_button: Button
var sound_button: Button


func _ready() -> void:
	back_layer.painter = _paint_back
	frame_layer.painter = _paint_frame
	mid_layer.painter = _paint_mid
	front_layer.painter = _paint_front
	_build_ui()
	get_viewport().size_changed.connect(_update_layout)
	_update_layout()
	_prepare_next_shot(true)
	_update_hud()
	keeper.landed.connect(func() -> void: sfx.play("thud", -6.0))
	sfx.enabled_changed.connect(func(_on: bool) -> void: sound_button.queue_redraw())
	if not moment_mode:
		sfx.play("whistle_start", -4.0)


# ================================================================== Maç anı

## Sahneyi gösterir/gizler. Gizliyken çizim, fizik ve girdi durur; sesler çalmaya devam eder.
func set_active(on: bool) -> void:
	visible = on
	ui.visible = on
	process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED
	sfx.process_mode = Node.PROCESS_MODE_ALWAYS


## Tek şutluk bir an başlatır. spot: bkz. _spot_to_pos; title üst çubukta görünür.
func start_moment(spot_hint: Vector2, title: String) -> void:
	moment_mode = true
	_moment_spot = spot_hint
	_moment_title = title
	shots_taken = 0
	goals = 0
	net_shake = 0.0
	overlay.visible = false
	set_active(true)
	_prepare_next_shot(true)
	_update_hud()


# ================================================================== Yerleşim

func _update_layout() -> void:
	screen = get_viewport_rect().size
	var w := screen.x
	var h := screen.y
	unit = minf(w, h * 9.0 / 16.0)
	hud_top = _safe_top_inset()
	ball_r0 = clampf(unit * 0.032, 12.0, 36.0)
	line_width = maxf(3.0, unit * 0.005)

	var gw := unit * GOAL_WIDTH_RATIO
	post_r = maxf(5.0, gw * 0.022)
	post_h = gw * POST_HEIGHT_RATIO
	back_dy = gw * NET_DEPTH_RATIO
	back_inset = gw * NET_INSET_RATIO
	back_h = post_h * NET_BACK_HEIGHT
	goal_line_y = maxf(h * 0.2, hud_top + HUD_HEIGHT + back_dy + back_h + 30.0)
	goal_left = (w - gw) * 0.5
	goal_right = goal_left + gw
	keeper_y = goal_line_y + post_r + 8.0
	field_ref_y = h * 0.78
	ball_start = _spot_to_pos(spot)

	fl_b = Vector2(goal_left - post_r, goal_line_y)
	fr_b = Vector2(goal_right + post_r, goal_line_y)
	fl_t = fl_b - Vector2(0, post_h)
	fr_t = fr_b - Vector2(0, post_h)
	bl_b = Vector2(goal_left + back_inset, goal_line_y - back_dy)
	br_b = Vector2(goal_right - back_inset, goal_line_y - back_dy)
	bl_t = bl_b - Vector2(0, back_h)
	br_t = br_b - Vector2(0, back_h)

	keeper.setup(keeper_y, goal_left + 14.0, goal_right - 14.0)
	if state == State.READY or state == State.AIMING:
		ball_pos = ball_start
		keeper.set_home(_keeper_home_x())
		keeper.reset_keeper()
	_layout_ui()
	_redraw_all()


func _safe_top_inset() -> float:
	# Çentikli telefonlarda sayaç kameranın altına girmesin.
	if not OS.has_feature("mobile"):
		return 0.0
	var win := DisplayServer.window_get_size()
	if win.y <= 0:
		return 0.0
	var safe := DisplayServer.get_display_safe_area()
	return maxf(0.0, float(safe.position.y)) * screen.y / float(win.y)


## Topun yeni başlangıç noktası: torbadan sıradaki bölge + bölge içinde rastgele kayma.
func _next_spot() -> Vector2:
	if moment_mode and _moment_spot.is_finite():
		return _moment_spot
	if spot_bag.is_empty():
		for column: float in SPOT_COLUMNS:
			spot_bag.append(Vector2(column, 0.0))
			spot_bag.append(Vector2(column, 1.0))
		# Fisher–Yates (kendi rng'miz ile, testte tohumlanabilsin)
		for i in range(spot_bag.size() - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var tmp := spot_bag[i]
			spot_bag[i] = spot_bag[j]
			spot_bag[j] = tmp
	var zone: Vector2 = spot_bag.pop_back()
	var band := SPOT_FAR if zone.y > 0.5 else SPOT_NEAR
	return Vector2(clampf(zone.x + rng.randf_range(-0.18, 0.18), -1.1, 1.1), rng.randf_range(band.x, band.y))


## spot.x: -1 sol … 1 sağ, spot.y: kale çizgisine uzaklığın saha ölçüsüne oranı.
func _spot_to_pos(s: Vector2) -> Vector2:
	var margin := ball_r0 * 3.0
	var x := clampf(screen.x * 0.5 + s.x * unit * SPOT_SIDE_RANGE, margin, screen.x - margin)
	return Vector2(x, goal_line_y + (field_ref_y - goal_line_y) * s.y)


## Kaleci, topla iki direk arasındaki açının ortasında durur (açıyı kapatır).
func _keeper_home_x() -> float:
	var to_left := (Vector2(goal_left, goal_line_y) - ball_start).normalized()
	var to_right := (Vector2(goal_right, goal_line_y) - ball_start).normalized()
	var bisector := (to_left + to_right).normalized()
	if bisector.y > -0.01:
		return (goal_left + goal_right) * 0.5
	var t := (keeper_y - ball_start.y) / bisector.y
	return ball_start.x + bisector.x * t


func _depth_scale(y: float) -> float:
	var t := (field_ref_y - y) / maxf(1.0, field_ref_y - goal_line_y)
	return lerpf(1.0, FAR_SCALE, clampf(t, 0.0, 1.15))


func _bar_height_world() -> float:
	return post_h / FAR_SCALE


func _ball_radius() -> float:
	return ball_r0 * _depth_scale(ball_pos.y)


func _ball_screen() -> Vector2:
	return ball_pos - Vector2(0, ball_z * _depth_scale(ball_pos.y))


# ================================================================== Arayüz

func _make_label(size: int, color: Color, outline: int) -> Label:
	var label := Label.new()
	var settings := LabelSettings.new()
	settings.font_size = size
	settings.font_color = color
	settings.outline_size = outline
	settings.outline_color = Color(0, 0, 0, 0.75)
	label.label_settings = settings
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return label


func _build_ui() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(root)

	hud_bar = ColorRect.new()
	hud_bar.color = Color(0, 0, 0, 0.38)
	hud_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_bar.anchor_right = 1.0
	root.add_child(hud_bar)

	shots_label = _make_label(44, Color.WHITE, 8)
	root.add_child(shots_label)
	goals_label = _make_label(44, GOAL_COLOR, 8)
	goals_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	goals_label.anchor_left = 1.0
	goals_label.anchor_right = 1.0
	root.add_child(goals_label)

	# Ses aç/kapa: üst çubuğun ortasında, çizimle yapılmış hoparlör simgesi
	sound_button = Button.new()
	sound_button.flat = true
	sound_button.focus_mode = Control.FOCUS_NONE
	sound_button.tooltip_text = "Ses aç/kapat"
	sound_button.anchor_left = 0.5
	sound_button.anchor_right = 0.5
	sound_button.pressed.connect(func() -> void: sfx.set_enabled(not sfx.enabled))
	sound_button.draw.connect(_draw_sound_icon)
	root.add_child(sound_button)

	result_label = _make_label(104, Color.WHITE, 20)
	result_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	result_label.anchor_right = 1.0
	result_label.anchor_top = 0.47
	result_label.anchor_bottom = 0.47
	result_label.offset_top = -90.0
	result_label.offset_bottom = 90.0
	result_label.visible = false
	root.add_child(result_label)

	# Tur sonu ekranı
	overlay = ColorRect.new()
	overlay.color = Color(0, 0, 0, 0.6)
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.visible = false
	root.add_child(overlay)

	var panel := PanelContainer.new()
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.07, 0.16, 0.1, 0.96)
	panel_style.border_color = Color(1, 1, 1, 0.25)
	panel_style.set_border_width_all(3)
	panel_style.set_corner_radius_all(28)
	panel_style.set_content_margin_all(48.0)
	panel.add_theme_stylebox_override("panel", panel_style)
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 0.5
	panel.anchor_bottom = 0.5
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	overlay.add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 36)
	panel.add_child(box)

	var title := _make_label(40, Color(1, 1, 1, 0.75), 0)
	title.text = "TUR BİTTİ"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)

	summary_label = _make_label(68, GOAL_COLOR, 10)
	summary_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(summary_label)

	replay_button = Button.new()
	replay_button.text = "Tekrar Oyna"
	replay_button.custom_minimum_size = Vector2(400, 116)
	replay_button.add_theme_font_size_override("font_size", 50)
	for style_name: String in ["normal", "hover", "pressed"]:
		var sb := StyleBoxFlat.new()
		sb.set_corner_radius_all(22)
		match style_name:
			"normal": sb.bg_color = Color("2fb350")
			"hover": sb.bg_color = Color("3cc75f")
			_: sb.bg_color = Color("238a3c")
		replay_button.add_theme_stylebox_override(style_name, sb)
	replay_button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	for color_name: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		replay_button.add_theme_color_override(color_name, Color.WHITE)
	replay_button.pressed.connect(_on_replay_pressed)
	box.add_child(replay_button)


func _layout_ui() -> void:
	if hud_bar == null:
		return
	hud_bar.offset_bottom = hud_top + HUD_HEIGHT
	shots_label.offset_left = 28.0
	shots_label.offset_right = 380.0
	shots_label.offset_top = hud_top
	shots_label.offset_bottom = hud_top + HUD_HEIGHT
	goals_label.offset_left = -380.0
	goals_label.offset_right = -28.0
	goals_label.offset_top = hud_top
	goals_label.offset_bottom = hud_top + HUD_HEIGHT
	sound_button.offset_left = -42.0
	sound_button.offset_right = 42.0
	sound_button.offset_top = hud_top + 4.0
	sound_button.offset_bottom = hud_top + HUD_HEIGHT - 4.0


func _draw_sound_icon() -> void:
	var b := sound_button
	var c := b.size * 0.5
	var col := Color(1, 1, 1, 0.95) if sfx.enabled else Color(1, 1, 1, 0.55)
	var s := minf(b.size.x, b.size.y) / 84.0
	# Hoparlör gövdesi ve hunisi
	var body := PackedVector2Array([
		c + Vector2(-22, -8) * s, c + Vector2(-12, -8) * s, c + Vector2(0, -20) * s,
		c + Vector2(0, 20) * s, c + Vector2(-12, 8) * s, c + Vector2(-22, 8) * s])
	b.draw_colored_polygon(body, col)
	if sfx.enabled:
		# Ses dalgaları
		b.draw_arc(c + Vector2(2, 0) * s, 10.0 * s, -PI / 4.0, PI / 4.0, 12, col, 3.5 * s, true)
		b.draw_arc(c + Vector2(2, 0) * s, 19.0 * s, -PI / 4.0, PI / 4.0, 16, col, 3.5 * s, true)
	else:
		# Kapalı: çarpı işareti
		b.draw_line(c + Vector2(8, -9) * s, c + Vector2(24, 7) * s, OUT_COLOR, 4.0 * s, true)
		b.draw_line(c + Vector2(8, 7) * s, c + Vector2(24, -9) * s, OUT_COLOR, 4.0 * s, true)


func _update_hud() -> void:
	goals_label.visible = not moment_mode
	if moment_mode:
		shots_label.text = _moment_title
		return
	shots_label.text = "Şut: %d/%d" % [shots_taken, TOTAL_SHOTS]
	goals_label.text = "Gol: %d" % goals


func _show_result(text: String, color: Color) -> void:
	result_label.text = text
	result_label.label_settings.font_color = color
	result_label.visible = true


# ================================================================== Tur akışı

## Topu yeni bir noktaya koyar; kaleci (snap değilse) yerden kalkıp yeni açıya yürür.
func _prepare_next_shot(snap_keeper := false) -> void:
	state = State.READY
	outcome = Outcome.NONE
	touch_index = -1
	in_net = false
	ball_caught = false
	spot = _next_spot()
	ball_start = _spot_to_pos(spot)
	ball_pos = ball_start
	ball_vel = Vector2.ZERO
	ball_z = 0.0
	ball_vz = 0.0
	flight_time = 0.0
	result_label.visible = false
	keeper.holding = false
	keeper.set_home(_keeper_home_x())
	if snap_keeper:
		keeper.reset_keeper()
	else:
		keeper.start_recover()
	_redraw_all()


func _finish(result: Outcome) -> void:
	# Sonuç her şutta yalnızca bir kez belirlenir.
	if outcome != Outcome.NONE:
		return
	outcome = result
	state = State.RESULT
	result_timer = RESULT_DURATION
	match result:
		Outcome.GOAL:
			goals += 1
			_show_result("GOL!", GOAL_COLOR)
			sfx.play("cheer", 0.0, 1.0, 0.02)
		Outcome.SAVE:
			_show_result("KURTARIŞ!", SAVE_COLOR)
			sfx.play("groan", -4.0, 1.05)
		_:
			_show_result("DIŞARI!", OUT_COLOR)
			sfx.play("groan", -1.0)
	_update_hud()


func _show_game_over() -> void:
	state = State.GAME_OVER
	result_label.visible = false
	summary_label.text = "%d şutta %d gol" % [TOTAL_SHOTS, goals]
	overlay.visible = true
	keeper.start_recover()
	sfx.play("whistle_end", -3.0, 1.0, 0.0)


func _on_replay_pressed() -> void:
	shots_taken = 0
	goals = 0
	overlay.visible = false
	net_shake = 0.0
	spot_bag.clear()  # yeni tur, yeni karışık sıra
	_prepare_next_shot(true)
	_update_hud()
	sfx.play("whistle_start", -4.0)


# ================================================================== Girdi

## Fare ve dokunma aynı şut mantığına gider. Godot'un birini ötekine çevirdiği
## (öykünülmüş, device == DEVICE_ID_EMULATION) olaylar yok sayılır; böylece hem
## dokunmatik ekranlı bilgisayarda fareyle hem telefonda parmakla, çift sayım
## olmadan çalışır. (Web'de tarayıcı dokunmatik görünürse Godot fareyi dokunmaya
## çevirmeyebilir; bu yüzden fare ayrıca dinlenir.)
func _unhandled_input(event: InputEvent) -> void:
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if event is InputEventScreenTouch:
		var touch := make_input_local(event) as InputEventScreenTouch
		_pointer_button(touch.index, touch.pressed, touch.canceled, touch.position)
	elif event is InputEventScreenDrag:
		var drag := make_input_local(event) as InputEventScreenDrag
		_pointer_move(drag.index, drag.position)
	elif event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var click := make_input_local(event) as InputEventMouseButton
		_pointer_button(MOUSE_POINTER, click.pressed, click.canceled, click.position)
	elif event is InputEventMouseMotion:
		var motion := make_input_local(event) as InputEventMouseMotion
		_pointer_move(MOUSE_POINTER, motion.position)


func _pointer_button(index: int, pressed: bool, canceled: bool, pos: Vector2) -> void:
	if pressed:
		_on_press(index, pos)
	elif index == touch_index:
		if canceled:
			_cancel_aim()
		else:
			drag_current = pos
			_on_release()


func _pointer_move(index: int, pos: Vector2) -> void:
	if state == State.AIMING and index == touch_index:
		drag_current = pos


func _notification(what: int) -> void:
	# Uygulama arka plana giderse yarım kalan nişan iptal edilir (şut sayılmaz).
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and state == State.AIMING:
		_cancel_aim()


func _on_press(index: int, pos: Vector2) -> void:
	# Top hareket ederken, sonuç gösterilirken veya tur bittiğinde şut başlatılamaz.
	if state != State.READY or touch_index != -1:
		return
	# Kaleci yerden kalkarken şut başlatılmaz (kalkış yarım saniyeden kısa sürer).
	if not keeper.is_ready_for_shot():
		return
	if pos.distance_to(ball_pos) > ball_r0 * GRAB_RADIUS_FACTOR:
		return
	touch_index = index
	drag_start = pos
	drag_current = pos
	state = State.AIMING


func _on_release() -> void:
	touch_index = -1
	var pull := drag_current - drag_start
	var dist := pull.length()
	if dist < MIN_DRAG:
		state = State.READY  # Yetersiz çekiş: şut yok, sayaç artmaz.
		return
	var power := _power(dist)
	ball_vel = -pull.normalized() * lerpf(MIN_SPEED, MAX_SPEED, power)  # Sürüklemenin tersi
	ball_z = 0.0
	if ball_vel.y < -1.0:
		# Güçlü şut kale çizgisine daha yüksekte ulaşır (her zaman üst direğin altında).
		var t := minf((ball_pos.y - goal_line_y) / -ball_vel.y, 1.2)
		var loft := lerpf(LOFT_MIN, LOFT_MAX, power) * _bar_height_world()
		ball_vz = loft / t + 0.5 * GRAVITY * t
	else:
		ball_vz = 150.0
	flight_time = 0.0
	shots_taken += 1
	_update_hud()
	state = State.MOVING
	keeper.start_reaction()
	# Güçlü şut daha yüksek ve biraz daha tiz duyulur.
	sfx.play("kick", lerpf(-9.0, 0.0, power), lerpf(0.9, 1.12, power))


func _cancel_aim() -> void:
	touch_index = -1
	if state == State.AIMING:
		state = State.READY


func _power(dist: float) -> float:
	return clampf((dist - MIN_DRAG) / (MAX_DRAG - MIN_DRAG), 0.0, 1.0)


# ================================================================== Fizik

func _process(delta: float) -> void:
	sfx.set_tension(state == State.AIMING)  # nişan alırken tribün gerilir
	net_time += delta
	net_shake = maxf(0.0, net_shake - delta * NET_SHAKE_DECAY)
	keeper.update_keeper(delta, _predict_at(keeper_y), state == State.AIMING)
	if state == State.MOVING or state == State.RESULT:
		_step_ball(delta)
		if state == State.MOVING:
			flight_time += delta
			_check_stuck()
	if state == State.RESULT:
		result_timer -= delta
		# Kaleci sonuç mesajının sonuna doğru ayağa kalkar; sıradaki şuta bekletmez.
		if result_timer <= keeper.recover_duration * 0.8:
			keeper.start_recover()
		if result_timer <= 0.0:
			if moment_mode:
				state = State.GAME_OVER
				result_label.visible = false
				moment_finished.emit(outcome)
			elif shots_taken >= TOTAL_SHOTS:
				_show_game_over()
			else:
				_prepare_next_shot()
	_redraw_all()


## Kaleci için tahmin: (varış x'i, varıştaki ekran yüksekliği, varış süresi, geçerli mi).
func _predict_at(y: float) -> Vector4:
	if ball_caught or ball_vel.y > -1.0 or ball_pos.y <= y:
		return Vector4(ball_pos.x, 0.0, 0.0, 0.0)
	var t := (y - ball_pos.y) / ball_vel.y
	var x := ball_pos.x + ball_vel.x * t
	var z := maxf(0.0, ball_z + ball_vz * t - 0.5 * GRAVITY * t * t)
	return Vector4(x, z * _depth_scale(y), t, 1.0)


func _step_ball(delta: float) -> void:
	if ball_caught:
		_stick_to_keeper()
		return
	var travel := ball_vel.length() * delta + absf(ball_vz) * delta
	var steps := clampi(int(ceil(travel / SUBSTEP)), 1, 60)
	var h := delta / steps
	for i in steps:
		var prev := ball_pos
		ball_pos += ball_vel * h
		if ball_z > 0.0 or ball_vz != 0.0:
			ball_vz -= GRAVITY * h
			ball_z += ball_vz * h
			if ball_z <= 0.0:
				ball_z = 0.0
				ball_vz = -ball_vz * BOUNCE if ball_vz < -80.0 else 0.0
		else:
			ball_vel *= pow(ROLL_FRICTION, h)
		_collide_posts()
		if in_net:
			_constrain_in_net()
		if outcome != Outcome.NONE:
			continue
		var part := -1
		if absf(ball_pos.y - keeper_y) <= KEEPER_DEPTH:
			part = keeper.hit_part(_ball_screen(), _ball_radius())
		if part >= 0:
			if _can_catch(part):
				ball_caught = true
				keeper.hold_ball()
				ball_vel = Vector2.ZERO
				ball_vz = 0.0
				sfx.play("catch")
				_finish(Outcome.SAVE)
				_stick_to_keeper()
				return
			sfx.play("glove", lerpf(-6.0, 0.0, clampf(ball_vel.length() / MAX_SPEED, 0.0, 1.0)))
			_deflect_off_keeper()
			_finish(Outcome.SAVE)
		elif prev.y > goal_line_y and ball_pos.y <= goal_line_y:
			var t := (goal_line_y - prev.y) / (ball_pos.y - prev.y)
			var cross_x := lerpf(prev.x, ball_pos.x, t)
			if cross_x > goal_left and cross_x < goal_right:
				in_net = true
				_finish(Outcome.GOAL)
			else:
				_finish(Outcome.OUT)
	ball_spin += ball_vel.length() * delta / ball_r0 * 0.5


func _collide_posts() -> void:
	# Direkler zeminde birer daire: çarpan top seker; sonra içeri girerse gol sayılır.
	var r := _ball_radius()
	for px: float in [fl_b.x, fr_b.x]:
		var c := Vector2(px, goal_line_y)
		var d := ball_pos - c
		var min_d := r + post_r
		if d.length_squared() < min_d * min_d and d.length_squared() > 0.0001:
			var n := d.normalized()
			ball_pos = c + n * min_d
			var vn := ball_vel.dot(n)
			if vn < 0.0:
				ball_vel -= (1.0 + POST_RESTITUTION) * vn * n
				if -vn > 60.0:
					sfx.play("post", lerpf(-12.0, 0.0, clampf(-vn / MAX_SPEED, 0.0, 1.0)))


func _constrain_in_net() -> void:
	var r := _ball_radius()
	var back := goal_line_y - back_dy + r * 0.6
	if ball_pos.y < back:
		ball_pos.y = back
		if ball_vel.y < 0.0:
			_hit_net(ball_pos.x)
			ball_vel.y = -ball_vel.y * 0.1
			ball_vel.x *= 0.5
	var depth_t := clampf((goal_line_y - ball_pos.y) / back_dy, 0.0, 1.0)
	var lo := goal_left + back_inset * depth_t + r * 0.8
	var hi := goal_right - back_inset * depth_t - r * 0.8
	if ball_pos.x < lo:
		ball_pos.x = lo
		ball_vel.x = absf(ball_vel.x) * 0.2
		_hit_net(ball_pos.x)
	elif ball_pos.x > hi:
		ball_pos.x = hi
		ball_vel.x = -absf(ball_vel.x) * 0.2
		_hit_net(ball_pos.x)
	if ball_pos.y > goal_line_y - r * 0.2:
		ball_pos.y = goal_line_y - r * 0.2
		ball_vel.y = minf(ball_vel.y, 0.0)
	var roof := _bar_height_world() * 0.85 - r
	if ball_z > roof:
		ball_z = roof
		ball_vz = minf(ball_vz, 0.0)


func _hit_net(x: float) -> void:
	if net_shake < 0.5:
		net_hit_x = x
		net_time = 0.0
		sfx.play("net", -13.0)  # kısık: gol bağırışını örtmesin; yalnızca yeni çarpmada
	net_shake = 1.0


## Yavaş ve gövdeye/kollara/eldivene gelen top tutulur; uzanışta yalnızca eldivenle
## ve daha yavaş toplar tutulabilir. Bacaklara, kafaya veya hızlı gelen top çelinir.
func _can_catch(part: int) -> bool:
	var speed := ball_vel.length()
	if keeper.is_diving():
		return (part == Goalkeeper.Part.GLOVE_L or part == Goalkeeper.Part.GLOVE_R) and speed < keeper.catch_speed * 0.7
	return part >= Goalkeeper.Part.TORSO and part <= Goalkeeper.Part.GLOVE_R and speed < keeper.catch_speed


## Tutulan top kalecinin ellerinde durur (ekranda eldivenlerin önünde çizilir).
func _stick_to_keeper() -> void:
	var hands := keeper.hands_global()
	ball_pos = Vector2(hands.x, keeper_y + 0.5)
	ball_z = maxf(0.0, (ball_pos.y - hands.y) / _depth_scale(ball_pos.y))
	ball_vel = Vector2.ZERO
	ball_vz = 0.0


func _deflect_off_keeper() -> void:
	var side := signf(ball_pos.x - keeper.position.x)
	if side == 0.0:
		side = 1.0
	var speed := ball_vel.length()
	ball_vel = Vector2(side * speed * 0.18, absf(ball_vel.y) * 0.28 + 80.0)
	ball_vz = maxf(ball_vz * 0.3, 0.0) + 160.0


func _check_stuck() -> void:
	if outcome != Outcome.NONE:
		return
	var sp := _ball_screen()
	var r := _ball_radius()
	var off := sp.x < -r or sp.x > screen.x + r or sp.y > screen.y + r or sp.y < -r
	var stopped := ball_z <= 0.0 and ball_vz == 0.0 and ball_vel.length() < STOP_SPEED
	if off or stopped or flight_time > MAX_FLIGHT_TIME:
		_finish(Outcome.OUT)


# ================================================================== Çizim

func _redraw_all() -> void:
	back_layer.queue_redraw()
	frame_layer.queue_redraw()
	mid_layer.queue_redraw()
	front_layer.queue_redraw()


## 0 = kale çizgisinin arkası / file içi, 1 = çizgi ile kaleci arası, 2 = kalecinin önü
func _ball_depth_layer() -> int:
	if in_net or ball_pos.y < goal_line_y:
		return 0
	if ball_pos.y < keeper_y:
		return 1
	return 2


func _paint_back(ci: CanvasItem) -> void:
	_draw_pitch(ci)
	_draw_goal_shadow(ci)
	# Kale içi zemin
	ci.draw_colored_polygon(PackedVector2Array([Vector2(goal_left, goal_line_y), Vector2(goal_right, goal_line_y), br_b, bl_b]), GOAL_GROUND)
	ci.draw_line(Vector2(goal_left, goal_line_y), Vector2(goal_right, goal_line_y), LINE, line_width)
	# Arka file (titreyen yüzey), top, yan file ve tavan
	_draw_net(ci, bl_b, br_b, bl_t, br_t, 16, 7, true)
	if _ball_depth_layer() == 0:
		_draw_ball(ci)
	_draw_net(ci, fl_b, bl_b, fl_t, bl_t, 3, 7, false)
	_draw_net(ci, fr_b, br_b, fr_t, br_t, 3, 7, false)
	_draw_net(ci, fl_t, fr_t, bl_t, br_t, 16, 2, false)
	# Arka taşıyıcı borular ve yan bağlantılar (derinlik)
	var bar_w := maxf(2.0, post_r * 0.45)
	ci.draw_line(bl_b, br_b, NET_BAR, bar_w)
	ci.draw_line(bl_b, bl_t, NET_BAR, bar_w)
	ci.draw_line(br_b, br_t, NET_BAR, bar_w)
	ci.draw_line(bl_t, br_t, NET_BAR, bar_w)
	ci.draw_line(fl_t, bl_t, NET_BAR, bar_w)
	ci.draw_line(fr_t, br_t, NET_BAR, bar_w)
	ci.draw_line(fl_b, bl_b, NET_BAR, bar_w)
	ci.draw_line(fr_b, br_b, NET_BAR, bar_w)


func _paint_frame(ci: CanvasItem) -> void:
	# Direkler ve üst direk: koyu dış hat + beyaz gövde + sağda gölge şeridi
	var pw := post_r * 2.0
	for pair: Array in [[fl_b, fl_t], [fr_b, fr_t]]:
		var b: Vector2 = pair[0]
		var t: Vector2 = pair[1]
		ci.draw_line(b, t, POST_OUTLINE, pw + 4.0)
	ci.draw_line(fl_t, fr_t, POST_OUTLINE, pw + 4.0)
	ci.draw_circle(fl_t, post_r + 2.0, POST_OUTLINE)
	ci.draw_circle(fr_t, post_r + 2.0, POST_OUTLINE)
	for pair: Array in [[fl_b, fl_t], [fr_b, fr_t]]:
		var b: Vector2 = pair[0]
		var t: Vector2 = pair[1]
		ci.draw_line(b, t, POST_WHITE, pw)
		ci.draw_line(b + Vector2(post_r * 0.5, 0), t + Vector2(post_r * 0.5, 0), POST_SHADE, post_r * 0.6)
	ci.draw_line(fl_t, fr_t, POST_WHITE, pw)
	ci.draw_line(fl_t + Vector2(0, post_r * 0.5), fr_t + Vector2(0, post_r * 0.5), POST_SHADE, post_r * 0.6)
	ci.draw_circle(fl_t, post_r, POST_WHITE)
	ci.draw_circle(fr_t, post_r, POST_WHITE)
	# Direk dipleri
	ci.draw_circle(fl_b, post_r, POST_WHITE)
	ci.draw_circle(fr_b, post_r, POST_WHITE)


func _paint_mid(ci: CanvasItem) -> void:
	if _ball_depth_layer() == 1:
		_draw_ball(ci)


func _paint_front(ci: CanvasItem) -> void:
	if _ball_depth_layer() == 2:
		_draw_ball(ci)
	if state == State.AIMING:
		_draw_aim(ci)
	elif state == State.READY:
		var font := ThemeDB.fallback_font
		var hint_pos := Vector2(0, ball_start.y + ball_r0 * 3.5)
		ci.draw_string_outline(font, hint_pos, "Topu geriye çek ve bırak", HORIZONTAL_ALIGNMENT_CENTER, screen.x, 30, 6, Color(0, 0, 0, 0.4))
		ci.draw_string(font, hint_pos, "Topu geriye çek ve bırak", HORIZONTAL_ALIGNMENT_CENTER, screen.x, 30, Color(1, 1, 1, 0.85))


func _draw_pitch(ci: CanvasItem) -> void:
	var w := screen.x
	var h := screen.y
	var stripes := 10
	var stripe_h := h / stripes
	for i in stripes:
		ci.draw_rect(Rect2(0, i * stripe_h, w, stripe_h + 1), GRASS_A if i % 2 == 0 else GRASS_B)
	ci.draw_rect(Rect2(0, 0, w, goal_line_y), BEHIND_GOAL)
	ci.draw_line(Vector2(0, goal_line_y), Vector2(w, goal_line_y), LINE, line_width)

	var dist := field_ref_y - goal_line_y
	var cx := w * 0.5
	var gw := goal_right - goal_left
	# Ceza sahası
	var box_w := minf(w * 0.84, gw * 2.6)
	var box_d := dist * 0.5
	ci.draw_rect(Rect2(cx - box_w * 0.5, goal_line_y, box_w, box_d), LINE, false, line_width)
	# Kale alanı: direklerden eşit taşar, üst kenarı kale çizgisi
	var small_left := fl_b.x - gw * 0.28
	var small_right := fr_b.x + gw * 0.28
	var small_d := gw * 0.32
	ci.draw_rect(Rect2(small_left, goal_line_y, small_right - small_left, small_d), LINE, false, line_width)
	# Penaltı noktası ve yay
	var spot := Vector2(cx, goal_line_y + dist * 0.4)
	ci.draw_circle(spot, line_width * 1.3, LINE)
	var arc_r := dist * 0.22
	var gap := goal_line_y + box_d - spot.y
	if arc_r > gap:
		var a := acos(gap / arc_r)
		ci.draw_arc(spot, arc_r, PI * 0.5 - a, PI * 0.5 + a, 32, LINE, line_width)


func _draw_goal_shadow(ci: CanvasItem) -> void:
	# Işık arka-soldan: kalenin gölgesi sahaya, sağ-öne düşer.
	var o := Vector2(post_h * 0.32, post_h * 0.2)
	ci.draw_colored_polygon(PackedVector2Array([fl_b, fr_b, fr_b + o, fl_b + o]), Color(0, 0, 0, 0.07))
	ci.draw_line(fl_b, fl_b + o, SHADOW, post_r * 1.6)
	ci.draw_line(fr_b, fr_b + o, SHADOW, post_r * 1.6)
	ci.draw_line(fl_b + o, fr_b + o, SHADOW, post_r * 1.6)


func _net_point(p00: Vector2, p10: Vector2, p01: Vector2, p11: Vector2, u: float, v: float, shake: bool) -> Vector2:
	var p := p00.lerp(p10, u).lerp(p01.lerp(p11, u), v)
	if shake and net_shake > 0.0:
		var spread := (goal_right - goal_left) * 0.4
		var falloff := exp(-pow((p.x - net_hit_x) / spread, 2.0))
		var amp := 11.0 * net_shake * cos(net_time * 26.0) * falloff
		p += Vector2(0, -amp * sin(PI * u) * sin(PI * v))
	return p


## Yarı saydam kareli file: (p00, p10) alt kenar, (p01, p11) üst kenar.
func _draw_net(ci: CanvasItem, p00: Vector2, p10: Vector2, p01: Vector2, p11: Vector2, nu: int, nv: int, shake: bool) -> void:
	ci.draw_colored_polygon(PackedVector2Array([p00, p10, p11, p01]), NET_FILL)
	var seg := 10
	for i in range(1, nu):
		var u := float(i) / nu
		var pts := PackedVector2Array()
		for k in seg + 1:
			pts.append(_net_point(p00, p10, p01, p11, u, float(k) / seg, shake))
		ci.draw_polyline(pts, NET_LINE, 1.3, true)
	for j in range(1, nv):
		var v := float(j) / nv
		var pts := PackedVector2Array()
		for k in seg + 1:
			pts.append(_net_point(p00, p10, p01, p11, float(k) / seg, v, shake))
		ci.draw_polyline(pts, NET_LINE, 1.3, true)


func _draw_ball(ci: CanvasItem) -> void:
	var s := _depth_scale(ball_pos.y)
	var r := ball_r0 * s
	# Zemindeki gölge: top yükseldikçe küçülür ve soluklaşır
	var lift := clampf(ball_z / 200.0, 0.0, 0.7)
	ci.draw_set_transform(ball_pos + Vector2(2, 3) * s, 0.0, Vector2(r * (1.0 - lift * 0.4), r * 0.45 * (1.0 - lift * 0.4)))
	ci.draw_circle(Vector2.ZERO, 1.0, Color(0, 0, 0, 0.3 * (1.0 - lift)))
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	var c := _ball_screen()
	ci.draw_circle(c, r, Color.WHITE)
	var pent := PackedVector2Array()
	for k in 5:
		pent.append(c + Vector2.from_angle(ball_spin + k * TAU / 5.0 - PI * 0.5) * r * 0.36)
	ci.draw_colored_polygon(pent, BALL_DARK)
	for k in 5:
		ci.draw_circle(c + Vector2.from_angle(ball_spin + k * TAU / 5.0 + PI * 0.5) * r * 0.8, r * 0.17, BALL_DARK)
	ci.draw_arc(c, r, 0, TAU, 32, BALL_DARK, 2.0, true)


func _draw_aim(ci: CanvasItem) -> void:
	var pull := drag_current - drag_start
	var dist := pull.length()
	if dist < 1.0:
		return
	var dir := -pull / dist
	var from := ball_pos + dir * (ball_r0 + 6.0)
	if dist < MIN_DRAG:
		ci.draw_line(from, from + dir * AIM_LINE_MIN * 0.6, Color(1, 1, 1, 0.35), 4.0, true)
		return
	var p := _power(dist)
	var col := Color.WHITE.lerp(Color("ff4d3d"), p)
	var to := from + dir * lerpf(AIM_LINE_MIN, AIM_LINE_MAX, p)
	ci.draw_line(from, to, col, 6.0, true)
	var side := dir.orthogonal() * 10.0
	ci.draw_colored_polygon(PackedVector2Array([to + dir * 14.0, to + side, to - side]), col)
