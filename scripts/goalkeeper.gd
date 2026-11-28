class_name Goalkeeper
extends Node2D
## Kaleci.
## Çizim ve çarpışma aynı gövde parçalarından (kapsüllerden) üretilir:
## top ekranda görülen gövdeye veya eldivene değerse kurtarış sayılır.
##
## Hareket akışı:
##   IDLE    : topun açısına göre yer tutar, küçük adımlarla kıpırdar,
##             oyuncu nişan alırken çömelip parmak uçlarında yaylanır.
##   REACT   : şuttan sonra tepki gecikmesi.
##   SHUFFLE : yavaş şutta önce yan adımlarla topa yaklaşır.
##   DIVE    : uzanır; yüksek topta havalanır.
##   LAND    : yere düşer, biraz kayar.
##   SET     : üstüne gelen topu karşılar / tutar.
##   RECOVER : ayağa kalkar.

## Uzanıştan sonra yere değdiği an (ses için).
signal landed

enum Mode { IDLE, REACT, SHUFFLE, DIVE, LAND, SET, RECOVER }

# Gövde parçalarının _parts() içindeki sırası
enum Part { THIGH_L, THIGH_R, SHIN_L, SHIN_R, SHORTS, TORSO, ARM_L, ARM_R, GLOVE_L, GLOVE_R, HEAD }

@export_group("Hamle")
## Uzanma sırasında yana kayma hızı.
@export_range(50.0, 1500.0, 10.0, "suffix:px/s") var dive_speed := 340.0
## Şut çıktıktan sonra kalecinin harekete geçmesine kadar geçen ortalama süre.
@export_range(0.0, 1.0, 0.01, "suffix:s") var reaction_delay := 0.2
## Tepki süresine her şutta eklenen rastgele sapma (±).
@export_range(0.0, 0.3, 0.01, "suffix:s") var reaction_variance := 0.05
## Uzanırken kolların normal boyuna eklenen uzama (eldiven menzili).
@export_range(0.0, 150.0, 1.0, "suffix:px") var reach := 15.0
## Uzanışta gövde merkezinin yana gidebileceği en uzun mesafe.
@export_range(0.0, 400.0, 1.0, "suffix:px") var max_dive_distance := 150.0
## Ayakta duruştan tam uzanışa geçiş süresi.
@export_range(0.05, 1.0, 0.01, "suffix:s") var dive_duration := 0.3
## Yüksek toplarda en fazla ne kadar havalanabileceği.
@export_range(0.0, 80.0, 1.0, "suffix:px") var max_jump := 40.0
## Topun nereye gideceğini tahmin ederken yapılan rastgele hata (±).
@export_range(0.0, 80.0, 1.0, "suffix:px") var prediction_error := 14.0

@export_group("Yer tutma")
## Yan adımlarla (ve yeni pozisyona geçerken) yürüme hızı.
@export_range(0.0, 600.0, 1.0, "suffix:px/s") var shuffle_speed := 200.0
## Şut öncesi küçük kıpırdanmaların hızı.
@export_range(0.0, 300.0, 1.0, "suffix:px/s") var idle_speed := 60.0
## Şut öncesi yer tuttuğu noktadan en fazla ne kadar kıpırdayacağı.
@export_range(0.0, 150.0, 1.0, "suffix:px") var idle_range := 12.0

@export_group("Tutma ve kalkış")
## Bu hızdan yavaş, gövdeye/eldivene gelen top tutulur; daha hızlısı çelinir.
@export_range(0.0, 3000.0, 10.0, "suffix:px/s") var catch_speed := 1500.0
## Yerden kalkıp hazır duruşa dönme süresi.
@export_range(0.1, 2.0, 0.01, "suffix:s") var recover_duration := 0.5

@export_group("Renkler")
@export var jersey_color := Color("ff8c1a")
@export var jersey_trim := Color("1b1b1b")
@export var shorts_color := Color("1b1b1b")
@export var sock_color := Color("ff8c1a")
@export var glove_color := Color("b8ff2e")
@export var skin_color := Color("d9a074")
@export var hair_color := Color("2a1a10")

