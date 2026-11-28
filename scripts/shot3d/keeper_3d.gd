class_name Keeper3D
extends Node3D
## 3D kaleci. Şuttan önce topla iki direk arasındaki açının ortasına geçer
## (açıyı kapatır). Şut çekilince tepki süresi kadar bekler, topun kaleci
## hizasından nereden geçeceğini tahmin eder ve ya ayakta kurtarır (yakın top)
## ya da plonjon yapar. Falsoyu tahminine ancak kısmen katar: kıvrılan şut
## kaleciyi gerçekten şaşırtabilir.
##
## Gövde Pawn3D'dir; çarpışma kapsülleri eklemlerden hesaplanır, yani kaleci
## topu ancak eli/gövdesi gerçekten oradaysa kurtarır.

enum Mode { SET, WAIT, STAND, DIVE, DOWN, HOLD }

# --- Yetenek (ileride kaleci gücüne göre ayarlanacak) ---
@export var reaction := 0.2          # şuttan sonra harekete geçme süresi (sn)
@export var dive_base := 0.26        # plonjonun en kısa süresi
@export var dive_per_m := 0.09       # her metre yana uzanış için ek süre
@export var spin_read := 0.35        # falsonun tahmine katılan oranı (0 = hiç görmez)
@export var catch_speed := 17.0      # bu hızın altındaki toplar tutulabilir (m/sn)

const LINE_OFFSET := 1.0             # kale çizgisinin önünde durduğu mesafe
const REACH := 2.05                  # kollar yukarıdayken ayaktan ele uzaklık
const STAND_RANGE := 0.7             # bu kadar yakın top için plonjona gerek yok
const DOWN_TIME := 0.35
const SHUFFLE_SPEED := 3.5         # yan adımlarla yer değiştirme hızı (m/sn)
const EXTEND_HOLD := 0.22          # tam uzanmış halde havada kalma süresi

# Pozlar: Pawn3D sırası (uyluk/diz sol-sağ, kollar öne/yana, eğim, bacak yana)
const POSE_SET := [0.35, -0.7, 0.35, -0.7, 0.55, 0.55, 0.45, 0.45, 0.22, 0.12, 0.12]
const POSE_DIVE := [0.3, -0.4, 0.9, -1.2, 0.15, 0.15, 2.85, 2.85, 0.0, 0.1, 0.25]
const POSE_LOW := [1.0, -2.0, 1.0, -2.0, 0.45, 0.45, 0.04, 0.04, 0.75, -0.04, -0.04]
const POSE_CHEST := [0.25, -0.5, 0.25, -0.5, 1.35, 1.35, 0.15, 0.15, 0.15, 0.1, 0.1]
## Topu göğsünde tutarken: kollar önde ve içe dönük, eldivenler topun iki yanında.
const POSE_HOLD := [0.2, -0.4, 0.2, -0.4, 1.15, 1.15, -0.2, -0.2, 0.2, 0.08, 0.08]
const POSE_HIGH := [0.0, -0.2, 0.0, -0.2, 0.3, 0.3, 2.9, 2.9, -0.05, 0.05, 0.05]

var body: Pawn3D
var mode := Mode.SET
var home := Vector3.ZERO
var touched := false
var holding := false                 # top kalecinin elinde
var _pose_cur: Array = POSE_SET.duplicate()
var _hold_from: Array = []
var _hold_t := 0.0

var _t := 0.0
var _duration := 0.3
var _side := 1.0                     # yerel X'te plonjon yönü (+1 kalecinin sağı)
var _shift := 0.0                    # yerel X'te yana kayma
var _lift := 0.0
var _roll := 0.0
var _stand_pose := POSE_CHEST
var _ball_pos := Vector3.ZERO
var _ball_vel := Vector3.ZERO
var _ball_spin := Vector3.ZERO
## Serbest vuruşta baraj yakın direği kapatır, kaleci uzak direğe bu kadar kayar.
var far_bias := 0.0
## Kontrada topa doğru çıkış hızı (0 = çıkmaz) ve kaleden en fazla uzaklaşma.
var rush_speed := 0.0
var rush_max := 0.0
var _line_point := Vector3.ZERO
## Kale çizgisinin önünde durduğu mesafe (penaltıda çizgide).
var line_offset := LINE_OFFSET
## Penaltı: vuruş anında bir köşe tahmin edip tepki beklemeden atlama olasılığı.
var guess_chance := 0.0
## Bitirişte kurtarış planlandıysa eldiven/kol erişimine eklenen pay (m).
var reach_bonus := 0.0
## Lige göre kalıcı uzanma payı (el/kol/gövde kapsülleri), set_level ayarlar.
var base_reach := 0.0
var _rng := RandomNumberGenerator.new()
var target := Vector3.ZERO           # tahmin edilen kesişme noktası (hata ayıklama/test için)


