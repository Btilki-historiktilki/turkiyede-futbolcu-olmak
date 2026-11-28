class_name Pawn3D
extends Node3D
## Oyuncu figürü: eklemli (kalça, diz, omuz) gövde; forma (desen, yaka, kol ucu),
## sırtta isim + numara, yüz, saç, tozluk ve krampon. Gerçek modeller
## gelene kadar yer tutucu; boyu ~1,8 m, kökü ayak hizasında, önü -Z.
##
## start_kick(): oyuncu koşu yolunun başından topun yanına koşar, sağ bacağını
## geri çekip topa vurur; ayak topa değdiği an on_contact çağrılır.

## Görünüm (ten, saç, krampon) random_look ile ya da elle verilir.
const SKINS := [Color("f1c9a5"), Color("e3b48c"), Color("d39f76"), Color("b87d55"), Color("8d5a3b"), Color("5e3a25")]
const HAIRS := [Color("15110e"), Color("2b1d14"), Color("3a2a1e"), Color("5a3b22"), Color("8a6a3e"), Color("c8a466"), Color("6e3420")]
const HAIR_STYLES := ["short", "short", "buzz", "long", "curly", "bald"]
const BOOTS := [Color("161616"), Color("161616"), Color("f2f2f2"), Color("e23b3b"), Color("2a6fdb"), Color("f2d13a"), Color("19c37d")]

const HIP_Y := 0.92
const THIGH := 0.45
const SHIN := 0.43
const SHOULDER_Y := 1.47

# Vuruş zaman çizelgesi (sn)
const RUN_TIME := 0.5
const BACKSWING_TIME := 0.14
const STRIKE_TIME := 0.09
const FOLLOW_TIME := 0.3
const SETTLE_TIME := 0.45
const CONTACT_AT := 0.7          # vuruş hareketinin bu oranında ayak topa değer

# Poz: [sol uyluk, sol diz, sağ uyluk, sağ diz, sol kol öne, sağ kol öne, sol kol yana, sağ kol yana, gövde eğimi]
const POSE_IDLE := [0.0, -0.08, 0.0, -0.08, 0.05, 0.05, 0.12, 0.12, 0.0]
const POSE_PLANT := [0.25, -0.2, -0.75, -1.7, -0.3, -0.6, 0.9, 0.35, -0.08]
const POSE_STRIKE := [0.1, -0.1, 0.95, -0.15, 0.2, 0.3, 0.8, 0.45, 0.12]
const POSE_FOLLOW := [-0.05, -0.1, 1.35, -0.35, 0.3, 0.1, 0.6, 0.3, 0.18]

enum Act { IDLE, KICK, POSED }
## Çarpışma kapsüllerinin parça kimlikleri (Ball3D.hit_body ile gelir).
enum Part { TORSO, HEAD, ARM, HAND, LEG }

var hip_l: Node3D
var hip_r: Node3D
var knee_l: Node3D
var knee_r: Node3D
var arm_l: Node3D
var arm_r: Node3D
var torso: Node3D

var _act := Act.IDLE
var _t := 0.0
var _from := Vector3.ZERO
var _to := Vector3.ZERO
var _run_time := RUN_TIME
var _cycles := 1.5                   # koşudaki adım döngüsü (kısa yaklaşmada yarım)
var _contact_cb: Callable
var _contact_done := false


var _gloves := false
var _kit := {}
var _look := {}
var _number_label: Label3D
var _name_label: Label3D
var _front_label: Label3D
var _mats := {}
## Gerçek 3D model (varsa). Eklem düğümleri (torso, hip_l...) yine kurulur ama
## görünmez: çarpışma kapsülleri ve poz hesabı onlardan yapılır, model onları izler.
## use_model = false: eski basit figür.
static var use_model := true
var _model: PawnModel
var _hidden := false
## Eklem pozu çarpışma için sürerken modelde oynayan görsel klip ("" = poz modeli oynatır).
var _visual := ""
# Model ile koşarak vuruş
var _mk_phase := 0
var _mk_t := 0.0
var _mk_jog := 0.0
var _mk_t0 := 0.0
var _mk_start := Vector3.ZERO
var _mk_target := Vector3.ZERO
var _mk_dir := Vector3.FORWARD


