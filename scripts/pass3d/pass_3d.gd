class_name Pass3D
extends Shot3D
## 3D pas sahnesi. Şut sahnesiyle aynı kontrol: topa dokun, geriye çek, bırak
## (yön + güç), sonra büyük topta vuruş noktası:
##   ortadan → yerden pas, alttan → havadan pas / orta, üstten → sert yerden pas,
##   yandan → kavisli pas.
## Takım arkadaşları koşu yapar, savunmacılar markajlar, biri pası atacak
## oyuncuya baskıya gelir. Oku çekmeye başlayınca herkes durur (karar süresi biter).
##
## Pas atılınca topa yalnızca ilgili oyuncular gider: pasın gittiği arkadaş, onu
## tutan savunmacı ve topun tam yolunda kalanlar. Diğerleri yerinde kalır.
## Bitiriş sahnelerinde (orta, ara pası, korner) top ceza sahası civarında
## arkadaşa ulaşırsa yapay zekâ kafa/vole vurur (asist fırsatı). Rakip topu
## alırsa ya da topa çok yakınsa uzaklaştırır, atak biter. Kale alanına gelen
## ortayı kaleci alabilir.

enum PassResult { NONE, COMPLETE, INTERCEPTED, OUT, LOST, GOAL, CLEARED, CLAIMED, ASSIST, CHANCE, SHOT_GOAL, SHOT_MISS }
## PASS: pas uçuyor; FINISH: arkadaşın (yapay zekâ) şutu; SHOT: oyuncunun kendi şutu.
enum Phase { PASS, FINISH, SHOT, RETURN }

## Pas (ve varsa ardından gelen bitiriş) bitti. info: length, forward, called,
## receiver_index; bitiriş varsa info.shot = {xg, header, result}.
signal pass_finished(result: PassResult, info: Dictionary)

const RUNNER_POOL := 10
const SIM_DT := 1.0 / 30.0
const SIM_STEPS := 150
const PASS_MIN_SPEED := 8.0
const PASS_MAX_SPEED := 25.0
const MAX_PASS_TIME := 6.0
const LANE_REACH := 1.6          # topun yoluna bu kadar yakın oyuncu (ilgisiz olsa da) topa gider
const DUEL_WINDOW := 0.25        # rakip topa bu kadar geç kalsa da ikili mücadeleye girer (sn)
const FINISH_RANGE := 27.0       # kaleye bu kadar yakın top alan arkadaş vurur (ceza sahası önü dahil)
const PERSONAL_SPACE := 0.7      # iki oyuncu birbirine bundan fazla yaklaşamaz (iç içe geçmesinler)
const DUEL_SIDE := 0.6           # hava topu mücadelesinde rakip bu mesafede omuz omuza sıçrar
const KEEPER_CLAIM_H := 2.6      # kalecinin ortayı alabildiği en yüksek top
const KEEPER_RUN := 5.0

# --- Yapay zekâ bitirişi (B: xG zarı) ---
# Sonuç önce gol ihtimaline göre zarla belirlenir, vuruş ona göre yönlendirilir.
# Gol olmayan vuruşların dağılımı:
const MISS_SAVE := 0.55          # kaleci kurtarır
const MISS_WIDE := 0.35          # yandan / üstten auta
# kalan %10: direğin dış yüzünden döner

