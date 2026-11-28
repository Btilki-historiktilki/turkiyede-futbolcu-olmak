class_name Runner3D
extends Node3D
## Pas sahnesindeki oyuncu (takım arkadaşı ya da savunmacı). Koşar, topa
## yetişebileceği en erken noktayı hesaplar ve oraya koşar.
##
## Pas atılmadan önce:
##   takım arkadaşı run_dir yönünde koşu yapar (ör. savunma arkasına sızma),
##   savunmacı marked oyuncusunu kale tarafından takip eder ya da (presser)
##   pası atacak oyuncuya baskıya gelir.
## Pas atılınca herkes topa koşar; kim önce kontrol ederse top onundur.

enum Team { MATE, OPPONENT }

signal reached_ball(runner: Runner3D)

var team := Team.MATE
var speed := 6.5                 # topa koşu hızı (m/sn)
var reaction := 0.12             # pas atılınca harekete geçme süresi
var reach_h := 1.6               # topu bu yüksekliğin altındayken kontrol edebilir
var control_radius := 0.55
var jog_speed := 2.4             # pas öncesi koşu/takip hızı
var run_dir := Vector3.ZERO      # takım arkadaşının pas öncesi koşu yönü
var run_left := 0.0              # pas öncesi koşunun kalan mesafesi
var marked: Runner3D = null      # savunmacının markajladığı oyuncu
var mark_offset := Vector3(0, 0, -1.5)   # kale tarafında durur (z eksi = kaleye doğru)
var presser := false             # pası atacak oyuncuya baskı yapar
var can_tackle := false
var called := false              # topu isteyen oyuncu (görsel işaret yok; yalnızca istatistik)
var can_claim := false           # pas atılınca topu alma hakkı (vuruş anında belirlenir)
var hold := false                # pas atılınca yerinde kalır (topun gittiği oyuncuyla ilgisi yok)
var nick := ""                   # forma sırtındaki ad
var busy := false                # vuruş / kafa hareketi oynuyor; poz dışarıdan değişmez
var _gen := 0                    # her yerleşimde artar: önceki pozisyondan kalan gecikmeli çağrılar yok sayılır
var _action_tween: Tween

var body: Pawn3D
var ring: MeshInstance3D
var _ring_mat: StandardMaterial3D
var plan_point := Vector3.INF
var _t := 0.0
var _phase := 0.0
var _chasing := false


func setup(t: Team) -> Runner3D:
	team = t
	if team == Team.MATE:
		body = Pawn3D.new().setup(Color("4a90d9"), Color("f2f2f2"), Color("4a90d9"))
	else:
		body = Pawn3D.new().setup(Color("d64545"), Color("7a1f1f"), Color("d64545"))
	add_child(body)
	# Ayak altında takım halkası: uzaktan da kim kimdir belli olsun.
	var torus := TorusMesh.new()
	torus.inner_radius = 0.5
	torus.outer_radius = 0.68
	torus.rings = 24
	torus.ring_segments = 4
	ring = MeshInstance3D.new()
	ring.mesh = torus
	ring.scale = Vector3(1, 0.05, 1)
	ring.position = Vector3(0, 0.02, 0)
	_ring_mat = StandardMaterial3D.new()
	_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring.material_override = _ring_mat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ring)
	_update_ring()
	return self


var _kit: Array = []
var _full := {}
var _number := 0
var _look_cache := {}


## Oyuncunun görünümü (ten, saç) takım değişse de aynı kalır.
func _look() -> Dictionary:
	if _look_cache.is_empty():
		var rng := RandomNumberGenerator.new()
		rng.randomize()
		_look_cache = Pawn3D.random_look(rng)
	return _look_cache


func _update_ring() -> void:
	if _ring_mat == null:
		return
	if not _kit.is_empty():
		_ring_mat.albedo_color = ClubData.ring_color(_kit[0])
	elif team == Team.MATE:
		_ring_mat.albedo_color = Color("5aa8ff")
	else:
		_ring_mat.albedo_color = Color("ff5a4d")


