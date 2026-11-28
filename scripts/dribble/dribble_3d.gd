class_name Dribble3D
extends Node3D
## DENEME: topla koşu ve çalım sahnesi (henüz maça bağlı değil).
##
## Senaryolar sahanın farklı yerlerinden başlar (SCENARIOS); her birinin hedefi:
##   "line": topla sahadaki sarı çizgiyi geç (baskıyı kır, kanattan in, kontra).
##   "beat": önündeki adamı ("target") geç: onun en az BEAT_MARGIN metre önüne
##           topla çık (arkadaki yardımcı savunmacı kapatmaya devam eder).
## Kontrol:
##   basılı tut + sürükle: topla o yöne koş. Kısa sürükleme kontrollü sürüş,
##     uzun sürükleme sprint (top ayaktan daha çok açılır, kaptırma riski artar).
##   hızlı kaydır (bas-çek-bırak): çalım. O yöne ani kıvrak hareket; yakındaki
##     ve sana atılmış savunmacı bir an dengesini kaybeder.
##   bırak: oyuncu yavaşlar, topu korur.
## Kondisyon: sprint ve çalım kondisyon barını tüketir; bar biterse yavaşlarsın.
## Kondisyon özelliği barın ne kadar dayandığını ve ne hızlı dolduğunu belirler.
## Savunmacılar önünü keser, yakınken topa atılır; boşa giden atılıştan sonra
## kısa bir an toparlanamaz.
##
## Antrenman modunda (training_mode) her deneme bitince attempt_done yayılır.

signal attempt_done(ok: bool)
## Maç anı modunda: deneme bitince yayılır. kind "dribble"; result 1 başarı, 0 değil;
## info: pos (topun son yeri), reason (won / lost / time / out), scenario.
signal moment_done(kind: String, result: int, info: Dictionary)

enum DState { CLOSE, LUNGE, STUN }

## Senaryolar. start: oyuncunun başladığı bölge; defs: savunmacı yerleri
## (oyuncuya göre: dx, dz; "abs" true ise mutlak x/z), min_tier: o ligden itibaren;
## goal: "line" (line_z çizgisini geç) / "beat" (savunmacıları geç).
## next: maça bağlanınca çalımdan sonra gelebilecek anlar (kafa vuruşu yok).
const SCENARIOS := [
	{"id": "orta_saha", "title": "Baskıyı kır: sarı çizgiyi geç",
		"start": {"x": [-5.0, 5.0], "z": [47.0, 50.0]}, "goal": "line", "line_z": 35.0,
		"defs": [{"dx": [-3.5, -1.5], "dz": [-6.0, -4.5]}, {"dx": [1.5, 3.5], "dz": [-7.0, -5.0]},
			{"dx": [-2.0, 2.0], "dz": [-12.0, -10.0], "min_tier": 3}],
		"next": ["pass 1", "pass 4", "shot 3"]},
	{"id": "kanat", "title": "Beki geç, çizgiye in",
		"start": {"x_abs": [23.0, 27.0], "z": [36.0, 40.0]}, "goal": "line", "line_z": 22.0,
		"defs": [{"dx": [-1.0, 1.0], "dz": [-6.5, -5.0]}, {"dx": [-9.0, -7.0], "dz": [-11.0, -9.0], "min_tier": 3}],
		"next": ["pass 7", "pass 2", "shot 2"]},
	{"id": "adam", "title": "Adamını geç",
		"start": {"x": [-7.0, 7.0], "z": [30.0, 33.0]}, "goal": "beat",
		"defs": [{"dx": [-0.8, 0.8], "dz": [-4.5, -3.5], "target": true}, {"dx": [-5.0, -3.0], "dz": [-8.0, -6.5], "min_tier": 2}],
		"next": ["shot 1", "shot 3", "pass 5"]},
	{"id": "kontra", "title": "Kontra: ceza sahasına gir",
		"start": {"x": [-7.0, 7.0], "z": [33.0, 35.0]}, "goal": "line", "line_z": 16.5,
		"defs": [{"dx": [-1.5, 1.5], "dz": [-8.0, -7.0]}, {"dx": [5.0, 8.0], "dz": [-12.0, -10.0]},
			{"dx": [-8.0, -5.0], "dz": [2.5, 3.5], "min_tier": 3}],
		"next": ["shot 5", "shot 1"]},
]