# Gövde ölçüleri (yerel koordinat, orijin = kalça, yukarı = -y)
const LEG := 30.0
const TORSO := 32.0
const TORSO_R := 12.0
const HEAD_R := 10.0
const LIMB_R := 5.0
const ARM := 26.0
const GLOVE_R := 8.0
const CROUCH := 6.0
const LAND_ANGLE := 86.0
const OUTLINE := Color(0.05, 0.05, 0.08, 0.9)
const BOOT_COLOR := Color("101010")

var ground_y := 0.0
var home_x := 0.0
var min_x := 0.0
var max_x := 0.0
var body_x := 0.0
var mode := Mode.IDLE
var holding := false
var rng := RandomNumberGenerator.new()

var _idle_target := 0.0
var _idle_timer := 0.0
var _react_timer := 0.0
var _shuffle_timer := 0.0
var _target_x := 0.0
var _dive_start_x := 0.0
var _dive_dir := 0.0
var _dive_t := 0.0
var _land_t := 0.0
var _dive_angle := 1.4
var _dive_lift := 0.0
var _set_t := 0.0
var _set_height := 40.0
var _crouch := 0.0
var _alert := false
var _step_phase := 0.0
var _bob_time := 0.0


func setup(line_y: float, left_limit: float, right_limit: float) -> void:
	ground_y = line_y
	min_x = left_limit
	max_x = right_limit
	body_x = clampf(body_x, min_x, max_x)
	_apply_pose()


## Topun yerine göre kalecinin yer tutacağı nokta.
func set_home(x: float) -> void:
	home_x = clampf(x, min_x, max_x)
	_idle_target = home_x


## Kaleciyi anında hazır duruşa ve yerine koyar (oyun başı / Tekrar Oyna).
func reset_keeper() -> void:
	mode = Mode.IDLE
	body_x = home_x
	_idle_target = home_x
	_idle_timer = 0.4
	_dive_dir = 0.0
	_dive_t = 0.0
	_land_t = 0.0
	_dive_lift = 0.0
	_set_t = 0.0
	_crouch = 0.0
	_step_phase = 0.0
	holding = false
	_apply_pose()
	queue_redraw()


## Yerden kalkıp yeni pozisyonuna yürümeye başlar.
func start_recover() -> void:
	if mode == Mode.IDLE or mode == Mode.RECOVER:
		return
	mode = Mode.RECOVER
	_dive_lift = 0.0


func is_ready_for_shot() -> bool:
	return mode == Mode.IDLE


func is_diving() -> bool:
	return mode == Mode.DIVE or mode == Mode.LAND


func start_reaction() -> void:
	mode = Mode.REACT
	_react_timer = maxf(0.0, reaction_delay + rng.randf_range(-reaction_variance, reaction_variance))


func hold_ball() -> void:
	holding = true


