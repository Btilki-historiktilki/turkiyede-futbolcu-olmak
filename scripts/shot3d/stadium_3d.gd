class_name Stadium3D
extends Node3D
## 3D saha: çim, çizgiler, kale + file, reklam panoları ve tribünler.
##
## Eksenler (metre): x sağa, y yukarı, z kaleden sahaya doğru. Kale çizgisi z = 0,
## kale ağzı x ∈ [-3.66, 3.66], y ∈ [0, 2.44]; file z = -NET_DEPTH'e kadar uzanır.

const GOAL_HALF_W := 3.66
const GOAL_H := 2.44
const POST_R := 0.06
const NET_DEPTH := 2.0
const NET_BACK_H := 2.0      # filenin arka üst kenarı (direkten biraz alçak)
const PITCH_HALF_W := 34.0   # 68 m genişlik
const HALF_LENGTH := 52.5    # orta çizgi

const LINE_W := 0.12
const LINE_Y := 0.03

var _net_materials: Array[ShaderMaterial] = []
var _net_shake := 0.0
var _net_time := 0.0


func _ready() -> void:
	_build_ground()
	_build_lines()
	_build_goal()
	_build_boards()
	_build_stands()


func _process(delta: float) -> void:
	if _net_shake <= 0.0:
		return
	_net_shake = maxf(0.0, _net_shake - delta * 1.6)
	_net_time += delta
	for m in _net_materials:
		m.set_shader_parameter("shake", _net_shake)
		m.set_shader_parameter("shake_time", _net_time)


## Top fileye çarptığında çağrılır: vuruş noktası çevresinde file dalgalanır.
func hit_net(point: Vector3, strength := 1.0) -> void:
	_net_shake = clampf(maxf(_net_shake, strength), 0.0, 1.0)
	_net_time = 0.0
	for m in _net_materials:
		m.set_shader_parameter("hit_pos", point)


## z'deki filenin üst yüksekliği (direk hizasından arkaya doğru alçalır).
static func net_top(z: float) -> float:
	return lerpf(GOAL_H, NET_BACK_H, clampf(-z / NET_DEPTH, 0.0, 1.0))


# ================================================================== Zemin ve çizgiler

func _build_ground() -> void:
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(PITCH_HALF_W * 2.0 + 12.0, HALF_LENGTH + 20.0)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/grass.gdshader")
	mi.material_override = mat
	mi.position = Vector3(0, 0, (HALF_LENGTH + 20.0) * 0.5 - 10.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _build_lines() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	var w := PITCH_HALF_W
	_strip(st, [Vector3(-w, 0, 0), Vector3(w, 0, 0)])                       # kale çizgisi
	_strip(st, [Vector3(-w, 0, 0), Vector3(-w, 0, HALF_LENGTH)])             # yan çizgiler
	_strip(st, [Vector3(w, 0, 0), Vector3(w, 0, HALF_LENGTH)])
	_strip(st, [Vector3(-w, 0, HALF_LENGTH), Vector3(w, 0, HALF_LENGTH)])    # orta çizgi
	_strip(st, [Vector3(-20.16, 0, 0), Vector3(-20.16, 0, 16.5), Vector3(20.16, 0, 16.5), Vector3(20.16, 0, 0)])
	_strip(st, [Vector3(-9.16, 0, 0), Vector3(-9.16, 0, 5.5), Vector3(9.16, 0, 5.5), Vector3(9.16, 0, 0)])
	# Ceza yayı: penaltı noktası merkezli 9,15 m'lik çemberin ceza sahası dışında kalan kısmı
	var arc: Array[Vector3] = []
	var half := acos(5.5 / 9.15)
	for i in 25:
		var a := lerpf(-half, half, i / 24.0)
		arc.append(Vector3(9.15 * sin(a), 0, 11.0 + 9.15 * cos(a)))
	_strip(st, arc)
	# Orta yuvarlak (görünen yarısı)
	var circle: Array[Vector3] = []
	for i in 33:
		var a := lerpf(-PI * 0.5, PI * 0.5, i / 32.0)
		circle.append(Vector3(9.15 * sin(a), 0, HALF_LENGTH - 9.15 * cos(a)))
	_strip(st, circle)
	_disc(st, Vector3(0, 0, 11.0), 0.12)
	_disc(st, Vector3(0, 0, HALF_LENGTH), 0.15)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.93, 0.95, 0.93)
	mat.roughness = 1.0
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