const ATTEMPTS := 5
const TIME_LIMIT := 10.0
const BEAT_MARGIN := 2.5

const JOG := 2.6                     # kısa sürükleme hızı (m/sn)
const SPRINT := 7.3
const TIRED_MAX := 4.0               # kondisyon bitince en yüksek hız
const DRAG_DEAD := 18.0              # piksel: bunun altı "dur ve koru"
const DRAG_FULL := 130.0             # piksel: tam sprint
const ACCEL := 13.0
const TOUCH_SLOW := 0.55             # topun ayaktan uzaklığı (yavaş)
const TOUCH_FAST := 1.6              # (sprint)

const FLICK_TIME := 0.24             # bu sürede bırakılan hızlı kaydırma çalımdır
const FLICK_MIN := 45.0
const CUT_SPEED := 8.2
const CUT_TIME := 0.32
const CUT_COOLDOWN := 1.0
const CUT_REACH := 3.0               # bu mesafedeki savunmacılar çalımdan etkilenir
const CUT_BEAT := 0.55               # etkilenen savunmacının çalımı yeme ihtimali
const CUT_STAMINA := 14.0

const DEF_LUNGE_SPEED := 9.0
const DEF_LUNGE_TIME := 0.34
const DEF_STUN := 0.58
const DEF_REACH := 0.62

var tier := 1
var training_mode := false
## Maç anı: tek deneme, UI sade, sonuç moment_done ile maça gider. add_child'dan ÖNCE.
var moment_mode := false
## Maçtan gelen bağlam (add_child'dan ÖNCE): home_kit_full, away_kit_full, league, fan_support.
var match_ctx := {}
## Kondisyon barının başlangıcı (maçta enerjiden gelir).
var start_stamina := 100.0
var external_sfx: Sfx = null
var _reason := ""
static var _hint_shown := false
## Oyuncu özellikleri (kondisyon). Boşsa kariyerden, o da yoksa 60.
var attrs := {}
var rng := RandomNumberGenerator.new()
var stadium: Stadium3D
var ball: Ball3D
var player: Pawn3D
var camera: Camera3D
var line_mesh: MeshInstance3D
var defenders: Array[Pawn3D] = []
var d_state: Array = []              # her savunmacı için {state, t, dir}
var scen: Dictionary = SCENARIOS[0]
var scen_index := -1                 # -1: her denemede sıradaki senaryo

var vel := Vector3.ZERO
var face_dir := Vector3.FORWARD
var touch := TOUCH_SLOW
var stamina := 100.0
var cut_t := 0.0
var cut_cool := 0.0
var cut_dir := Vector3.ZERO
var time_left := TIME_LIMIT
var running := false
var attempt := 0
var successes := 0
var _phase := 0.0

var touch_index := -1
var press_pos := Vector2.ZERO
var drag_pos := Vector2.ZERO
var press_time := 0.0

var hint: Label
var goal_label: Label
var result_label: Label
var score_label: Label
var timer_fill: ColorRect
var stamina_fill: ColorRect
var again_button: Button
var back_button: Button


