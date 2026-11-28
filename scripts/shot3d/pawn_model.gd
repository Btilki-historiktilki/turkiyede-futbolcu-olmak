class_name PawnModel
extends Node3D
## Gerçek 3D oyuncu modeli (Mixamo "Bryce" + futbol animasyonları). Pawn3D'nin
## içinde durur ve iki biçimde oynar:
##   klip: Mixamo animasyonu (bekleme, koşu, koşarak şut)
##   poz:  Pawn3D'nin eklem açıları (kaleci, savunmacı, koşucu) kemiklere aktarılır
## Forma/şort/tozluk/krampon kulüp renklerine boyanır; sırtta isim + numara.
##
## Model +Z'ye bakar; Pawn3D'nin önü -Z olduğu için 180° döndürülür.

const MODEL_PATH := "res://models/player/bryce.fbx"
const CLIP_FILES := {
	"idle": "res://models/player/anim_idle.fbx",
	"jog": "res://models/player/anim_jog.fbx",
	"strike": "res://models/player/anim_strike_jog.fbx",
	"gk_idle": "res://models/player/anim_gk_idle.fbx",
	"gk_left": "res://models/player/anim_gk_sidestep.fbx",     # kalecinin soluna yan adım
	"gk_right": "res://models/player/anim_gk_sidestep2.fbx",   # sağına yan adım
	"tackle": "res://models/player/anim_tackle.fbx",
}
## Tek seferlik klipler (gerisi döngü).
const ONE_SHOT := ["strike", "tackle"]
## Yan adım kliplerinin hızı (kök hareketinden, m/sn).
const SIDESTEP_SPEED := {"gk_left": 2.15, "gk_right": 2.86}
## Koşarak şut klibinde sağ ayağın topa değdiği an (sn) ve o anda ayak ucunun
## kalçaya (kök hareketi silinmiş) göre yeri: ileri / sağa (m). Klipten ölçüldü.
const STRIKE_CONTACT := 0.433
const STRIKE_TOE_FWD := 0.63
const STRIKE_TOE_RIGHT := 0.21
## Koşu klibinin hızı (kök hareketinden: 1,97 m / 0,833 sn).
const JOG_SPEED := 2.36

static var _scene: PackedScene
static var _clips := {}            # ad → [oynatılan (kök sabit), asıl]
static var _body_mesh: ArrayMesh   # tozluk maskeli vücut (bütün oyuncular paylaşır)
static var _body_shader: Shader
static var _shirt_mesh: ArrayMesh  # sırt/göğüs bölgesi ve dinlenme konumu işaretli forma
static var _shirt_shader: Shader
static var _tried := false

var skeleton: Skeleton3D
var anim: AnimationPlayer
var _rest := {}                     # kemik → global dinlenme dönüşümü
var _b := {}                        # ad → kemik sırası
var _arm_base := {}                 # T-pozdaki kolu aşağı indiren dönüş
var _procedural := false
var _print_vp: SubViewport           # formaya basılan isim + numara (bir kez çizilir)
var _print_name: Label
var _print_number: Label
var _print_front: Label
var _print_plate: ColorRect


static func available() -> bool:
	if not _tried:
		_tried = true
		if ResourceLoader.exists(MODEL_PATH):
			_scene = load(MODEL_PATH)
			for k: String in CLIP_FILES:
				if ResourceLoader.exists(CLIP_FILES[k]):
					_clips[k] = _load_clip(CLIP_FILES[k], not ONE_SHOT.has(k))
	return _scene != null


static func _load_clip(path: String, loop: bool) -> Array:
	var holder: Node = (load(path) as PackedScene).instantiate()
	var ap: AnimationPlayer = holder.find_child("AnimationPlayer", true, false)
	var orig: Animation = ap.get_animation("mixamo_com")
	holder.free()
	var play: Animation = orig.duplicate(true)
	# Kök hareketini sil: kalça yalnız yukarı-aşağı oynar, yeri kod belirler.
	var t := play.find_track(NodePath("Skeleton3D:mixamorig_Hips"), Animation.TYPE_POSITION_3D)
	if t >= 0 and play.track_get_key_count(t) > 0:
		var first: Vector3 = play.track_get_key_value(t, 0)
		for k in play.track_get_key_count(t):
			var v: Vector3 = play.track_get_key_value(t, k)
			play.track_set_key_value(t, k, Vector3(first.x, v.y, first.z))
	play.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
	return [play, orig]


## Asıl klipte kalçanın t anındaki yeri (kök hareketi dahil).
static func clip_root(clip: String, t: float) -> Vector3:
	var orig: Animation = _clips[clip][1]
	var tr := orig.find_track(NodePath("Skeleton3D:mixamorig_Hips"), Animation.TYPE_POSITION_3D)
	return orig.position_track_interpolate(tr, t)


