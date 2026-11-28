class_name Shot3D
extends Node3D
## 3D şut sahnesi. Sahne türü (ShotScenarios: merkez, dar açı, uzaktan, serbest
## vuruş, kontra) ve lig kademesi top yerini, kamerayı, savunmayı ve kaleciyi belirler.
##
## Kontrol: topa dokun, geriye çek, bırak (yön + güç). Ardından ekrana büyük
## top gelir: topun neresine vurulacağı seçilir (falso). Oyuncu koşup vurur,
## top ayak değdiği an çıkar. Yön ekrandaki çekişin zemindeki karşılığından
## hesaplanır; kamera hangi açıdan bakarsa baksın top parmağın tersine gider.

enum State { READY, AIMING, SPIN_SELECT, KICKING, MOVING, RESULT }
enum Outcome { NONE, GOAL, SAVE, OUT, LOST }   # LOST: vuruştan önce top kapıldı

## Şutun sonucu belli olduğu an yayılır. Ekrana yazı basılmaz: sonuç maçın
## akışına (skor, anlatım, puan) doğrudan işlenir.
signal shot_finished(result: Outcome)
## Maç anı modunda: sonuç belli olup top yerleşince (sonuç beklemesi bitince) yayılır.
## kind: "shot" ya da "pass"; info: ayrıntılar (pas uzunluğu, xG...).
signal moment_done(kind: String, result: int, info: Dictionary)

## true: maçın içinde tek bir an (test düğmeleri yok, sonuçtan sonra yeni şut
## hazırlanmaz, moment_done yayılır). add_child'dan ÖNCE ayarlanır.
var moment_mode := false
## Maç kendi sesini verirse (aynı tribün sesi iki kez çalmasın) burada gelir.
var external_sfx: Sfx = null
var _moment_title := ""
## Maçtan gelen bağlam (add_child'dan ÖNCE): league, fan_support (0..1),
## home_kit / away_kit ([birincil, ikincil]). Test sahnesinde boş kalır.
var match_ctx := {}
var home_kit: Array = []
var away_kit: Array = []
## Tam formalar (ClubData.kit: desen, yaka, numara rengi).
var home_full := {}
var away_full := {}
## Oyuncunun görünümü (ileride karakter özelleştirmeden gelecek).
const PLAYER_LOOK := {"skin": Color("d39f76"), "hair": Color("2b1d14"), "hair_style": "short", "boots": Color("161616")}
var hud_bar: ColorRect
## Bu şut fırsatının gol beklentisi (sonuçla birlikte maça gider).
var moment_xg := 0.0
## Maçta çalımdan sonra: pozisyon topun bırakıldığı yerden başlar (INF: sahnenin kendi bölgesi).
var spot_override := Vector3.INF
## Oyuncu özellikleri (kariyerden, match_ctx.attrs): şut, pas, kondisyon, duran top (0–100).
## Boşsa (test sahnesi) etkisiz: 60 sayılır.
var attrs := {}


func attr(name: String) -> float:
	return float(attrs.get(name, 60.0))


## Özelliğe göre vuruş: yön sapması (düşük özellikte daha çok) ve güç çarpanı.
## Sapma özellik 0'da max_err_deg × SKILL_ERR_MULT, 100'de onun %8'i (başta ~40
## özellikle belirgin sapma olur, antrenmanla düzelir). Güç: %82 … %108.
## Döner: [sapmış yön, hız çarpanı]
const SKILL_ERR_MULT := 1.7


func skill_kick(dir: Vector3, skill: float, max_err_deg: float) -> Array:
	var k := clampf(skill / 100.0, 0.0, 1.0)
	var top := max_err_deg * SKILL_ERR_MULT
	var err := deg_to_rad(lerpf(top, top * 0.08, k))
	var d := dir.rotated(Vector3.UP, rng.randfn(0.0, err * 0.5))
	return [d, 0.82 + 0.26 * k]
## Sahnedeki NPC'lerin forma numaraları (oyuncunun numarasıyla çakışmaz).
var opp_numbers: Array = []
var mate_numbers: Array = []
var _moment_emitted := false

const TOTAL_SHOTS := 10

# --- Şut ---
const MIN_PULL := 0.035          # ekran yüksekliğine oranla en kısa geçerli çekiş
const MAX_PULL := 0.24
const MIN_SPEED := 13.0          # m/sn
const MAX_SPEED := 31.0
const LOFT_MIN := 0.12           # kale çizgisindeki hedef yükseklik / kale yüksekliği
const LOFT_MAX := 0.78
const GRAB_RADIUS_PX := 70.0     # topa bu kadar yakın dokunuş şut başlatır
const MOUSE_POINTER := 1000
const MAX_FLIGHT_TIME := 5.0
const RESULT_DURATION := 1.2       # sonuçtan sonra topun yerleşmesi için bekleme

# --- Falso (topun neresine vurulduğu) ---
const SPIN_SIDE_MAX := 55.0      # rad/sn: kenardan vuruşta yandan dönüş
const SPIN_TOP_MAX := 30.0       # rad/sn: alttan/üstten vuruşta dönüş
const OFF_CENTER_LOSS := 0.22    # kenardan vuruşta güç kaybı
const RUNUP_BACK := 1.5          # duran topta koşu yolunun başı: topun bu kadar gerisi
const RUNUP_SIDE := 0.7          # ve bu kadar solu (sağ ayakla vuruş)
const DRIBBLE_BACK := 0.42       # akan oyunda oyuncu topun dibinde durur
const DRIBBLE_SIDE := 0.3

# --- Kamera (değerler sahneden gelir: ShotScenarios "camera") ---
const CAM_MOVE_TIME := 0.7
const DEFENDER_POOL := 6


var state := State.READY
var outcome := Outcome.NONE
var shots_taken := 0
var goals := 0
var result_timer := 0.0
var flight_time := 0.0
var touched_post := false
var touched_keeper := false
var touched_defender := false
var touch_index := -1
var drag_start := Vector2.ZERO
var drag_current := Vector2.ZERO
var aim_dir := Vector3.FORWARD
var aim_power := 0.0
var contact := Vector2.ZERO
var rng := RandomNumberGenerator.new()
## Test/maç ayarları: hangi sahne, hangi lig kademesi (1-5).
var scenario_id := 1
var tier := 1
var scen: Dictionary = ShotScenarios.get_by_id(1)

