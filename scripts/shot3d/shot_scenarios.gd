class_name ShotScenarios
extends RefCounted
## Şut sahneleri (maçtaki farklı pozisyonlar) ve lig kademesinin etkisi.
## Her sahne: top bölgesi, kamera, savunma dizilişi, kaleci davranışı, baskı.
##
## Savunmacı yerleşim türleri (topa ve kaleye göre):
##   lane:  top ile kale arasında, topun "dist" metre önünde, "lat" kadar yana kaymış.
##          side "a"/"b": aynı sahnede iki taraf (a rastgele seçilir, b tersi);
##          side "near": yakın direk tarafı, "far": uzak direk tarafı.
##   line:  ceza sahası önünde dörtlü savunma hattı (xs: kale eksenine göre x'ler, z aralığı).
##   wall:  serbest vuruş barajı; topa 9,15 m uzakta, yakın direği kapatır.
##   press: yandan/önden topa yürüyen baskı oyuncusu (topu kapabilir, bkz. tier).
##   chase: kontrada arkadan kovalayan oyuncu (daha hızlı, her ligde topu kapabilir).

const MAX_TIER := 5

const LIST := [
	{
		"id": 1, "name": "Ceza sahası, merkez",
		"spot": {"x": [-3.5, 3.5], "z": [11.0, 17.5]},
		"camera": {"pitch": 22.0, "back": 5.5, "target_t": 0.5, "fov": 40.0},
		"defenders": [
			{"type": "lane", "dist": [4.0, 6.0], "lat": [0.7, 1.4], "side": "a"},
			{"type": "lane", "dist": [7.0, 9.0], "lat": [1.4, 2.2], "side": "b"},
			{"type": "press", "dist": [6.5, 8.0], "angle": [40.0, 70.0]},
		],
		"extra": [{"min_tier": 3, "type": "lane", "dist": [9.0, 11.0], "lat": [1.0, 1.8], "side": "a"}],
		"press_speed": 1.0,
	},
	{
		"id": 2, "name": "Dar açı",
		"spot": {"x_abs": [9.0, 13.0], "z": [3.0, 7.5]},
		"camera": {"pitch": 26.0, "back": 5.0, "target_t": 0.45, "fov": 44.0},
		"defenders": [
			{"type": "lane", "dist": [3.0, 4.5], "lat": [0.8, 1.4], "side": "near"},
			{"type": "lane", "dist": [7.0, 9.0], "lat": [1.8, 2.8], "side": "far"},
			{"type": "press", "dist": [5.5, 7.0], "angle": [60.0, 85.0], "from": "inside"},
		],
		"extra": [{"min_tier": 5, "type": "lane", "dist": [5.0, 6.5], "lat": [0.2, 0.6], "side": "near"}],
		"press_speed": 1.1,
	},
	{
		"id": 3, "name": "Uzaktan şut",
		"spot": {"x": [-4.0, 4.0], "z": [22.0, 27.0]},
		"camera": {"pitch": 22.0, "back": 7.5, "target_t": 0.42, "fov": 40.0},
		"defenders": [
			{"type": "line", "xs": [-6.5, -2.2, 2.2, 6.5], "z": [15.5, 17.5]},
			{"type": "press", "dist": [7.0, 9.0], "angle": [10.0, 35.0]},
		],
		"extra": [{"min_tier": 4, "type": "lane", "dist": [3.5, 5.0], "lat": [0.8, 1.5], "side": "a"}],
		"press_speed": 1.2,
	},
	{
		"id": 4, "name": "Serbest vuruş",
		"spot": {"x": [-8.0, 8.0], "z": [18.0, 24.0]},
		"camera": {"pitch": 15.0, "back": 5.5, "target_t": 0.42, "fov": 42.0},
		"defenders": [
			{"type": "wall", "count": 3},
			{"type": "lane", "dist": [12.0, 15.0], "lat": [1.5, 3.0], "side": "far"},
		],
		"extra": [],
		"keeper": {"far_bias": 0.7},
		"no_press": true,
		"set_piece": true,
	},
	{
		"id": 5, "name": "Kontra, karşı karşıya",
		# Savunmanın arkasına sarkıldı: top ceza sahasının içinde, kaleciyle karşı
		# karşıya. Kaleci açıyı daraltmak için çıkar, arkadan kovalayan yetişmeye çalışır.
		"spot": {"zones": [
			{"x": [-3.5, 3.5], "z": [11.5, 15.5]},
			{"x": [-11.0, -6.0], "z": [8.0, 14.0]},
			{"x": [6.0, 11.0], "z": [8.0, 14.0]},
		]},
		"camera": {"pitch": 22.0, "back": 4.5, "target_t": 0.5, "fov": 44.0},
		"defenders": [
			{"type": "chase", "dist": [3.8, 5.0], "angle": [140.0, 165.0]},
		],
		"extra": [{"min_tier": 3, "type": "chase", "dist": [5.0, 6.5], "angle": [195.0, 220.0]}],
		"keeper": {"rush": 2.0, "rush_max": 1.8},
		"press_speed": 1.6,
		"decision_time": 0.75,
	},
	{
		"id": 6, "name": "Penaltı",
		"spot": {"x": [0.0, 0.0], "z": [11.0, 11.0]},
		"camera": {"pitch": 17.0, "back": 5.0, "target_t": 0.35, "fov": 40.0},
		"defenders": [],
		"extra": [],
		"keeper": {"line": 0.15, "guess": 0.45},
		"no_press": true,
		"set_piece": true,
	},
	{
		"id": 7, "name": "Kafa vuruşu",
		# Kanattan ya da kornerden (%35) arkadaşın orta yapar; top kafana varmadan yönü ve gücü çekip bırakmalısın.
		# Bırakmazsan top savunmaya kalır. Yanındaki adam hava topuna seninle sıçrar.
		"header": true,
		"spot": {"x": [-4.5, 4.5], "z": [6.5, 11.0]},
		"cross": {"x_abs": [20.0, 27.0], "z": [6.0, 16.0], "apex": [3.6, 4.6], "time": [1.55, 1.85], "corner_chance": 0.35},
		"camera": {"pitch": 18.0, "back": 4.5, "target_t": 0.38, "fov": 64.0},
		"defenders": [
			{"type": "mark"},
			{"type": "lane", "dist": [3.0, 4.5], "lat": [1.6, 2.6], "side": "far"},
		],
		"extra": [{"min_tier": 3, "type": "lane", "dist": [2.5, 3.5], "lat": [1.2, 2.0], "side": "near"}],
		"no_press": true,
	},
]