## prediction: x = topun kaleci hizasına varacağı yatay konum, y = o andaki ekran
## yüksekliği, z = varış süresi (sn), w = 1 ise top kaleciye doğru geliyor.
func update_keeper(delta: float, prediction: Vector4, alert: bool) -> void:
	_alert = alert
	_bob_time += delta
	var wants_crouch := alert or mode == Mode.REACT or mode == Mode.SHUFFLE or mode == Mode.SET
	_crouch = move_toward(_crouch, 1.0 if wants_crouch else 0.0, delta * 6.0)
	match mode:
		Mode.IDLE:
			var far := absf(home_x - body_x) > idle_range + 2.0
			if far:
				_idle_target = home_x
			else:
				_idle_timer -= delta
				if _idle_timer <= 0.0:
					_idle_target = home_x + rng.randf_range(-idle_range, idle_range)
					_idle_timer = rng.randf_range(0.5, 1.0)
			_walk(_idle_target, shuffle_speed if far else idle_speed, delta)
		Mode.REACT:
			_react_timer -= delta
			if _react_timer <= 0.0:
				_decide(prediction)
		Mode.SHUFFLE:
			_shuffle_timer -= delta
			_walk(_target_x, shuffle_speed, delta)
			if absf(_target_x - body_x) < TORSO_R + 12.0:
				mode = Mode.SET
			elif _shuffle_timer <= 0.0:
				_start_dive()
		Mode.DIVE:
			_dive_t = minf(1.0, _dive_t + delta / dive_duration)
			body_x = move_toward(body_x, _target_x, dive_speed * delta)
			body_x = clampf(body_x, _dive_start_x - max_dive_distance, _dive_start_x + max_dive_distance)
			if _dive_t >= 1.0:
				mode = Mode.LAND
				_land_t = 0.0
				landed.emit()
		Mode.LAND:
			_land_t = minf(1.0, _land_t + delta / 0.25)
			body_x += _dive_dir * dive_speed * 0.2 * (1.0 - _land_t) * delta  # yerde kısa kayma
		Mode.SET:
			_set_t = minf(1.0, _set_t + delta / 0.12)
			if not holding:
				_walk(_target_x, shuffle_speed, delta)
		Mode.RECOVER:
			var k := delta / recover_duration
			_dive_t = maxf(0.0, _dive_t - k)
			_land_t = maxf(0.0, _land_t - k * 1.5)
			_set_t = maxf(0.0, _set_t - k * 2.0)
			if _dive_t <= 0.0 and _land_t <= 0.0 and _set_t <= 0.0:
				mode = Mode.IDLE
				_dive_dir = 0.0
				holding = false
	body_x = clampf(body_x, min_x, max_x)
	_apply_pose()
	queue_redraw()


func _walk(target: float, speed: float, delta: float) -> void:
	var before := body_x
	body_x = move_toward(body_x, target, speed * delta)
	if absf(before - body_x) > 0.01:
		_step_phase += delta * (9.0 + speed * 0.04)
	else:
		_step_phase = move_toward(_step_phase, roundf(_step_phase / PI) * PI, delta * 8.0)


func _decide(prediction: Vector4) -> void:
	if prediction.w < 0.5:
		mode = Mode.SET
		_target_x = body_x
		return
	_target_x = clampf(prediction.x + rng.randf_range(-prediction_error, prediction_error), min_x, max_x)
	_set_height = prediction.y
	# Alçak top: yere yatay uzanış. Yüksek top: daha dik uzanış ve sıçrama.
	var body_h := LEG + TORSO + 2.0 * HEAD_R
	_dive_angle = deg_to_rad(lerpf(84.0, 45.0, clampf(prediction.y / body_h, 0.0, 1.0)))
	_dive_lift = clampf(prediction.y - 45.0, 0.0, max_jump)
	if absf(_target_x - body_x) < TORSO_R + 12.0:
		mode = Mode.SET
		return
	# Top yavaşsa önce yan adımlarla yaklaş, uzanışı topun varışına denk getir.
	var lead := prediction.z - dive_duration * 0.8
	if lead > 0.05:
		mode = Mode.SHUFFLE
		_shuffle_timer = lead
	else:
		_start_dive()


func _start_dive() -> void:
	var d := _target_x - body_x
	if absf(d) < 1.0:
		mode = Mode.SET
		return
	mode = Mode.DIVE
	_dive_dir = signf(d)
	_dive_start_x = body_x
	_dive_t = 0.0
	_land_t = 0.0


func _ease() -> float:
	return 1.0 - pow(1.0 - _dive_t, 3.0)


func _apply_pose() -> void:
	var e := _ease()
	var air := sin(PI * 0.5 * e) * (1.0 - _land_t)
	var base := lerpf(LEG - _crouch * CROUCH, LEG * 0.55, e)
	base = lerpf(base, LEG * 0.42, _land_t)
	var bob := 0.0
	if _alert and mode == Mode.IDLE:
		bob = absf(sin(_bob_time * 9.0)) * 2.5  # parmak uçlarında yaylanma
	position = Vector2(body_x, ground_y - base - _dive_lift * air - bob)
	var angle := lerpf(_dive_angle * e, deg_to_rad(LAND_ANGLE), _land_t)
	rotation = _dive_dir * angle