var stadium: Stadium3D
var ball: Ball3D
var shooter: Pawn3D
var keeper: Keeper3D
var defenders: Array[Defender3D] = []
var camera: Camera3D
var aim_arrow: MeshInstance3D
var aim_mat: StandardMaterial3D
var spin_picker: SpinPicker
var sfx: Sfx
var _cam_tween: Tween

var hud_label: Label
var hint_label: Label
var scene_button: Button
var tier_button: Button

# --- Karar süresi (zaman baskısı): süre biterse rakip topu kapar ---
var decision_total := 0.0
var decision_left := 0.0
var timer_back: Panel
var timer_fill: Panel
var _timer_style: StyleBoxFlat

# --- Kafa vuruşu: kanattan gelen orta ---
const HEADER_H := 1.95             # kafayla vuruş yüksekliği
const HEADER_MIN_SPEED := 9.0
const HEADER_MAX_SPEED := 18.0
var _cross_from := Vector3.ZERO
var _cross_to := Vector3.ZERO      # topun kafayla buluşacağı nokta
var _cross_apex := 4.0
var _cross_time := 1.7
var _cross_t := 0.0
var _crossing := false
var _cross_waiting := false        # orta yapacak arkadaş koşuyor, top henüz çıkmadı
var _cross_gen := 0                # eski pozisyondan kalan vuruş çağrısı yok sayılsın
var _header_marker: Defender3D = null
## Kafa sahnesinde ortayı yapan takım arkadaşı (kanattan ya da kornerden).
var crosser: Pawn3D


func _ready() -> void:
	rng.randomize()
	_build_environment()
	attrs = match_ctx.get("attrs", {})
	home_kit = match_ctx.get("home_kit", ClubData.colors(ClubData.HOME_TEAM))
	away_kit = match_ctx.get("away_kit", ClubData.colors(ClubData.OPPONENTS[0]))
	home_full = match_ctx.get("home_kit_full", ClubData.kit(ClubData.HOME_TEAM))
	away_full = match_ctx.get("away_kit_full", ClubData.kit_against(ClubData.OPPONENTS[0], home_full))
	if PlayerProfile.shirt_name == "":
		PlayerProfile.load_profile()
	stadium = Stadium3D.new()
	var league: int = match_ctx.get("league", 5)
	stadium.stand_rows = Stadium3D.rows_for(league)
	stadium.crowd_density = Stadium3D.density_for(league, float(match_ctx.get("fan_support", 0.8)))
	stadium.home_colors = home_kit
	add_child(stadium)
	ball = Ball3D.new()
	add_child(ball)
	ball.hit_post.connect(_on_hit_post)
	ball.hit_net.connect(_on_hit_net)
	ball.crossed_line.connect(_on_crossed_line)
	ball.hit_body.connect(_on_hit_body)
	shooter = Pawn3D.new().setup_kit(home_full, PlayerProfile.shirt_number, PlayerProfile.shirt_name, PLAYER_LOOK)
	add_child(shooter)
	keeper = Keeper3D.new()
	keeper.kit_color = ClubData.keeper_color(home_full.shirt, away_full.shirt)
	keeper.shirt_name = ClubData.SURNAMES[rng.randi() % ClubData.SURNAMES.size()]
	add_child(keeper)
	opp_numbers = ClubData.random_numbers(maxi(DEFENDER_POOL, 12), [1], rng)
	mate_numbers = ClubData.random_numbers(12, [1, PlayerProfile.shirt_number], rng)
	crosser = Pawn3D.new().setup_kit(home_full, mate_numbers[0], ClubData.SURNAMES[rng.randi() % ClubData.SURNAMES.size()], Pawn3D.random_look(rng))
	add_child(crosser)
	crosser.visible = false
	for i in DEFENDER_POOL:
		var d := Defender3D.new()
		d.kit = away_kit
		d.kit_full = away_full
		d.number = opp_numbers[i]
		d.shirt_name = ClubData.SURNAMES[rng.randi() % ClubData.SURNAMES.size()]
		add_child(d)
		d.tackled.connect(_on_tackled)
		d.retire()
		defenders.append(d)
	camera = Camera3D.new()
	camera.keep_aspect = Camera3D.KEEP_WIDTH
	camera.fov = 40.0
	camera.near = 0.1
	camera.far = 300.0
	add_child(camera)
	camera.make_current()
	_build_aim_arrow()
	if external_sfx != null:
		sfx = external_sfx
	else:
		sfx = Sfx.new()
		add_child(sfx)
	_build_ui()
	if moment_mode:
		# Pozisyon sırasında ekranda yazı yok: üst çubuk, sayaç, ipucu gizli.
		scene_button.visible = false
		tier_button.visible = false
		hud_bar.visible = false
		hud_label.visible = false
	_prepare_shot(true)
	if not moment_mode:
		sfx.play("whistle_start", -4.0)


## Maç anı: hangi sahne, hangi lig, üst çubukta ne yazsın.
func start_moment(scene_id: int, league: int, title: String) -> void:
	moment_mode = true
	scenario_id = scene_id
	tier = league
	_moment_title = title
	_moment_emitted = false
	_prepare_shot(true)
	camera.make_current()


## Sonuç beklemesi bitti: maç anıysa sonucu maça bildir (true döner), değilse yeni şut.
func _moment_result_ready(kind: String, result: int, info: Dictionary) -> bool:
	if not moment_mode:
		return false
	if not _moment_emitted:
		_moment_emitted = true
		moment_done.emit(kind, result, info)
	return true


# ================================================================== Ortam

func _build_environment() -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color("4d86c9")
	sky_mat.sky_horizon_color = Color("b9d3ea")
	sky_mat.ground_horizon_color = Color("b9d3ea")
	sky_mat.ground_bottom_color = Color("2f4a2f")
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_32   # yansıma kullanılmıyor; küçük tut
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("aebfd6")
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52.0, -35.0, 0.0)
	sun.light_energy = 0.95
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 45.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	add_child(sun)
	_apply_device_quality(sun)


## Telefonlar ekranı 3x piksel yoğunluğunda çizer (~1179×2556); 3D'yi bu
## çözünürlükte, MSAA ve iki parçalı gölgeyle çizmek GPU'yu boğar.
## 3D'yi ~1280 piksel yüksekliğe ölçekle (arayüz keskin kalır), telefonda MSAA'yı
## kapat ve gölgeyi tek parçaya, kısa mesafeye indir.
func _apply_device_quality(sun: DirectionalLight3D) -> void:
	var vp := get_viewport()
	var win_h := float(DisplayServer.window_get_size().y)
	if win_h > 0.0:
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
		vp.scaling_3d_scale = clampf(1280.0 / win_h, 0.5, 1.0)
	var phone := OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios")
	if phone:
		vp.msaa_3d = Viewport.MSAA_DISABLED
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
		sun.directional_shadow_max_distance = 28.0


