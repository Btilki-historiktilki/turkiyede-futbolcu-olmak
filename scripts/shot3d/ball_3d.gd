class_name Ball3D
extends Node3D
## 3D top: kendi basit fiziğimiz (yerçekimi, hava direnci, sekme, yuvarlanma) ve
## kale ile çarpışmalar (direkler, üst direk, file içi ve dışı).
## Fizik motoru yerine elle yazıldı: şutun hissi tamamen bizim elimizde kalsın,
## web dahil her platformda aynı sonucu versin.

signal hit_post(speed: float)
signal hit_net(point: Vector3, speed: float)
signal crossed_line(inside_goal: bool)
## Top bir oyuncu gövdesine (kaleci, savunmacı) çarptı. part: gövde parçası kimliği,
## speed: çarpma anındaki normal yöndeki hız.
signal hit_body(owner: Object, part: int, speed: float, normal: Vector3)

const RADIUS := 0.11
const GRAVITY := 9.81
const DRAG := 0.010            # hava direnci katsayısı (a = -k |v| v)
const GROUND_BOUNCE := 0.5
const GROUND_FRICTION := 0.45  # yerde yuvarlanırken saniyede kalan yatay hız oranı
const POST_RESTITUTION := 0.6
const SUBSTEP := 0.05          # bir alt adımda en fazla bu kadar metre ilerler
## Magnus etkisi: dönen top, dönüş ekseni × hız yönünde kavis yapar (a = k · ω × v).
const MAGNUS := 0.0052
const SPIN_DECAY := 0.35       # havada dönüşün saniyede azalma hızı
const GROUND_SPIN_KEEP := 0.55 # her sekmede kalan dönüş oranı

var velocity := Vector3.ZERO
## Açısal hız (rad/sn). Dikey bileşen yandan falso, yatay bileşen alttan/üstten falso.
var spin := Vector3.ZERO
var moving := false
var in_net := false
var line_crossed := false
## Çarpışma kapsülleri: [a: Vector3, b: Vector3, yarıçap: float, sahibi: Object, parça: int,
## sekme katsayısı: float]. Her fizik karesinde sahne tarafından yenilenir.
var bodies: Array = []
var mesh: MeshInstance3D
var _spin_axis := Vector3.RIGHT


func _ready() -> void:
	var sphere := SphereMesh.new()
	sphere.radius = RADIUS
	sphere.height = RADIUS * 2.0
	sphere.radial_segments = 24
	sphere.rings = 12
	mesh = MeshInstance3D.new()
	mesh.mesh = sphere
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/ball.gdshader")
	mesh.material_override = mat
	add_child(mesh)