## Eski çağrı biçimi: düz renklerle forma.
func setup(shirt: Color, shorts := Color("f2f2f2"), socks := Color("f2f2f2"), gloves := Color(0, 0, 0, 0)) -> Pawn3D:
	var k := {"shirt": shirt, "shorts": shorts, "socks": socks, "trim": shorts,
		"pattern": "plain", "pattern_color": shorts, "text": ClubData.text_color(shirt)}
	return setup_kit(k, 0, "", {}, gloves)


## Rastgele görünüm (ten, saç rengi/biçimi, krampon).
static func random_look(rng: RandomNumberGenerator) -> Dictionary:
	return {
		"skin": SKINS[rng.randi() % SKINS.size()],
		"hair": HAIRS[rng.randi() % HAIRS.size()],
		"hair_style": HAIR_STYLES[rng.randi() % HAIR_STYLES.size()],
		"boots": BOOTS[rng.randi() % BOOTS.size()],
	}


## kit: ClubData.kit() sözlüğü. number 0 ise numara yazılmaz. look boşsa rastgele.
## gloves.a > 0 ise kaleci: eldiven ve uzun kollu forma.
func setup_kit(kit: Dictionary, number := 0, shirt_name := "", look := {}, gloves := Color(0, 0, 0, 0)) -> Pawn3D:
	_gloves = gloves.a > 0.0
	_kit = kit
	if look.is_empty():
		var rng := RandomNumberGenerator.new()
		rng.randomize()
		look = random_look(rng)
	_look = look
	for child in get_children():
		child.queue_free()
	_number_label = null
	_model = null
	_hidden = use_model and PawnModel.available()
	var skin: Color = look.get("skin", SKINS[1])
	var hair: Color = look.get("hair", HAIRS[2])
	var boots: Color = look.get("boots", BOOTS[0])
	var shorts: Color = kit.shorts
	var socks: Color = kit.socks
	var trim: Color = kit.get("trim", shorts)
	var shirt_mat := _shirt_material(kit)

	torso = _pivot(self, Vector3(0, HIP_Y, 0))
	# Şort: belde geniş, kalçada hafif genişleyen
	_part(torso, _cyl(0.165, 0.185, 0.24), Vector3(0, 0.0, 0), shorts, Vector3(1, 1, 0.78))
	_part(torso, _cyl(0.168, 0.168, 0.035), Vector3(0, 0.115, 0), shorts.darkened(0.12), Vector3(1, 1, 0.78))
	# Forma gövdesi: omuzda geniş, belde dar; önden arkaya basık
	_part_mat(torso, _cyl(0.205, 0.172, 0.54), Vector3(0, 0.38, 0), shirt_mat, Vector3(1, 1, 0.64))
	# Omuz hattı (gövdenin düz üst kapağını yuvarlatır)
	_part_mat(torso, _sphere(0.205), Vector3(0, 0.645, 0), shirt_mat, Vector3(1, 0.32, 0.64))
	# Yaka
	_part(torso, _torus(0.05, 0.072), Vector3(0, 0.69, 0), trim, Vector3(1, 1.4, 0.9))
	# Boyun ve baş
	_part(torso, _cyl(0.048, 0.054, 0.11), Vector3(0, 0.71, 0), skin)
	_part(torso, _sphere(0.104), Vector3(0, 0.81, -0.004), skin, Vector3(0.92, 1.1, 1.0))
	_part(torso, _sphere(0.06), Vector3(0, 0.755, -0.03), skin, Vector3(1.05, 0.7, 1.0))      # çene
	for s: float in [-1.0, 1.0]:
		_part(torso, _sphere(0.024), Vector3(s * 0.094, 0.805, 0.005), skin.darkened(0.06), Vector3(0.5, 1.0, 0.8))   # kulak
		_part(torso, _sphere(0.012), Vector3(s * 0.035, 0.82, -0.094), Color("1a1410"))                             # göz
		_part(torso, _box(Vector3(0.036, 0.008, 0.012)), Vector3(s * 0.036, 0.842, -0.096), hair.darkened(0.2))     # kaş
	_part(torso, _sphere(0.02), Vector3(0, 0.8, -0.104), skin.darkened(0.08), Vector3(0.8, 1.2, 1.0))   # burun
	_add_hair(String(look.get("hair_style", "short")), hair)

	var legs := []
	for s: float in [-1.0, 1.0]:
		var hip := _pivot(self, Vector3(s * 0.1, HIP_Y, 0))
		# Şort paçası + uyluk + diz
		_part(hip, _cyl(0.102, 0.096, 0.25), Vector3(0, -0.08, 0), shorts)
		_part(hip, _cyl(0.08, 0.06, 0.36), Vector3(0, -0.26, 0), skin)
		_part(hip, _sphere(0.062), Vector3(0, -THIGH + 0.01, -0.005), skin)
		var knee := _pivot(hip, Vector3(0, -THIGH, 0))
		# Tozluk dizin hemen altına kadar çıkar; baldır kası şişkin
		_part(knee, _cyl(0.064, 0.064, 0.04), Vector3(0, -0.05, 0), trim)
		_part(knee, _cyl(0.062, 0.042, 0.34), Vector3(0, -0.23, 0), socks)
		_part(knee, _sphere(0.052), Vector3(0, -0.15, 0.014), socks, Vector3(1.0, 1.7, 1.05))
		# Krampon: yüzlük + burun + taban
		var foot_y := -SHIN - 0.03
		_part(knee, _box(Vector3(0.092, 0.07, 0.2)), Vector3(0, foot_y + 0.005, -0.035), boots)
		_part(knee, _sphere(0.048), Vector3(0, foot_y - 0.002, -0.14), boots, Vector3(0.98, 0.72, 1.25))
		_part(knee, _box(Vector3(0.096, 0.018, 0.27)), Vector3(0, foot_y - 0.033, -0.06), boots.darkened(0.45))
		legs.append([hip, knee])
		# Kollar: omuz başı, kol (kısa kollu formada ten), el
		var shoulder := _pivot(torso, Vector3(s * 0.245, SHOULDER_Y - HIP_Y, 0))
		_part_mat(shoulder, _sphere(0.072), Vector3(0, -0.01, 0), shirt_mat)
		if _gloves:
			# Kaleci: uzun kollu forma + eldiven (bilek manşeti + geniş avuç)
			_part_mat(shoulder, _cyl(0.066, 0.05, 0.44), Vector3(0, -0.23, 0), shirt_mat)
			_part(shoulder, _cyl(0.052, 0.052, 0.03), Vector3(0, -0.45, 0), trim)
			_part(shoulder, _capsule(0.062, 0.12), Vector3(0, -0.47, 0), gloves.darkened(0.35))
			_part(shoulder, _box(Vector3(0.13, 0.17, 0.075)), Vector3(0, -0.565, 0), gloves)
		else:
			_part_mat(shoulder, _cyl(0.07, 0.062, 0.2), Vector3(0, -0.09, 0), shirt_mat)
			_part(shoulder, _cyl(0.063, 0.063, 0.025), Vector3(0, -0.19, 0), trim)
			_part(shoulder, _cyl(0.048, 0.036, 0.36), Vector3(0, -0.37, 0), skin)
			_part(shoulder, _sphere(0.042), Vector3(0, -0.565, -0.004), skin, Vector3(0.75, 1.15, 1.0))
		if s < 0.0:
			arm_l = shoulder
		else:
			arm_r = shoulder
	hip_l = legs[0][0]
	knee_l = legs[0][1]
	hip_r = legs[1][0]
	knee_r = legs[1][1]
	if _hidden:
		_model = PawnModel.new()
		add_child(_model)
		_model.build(kit, look, gloves)
	else:
		_build_labels(kit)
	set_shirt(number, shirt_name)
	_apply(POSE_IDLE, 0.0)
	if _model:
		_model.play_clip("idle", 0.0, randf() * 5.0)
	return self