## Zemine yatık, LINE_W genişliğinde çizgi şeridi.
func _strip(st: SurfaceTool, pts: Array) -> void:
	for i in pts.size() - 1:
		var a: Vector3 = pts[i]
		var b: Vector3 = pts[i + 1]
		var side := (b - a).cross(Vector3.UP).normalized() * LINE_W * 0.5
		var ext := (b - a).normalized() * LINE_W * 0.5  # köşelerde boşluk kalmasın
		a -= ext
		b += ext
		var y := Vector3(0, LINE_Y, 0)
		_quad(st, a - side + y, a + side + y, b + side + y, b - side + y)


func _disc(st: SurfaceTool, c: Vector3, r: float) -> void:
	var y := Vector3(0, LINE_Y, 0)
	for i in 12:
		var a0 := TAU * i / 12.0
		var a1 := TAU * (i + 1) / 12.0
		st.add_vertex(c + y)
		st.add_vertex(c + y + Vector3(cos(a1), 0, sin(a1)) * r)
		st.add_vertex(c + y + Vector3(cos(a0), 0, sin(a0)) * r)


func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)
	st.add_vertex(a)
	st.add_vertex(c)
	st.add_vertex(d)


# ================================================================== Kale

func _build_goal() -> void:
	var white := StandardMaterial3D.new()
	white.albedo_color = Color(0.97, 0.97, 0.99)
	white.roughness = 0.35
	var grey := StandardMaterial3D.new()
	grey.albedo_color = Color(0.62, 0.65, 0.7)
	grey.roughness = 0.6

	var px := GOAL_HALF_W + POST_R       # direk merkezi (iç kenar = ağız sınırı)
	var bar_y := GOAL_H + POST_R
	_tube(Vector3(-px, 0, 0), Vector3(-px, bar_y + POST_R, 0), POST_R, white)
	_tube(Vector3(px, 0, 0), Vector3(px, bar_y + POST_R, 0), POST_R, white)
	_tube(Vector3(-px - POST_R, bar_y, 0), Vector3(px + POST_R, bar_y, 0), POST_R, white)

	# Arka taşıyıcı borular
	var bx := GOAL_HALF_W
	var bz := -NET_DEPTH
	var r := 0.025
	_tube(Vector3(-bx, NET_BACK_H, bz), Vector3(bx, NET_BACK_H, bz), r, grey)
	_tube(Vector3(-bx, 0, bz), Vector3(-bx, NET_BACK_H, bz), r, grey)
	_tube(Vector3(bx, 0, bz), Vector3(bx, NET_BACK_H, bz), r, grey)
	_tube(Vector3(-bx, 0.02, bz), Vector3(bx, 0.02, bz), r, grey)
	_tube(Vector3(-px, bar_y, 0), Vector3(-bx, NET_BACK_H, bz), r, grey)
	_tube(Vector3(px, bar_y, 0), Vector3(bx, NET_BACK_H, bz), r, grey)
	_tube(Vector3(-px, 0.02, 0), Vector3(-bx, 0.02, bz), r, grey)
	_tube(Vector3(px, 0.02, 0), Vector3(bx, 0.02, bz), r, grey)

	# File panelleri: arka, iki yan, tavan
	var gh := GOAL_H
	_net_panel(Vector3(-bx, 0, bz), Vector3(bx, 0, bz), Vector3(-bx, NET_BACK_H, bz), Vector3(bx, NET_BACK_H, bz), 24, 8)
	_net_panel(Vector3(-bx, 0, 0), Vector3(-bx, 0, bz), Vector3(-bx, gh, 0), Vector3(-bx, NET_BACK_H, bz), 8, 8)
	_net_panel(Vector3(bx, 0, bz), Vector3(bx, 0, 0), Vector3(bx, NET_BACK_H, bz), Vector3(bx, gh, 0), 8, 8)
	_net_panel(Vector3(-bx, gh, 0), Vector3(bx, gh, 0), Vector3(-bx, NET_BACK_H, bz), Vector3(bx, NET_BACK_H, bz), 24, 6)