func _build_aim_arrow() -> void:
	# Zemine yatık ok: gövde + uç; uzunluğu ve rengi güce göre değişir.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	var w := 0.09
	var pts := [Vector3(-w, 0, 0), Vector3(w, 0, 0), Vector3(w, 0, -0.78), Vector3(-w, 0, 0), Vector3(w, 0, -0.78), Vector3(-w, 0, -0.78),
		Vector3(-0.24, 0, -0.78), Vector3(0.24, 0, -0.78), Vector3(0, 0, -1.0)]
	for p: Vector3 in pts:
		st.add_vertex(p)
	aim_arrow = MeshInstance3D.new()
	aim_arrow.mesh = st.commit()
	aim_mat = StandardMaterial3D.new()
	aim_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	aim_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	aim_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	aim_mat.no_depth_test = true
	aim_arrow.material_override = aim_mat
	aim_arrow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	aim_arrow.visible = false
	add_child(aim_arrow)


# ================================================================== Arayüz

func _label(size: int, color: Color, outline: int) -> Label:
	var label := Label.new()
	var ls := LabelSettings.new()
	ls.font_size = size
	ls.font_color = color
	ls.outline_size = outline
	ls.outline_color = Color(0, 0, 0, 0.75)
	label.label_settings = ls
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _build_ui() -> void:
	var ui := CanvasLayer.new()
	add_child(ui)
	var bar := ColorRect.new()
	hud_bar = bar
	bar.color = Color(0, 0, 0, 0.38)
	bar.anchor_right = 1.0
	bar.offset_bottom = 92.0
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(bar)
	hud_label = _label(40, Color.WHITE, 8)
	hud_label.anchor_right = 1.0
	hud_label.offset_left = 28.0
	hud_label.offset_right = -28.0
	hud_label.offset_bottom = 92.0
	hud_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	ui.add_child(hud_label)
	hint_label = _label(30, Color(1, 1, 1, 0.9), 6)
	hint_label.text = "Topu geriye çek ve bırak"
	hint_label.anchor_right = 1.0
	hint_label.offset_top = 166.0
	hint_label.offset_bottom = 212.0
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ui.add_child(hint_label)
	# Test düğmeleri: sahne ve lig değiştir (maça bağlanınca maç belirleyecek)
	scene_button = _small_button(-350.0, func() -> void:
		scenario_id = scenario_id % _scenario_count() + 1
		_prepare_shot(true))
	ui.add_child(scene_button)
	tier_button = _small_button(-170.0, func() -> void:
		tier = tier % ShotScenarios.MAX_TIER + 1
		_prepare_shot(true))
	ui.add_child(tier_button)
	spin_picker = SpinPicker.new()
	spin_picker.picked.connect(_on_contact_picked)
	ui.add_child(spin_picker)
	# Karar süresi çubuğu: ekranın üstünde, süre azaldıkça kısalır ve kızarır.
	timer_back = Panel.new()
	var back_style := StyleBoxFlat.new()
	back_style.bg_color = Color(0, 0, 0, 0.35)
	back_style.set_corner_radius_all(9)
	timer_back.add_theme_stylebox_override("panel", back_style)
	timer_back.anchor_left = 0.2
	timer_back.anchor_right = 0.8
	timer_back.offset_top = 108.0
	timer_back.offset_bottom = 126.0
	timer_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	timer_back.visible = false
	ui.add_child(timer_back)
	timer_fill = Panel.new()
	_timer_style = StyleBoxFlat.new()
	_timer_style.bg_color = Color("3ccf6a")
	_timer_style.set_corner_radius_all(9)
	timer_fill.add_theme_stylebox_override("panel", _timer_style)
	timer_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	timer_fill.anchor_bottom = 1.0
	timer_back.add_child(timer_fill)


func _small_button(left: float, on_press: Callable) -> Button:
	var b := Button.new()
	b.anchor_left = 1.0
	b.anchor_right = 1.0
	b.offset_left = left
	b.offset_right = left + 160.0
	b.offset_top = 100.0
	b.offset_bottom = 160.0
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 28)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1, 1, 1, 0.16)
	sb.set_corner_radius_all(14)
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("hover", sb)
	b.add_theme_stylebox_override("pressed", sb)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.pressed.connect(on_press)
	return b


## Test düğmesinin döndüğü sahne sayısı (pas sahnesi kendi listesini verir).
func _scenario_count() -> int:
	return ShotScenarios.count()


func _update_hud() -> void:
	if moment_mode:
		hud_label.text = _moment_title
		return
	hud_label.text = "Şut %d/%d  Gol %d" % [shots_taken, TOTAL_SHOTS, goals]
	scene_button.text = "Sahne %d" % scenario_id
	tier_button.text = "Lig %d" % tier


# ================================================================== Akış

func _prepare_shot(snap_camera := false) -> void:
	if shots_taken >= TOTAL_SHOTS:
		shots_taken = 0
		goals = 0
	state = State.READY
	outcome = Outcome.NONE
	touched_post = false
	touched_keeper = false
	touched_defender = false
	touch_index = -1
	flight_time = 0.0
	scen = ShotScenarios.get_by_id(scenario_id)
	hint_label.visible = not moment_mode
	hint_label.text = String(scen.name)
	var spot := ShotScenarios.spot(scen, rng) if spot_override == Vector3.INF else Vector3(spot_override.x, 0, spot_override.z)
	ball.place(spot)
	ball.bodies = []
	_crossing = false
	_cross_waiting = false
	_cross_gen += 1
	_header_marker = null
	if crosser != null:
		crosser.visible = false
	var kc: Dictionary = scen.get("keeper", {})
	keeper.configure(ShotScenarios.keeper_reaction(tier), ShotScenarios.keeper_dive_per_m(tier),
		kc.get("far_bias", 0.0), kc.get("rush", 0.0), kc.get("rush_max", 0.0),
		kc.get("line", Keeper3D.LINE_OFFSET), kc.get("guess", 0.0))
	keeper.set_level(tier)
	keeper.position_for(spot)
	place_defenders(spot)
	moment_xg = _moment_xg(spot, false)
	camera.fov = float(scen.camera.fov)
	var to_goal := (Vector3.ZERO - spot).normalized()
	shooter.stand(_runup_start(spot, to_goal), to_goal)
	spin_picker.close()
	if scen.get("header", false):
		_setup_cross(spot)
	else:
		_start_decision(ShotScenarios.decision_time(scen, tier))
	_frame_camera(spot, snap_camera)
	_update_hud()