## Forma sırtındaki numara ve isim (isim yalnızca İngilizce harf, ör. "YILMAZ").
func set_shirt(number: int, shirt_name := "") -> void:
	if _model:
		_model.set_shirt(number, shirt_name)
		return
	if _number_label == null:
		return
	var num := str(number) if number > 0 else ""
	_number_label.text = num
	_front_label.text = num
	var nm := PlayerProfile.to_kit_letters(shirt_name)
	_name_label.text = nm
	# Uzun isim omuz genişliğine sığsın diye küçülür.
	_name_label.pixel_size = minf(0.0021, 0.27 / maxf(1.0, nm.length() * 34.0))


func _build_labels(kit: Dictionary) -> void:
	var font := FontVariation.new()
	font.base_font = ThemeDB.fallback_font
	font.variation_embolden = 1.1
	var col: Color = kit.get("text", ClubData.text_color(kit.shirt))
	# İnce kontur: çubuklu formada yazı açık/koyu şeritte de okunur.
	var edge := Color("15181d") if col.get_luminance() > 0.5 else Color("f5f5f5")
	_number_label = _label3d(font, 110, 0.0021, col, edge)
	_number_label.position = Vector3(0, 0.37, 0.128)
	torso.add_child(_number_label)
	_name_label = _label3d(font, 44, 0.0021, col, edge)
	_name_label.position = Vector3(0, 0.555, 0.136)
	torso.add_child(_name_label)
	# Göğüste küçük numara (önü -Z: etiket 180° döner)
	_front_label = _label3d(font, 44, 0.0021, col, edge)
	_front_label.position = Vector3(0.075, 0.5, -0.133)
	_front_label.rotation = Vector3(0, PI, 0)
	torso.add_child(_front_label)