func _ready() -> void:
	rng.randomize()
	if attrs.is_empty() and not Career.data.is_empty():
		attrs = Career.data.get("attrs", {})
	_build_environment()
	stadium = Stadium3D.new()
	stadium.stand_rows = Stadium3D.rows_for(int(match_ctx.get("league", 3))) if moment_mode else 5
	stadium.crowd_density = 0.3 if training_mode else (Stadium3D.density_for(int(match_ctx.get("league", 3)), float(match_ctx.get("fan_support", 0.6))) if moment_mode else 0.5)
	add_child(stadium)
	ball = Ball3D.new()
	add_child(ball)
	var club := String(Career.data.get("club", ClubData.HOME_TEAM)) if not Career.data.is_empty() else ClubData.HOME_TEAM
	var home := ClubData.kit(club)
	var away := ClubData.kit_against(ClubData.OPPONENTS[0], home)
	if match_ctx.has("home_kit_full"):
		home = match_ctx.home_kit_full
		away = match_ctx.get("away_kit_full", away)
	if training_mode:
		# Antrenmanda savunmacılar fosforlu yelekli takım arkadaşları.
		away = ClubData._complete({"shirt": Color("d9f02c"), "shorts": home.shorts, "socks": home.socks, "trim": Color("1a1a1a")})
	if PlayerProfile.shirt_name == "":
		PlayerProfile.load_profile()
	player = Pawn3D.new().setup_kit(home, PlayerProfile.shirt_number, PlayerProfile.shirt_name, Shot3D.PLAYER_LOOK)
	add_child(player)
	var nums := ClubData.random_numbers(3, [1], rng)
	for i in 3:
		var d := Pawn3D.new().setup_kit(away, nums[i], ClubData.SURNAMES[rng.randi() % ClubData.SURNAMES.size()])
		add_child(d)
		defenders.append(d)
		d_state.append({})
	line_mesh = MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(Stadium3D.PITCH_HALF_W * 2.0, 0.02, 0.45)
	line_mesh.mesh = bm
	var lm := StandardMaterial3D.new()
	lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lm.albedo_color = Color(1.0, 0.88, 0.1, 0.75)
	lm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	line_mesh.material_override = lm
	add_child(line_mesh)
	camera = Camera3D.new()
	camera.keep_aspect = Camera3D.KEEP_WIDTH
	camera.fov = 58.0
	camera.far = 300.0
	add_child(camera)
	camera.make_current()
	_build_ui()
	if not moment_mode:
		_start_attempt()


## Maç anı: verilen senaryoyla tek deneme başlar.
func start_moment(scenario_id: String, league: int) -> void:
	tier = league
	for i in SCENARIOS.size():
		if String(SCENARIOS[i].id) == scenario_id:
			scen_index = i
	attempt = 0
	_start_attempt()
	camera.make_current()


func attr_k() -> float:
	return clampf(float(attrs.get("kondisyon", 60.0)) / 100.0, 0.0, 1.0)


# ================================================================== Kurulum

func _build_environment() -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color("4d86c9")
	sky_mat.sky_horizon_color = Color("b9d3ea")
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("aebfd6")
	env.ambient_light_energy = 0.55
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52.0, -35.0, 0.0)
	sun.light_energy = 0.95
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 40.0
	add_child(sun)