## Kamerayı topun arkasına, kaleye bakacak şekilde yerleştirir (açılar sahneden).
func camera_transform_for(spot: Vector3) -> Transform3D:
	if scen.get("header", false):
		return _header_camera(spot)
	var cam: Dictionary = scen.camera
	var to_goal := (Vector3(0, 0, 0) - Vector3(spot.x, 0, spot.z))
	var dist := to_goal.length()
	var dir := to_goal / dist
	var target := Vector3(spot.x, 0, spot.z) + dir * dist * float(cam.target_t)
	var horizontal := dist * float(cam.target_t) + float(cam.back)
	var height := horizontal * tan(deg_to_rad(float(cam.pitch)))
	var pos := target - dir * horizontal + Vector3(0, height, 0)
	return Transform3D.IDENTITY.translated(pos).looking_at(target, Vector3.UP)


func _frame_camera(spot: Vector3, snap: bool) -> void:
	var t := camera_transform_for(spot)
	if _cam_tween:
		_cam_tween.kill()
	if snap:
		camera.global_transform = t
		return
	_cam_tween = create_tween()
	_cam_tween.tween_property(camera, "global_transform", t, CAM_MOVE_TIME).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


## Oyuncunun beklediği yer: duran topta koşu yolunun başı, akan oyunda topun dibi.
func _runup_start(spot: Vector3, dir: Vector3) -> Vector3:
	var right := dir.cross(Vector3.UP).normalized()
	if scen.get("header", false):
		return Vector3(spot.x, 0, spot.z)
	if scen.get("set_piece", false):
		return Vector3(spot.x, 0, spot.z) - dir * RUNUP_BACK - right * RUNUP_SIDE
	return Vector3(spot.x, 0, spot.z) - dir * DRIBBLE_BACK - right * DRIBBLE_SIDE


## Destek ayağının basacağı yer: oyuncunun kökü topun biraz gerisinde ve solunda,
## böylece sallanan sağ ayak topun tam arkasından geçer.
func _plant_position(dir: Vector3) -> Vector3:
	var right := dir.cross(Vector3.UP).normalized()
	return Vector3(ball.position.x, 0, ball.position.z) - dir * 0.16 - right * 0.12


## Sahnenin savunma dizilişini kurar (ShotScenarios "defenders" + lige göre "extra").
## Her şutta mesafe ve yan kaymalar rastgele değişir; kullanılmayanlar sahneden çıkar.
func place_defenders(spot: Vector3) -> void:
	var b := Vector3(spot.x, 0, spot.z)
	var dir := (Vector3.ZERO - b).normalized()
	var right := dir.cross(Vector3.UP).normalized()
	var side_a := 1.0 if rng.randf() < 0.5 else -1.0
	var near_x := signf(b.x) if absf(b.x) > 0.3 else side_a
	var near_post := Vector3(near_x * Stadium3D.GOAL_HALF_W, 0, 0)
	var near_side := signf((near_post - b).dot(right))
	var specs: Array = scen.defenders.duplicate()
	for e: Dictionary in scen.get("extra", []):
		if tier >= int(e.min_tier):
			specs.append(e)
	var used := 0
	var flip := 1.0 if rng.randf() < 0.5 else -1.0
	for spec: Dictionary in specs:
		var kind := String(spec.type)
		var points: Array[Vector3] = []
		var role := Defender3D.Role.BLOCK
		match kind:
			"lane":
				var sd := side_a
				match String(spec.side):
					"b": sd = -side_a
					"near": sd = near_side
					"far": sd = -near_side
				points.append(b + dir * _rr(spec.dist) + right * sd * _rr(spec.lat))
			"line":
				for x: float in spec.xs:
					points.append(Vector3(x + rng.randf_range(-0.6, 0.6), 0, _rr(spec.z)))
			"wall":
				role = Defender3D.Role.WALL
				var n := ShotScenarios.wall_count(int(spec.count), tier)
				var aim := Vector3(near_post.x * 0.55, 0, 0)
				var wdir := (aim - b).normalized()
				var across := wdir.cross(Vector3.UP).normalized()
				var toward_near := signf((near_post - b).dot(across))
				var center := b + wdir * 9.15 + across * toward_near * 0.3
				for i in n:
					points.append(center + across * (i - (n - 1) * 0.5) * 0.58)
			"mark":
				# Kafa topunda yanındaki adam: omuz omuza, biraz kale tarafında.
				if used >= defenders.size():
					continue
				var ms := 1.0 if rng.randf() < 0.5 else -1.0
				var md := defenders[used]
				used += 1
				md.place(b + right * ms * 0.75 + dir * 0.35, b, role)
				md.reaction = ShotScenarios.defender_reaction(tier)
				md.lunge_reach = ShotScenarios.defender_reach(tier)
				md.can_tackle = false
				_header_marker = md
				continue
			"press", "chase":
				role = Defender3D.Role.PRESS if kind == "press" else Defender3D.Role.CHASE
				var ang := deg_to_rad(_rr(spec.angle))
				var sgn := flip
				if String(spec.get("from", "")) == "inside" and absf(b.x) > 0.3:
					# İçeriden (saha ortası tarafından) gelsin
					sgn = 1.0 if dir.rotated(Vector3.UP, ang).x * -signf(b.x) > 0.0 else -1.0
				points.append(b + dir.rotated(Vector3.UP, ang * sgn) * _rr(spec.dist))
		for p0 in points:
			if used >= defenders.size():
				break
			var p := _separate(p0, b, defenders.slice(0, used), role == Defender3D.Role.WALL)
			var d := defenders[used]
			used += 1
			d.place(p, b, role)
			d.reaction = ShotScenarios.defender_reaction(tier)
			d.lunge_reach = ShotScenarios.defender_reach(tier)
			d.press_speed = ShotScenarios.press_speed(scen, tier)
			d.can_tackle = (kind == "press" or kind == "chase") and ShotScenarios.can_tackle(kind, tier)
	for i in range(used, defenders.size()):
		defenders[i].retire()