func _label3d(font: Font, size: int, px: float, col: Color, edge: Color) -> Label3D:
	var l := Label3D.new()
	l.font = font
	l.font_size = size
	l.pixel_size = px
	l.modulate = col
	l.outline_size = maxi(4, size / 12)
	l.outline_modulate = Color(edge, 0.85)
	l.double_sided = false
	l.shaded = true
	l.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return l


func _add_hair(style: String, hair: Color) -> void:
	match style:
		"bald":
			return
		"buzz":
			# Çok kısa: kafaya yapışık ince kat
			_part(torso, _hemi(0.108), Vector3(0, 0.818, 0.01), hair.lightened(0.08), Vector3(0.93, 0.95, 1.0), Vector3(0.38, 0, 0))
		"long":
			_part(torso, _hemi(0.118), Vector3(0, 0.815, 0.012), hair, Vector3(0.95, 1.05, 1.0), Vector3(0.32, 0, 0))
			_part(torso, _sphere(0.1), Vector3(0, 0.775, 0.05), hair, Vector3(1.05, 0.9, 0.75))   # enseye inen saç
		"curly":
			_part(torso, _hemi(0.124), Vector3(0, 0.82, 0.012), hair, Vector3(1.0, 1.2, 1.02), Vector3(0.3, 0, 0))
		_:
			_part(torso, _hemi(0.113), Vector3(0, 0.817, 0.012), hair, Vector3(0.95, 1.08, 1.0), Vector3(0.36, 0, 0))


## Forma kumaşı: düz ya da desenli (dikey/yatay çubuk) doku.
func _shirt_material(kit: Dictionary) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color.WHITE
	mat.roughness = 0.85
	var shirt: Color = kit.shirt
	var pc: Color = kit.get("pattern_color", kit.get("trim", shirt))
	var pattern := String(kit.get("pattern", "plain"))
	var img: Image
	match pattern:
		"stripes":
			img = Image.create(96, 4, false, Image.FORMAT_RGB8)
			for x in 96:
				var c := shirt if (x / 8) % 2 == 0 else pc
				for y in 4:
					img.set_pixel(x, y, c)
		"hoops":
			img = Image.create(4, 64, false, Image.FORMAT_RGB8)
			for y in 64:
				var c := shirt if (y / 8) % 2 == 0 else pc
				for x in 4:
					img.set_pixel(x, y, c)
		_:
			mat.albedo_color = shirt
			return mat
	mat.albedo_texture = ImageTexture.create_from_image(img)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	return mat