## Pas sahneleri. Konumlar kaleye göre (z = kale çizgisinden uzaklık).
## "side": true olan x değerleri topun bulunduğu kanadın işaretiyle çarpılır.
## "finish": true → top kaleye yakın arkadaşa ulaşırsa yapay zekâ vurur.
const PASS_SCENES := [
	{
		"name": "Orta saha, ileri pas",
		"spot": {"x": [-3.0, 3.0], "z": [38.0, 44.0]},
		"look": Vector3(0, 0, 14),
		"camera": {"pitch": 40.0, "back": 5.5, "ahead": 10.0, "fov": 50.0},
		"mates": [
			{"x": [-4.0, 4.0], "z": [19.0, 24.0], "run": Vector3(0, 0, -1), "run_len": 6.0, "called": true},
			{"x": [16.0, 22.0], "z": [26.0, 32.0], "run": Vector3(-0.3, 0, -1), "run_len": 5.0},
			{"x": [-12.0, -8.0], "z": [44.0, 49.0]},
		],
		"opps": [
			{"mark": 0, "offset": Vector3(1.8, 0, -0.3)},   # stoper forvetle aynı hizada, yanda
			{"mark": 1, "offset": Vector3(-1.5, 0, -1.5)},
			{"x": [-7.5, -5.0], "z": [30.0, 33.0]},          # orta saha: pas koridorunu bir yandan kapatır
			{"press": true, "dist": [6.5, 8.0], "angle_range": [45.0, 65.0]},   # yandan gelir, orta koridor açık
		],
	},
	{
		"name": "Kanattan orta",
		"finish": true,
		"spot": {"x": [22.0, 28.0], "z": [12.0, 19.0], "side": true},
		"look": Vector3(0, 0, 9),
		"camera": {"pitch": 36.0, "back": 5.0, "ahead": 8.0, "fov": 52.0},
		"mates": [
			{"x": [5.0, 7.0], "z": [13.0, 15.0], "side": true, "run_to": Vector3(2.5, 0, 5.5), "run_len": 6.0, "called": true},
			{"x": [-1.5, 1.5], "z": [13.0, 15.0], "run_to": Vector3(0, 0, 9.0), "run_len": 4.0},
			{"x": [9.0, 12.0], "z": [19.0, 22.0], "side": true},
		],
		"opps": [
			{"mark": 0, "offset": Vector3(-0.8, 0, -1.0), "side": true},
			{"mark": 1, "offset": Vector3(0.0, 0, -1.1)},
			{"x": [2.5, 4.0], "z": [4.0, 6.0], "side": true},
			{"press": true, "dist": [6.0, 7.5]},
		],
	},
	{
		"name": "Kanatta ileri pas",
		"spot": {"x": [25.0, 29.0], "z": [42.0, 48.0], "side": true},
		"look": Vector3(20, 0, 24),
		"camera": {"pitch": 38.0, "back": 5.5, "ahead": 9.0, "fov": 52.0},
		"mates": [
			{"x": [27.0, 30.0], "z": [30.0, 34.0], "side": true, "run": Vector3(0, 0, -1), "run_len": 7.0, "called": true},
			{"x": [10.0, 14.0], "z": [40.0, 45.0], "side": true},
			{"x": [2.0, 6.0], "z": [26.0, 30.0], "side": true, "run": Vector3(0, 0, -1), "run_len": 4.0},
		],
		"opps": [
			{"mark": 0, "offset": Vector3(-1.2, 0, -1.0), "side": true},
			{"mark": 1, "offset": Vector3(-1.0, 0, -1.5), "side": true},
			{"mark": 2, "offset": Vector3(-0.8, 0, -0.8), "side": true},
			{"press": true, "dist": [6.5, 8.0], "angle": 30.0},
		],
	},
	{
		"name": "Kanat değiştirme",
		"spot": {"x": [-4.0, 4.0], "z": [36.0, 42.0]},
		"look": Vector3(18, 0, 30),
		"look_side": true,       # kamera pasın gideceği kanada bakar
		"camera": {"pitch": 42.0, "back": 6.0, "ahead": 9.0, "fov": 56.0},
		"mates": [
			{"x": [24.0, 28.0], "z": [30.0, 36.0], "side": true, "run": Vector3(0, 0, -1), "run_len": 5.0, "called": true},
			{"x": [-24.0, -20.0], "z": [32.0, 38.0], "side": true},
			{"x": [-2.0, 2.0], "z": [23.0, 26.0]},
		],
		"opps": [
			{"mark": 1, "offset": Vector3(1.0, 0, -1.0), "side": true},   # topu isteyen kanat boşta
			{"mark": 2, "offset": Vector3(0.6, 0, -0.8)},
			{"x": [-5.0, -1.0], "z": [30.0, 33.0], "side": true},
			{"press": true, "dist": [6.5, 8.0]},
		],
	},
	{
		"name": "Ceza sahası önü, ara pas",
		"finish": true,
		# Pas arkadaşa ulaşabiliyorsa onu tutan savunmacıyla ikili mücadele olur;
		# kazanırsa adamından kurtulup şut çeker (savunmacı: 1. lig %35, +%5/lig).
		"duel_on_receive": true,
		# Kale görünüyor: kaleye nişan alınırsa şut, arkadaşa nişan alınırsa pas.
		"can_shoot": true,
		"duel_base": 0.4,
		"duel_step": 0.05,
		"spot": {"x": [-6.0, 6.0], "z": [23.0, 27.0]},
		"look": Vector3(0, 0, 8),
		"camera": {"pitch": 34.0, "back": 5.5, "ahead": 8.0, "fov": 50.0},
		"mates": [
			{"x": [-1.0, 1.0], "z": [14.5, 16.5], "run": Vector3(0, 0, -1), "run_len": 5.0, "called": true},
			{"x": [6.0, 8.0], "z": [14.0, 16.0], "side": true, "run_to": Vector3(3.0, 0, 8.0), "run_len": 5.0},
			{"x": [17.0, 20.0], "z": [19.0, 22.0], "side": true},
		],
		"opps": [
			{"mark": 0, "offset": Vector3(1.0, 0, -0.5)},
			{"mark": 1, "offset": Vector3(-1.0, 0, -0.6), "side": true},
			{"mark": 2, "offset": Vector3(-1.2, 0, -1.2), "side": true},
			{"press": true, "dist": [6.0, 7.5]},
		],
	},
	{
		"name": "Korner",
		"finish": true,
		# Kornerde arkadaşa ulaşan topta savunmanın ikili mücadele şansı biraz düşük.
		"duel_base": 0.42,
		"duel_step": 0.04,
		"set_piece": true,
		"spot": {"corner": true},
		"look": Vector3(0, 0, 9),
		# Top ekranın alt dörtte birinde: kale ve ceza sahası üstte görünür, aşağı
		# çekmek için yer kalır (eski açıda top ekranın altında kalıyordu).
		"camera": {"pitch": 45.0, "back": 8.0, "ahead": 9.0, "fov": 50.0},
		"keeper_line": 0.6,
		"mates": [
			{"x": [5.0, 7.0], "z": [7.0, 9.0], "side": true, "run_to": Vector3(2.2, 0, 4.0), "run_len": 4.0},
			{"x": [-0.5, 1.5], "z": [11.0, 12.5], "run_to": Vector3(0.5, 0, 6.5), "run_len": 5.0, "called": true},
			{"x": [-5.0, -3.5], "z": [8.0, 10.0], "side": true, "run_to": Vector3(-2.8, 0, 4.5), "run_len": 4.5},
			{"x": [-2.0, 2.0], "z": [17.5, 19.0]},
		],
		"opps": [
			{"mark": 0, "offset": Vector3(-0.4, 0, -0.8), "side": true},
			{"mark": 1, "offset": Vector3(0.3, 0, -0.8)},
			{"mark": 2, "offset": Vector3(0.4, 0, -0.8), "side": true},
			{"mark": 3, "offset": Vector3(0.0, 0, -1.5)},
			{"x": [2.8, 3.4], "z": [1.0, 1.8], "side": true},
			{"x": [-1.0, 1.0], "z": [4.0, 5.0]},
		],
	},
	{
		# Kanattan çizgiye inildi: geri pas (cutback) penaltı noktasına koşana,
		# yakın direğe koşana ya da ceza sahası yayına. Yerden pas savunmanın
		# arkasında kalan arkadaşa ulaşırsa yapay zekâ vurur (asist fırsatı).
		"name": "Çizgiden geri pas",
		"finish": true,
		# Geri paste savunma topa geç döner: ikili mücadele daha az kaybedilir.
		"duel_base": 0.3,
		"duel_step": 0.05,
		"spot": {"x": [11.0, 16.0], "z": [1.8, 4.0], "side": true},
		"look": Vector3(0, 0, 10),
		"camera": {"pitch": 40.0, "back": 4.5, "ahead": 7.0, "fov": 54.0},
		"mates": [
			{"x": [-1.0, 2.5], "z": [12.5, 15.0], "run_to": Vector3(0.5, 0, 9.5), "run_len": 3.5, "called": true},
			{"x": [5.0, 7.0], "z": [7.0, 9.0], "side": true, "run_to": Vector3(3.2, 0, 3.2), "run_len": 4.0},
			{"x": [-2.0, 2.0], "z": [18.5, 20.5], "run_to": Vector3(0, 0, 16.5), "run_len": 2.5},
		],
		"opps": [
			# Yakın direğe koşan sıkı tutulur; penaltı noktasına gelen geç fark edilir.
			{"mark": 1, "offset": Vector3(-0.5, 0, -0.7), "side": true},
			{"mark": 0, "offset": Vector3(2.4, 0, -2.0)},
			{"x": [-4.0, -2.5], "z": [3.0, 5.0], "side": true},
			# Baskı çizgi boyunca yakın direkten gelir (geri pas koridoru açık kalır).
			{"press": true, "x": [6.0, 7.5], "z": [0.8, 1.8], "side": true},
		],
	},
	{
		# Duvar pası: ceza sahası önündeki arkadaşa ver, o tek dokunuşla savunmanın
		# arkasına geri versin; koşup ceza sahasında şutu sen çek. Dönüş pası
		# kesilebilir; şut anında arkadan kovalayan rakip ve karar süresi var.
		"name": "Duvar pası",
		"one_two": true,
		"spot": {"x": [-6.0, 6.0], "z": [25.0, 29.0]},
		"look": Vector3(0, 0, 14),
		"camera": {"pitch": 36.0, "back": 5.5, "ahead": 8.0, "fov": 50.0},
		"mates": [
			{"x": [-4.0, 4.0], "z": [18.0, 20.0], "called": true},
			{"x": [12.0, 16.0], "z": [17.0, 21.0], "side": true, "run": Vector3(0, 0, -1), "run_len": 3.0},
			{"x": [-16.0, -12.0], "z": [22.0, 26.0], "side": true},
		],
		"opps": [
			{"mark": 0, "offset": Vector3(0.0, 0, -1.0)},
			{"mark": 1, "offset": Vector3(-1.0, 0, -1.0), "side": true},
			{"x": [-2.5, 2.5], "z": [7.5, 9.0]},
			# Baskı yandan gelir: duvar arkadaşına giden koridor açık kalır.
			{"press": true, "dist": [5.0, 6.5], "angle_range": [75.0, 105.0]},
		],
	},
]

var runners: Array[Runner3D] = []
var mates: Array[Runner3D] = []
var opps: Array[Runner3D] = []
var pass_scen: Dictionary = PASS_SCENES[0]
var pass_from := Vector3.ZERO
var pass_result := PassResult.NONE
var pass_info := {}
var phase := Phase.PASS
var assists := 0
var own_goals := 0                   # oyuncunun kendi şutundan golleri
var finisher: Runner3D = null
var last_xg := 0.0
var _side := 1.0
var _race_winner: Runner3D = null
var _race_time := INF
var _keeper_claim := false
var _claim_point := Vector3.ZERO
var _finish_header := false
var _contact_ball := Vector3.ZERO      # vuruşa kadar topun beklediği nokta (kafa/ayak)
var _hold_ball := false
var _duel_opp: Runner3D = null
## Her pozisyonun kimliği: gecikmeli vuruş çağrıları (kafa/uzaklaştırma) eski
## pozisyondan kalmışsa yeni topa dokunmasın.
var _moment_id := 0
var _shot_plan := ""                 # bitiriş planı: goal / save / wide / post