## Yerleşim çakışmasın: savunmacı topa 2 m'den, kaleciye 1,3 m'den, diğer
## savunmacılara 0,9 m'den yakın olmasın (baraj kendi içinde sık durur).
func _separate(p: Vector3, b: Vector3, placed: Array, is_wall: bool) -> Vector3:
	for iter in 6:
		var moved := false
		var kp := Vector3(keeper.position.x, 0, keeper.position.z)
		if p.distance_to(kp) < 1.3:
			p = kp + (p - kp).normalized() * 1.3 if p.distance_to(kp) > 0.01 else kp + Vector3(1.3, 0, 0.5)
			moved = true
		if p.distance_to(b) < 2.0:
			p = b + (p - b).normalized() * 2.0
			moved = true
		if not is_wall:
			for d: Defender3D in placed:
				var q := Vector3(d.position.x, 0, d.position.z)
				if p.distance_to(q) < 0.9:
					p = q + ((p - q).normalized() if p.distance_to(q) > 0.01 else Vector3.RIGHT) * 0.9
					moved = true
		p.z = maxf(p.z, 0.8)
		if not moved:
			break
	return p


func _rr(range_arr: Array) -> float:
	return rng.randf_range(float(range_arr[0]), float(range_arr[1]))


func active_defenders() -> Array[Defender3D]:
	var out: Array[Defender3D] = []
	for d in defenders:
		if d.is_active():
			out.append(d)
	return out


func _finish(result: Outcome) -> void:
	if outcome != Outcome.NONE:
		return
	_stop_decision()
	_crossing = false
	outcome = result
	state = State.RESULT
	result_timer = RESULT_DURATION
	match result:
		Outcome.GOAL:
			goals += 1
			sfx.play("cheer", 0.0, 1.0, 0.02)
		Outcome.SAVE:
			sfx.play("groan", -4.0, 1.05)
		Outcome.LOST:
			sfx.play("groan", -3.0, 0.95)
		_:
			sfx.play("groan", -1.0)
	_update_hud()
	shot_finished.emit(result)


# ================================================================== Girdi

func _unhandled_input(event: InputEvent) -> void:
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		_pointer_button(touch.index, touch.pressed, touch.canceled, touch.position)
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		_pointer_move(drag.index, drag.position)
	elif event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var click := event as InputEventMouseButton
		_pointer_button(MOUSE_POINTER, click.pressed, click.canceled, click.position)
	elif event is InputEventMouseMotion:
		_pointer_move(MOUSE_POINTER, (event as InputEventMouseMotion).position)


func _pointer_button(index: int, pressed: bool, canceled: bool, pos: Vector2) -> void:
	if pressed:
		if state != State.READY or touch_index != -1:
			return
		if (_cam_tween and _cam_tween.is_running()):
			return
		# Kafa topunda top havada geliyor: ekranın herhangi bir yerinden çekilir.
		var ball_screen := camera.unproject_position(ball.position)
		if not _crossing and pos.distance_to(ball_screen) > GRAB_RADIUS_PX * _ui_scale():
			return
		touch_index = index
		drag_start = pos
		drag_current = pos
		state = State.AIMING
	elif index == touch_index:
		touch_index = -1
		if canceled or state != State.AIMING:
			state = State.READY
			aim_arrow.visible = false
			return
		drag_current = pos
		_release()


func _pointer_move(index: int, pos: Vector2) -> void:
	if state == State.AIMING and index == touch_index:
		drag_current = pos
		_update_aim_arrow()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and state == State.AIMING:
		touch_index = -1
		state = State.READY
		aim_arrow.visible = false
		shooter.face(-ball.position.normalized())


## Ekran pikselini taban çözünürlüğe (720 genişlik) göre ölçekler.
func _ui_scale() -> float:
	return get_viewport().get_visible_rect().size.x / 720.0


## Güç: çekiş uzunluğu. Tam güç için gereken çekiş, top ekranın kenarına yakınsa
## (ör. kornerde top altta) kenara kalan boşluğa göre kısalır; parmak ekrandan
## taşmadan tam güce ulaşılır.
func _pull_power() -> float:
	var size := get_viewport().get_visible_rect().size
	var v := drag_current - drag_start
	var len := v.length()
	var min_px := MIN_PULL * size.y
	var max_px := MAX_PULL * size.y
	if len > 1.0:
		var room := _room_to_edge(drag_start, v / len, size) * 0.85
		max_px = clampf(room, min_px * 3.0, max_px)
	return clampf((len - min_px) / (max_px - min_px), 0.0, 1.0)


## p noktasından dir yönünde ekran kenarına kadar olan mesafe (piksel).
func _room_to_edge(p: Vector2, dir: Vector2, size: Vector2) -> float:
	var t := INF
	if dir.x > 0.001:
		t = minf(t, (size.x - p.x) / dir.x)
	elif dir.x < -0.001:
		t = minf(t, -p.x / dir.x)
	if dir.y > 0.001:
		t = minf(t, (size.y - p.y) / dir.y)
	elif dir.y < -0.001:
		t = minf(t, -p.y / dir.y)
	return maxf(0.0, t)


func _pull_valid() -> bool:
	var h := get_viewport().get_visible_rect().size.y
	return (drag_current - drag_start).length() / h >= MIN_PULL


## Ekrandaki noktanın zemindeki (y = 0) karşılığı.
func _ground_point(screen: Vector2) -> Variant:
	var origin := camera.project_ray_origin(screen)
	var normal := camera.project_ray_normal(screen)
	if normal.y > -0.001:
		return null
	return origin + normal * (-origin.y / normal.y)


## Çekişin tersine, zemin düzleminde nişan yönü.
func _aim_direction() -> Vector3:
	var a: Variant = _ground_point(drag_start)
	var b: Variant = _ground_point(drag_current)
	var dir := Vector3.ZERO
	if a != null and b != null:
		dir = (a as Vector3) - (b as Vector3)
	if dir.length() < 0.01:
		# Yedek: kameranın yatay eksenleriyle
		var pull := drag_current - drag_start
		var right := camera.global_transform.basis.x
		var fwd := -camera.global_transform.basis.z
		fwd.y = 0.0
		right.y = 0.0
		dir = -right.normalized() * pull.x + fwd.normalized() * pull.y
	dir.y = 0.0
	return dir.normalized()


func _update_aim_arrow() -> void:
	if not _pull_valid():
		aim_arrow.visible = false
		return
	var p := _pull_power()
	var dir := _aim_direction()
	var length := lerpf(1.6, 4.2, p)
	aim_arrow.visible = true
	var basis := Basis.looking_at(dir, Vector3.UP) * Basis.from_scale(Vector3(1, 1, length))
	var origin := _cross_to if _crossing else ball.position
	aim_arrow.global_transform = Transform3D(basis, Vector3(origin.x, 0.02, origin.z) + dir * (Ball3D.RADIUS + 0.15))
	aim_mat.albedo_color = Color(1, 1, 1, 0.85).lerp(Color(1.0, 0.3, 0.24, 0.95), p)
	hint_label.visible = false
	shooter.face(dir)