func _build_ui() -> void:
	var ui := CanvasLayer.new()
	add_child(ui)
	var bar := ColorRect.new()
	bar.color = Color(0, 0, 0, 0.38)
	bar.anchor_right = 1.0
	bar.offset_bottom = 92.0
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(bar)
	score_label = _label(32, Color.WHITE)
	score_label.anchor_right = 1.0
	score_label.offset_left = 24.0
	score_label.offset_bottom = 92.0
	score_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	ui.add_child(score_label)
	# Süre çubuğu
	var tb := ColorRect.new()
	tb.color = Color(0, 0, 0, 0.35)
	tb.anchor_left = 0.2
	tb.anchor_right = 0.8
	tb.offset_top = 104.0
	tb.offset_bottom = 120.0
	tb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(tb)
	timer_fill = ColorRect.new()
	timer_fill.color = Color("3ccf6a")
	timer_fill.anchor_bottom = 1.0
	timer_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tb.add_child(timer_fill)
	goal_label = _label(30, Color("ffe14d"))
	goal_label.anchor_right = 1.0
	goal_label.offset_top = 128.0
	goal_label.offset_bottom = 172.0
	goal_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ui.add_child(goal_label)
	# Kondisyon barı (sol alt)
	var sl := _label(24, Color.WHITE)
	sl.text = "Kondisyon"
	sl.anchor_top = 1.0
	sl.anchor_bottom = 1.0
	sl.offset_left = 24.0
	sl.offset_top = -86.0
	sl.offset_bottom = -56.0
	ui.add_child(sl)
	var sb := ColorRect.new()
	sb.color = Color(0, 0, 0, 0.4)
	sb.anchor_top = 1.0
	sb.anchor_bottom = 1.0
	sb.offset_left = 24.0
	sb.offset_right = 324.0
	sb.offset_top = -52.0
	sb.offset_bottom = -34.0
	sb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(sb)
	stamina_fill = ColorRect.new()
	stamina_fill.color = Color("4fb3ff")
	stamina_fill.anchor_bottom = 1.0
	stamina_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sb.add_child(stamina_fill)
	hint = _label(26, Color(1, 1, 1, 0.92))
	hint.text = "Basılı tut ve sürükle: koş\nHızlıca kaydır: çalım"
	hint.anchor_right = 1.0
	hint.anchor_top = 1.0
	hint.anchor_bottom = 1.0
	hint.offset_top = -200.0
	hint.offset_bottom = -110.0
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ui.add_child(hint)
	result_label = _label(46, Color.WHITE)
	result_label.anchor_right = 1.0
	result_label.anchor_top = 0.35
	result_label.anchor_bottom = 0.35
	result_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	result_label.visible = false
	ui.add_child(result_label)
	again_button = Button.new()
	again_button.anchor_left = 0.25
	again_button.anchor_right = 0.75
	again_button.anchor_top = 0.45
	again_button.anchor_bottom = 0.45
	again_button.offset_bottom = 96.0
	again_button.add_theme_font_size_override("font_size", 34)
	again_button.focus_mode = Control.FOCUS_NONE
	again_button.visible = false
	again_button.pressed.connect(_on_again)
	ui.add_child(again_button)
	back_button = Button.new()
	back_button.text = "Kariyer"
	back_button.anchor_left = 1.0
	back_button.anchor_right = 1.0
	back_button.offset_left = -190.0
	back_button.offset_right = -20.0
	back_button.offset_top = 14.0
	back_button.offset_bottom = 78.0
	back_button.focus_mode = Control.FOCUS_NONE
	back_button.add_theme_font_size_override("font_size", 28)
	back_button.visible = not training_mode and not moment_mode
	if moment_mode:
		bar.visible = false
		score_label.visible = false
	back_button.pressed.connect(func() -> void: get_tree().change_scene_to_file("res://scenes/career.tscn"))
	ui.add_child(back_button)


func _label(size: int, col: Color) -> Label:
	var l := Label.new()
	var s := LabelSettings.new()
	s.font_size = size
	s.font_color = col
	s.outline_size = 8
	s.outline_color = Color(0, 0, 0, 0.7)
	l.label_settings = s
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


# ================================================================== Akış