## Forma rengi (sahneye eklenmeden önce verilir; iki takımla çakışmasın).
var kit_color := Color("ff8a1f")
var shirt_name := ""


func _ready() -> void:
	_rng.randomize()
	var k := {"shirt": kit_color, "shorts": Color("1d1d1d"), "socks": kit_color, "trim": kit_color.darkened(0.35),
		"pattern": "plain", "text": ClubData.text_color(kit_color)}
	body = Pawn3D.new().setup_kit(k, 1, shirt_name, {}, Color("e9f25a"))
	add_child(body)
	body.set_pose(POSE_SET)


## Topa göre açıyı kapatan nokta (top ile iki direk arasındaki açının ortası).
func home_for(ball_pos: Vector3) -> Vector3:
	var b := Vector3(ball_pos.x, 0, ball_pos.z)
	var to_l := (Vector3(-Stadium3D.GOAL_HALF_W, 0, 0) - b).normalized()
	var to_r := (Vector3(Stadium3D.GOAL_HALF_W, 0, 0) - b).normalized()
	var bis := (to_l + to_r).normalized()
	var x := b.x
	if bis.z < -0.01:
		var t := (line_offset - b.z) / bis.z
		x = b.x + bis.x * t
	x -= signf(b.x) * far_bias
	return Vector3(clampf(x, -Stadium3D.GOAL_HALF_W + 0.5, Stadium3D.GOAL_HALF_W - 0.5), 0, line_offset)


## Top yeni yere konunca: açıyı kapatan noktaya geç, topa dön.
func position_for(ball_pos: Vector3) -> void:
	var b := Vector3(ball_pos.x, 0, ball_pos.z)
	home = home_for(ball_pos)
	_line_point = home
	position = home
	reach_bonus = 0.0
	var face := b - home
	face.y = 0.0
	if face.length() > 0.01:
		basis = Basis.looking_at(face.normalized(), Vector3.UP)
	_reset_body()


## Kaleci kalitesi lige göre: uzanma, falsoyu okuma, plonjon çıkışı, tutuş.
## 1. ligde bile eskisinden güçlü; 5. ligde belirgin şekilde daha iyi.
func set_level(tier: int) -> void:
	var k := float(tier - 1)
	base_reach = 0.04 + 0.008 * k
	spin_read = 0.45 + 0.04 * k
	dive_base = 0.245 - 0.006 * k
	catch_speed = 18.0 + 0.5 * k


## Lig/sahne ayarları.
func configure(react: float, dive_m: float, bias: float, rush: float, rush_limit: float,
		line := LINE_OFFSET, guess := 0.0) -> void:
	line_offset = line
	guess_chance = guess
	reaction = react
	dive_per_m = dive_m
	far_bias = bias
	rush_speed = rush
	rush_max = rush_limit


## Top hareket ederken (pas/orta) yerini topa göre yavaşça günceller.
func track(delta: float, ball_pos: Vector3, speed := 3.5) -> void:
	if mode != Mode.SET:
		return
	var before := position
	position = position.move_toward(home_for(ball_pos), speed * delta)
	home = position
	_line_point = home
	var face := Vector3(ball_pos.x - position.x, 0, ball_pos.z - position.z)
	if face.length() > 0.01:
		basis = Basis.looking_at(face.normalized(), Vector3.UP)
	_move_visual(position - before, delta)


## Ortayı karşılamak için verilen noktaya koşar (yüksek top: kollar yukarı).
func run_to_claim(delta: float, point: Vector3, speed := 5.0) -> void:
	position = position.move_toward(Vector3(point.x, 0, point.z), speed * delta)
	home = position
	_blend(POSE_SET, POSE_HIGH, 1.0)


## Kontra: şut çekilene kadar topa doğru çıkıp açıyı daraltır.
func rush_update(delta: float, ball_pos: Vector3) -> void:
	if rush_speed <= 0.0 or mode != Mode.SET:
		return
	var b := Vector3(ball_pos.x, 0, ball_pos.z)
	var to_ball := b - _line_point
	var out := clampf(to_ball.length() - 3.5, 0.0, rush_max)
	var goal_pos := _line_point + to_ball.normalized() * out
	var before := position
	position = position.move_toward(goal_pos, rush_speed * delta)
	home = position
	var face := b - position
	if face.length() > 0.01:
		basis = Basis.looking_at(face.normalized(), Vector3.UP)
	_move_visual(position - before, delta)