## Koşu yolunun başında, yüzü face_dir'e dönük durur.
func stand(pos: Vector3, face_dir: Vector3) -> void:
	_act = Act.IDLE
	position = pos
	_face(face_dir)
	_apply(POSE_IDLE, 0.0)
	_visual = ""
	if _model:
		_model.play_clip("idle", 0.25)


func face(face_dir: Vector3) -> void:
	_face(face_dir)


## from → plant arası koşar, sonra vurur. on_contact ayağın topa değdiği an çağrılır.
func start_kick(plant: Vector3, face_dir: Vector3, on_contact: Callable) -> void:
	if _model and _model.has_clip("strike"):
		_visual = ""
		_start_model_kick(plant, face_dir, on_contact)
		return
	_from = position
	_to = plant
	# Topun dibindeyse tek adım, koşu yolundaysa birkaç adım.
	var dist := Vector2(_from.x, _from.z).distance_to(Vector2(_to.x, _to.z))
	_run_time = clampf(dist / 2.8, 0.18, RUN_TIME)
	_cycles = 0.5 if dist < 0.8 else 1.5
	_face(face_dir)
	_contact_cb = on_contact
	_contact_done = false
	_t = 0.0
	_act = Act.KICK


func is_kicking() -> bool:
	return _act == Act.KICK


## Dışarıdan poz verir (kaleci, savunmacı). Kendi animasyonunu durdurur.
## keep_visual: modelde oynayan görsel klip sürsün (poz yalnızca çarpışma içindir).
func set_pose(p: Array, keep_visual := false) -> void:
	_act = Act.POSED
	if not keep_visual:
		_visual = ""
	_apply(p, 0.0)


## Modelde görsel klip oynatır (koşu, kaleci bekleyişi, kayarak müdahale...).
## Eklem pozu yine set_pose ile sürülür: çarpışma kapsülleri ondan hesaplanır.
## Model yoksa ya da klip yoksa false döner (eski figür pozla oynar).
func play_visual(clip: String, speed := 1.0, blend := 0.2, from := 0.0) -> bool:
	if _model == null or not _model.has_clip(clip):
		return false
	if _visual != clip:
		_visual = clip
		_model.play_clip(clip, blend, from, speed)
	else:
		_model.anim.speed_scale = speed
	return true


func has_clip(clip: String) -> bool:
	return _model != null and _model.has_clip(clip)


## Oynayan görsel klibin konumu (sn).
func visual_time() -> float:
	return _model.clip_time() if _model else 0.0


func clear_visual() -> void:
	_visual = ""


func visual_clip() -> String:
	return _visual


## Gövdenin dünya koordinatlarında çarpışma kapsülleri (Ball3D.bodies biçiminde).
## bounce: parça başına sekme katsayısı sözlüğü (Part → float).
func colliders(owner: Object, bounce := {}) -> Array:
	var out := []
	var t := torso.global_transform
	out.append([t * Vector3(0, -0.05, 0), t * Vector3(0, 0.6, 0), 0.2, owner, Part.TORSO, bounce.get(Part.TORSO, 0.45)])
	var head := t * Vector3(0, 0.79, 0)
	out.append([head, head, 0.13, owner, Part.HEAD, bounce.get(Part.HEAD, 0.5)])
	for arm: Node3D in [arm_l, arm_r]:
		var a := arm.global_transform
		out.append([a.origin, a * Vector3(0, -0.46, 0), 0.07, owner, Part.ARM, bounce.get(Part.ARM, 0.4)])
		var hand := a * Vector3(0, -0.54, 0)
		out.append([hand, hand, 0.1 if _gloves else 0.06, owner, Part.HAND, bounce.get(Part.HAND, 0.35)])
	for pair: Array in [[hip_l, knee_l], [hip_r, knee_r]]:
		var hip: Node3D = pair[0]
		var knee: Node3D = pair[1]
		var k := knee.global_transform
		out.append([hip.global_position, k.origin, 0.09, owner, Part.LEG, bounce.get(Part.LEG, 0.4)])
		out.append([k.origin, k * Vector3(0, -SHIN - 0.03, -0.06), 0.08, owner, Part.LEG, bounce.get(Part.LEG, 0.4)])
	return out


