class_name Defender3D
extends Node3D
## 3D savunmacı. Roller:
##   BLOCK: yerinde durur, açıyı kapatır; şut çekilince top yakınından geçecekse
##          tepki süresinden sonra yana atılıp bacağını/gövdesini topun yoluna koyar.
##   PRESS: oyuncu nişan alırken topa doğru yürür (baskı). can_tackle kapalıysa
##          belli mesafede durur; açıksa topa ulaşınca topu kapar (tackled sinyali).
##   CHASE: kontrada arkadan kovalar; PRESS gibi ama daha hızlı ve hep kapabilir.
##   WALL:  serbest vuruş barajı; şut anında zıplar.
## Kollar her zaman geride: elle oynamamak için (gerçek savunmacılar gibi).

enum Role { BLOCK, PRESS, CHASE, WALL }
enum Mode { IDLE, WALK, LUNGE, RECOVER, TACKLE }

## Topa ulaşıp kaptı (yalnızca can_tackle açıkken).
signal tackled(defender: Defender3D)

@export var reaction := 0.2           # şuttan sonra harekete geçme süresi
@export var lunge_reach := 0.55       # yana atılarak yetişebildiği mesafe (m)
@export var press_speed := 1.4        # baskı yürüyüşü hızı (m/sn)
@export var press_stop := 2.0         # topa bu kadar yaklaşınca durur (kapamıyorsa)
@export var can_tackle := false       # topa ulaşınca kapabilir mi

const TACKLE_REACH := 0.75            # topa bu kadar yaklaşan savunmacı kapar (model yoksa)
# Kayarak müdahale (model klibiyle, Mixamo "Soccer Slide Tackle"): topa SLIDE_START
# kala kayar; savunmacı klibin kök hareketiyle topa doğru ilerler, öndeki ayak
# topa değdiği an (SLIDE_HIT) top kapılır. Değerler klipten ölçüldü.
const SLIDE_START := 1.8
const SLIDE_FROM := 0.15              # klipte hamlenin başı (sn)
const SLIDE_HIT := 0.55               # öndeki (sağ) ayağın topa uzandığı an
const SLIDE_STOP := 1.0               # kayma biter (sonrası kalkış)
const SLIDE_FOOT := 0.96              # o anda ayak ucunun kalçanın önündeki mesafesi
const SLIDE_FOOT_SIDE := -0.11        # ayağın kalçanın sağındaki mesafesi (eksi: solunda)
const SLIDE_SPEED := 0.8              # klip hızı
const WALL_JUMP := 0.42

const LUNGE_TIME := 0.22
const RECOVER_TIME := 0.6

# Pawn3D poz sırası: uyluk/diz sol-sağ, kol öne sol-sağ, kol yana sol-sağ, eğim, bacak yana sol-sağ
const POSE_READY := [0.25, -0.5, 0.25, -0.5, -0.45, -0.45, 0.15, 0.15, 0.25, 0.08, 0.08]
const POSE_LEG_BLOCK := [0.2, -0.4, 0.2, -0.3, -0.6, -0.6, 0.2, 0.2, 0.15, 0.0, 0.0]
const POSE_BODY_BLOCK := [0.15, -0.3, 0.15, -0.3, -0.7, -0.7, 0.1, 0.1, -0.1, 0.1, 0.1]
const POSE_JUMP := [0.35, -0.9, 0.35, -0.9, -0.8, -0.8, 0.1, 0.1, -0.05, 0.05, 0.05]
## Baraj: kollar önde aşağıda, eller kasıkta (gerçek barajlar gibi)
const POSE_WALL := [0.05, -0.12, 0.05, -0.12, 0.35, 0.35, -0.35, -0.35, 0.05, 0.0, 0.0]
const POSE_WALL_JUMP := [0.15, -0.6, 0.15, -0.6, 0.35, 0.35, -0.35, -0.35, -0.05, 0.0, 0.0]
## Kayarak müdahale: öndeki bacak topa uzanır
const POSE_TACKLE := [0.15, -0.6, 1.2, -0.15, -0.6, -0.6, 0.5, 0.5, -0.2, 0.0, 0.1]

var role := Role.BLOCK
var mode := Mode.IDLE
var body: Pawn3D

var _t := 0.0
var _walk_phase := 0.0
var _planned := false
var _shift := 0.0
var _lift := 0.0
var _roll := 0.0
var _leg_side := 0                    # -1 sol bacak, +1 sağ bacak yana açılır
var _block_pose := POSE_BODY_BLOCK
var _stop_at := Vector3.ZERO
var _slide := false
var _slide_hit := false
var _slide_from := Vector3.ZERO
var _slide_dir := Vector3.FORWARD
var _slide_k := 1.0