static func count() -> int:
	return LIST.size()


static func get_by_id(id: int) -> Dictionary:
	for s: Dictionary in LIST:
		if s.id == id:
			return s
	return LIST[0]


## Baskı/kovalama hızı (m/sn): sahnenin temel hızının 1,2 katı, lig arttıkça
## %30'ar artar (5. ligde 2,2 katı). Başlangıç mesafesi sahneden gelir.
static func press_speed(scen: Dictionary, tier: int) -> float:
	return float(scen.get("press_speed", 1.0)) * 1.2 * (1.0 + 0.3 * (tier - 1))


## Karar süresi (sn): topa dokunup şutu/pası bırakmak için verilen süre.
## Süre biterse rakip topu kapar. 1. ligde 5 sn, her lig 0,4 sn azalır;
## sahne kendi çarpanını verebilir (kontra daha kısa). Duran topta süre yok (0).
const DECISION_BASE := 5.0
const DECISION_STEP := 0.4


static func decision_time(scen: Dictionary, tier: int) -> float:
	if scen.get("set_piece", false):
		return 0.0
	return (DECISION_BASE - DECISION_STEP * (tier - 1)) * float(scen.get("decision_time", 1.0))


## Gol beklentisi (xG): kaleyi gören açı ve mesafeden. Kafa ve vole düşürür,
## yakın baskı düşürür, lig yükseldikçe kaleciler iyileşir.
const PENALTY_XG := 0.76
## Bu değerin üstündeki fırsat "büyük fırsat" sayılır (kaçarsa maç puanı -1).
const BIG_CHANCE_XG := 0.30


static func xg(p: Vector3, header: bool, volley: bool, pressure: bool, tier: int) -> float:
	var d := Vector2(p.x, p.z).length()
	var a := Vector2(-Stadium3D.GOAL_HALF_W - p.x, -p.z)
	var b := Vector2(Stadium3D.GOAL_HALF_W - p.x, -p.z)
	var angle := absf(a.angle_to(b))
	var logit := -0.17 + 1.0 * angle - 0.12 * d
	if header:
		logit -= 1.1
	elif volley:
		logit -= 0.4
	if pressure:
		logit -= 0.6
	logit -= 0.12 * (tier - 1)
	return 1.0 / (1.0 + exp(-logit))


## Baskı ve kovalayan oyuncu her ligde topu kapabilir.
static func can_tackle(def_type: String, _tier: int) -> bool:
	return def_type == "chase" or def_type == "press"


## Kalecinin tepki süresi ve plonjon hızı lige göre (yüksek ligde daha iyi kaleci).
static func keeper_reaction(tier: int) -> float:
	return 0.18 - 0.012 * (tier - 1)


static func keeper_dive_per_m(tier: int) -> float:
	return 0.088 - 0.004 * (tier - 1)


static func defender_reaction(tier: int) -> float:
	return 0.18 - 0.018 * (tier - 1)


static func defender_reach(tier: int) -> float:
	return 0.6 + 0.07 * (tier - 1)


## Kafa topunda yanındaki adamın hava mücadelesini kazanma ihtimali.
static func header_duel(tier: int) -> float:
	return 0.2 + 0.04 * (tier - 1)


## Barajdaki oyuncu sayısı: 3, 3. ligde 4, 5. ligde 5.
static func wall_count(base: int, tier: int) -> int:
	return base + (1 if tier >= 3 else 0) + (1 if tier >= 5 else 0)


## Sahne için top noktası.
static func spot(scen: Dictionary, rng: RandomNumberGenerator) -> Vector3:
	var sp: Dictionary = scen.spot
	if sp.has("zones"):
		sp = sp.zones[rng.randi() % sp.zones.size()]
	var z := rng.randf_range(sp.z[0], sp.z[1])
	var x := 0.0
	if sp.has("x_abs"):
		x = rng.randf_range(sp.x_abs[0], sp.x_abs[1]) * (1.0 if rng.randf() < 0.5 else -1.0)
	else:
		x = rng.randf_range(sp.x[0], sp.x[1])
	return Vector3(x, 0, z)