## İki eldivenin ortası (tutulan top burada durur).
func hands_center() -> Vector3:
	return (arm_l.global_transform * Vector3(0, -0.56, 0) + arm_r.global_transform * Vector3(0, -0.56, 0)) * 0.5


func _process(delta: float) -> void:
	if _act == Act.POSED:
		return
	if _model:
		if _act == Act.KICK:
			_model_kick(delta)
		return
	if _act == Act.IDLE:
		# Hafif nefes/ağırlık aktarımı
		_t += delta
		torso.position.y = HIP_Y + sin(_t * 2.4) * 0.006
		return
	_t += delta
	var t := _t
	if t < _run_time:
		var s := t / _run_time
		position = _from.lerp(_to, smoothstep(0.0, 1.0, s) * 0.85 + s * 0.15)
		var ph := s * TAU * _cycles
		var stride := 0.6
		var run := [
			stride * sin(ph), -0.25 - 0.65 * maxf(0.0, -cos(ph)),
			-stride * sin(ph), -0.25 - 0.65 * maxf(0.0, cos(ph)),
			-0.5 * sin(ph), 0.5 * sin(ph), 0.15, 0.15, 0.12]
		_apply(run, absf(sin(ph * 2.0)) * 0.05)
		return
	position = _to
	t -= _run_time
	if t < BACKSWING_TIME:
		_blend(_run_end_pose(), POSE_PLANT, t / BACKSWING_TIME)
		return
	t -= BACKSWING_TIME
	if t < STRIKE_TIME:
		var u := t / STRIKE_TIME
		_blend(POSE_PLANT, POSE_STRIKE, u * u)
		if not _contact_done and u >= CONTACT_AT:
			_contact_done = true
			if _contact_cb.is_valid():
				_contact_cb.call()
		return
	if not _contact_done:
		_contact_done = true
		if _contact_cb.is_valid():
			_contact_cb.call()
	t -= STRIKE_TIME
	if t < FOLLOW_TIME:
		_blend(POSE_STRIKE, POSE_FOLLOW, smoothstep(0.0, 1.0, t / FOLLOW_TIME))
		return
	t -= FOLLOW_TIME
	if t < SETTLE_TIME:
		_blend(POSE_FOLLOW, POSE_IDLE, smoothstep(0.0, 1.0, t / SETTLE_TIME))
		return
	_apply(POSE_IDLE, 0.0)
	_act = Act.IDLE
	_t = 0.0


# ================================================================== Model ile vuruş