func _hands() -> Array[Vector2]:
	var e := _ease()
	var c := _crouch
	var ready_l := Vector2(-28.0, -TORSO * 0.5).lerp(Vector2(-32.0, -TORSO * 0.32), c)
	var ready_r := Vector2(28.0, -TORSO * 0.5).lerp(Vector2(32.0, -TORSO * 0.32), c)
	# Karşılama: eller topun geleceği yüksekliğe iner/çıkar (alçak topu kucaklar).
	var pelvis_h := ground_y - position.y
	var set_y := clampf(pelvis_h - _set_height, -TORSO - 6.0, LEG * 0.5)
	var set_l := Vector2(-9.0, set_y)
	var set_r := Vector2(9.0, set_y)
	if holding:
		set_l = Vector2(-8.0, -TORSO * 0.55)
		set_r = Vector2(8.0, -TORSO * 0.55)
	var dive_y := -TORSO - ARM - reach
	var hand_l := ready_l.lerp(set_l, _set_t).lerp(Vector2(-6.0, dive_y), e)
	var hand_r := ready_r.lerp(set_r, _set_t).lerp(Vector2(6.0, dive_y), e)
	return [hand_l, hand_r]


## Gövde parçaları: [a, b, yarıçap, renk], sıra Part ile aynı.
## Hem çizim hem çarpışma bunu kullanır.
func _parts() -> Array:
	var e := _ease()
	var stand := 1.0 - e
	var lift_l := maxf(0.0, sin(_step_phase)) * 5.0 * stand
	var lift_r := maxf(0.0, -sin(_step_phase)) * 5.0 * stand
	var spread := 10.0 + _crouch * 4.0
	# Kalça çömelince alçalır; ayaklar zeminde kalsın diye bacak boyu kısalır.
	var foot_y := LEG - _crouch * CROUCH * stand
	var foot_l := Vector2(-spread, foot_y - lift_l).lerp(Vector2(-4.0, LEG + 2.0), e)
	var foot_r := Vector2(spread, foot_y - lift_r).lerp(Vector2(5.0, LEG), e)
	# Çömelince dizler dışa kırılır; uzanışta bacaklar düzleşir.
	var knee_out := (3.0 + _crouch * 6.0) * stand
	var knee_l := Vector2(-6.0, 2.0).lerp(foot_l, 0.5) + Vector2(-knee_out, -_crouch * 2.0 * stand)
	var knee_r := Vector2(6.0, 2.0).lerp(foot_r, 0.5) + Vector2(knee_out, -_crouch * 2.0 * stand)
	var shoulder_l := Vector2(-(TORSO_R - 1.0), -TORSO + 7.0)
	var shoulder_r := Vector2(TORSO_R - 1.0, -TORSO + 7.0)
	var hands := _hands()
	var head := Vector2(0.0, -TORSO - HEAD_R + 1.0)
	return [
		[Vector2(-6.0, 2.0), knee_l, LIMB_R + 1.5, skin_color],
		[Vector2(6.0, 2.0), knee_r, LIMB_R + 1.5, skin_color],
		[knee_l, foot_l, LIMB_R + 0.5, sock_color],
		[knee_r, foot_r, LIMB_R + 0.5, sock_color],
		[Vector2(-6.0, 0.0), Vector2(6.0, 0.0), 9.0, shorts_color],
		[Vector2(0.0, -6.0), Vector2(0.0, -TORSO + TORSO_R), TORSO_R, jersey_color],
		[shoulder_l, hands[0], LIMB_R, jersey_color],
		[shoulder_r, hands[1], LIMB_R, jersey_color],
		[hands[0], hands[0], GLOVE_R, glove_color],
		[hands[1], hands[1], GLOVE_R, glove_color],
		[head, head, HEAD_R, skin_color],
	]


## Birden çok parçaya değiyorsa önce eldivenler, sonra gövde sayılır.
const HIT_PRIORITY := [Part.GLOVE_L, Part.GLOVE_R, Part.TORSO, Part.ARM_L, Part.ARM_R, Part.HEAD,
	Part.SHORTS, Part.THIGH_L, Part.THIGH_R, Part.SHIN_L, Part.SHIN_R]