## Topun gidişini önceden hesaplar (yerçekimi, hava direnci, falso, zemin sekmesi
## ve sürtünme; kale/oyuncu çarpışmaları yok). Pas alıcıları ve savunmacılar
## topa nerede yetişebileceklerini buna göre planlar. dt aralıklı noktalar döner.
static func simulate(pos: Vector3, vel: Vector3, w: Vector3, dt: float, steps: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	var p := pos
	var v := vel
	var sp := w
	var sub := 4
	var h := dt / sub
	for i in steps:
		for k in sub:
			var on_ground := p.y <= RADIUS + 0.001 and absf(v.y) < 0.01
			if on_ground:
				var f := pow(GROUND_FRICTION, h)
				v.x *= f
				v.z *= f
			else:
				v.y -= GRAVITY * h
				v -= v * v.length() * DRAG * h
				v += sp.cross(v) * MAGNUS * h
				sp *= exp(-SPIN_DECAY * h)
			p += v * h
			if p.y < RADIUS:
				p.y = RADIUS
				v.y = -v.y * GROUND_BOUNCE if v.y < -1.2 else 0.0
				sp *= GROUND_SPIN_KEEP
		out.append(p)
	return out


func place(pos: Vector3) -> void:
	position = Vector3(pos.x, RADIUS, pos.z)
	velocity = Vector3.ZERO
	spin = Vector3.ZERO
	moving = false
	in_net = false
	line_crossed = false


func kick(v: Vector3, w := Vector3.ZERO) -> void:
	velocity = v
	spin = w
	moving = true


func step(delta: float) -> void:
	if not moving:
		return
	var travel := velocity.length() * delta
	var steps := clampi(int(ceil(travel / SUBSTEP)), 1, 80)
	var h := delta / steps
	for i in steps:
		_substep(h)
		if not moving:
			return
	# Görsel dönüş: yerde yuvarlanır, havada son dönüşünü sürdürür.
	var horizontal := Vector3(velocity.x, 0, velocity.z)
	var airborne := position.y > RADIUS + 0.01
	if airborne and spin.length() > 1.0:
		# Havada gerçek dönüşü göster: falsolu top gözle de dönüyor görünsün.
		mesh.rotate(spin.normalized(), spin.length() * delta)
		return
	if horizontal.length() > 0.05:
		_spin_axis = Vector3.UP.cross(horizontal).normalized()
	mesh.rotate(_spin_axis, horizontal.length() / RADIUS * delta)


func _substep(h: float) -> void:
	var prev := position
	var on_ground := position.y <= RADIUS + 0.001 and absf(velocity.y) < 0.01
	if on_ground:
		var f := pow(GROUND_FRICTION, h)
		velocity.x *= f
		velocity.z *= f
	else:
		velocity.y -= GRAVITY * h
		velocity -= velocity * velocity.length() * DRAG * h
		velocity += spin.cross(velocity) * MAGNUS * h
		spin *= exp(-SPIN_DECAY * h)
	position += velocity * h
	if position.y < RADIUS:
		position.y = RADIUS
		velocity.y = -velocity.y * GROUND_BOUNCE if velocity.y < -1.2 else 0.0
		spin *= GROUND_SPIN_KEEP
	_collide_frame()
	_collide_bodies()
	if not line_crossed and prev.z > 0.0 and position.z <= 0.0:
		line_crossed = true
		var inside := absf(position.x) < Stadium3D.GOAL_HALF_W and position.y < Stadium3D.GOAL_H
		in_net = inside
		crossed_line.emit(inside)
	if in_net:
		_constrain_in_net()
	else:
		_keep_out_of_net()


## Direkler ve üst direk: kapsül çarpışması.
func _collide_frame() -> void:
	var px := Stadium3D.GOAL_HALF_W + Stadium3D.POST_R
	var bar_y := Stadium3D.GOAL_H + Stadium3D.POST_R
	_collide_segment(Vector3(-px, 0, 0), Vector3(-px, bar_y, 0))
	_collide_segment(Vector3(px, 0, 0), Vector3(px, bar_y, 0))
	_collide_segment(Vector3(-px, bar_y, 0), Vector3(px, bar_y, 0))


func _collide_segment(a: Vector3, b: Vector3) -> void:
	var ab := b - a
	var t := clampf((position - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
	var closest := a + ab * t
	var d := position - closest
	var min_d := RADIUS + Stadium3D.POST_R
	if d.length_squared() >= min_d * min_d or d.length_squared() < 1e-8:
		return
	var n := d.normalized()
	position = closest + n * min_d
	var vn := velocity.dot(n)
	if vn < 0.0:
		velocity -= (1.0 + POST_RESTITUTION) * vn * n
		velocity *= 0.92
		spin *= 0.4
		if -vn > 1.0:
			hit_post.emit(-vn)


func _collide_bodies() -> void:
	for body: Array in bodies:
		var a: Vector3 = body[0]
		var b: Vector3 = body[1]
		var r: float = body[2]
		var ab := b - a
		var t := 0.0 if ab.length_squared() < 1e-8 else clampf((position - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
		var closest := a + ab * t
		var d := position - closest
		var min_d := RADIUS + r
		if d.length_squared() >= min_d * min_d:
			continue
		var n := d.normalized() if d.length_squared() > 1e-8 else Vector3.BACK
		position = closest + n * min_d
		var vn := velocity.dot(n)
		if vn < 0.0:
			var e: float = body[5]
			velocity -= (1.0 + e) * vn * n
			velocity *= 0.85
			spin *= 0.3
			hit_body.emit(body[3], body[4], -vn, n)
			if not moving:
				return


## Gol olduysa top filenin içinde kalır; ağlara çarpınca hızını kaybeder.
func _constrain_in_net() -> void:
	var r := RADIUS
	var back := -Stadium3D.NET_DEPTH + r
	if position.z < back:
		position.z = back
		if velocity.z < 0.0:
			hit_net.emit(position, -velocity.z)
			velocity.z = -velocity.z * 0.08
			velocity.x *= 0.4
			velocity.y *= 0.5
	var lim := Stadium3D.GOAL_HALF_W - r
	if absf(position.x) > lim:
		position.x = signf(position.x) * lim
		if velocity.x * signf(position.x) > 0.0:
			hit_net.emit(position, absf(velocity.x))
			velocity.x = -velocity.x * 0.15
	var top := Stadium3D.net_top(position.z) - r
	if position.y > top:
		position.y = top
		velocity.y = minf(velocity.y, 0.0) * 0.3
	if position.z > -r:
		position.z = -r
		velocity.z = minf(velocity.z, 0.0)


## Çizginin dışından gelen top filenin dışına çarpar (yan file / tavan); içeri giremez.
func _keep_out_of_net() -> void:
	var r := RADIUS
	var z := position.z
	if z > 0.0 or z < -Stadium3D.NET_DEPTH - r:
		return
	var top := Stadium3D.net_top(z)
	var dx := Stadium3D.GOAL_HALF_W + r - absf(position.x)  # yan fileye girme miktarı
	var dy := top + r - position.y                           # tavana girme miktarı
	if dx <= 0.0 or dy <= 0.0:
		return
	var dz := position.z + Stadium3D.NET_DEPTH + r             # arka fileye girme miktarı
	if dz <= dx and dz <= dy:
		position.z = -Stadium3D.NET_DEPTH - r
		velocity.z = minf(velocity.z, 0.0) * 0.2
	elif dx <= dy:
		position.x = signf(position.x) * (Stadium3D.GOAL_HALF_W + r)
		velocity.x = -velocity.x * 0.2 if velocity.x * signf(position.x) < 0.0 else velocity.x
		velocity.z *= 0.5
	else:
		position.y = top + r
		velocity.y = maxf(velocity.y, 0.0) * 0.2
		velocity.x *= 0.6
		velocity.z *= 0.6
	hit_net.emit(position, 0.3)