## a'dan b'ye uzanan silindir.
func _tube(a: Vector3, b: Vector3, radius: float, mat: Material) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = a.distance_to(b)
	mesh.radial_segments = 12
	mesh.rings = 1
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	var dir := (b - a).normalized()
	var basis := Basis(Quaternion(Vector3.UP, dir)) if absf(dir.dot(Vector3.UP)) < 0.9999 else Basis.IDENTITY
	mi.transform = Transform3D(basis, (a + b) * 0.5)
	add_child(mi)
	return mi


## p00-p10 alt kenar, p01-p11 üst kenar; çift yüzlü, alt bölümlü (dalgalanabilsin).
func _net_panel(p00: Vector3, p10: Vector3, p01: Vector3, p11: Vector3, nu: int, nv: int) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var normal := (p10 - p00).cross(p01 - p00).normalized()
	for j in nv:
		for i in nu:
			var c := [[i, j], [i + 1, j], [i + 1, j + 1], [i, j], [i + 1, j + 1], [i, j + 1]]
			for k: Array in c:
				var u := float(k[0]) / nu
				var v := float(k[1]) / nv
				st.set_normal(normal)
				st.set_uv(Vector2(u, v))
				st.add_vertex(p00.lerp(p10, u).lerp(p01.lerp(p11, u), v))
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/net.gdshader")
	var width := (p00.distance_to(p10) + p01.distance_to(p11)) * 0.5
	var height := (p00.distance_to(p01) + p10.distance_to(p11)) * 0.5
	mat.set_shader_parameter("size", Vector2(width, height))
	_net_materials.append(mat)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


# ================================================================== Çevre

func _build_boards() -> void:
	var colors := [Color("1d5fa8"), Color("c8372d"), Color("1d5fa8"), Color("f2b632")]
	var i := 0
	# Kale arkası
	for x in range(-30, 30, 6):
		_box(Vector3(x + 3.0, 0.45, -5.0), Vector3(5.8, 0.9, 0.15), colors[i % colors.size()])
		i += 1
	# Yanlar
	for z in range(-4, 54, 6):
		_box(Vector3(-PITCH_HALF_W - 3.0, 0.45, z + 3.0), Vector3(0.15, 0.9, 5.8), colors[i % colors.size()])
		_box(Vector3(PITCH_HALF_W + 3.0, 0.45, z + 3.0), Vector3(0.15, 0.9, 5.8), colors[(i + 1) % colors.size()])
		i += 1