static func clip_length(clip: String) -> float:
	return (_clips[clip][0] as Animation).length


func build(kit: Dictionary, look: Dictionary, gloves: Color) -> void:
	var m: Node3D = _scene.instantiate()
	m.rotation.y = PI
	add_child(m)
	skeleton = m.get_node("Skeleton3D")
	anim = m.get_node("AnimationPlayer")
	var lib := AnimationLibrary.new()
	for k: String in _clips:
		lib.add_animation(k, _clips[k][0])
	anim.add_animation_library("p", lib)
	for i in skeleton.get_bone_count():
		_rest[i] = skeleton.get_bone_global_rest(i)
		_b[skeleton.get_bone_name(i).trim_prefix("mixamorig_")] = i
	for side: String in ["Left", "Right"]:
		var a: int = _b[side + "Arm"]
		var f: int = _b[side + "ForeArm"]
		var dir: Vector3 = ((_rest[f] as Transform3D).origin - (_rest[a] as Transform3D).origin).normalized()
		_arm_base[side] = Quaternion(dir, Vector3.DOWN)
	_build_print(kit)
	_paint(m, kit, look)
	if gloves.a > 0.0:
		_add_gloves(gloves)
	for mi: MeshInstance3D in m.find_children("*", "MeshInstance3D", true, false):
		mi.extra_cull_margin = 0.5


# ================================================================== Klipler

func play_clip(clip: String, blend := 0.2, from := 0.0, speed := 1.0) -> void:
	if not _clips.has(clip):
		return
	_procedural = false
	anim.speed_scale = speed
	anim.play("p/" + clip, blend)
	if from > 0.0:
		anim.seek(from, true)


func clip_time() -> float:
	return anim.current_animation_position


func has_clip(clip: String) -> bool:
	return _clips.has(clip)


# ================================================================== Poz aktarımı

## Pawn3D pozunu kemiklere uygular. p: Pawn3D poz dizisi; hip_dy: kalçanın inişi.
func drive(p: Array, hip_dy: float) -> void:
	if not _procedural:
		_procedural = true
		anim.stop()
		skeleton.reset_bone_poses()
	var side_l: float = p[9] if p.size() > 9 else 0.0
	var side_r: float = p[10] if p.size() > 10 else 0.0
	var h: int = _b.Hips
	var g_h := Transform3D(_rest[h].basis, _rest[h].origin + Vector3(0, hip_dy, 0))
	var m_h := Transform3D(Basis(), Vector3(0, hip_dy, 0))
	_set_local(h, Transform3D(), g_h)
	# Gövde eğimi
	var sp: int = _b.Spine
	var rs := Basis(_px(-p[8]))
	var g_sp := Transform3D(rs * _rest[sp].basis, m_h * _rest[sp].origin)
	_set_local(sp, g_h, g_sp)
	var m_sp := g_sp * (_rest[sp] as Transform3D).affine_inverse()
	# Kollar (omuz gövdeyle birlikte döner)
	for s: Array in [["Left", p[4], -p[6]], ["Right", p[5], p[7]]]:
		var arm: int = _b[s[0] + "Arm"]
		var sh: int = _b[s[0] + "Shoulder"]
		var r := rs * Basis(_px(s[1]) * _pz(s[2]) * _arm_base[s[0]])
		var g_sh := m_sp * (_rest[sh] as Transform3D)
		var g_arm := Transform3D(r * _rest[arm].basis, m_sp * _rest[arm].origin)
		_set_local(arm, g_sh, g_arm)
	# Bacaklar
	for s: Array in [["Left", p[0], p[1], -side_l], ["Right", p[2], p[3], side_r]]:
		var ul: int = _b[s[0] + "UpLeg"]
		var lg: int = _b[s[0] + "Leg"]
		var r_leg := Basis(_px(s[1]) * _pz(s[3]))
		var g_ul := Transform3D(r_leg * _rest[ul].basis, m_h * _rest[ul].origin)
		_set_local(ul, g_h, g_ul)
		var m_ul := g_ul * (_rest[ul] as Transform3D).affine_inverse()
		var g_lg := Transform3D(r_leg * Basis(_px(s[2])) * _rest[lg].basis, m_ul * _rest[lg].origin)
		_set_local(lg, g_ul, g_lg)


## Pawn3D eksenlerinde dönüşler (model 180° döndüğü için X ve Z ters).
func _px(a: float) -> Quaternion:
	return Quaternion(Vector3(-1, 0, 0), a)


func _pz(a: float) -> Quaternion:
	return Quaternion(Vector3(0, 0, -1), a)