func _start_attempt() -> void:
	attempt += 1
	scen = SCENARIOS[scen_index] if scen_index >= 0 else SCENARIOS[(attempt - 1) % SCENARIOS.size()]
	running = true
	time_left = TIME_LIMIT
	stamina = clampf(start_stamina, 20.0, 100.0)
	_reason = ""
	vel = Vector3.ZERO
	cut_t = 0.0
	cut_cool = 0.0
	touch = TOUCH_SLOW
	face_dir = Vector3(0, 0, -1)
	touch_index = -1
	var st: Dictionary = scen.start
	var side := 1.0 if rng.randf() < 0.5 else -1.0
	var px := rng.randf_range(st.x_abs[0], st.x_abs[1]) * side if st.has("x_abs") else rng.randf_range(st.x[0], st.x[1])
	var pz := rng.randf_range(st.z[0], st.z[1])
	player.stand(Vector3(px, 0, pz), face_dir)
	ball.place(Vector3(px, 0, pz - TOUCH_SLOW))
	# Kanatta savunmacı yerleri oyuncunun tarafına göre aynalanır (içeri doğru).
	var mirror := -signf(px) if st.has("x_abs") else 1.0
	var i := 0
	for spec: Dictionary in scen.defs:
		if i >= defenders.size():
			break
		if tier < int(spec.get("min_tier", 1)):
			continue
		var d := defenders[i]
		var dx := rng.randf_range(spec.dx[0], spec.dx[1]) * (-mirror if st.has("x_abs") else 1.0)
		var dpos := Vector3(clampf(px + dx, -Stadium3D.PITCH_HALF_W + 1.0, Stadium3D.PITCH_HALF_W - 1.0), 0, pz + rng.randf_range(spec.dz[0], spec.dz[1]))
		d.visible = true
		d.stand(dpos, Vector3(0, 0, 1))
		d_state[i] = {"state": DState.CLOSE, "t": 0.0, "dir": Vector3.ZERO, "target": bool(spec.get("target", false))}
		i += 1
	for j in range(i, defenders.size()):
		defenders[j].visible = false
		defenders[j].position = Vector3(0, -50, 0)
	line_mesh.visible = String(scen.goal) == "line"
	if line_mesh.visible:
		line_mesh.position = Vector3(0, 0.03, float(scen.line_z))
	goal_label.text = String(scen.title)
	result_label.visible = false
	again_button.visible = false
	hint.visible = attempt == 1 and not (moment_mode and _hint_shown)
	if moment_mode:
		_hint_shown = true
	_update_score()
	_place_camera(true)


func _finish(ok: bool, text: String) -> void:
	if not running:
		return
	running = false
	if ok:
		successes += 1
	result_label.text = text
	result_label.label_settings.font_color = Color("7dff9a") if ok else Color("ff8a7a")
	result_label.visible = true
	player.stand(player.position, face_dir)
	_update_score()
	if moment_mode:
		await get_tree().create_timer(0.9).timeout
		moment_done.emit("dribble", 1 if ok else 0, {"pos": ball.position, "reason": _reason if _reason != "" else ("won" if ok else "lost"),
			"scenario": String(scen.id)})
		return
	if training_mode:
		await get_tree().create_timer(1.3).timeout
		attempt_done.emit(ok)
		return
	again_button.text = "Tekrar" if attempt < ATTEMPTS else "Baştan"
	again_button.visible = true


func _on_again() -> void:
	if attempt >= ATTEMPTS:
		attempt = 0
		successes = 0
	_start_attempt()


## Antrenman: bir sonraki deneme (dışarıdan çağrılır).
func next_attempt() -> void:
	_start_attempt()


func _update_score() -> void:
	score_label.text = "Çalım %d/%d · Başarı %d · Lig %d" % [attempt, ATTEMPTS, successes, tier]


# ================================================================== Girdi

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		_pointer(t.index, t.pressed, t.position)
	elif event is InputEventScreenDrag:
		var g := event as InputEventScreenDrag
		if g.index == touch_index:
			drag_pos = g.position
	elif event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var m := event as InputEventMouseButton
		_pointer(1000, m.pressed, m.position)
	elif event is InputEventMouseMotion and touch_index == 1000:
		drag_pos = (event as InputEventMouseMotion).position


func _pointer(index: int, pressed: bool, pos: Vector2) -> void:
	if not running:
		return
	if pressed:
		if touch_index != -1:
			return
		touch_index = index
		press_pos = pos
		drag_pos = pos
		press_time = 0.0
		hint.visible = false
	elif index == touch_index:
		touch_index = -1
		var flick := pos - press_pos
		if press_time <= FLICK_TIME and flick.length() >= FLICK_MIN * _ui_scale():
			_cut(_screen_dir(flick))