# --- Duvar pası ---
const ONE_TWO_RUN_SPEED := 7.2       # oyuncunun dönüş pasına koşusu (m/sn)
var _one_two_stage := 0              # 0: ilk pas, 1: dönüş pası yolda, 2: şut
var _ret_mate: Runner3D = null
var _ret_cut: Runner3D = null        # dönüş pasını kesecek rakip (varsa)
var _ret_from := Vector3.ZERO
var _ret_to := Vector3.ZERO
var _ret_ball_t := -1.0              # topun dönüşte geçen süresi (-1: arkadaş henüz vurmadı)
var _ret_ball_time := 1.0
var _run_from := Vector3.ZERO
var _run_to := Vector3.ZERO
var _run_t := 0.0
var _run_time := 1.5
var _run_phase := 0.0


func _ready() -> void:
	rng.randomize()
	for i in RUNNER_POOL:
		var r := Runner3D.new()
		add_child(r)
		r.setup(Runner3D.Team.MATE)
		r.nick = ClubData.SURNAMES[rng.randi() % ClubData.SURNAMES.size()]
		r.reached_ball.connect(_on_reached_ball)
		r.retire()
		runners.append(r)
	super._ready()
	spin_picker.top_label = "sert, yerden"
	spin_picker.bottom_label = "havadan pas / orta"


func _scenario_count() -> int:
	return PASS_SCENES.size()


func _update_hud() -> void:
	if moment_mode:
		hud_label.text = _moment_title
		return
	hud_label.text = "Pas %d/%d  Asist %d  Gol %d" % [goals, shots_taken, assists, own_goals]
	scene_button.text = "Pas %d" % scenario_id
	tier_button.text = "Lig %d" % tier


func _prepare_shot(snap_camera := false) -> void:
	if shots_taken >= TOTAL_SHOTS:
		shots_taken = 0
		goals = 0
		assists = 0
	_moment_id += 1
	_shot_plan = ""
	_one_two_stage = 0
	_ret_mate = null
	_ret_cut = null
	_ret_ball_t = -1.0
	state = State.READY
	outcome = Outcome.NONE
	phase = Phase.PASS
	pass_result = PassResult.NONE
	pass_info = {}
	finisher = null
	_keeper_claim = false
	_hold_ball = false
	touched_post = false
	touched_keeper = false
	touched_defender = false
	touch_index = -1
	flight_time = 0.0
	scenario_id = clampi(scenario_id, 1, PASS_SCENES.size())
	pass_scen = PASS_SCENES[scenario_id - 1]
	scen = pass_scen   # _runup_start duran top bayrağını buradan okur
	for d in defenders:
		d.retire()
	var sp: Dictionary = pass_scen.spot
	_side = 1.0 if rng.randf() < 0.5 else -1.0
	var spot := Vector3.ZERO
	if spot_override != Vector3.INF:
		# Çalımdan sonra: top bırakıldığı yerde; kanat tarafı topun tarafı.
		spot = Vector3(spot_override.x, 0, spot_override.z)
		_side = 1.0 if spot.x >= 0.0 else -1.0
	elif sp.get("corner", false):
		spot = Vector3(_side * 33.4, 0, 0.7)
	else:
		spot = Vector3(rng.randf_range(sp.x[0], sp.x[1]), 0, rng.randf_range(sp.z[0], sp.z[1]))
		if sp.get("side", false):
			spot.x *= _side
	ball.place(spot)
	ball.bodies = []
	keeper.configure(ShotScenarios.keeper_reaction(tier), ShotScenarios.keeper_dive_per_m(tier), 0.0, 0.0, 0.0,
		float(pass_scen.get("keeper_line", Keeper3D.LINE_OFFSET)), 0.0)
	keeper.set_level(tier)
	keeper.position_for(spot)
	_spawn_runners(spot)
	var look := _look_point()
	var to_look := (look - spot).normalized()
	shooter.stand(_runup_start(spot, to_look), to_look)
	spin_picker.close()
	aim_arrow.visible = false
	hint_label.visible = not moment_mode
	hint_label.text = String(pass_scen.name)
	camera.fov = float(pass_scen.camera.fov)
	_frame_camera(spot, snap_camera)
	_start_decision(ShotScenarios.decision_time(pass_scen, tier))
	_update_hud()


func _look_point() -> Vector3:
	var look: Vector3 = pass_scen.look
	if pass_scen.spot.get("side", false) or pass_scen.spot.get("corner", false) or pass_scen.get("look_side", false):
		look.x *= _side
	return Vector3(look.x, 0, look.z)


func _spawn_runners(spot: Vector3) -> void:
	for r in runners:
		r.retire()
	mates.clear()
	opps.clear()
	var used := 0
	var mate_i := 0
	for spec: Dictionary in pass_scen.mates:
		var r := runners[used]
		used += 1
		r.setup_team(Runner3D.Team.MATE, home_kit, home_full, mate_numbers[mate_i % mate_numbers.size()], r.nick)
		mate_i += 1
		var s := _side if spec.get("side", false) else 1.0
		var p := Vector3(rng.randf_range(spec.x[0], spec.x[1]) * s, 0, rng.randf_range(spec.z[0], spec.z[1]))
		r.called = spec.get("called", false)
		r.speed = 6.6
		r.reaction = 0.12
		r.reach_h = 1.85
		r.jog_speed = 2.6
		r.run_left = float(spec.get("run_len", 0.0))
		r.run_dir = Vector3.ZERO
		if spec.has("run"):
			r.run_dir = (spec.run as Vector3).normalized()
		elif spec.has("run_to"):
			var rt: Vector3 = spec.run_to
			r.run_dir = (Vector3(rt.x * s, 0, rt.z) - p).normalized()
		r.marked = null
		r.presser = false
		r.can_tackle = false
		r.place(p, spot)
		mates.append(r)
	for spec: Dictionary in pass_scen.opps:
		var r := runners[used]
		used += 1
		r.setup_team(Runner3D.Team.OPPONENT, away_kit, away_full, opp_numbers[(used - mate_i - 1) % opp_numbers.size()], r.nick)
		r.called = false
		r.speed = 6.3 + 0.25 * (tier - 1)
		r.reaction = maxf(0.1, 0.24 - 0.03 * (tier - 1))
		r.reach_h = 1.85         # kafayla da araya girebilir; daha yüksek top üstünden geçer
		# Markaj koşusu sabit; baskı koşusu ligle hızlanır (1. lig 1,2 m/sn, 5. lig 2,4 m/sn).
		r.jog_speed = 2.5
		r.run_left = 0.0
		r.run_dir = Vector3.ZERO
		r.marked = null
		r.presser = spec.get("press", false)
		r.can_tackle = r.presser
		if r.presser:
			# Baskı koşusu ligle hızlanır (1. lig 1,4 m/sn, 5. lig 3,1 m/sn).
			r.jog_speed = 1.4 * (1.0 + 0.3 * (tier - 1))
		var p := Vector3.ZERO
		if spec.has("mark"):
			r.marked = mates[int(spec.mark)]
			var off: Vector3 = spec.offset
			if spec.get("side", false):
				off.x *= _side
			r.mark_offset = off
			p = r.marked.position + off
		elif r.presser and not spec.has("x"):
			var to_goal := (Vector3.ZERO - spot).normalized()
			var deg := float(spec.get("angle", rng.randf_range(-40.0, 40.0)))
			if spec.has("angle_range"):
				deg = rng.randf_range(spec.angle_range[0], spec.angle_range[1]) * (1.0 if rng.randf() < 0.5 else -1.0)
			var ang := deg_to_rad(deg * _side)
			p = spot + to_goal.rotated(Vector3.UP, ang) * rng.randf_range(spec.dist[0], spec.dist[1])
		else:
			var s := _side if spec.get("side", false) else 1.0
			p = Vector3(rng.randf_range(spec.x[0], spec.x[1]) * s, 0, rng.randf_range(spec.z[0], spec.z[1]))
		r.place(p, spot)
		opps.append(r)