func _release() -> void:
	if not _pull_valid():
		aim_arrow.visible = false
		state = State.READY
		return
	# Yön ve güç kilitlenir; ok ekranda kalır, şimdi vuruş noktası seçilir.
	aim_dir = _aim_direction()
	aim_power = _pull_power()
	hint_label.visible = false
	if _crossing:
		# Kafa: yön ve güç kilitlendi, top kafaya varınca vurulur (falso yok).
		state = State.KICKING
		shooter.face(aim_dir)
		_stop_decision()
		return
	state = State.SPIN_SELECT
	spin_picker.open()


func _on_contact_picked(c: Vector2) -> void:
	if state != State.SPIN_SELECT:
		return
	contact = c
	state = State.KICKING
	shooter.start_kick(_plant_position(aim_dir), aim_dir, func() -> void:
		if state != State.KICKING:
			return  # vuruştan önce top kapıldı
		aim_arrow.visible = false
		shoot(aim_dir, aim_power, contact))


## Şutu uygular (ayak topa değdiği an). Testler de bunu doğrudan çağırır.
## c: topun neresine vurulduğu (birim daire; x sağa, y yukarı).
## Penaltı sabit; diğerlerinde topun yeri ve (şut anında) yakın savunmacı baskısı.
func _moment_xg(p: Vector3, check_pressure: bool) -> float:
	if scenario_id == 6 and not (self is Pass3D):
		return ShotScenarios.PENALTY_XG
	var pressure := false
	if check_pressure:
		for d in active_defenders():
			if d.role != Defender3D.Role.WALL and Vector2(d.position.x - p.x, d.position.z - p.z).length() < 1.8:
				pressure = true
	return ShotScenarios.xg(p, false, false, pressure, tier)


func shoot(dir: Vector3, power: float, c := Vector2.ZERO) -> void:
	moment_xg = _moment_xg(ball.position, true)
	dir.y = 0.0
	dir = dir.normalized()
	c = c.limit_length(1.0)
	# Özellik: duran topta (serbest vuruş, penaltı) "duran top", diğerlerinde "şut".
	_stop_decision()
	var set_piece := not (self is Pass3D) and scenario_id in [4, 6]
	var sk := skill_kick(dir, attr("duran_top" if set_piece else "sut"), 5.0)
	dir = sk[0]
	var speed := lerpf(MIN_SPEED, MAX_SPEED, power) * (1.0 - OFF_CENTER_LOSS * c.length_squared()) * float(sk[1])
	var v := dir * speed
	var to_line := -ball.position.z
	if dir.z < -0.05:
		# Kale çizgisine varıldığında hedef yükseklik: güçlü şut daha yüksekte (üst direğin altında).
		var t := minf(to_line / (dir.z * speed), 1.6)
		# Alttan vuruş topu kaldırır, üstten vuruş alçak tutar.
		var target_h := lerpf(LOFT_MIN, LOFT_MAX, power) * Stadium3D.GOAL_H - c.y * 0.4
		target_h = maxf(target_h, Ball3D.RADIUS + 0.05)
		# Hava direnci topu biraz düşürür; küçük bir pay ekle.
		v.y = (target_h - Ball3D.RADIUS + 0.5 * Ball3D.GRAVITY * t * t) / t + 0.15 * power
		# Zayıf şut uzaktan aşırtmaya dönmesin: tepe yüksekliği güce göre sınırlı,
		# gerekirse top yere düşüp sekerek/yuvarlanarak gider.
		var max_apex := lerpf(0.45, 2.7, power) + maxf(0.0, -c.y) * 2.2
		v.y = minf(v.y, sqrt(2.0 * Ball3D.GRAVITY * max_apex))
	else:
		v.y = 2.0
	# Falso: sağdan vuruş topu saat yönünün tersine döndürür (sola kıvrılır);
	# alttan vuruş geri dönüş (yükselir), üstten vuruş ileri dönüş (düşer).
	var right := dir.cross(Vector3.UP).normalized()
	var w := Vector3.UP * (c.x * SPIN_SIDE_MAX) + right * (-c.y * SPIN_TOP_MAX)
	if set_piece:
		w *= 0.75 + 0.5 * clampf(attr("duran_top") / 100.0, 0.0, 1.0)   # iyi duran topçu daha çok falso verir
	ball.kick(v, w)
	keeper.on_shot(ball.position, v, w)
	for d in active_defenders():
		d.on_shot(ball.position, v)
	shots_taken += 1
	flight_time = 0.0
	state = State.MOVING
	hint_label.visible = false
	_update_hud()
	sfx.play("kick", lerpf(-9.0, 0.0, power), lerpf(0.9, 1.12, power))


# ================================================================== Döngü

func _physics_process(delta: float) -> void:
	sfx.set_tension(state == State.AIMING)
	_tick_decision(delta)
	if _crossing:
		_cross_step(delta)
	keeper.update(delta, ball)
	if keeper.holding:
		ball.position = keeper.body.hands_center()
	# Baskı yalnızca karar verme anında sürer (READY): oyuncu oku çekmeye
	# başladığı an rakipler ve öne çıkan kaleci durur.
	var free := state == State.READY
	if free:
		keeper.rush_update(delta, ball.position)
	var bodies := keeper.colliders()
	for d in active_defenders():
		d.update(delta, ball.position, free)
		bodies.append_array(d.colliders())
	ball.bodies = bodies
	if state == State.MOVING or state == State.RESULT:
		ball.step(delta)
	if state == State.MOVING:
		flight_time += delta
		if (touched_post or touched_keeper or touched_defender) and _deflected_away():
			_finish(_miss_outcome())
		else:
			_check_stopped()
	elif state == State.RESULT:
		result_timer -= delta
		if result_timer <= 0.0:
			if not _moment_result_ready("shot", outcome, {"scenario": scenario_id, "touched_keeper": touched_keeper, "blocked": touched_defender, "xg": moment_xg}):
				_prepare_shot()