func _ui_scale() -> float:
	return get_viewport().get_visible_rect().size.x / 720.0


## Ekrandaki sürükleme yönünün sahadaki karşılığı (kamera oyuncunun arkasından kaleye bakar).
func _screen_dir(v: Vector2) -> Vector3:
	var right := camera.global_transform.basis.x
	var fwd := -camera.global_transform.basis.z
	right.y = 0.0
	fwd.y = 0.0
	var d := right.normalized() * v.x - fwd.normalized() * v.y
	d.y = 0.0
	return d.normalized() if d.length() > 0.001 else Vector3.ZERO


# ================================================================== Çalım

func _cut(dir: Vector3) -> void:
	if dir == Vector3.ZERO or cut_cool > 0.0 or stamina < CUT_STAMINA * 0.5:
		return
	stamina = maxf(0.0, stamina - CUT_STAMINA)
	cut_dir = dir
	cut_t = CUT_TIME
	cut_cool = CUT_COOLDOWN
	vel = dir * CUT_SPEED
	face_dir = dir
	# Yakındaki savunmacı (özellikle topa atılmış olan) çalımı yer.
	for i in defenders.size():
		var d := defenders[i]
		if not d.visible:
			continue
		var st: Dictionary = d_state[i]
		var dist := Vector2(d.position.x - player.position.x, d.position.z - player.position.z).length()
		if dist > CUT_REACH:
			continue
		var p := CUT_BEAT + (0.15 if int(st.state) == DState.LUNGE else 0.0) - 0.05 * (tier - 1)
		if rng.randf() < p:
			st.state = DState.STUN
			st.t = DEF_STUN + 0.25


# ================================================================== Döngü

func _physics_process(delta: float) -> void:
	if touch_index != -1:
		press_time += delta
	if running:
		time_left -= delta
		if time_left <= 0.0:
			_reason = "time"
			_finish(false, "Süre bitti!")
		_move_player(delta)
		_move_ball(delta)
		for i in defenders.size():
			if defenders[i].visible:
				_move_defender(i, delta)
		_separate()
		_check_end()
	timer_fill.anchor_right = clampf(time_left / TIME_LIMIT, 0.0, 1.0)
	timer_fill.offset_right = 0.0
	timer_fill.color = Color("3ccf6a").lerp(Color("e5483b"), 1.0 - clampf(time_left / TIME_LIMIT, 0.0, 1.0))
	stamina_fill.anchor_right = clampf(stamina / 100.0, 0.0, 1.0)
	stamina_fill.offset_right = 0.0
	stamina_fill.color = Color("4fb3ff") if stamina > 25.0 else Color("ff8a3d")
	_place_camera(false)


func _move_player(delta: float) -> void:
	cut_cool = maxf(0.0, cut_cool - delta)
	var k := attr_k()
	var want := Vector3.ZERO
	var speed := 0.0
	var sprint_k := 0.0
	if cut_t > 0.0:
		cut_t -= delta
		want = cut_dir
		speed = CUT_SPEED
		touch = TOUCH_SLOW
	elif touch_index != -1:
		var dv := drag_pos - press_pos
		var len := dv.length() / _ui_scale()
		if len > DRAG_DEAD:
			want = _screen_dir(dv)
			sprint_k = clampf((len - DRAG_DEAD) / (DRAG_FULL - DRAG_DEAD), 0.0, 1.0)
			speed = lerpf(JOG, SPRINT, sprint_k)
			touch = lerpf(TOUCH_SLOW, TOUCH_FAST, sprint_k * sprint_k)
	if want == Vector3.ZERO:
		touch = TOUCH_SLOW
	# Kondisyon: sprint tüketir (kondisyon özelliği yüksekse daha az), yavaşken dolar.
	if sprint_k > 0.35:
		stamina = maxf(0.0, stamina - delta * 26.0 * sprint_k * (1.45 - 0.9 * k))
	else:
		stamina = minf(100.0, stamina + delta * (6.0 + 12.0 * k))
	if stamina <= 0.5 and cut_t <= 0.0:
		speed = minf(speed, TIRED_MAX)
	vel = vel.move_toward(want * speed, ACCEL * delta)
	player.position += vel * delta
	var sp := vel.length()
	if sp > 0.3:
		face_dir = vel / sp
		player.face(face_dir)
		_phase += delta * (4.0 + sp * 1.3)
		var s := sin(_phase)
		var amp := clampf(sp / 7.0, 0.3, 0.85)
		player.set_pose([amp * s, -0.3 - 0.9 * amp * maxf(0.0, -s), -amp * s, -0.3 - 0.9 * amp * maxf(0.0, s),
			-0.6 * amp * s, 0.6 * amp * s, 0.15, 0.15, 0.1 + 0.15 * amp, 0.0, 0.0], true)
		player.play_visual("jog", clampf(sp / PawnModel.JOG_SPEED, 0.6, 2.6), 0.15)
	else:
		player.set_pose(Pawn3D.POSE_IDLE)