## Mixamo "koşarak şut" klibi: oyuncu koşar, sağ ayakla vurur. Klibin kök hareketi
## silinmiştir; oyuncuyu kod taşır, böylece vuruş anında ayak ucu tam topa değer.
## Koşu yolu klipten uzunsa önce koşu klibi oynar.
func _start_model_kick(plant: Vector3, face_dir: Vector3, on_contact: Callable) -> void:
	var dir := Vector3(face_dir.x, 0, face_dir.z).normalized()
	var right := dir.cross(Vector3.UP).normalized()
	# shot_3d destek ayağının yerini verir (topun 0,16 m gerisi, 0,12 m solu): topu geri bul.
	var ball := plant + dir * 0.16 + right * 0.12
	_mk_target = ball - dir * PawnModel.STRIKE_TOE_FWD - right * PawnModel.STRIKE_TOE_RIGHT
	_mk_target.y = 0.0
	_mk_dir = dir
	_face(face_dir)
	_contact_cb = on_contact
	_contact_done = false
	_act = Act.KICK
	_mk_start = Vector3(position.x, 0, position.z)
	var d := Vector2(_mk_target.x - _mk_start.x, _mk_target.z - _mk_start.z).length()
	var zc := PawnModel.clip_root("strike", PawnModel.STRIKE_CONTACT).z
	var approach := zc - PawnModel.clip_root("strike", 0.0).z
	_mk_t = 0.0
	if d > approach:
		_mk_phase = 0
		_mk_jog = (d - approach) / PawnModel.JOG_SPEED
		_mk_t0 = 0.0
		_model.play_clip("jog", 0.15)
	else:
		# Topun dibinde: klibi kalan mesafeye denk gelen yerden başlat.
		_mk_t0 = 0.0
		var t := 0.0
		while t < PawnModel.STRIKE_CONTACT - 0.12:
			if zc - PawnModel.clip_root("strike", t).z <= d:
				break
			t += 1.0 / 60.0
		_mk_t0 = t
		_mk_phase = 1
		_model.play_clip("strike", 0.1, _mk_t0)


## Yerinde vuruş (pas sahnesinde arkadaşın bitirişi, uzaklaştırma): oyuncu
## yerinden kımıldamaz, yalnız vuruş hareketini yapar; ayak altı halkasıyla birlikte kalır.
func kick_in_place(on_contact: Callable) -> void:
	if not (_model and _model.has_clip("strike")):
		start_kick(position, Vector3(0, 0, -1).rotated(Vector3.UP, rotation.y), on_contact)
		return
	_visual = ""
	_contact_cb = on_contact
	_contact_done = false
	_act = Act.KICK
	_mk_phase = 2
	_mk_t0 = PawnModel.STRIKE_CONTACT - 0.3
	_model.play_clip("strike", 0.1, _mk_t0)


func _model_kick(delta: float) -> void:
	_mk_t += delta
	if _mk_phase == 2:
		var tt := _model.clip_time()
		if not _contact_done and tt >= PawnModel.STRIKE_CONTACT:
			_contact_done = true
			if _contact_cb.is_valid():
				_contact_cb.call()
		if tt >= PawnModel.clip_length("strike") - 0.02:
			_act = Act.IDLE
			_model.play_clip("idle", 0.35)
		return
	if _mk_phase == 0:
		var to := _mk_target - _mk_start
		var dist := minf(PawnModel.JOG_SPEED * _mk_t, maxf(0.0, to.length() - (PawnModel.clip_root("strike", PawnModel.STRIKE_CONTACT).z - PawnModel.clip_root("strike", 0.0).z)))
		position = _mk_start + to.normalized() * dist
		if _mk_t >= _mk_jog:
			_mk_phase = 1
			_mk_start = Vector3(position.x, 0, position.z)
			_mk_t0 = 0.0
			_model.play_clip("strike", 0.1)
		return
	var t := _model.clip_time()
	var z0 := PawnModel.clip_root("strike", _mk_t0).z
	var zc := PawnModel.clip_root("strike", PawnModel.STRIKE_CONTACT).z
	var zt := PawnModel.clip_root("strike", t).z
	if t <= PawnModel.STRIKE_CONTACT:
		var s := clampf((zt - z0) / maxf(0.01, zc - z0), 0.0, 1.0)
		position = _mk_start.lerp(_mk_target, s)
	else:
		position = _mk_target + _mk_dir * (zt - zc)
		if not _contact_done:
			_contact_done = true
			if _contact_cb.is_valid():
				_contact_cb.call()
	if t >= PawnModel.clip_length("strike") - 0.02:
		_act = Act.IDLE
		_model.play_clip("idle", 0.35)


func _run_end_pose() -> Array:
	var ph := TAU * _cycles
	return [0.6 * sin(ph), -0.25 - 0.65 * maxf(0.0, -cos(ph)), -0.6 * sin(ph), -0.25 - 0.65 * maxf(0.0, cos(ph)),
		-0.5 * sin(ph), 0.5 * sin(ph), 0.15, 0.15, 0.12]