func _set_local(bone: int, parent_global: Transform3D, global: Transform3D) -> void:
	var l := parent_global.affine_inverse() * global
	skeleton.set_bone_pose_position(bone, l.origin)
	skeleton.set_bone_pose_rotation(bone, l.basis.get_rotation_quaternion())


# ================================================================== Forma

func _paint(m: Node3D, kit: Dictionary, look: Dictionary) -> void:
	var skin: Color = look.get("skin", Color("d39f76"))
	var hair: Color = look.get("hair", Color("2b1d14"))
	var boots: Color = look.get("boots", Color("161616"))
	for mi: MeshInstance3D in m.find_children("*", "MeshInstance3D", true, false):
		var orig: StandardMaterial3D = mi.mesh.surface_get_material(0)
		var n := String(mi.name)
		if n.contains("Shirt"):
			mi.mesh = _masked_shirt(mi.mesh)
			if _shirt_shader == null:
				_shirt_shader = load("res://shaders/player_shirt.gdshader")
			var sm := ShaderMaterial.new()
			sm.shader = _shirt_shader
			sm.set_shader_parameter("shirt_color", kit.shirt)
			sm.set_shader_parameter("pattern_color", kit.get("pattern_color", kit.shirt))
			sm.set_shader_parameter("pattern", {"stripes": 1, "hoops": 2}.get(String(kit.get("pattern", "plain")), 0))
			sm.set_shader_parameter("normal_tex", orig.normal_texture)
			sm.set_shader_parameter("print_tex", _print_vp.get_texture())
			mi.material_override = sm
		elif n.contains("Shorts"):
			mi.material_override = _cloth(orig, kit.shorts, "plain", kit.shorts)
		elif n.contains("Sneakers"):
			var mat: StandardMaterial3D = orig.duplicate()
			mat.albedo_color = boots.lightened(0.15)
			mi.material_override = mat
		elif n.contains("Body"):
			mi.mesh = _masked_body(mi.mesh)
			var sm := ShaderMaterial.new()
			if _body_shader == null:
				_body_shader = load("res://shaders/player_body.gdshader")
			sm.shader = _body_shader
			sm.set_shader_parameter("albedo_tex", orig.albedo_texture)
			sm.set_shader_parameter("normal_tex", orig.normal_texture)
			# Dokudaki ten ~ (0,86 0,68 0,58): istenen tene oranla çarp.
			sm.set_shader_parameter("skin_tint", Color(skin.r / 0.86, skin.g / 0.68, skin.b / 0.58))
			sm.set_shader_parameter("sock_color", kit.socks)
			sm.set_shader_parameter("sock_trim", kit.get("trim", kit.socks))
			mi.material_override = sm
		elif n.contains("Hair"):
			if String(look.get("hair_style", "")) == "bald":
				mi.visible = false
				continue
			var mat: StandardMaterial3D = orig.duplicate()
			# Dokudaki saç ~ (0,33 0,24 0,17)
			mat.albedo_color = Color(hair.r / 0.33, hair.g / 0.24, hair.b / 0.17)
			mi.material_override = mat


func _cloth(orig: StandardMaterial3D, color: Color, pattern: String, pc: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.85
	mat.normal_enabled = orig.normal_enabled
	mat.normal_texture = orig.normal_texture
	mat.normal_scale = 0.6
	if pattern == "stripes" or pattern == "hoops":
		var img: Image
		if pattern == "stripes":
			img = Image.create(64, 4, false, Image.FORMAT_RGB8)
			for x in 64:
				for y in 4:
					img.set_pixel(x, y, color if (x / 8) % 2 == 0 else pc)
		else:
			img = Image.create(4, 64, false, Image.FORMAT_RGB8)
			for y in 64:
				for x in 4:
					img.set_pixel(x, y, color if (y / 8) % 2 == 0 else pc)
		mat.albedo_color = Color.WHITE
		mat.albedo_texture = ImageTexture.create_from_image(img)
		# Modelin UV'si atlas: desen nesne uzayından yansıtılır (8 şerit ~ 0,6 m).
		mat.uv1_triplanar = true
		mat.uv1_scale = Vector3(1.6, 1.6, 1.6)
		# Normal haritası atlas UV'sine bağlı; triplanar'da kapatılır.
		mat.normal_enabled = false
	return mat


## Vücut ağının kopyası; dizin altıyla ayak bileği arası (tozluk) köşe renginde işaretli.
static func _masked_body(mesh: Mesh) -> ArrayMesh:
	if _body_mesh != null:
		return _body_mesh
	var arrays := mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var cols := PackedColorArray()
	cols.resize(verts.size())
	for i in verts.size():
		var y := verts[i].y
		var sock := 1.0 if y > 0.08 and y < 0.45 else 0.0
		var trim := 1.0 if y > 0.40 and y < 0.45 else 0.0
		cols[i] = Color(sock, trim, 0.0)
	arrays[Mesh.ARRAY_COLOR] = cols
	var flags := 0
	if (arrays[Mesh.ARRAY_BONES] as PackedInt32Array).size() == verts.size() * 8:
		flags = Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
	_body_mesh = ArrayMesh.new()
	_body_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, flags)
	return _body_mesh