## Top ayağın önünde: hız arttıkça daha açık (touch). Yerde yuvarlanır.
func _move_ball(delta: float) -> void:
	var target := player.position + face_dir * touch
	target.y = Ball3D.RADIUS
	var before := ball.position
	ball.position = ball.position.lerp(target, clampf(delta * 9.0, 0.0, 1.0))
	ball.position.y = Ball3D.RADIUS
	var moved := ball.position - before
	moved.y = 0.0
	if moved.length() > 0.0001 and ball.mesh:
		var axis := Vector3.UP.cross(moved.normalized())
		ball.mesh.rotate(axis.normalized(), moved.length() / Ball3D.RADIUS)


func _move_defender(i: int, delta: float) -> void:
	var d := defenders[i]
	var st: Dictionary = d_state[i]
	st.t = float(st.t) - delta
	var dspeed := 5.7 + 0.4 * (tier - 1)
	var to_ball := Vector3(ball.position.x - d.position.x, 0, ball.position.z - d.position.z)
	var dist := to_ball.length()
	match int(st.state):
		DState.STUN:
			d.set_pose([0.4, -0.6, -0.2, -0.4, 0.6, -0.3, 0.6, 0.2, 0.5, 0.1, 0.0])
			if float(st.t) <= 0.0:
				st.state = DState.CLOSE
		DState.LUNGE:
			d.position += st.dir * DEF_LUNGE_SPEED * delta
			d.set_pose([0.9, -0.2, -0.3, -0.6, 0.4, 0.4, 0.3, 0.3, 0.45, 0.0, 0.0])
			if dist <= DEF_REACH and running:
				# Topa ulaştı: top ne kadar açıksa kapma ihtimali o kadar yüksek.
				var p := 0.38 + 0.45 * clampf((touch - TOUCH_SLOW) / (TOUCH_FAST - TOUCH_SLOW), 0.0, 1.0) + 0.05 * (tier - 1)
				if cut_t > 0.0:
					p *= 0.3
				if rng.randf() < p:
					_reason = "lost"
					_finish(false, "Top kapıldı!")
					return
				st.state = DState.STUN
				st.t = DEF_STUN
				return
			if float(st.t) <= 0.0:
				st.state = DState.STUN
				st.t = DEF_STUN * 0.6
		_:
			# Önünü kes: topla kale arasında dur. Her savunmacının kendi yeri var
			# (biri tam önde, diğerleri yanlarda ve biraz geride), üst üste binmesinler.
			var goal_dir := (Vector3(0, 0, 0) - Vector3(ball.position.x, 0, ball.position.z)).normalized()
			var side_dir := goal_dir.cross(Vector3.UP)
			var slot := _slot(i)
			var spot := Vector3(ball.position.x, 0, ball.position.z) + goal_dir * (1.6 + 1.3 * absf(slot)) + side_dir * slot * 1.7
			var to := spot - Vector3(d.position.x, 0, d.position.z)
			var l := to.length()
			if l > 0.05:
				var step := minf(l, dspeed * delta * (1.0 if l > 1.0 else 0.6))
				d.position += to / l * step
				d.face(to_ball)
				var w := Time.get_ticks_msec() * 0.012 + i
				d.set_pose([0.5 * sin(w), -0.5, -0.5 * sin(w), -0.5, 0.3, 0.3, 0.2, 0.2, 0.25, 0.0, 0.0], true)
				d.play_visual("jog", clampf(step / delta / PawnModel.JOG_SPEED, 0.5, 2.3), 0.2)
			else:
				d.face(to_ball)
				d.set_pose(Pawn3D.POSE_IDLE)
			# Yakınsa topa atıl (ligle daha atak).
			if dist < 2.2 and rng.randf() < delta * (1.5 + 0.3 * (tier - 1)):
				st.state = DState.LUNGE
				st.t = DEF_LUNGE_TIME
				st.dir = to_ball / maxf(0.01, dist)
				d.face(to_ball)