func _blend(a: Array, b: Array, u: float) -> void:
	var p := []
	for i in a.size():
		p.append(lerpf(a[i], b[i], u))
	_apply(p, 0.0)


## Pozu eklemlere uygular. Pozitif uyluk açısı bacağı öne (-Z) kaldırır,
## negatif diz açısı baldırı geriye büker. İsteğe bağlı 10. ve 11. değerler
## bacakları yana açar (sol, sağ).
func _apply(p: Array, bounce: float) -> void:
	var side_l: float = p[9] if p.size() > 9 else 0.0
	var side_r: float = p[10] if p.size() > 10 else 0.0
	hip_l.rotation = Vector3(p[0], 0, -side_l)
	knee_l.rotation = Vector3(p[1], 0, 0)
	hip_r.rotation = Vector3(p[2], 0, side_r)
	knee_r.rotation = Vector3(p[3], 0, 0)
	arm_l.rotation = Vector3(p[4], 0, -p[6])
	arm_r.rotation = Vector3(p[5], 0, p[7])
	torso.rotation = Vector3(-p[8], 0, 0)
	# Ayaklar yerde kalsın: bükülen bacak kısalır, kalça o kadar alçalır
	# (yoksa çömelen oyuncunun ayakları havada kalır, top altından geçer).
	var reach_l := _leg_height(p[0], p[1], side_l)
	var reach_r := _leg_height(p[2], p[3], side_r)
	var drop := (THIGH + SHIN) - maxf(reach_l, reach_r)
	var y := HIP_Y - drop + bounce
	torso.position.y = y
	hip_l.position.y = y
	hip_r.position.y = y
	if _model and _act == Act.POSED and _visual == "":
		_model.drive(p, y - HIP_Y)


## Bacağın kalçadan aşağı dikey uzanımı (uyluk, diz ve yana açılma açılarından).
func _leg_height(thigh: float, knee: float, side: float) -> float:
	return (THIGH * cos(thigh) + SHIN * cos(thigh + knee)) * cos(side)


func _face(dir: Vector3) -> void:
	dir.y = 0.0
	if dir.length() < 0.001:
		return
	basis = Basis.looking_at(dir.normalized(), Vector3.UP)


# ================================================================== Parçalar

func _pivot(parent: Node3D, pos: Vector3) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	parent.add_child(n)
	return n


func _capsule(radius: float, height: float) -> CapsuleMesh:
	var m := CapsuleMesh.new()
	m.radius = radius
	m.height = maxf(height, radius * 2.0)
	m.radial_segments = 14
	m.rings = 4
	return m


func _cyl(top: float, bottom: float, height: float) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = top
	m.bottom_radius = bottom
	m.height = height
	m.radial_segments = 16
	m.rings = 1
	return m


func _sphere(radius: float) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = radius
	m.height = radius * 2.0
	m.radial_segments = 16
	m.rings = 9
	return m


func _hemi(radius: float) -> SphereMesh:
	var m := _sphere(radius)
	m.is_hemisphere = true
	m.height = radius
	return m


func _torus(inner: float, outer: float) -> TorusMesh:
	var m := TorusMesh.new()
	m.inner_radius = inner
	m.outer_radius = outer
	m.rings = 16
	m.ring_segments = 6
	return m


func _box(size: Vector3) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = size
	return m


func _part(parent: Node3D, mesh: Mesh, pos: Vector3, color: Color, scl := Vector3.ONE, rot := Vector3.ZERO) -> void:
	if _hidden:
		return
	var key := color.to_html()
	if not _mats.has(key):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.roughness = 0.8
		_mats[key] = mat
	_part_mat(parent, mesh, pos, _mats[key], scl, rot)


func _part_mat(parent: Node3D, mesh: Mesh, pos: Vector3, mat: Material, scl := Vector3.ONE, rot := Vector3.ZERO) -> void:
	if _hidden:
		return
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.scale = scl
	mi.rotation = rot
	parent.add_child(mi)