func _reset_body() -> void:
	mode = Mode.SET
	touched = false
	holding = false
	_t = 0.0
	body.position = Vector3.ZERO
	body.rotation = Vector3.ZERO
	_pose_cur = POSE_SET.duplicate()
	body.set_pose(POSE_SET)
	body.play_visual("gk_idle", 1.0, 0.25)


## Hazır bekleyişte yer değiştirirken görsel: yana kayıyorsa yan adım, öne çıkıyorsa
## koşu, duruyorsa bekleme klibi. moved: bu karede kat edilen yol (dünya).
func _move_visual(moved: Vector3, delta: float) -> void:
	if mode != Mode.SET or delta <= 0.0:
		return
	var v := moved / delta
	var side := v.dot(basis.x)                 # yerel sağa (+)
	var fwd := v.dot(-basis.z)
	if absf(side) > 0.4 and absf(side) >= absf(fwd):
		var clip := "gk_right" if side > 0.0 else "gk_left"
		body.play_visual(clip, clampf(absf(side) / PawnModel.SIDESTEP_SPEED[clip], 0.5, 1.8), 0.15)
	elif fwd > 0.6:
		body.play_visual("jog", clampf(fwd / PawnModel.JOG_SPEED, 0.6, 1.8), 0.15)
	else:
		body.play_visual("gk_idle", 1.0, 0.3)


## Şut çekildi.
func on_shot(ball_pos: Vector3, vel: Vector3, w: Vector3) -> void:
	_ball_pos = ball_pos
	_ball_vel = vel
	_ball_spin = w
	mode = Mode.WAIT
	_t = 0.0
	if guess_chance > 0.0 and _rng.randf() < guess_chance:
		# Penaltı kalecisi gibi: köşe seç, beklemeden at (doğru tahminse kurtarır).
		var side := 1.0 if _rng.randf() < 0.5 else -1.0
		var guess := Vector3(side * _rng.randf_range(1.6, 2.9), _rng.randf_range(0.3, 1.6), home.z)
		var arrival := maxf(0.0, (ball_pos.z - home.z) / maxf(1.0, -vel.z))
		_decide(guess, arrival)
		_t = 0.0  # tahmin edilen atlayış hemen başlar


## Kalecinin hizasında (z = home.z) topun nereden geçeceği tahmini.
## Hava direncini yok sayar, falsonun yalnızca spin_read kadarını görür.
func predict(ball_pos: Vector3, vel: Vector3, w: Vector3) -> Vector3:
	if vel.z > -0.5:
		return Vector3(ball_pos.x, ball_pos.y, home.z)
	var t := (ball_pos.z - home.z) / -vel.z
	var curl := w.cross(vel) * Ball3D.MAGNUS * spin_read
	var x := ball_pos.x + vel.x * t + 0.5 * curl.x * t * t
	var y := ball_pos.y + vel.y * t + 0.5 * (curl.y - Ball3D.GRAVITY) * t * t
	return Vector3(x, maxf(y, Ball3D.RADIUS), home.z)


func update(delta: float, ball: Ball3D) -> void:
	_t += delta
	match mode:
		Mode.WAIT:
			if _t >= reaction:
				# Tepki anında topun o anki durumundan tahmin (kalecinin gördüğü).
				_decide(predict(ball.position, ball.velocity, ball.spin), _arrival_time(ball))
		Mode.STAND:
			var u := clampf(_t / _duration, 0.0, 1.0)
			var e := 1.0 - (1.0 - u) * (1.0 - u)
			body.position = Vector3(_shift * e, _lift * sin(u * PI * 0.85), 0)
			_blend(POSE_SET, _stand_pose, e)
		Mode.DIVE:
			var u := clampf(_t / _duration, 0.0, 1.0)
			var e := 1.0 - (1.0 - u) * (1.0 - u)
			body.position = Vector3(_shift * e, _lift * sin(e * PI * 0.5), 0)
			body.rotation = Vector3(0, 0, -_side * _roll * e)
			_blend(POSE_SET, POSE_DIVE, minf(1.0, u * 1.6))
			if _t >= _duration + EXTEND_HOLD:
				mode = Mode.DOWN
				_t = 0.0
		Mode.DOWN:
			# Yere düşüş: gövde yataylaşır, yükseklik sıfırlanır.
			var u := clampf(_t / DOWN_TIME, 0.0, 1.0)
			var roll := lerpf(_roll, PI * 0.5 - 0.12, u * u)
			body.rotation = Vector3(0, 0, -_side * roll)
			body.position = Vector3(_shift, lerpf(_lift, 0.18, u * u), 0)
		Mode.HOLD:
			pass
	if holding:
		# Kollar topu kavrayacak şekilde göğse toplanır (plonjonda yere inerken de).
		_hold_t += delta
		var u := clampf(_hold_t / 0.15, 0.0, 1.0)
		var p := []
		for i in POSE_HOLD.size():
			p.append(lerpf(_hold_from[i], POSE_HOLD[i], u))
		body.set_pose(p)