## Direkten (ya da kaleciden) seken topun kaleye girme şansı kaldı mı?
## Uzaklaşıyorsa ya da gidişi çizgiyi ağzın dışından geçecekse hemen karar ver;
## topun durmasını ya da çizgiyi geçmesini beklemeye gerek yok.
func _deflected_away() -> bool:
	var p := ball.position
	var v := ball.velocity
	if v.z > -0.5:
		return true
	var t := -p.z / v.z
	var x := p.x + v.x * t
	var y := p.y + v.y * t - 0.5 * Ball3D.GRAVITY * t * t
	var margin := Ball3D.RADIUS
	return absf(x) > Stadium3D.GOAL_HALF_W + margin or y > Stadium3D.GOAL_H + margin


func _check_stopped() -> void:
	var p := ball.position
	var out_of_bounds := absf(p.x) > 40.0 or p.z < -6.0 or p.z > 60.0
	var stopped := p.y <= Ball3D.RADIUS + 0.001 and ball.velocity.length() < 0.4
	if out_of_bounds or stopped or flight_time > MAX_FLIGHT_TIME:
		_finish(_miss_outcome())


## Gol olmayan şutun sonucu: kaleci dokunduysa kurtarış, yoksa dışarı.
func _miss_outcome() -> Outcome:
	return Outcome.SAVE if touched_keeper else Outcome.OUT


func _on_crossed_line(inside: bool) -> void:
	if state != State.MOVING:
		return
	_finish(Outcome.GOAL if inside else _miss_outcome())


func _before_contact() -> bool:
	return state == State.READY or state == State.AIMING or state == State.SPIN_SELECT or state == State.KICKING


## Savunmacı vuruştan önce topa ulaştı: top kapıldı, pozisyon bitti.
func _on_tackled(d: Defender3D) -> void:
	if not _before_contact():
		return
	touch_index = -1
	aim_arrow.visible = false
	spin_picker.close()
	hint_label.visible = false
	# Top savunmacının ayağından sahaya doğru seker.
	var away := Vector3(ball.position.x - d.position.x, 0, ball.position.z - d.position.z)
	away = (away.normalized() + Vector3(0, 0, 1.2)).normalized()
	ball.kick(away * 7.0 + Vector3(0, 1.2, 0))
	_finish(Outcome.LOST)


func _on_hit_body(owner: Object, part: int, speed: float, _normal: Vector3) -> void:
	if owner is Defender3D:
		touched_defender = true
		sfx.play("thud", lerpf(-10.0, 0.0, clampf(speed / 25.0, 0.0, 1.0)))
		return
	if owner != keeper:
		return
	touched_keeper = true
	if state == State.MOVING and keeper.can_catch(part, speed):
		ball.moving = false
		ball.velocity = Vector3.ZERO
		ball.spin = Vector3.ZERO
		keeper.hold()
		sfx.play("catch")
		_finish(Outcome.SAVE)
	else:
		sfx.play("glove", lerpf(-8.0, 0.0, clampf(speed / 25.0, 0.0, 1.0)))


func _on_hit_post(speed: float) -> void:
	touched_post = true
	sfx.play("post", lerpf(-12.0, 0.0, clampf(speed / 20.0, 0.0, 1.0)))


func _on_hit_net(point: Vector3, speed: float) -> void:
	stadium.hit_net(point, clampf(speed / 12.0, 0.3, 1.0))
	if speed > 1.0:
		sfx.play("net", -13.0)


# ================================================================== Karar süresi

## Karar süresini başlatır (0: süre yok, çubuk gizli).
func _start_decision(seconds: float) -> void:
	decision_total = seconds
	decision_left = seconds
	_update_timer_bar()


func _stop_decision() -> void:
	decision_total = 0.0
	decision_left = 0.0
	_update_timer_bar()


## Topa dokunmadan önce, nişan alırken ve vuruş noktası seçerken süre akar.
func _decision_running() -> bool:
	return decision_total > 0.0 and (state == State.READY or state == State.AIMING or state == State.SPIN_SELECT)


func _tick_decision(delta: float) -> void:
	if not _decision_running():
		return
	if _cam_tween and _cam_tween.is_running() and not _crossing:
		return   # kamera yerine oturana kadar süre başlamaz
	decision_left -= delta
	_update_timer_bar()
	if decision_left <= 0.0 and not _crossing:
		_decision_expired()


func _update_timer_bar() -> void:
	if timer_back == null:
		return
	var show := decision_total > 0.0 and decision_left > 0.0
	timer_back.visible = show
	if not show:
		return
	var u := clampf(decision_left / decision_total, 0.0, 1.0)
	timer_fill.anchor_right = u
	timer_fill.offset_right = 0.0
	var col := Color("3ccf6a").lerp(Color("f2c230"), clampf((1.0 - u) * 2.0, 0.0, 1.0))
	if u < 0.5:
		col = Color("f2c230").lerp(Color("e5483b"), clampf((0.5 - u) * 2.0, 0.0, 1.0))
	_timer_style.bg_color = col


## Süre bitti: vuruş noktası seçiliyorsa ortadan vurulur; daha karar
## verilmediyse en yakın rakip topu kapar.
func _decision_expired() -> void:
	decision_total = 0.0
	_update_timer_bar()
	if state == State.SPIN_SELECT:
		spin_picker.close()
		_on_contact_picked(Vector2.ZERO)
		return
	var best: Defender3D = null
	var best_d := INF
	for d in active_defenders():
		if d.role == Defender3D.Role.WALL:
			continue
		var dist := Vector2(d.position.x - ball.position.x, d.position.z - ball.position.z).length()
		if dist < best_d:
			best_d = dist
			best = d
	if best != null:
		_on_tackled(best)
	else:
		touch_index = -1
		aim_arrow.visible = false
		_finish(Outcome.LOST)


# ================================================================== Kafa vuruşu

## Kafa topu kamerası: oyuncunun arkasında, ortanın ters tarafına kaymış;
## kale ile ortanın geldiği kanat arasına bakar (ikisi de görünür).
func _header_camera(spot: Vector3) -> Transform3D:
	var flat := Vector3(spot.x, 0, spot.z)
	var to_goal := (Vector3.ZERO - flat).normalized()
	var cross_dir := Vector3(_cross_from.x - spot.x, 0, _cross_from.z - spot.z).normalized()
	var look_dir := (to_goal + cross_dir * 1.2).normalized()
	var target := flat + look_dir * 5.0 + Vector3(0, 1.0, 0)
	var pos := flat - look_dir * 11.0 + Vector3(0, 6.0, 0)
	return Transform3D.IDENTITY.translated(pos).looking_at(target, Vector3.UP)