# ================================================================== Forma baskısı

## Formanın dinlenme pozundaki ağı: UV2 = (x, y) konumu, köşe rengi r = sırt, g = göğüs.
static func _masked_shirt(mesh: Mesh) -> ArrayMesh:
	if _shirt_mesh != null:
		return _shirt_mesh
	var arrays := mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var uv2 := PackedVector2Array()
	var cols := PackedColorArray()
	uv2.resize(verts.size())
	cols.resize(verts.size())
	for i in verts.size():
		var v := verts[i]
		uv2[i] = Vector2(v.x, v.y)
		# Kolları dışarıda bırak: gövdenin ortası (|x| < 0,2) ve yönü arka / ön.
		var torso := absf(v.x) < 0.2
		cols[i] = Color(1.0 if torso and norms[i].z < -0.2 else 0.0, 1.0 if torso and norms[i].z > 0.2 else 0.0, 0.0)
	arrays[Mesh.ARRAY_TEX_UV2] = uv2
	arrays[Mesh.ARRAY_COLOR] = cols
	var flags := 0
	if (arrays[Mesh.ARRAY_BONES] as PackedInt32Array).size() == verts.size() * 8:
		flags = Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
	_shirt_mesh = ArrayMesh.new()
	_shirt_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, flags)
	return _shirt_mesh


## Baskı dokusu 512x768: üst 512x512 sırt (isim + numara), alt sol 256x256 göğüs numarası.
func _build_print(kit: Dictionary) -> void:
	_print_vp = SubViewport.new()
	_print_vp.size = Vector2i(512, 768)
	_print_vp.transparent_bg = true
	_print_vp.disable_3d = true
	_print_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_print_vp)
	var font := FontVariation.new()
	font.base_font = ThemeDB.fallback_font
	font.variation_embolden = 1.0
	var col: Color = kit.get("text", ClubData.text_color(kit.shirt))
	var edge := Color("15181d") if col.get_luminance() > 0.5 else Color("f5f5f5")
	# Desenli formada isim düz bir bant üstüne basılır (çubukların üstünde okunur).
	if String(kit.get("pattern", "plain")) != "plain":
		var plate := ColorRect.new()
		plate.color = kit.shirt
		plate.position = Vector2(56, 28)
		plate.size = Vector2(400, 76)
		_print_vp.add_child(plate)
		_print_plate = plate
	_print_name = _print_label(font, 64, col, edge, Rect2(0, 20, 512, 90))
	_print_number = _print_label(font, 300, col, edge, Rect2(0, 95, 512, 400))
	_print_front = _print_label(font, 150, col, edge, Rect2(0, 512, 256, 256))


func _print_label(font: Font, size: int, col: Color, edge: Color, rect: Rect2) -> Label:
	var l := Label.new()
	var ls := LabelSettings.new()
	ls.font = font
	ls.font_size = size
	ls.font_color = col
	ls.outline_size = maxi(4, size / 16)
	ls.outline_color = Color(edge, 0.8)
	l.label_settings = ls
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.position = rect.position
	l.size = rect.size
	l.clip_text = false
	_print_vp.add_child(l)
	return l


func set_shirt(number: int, shirt_name: String) -> void:
	var num := str(number) if number > 0 else ""
	_print_number.text = num
	_print_front.text = num
	var nm := PlayerProfile.to_kit_letters(shirt_name)
	_print_name.text = nm
	# Uzun isim sırta sığsın.
	_print_name.label_settings.font_size = clampi(int(470.0 / maxf(1.0, nm.length() * 0.62)), 30, 64)
	if _print_plate:
		_print_plate.visible = nm != ""
		var w := clampf(nm.length() * _print_name.label_settings.font_size * 0.66 + 40.0, 120.0, 480.0)
		_print_plate.position.x = 256.0 - w * 0.5
		_print_plate.size.x = w
	_print_vp.render_target_update_mode = SubViewport.UPDATE_ONCE


func _add_gloves(gloves: Color) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = gloves
	mat.roughness = 0.7
	for side: String in ["Left", "Right"]:
		var ba := BoneAttachment3D.new()
		ba.bone_name = "mixamorig_%sHand" % side
		skeleton.add_child(ba)
		var box := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.12, 0.17, 0.07)
		box.mesh = bm
		box.material_override = mat
		# Kemiğin yerel Y'si parmaklara doğru: eldiven avucu örter.
		box.position = Vector3(0, 0.07, 0)
		ba.add_child(box)