## Topun kaleci hizasına varmasına kalan süre.
func _arrival_time(ball: Ball3D) -> float:
	if ball.velocity.z > -0.5:
		return 0.0
	return maxf(0.0, (ball.position.z - home.z) / -ball.velocity.z)


func _decide(p: Vector3, arrival := 0.0) -> void:
	target = p
	var local := to_local(Vector3(p.x, 0, p.z))
	var dx := local.x                         # kalecinin yerel sağı (+)
	var h := p.y
	_t = 0.0
	# Yakın top ya da yürüyerek yetişilecek kadar yavaş top: plonjon yok, ayakta karşıla.
	var walk_time := maxf(0.0, arrival - 0.05)
	var on_foot := absf(dx) < STAND_RANGE or absf(dx) / SHUFFLE_SPEED < walk_time
	if on_foot and h < 2.15:
		mode = Mode.STAND
		_shift = dx
		_duration = clampf(absf(dx) / SHUFFLE_SPEED, 0.16, maxf(0.16, walk_time))
		_lift = clampf(h - 1.85, 0.0, 0.4)
		_stand_pose = POSE_LOW if h < 0.5 else (POSE_HIGH if h > 1.55 else POSE_CHEST)
		return
	mode = Mode.DIVE
	_side = signf(dx)
	var tx := absf(dx)
	_shift = _side * clampf(tx - 1.55, 0.25, 1.45)
	_lift = clampf((h - 0.9) * 0.45, 0.0, 0.5)
	var rem := tx - absf(_shift)
	_roll = clampf(atan2(rem, maxf(0.15, h - _lift)), 0.35, 1.45)
	_duration = dive_base + dive_per_m * tx
	# Zamanlama: plonjon topun gelişiyle bitecek şekilde başlar; vakit yoksa hemen.
	_t = -maxf(0.0, arrival - _duration - 0.03)


## Top çarptı: tutabilir mi?
func can_catch(part: int, speed: float) -> bool:
	if part == Pawn3D.Part.HEAD:
		return false
	if mode == Mode.DIVE or mode == Mode.DOWN:
		# Plonjonda yalnızca ele/kola/gövdeye gelen yavaşça top tutulur.
		return part != Pawn3D.Part.LEG and speed < catch_speed * 0.6
	# Ayaktayken (alçak topu bacakla da toplayarak) tutar.
	return speed < (catch_speed if part != Pawn3D.Part.LEG else catch_speed * 0.7)


func hold() -> void:
	holding = true
	_hold_from = _pose_cur.duplicate()
	_hold_t = 0.0
	if mode == Mode.DIVE:
		# Plonjonda tuttuysa topla birlikte yere iner.
		mode = Mode.DOWN
		_t = 0.0
	elif mode != Mode.DOWN:
		mode = Mode.HOLD


func colliders() -> Array:
	var out := body.colliders(self, {Pawn3D.Part.HAND: 0.3, Pawn3D.Part.ARM: 0.35, Pawn3D.Part.TORSO: 0.4, Pawn3D.Part.LEG: 0.35})
	var extra := reach_bonus + base_reach
	if extra > 0.0:
		for c: Array in out:
			if c[4] == Pawn3D.Part.HAND or c[4] == Pawn3D.Part.ARM:
				c[2] = float(c[2]) + extra
			elif c[4] == Pawn3D.Part.TORSO:
				c[2] = float(c[2]) + extra * 0.5
	return out


## Tepki beklemeden verilen noktaya atlar (zarla belirlenen bitiriş: gol
## planlandıysa yanlış köşeye, kurtarış planlandıysa topun gittiği yere).
func dive_to(p: Vector3, arrival: float) -> void:
	_t = 0.0
	_decide(Vector3(p.x, p.y, home.z), arrival)
	_t = maxf(_t, -0.05)


func _blend(a: Array, b: Array, u: float) -> void:
	var p := []
	for i in a.size():
		p.append(lerpf(a[i], b[i], u))
	_pose_cur = p
	body.set_pose(p)