## Ana sahne koordinatındaki bir daire (top) kalecinin hangi parçasına değiyor?
## Değmiyorsa -1.
func hit_part(center: Vector2, radius: float) -> int:
	var local := transform.affine_inverse() * center
	var parts := _parts()
	for i: int in HIT_PRIORITY:
		var p: Array = parts[i]
		var q := Geometry2D.get_closest_point_to_segment(local, p[0], p[1])
		if local.distance_to(q) <= float(p[2]) + radius:
			return i
	return -1


func hits_circle(center: Vector2, radius: float) -> bool:
	return hit_part(center, radius) >= 0


## İki eldivenin ortası (ana sahne koordinatında): tutulan top burada durur.
func hands_global() -> Vector2:
	var hands := _hands()
	return transform * ((hands[0] + hands[1]) * 0.5)


func _draw() -> void:
	var e := _ease()
	# Zemindeki gölge (üst düğüm koordinatında çizilir); havalanınca küçülür.
	var air := sin(PI * 0.5 * e) * (1.0 - _land_t)
	var shrink := 1.0 - clampf(_dive_lift * air / 80.0, 0.0, 0.4)
	var shadow_pos := Vector2(body_x + _dive_dir * e * 18.0, ground_y + 2.0)
	var shadow_size := Vector2((20.0 + 40.0 * e) * shrink, 6.0 * shrink)
	draw_set_transform_matrix(transform.affine_inverse() * Transform2D(0.0, shadow_size, 0.0, shadow_pos))
	draw_circle(Vector2.ZERO, 1.0, Color(0, 0, 0, 0.28 * shrink))
	draw_set_transform_matrix(Transform2D.IDENTITY)

	var parts := _parts()
	# Önce tüm dış hatlar, sonra dolgular: tek parça net bir siluet verir.
	for p: Array in parts:
		_capsule(p[0], p[1], p[2] + 2.0, OUTLINE)
	for p: Array in parts:
		_capsule(p[0], p[1], p[2], p[3])

	# Şort paçaları, krampon
	for i in [Part.THIGH_L, Part.THIGH_R]:
		var hip: Vector2 = parts[i][0]
		var knee: Vector2 = parts[i][1]
		draw_line(hip, hip.lerp(knee, 0.45), shorts_color, (LIMB_R + 2.5) * 2.0)
	for i in [Part.SHIN_L, Part.SHIN_R]:
		var foot: Vector2 = parts[i][1]
		draw_circle(foot + Vector2(0, 3), 5.5, BOOT_COLOR)
	# Forma detayı: göğüs bandı ve numara
	draw_line(Vector2(-TORSO_R + 1.0, -17.0), Vector2(TORSO_R - 1.0, -17.0), jersey_trim, 3.0)
	draw_string(ThemeDB.fallback_font, Vector2(-8.0, -2.0), "1", HORIZONTAL_ALIGNMENT_CENTER, 16.0, 13, jersey_trim)
	# Eldiven bileklikleri ve parlama
	for i in [Part.GLOVE_L, Part.GLOVE_R]:
		var hand: Vector2 = parts[i][0]
		var arm_from: Vector2 = parts[i - 2][0]
		var cuff := hand + (arm_from - hand).limit_length(GLOVE_R)
		draw_circle(cuff, 3.0, Color.WHITE)
		draw_circle(hand + Vector2(-2.5, -2.5), 2.5, Color(1, 1, 1, 0.6))
	# Saç
	var head: Vector2 = parts[Part.HEAD][0]
	draw_arc(head, HEAD_R - 2.0, PI * 1.05, PI * 1.95, 10, hair_color, 5.0)


func _capsule(a: Vector2, b: Vector2, r: float, c: Color) -> void:
	if a.distance_squared_to(b) > 0.01:
		draw_line(a, b, c, r * 2.0)
		draw_circle(b, r, c)
	draw_circle(a, r, c)