func camera_transform_for(spot: Vector3) -> Transform3D:
	var cam: Dictionary = pass_scen.camera
	var dir := (_look_point() - Vector3(spot.x, 0, spot.z)).normalized()
	var target := Vector3(spot.x, 0, spot.z) + dir * float(cam.ahead)
	var horizontal := float(cam.ahead) + float(cam.back)
	var height := horizontal * tan(deg_to_rad(float(cam.pitch)))
	var pos := target - dir * horizontal + Vector3(0, height, 0)
	return Transform3D.IDENTITY.translated(pos).looking_at(target, Vector3.UP)


# ================================================================== Pas

## Pasın başlangıç hızı ve dönüşü: [hız, dönüş].
func pass_velocity(dir: Vector3, power: float, c: Vector2) -> Array:
	dir.y = 0.0
	dir = dir.normalized()
	c = c.limit_length(1.0)
	var loft := maxf(0.0, -c.y)
	var speed := lerpf(PASS_MIN_SPEED, PASS_MAX_SPEED, power) * (1.0 - 0.18 * c.length_squared())
	var ang := deg_to_rad(lerpf(3.0, 40.0, loft))
	if c.y > 0.2:
		ang = deg_to_rad(1.0)   # üstten: yerden sert
	var v := dir * speed * cos(ang) + Vector3.UP * speed * sin(ang)
	var right := dir.cross(Vector3.UP).normalized()
	var w := Vector3.UP * (c.x * 35.0) + right * (-c.y * 20.0)
	return [v, w]


## Nişan kaleyi gösteriyor mu? (kale ağzının 1 m dışına kadar)
func aims_at_goal(from: Vector3, dir: Vector3) -> bool:
	if dir.z > -0.2:
		return false
	var t := -from.z / dir.z
	return absf(from.x + dir.x * t) <= Stadium3D.GOAL_HALF_W + 1.0


## Vuruş (ayak topa değdiği an): şut atılabilen sahnede kaleye nişan alındıysa
## şut, değilse pas.
func shoot(dir: Vector3, power: float, c := Vector2.ZERO) -> void:
	_stop_decision()
	var shoot_ok: bool = pass_scen.get("can_shoot", false) or _one_two_stage == 2
	if shoot_ok and aims_at_goal(ball.position, dir.normalized()):
		phase = Phase.SHOT
		pass_from = ball.position
		last_xg = xg_for(ball.position, false, false, _pressured(ball.position, null))
		for r in runners:
			if r.is_active():
				r.hold = true
		super.shoot(dir, power, c)
		return
	# Özellik: pas isabeti (kornerde duran top).
	var sk := skill_kick(dir.normalized(), attr("duran_top" if scenario_id == 6 else "pas"), 6.0)
	dir = sk[0]
	var vw := pass_velocity(dir, power, c)
	var v: Vector3 = vw[0]
	var w: Vector3 = vw[1]
	pass_from = ball.position
	ball.kick(v, w)
	_plan_race(ball.position, v, w)
	if not _box_camera():
		_follow_pass()
	shots_taken += 1
	flight_time = 0.0
	state = State.MOVING
	hint_label.visible = false
	_update_hud()
	sfx.play("kick", lerpf(-12.0, -3.0, power), lerpf(0.95, 1.1, power))


## Topa kim gider, kim alır? Vuruş anında topun gidişi hesaplanır.
##  - Pasın gittiği arkadaş: arkadaşlar içinde topa en erken yetişen.
##  - Topa gidenler: o arkadaş, onu tutan savunmacı(lar) ve topun yoluna
##    LANE_REACH'ten yakın olanlar. Diğerleri yerinde kalır.
##  - Alan: bunlar içinde en erken yetişen (0,1 sn içinde eşitse önce varan).
##  - Bitiriş sahnelerinde kale alanına gelen ortaya kaleci herkesten önce
##    yetişiyorsa kaleci alır.
func _plan_race(pos: Vector3, v: Vector3, w: Vector3) -> void:
	var traj := Ball3D.simulate(pos, v, w, SIM_DT, SIM_STEPS)
	var out_i := traj.size()
	for i in traj.size():
		var p := traj[i]
		if absf(p.x) > Stadium3D.PITCH_HALF_W + 0.3 or p.z > 60.0 or p.z < -0.3:
			out_i = i
			break
	var plans := {}
	for r in runners:
		if r.is_active():
			plans[r] = r.earliest_reach(traj, SIM_DT)
	# Pasın gittiği arkadaş
	var target: Runner3D = null
	var t_i := INF
	var t_a := INF
	for m in mates:
		var res: Array = plans[m]
		if int(res[0]) >= 0 and int(res[0]) < out_i and (int(res[0]) < t_i or (int(res[0]) == t_i and float(res[1]) < t_a)):
			target = m
			t_i = int(res[0])
			t_a = res[1]
	if target == null:
		# Kimse yetişemiyorsa topun yoluna en yakın arkadaş
		var best_d := INF
		for m in mates:
			var d := _dist_to_traj(m.position, traj, out_i)
			if d < best_d:
				best_d = d
				target = m
	# Topa gidenler
	var involved: Array[Runner3D] = []
	for r in runners:
		if not r.is_active():
			continue
		var in_lane := _dist_to_traj(r.position, traj, out_i) <= LANE_REACH
		if r == target or (r.team == Runner3D.Team.OPPONENT and r.marked == target) or in_lane:
			involved.append(r)
	var winner: Runner3D = null
	var best_i := out_i
	var best_a := INF
	for r in involved:
		var res: Array = plans[r]
		var i: int = res[0]
		if i < 0 or i >= out_i:
			continue
		var close := winner != null and absi(i - best_i) <= 3
		if (close and float(res[1]) < best_a) or (not close and i < best_i):
			best_i = i
			best_a = res[1]
			winner = r
	# İkili mücadele: iki takımdan biri topa ötekinden ancak az önce yetişiyorsa
	# top, pasın gittiği arkadaşa gelir ve mücadele zarla çözülür.
	_duel_opp = null
	if winner != null:
		var win_res: Array = plans[winner]
		for r in involved:
			if r.team == winner.team:
				continue
			var res: Array = plans[r]
			if int(res[0]) >= 0 and int(res[0]) <= best_i + 4 and float(res[1]) <= float(win_res[1]) + DUEL_WINDOW:
				if winner.team == Runner3D.Team.MATE:
					_duel_opp = r
				else:
					_duel_opp = winner
					winner = r
				break
	# Ara pası: pas arkadaşa ulaşabiliyorsa onu tutanla ikili mücadele zorunlu.
	if pass_scen.get("duel_on_receive", false) and target != null:
		var tres: Array = plans[target]
		if int(tres[0]) >= 0 and int(tres[0]) < out_i:
			var marker: Runner3D = null
			for r in involved:
				if r.team == Runner3D.Team.OPPONENT and r.marked == target:
					marker = r
			if winner == null or winner == target or winner == marker:
				winner = target
				best_i = int(tres[0])
				best_a = float(tres[1])
				_duel_opp = marker
	# Kaleci kale alanına gelen ortayı alabilir mi?
	_keeper_claim = false
	if pass_scen.get("finish", false):
		for i in mini(out_i, traj.size()):
			var p := traj[i]
			if absf(p.x) > 10.0 or p.z > 6.5 or p.y > KEEPER_CLAIM_H:
				continue
			var arrival := 0.25 + Vector2(p.x - keeper.position.x, p.z - keeper.position.z).length() / KEEPER_RUN
			if arrival <= (i + 1) * SIM_DT:
				if i <= best_i:
					_keeper_claim = true
					_claim_point = p
					winner = null
					best_i = i
				break
	var taken: Array[Vector3] = []
	if winner != null:
		taken.append(plans[winner][2] if int(plans[winner][0]) >= 0 else Vector3.INF)
	for r in runners:
		if not r.is_active():
			continue
		if involved.has(r) and not _keeper_claim:
			var res: Array = plans[r]
			var idx: int = res[0]
			var point: Vector3 = res[2] if idx >= 0 else traj[mini(out_i, traj.size() - 1)]
			var high := idx >= 0 and traj[idx].y > 1.1
			# Aynı noktaya ikinci gelen yana (omuz omuza) kayar: birbirlerini itip yerinde koşmasınlar.
			if r != winner:
				for q in taken:
					if q != Vector3.INF and Vector2(q.x - point.x, q.z - point.z).length() < PERSONAL_SPACE:
						var side := Vector3(r.position.x - q.x, 0, r.position.z - q.z)
						side = side.normalized() if side.length() > 0.05 else Vector3.RIGHT
						point = q + side * DUEL_SIDE
				taken.append(point)
			var t_arr: float = (idx + 1) * SIM_DT if idx >= 0 else 0.0
			r.chase_to(point, r == winner, t_arr, high)
		else:
			r.hold = true
	_race_winner = winner
	_race_time = (best_i + 1) * SIM_DT if (winner != null or _keeper_claim) else INF