## Orta kanattan başlar; top oyuncunun kafasına _cross_time saniyede varır.
func _setup_cross(spot: Vector3) -> void:
	var cr: Dictionary = scen.cross
	var side := 1.0 if rng.randf() < 0.5 else -1.0
	var corner := rng.randf() < float(cr.get("corner_chance", 0.0))
	if corner:
		_cross_from = Vector3(side * 33.4, Ball3D.RADIUS, 0.7)
	else:
		_cross_from = Vector3(rng.randf_range(cr.x_abs[0], cr.x_abs[1]) * side, Ball3D.RADIUS, rng.randf_range(cr.z[0], cr.z[1]))
	var to_goal := (Vector3.ZERO - Vector3(spot.x, 0, spot.z)).normalized()
	_cross_to = Vector3(spot.x, HEADER_H, spot.z) + to_goal * 0.25
	_cross_apex = rng.randf_range(cr.apex[0], cr.apex[1])
	# Üst liglerde orta daha sert gelir: karar süresi kısalır.
	_cross_time = rng.randf_range(cr.time[0], cr.time[1]) * (1.0 - 0.04 * (tier - 1))
	if corner:
		_cross_time *= 1.2      # kornerden gelen orta daha uzun yol alır
		_cross_apex += 0.6
	_cross_t = 0.0
	_crossing = true
	_cross_waiting = true
	ball.place(_cross_from)
	ball.position = _cross_from
	# Oyuncu ortanın geldiği yana bakar; kafayı vururken kaleye döner.
	shooter.face(Vector3(_cross_from.x - spot.x, 0, _cross_from.z - spot.z))
	keeper.position_for(Vector3(_cross_to.x, 0, _cross_to.z))
	moment_xg = ShotScenarios.xg(Vector3(_cross_to.x, 0, _cross_to.z), true, false, _header_marker != null, tier)
	# Ortayı yapan arkadaş topun arkasından koşup vurur; top ayak değince çıkar.
	var kick_dir := Vector3(_cross_to.x - _cross_from.x, 0, _cross_to.z - _cross_from.z).normalized()
	var right := kick_dir.cross(Vector3.UP).normalized()
	crosser.visible = true
	crosser.stand(Vector3(_cross_from.x, 0, _cross_from.z) - kick_dir * 1.6 - right * 0.6, kick_dir)
	var gen := _cross_gen
	crosser.start_kick(_plant_position(kick_dir), kick_dir, func() -> void:
		if gen != _cross_gen or not _cross_waiting:
			return
		_cross_waiting = false
		_cross_t = 0.0
		sfx.play("kick", -8.0, 1.0)
		if state == State.READY or state == State.AIMING:
			_start_decision(_cross_time))


## Orta havada: top yay çizerek kafa noktasına gelir. Vardığında karar
## verildiyse kafa vurulur, verilmediyse top savunmaya kalır.
func _cross_step(delta: float) -> void:
	if state == State.MOVING or state == State.RESULT:
		_crossing = false
		return
	if _cross_waiting:
		return
	_cross_t += delta
	var u := clampf(_cross_t / _cross_time, 0.0, 1.0)
	ball.position = _cross_point(u)
	keeper.track(delta, ball.position, 2.5)
	if u < 1.0:
		return
	_crossing = false
	_stop_decision()
	if state == State.KICKING:
		_header_strike()
		return
	# Karar verilmedi: top kafanın üstünden geçer, savunma uzaklaştırır.
	touch_index = -1
	aim_arrow.visible = false
	var v := (_cross_point(1.0) - _cross_point(0.97)) / (_cross_time * 0.03)
	ball.kick(v * 0.8)
	_finish(Outcome.LOST)


func _cross_point(u: float) -> Vector3:
	var p := _cross_from.lerp(_cross_to, u)
	# Yay: uçlar arasında doğrusal yükseklik + ortada tepe.
	var lift := maxf(0.0, _cross_apex - (_cross_from.y + _cross_to.y) * 0.5)
	p.y = lerpf(_cross_from.y, _cross_to.y, u) + 4.0 * lift * u * (1.0 - u)
	return p


## Kafa vuruşu: yön ve güç oyuncudan, sapma şut özelliğinden (kafada daha çok).
## Yanındaki adam hava topunu kazanırsa top uzaklaşır.
func _header_strike() -> void:
	var dir := Vector3(aim_dir.x, 0, aim_dir.z).normalized()
	shooter.face(dir)
	# Sıçrama: gövde öne atılır.
	shooter.set_pose([0.3, -0.9, 0.3, -0.9, 0.2, 0.2, 0.9, 0.9, 0.45, 0.05, 0.05])
	var base_y := shooter.position.y
	var tw := create_tween()
	tw.tween_property(shooter, "position:y", base_y + 0.3, 0.1).set_ease(Tween.EASE_OUT)
	tw.tween_property(shooter, "position:y", base_y, 0.25).set_ease(Tween.EASE_IN)
	ball.position = _cross_to
	var marked := _header_marker != null and _header_marker.is_active()
	if marked and rng.randf() < ShotScenarios.header_duel(tier):
		# Hava topunu savunmacı kazandı: kafayla dışarı uzaklaştırır.
		var away := Vector3(rng.randf_range(-0.5, 0.5), 0, 1.0).normalized()
		ball.kick(away * 11.0 + Vector3.UP * 5.0)
		touched_defender = true
		sfx.play("thud", -6.0)
		_finish(Outcome.LOST)
		return
	moment_xg = ShotScenarios.xg(Vector3(_cross_to.x, 0, _cross_to.z), true, false, marked, tier)
	var sk := skill_kick(dir, attr("sut"), 7.0)
	dir = sk[0]
	var speed := lerpf(HEADER_MIN_SPEED, HEADER_MAX_SPEED, aim_power) * float(sk[1])
	var v := dir * speed
	if dir.z < -0.05:
		# Güçlü kafa daha yükseğe gider; zayıf kafa yere vurup sekebilir.
		var t := minf(-_cross_to.z / (dir.z * speed), 1.4)
		var target_h := lerpf(0.15, 0.75, aim_power) * Stadium3D.GOAL_H
		v.y = (target_h - _cross_to.y + 0.5 * Ball3D.GRAVITY * t * t) / t
	else:
		v.y = 0.5
	ball.kick(v)
	keeper.on_shot(ball.position, v, Vector3.ZERO)
	for d in active_defenders():
		d.on_shot(ball.position, v)
	shots_taken += 1
	flight_time = 0.0
	state = State.MOVING
	aim_arrow.visible = false
	_update_hud()
	sfx.play("kick", -9.0, 1.0)