## Savunmacının yan konumu: topa en yakın 0 (tam önde), sonrakiler -1 / +1.
func _slot(i: int) -> float:
	var me := defenders[i]
	var my_d := me.position.distance_to(ball.position)
	var rank := 0
	for j in defenders.size():
		if j != i and defenders[j].visible and defenders[j].position.distance_to(ball.position) < my_d:
			rank += 1
	if rank == 0:
		return 0.0
	var side := signf(me.position.x - ball.position.x)
	return (side if side != 0.0 else 1.0) * float(rank)


## Oyuncular iç içe geçmesin: savunmacı oyuncuya 0,7 m'den fazla yaklaşamaz.
func _separate() -> void:
	for i in defenders.size():
		var a := defenders[i]
		if not a.visible:
			continue
		for j in range(i + 1, defenders.size()):
			var o := defenders[j]
			if not o.visible:
				continue
			var w := Vector3(o.position.x - a.position.x, 0, o.position.z - a.position.z)
			var wl := w.length()
			if wl < 0.8:
				var n := w / wl if wl > 0.01 else Vector3.RIGHT
				a.position -= n * (0.8 - wl) * 0.5
				o.position += n * (0.8 - wl) * 0.5
	for d in defenders:
		if not d.visible:
			continue
		var v := Vector3(d.position.x - player.position.x, 0, d.position.z - player.position.z)
		var l := v.length()
		if l < 0.7:
			d.position += (v / l if l > 0.01 else Vector3.RIGHT) * (0.7 - l)


func _check_end() -> void:
	if not running:
		return
	var p := ball.position
	if absf(p.x) > Stadium3D.PITCH_HALF_W or p.z > 52.0 or p.z < 0.5:
		_reason = "out"
		_finish(false, "Top dışarı çıktı!")
		return
	match String(scen.goal):
		"line":
			if p.z <= float(scen.line_z):
				_finish(true, "Geçtin!")
		"beat":
			var all_past := true
			for k in defenders.size():
				var d := defenders[k]
				if d.visible and bool((d_state[k] as Dictionary).get("target", false)) and d.position.z - BEAT_MARGIN < player.position.z:
					all_past = false
			if all_past:
				_finish(true, "Adamını geçtin!")


func _place_camera(snap: bool) -> void:
	# Yüksek ve dik açı: oyuncunun gövdesi önündeki topu kapatmasın, savunma görünsün.
	var target := Vector3(player.position.x * 0.85, 0, player.position.z - 5.0)
	var pos := Vector3(player.position.x * 0.85, 10.5, player.position.z + 3.8)
	var t := Transform3D.IDENTITY.translated(pos).looking_at(target, Vector3.UP)
	if snap:
		camera.global_transform = t
	else:
		camera.global_transform = camera.global_transform.interpolate_with(t, 0.12)