## Orta / korner ceza sahasına giderken kamera, şut kamerası gibi kaleyi karşıdan
## gören açıya geçer: kesilen ortayı ve ceza sahasını net görürüz.
func _box_camera() -> bool:
	if not pass_scen.get("finish", false):
		return false
	var recv := Vector3.INF
	if _keeper_claim:
		recv = _claim_point
	elif _race_winner != null:
		recv = _race_winner.plan_point
	if recv == Vector3.INF or absf(recv.x) > 20.16 or recv.z > 18.0:
		return false
	if Vector2(ball.position.x - recv.x, ball.position.z - recv.z).length() < 12.0:
		return false   # kısa pas: mevcut açı yeterli
	var look := Vector3(recv.x * 0.55, 0.9, recv.z * 0.45)
	var pos := Vector3(recv.x * 0.7, 7.5, recv.z + 11.0)
	var t := Transform3D.IDENTITY.translated(pos).looking_at(look, Vector3.UP)
	if _cam_tween:
		_cam_tween.kill()
	_cam_tween = create_tween().set_parallel()
	var dur := clampf(_race_time * 0.75, 0.5, 1.2)
	_cam_tween.tween_property(camera, "global_transform", t, dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_cam_tween.tween_property(camera, "fov", 52.0, dur)
	return true


## Pas uçarken kamera topun gideceği yere kayar: topu alan oyuncu önde görünür.
func _follow_pass() -> void:
	var recv := Vector3.INF
	if _keeper_claim:
		recv = _claim_point
	elif _race_winner != null:
		recv = _race_winner.plan_point
	if recv == Vector3.INF:
		return
	recv.y = 0.0
	var start := Vector3(ball.position.x, 0, ball.position.z)
	var cur_target: Variant = _ground_point(get_viewport().get_visible_rect().size * 0.5)
	if cur_target == null:
		return
	var offset := camera.global_position - (cur_target as Vector3)
	var new_target := start.lerp(recv, 0.8)
	var t := Transform3D(camera.global_transform.basis, new_target + offset)
	if _cam_tween:
		_cam_tween.kill()
	_cam_tween = create_tween()
	_cam_tween.tween_property(camera, "global_transform", t, clampf(_race_time, 0.6, 1.6)).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _dist_to_traj(p: Vector3, traj: PackedVector3Array, n: int) -> float:
	var best := INF
	for i in mini(n, traj.size()):
		var q := traj[i]
		if q.y > 2.2:
			continue
		best = minf(best, Vector2(q.x - p.x, q.z - p.z).length())
	return best


# ================================================================== Döngü

func _physics_process(delta: float) -> void:
	sfx.set_tension(state == State.AIMING)
	_tick_decision(delta)
	var before := state == State.READY
	for r in runners:
		if r.is_active():
			r.update(delta, ball, ball.position, before)
	_separate_players()
	keeper.update(delta, ball)
	if keeper.holding:
		ball.position = keeper.body.hands_center()
	match phase:
		Phase.PASS:
			_pass_step(delta)
		Phase.FINISH:
			_finish_step(delta)
		Phase.RETURN:
			_return_step(delta)
		_:
			_shot_step(delta)
	if state == State.RESULT:
		result_timer -= delta
		if result_timer <= 0.0:
			var info := pass_info.duplicate()
			info["scenario"] = scenario_id
			if not _moment_result_ready("pass", pass_result, info):
				_prepare_shot()


## Oyuncular iç içe geçmez: birbirine PERSONAL_SPACE'ten yakın iki oyuncu
## eşit itilir; kaleciye yaklaşan oyuncu kaleciden uzağa itilir.
func _separate_players() -> void:
	var act: Array[Runner3D] = []
	for r in runners:
		if r.is_active():
			act.append(r)
	for i in act.size():
		for j in range(i + 1, act.size()):
			var a := act[i]
			var b := act[j]
			var d := Vector2(b.position.x - a.position.x, b.position.z - a.position.z)
			var dist := d.length()
			if dist >= PERSONAL_SPACE:
				continue
			var n := d / dist if dist > 0.001 else Vector2(1, 0)
			var push := (PERSONAL_SPACE - dist) * 0.5
			a.position -= Vector3(n.x, 0, n.y) * push
			b.position += Vector3(n.x, 0, n.y) * push
		var k := Vector2(act[i].position.x - keeper.position.x, act[i].position.z - keeper.position.z)
		if k.length() < PERSONAL_SPACE:
			var kn := k.normalized() if k.length() > 0.001 else Vector2(0, 1)
			act[i].position += Vector3(kn.x, 0, kn.y) * (PERSONAL_SPACE - k.length())


## Hava topu mücadelesi: rakip, topa vuranın yanına omuz omuza yerleşip birlikte sıçrar.
func _duel_jump(hitter: Runner3D, rival: Runner3D, ball_at: Vector3) -> void:
	if rival == null or rival.busy:
		return
	var side := Vector3(rival.position.x - hitter.position.x, 0, rival.position.z - hitter.position.z)
	if side.length() < 0.05:
		side = Vector3(1, 0, 0)
	rival.position = hitter.position + side.normalized() * DUEL_SIDE
	rival.do_header(ball_at - rival.position, func() -> void: pass)


func _pressured(p: Vector3, ignore: Runner3D) -> bool:
	for o in opps:
		if o == ignore or not o.is_active():
			continue
		if Vector2(o.position.x - p.x, o.position.z - p.z).length() < 1.8:
			return true
	return false


## Oyuncunun kendi şutu: kaleci ve savunmacılar gerçek fizikle karşılar.
func _shot_step(delta: float) -> void:
	var bodies := keeper.colliders()
	for o in opps:
		if o.is_active():
			bodies.append_array(o.body.colliders(o, {Pawn3D.Part.LEG: 0.3, Pawn3D.Part.TORSO: 0.3, Pawn3D.Part.HEAD: 0.35}))
	ball.bodies = bodies
	if state == State.MOVING or state == State.RESULT:
		ball.step(delta)
	if state == State.MOVING:
		flight_time += delta
		if (touched_post or touched_keeper or touched_defender) and _deflected_away():
			_finish(_miss_outcome())
		else:
			_check_stopped()


func _pass_step(delta: float) -> void:
	if _hold_ball:
		ball.position = _contact_ball
	if state == State.MOVING or state == State.RESULT:
		ball.step(delta)
	if state != State.MOVING:
		return
	flight_time += delta
	if _keeper_claim:
		keeper.run_to_claim(delta, _claim_point)
		var kp := keeper.position
		if Vector2(ball.position.x - kp.x, ball.position.z - kp.z).length() < 0.9 and ball.position.y < KEEPER_CLAIM_H:
			ball.moving = false
			ball.velocity = Vector3.ZERO
			keeper.hold()
			sfx.play("catch")
			_end_pass(PassResult.CLAIMED, null)
			return
	else:
		keeper.track(delta, ball.position)
	var p := ball.position
	if absf(p.x) > Stadium3D.PITCH_HALF_W + 0.5 or p.z > 60.0:
		_end_pass(PassResult.OUT, null)
	elif flight_time > MAX_PASS_TIME:
		_end_pass(PassResult.OUT, null)
	elif (_race_winner != null or _keeper_claim) and flight_time > _race_time + 0.5:
		# Gerçek top tahminden saptıysa (direk, file) yarışı yeniden kur.
		_plan_race(ball.position, ball.velocity, ball.spin)


func _finish_step(delta: float) -> void:
	# Sonuç zarla belirlendi: top yalnızca kurtarış planında kaleciye çarpar;
	# savunmacılar vuruşa karışmaz (plan bozulmasın).
	ball.bodies = keeper.colliders() if _shot_plan == "save" else []
	if state == State.KICKING:
		ball.position = _contact_ball   # vuruşa kadar top kafada/ayakta bekler
		return
	if state == State.MOVING or state == State.RESULT:
		ball.step(delta)
	if state == State.MOVING:
		flight_time += delta
		_enforce_save_plan()
		if state != State.MOVING:
			return
		if (touched_post or touched_keeper or touched_defender) and _deflected_away():
			_finish(_miss_outcome())
		else:
			_check_stopped()


## Son an düzeltmesi: kurtarış planlandıysa ve top kalecinin hizasına gelip
## uzanan eline yakınsa (1,3 m) top eline alınır; fizik küçük farkla kaçırmasın.
func _enforce_save_plan() -> void:
	if _shot_plan != "save" or touched_keeper:
		return
	if ball.position.z > keeper.position.z + 0.35:
		return
	var hands := keeper.body.hands_center()
	if ball.position.distance_to(hands) <= 1.3:
		ball.moving = false
		ball.velocity = Vector3.ZERO
		touched_keeper = true
		keeper.hold()
		sfx.play("catch")
		_finish(Outcome.SAVE)


func _on_reached_ball(r: Runner3D) -> void:
	if phase != Phase.PASS:
		return
	if state == State.READY and r.presser and r.can_tackle:
		_end_pass(PassResult.LOST, r)   # karar verirken baskıya gelen topu kaptı
		return
	if state != State.MOVING:
		return
	if r.team == Runner3D.Team.OPPONENT:
		if pass_scen.get("finish", false):
			_clear_ball(r)
		else:
			_end_pass(PassResult.INTERCEPTED, r)
		return
	# Arkadaş aldı. Rakip de aynı anda yetiştiyse ikili mücadele. Orta sahada
	# yerden gelen pasta mücadele yok (koridor açıksa top arkadaşındır);
	# hava toplarında ve ceza sahası sahnelerinde var.
	var duel: bool = _duel_opp != null and (bool(pass_scen.get("finish", false)) or ball.position.y > 1.2)
	if duel and rng.randf() < duel_defender_chance():
		if pass_scen.get("finish", false):
			_clear_ball(_duel_opp, r)     # ceza sahasında: uzaklaştırır, atak biter
		else:
			_end_pass(PassResult.INTERCEPTED, _duel_opp)   # orta sahada: topu kazanır
		return
	if pass_scen.get("one_two", false) and _one_two_stage == 0 and r.called:
		_start_return(r)
		return
	if pass_scen.get("finish", false) and _near_goal(r.position):
		_start_finish(r, _duel_opp)
	else:
		_end_pass(PassResult.COMPLETE, r)


## İkili mücadelede savunmacının kazanma ihtimali: varsayılan 1. lig %50, her lig +%4;
## sahne kendi değerini verebilir (ara pası: %40, +%5).
func duel_defender_chance() -> float:
	return float(pass_scen.get("duel_base", 0.5)) + float(pass_scen.get("duel_step", 0.04)) * (tier - 1)


func _near_goal(p: Vector3) -> bool:
	return Vector2(p.x, p.z).length() <= FINISH_RANGE and absf(p.x) <= 20.0


func _on_crossed_line(inside: bool) -> void:
	if state != State.MOVING:
		return
	if phase == Phase.FINISH or phase == Phase.SHOT:
		_finish(Outcome.GOAL if inside else _miss_outcome())
	else:
		_end_pass(PassResult.GOAL if inside else PassResult.OUT, null)


func _on_hit_body(owner: Object, part: int, speed: float, normal: Vector3) -> void:
	if owner is Runner3D:
		touched_defender = true
		sfx.play("thud", lerpf(-10.0, 0.0, clampf(speed / 25.0, 0.0, 1.0)))
		return
	super._on_hit_body(owner, part, speed, normal)


# ================================================================== Uzaklaştırma

## Rakip topu kafayla / ayakla kendi kalesinden uzağa vurur; atak biter.
func _clear_ball(o: Runner3D, rival: Runner3D = null) -> void:
	ball.moving = false
	ball.velocity = Vector3.ZERO
	var high := ball.position.y > 1.1
	if rival != null:
		# İkili mücadele: savunmacı topun geldiği noktaya atılır ve topu orada keser
		# (top arkadaşın içinden geçip arkadaki savunmacıya gitmesin).
		var flat := Vector3(ball.position.x, 0, ball.position.z)
		var side := Vector3(o.position.x - rival.position.x, 0, o.position.z - rival.position.z)
		side = side.normalized() if side.length() > 0.05 else Vector3(0, 0, -1)
		o.position = flat + side * 0.3
	_contact_ball = Vector3(o.position.x, 1.85 if high else Ball3D.RADIUS, o.position.z)
	_hold_ball = true
	var away := Vector3(rng.randf_range(-0.6, 0.6), 0, 1.0).normalized()
	_end_pass(PassResult.CLEARED, o)
	var id := _moment_id
	var kick := func() -> void:
		if id != _moment_id:
			return
		_hold_ball = false
		ball.position = _contact_ball
		ball.kick(away * (13.0 if high else 18.0) + Vector3.UP * (5.0 if high else 8.0))
		sfx.play("kick", -6.0, 0.95)
	if high:
		o.do_header(away, kick)
		_duel_jump(o, rival, _contact_ball)   # hava topu mücadelesi
	else:
		o.do_kick(away, kick)


# ================================================================== Yapay zekâ bitirişi

## Gol ihtimali (xG): mesafe, açı (iki direğin gördüğü açı), kafa / vole,
## yakın rakip baskısı ve lig (kaleci kalitesi). Basit lojistik model;
## değerler yaklaşık: 6 m merkez ayak ~%55, 11 m ~%30, 18 m ~%10, 6 m kafa ~%29.
func xg_for(p: Vector3, header: bool, volley: bool, pressure: bool) -> float:
	return ShotScenarios.xg(p, header, volley, pressure, tier)


## Topu alan arkadaş kaleye yakın: kafa (top yüksekse) ya da vole/şut.
func _start_finish(r: Runner3D, rival: Runner3D = null) -> void:
	phase = Phase.FINISH
	finisher = r
	state = State.KICKING
	ball.moving = false
	ball.velocity = Vector3.ZERO
	ball.spin = Vector3.ZERO
	var to_goal := (Vector3.ZERO - Vector3(r.position.x, 0, r.position.z)).normalized()
	_finish_header = ball.position.y > 1.15
	var volley := not _finish_header and ball.position.y > 0.35
	if _finish_header:
		_contact_ball = Vector3(r.position.x, 1.95, r.position.z) + to_goal * 0.25
	else:
		_contact_ball = Vector3(r.position.x, Ball3D.RADIUS, r.position.z) + to_goal * 0.4
	# Yakındaki rakip baskı sayılır; ancak yerden gelen topta ikili mücadeleyi
	# kazanıp adamından kurtulduysa o rakip artık baskı değildir.
	var pressure := false
	for o in opps:
		if o == rival and not _finish_header:
			continue
		if o.is_active() and Vector2(o.position.x - r.position.x, o.position.z - r.position.z).length() < 1.8:
			pressure = true
	last_xg = xg_for(r.position, _finish_header, volley, pressure)
	var id := _moment_id
	var cb := func() -> void:
		if id == _moment_id:
			_ai_shoot(r.position)
	# B: sonuç zarla belirlenir.
	if rng.randf() < last_xg:
		_shot_plan = "goal"
	else:
		var u := rng.randf()
		_shot_plan = "save" if u < MISS_SAVE else ("wide" if u < MISS_SAVE + MISS_WIDE else "post")
	if _finish_header:
		r.do_header(to_goal, cb)
		_duel_jump(r, rival, _contact_ball)   # hava topu mücadelesi
	else:
		r.do_kick(to_goal, cb)
	keeper.track(0.25, _contact_ball, 6.0)


## B: zarla belirlenen sonuca göre vuruş yönlendirilir.
##   goal: kaleciden uzak köşe, kaleci yanlış tarafa atlar.
##   save: kalecinin erişebileceği yer, kaleci topun gittiği yere uzanır.
##   wide: direğin dışından ya da üst direğin üstünden.
##   post: direğin dış yarısı (top dışarı döner).
func _ai_shoot(from: Vector3) -> void:
	var kx := keeper.position.x
	var gw := Stadium3D.GOAL_HALF_W
	var far := -1.0 if absf(-gw - kx) > absf(gw - kx) else 1.0     # kaleciden uzak taraf
	var tx := 0.0
	var ty := 0.0
	match _shot_plan:
		"goal":
			tx = far * (gw - rng.randf_range(0.45, 0.8))
			ty = rng.randf_range(0.3, 0.8) if _finish_header else rng.randf_range(0.3, 1.7)
		"save":
			tx = clampf(kx + rng.randf_range(-0.7, 0.7), -gw + 0.4, gw - 0.4)
			ty = rng.randf_range(0.4, 1.3)
		"wide":
			if rng.randf() < 0.35:
				tx = rng.randf_range(-gw + 0.5, gw - 0.5)
				ty = Stadium3D.GOAL_H + rng.randf_range(0.9, 1.6)          # üstten (hava direnci payı dahil)
			else:
				var sd := 1.0 if rng.randf() < 0.5 else -1.0
				tx = sd * (gw + rng.randf_range(0.7, 1.8))                  # yandan
				ty = rng.randf_range(0.3, 1.5)
		_:
			var sd2 := 1.0 if rng.randf() < 0.5 else -1.0
			tx = sd2 * (gw + Stadium3D.POST_R + 0.1)                        # direğin dış yarısı
			ty = rng.randf_range(0.5, 1.8)
	var target := Vector3(tx, ty, 0)
	var start := _contact_ball
	var flat := Vector3(target.x - start.x, 0, target.z - start.z)
	var dist := flat.length()
	var speed := rng.randf_range(12.0, 15.0) if _finish_header else rng.randf_range(20.0, 26.0)
	var t := dist / speed
	var vy := (target.y - start.y + 0.5 * Ball3D.GRAVITY * t * t) / t
	var v := flat / dist * speed + Vector3.UP * vy
	ball.position = start
	ball.kick(v)
	var arrival := maxf(0.05, start.z / maxf(1.0, -v.z) - 0.05)
	match _shot_plan:
		"goal":
			# Kaleci yanlış köşeye (topun tersine) atlar.
			keeper.dive_to(Vector3(-far * (gw - 0.8), ty, 0), arrival)
		"save":
			keeper.reach_bonus = 0.18
			keeper.dive_to(target, arrival)
		_:
			keeper.on_shot(ball.position, v, Vector3.ZERO)
	touched_post = false
	touched_keeper = false
	touched_defender = false
	flight_time = 0.0
	state = State.MOVING
	sfx.play("kick", -4.0 if not _finish_header else -9.0, 1.0)


## Bitiriş sonucu (Shot3D'nin şut sonuçlarından): gol → asist, değilse fırsat.
func _finish(result: Outcome) -> void:
	if pass_result != PassResult.NONE:
		return
	if phase == Phase.SHOT:
		var nm := {Outcome.GOAL: "gol", Outcome.SAVE: "kurtarış", Outcome.OUT: "dışarı"}
		var info := {"xg": last_xg, "header": false, "result": nm.get(result, "dışarı"), "blocked": touched_defender}
		if result == Outcome.GOAL:
			own_goals += 1
			sfx.play("cheer", 0.0, 1.0, 0.02)
		else:
			sfx.play("groan", -3.0)
		_end_pass(PassResult.SHOT_GOAL if result == Outcome.GOAL else PassResult.SHOT_MISS, null, info)
		return
	if phase != Phase.FINISH:
		return
	var names := {Outcome.GOAL: "gol", Outcome.SAVE: "kurtarış", Outcome.OUT: "dışarı"}
	var shot := {"xg": last_xg, "header": _finish_header, "result": names.get(result, "dışarı"), "plan": _shot_plan}
	if result == Outcome.GOAL:
		assists += 1
		sfx.play("cheer", 0.0, 1.0, 0.02)
	elif result == Outcome.SAVE:
		sfx.play("groan", -4.0, 1.05)
	else:
		sfx.play("groan", -1.0)
	_end_pass(PassResult.ASSIST if result == Outcome.GOAL else PassResult.CHANCE, finisher, shot)


# ================================================================== Bitiş

func _end_pass(result: PassResult, r: Runner3D, shot := {}) -> void:
	if pass_result != PassResult.NONE:
		return
	pass_result = result
	_stop_decision()
	touch_index = -1
	state = State.RESULT
	result_timer = RESULT_DURATION + (0.8 if result == PassResult.ASSIST or result == PassResult.CHANCE else 0.0)
	aim_arrow.visible = false
	spin_picker.close()
	var at := ball.position
	if r != null and (result == PassResult.COMPLETE or result == PassResult.INTERCEPTED):
		# Top alan oyuncunun ayağında durur.
		ball.moving = false
		ball.velocity = Vector3.ZERO
		ball.position = Vector3(r.position.x, Ball3D.RADIUS, r.position.z) + (r.basis * Vector3(0, 0, -0.45))
	if r != null:
		at = r.position
	pass_info = {
		"length": Vector2(at.x - pass_from.x, at.z - pass_from.z).length(),
		"forward": pass_from.z - at.z,
		"called": r != null and r.called,
		"receiver_index": mates.find(r) if r != null else -1,
	}
	if not shot.is_empty():
		pass_info["shot"] = shot
	match result:
		PassResult.COMPLETE, PassResult.ASSIST, PassResult.CHANCE, PassResult.GOAL:
			goals += 1
			if result == PassResult.COMPLETE:
				sfx.play("catch", -10.0, 1.2)
		PassResult.CLAIMED, PassResult.CLEARED, PassResult.INTERCEPTED, PassResult.OUT, PassResult.LOST:
			sfx.play("groan", -5.0)
	_update_hud()
	pass_finished.emit(result, pass_info)


# ================================================================== Karar süresi

## Süre bitti: vuruş noktası seçiliyorsa ortadan vurulur; pas verilmediyse
## en yakın rakip topu kapar.
func _decision_expired() -> void:
	decision_total = 0.0
	_update_timer_bar()
	if state == State.SPIN_SELECT:
		spin_picker.close()
		_on_contact_picked(Vector2.ZERO)
		return
	if phase != Phase.PASS or (state != State.READY and state != State.AIMING):
		return
	aim_arrow.visible = false
	var o := _nearest_opp(ball.position)
	if o != null:
		# Top rakibin ayağına doğru seker.
		var to := Vector3(o.position.x - ball.position.x, 0, o.position.z - ball.position.z)
		if to.length() > 0.05:
			ball.kick(to.normalized() * minf(6.0, 2.0 + to.length()))
	_end_pass(PassResult.LOST, o)


func _nearest_opp(p: Vector3) -> Runner3D:
	var best: Runner3D = null
	var best_d := INF
	for o in opps:
		if not o.is_active():
			continue
		var d := Vector2(o.position.x - p.x, o.position.z - p.z).length()
		if d < best_d:
			best_d = d
			best = o
	return best


# ================================================================== Duvar pası

## İlk pas duvar arkadaşına ulaştı: tek dokunuşla savunmanın arkasına geri verir,
## oyuncu o sırada topun gideceği yere koşar.
func _start_return(r: Runner3D) -> void:
	_one_two_stage = 1
	phase = Phase.RETURN
	_ret_mate = r
	ball.moving = false
	ball.velocity = Vector3.ZERO
	ball.spin = Vector3.ZERO
	var s := signf(pass_from.x - r.position.x)
	if absf(pass_from.x - r.position.x) < 0.5:
		s = 1.0 if rng.randf() < 0.5 else -1.0
	_ret_to = Vector3(clampf(r.position.x + s * 2.8, -9.0, 9.0), Ball3D.RADIUS, rng.randf_range(10.5, 12.5))
	var to_ret := Vector3(_ret_to.x - r.position.x, 0, _ret_to.z - r.position.z).normalized()
	_ret_from = Vector3(r.position.x, Ball3D.RADIUS, r.position.z) + to_ret * 0.45
	ball.position = _ret_from
	# Oyuncu topun önüne, vuruşa hazır duruş noktasına koşar.
	var to_goal := (Vector3.ZERO - Vector3(_ret_to.x, 0, _ret_to.z)).normalized()
	_run_from = Vector3(shooter.position.x, 0, shooter.position.z)
	_run_to = _runup_start(_ret_to, to_goal)
	_run_time = clampf(_run_from.distance_to(_run_to) / ONE_TWO_RUN_SPEED, 1.2, 2.6)
	_run_t = 0.0
	_ret_ball_t = -1.0
	_ret_cut = null
	for q in runners:
		if q.is_active():
			q.hold = true
	var id := _moment_id
	r.do_kick(to_ret, func() -> void:
		if id != _moment_id or phase != Phase.RETURN:
			return
		_ret_ball_t = 0.0
		_ret_ball_time = maxf(0.45, _run_time - _run_t)
		_pick_return_cutter()
		sfx.play("kick", -10.0, 1.05))
	# Kamera oyuncunun koşusuyla şut açısına geçer.
	if _cam_tween:
		_cam_tween.kill()
	_cam_tween = create_tween().set_parallel()
	_cam_tween.tween_property(camera, "global_transform", _shot_cam(_ret_to), _run_time).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_cam_tween.tween_property(camera, "fov", 46.0, _run_time)


## Dönüş pasının kesilme ihtimali: 1. lig %15, her lig +%4. Kesecek rakip
## topun yoluna zamanında yetişebilen biri olmalı; top ona gider.
func _pick_return_cutter() -> void:
	if rng.randf() >= 0.15 + 0.04 * (tier - 1):
		return
	var best: Runner3D = null
	var best_point := Vector3.ZERO
	var best_t := INF
	var length := Vector2(_ret_to.x - _ret_from.x, _ret_to.z - _ret_from.z).length()
	for o in opps:
		if not o.is_active():
			continue
		var cut := _closest_on_segment(o.position, _ret_from, _ret_to)
		var frac := Vector2(cut.x - _ret_from.x, cut.z - _ret_from.z).length() / maxf(0.1, length)
		var ball_t := _ret_ball_time * frac
		var arrive := o.arrival_to(cut)
		if frac > 0.15 and arrive <= ball_t + 0.15 and arrive < best_t:
			best = o
			best_point = cut
			best_t = arrive
	if best == null:
		return
	_ret_cut = best
	var frac2 := Vector2(best_point.x - _ret_from.x, best_point.z - _ret_from.z).length() / maxf(0.1, length)
	_ret_ball_time = maxf(0.3, _ret_ball_time * frac2)
	_ret_to = Vector3(best_point.x, Ball3D.RADIUS, best_point.z)
	best.hold = false
	best.chase_to(best_point, false, _ret_ball_time)


func _closest_on_segment(p: Vector3, a: Vector3, b: Vector3) -> Vector3:
	var ab := Vector2(b.x - a.x, b.z - a.z)
	var ap := Vector2(p.x - a.x, p.z - a.z)
	var t := clampf(ap.dot(ab) / maxf(0.0001, ab.length_squared()), 0.0, 1.0)
	return Vector3(a.x + ab.x * t, 0, a.z + ab.y * t)


func _return_step(delta: float) -> void:
	_run_t += delta
	var u := clampf(_run_t / _run_time, 0.0, 1.0)
	var e := u * (2.0 - u) * 0.3 + u * 0.7   # sona doğru hafif yavaşlar
	shooter.position = _run_from.lerp(_run_to, e)
	shooter.face(_run_to - _run_from)
	if u < 1.0:
		_shooter_run_pose(delta)
	keeper.track(delta, ball.position)
	if _ret_ball_t < 0.0:
		return
	_ret_ball_t += delta
	var b := clampf(_ret_ball_t / _ret_ball_time, 0.0, 1.0)
	var eb := b * (2.0 - b) * 0.5 + b * 0.5    # yerden pas, yavaşlayarak gelir
	ball.position = _ret_from.lerp(_ret_to, eb)
	if b < 1.0:
		return
	if _ret_cut != null:
		_end_pass(PassResult.INTERCEPTED, _ret_cut)
		return
	if u >= 1.0:
		_begin_one_two_shot()


func _shooter_run_pose(delta: float) -> void:
	_run_phase += delta * (4.0 + ONE_TWO_RUN_SPEED * 1.3)
	var s := sin(_run_phase)
	var amp := 0.8
	shooter.set_pose([amp * s, -0.3 - 0.9 * amp * maxf(0.0, -s), -amp * s, -0.3 - 0.9 * amp * maxf(0.0, s),
		-0.6 * amp * s, 0.6 * amp * s, 0.15, 0.15, 0.1 + 0.15 * amp, 0.0, 0.0], true)
	shooter.play_visual("jog", clampf(ONE_TWO_RUN_SPEED / PawnModel.JOG_SPEED, 0.6, 2.2), 0.15)


## Dönüş pası geldi: oyuncu ceza sahasında topla. Şut çekebilir (ya da pas);
## arkadan kovalayan rakip yetişirse ya da süre biterse top kapılır.
func _begin_one_two_shot() -> void:
	_one_two_stage = 2
	phase = Phase.PASS
	state = State.READY
	ball.place(_ret_to)
	var to_goal := (Vector3.ZERO - Vector3(_ret_to.x, 0, _ret_to.z)).normalized()
	shooter.stand(_runup_start(_ret_to, to_goal), to_goal)
	var chaser: Runner3D = null
	for o in opps:
		if o.presser and o.is_active():
			chaser = o
	if chaser == null and not opps.is_empty():
		chaser = opps[0]
	for q in runners:
		if q.is_active():
			q.hold = true
	if chaser != null:
		var right := to_goal.cross(Vector3.UP).normalized()
		var back := Vector3(_ret_to.x, 0, _ret_to.z) - to_goal * rng.randf_range(2.6, 3.4) + right * rng.randf_range(-1.0, 1.0)
		chaser.place(back, _ret_to)
		chaser.presser = true
		chaser.can_tackle = true
		chaser.marked = null
		chaser.run_left = 0.0
		chaser.jog_speed = 2.0 * (1.0 + 0.2 * (tier - 1))
	hint_label.visible = false
	_start_decision(ShotScenarios.decision_time(pass_scen, tier) * 0.6)


## Şut kamerası: topun arkasından kaleye bakar (şut sahnesindeki gibi).
func _shot_cam(spot: Vector3) -> Transform3D:
	var flat := Vector3(spot.x, 0, spot.z)
	var to_goal := Vector3.ZERO - flat
	var dist := maxf(1.0, to_goal.length())
	var dir := to_goal / dist
	var target := flat + dir * dist * 0.45
	var horizontal := dist * 0.45 + 5.0
	var pos := target - dir * horizontal + Vector3(0, horizontal * tan(deg_to_rad(24.0)), 0)
	return Transform3D.IDENTITY.translated(pos).looking_at(target, Vector3.UP)