## Takımını ve formasını değiştirir (havuzdaki oyuncu bir sahnede arkadaş,
## diğerinde rakip olabilir). kit: [birincil, ikincil].
## full: ClubData.kit() sözlüğü (desen, yaka, numara rengi); number/shirt_name sırtta yazar.
func setup_team(t: Team, kit: Array = [], full := {}, number := 0, shirt_name := "") -> void:
	if t == team and body != null and kit == _kit and full == _full and number == _number:
		return
	team = t
	_kit = kit
	_full = full
	_number = number
	if body != null:
		body.queue_free()
	if not full.is_empty():
		body = Pawn3D.new().setup_kit(full, number, shirt_name, _look())
	elif not kit.is_empty():
		body = Pawn3D.new().setup_kit(ClubData.kit_from_pair(kit), number, shirt_name, _look())
	elif team == Team.MATE:
		body = Pawn3D.new().setup(Color("4a90d9"), Color("f2f2f2"), Color("4a90d9"))
	else:
		body = Pawn3D.new().setup(Color("d64545"), Color("7a1f1f"), Color("d64545"))
	add_child(body)
	_update_ring()


func place(pos: Vector3, face_to: Vector3) -> void:
	position = Vector3(pos.x, 0, pos.z)
	plan_point = Vector3.INF
	_gen += 1
	if _action_tween:
		_action_tween.kill()
	_chasing = false
	can_claim = false
	hold = false
	busy = false
	_t = 0.0
	visible = true
	if body:
		body.position = Vector3.ZERO
		body.rotation = Vector3.ZERO
	_update_ring()
	face(face_to - position)
	body.set_pose(_idle_pose())


func retire() -> void:
	visible = false
	called = false
	position = Vector3(0, -50, 0)


func is_active() -> bool:
	return visible


func face(dir: Vector3) -> void:
	dir.y = 0.0
	if dir.length() > 0.01:
		basis = Basis.looking_at(dir.normalized(), Vector3.UP)


## Topun gidişinde (traj, dt aralıklı) yetişebileceği ilk nokta.
## Döner: [örnek sırası, varış süresi, nokta]; yetişemezse sıra -1.
## Varış süresi = tepki + koşu; top o noktaya gelmeden varabiliyorsa yetişir.
func earliest_reach(traj: PackedVector3Array, dt: float) -> Array:
	for i in traj.size():
		var p := traj[i]
		if p.y > reach_h:
			continue
		var arrival := arrival_to(p)
		if arrival <= (i + 1) * dt:
			return [i, arrival, p]
	return [-1, INF, Vector3.INF]


func arrival_to(p: Vector3) -> float:
	var need := maxf(0.0, Vector2(p.x - position.x, p.z - position.z).length() - control_radius)
	return reaction + need / speed


const ARRIVE_TOL := 0.35          # hedefe bu kadar yakınsa yürümez (itilince yerinde koşmasın)
const POSE_HEAD_READY := [0.25, -0.55, 0.25, -0.55, 0.3, 0.3, 0.35, 0.35, 0.05, 0.08, 0.08]

var _arrive_by := 0.0             # topun hedef noktaya varacağı an (pas atıldıktan sonra, sn)
var _wait_header := false         # top yüksekten gelecek: varınca kafaya hazır bekler
var _arrived := false             # hedefe vardı; 1 m'den fazla itilmedikçe yeniden koşmaz


## Pas atıldı: verilen noktaya koşar. claim: topu alma hakkı bu oyuncuda mı.
## arrive_by: topun oraya varacağı süre; vakit varsa oyuncu tam hız değil, ona
## yetecek tempoda gelir. header: top yüksekten gelecek (kafa topu).
func chase_to(point: Vector3, claim: bool, arrive_by := 0.0, header := false) -> void:
	plan_point = Vector3(point.x, 0, point.z)
	can_claim = claim
	_arrive_by = arrive_by
	_wait_header = header
	_arrived = false
	_chasing = true
	_t = 0.0