## Forma [birincil, ikincil] (sahneye eklenmeden önce verilir).
var kit: Array = [Color("d64545"), Color("7a1f1f")]
## Tam forma (ClubData.kit) ve sırt numarası/adı; boşsa kit dizisinden üretilir.
var kit_full := {}
var number := 0
var shirt_name := ""


func _ready() -> void:
	var k := kit_full if not kit_full.is_empty() else ClubData.kit_from_pair(kit)
	body = Pawn3D.new().setup_kit(k, number, shirt_name)
	add_child(body)
	body.set_pose(POSE_READY)


## Yerleştir ve topa dön.
func place(pos: Vector3, ball_pos: Vector3, r: Role) -> void:
	role = r
	position = Vector3(pos.x, 0, pos.z)
	mode = Mode.IDLE
	_t = 0.0
	_planned = false
	_slide = false
	body.position = Vector3.ZERO
	body.rotation = Vector3.ZERO
	body.set_pose(POSE_WALL if r == Role.WALL else POSE_READY)
	_face(ball_pos)
	visible = true


## Sahne dışı (havuzdaki kullanılmayan savunmacı).
func retire() -> void:
	visible = false
	mode = Mode.IDLE
	_planned = false
	position = Vector3(0, -50, 0)


func is_active() -> bool:
	return visible


func _face(target: Vector3) -> void:
	var d := Vector3(target.x - position.x, 0, target.z - position.z)
	if d.length() > 0.01:
		basis = Basis.looking_at(d.normalized(), Vector3.UP)


## Şut çekildi: topun bu savunmacının hizasından nereden geçeceğine göre hamle planla.
func on_shot(ball_pos: Vector3, vel: Vector3) -> void:
	if mode == Mode.TACKLE:
		return
	_face(ball_pos)
	_t = 0.0
	_planned = false
	if role == Role.WALL:
		# Baraj topun nereye gittiğine bakmadan zıplar.
		_planned = true
		_shift = 0.0
		_roll = 0.0
		_lift = WALL_JUMP
		_block_pose = POSE_WALL_JUMP
		return
	var vh := Vector3(vel.x, 0, vel.z)
	var speed := vh.length()
	if speed < 0.5:
		return
	var dir := vh / speed
	var along := (position - Vector3(ball_pos.x, 0, ball_pos.z)).dot(dir)
	if along <= 0.3:
		return  # topun gerisinde kaldı
	var t := along / speed
	if t < reaction + 0.04:
		return  # top hamleden önce geçer: yalnızca gövdesiyle şansı var
	var p := ball_pos + vel * t
	var h := ball_pos.y + vel.y * t - 0.5 * Ball3D.GRAVITY * t * t
	var lateral := (Vector3(p.x, 0, p.z) - position).dot(basis.x)   # yerel sağa (+)
	if absf(lateral) > lunge_reach + 0.25 or h > 2.1:
		return
	_planned = true
	_shift = clampf(lateral, -lunge_reach, lunge_reach)
	_leg_side = 1 if _shift >= 0.0 else -1
	if h < 0.65:
		_block_pose = POSE_LEG_BLOCK.duplicate()
		# Topun tarafındaki bacak yana açılır (kayarak blok)
		_block_pose[9 if _leg_side < 0 else 10] = 1.0
		_roll = 0.35
		_lift = 0.0
	elif h < 1.45:
		_block_pose = POSE_BODY_BLOCK
		_roll = 0.22
		_lift = 0.0
	else:
		_block_pose = POSE_JUMP
		_roll = 0.1
		_lift = clampf(h - 1.5, 0.15, 0.45)