func _box(pos: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.8
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	add_child(mi)
	return mi


## Tribün ayarları (stadyum sahneye eklenmeden ÖNCE verilir).
## stand_rows: basamak (sıra) sayısı; crowd_density: dolu koltuk oranı (0..1);
## home_colors: ev sahibi [birincil, ikincil] (koltuklar ve taraftar formaları).
var stand_rows := 8
var crowd_density := 0.8
var home_colors: Array = [Color("1f3a93"), Color("f2c14e")]


## Lige göre sıra sayısı: 3. lige kadar 4 sıra, sonra her lig bir sıra daha.
static func rows_for(league: int) -> int:
	return 4 if league <= 3 else 4 + (league - 3)


## Lige ve taraftar barına (0..1) göre doluluk. 3. lige kadar taraftar az ve bar
## etkisiz; sonrasında bar yüksekse tribün dolu, düşükse boşluklu.
static func density_for(league: int, fan_support: float) -> float:
	if league <= 3:
		return 0.22 + 0.05 * (league - 1)
	return clampf(0.3 + 0.65 * fan_support, 0.3, 0.95)


## Basamaklı tribünler: beton basamaklar, renkli koltuklar ve oturan taraftarlar.
## Kale arkasında bir, iki yanda birer tribün. Boşluklar kümeli dağılır
## (gerçek tribünlerdeki gibi boş bloklar oluşur).
func _build_stands() -> void:
	var concrete := Color("8a8f98")
	var step_d := 0.9
	var step_h := 0.5
	var base_h := 1.0
	var seat_gap := 0.55
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var noise := FastNoiseLite.new()
	noise.seed = 5
	noise.frequency = 0.06
	var seats: Array[Transform3D] = []
	var seat_colors: Array[Color] = []
	var fans: Array[Transform3D] = []
	var fan_colors: Array[Color] = []
	var heads: Array[Transform3D] = []
	var head_colors: Array[Color] = []
	var candidates: Array = []
	var prim: Color = home_colors[0]
	var sec: Color = home_colors[1]
	var skins := [Color("f1c27d"), Color("e0ac69"), Color("c68642"), Color("8d5524"), Color("ffdbac")]
	var neutral := [Color("e8e8e8"), Color("2b2b2b"), Color("6b7b8c"), Color("a33b3b"), Color("3b6ea3")]
	for r in stand_rows:
		var top := base_h + r * step_h
		var shade := concrete.darkened(0.06 * (r % 2))
		# Kale arkası
		var z := -8.0 - r * step_d
		_box(Vector3(0, top * 0.5, z - step_d * 0.5), Vector3(84, top, step_d), shade)
		var lines := []
		var nb := int(82.0 / seat_gap)
		for k in nb:
			lines.append([Vector3(-41.0 + k * seat_gap, top, z - step_d * 0.5), Basis.IDENTITY])
		# Yan tribünler (sahaya dönük)
		for s: float in [-1.0, 1.0]:
			var x := s * (PITCH_HALF_W + 6.0 + r * step_d)
			_box(Vector3(x + s * step_d * 0.5, top * 0.5, 25.0), Vector3(step_d, top, 66.0), shade)
			var face := Basis.from_euler(Vector3(0, -s * PI * 0.5, 0))
			var ns := int(64.0 / seat_gap)
			for k in ns:
				lines.append([Vector3(x + s * step_d * 0.5, top, -7.0 + k * seat_gap), face])
		for e: Array in lines:
			var pos: Vector3 = e[0]
			var b: Basis = e[1]
			# Koltuk rengi: ev sahibi birincil, her 12 koltukta bir ikincil şerit
			var block := int(floor((pos.x + pos.z) / (seat_gap * 12.0)))
			seat_colors.append(sec if block % 4 == 0 else prim)
			seats.append(Transform3D(b, pos + Vector3(0, 0.12, 0)))
			# Doluluk puanı: kümeli gürültü + biraz rastgelelik (düşük puan önce dolar)
			var n := (noise.get_noise_2d(pos.x, pos.z + r * 3.0) + 1.0) * 0.5
			candidates.append([n * 0.7 + rng.randf() * 0.3, pos, b])
	# En düşük puanlı koltukların crowd_density kadarı dolar: oran tutar, boşluklar kümeli kalır.
	candidates.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0])
	var filled := int(candidates.size() * clampf(crowd_density, 0.0, 1.0))
	for i in filled:
		var pos: Vector3 = candidates[i][1]
		var b: Basis = candidates[i][2]
		var body_pos := pos + Vector3(0, 0.5, 0) + b * Vector3(0, 0, 0.05)
		fans.append(Transform3D(b, body_pos))
		var u := rng.randf()
		fan_colors.append(prim if u < 0.55 else (sec if u < 0.78 else neutral[rng.randi() % neutral.size()]))
		heads.append(Transform3D(Basis.IDENTITY, body_pos + Vector3(0, 0.5, 0)))
		head_colors.append(skins[rng.randi() % skins.size()])
	var seat_mesh := BoxMesh.new()
	seat_mesh.size = Vector3(0.44, 0.22, 0.42)
	_multi(seat_mesh, seats, seat_colors, 0.7)
	var body := CapsuleMesh.new()
	body.radius = 0.19
	body.height = 0.72
	body.radial_segments = 6
	body.rings = 2
	_multi(body, fans, fan_colors, 1.0)
	var head := SphereMesh.new()
	head.radius = 0.12
	head.height = 0.24
	head.radial_segments = 6
	head.rings = 4
	_multi(head, heads, head_colors, 1.0)


func _multi(mesh: Mesh, xforms: Array[Transform3D], colors: Array[Color], roughness: float) -> void:
	if xforms.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
		mm.set_instance_color(i, colors[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = roughness
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)