## before_pass: pas atılmadan önceki serbest hareket (koşular, markaj, baskı).
func update(delta: float, ball: Ball3D, passer_pos: Vector3, before_pass: bool) -> void:
	_t += delta
	animating = false
	if busy:
		return
	if hold:
		# Topun gittiği yerle ilgisi yok: yerinde topu izler.
		face(ball.position - position)
		body.set_pose(_idle_pose())
		return
	if _chasing:
		if _t < reaction:
			return
		var to := Vector2(plan_point.x - position.x, plan_point.z - position.z).length()
		if to <= ARRIVE_TOL:
			_arrived = true
		if to <= ARRIVE_TOL or (_arrived and to <= 1.0):
			# Vardı: topu bekler (kafa topuysa kafaya hazır duruş); itilirse koşmaz.
			body.set_pose(POSE_HEAD_READY if _wait_header else _idle_pose())
		elif to < 1.0:
			# Kısa düzeltme: koşu adımı yerine hazır duruşta kayar.
			var step := minf(jog_speed * delta, to - ARRIVE_TOL * 0.5)
			var dirv := Vector3(plan_point.x - position.x, 0, plan_point.z - position.z).normalized()
			position += dirv * step
			body.set_pose(POSE_HEAD_READY if _wait_header else _idle_pose())
		else:
			var left := _arrive_by - _t - 0.1
			var pace := speed if left <= 0.05 else clampf(to / left, jog_speed * 0.8, speed)
			_move_toward(plan_point, pace, delta)
		face(ball.position - position)
		var d := Vector2(ball.position.x - position.x, ball.position.z - position.z).length()
		if can_claim and d <= control_radius + Ball3D.RADIUS + 0.15 and ball.position.y <= reach_h:
			reached_ball.emit(self)
		return
	if not before_pass:
		body.set_pose(_idle_pose())
		return
	if presser:
		var target := passer_pos
		var dist := Vector2(target.x - position.x, target.z - position.z).length()
		var stop := 0.55 if can_tackle else 2.0
		if dist > stop + 0.03:
			_move_toward(target, jog_speed, delta, stop)
		elif can_tackle:
			reached_ball.emit(self)
		face(target - position)
	elif marked != null:
		_move_toward(marked.position + mark_offset, jog_speed * 1.05, delta)
		face(ball.position - position)
	elif run_left > 0.0 and run_dir != Vector3.ZERO:
		var step := minf(jog_speed * delta, run_left)
		run_left -= step
		position += run_dir * step
		face(run_dir)
		_animate(jog_speed, delta)
	else:
		face(ball.position - position)
		body.set_pose(_idle_pose())


## Kafa vuruşu: sıçrar, gövdesini topa doğru öne atar; on_contact sıçramanın tepesinde.
func do_header(dir: Vector3, on_contact: Callable) -> void:
	busy = true
	face(dir)
	body.set_pose([0.3, -0.9, 0.3, -0.9, 0.2, 0.2, 0.9, 0.9, -0.25, 0.05, 0.05])
	if _action_tween:
		_action_tween.kill()
	var gen := _gen
	var tw := create_tween()
	_action_tween = tw
	tw.tween_property(body, "position:y", 0.38, 0.14).set_ease(Tween.EASE_OUT)
	tw.tween_callback(func() -> void:
		if gen != _gen:
			return
		body.set_pose([0.3, -0.9, 0.3, -0.9, 0.2, 0.2, 0.9, 0.9, 0.45, 0.05, 0.05])
		on_contact.call())
	tw.tween_property(body, "position:y", 0.0, 0.22).set_ease(Tween.EASE_IN)
	# Yere inince normal duruşa döner.
	tw.tween_callback(func() -> void:
		if gen != _gen:
			return
		busy = false
		_chasing = false
		can_claim = false
		hold = true
		body.set_pose(_idle_pose()))


## Ayakla vuruş (şut, vole, uzaklaştırma): yerinde tek adım vuruş hareketi.
func do_kick(dir: Vector3, on_contact: Callable) -> void:
	busy = true
	face(dir)
	body.position = Vector3.ZERO
	body.rotation = Vector3.ZERO
	body.kick_in_place(on_contact)


func _move_toward(target: Vector3, spd: float, delta: float, stop := 0.0) -> void:
	var to := Vector3(target.x - position.x, 0, target.z - position.z)
	var d := to.length()
	if d <= stop + 0.02:
		body.set_pose(_idle_pose())
		return
	position += to / d * minf(spd * delta, d - stop)
	_animate(spd, delta)


var animating := false            # bu karede koşu animasyonu oynadı mı (test/hata ayıklama)


func _animate(spd: float, delta: float) -> void:
	animating = true
	_phase += delta * (4.0 + spd * 1.3)
	var s := sin(_phase)
	var amp := clampf(spd / 7.0, 0.3, 0.8)
	body.set_pose([amp * s, -0.3 - 0.9 * amp * maxf(0.0, -s), -amp * s, -0.3 - 0.9 * amp * maxf(0.0, s),
		-0.6 * amp * s, 0.6 * amp * s, 0.15, 0.15, 0.1 + 0.15 * amp, 0.0, 0.0], true)
	# Görsel: gerçek koşu klibi, hıza göre hızlanır.
	body.play_visual("jog", clampf(spd / PawnModel.JOG_SPEED, 0.6, 2.2), 0.15)


func _idle_pose() -> Array:
	return [0.15, -0.3, 0.15, -0.3, 0.0, 0.0, 0.12, 0.12, 0.1, 0.06, 0.06]