func update(delta: float, ball_pos: Vector3, free_to_move: bool) -> void:
	_t += delta
	if mode == Mode.TACKLE:
		var u := clampf(_t / 0.25, 0.0, 1.0)
		_blend(POSE_READY, POSE_TACKLE, u, true)
		if _slide:
			_slide_step(ball_pos)
		return
	if (role == Role.PRESS or role == Role.CHASE) and free_to_move:
		_press(delta, ball_pos)
		return
	if mode == Mode.WALK:
		# Oyuncu şuta kalktı: baskı durdu, olduğu yerde bekler.
		mode = Mode.IDLE
		body.set_pose(POSE_READY)
	if _planned and mode != Mode.LUNGE and mode != Mode.RECOVER and _t >= reaction:
		mode = Mode.LUNGE
		_t = 0.0
	match mode:
		Mode.LUNGE:
			var u := clampf(_t / LUNGE_TIME, 0.0, 1.0)
			var e := 1.0 - (1.0 - u) * (1.0 - u)
			body.position = Vector3(_shift * e, _lift * sin(u * PI * 0.9), 0)
			body.rotation = Vector3(0, 0, -signf(_shift) * _roll * e)
			_blend(POSE_WALL if role == Role.WALL else POSE_READY, _block_pose, e)
			if _t >= LUNGE_TIME + 0.35:
				mode = Mode.RECOVER
				_t = 0.0
		Mode.RECOVER:
			var u := clampf(_t / RECOVER_TIME, 0.0, 1.0)
			body.rotation = Vector3(0, 0, -signf(_shift) * _roll * (1.0 - u))
			body.position = Vector3(_shift, 0, 0)
			_blend(_block_pose, POSE_READY, u)


func _press(delta: float, ball_pos: Vector3) -> void:
	var to_ball := Vector3(ball_pos.x - position.x, 0, ball_pos.z - position.z)
	var dist := to_ball.length()
	_face(ball_pos)
	if can_tackle and dist <= SLIDE_START and body.has_clip("tackle"):
		# Kayarak müdahale başlar; top, ayak topa değince kapılır (_slide_step).
		mode = Mode.TACKLE
		_t = 0.0
		_slide = true
		_slide_hit = false
		_slide_from = position
		# Kayma çizgisi, öndeki ayak topun üstünden geçecek kadar yana kayar.
		var right := (to_ball / dist).cross(Vector3.UP).normalized()
		var aim := Vector3(ball_pos.x, 0, ball_pos.z) - right * SLIDE_FOOT_SIDE
		var to_aim := aim - position
		var adist := to_aim.length()
		_slide_dir = to_aim / maxf(0.01, adist)
		_face(position + _slide_dir)
		var reach := _slide_root(SLIDE_HIT) - _slide_root(SLIDE_FROM)
		_slide_k = clampf((adist - SLIDE_FOOT) / maxf(0.1, reach), 0.2, 1.6)
		body.play_visual("tackle", SLIDE_SPEED, 0.08, SLIDE_FROM)
		return
	if can_tackle and dist <= TACKLE_REACH:
		mode = Mode.TACKLE
		_t = 0.0
		tackled.emit(self)
		return
	var stop := 0.0 if can_tackle else press_stop
	if dist <= stop:
		if mode == Mode.WALK:
			mode = Mode.IDLE
			body.set_pose(POSE_READY)
		return
	mode = Mode.WALK
	position += to_ball / dist * minf(press_speed * delta, dist - stop)
	_walk_phase += delta * press_speed * 3.2
	var s := sin(_walk_phase)
	body.set_pose([0.4 * s, -0.3 - 0.4 * maxf(0.0, -s), -0.4 * s, -0.3 - 0.4 * maxf(0.0, s),
		-0.45, -0.45, 0.15, 0.15, 0.2, 0.05, 0.05], true)
	body.play_visual("jog", clampf(press_speed / PawnModel.JOG_SPEED, 0.5, 1.8), 0.2)


## Klibin kök hareketi (ileri, m) t anında.
func _slide_root(t: float) -> float:
	return PawnModel.clip_root("tackle", t).z


func _slide_step(_ball_pos: Vector3) -> void:
	var ct := body.visual_time()
	var z0 := _slide_root(SLIDE_FROM)
	var zh := _slide_root(SLIDE_HIT)
	var z := _slide_root(clampf(ct, SLIDE_FROM, SLIDE_STOP))
	var along := (z - z0) * _slide_k if ct <= SLIDE_HIT else (zh - z0) * _slide_k + (z - zh)
	position = _slide_from + _slide_dir * along
	if not _slide_hit and ct >= SLIDE_HIT:
		_slide_hit = true
		tackled.emit(self)


func colliders() -> Array:
	# Savunmacıya çarpan top gücünü büyük ölçüde kaybeder.
	return body.colliders(self, {Pawn3D.Part.LEG: 0.3, Pawn3D.Part.TORSO: 0.3, Pawn3D.Part.ARM: 0.3, Pawn3D.Part.HAND: 0.3, Pawn3D.Part.HEAD: 0.4})


func _blend(a: Array, b: Array, u: float, keep_visual := false) -> void:
	var p := []
	for i in a.size():
		p.append(lerpf(a[i], b[i], u))
	body.set_pose(p, keep_visual)
