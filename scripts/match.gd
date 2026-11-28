extends Node
## Maç simülasyonu: 90 dakika arka planda akar; oyuncuya top düştüğünde maç durur
## ve bir "an" oynatılır: 3D şut sahnesi (Shot3D) ya da 3D pas sahnesi (Pass3D).
## Anın sonucu skora, anlatıma ve maç puanına yansır.
##
## Akış:
##  - İlk açılışta oyuncu karakterini oluşturur (ad, soyad, forma adı).
##  - Pozisyon gelince maç akışına forma adıyla pozisyon yazılır, 1 saniye sonra
##    doğrudan pozisyona geçilir (kart / düğme yok). Pozisyonda ekranda yazı yok.
##  - Anlatım satırları olayın kulübünün rengiyle yazılır (her kulübün 2 rengi var).
##
## Notlardaki kararlar (tasarim/NOTLAR.md):
##  - Orta saha pasından sonra bazen top yeniden oyuncuya gelir ve hemen bir şut
##    anı başlar (pas → şut zinciri).
##  - Bazen pastan sonra top oyuncuya dönmez; atak simülasyonda sürer (golle de bitebilir).
##  - Ceza sahasına yapılan pas/ortadan gol olursa oyuncuya asist yazılır.

enum Phase { PROFILE, PRE, RUNNING, MOMENT_INTRO, IN_MOMENT, HALFTIME, FULLTIME }

const SHOT_SCENE := preload("res://scenes/shot3d.tscn")
const PASS_SCENE := preload("res://scenes/pass3d.tscn")
const DRIBBLE_SCENE := preload("res://scenes/dribble.tscn")

# --- Çalım anları ---
## Bazı şut/pas anları önce çalımla başlar (adamını geç ya da kontra): olasılık.
const DRIBBLE_PREFIX := 0.35
## Çalımdan sonra puan: geçersen +, kaptırırsan / süre biterse sert düşüş, top dışarı -.
const DRIBBLE_WIN := 0.15
const DRIBBLE_LOSS := 0.6
const DRIBBLE_OUT := 0.4
const FADE_TIME := 0.15

const SECONDS_PER_MINUTE := 0.22
const SPEEDS := [1.0, 3.0]
const OPP_GOAL_CHANCE := 0.016    # dakika başına rakip gol olasılığı
const MATE_GOAL_CHANCE := 0.010   # dakika başına takım arkadaşı golü
const FLAVOR_CHANCE := 0.06       # dakika başına renk katan anlatım satırı
const MOMENT_GAP := 9             # iki an arasında en az bu kadar dakika olur
const MAX_LEAGUE := 5
const INTRO_WAIT := 1.0           # pozisyon yazıldıktan sonra pozisyona geçmeden önce bekleme
const FAN_LEVELS := [0.2, 0.6, 0.95]

# Orta saha pasından sonra ne olur?
const CHAIN_CHANCE := 0.45        # top yeniden oyuncuya gelir → şut anı
const RUN_ON_GOAL := 0.12         # top dönmez ama atak golle biter
const CHAIN_SHOTS := [1, 2, 3, 5] # zincirde gelebilecek şut sahneleri

const START_RATING := 6.0
## Asist dışı başarılı pas en fazla bu kadar; kaçan pas bu kadar düşürür.
const PASS_GAIN := 0.1
const PASS_LOSS := 0.4
## Büyük fırsat (xG ≥ ShotScenarios.BIG_CHANCE_XG) kaçarsa.
const BIG_MISS := 1.2
const RATING_WIN := 0.4
const RATING_LOSS := -0.5

## Anlar. kind: shot / pass / dribble; scene: ShotScenarios / Pass3D.PASS_SCENES sırası
## (çalımda Dribble3D senaryo adı);
## weight: ne sıklıkla gelir; intro: maç akışına yazılan satır ({p} = forma adı).
const MOMENTS := [
	{"kind": "shot", "scene": 1, "weight": 1.0, "intro": "{p} ceza sahasında topla buluştu!"},
	{"kind": "shot", "scene": 2, "weight": 0.8, "intro": "{p} kanattan içeri kat ediyor, açı dar."},
	{"kind": "shot", "scene": 3, "weight": 0.8, "intro": "{p} ceza sahası dışında boş, uzaktan deneyecek."},
	{"kind": "shot", "scene": 4, "weight": 0.6, "intro": "Ceza sahası dışında serbest vuruş! Topun başında {p}."},
	{"kind": "shot", "scene": 5, "weight": 0.8, "intro": "Kontra atak! {p} savunmanın arkasına sarktı."},
	{"kind": "shot", "scene": 6, "weight": 0.25, "intro": "Penaltı! Topun başında {p}."},
	{"kind": "shot", "scene": 7, "weight": 0.7, "intro": "Kanattan orta geliyor, {p} ceza sahasında kafaya yükseliyor!"},
	{"kind": "pass", "scene": 1, "weight": 1.0, "intro": "{p} orta sahada topu aldı, forvet derine koşuyor."},
	{"kind": "pass", "scene": 2, "weight": 1.0, "intro": "{p} kanatta boş, ortaya hazırlanıyor."},
	{"kind": "pass", "scene": 3, "weight": 0.8, "intro": "{p} kanatta topla, önünde koşu yapan arkadaşı var."},
	{"kind": "pass", "scene": 4, "weight": 0.7, "intro": "{p} oyunu karşı kanada taşıyabilir."},
	{"kind": "pass", "scene": 5, "weight": 0.9, "intro": "{p} ceza sahası önünde: ara pası mı, şut mu?"},
	{"kind": "pass", "scene": 6, "weight": 0.7, "intro": "Korner! Topun başında {p}."},
	{"kind": "pass", "scene": 7, "weight": 0.8, "intro": "{p} kanattan çizgiye indi, geri pas için bakıyor."},
	{"kind": "pass", "scene": 8, "weight": 0.7, "intro": "{p} ceza sahası önünde, arkadaşıyla duvar pası yapabilir."},
	{"kind": "dribble", "scene": "orta_saha", "weight": 0.5, "intro": "{p} orta sahada topla, rakip baskıya geliyor!"},
	{"kind": "dribble", "scene": "kanat", "weight": 0.5, "intro": "{p} kanatta topla buluştu, karşısında bek var."},
	{"kind": "dribble", "scene": "adam", "weight": 0.5, "intro": "{p} topla savunmacının üstüne gidiyor!"},
	{"kind": "dribble", "scene": "kontra", "weight": 0.4, "intro": "Kontra! {p} topla ileri çıkıyor!"},
]

## Renk katan anlatım satırları: "team": home / away / none (satırın rengi).
const FLAVOR := [
	{"t": "{opp} topu ayağında tutuyor, sabırlı oynuyor.", "team": "away"},
	{"t": "{home} orta sahada baskı kuruyor.", "team": "home"},
	{"t": "Sert bir müdahale, hakem oyunu durdurdu.", "team": "none"},
	{"t": "Tribünler {home} için tezahürat yapıyor.", "team": "home"},
	{"t": "{opp} kanattan etkili, savunma zorlanıyor.", "team": "away"},
	{"t": "{home} korner kazandı ama top savunmadan döndü.", "team": "home"},
	{"t": "Hoca kenardan bağırıyor: \"Öne çık!\"", "team": "home"},
	{"t": "{opp} kalecisi uzun vurdu, top orta sahada.", "team": "away"},
]

# --- Tema: göz yormayan kırık beyaz ---
const BG := Color("e9e7e1")
const PANEL := Color("f6f5f1")
const BORDER := Color(0, 0, 0, 0.08)
const TEXT := Color("2a2a2a")
const MUTED := Color("6e6c66")
const ACCENT := Color("2f9e4f")
const SOFT_BUTTON := Color("d8d5cc")
const GOOD := Color("1e7b45")
const BAD := Color("b03a2e")

var rng := RandomNumberGenerator.new()
var phase := Phase.PRE
var minute := 0
var acc := 0.0
var speed_index := 0
var league := 1
var fan_index := 1
var opponent := ""
var home_score := 0
var away_score := 0
var my_goals := 0
var my_shots := 0
var my_assists := 0
var passes_ok := 0
var passes_total := 0
var rating := START_RATING
var moment_minutes: Array[int] = []
var current_moment := {}
var _chain_next := false
var _intro_timer := 0.0
## Kariyer maçı (Career.pending doluysa): takımlar, lig, enerji oradan gelir;
## maç sonunda sonuç kariyere yazılır ve kariyer ekranına dönülür.
var career := {}
## Enerji düşükse (Career.BENCH_ENERGY) maça yedek başlanır, SUB_MINUTE'te oyuna girilir.
var bench := false
const SUB_MINUTE := 60
## Üst liglerde ilişkilerin etkisi: takım "high" daha çok pozisyon, "low" daha az
## pas/pozisyon; hocayla iyi ilişkide duran toplar (serbest vuruş, penaltı, korner) oyuncuda.
var team_level := ""
var set_pieces := false
## Duran top anları: şut 4 (serbest vuruş), şut 6 (penaltı), pas 6 (korner).
const SET_PIECE_BOOST := 2.5
const LOW_TEAM_PASS := 0.5

var sfx: Sfx
var moment_node: Node = null
var fade: ColorRect
var ui: CanvasLayer
var match_root: Control
var minute_label: Label
var home_label: Label
var away_label: Label
var home_stripes: HBoxContainer
var away_stripes: HBoxContainer
var score_label: Label
var player_label: Label
var rating_label: Label
var stats_label: Label
var feed: VBoxContainer
var action_button: Button
var speed_button: Button
var league_button: Button
var fan_button: Button
var test_row: HBoxContainer
var card_overlay: ColorRect
var card_panel: PanelContainer
var card_kicker: Label
var card_title: Label
var card_text: Label
var card_button: Button
# Karakter oluşturma
var profile_root: Control
var first_edit: LineEdit
var last_edit: LineEdit
var shirt_edit: LineEdit
var profile_error: Label


func _ready() -> void:
	var test_scene := _test_scene()
	if test_scene != "":
		get_tree().change_scene_to_file.call_deferred(test_scene)
		return
	rng.randomize()
	sfx = Sfx.new()
	add_child(sfx)
	# Pozisyonlar arası kısa kararma (çalım → sonraki pozisyon).
	var fade_layer := CanvasLayer.new()
	fade_layer.layer = 60
	add_child(fade_layer)
	fade = ColorRect.new()
	fade.color = Color(0, 0, 0, 0)
	fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fade_layer.add_child(fade)
	_build_ui()
	career = Career.pending
	if not career.is_empty():
		PlayerProfile.exists()
		league = int(career.tier)
		_show_profile(false)
		_new_match()
		return
	if PlayerProfile.exists():
		_show_profile(false)
		_new_match()
	else:
		_show_profile(true)


## Geliştirme kapısı: web'de adres "?sahne=3d" / "?sahne=pas", masaüstünde
## "-- --sahne=3d" / "-- --sahne=pas" ile açılırsa doğrudan test sahnesine geçilir.
func _test_scene() -> String:
	var args := " ".join(OS.get_cmdline_user_args())
	if OS.has_feature("web"):
		var query: Variant = JavaScriptBridge.eval("window.location.search", true)
		if query is String:
			args += " " + (query as String)
	if args.contains("sahne=pas"):
		return "res://scenes/pass3d.tscn"
	if args.contains("sahne=3d"):
		return "res://scenes/shot3d.tscn"
	return ""


func home_team() -> String:
	return String(career.club) if not career.is_empty() else ClubData.HOME_TEAM


func shirt() -> String:
	return PlayerProfile.shirt_name if PlayerProfile.shirt_name != "" else "OYUNCU"


func fan_support() -> float:
	return float(career.fan_support) if not career.is_empty() else FAN_LEVELS[fan_index]


func home_color() -> Color:
	return ClubData.primary(home_team())


func away_color() -> Color:
	return ClubData.primary(opponent)


# ================================================================== Maç akışı

func _new_match() -> void:
	phase = Phase.PRE
	minute = 0
	acc = 0.0
	home_score = 0
	away_score = 0
	my_goals = 0
	my_shots = 0
	my_assists = 0
	passes_ok = 0
	passes_total = 0
	rating = START_RATING
	_chain_next = false
	opponent = String(career.opponent) if not career.is_empty() else ClubData.OPPONENTS[rng.randi() % ClubData.OPPONENTS.size()]
	moment_minutes.clear()
	bench = not career.is_empty() and bool(career.get("bench", false))
	team_level = String(career.get("team_level", "")) if not career.is_empty() else ""
	set_pieces = not career.is_empty() and bool(career.get("set_pieces", false))
	var count := rng.randi_range(4, 6)
	if team_level == "high":
		count = rng.randi_range(5, 7)
	elif team_level == "low":
		count = rng.randi_range(2, 4)
	if bench:
		count = maxi(1, count - 3)
	var first_min := SUB_MINUTE + 2 if bench else 4
	var tries := 0
	while moment_minutes.size() < count and tries < 500:
		tries += 1
		var m := rng.randi_range(first_min, 88)
		if m == 45 or moment_minutes.any(func(o: int) -> bool: return absi(o - m) < MOMENT_GAP):
			continue
		moment_minutes.append(m)
	for child in feed.get_children():
		child.queue_free()
	if career.is_empty():
		_add_feed("Bugün %s karşısındayız (%d. lig). %s ilk on birde." % [opponent, league, shirt()], MUTED)
	else:
		var energy := int(career.energy)
		var where := ("Bugün iç sahada %s ile karşılaşıyoruz." % opponent) if career.home else ("Bugün %s deplasmanındayız." % opponent)
		if bench:
			_add_feed("%s, %d. hafta. %s" % [career.league, int(career.week), where], MUTED)
			if String(career.get("bench_reason", "energy")) == "form":
				_add_feed("Son 3 maç ortalaman %.1f. Hoca formdan memnun değil, %s yedek kulübesinde; %d. dakikada oyuna girecek." % [float(career.get("form_avg", 0.0)), shirt(), SUB_MINUTE], BAD)
			else:
				_add_feed("Enerjin düşük (%d). Hoca %s'yu yedek kulübesinde başlatıyor; %d. dakikada oyuna girecek." % [energy, shirt(), SUB_MINUTE], BAD)
		else:
			_add_feed("%s, %d. hafta. %s %s ilk on birde." % [career.league, int(career.week), where, shirt()], MUTED)
		if set_pieces:
			_add_feed("Hoca duran topları sana verdi: serbest vuruş, penaltı ve kornerler sende.", GOOD)
		if team_level == "high":
			_add_feed("Takım arkadaşların topu hep sana arıyor.", GOOD)
		elif team_level == "low":
			_add_feed("Takım arkadaşların sana pas vermekte isteksiz.", BAD)
	card_overlay.visible = false
	_set_action("MAÇA BAŞLA", true)
	_refresh()


func _process(delta: float) -> void:
	if phase == Phase.MOMENT_INTRO:
		_intro_timer -= delta
		if _intro_timer <= 0.0:
			_start_moment()
		return
	if phase != Phase.RUNNING:
		return
	acc += delta * SPEEDS[speed_index]
	while acc >= SECONDS_PER_MINUTE and phase == Phase.RUNNING:
		acc -= SECONDS_PER_MINUTE
		_tick_minute()


func _tick_minute() -> void:
	minute += 1
	if bench and minute == SUB_MINUTE:
		_add_feed("%d' Oyuncu değişikliği: %s oyuna giriyor!" % [minute, shirt()], home_color(), true)
	if moment_minutes.has(minute):
		_open_moment()
	else:
		_random_events()
	if phase == Phase.RUNNING:
		if minute == 45:
			phase = Phase.HALFTIME
			sfx.play("whistle_end", -6.0)
			_add_feed("45' Devre arası. Skor %d - %d." % [home_score, away_score], MUTED)
			_set_action("İKİNCİ YARI", true)
		elif minute >= 90:
			_full_time()
	_refresh()


## Gol olasılıkları: kariyerde iki takımın gücüne göre; üst liglerde (3. Lig ve
## yukarısı) oyuncunun o anki maç puanı da takımın oyununu etkiler (sahadaysa).
func _goal_chances() -> Array:
	var opp := OPP_GOAL_CHANCE
	var mate := MATE_GOAL_CHANCE
	if career.is_empty():
		return [opp, mate]
	var diff := (Career.strength(home_team()) - Career.strength(opponent)) / 40.0
	mate *= exp(diff)
	opp *= exp(-diff)
	# Maç öncesi basında rakibi küçümsediysen rakip hırslanır.
	opp *= float(career.get("opp_boost", 1.0))
	var on_pitch := not bench or minute >= SUB_MINUTE
	if league >= 2 and on_pitch:
		var f := rating - 6.5
		mate *= clampf(1.0 + 0.25 * f, 0.5, 2.0)
		opp *= clampf(1.0 - 0.15 * f, 0.5, 1.5)
	return [opp, mate]


func _random_events() -> void:
	var r := rng.randf()
	var ch := _goal_chances()
	var opp_ch: float = ch[0]
	var mate_ch: float = ch[1]
	if r < opp_ch:
		away_score += 1
		sfx.play("groan", -6.0)
		_add_feed("%d' GOL... %s ağları sarstı. %d - %d" % [minute, opponent, home_score, away_score], away_color(), true)
	elif r < opp_ch + mate_ch:
		home_score += 1
		sfx.play("cheer", -8.0)
		_add_feed("%d' GOL! %s kafayla öne geçirdi! %d - %d" % [minute, home_team(), home_score, away_score], home_color(), true)
	elif r < opp_ch + mate_ch + FLAVOR_CHANCE:
		var f: Dictionary = FLAVOR[rng.randi() % FLAVOR.size()]
		var col := MUTED
		if f.team == "home":
			col = home_color()
		elif f.team == "away":
			col = away_color()
		_add_feed("%d' %s" % [minute, String(f.t).format({"home": home_team(), "opp": opponent})], col)


func _full_time() -> void:
	phase = Phase.FULLTIME
	sfx.play("whistle_end", -3.0)
	var outcome_text := "BERABERLİK"
	var outcome_color := TEXT
	if home_score > away_score:
		rating += RATING_WIN
		outcome_text = "GALİBİYET"
		outcome_color = GOOD
	elif home_score < away_score:
		rating += RATING_LOSS
		outcome_text = "MAĞLUBİYET"
		outcome_color = BAD
	var morale := float(career.get("morale", 0.0))
	rating += morale
	rating = clampf(rating, 1.0, 10.0)
	_add_feed("90' Maç bitti: %s %d - %d %s" % [home_team(), home_score, away_score, opponent], MUTED)
	var lines := "%s %d - %d %s\n\n%s\nGol: %d   Asist: %d   Şut: %d\nPas: %d/%d\nMaç puanı: %.1f" % [
		home_team(), home_score, away_score, opponent, shirt(), my_goals, my_assists, my_shots, passes_ok, passes_total, rating]
	if rating >= 8.0:
		lines += "\n\nMAÇIN ADAMI: %s" % shirt()
	if bench:
		lines += "\n(Yedek başladın, %d. dakikada girdin.)" % SUB_MINUTE
	if absf(morale) >= 0.05:
		lines += "\n(Moral: %+.1f)" % morale
	_show_card("MAÇ SONU", outcome_text, lines, "YENİ MAÇ" if career.is_empty() else "DEVAM", outcome_color)
	_set_action("", false)


# ================================================================== Anlar

func _pick_moment() -> Dictionary:
	var total := 0.0
	for m: Dictionary in MOMENTS:
		total += _moment_weight(m)
	var r := rng.randf() * total
	for m: Dictionary in MOMENTS:
		r -= _moment_weight(m)
		if r <= 0.0:
			return m
	return MOMENTS[0]


func _moment_weight(m: Dictionary) -> float:
	var w := float(m.weight)
	var set_piece: bool = (m.kind == "shot" and int(m.scene) in [4, 6]) or (m.kind == "pass" and int(m.scene) == 6)
	if set_pieces and set_piece:
		w *= SET_PIECE_BOOST
	if team_level == "low" and m.kind == "pass" and not set_piece:
		w *= LOW_TEAM_PASS
	return w


func _shot_moment(scene_id: int) -> Dictionary:
	for m: Dictionary in MOMENTS:
		if m.kind == "shot" and int(m.scene) == scene_id:
			return m
	return MOMENTS[0]


## Pozisyon: akışa forma adıyla yazılır, INTRO_WAIT sonra doğrudan pozisyona geçilir.
func _open_moment(chain := false) -> void:
	phase = Phase.MOMENT_INTRO
	_intro_timer = INTRO_WAIT
	var text := ""
	if chain:
		current_moment = _shot_moment(CHAIN_SHOTS[rng.randi() % CHAIN_SHOTS.size()])
		text = "Paslaşma sürüyor, top yeniden %s ile buluştu! %s" % [shirt(), String(current_moment.intro).format({"p": shirt()})]
	else:
		current_moment = _pick_moment()
		# Bazı uzaktan şut, kontra ve ara pası anları önce çalımla başlar.
		var pre := ""
		if current_moment.kind == "shot" and int(current_moment.scene) == 3:
			pre = "adam"
		elif current_moment.kind == "shot" and int(current_moment.scene) == 5:
			pre = "kontra"
		elif current_moment.kind == "pass" and int(current_moment.scene) == 5:
			pre = "adam"
		if pre != "" and rng.randf() < DRIBBLE_PREFIX:
			current_moment = _dribble_moment(pre)
		text = String(current_moment.intro).format({"p": shirt()})
	_add_feed("%d' %s" % [minute, text], home_color(), true)
	_refresh()


func _dribble_moment(scen_id: String) -> Dictionary:
	for m: Dictionary in MOMENTS:
		if m.kind == "dribble" and String(m.scene) == scen_id:
			return m
	return MOMENTS[0]


## spot: çalımdan sonra pozisyon bu noktadan başlar (INF: sahnenin kendi bölgesi).
func _start_moment(spot := Vector3.INF) -> void:
	phase = Phase.IN_MOMENT
	if current_moment.kind == "dribble":
		_start_dribble()
		return
	var scene: PackedScene = SHOT_SCENE if current_moment.kind == "shot" else PASS_SCENE
	moment_node = scene.instantiate()
	moment_node.moment_mode = true
	moment_node.external_sfx = sfx
	moment_node.spot_override = spot
	moment_node.match_ctx = {
		"league": league,
		"fan_support": fan_support(),
		"home_kit": ClubData.colors(home_team()),
		"away_kit": ClubData.colors(opponent),
		"home_kit_full": ClubData.kit(home_team()),
		"attrs": career.get("attrs", {}),
		"away_kit_full": ClubData.kit_against(opponent, ClubData.kit(home_team())),
	}
	add_child(moment_node)
	moment_node.moment_done.connect(_on_moment_done)
	moment_node.start_moment(int(current_moment.scene), league, "")
	ui.visible = false


func _start_dribble() -> void:
	var dn: Dribble3D = DRIBBLE_SCENE.instantiate()
	dn.moment_mode = true
	dn.external_sfx = sfx
	dn.attrs = career.get("attrs", {})
	# Kondisyon barı maça girilen enerjiden başlar.
	dn.start_stamina = float(career.get("energy", 100)) if not career.is_empty() else 100.0
	dn.match_ctx = {
		"league": league,
		"fan_support": fan_support(),
		"home_kit_full": ClubData.kit(home_team()),
		"away_kit_full": ClubData.kit_against(opponent, ClubData.kit(home_team())),
	}
	moment_node = dn
	add_child(dn)
	dn.moment_done.connect(_on_moment_done)
	dn.start_moment(String(current_moment.scene), league)
	ui.visible = false


## Çalım bitti. Başarılıysa topun bırakıldığı yere göre sonraki pozisyon (kafa yok):
##   ceza sahasında: kontradan karşı karşıya, kenardaysa dar açı, değilse merkez şut;
##   kanatta çizgiye yakın: çizgiden geri pas, daha gerideyse orta;
##   ceza sahası önü: uzaktan şut ya da ara pası; daha geride: ileri pas / kanat değiştirme.
func _dribble_follow(pos: Vector3, scen_id: String) -> Dictionary:
	var ax := absf(pos.x)
	var in_box := pos.z <= 16.5 and ax <= 20.16
	if in_box and scen_id == "kontra":
		return {"kind": "shot", "scene": 5}
	if in_box:
		return {"kind": "shot", "scene": 2 if ax > 9.0 else 1}
	if ax > 16.0 and pos.z <= 26.0:
		return {"kind": "pass", "scene": 7 if pos.z <= 8.0 else 2}
	if pos.z <= 30.0:
		return {"kind": "shot", "scene": 3} if rng.randf() < 0.5 else {"kind": "pass", "scene": 5}
	if ax > 16.0:
		return {"kind": "pass", "scene": 3}
	return {"kind": "pass", "scene": 1} if rng.randf() < 0.6 else {"kind": "pass", "scene": 4}


func _on_dribble_done(result: int, info: Dictionary) -> void:
	var p := shirt()
	if result != 1:
		if moment_node != null:
			moment_node.queue_free()
			moment_node = null
		ui.visible = true
		match String(info.get("reason", "lost")):
			"out":
				rating -= DRIBBLE_OUT
				_home_line("%s topu fazla açtı, top taca çıktı." % p)
			"time":
				rating -= DRIBBLE_LOSS
				_add_feed("%d' %s topla oyalandı, %s savunması topu kaptı." % [minute, p, opponent], away_color())
			_:
				rating -= DRIBBLE_LOSS
				_add_feed("%d' %s çalım denedi, %s savunması topu kaptı." % [minute, p, opponent], away_color())
		rating = clampf(rating, 1.0, 10.0)
		_refresh()
		phase = Phase.RUNNING
		return
	rating += DRIBBLE_WIN
	_home_line("%s adamını geçti!" % p)
	var follow := _dribble_follow(info.get("pos", Vector3.ZERO), String(info.get("scenario", "")))
	current_moment = follow
	# Kısa kararma: çalım sahnesi kapanır, sonraki pozisyon bırakılan yerden açılır.
	var tw := create_tween()
	tw.tween_property(fade, "color:a", 1.0, FADE_TIME)
	await tw.finished
	if moment_node != null:
		moment_node.queue_free()
		moment_node = null
	_start_moment(info.get("pos", Vector3.INF))
	await get_tree().process_frame
	var tw2 := create_tween()
	tw2.tween_property(fade, "color:a", 0.0, FADE_TIME)


func _on_moment_done(kind: String, result: int, info: Dictionary) -> void:
	if kind == "dribble":
		_on_dribble_done(result, info)
		return
	if moment_node != null:
		moment_node.queue_free()
		moment_node = null
	ui.visible = true
	_chain_next = false
	if kind == "shot":
		_apply_shot(result, int(current_moment.scene), info)
	else:
		_apply_pass(result, info, int(current_moment.scene))
	rating = clampf(rating, 1.0, 10.0)
	_refresh()
	if _chain_next:
		_open_moment(true)
	else:
		phase = Phase.RUNNING


func _score_goal(text: String) -> void:
	home_score += 1
	_add_feed("%d' %s %s %d - %d" % [minute, text, home_team(), home_score, away_score], home_color(), true)


func _home_line(text: String) -> void:
	_add_feed("%d' %s" % [minute, text], home_color())


## Büyük fırsat kaçtı: puan doğrudan -1 (kurtarış, aut ya da top kapıldı fark etmez).
func _big_miss(xg: float) -> bool:
	if xg < ShotScenarios.BIG_CHANCE_XG:
		return false
	rating -= BIG_MISS
	_add_feed("%d' Büyük fırsat kaçtı! (xG %.2f)" % [minute, xg], BAD)
	return true


func _apply_shot(result: int, scene_id: int, info := {}) -> void:
	var p := shirt()
	var penalty := scene_id == 6
	var xg := float(info.get("xg", ShotScenarios.PENALTY_XG if penalty else 0.1))
	if scene_id == 7:
		_apply_header(result, xg)
		return
	if result != Shot3D.Outcome.GOAL and _big_miss(xg):
		if result != Shot3D.Outcome.LOST:
			my_shots += 1
		_home_line(("%s penaltıyı kaçırdı." if penalty else ("%s çok bekledi, top ayağından alındı." if result == Shot3D.Outcome.LOST else "%s net fırsatı değerlendiremedi.")) % p)
		return
	match result:
		Shot3D.Outcome.GOAL:
			my_shots += 1
			my_goals += 1
			rating += 1.0
			_score_goal(("GOL! %s penaltıyı gole çevirdi!" if penalty else "GOOOL! %s ağları buldu!") % p)
		Shot3D.Outcome.SAVE:
			my_shots += 1
			rating += 0.0 if penalty else 0.15
			_home_line(("%s penaltıda kaleciyi geçemedi." if penalty else "%s şutunu çekti, kaleci kurtardı.") % p)
		Shot3D.Outcome.LOST:
			rating -= 0.5
			_home_line("%s çok bekledi, top ayağından alındı." % p)
		_:
			my_shots += 1
			rating -= 0.8 if penalty else 0.5
			_home_line(("%s penaltıyı dışarı attı!" if penalty else "%s şutunu çekti, top auta gitti.") % p)


## Kafa vuruşu anı (şut sahnesi 7).
func _apply_header(result: int, xg: float) -> void:
	var p := shirt()
	if result == Shot3D.Outcome.GOAL:
		my_shots += 1
		my_goals += 1
		rating += 1.0
		_score_goal("GOOOL! %s kafayla ağları buldu!" % p)
		return
	if result != Shot3D.Outcome.LOST:
		my_shots += 1
	if _big_miss(xg):
		_home_line("%s kafa vuruşunda net fırsatı kaçırdı." % p)
		return
	match result:
		Shot3D.Outcome.SAVE:
			rating += 0.15
			_home_line("%s kafayı vurdu, kaleci kurtardı." % p)
		Shot3D.Outcome.LOST:
			rating -= 0.4
			_home_line("%s ortaya yetişemedi, savunma hava topunu kazandı." % p)
		_:
			rating -= 0.45
			_home_line("%s kafayı vurdu, top dışarıda." % p)


func _apply_pass(result: int, info: Dictionary, scene_id: int) -> void:
	var p := shirt()
	var length := float(info.get("length", 0.0))
	var shot: Dictionary = info.get("shot", {})
	var header := bool(shot.get("header", false))
	match result:
		Pass3D.PassResult.COMPLETE:
			passes_total += 1
			passes_ok += 1
			# Basit pas: en fazla +0,1 (ileri ya da istenen yere pas tam puan, diğerleri yarım).
			rating += PASS_GAIN if (float(info.get("forward", 0.0)) > 10.0 or info.get("called", false)) else PASS_GAIN * 0.5
			_home_line("%s pası arkadaşını buldu (%d m)." % [p, roundi(length)])
			if scene_id in [1, 3, 4]:
				var r := rng.randf()
				if r < CHAIN_CHANCE:
					_chain_next = true
				elif r < CHAIN_CHANCE + RUN_ON_GOAL:
					_score_goal("GOL! %s pasıyla başlayan atak ağlarda bitti." % p)
		Pass3D.PassResult.ASSIST:
			passes_total += 1
			passes_ok += 1
			my_assists += 1
			rating += 0.8
			_score_goal("GOL! %s! Asist: %s." % ["Kafayla geldi" if header else "Arkadaşı bitirdi", p])
		Pass3D.PassResult.CHANCE:
			passes_total += 1
			passes_ok += 1
			rating += PASS_GAIN
			var what := ""
			if shot.get("result", "") == "kurtarış":
				what = "%s kaleci kurtardı" % ("kafa vuruşunu" if header else "şutu")
			else:
				what = "%s auta gitti" % ("kafa vuruşu" if header else "şut")
			_home_line("%s fırsat yarattı: arkadaşının %s." % [p, what])
		Pass3D.PassResult.GOAL:
			passes_total += 1
			my_goals += 1
			rating += 1.0
			_score_goal("GOL! %s ortası doğrudan ağlarda!" % p)
		Pass3D.PassResult.SHOT_GOAL:
			my_shots += 1
			my_goals += 1
			rating += 1.0
			_score_goal(("GOOOL! %s duvar pasıyla ceza sahasına girdi ve vurdu!" if scene_id == 8 else "GOOOL! %s ceza sahası önünden vurdu!") % p)
		Pass3D.PassResult.SHOT_MISS:
			my_shots += 1
			if _big_miss(float(shot.get("xg", 0.0))):
				return
			match String(shot.get("result", "")):
				"kurtarış":
					rating += 0.15
					_home_line("%s şutunu çekti, kaleci kurtardı." % p)
				_:
					if shot.get("blocked", false):
						rating -= 0.1
						_home_line("%s şutunu çekti, savunma bloke etti." % p)
					else:
						rating -= 0.5
						_home_line("%s şutunu çekti, top auta gitti." % p)
		Pass3D.PassResult.INTERCEPTED:
			passes_total += 1
			rating -= PASS_LOSS
			_add_feed("%d' %s araya girdi, %s pası kesildi." % [minute, opponent, p], away_color())
		Pass3D.PassResult.CLEARED:
			passes_total += 1
			rating -= PASS_LOSS
			_add_feed("%d' %s savunması topu uzaklaştırdı." % [minute, opponent], away_color())
		Pass3D.PassResult.CLAIMED:
			passes_total += 1
			rating -= PASS_LOSS
			_add_feed("%d' %s kalecisi ortayı rahat kontrol etti." % [minute, opponent], away_color())
		Pass3D.PassResult.LOST:
			rating -= PASS_LOSS + 0.1
			_add_feed("%d' %s baskı yaptı, top %s ayağından alındı." % [minute, opponent, p], away_color())
		_:
			passes_total += 1
			rating -= PASS_LOSS
			_home_line("%s pası taça/auta çıktı." % p)


# ================================================================== Düğmeler

func _on_action_pressed() -> void:
	match phase:
		Phase.PRE:
			phase = Phase.RUNNING
			sfx.play("whistle_start", -4.0)
			_add_feed("1' Hakem düdüğü çaldı, maç başladı!", MUTED)
			_set_action("", false)
		Phase.HALFTIME:
			phase = Phase.RUNNING
			sfx.play("whistle_start", -4.0)
			_add_feed("46' İkinci yarı başladı.", MUTED)
			_set_action("", false)
	_refresh()


func _on_card_pressed() -> void:
	_hide_card()
	if phase == Phase.FULLTIME:
		if not career.is_empty():
			Career.finish_match(home_score, away_score, rating, my_goals, my_assists, [passes_ok, passes_total], bench)
			Career.pending = {}
			get_tree().change_scene_to_file("res://scenes/career.tscn")
			return
		_new_match()


func _on_speed_pressed() -> void:
	speed_index = (speed_index + 1) % SPEEDS.size()
	_refresh()


## Maç öncesi test ayarları (kariyer gelene kadar): lig ve taraftar barı.
func _on_league_pressed() -> void:
	if phase != Phase.PRE:
		return
	league = league % MAX_LEAGUE + 1
	_new_match()


func _on_fan_pressed() -> void:
	if phase != Phase.PRE:
		return
	fan_index = (fan_index + 1) % FAN_LEVELS.size()
	_refresh()


# ================================================================== Karakter oluşturma

func _show_profile(on: bool) -> void:
	profile_root.visible = on
	match_root.visible = not on
	if on:
		phase = Phase.PROFILE
		card_overlay.visible = false
		first_edit.text = PlayerProfile.first_name
		last_edit.text = PlayerProfile.last_name
		shirt_edit.text = PlayerProfile.shirt_name
		profile_error.text = ""


func _on_profile_save() -> void:
	var first := first_edit.text.strip_edges()
	var last := last_edit.text.strip_edges()
	var shirt_name := PlayerProfile.to_kit_letters(shirt_edit.text)
	if first == "" or last == "":
		profile_error.text = "Ad ve soyad gerekli."
		return
	if shirt_name == "":
		shirt_name = PlayerProfile.to_kit_letters(last)
	if shirt_name == "":
		profile_error.text = "Forma adı için İngilizce harf kullan (A–Z)."
		return
	if shirt_name.length() > PlayerProfile.MAX_SHIRT:
		profile_error.text = "Forma adı en fazla %d harf olabilir." % PlayerProfile.MAX_SHIRT
		return
	PlayerProfile.save_profile(first, last, shirt_name)
	_show_profile(false)
	_new_match()


# ================================================================== Arayüz

func _refresh() -> void:
	match phase:
		Phase.PRE: minute_label.text = "MAÇ ÖNCESİ"
		Phase.HALFTIME: minute_label.text = "DEVRE ARASI"
		Phase.FULLTIME: minute_label.text = "MAÇ SONU"
		_: minute_label.text = "%d'" % minute
	home_label.text = home_team()
	away_label.text = opponent
	home_label.label_settings.font_color = home_color()
	away_label.label_settings.font_color = away_color()
	_paint_stripes(home_stripes, ClubData.colors(home_team()))
	_paint_stripes(away_stripes, ClubData.colors(opponent))
	score_label.text = "%d - %d" % [home_score, away_score]
	player_label.text = "%d %s · %s" % [PlayerProfile.shirt_number, shirt(), PlayerProfile.full_name()]
	player_label.label_settings.font_color = home_color()
	rating_label.text = "Maç puanı: %.1f" % rating
	rating_label.label_settings.font_color = GOOD if rating >= 7.0 else (BAD if rating < 5.5 else TEXT)
	stats_label.text = "G %d · A %d · Pas %d/%d" % [my_goals, my_assists, passes_ok, passes_total]
	speed_button.text = "Hız x%d" % int(SPEEDS[speed_index])
	league_button.text = "Lig %d" % league
	fan_button.text = "Taraftar %%%d" % roundi(fan_support() * 100.0)
	test_row.visible = phase == Phase.PRE and career.is_empty()


func _paint_stripes(box: HBoxContainer, cols: Array) -> void:
	var kids := box.get_children()
	for i in kids.size():
		(kids[i] as ColorRect).color = cols[i % 2]


func _add_feed(text: String, color: Color, strong := false) -> void:
	var label := _label(32 if strong else 29, color, 0)
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = 100
	feed.add_child(label)
	feed.move_child(label, 0)  # en yeni satır en üstte
	label.modulate.a = 0.0
	create_tween().tween_property(label, "modulate:a", 1.0, 0.25)


func _set_action(text: String, show: bool) -> void:
	action_button.text = text
	action_button.visible = show


func _show_card(kicker: String, title: String, text: String, button: String, color: Color) -> void:
	card_kicker.text = kicker
	card_title.text = title
	card_title.label_settings.font_color = color
	card_text.text = text
	card_button.text = button
	card_overlay.visible = true
	card_panel.pivot_offset = card_panel.size * 0.5
	card_panel.scale = Vector2(0.85, 0.85)
	card_overlay.modulate.a = 0.0
	var tw := create_tween().set_parallel()
	tw.tween_property(card_overlay, "modulate:a", 1.0, 0.18)
	tw.tween_property(card_panel, "scale", Vector2.ONE, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _hide_card() -> void:
	card_overlay.visible = false


func _label(size: int, color: Color, outline: int) -> Label:
	var label := Label.new()
	var settings := LabelSettings.new()
	settings.font_size = size
	settings.font_color = color
	settings.outline_size = outline
	settings.outline_color = Color(0, 0, 0, 0.7)
	label.label_settings = settings
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _panel_style(color: Color, radius: int, margin: float, border := false) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(margin)
	if border:
		sb.border_color = BORDER
		sb.set_border_width_all(2)
	return sb


func _button(text: String, color: Color, font_size: int, height: float, font_color := Color.WHITE) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, height)
	b.add_theme_font_size_override("font_size", font_size)
	b.add_theme_stylebox_override("normal", _panel_style(color, 22, 12))
	b.add_theme_stylebox_override("hover", _panel_style(color.lightened(0.08), 22, 12))
	b.add_theme_stylebox_override("pressed", _panel_style(color.darkened(0.12), 22, 12))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	for c: String in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(c, font_color)
	return b


func _line_edit(placeholder: String, max_len: int) -> LineEdit:
	var e := LineEdit.new()
	e.placeholder_text = placeholder
	e.max_length = max_len
	e.custom_minimum_size = Vector2(0, 96)
	e.add_theme_font_size_override("font_size", 36)
	e.add_theme_color_override("font_color", TEXT)
	e.add_theme_color_override("font_placeholder_color", MUTED)
	e.add_theme_stylebox_override("normal", _panel_style(Color.WHITE, 18, 20, true))
	e.add_theme_stylebox_override("focus", _panel_style(Color.WHITE, 18, 20, true))
	e.text_changed.connect(func(_t: String) -> void: profile_error.text = "")
	return e


func _safe_top_inset() -> float:
	if not OS.has_feature("mobile"):
		return 0.0
	var win := DisplayServer.window_get_size()
	if win.y <= 0:
		return 0.0
	var safe := DisplayServer.get_display_safe_area()
	return maxf(0.0, float(safe.position.y)) * get_viewport().get_visible_rect().size.y / float(win.y)


func _stripes() -> HBoxContainer:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 0)
	box.custom_minimum_size = Vector2(0, 10)
	for i in 2:
		var c := ColorRect.new()
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		c.custom_minimum_size = Vector2(0, 10)
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(c)
	return box


func _build_ui() -> void:
	ui = CanvasLayer.new()
	ui.layer = 5
	add_child(ui)

	var bg := ColorRect.new()
	bg.color = BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 32)
	margin.add_theme_constant_override("margin_top", 32 + int(_safe_top_inset()))
	ui.add_child(margin)
	match_root = margin

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 20)
	margin.add_child(col)

	# --- Skor tabelası ---
	var board := PanelContainer.new()
	board.add_theme_stylebox_override("panel", _panel_style(PANEL, 28, 26, true))
	col.add_child(board)
	var board_col := VBoxContainer.new()
	board_col.add_theme_constant_override("separation", 10)
	board.add_child(board_col)
	minute_label = _label(30, MUTED, 0)
	minute_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	board_col.add_child(minute_label)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	board_col.add_child(row)
	var home_col := VBoxContainer.new()
	home_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	home_col.add_theme_constant_override("separation", 8)
	row.add_child(home_col)
	home_label = _label(40, TEXT, 0)
	home_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	home_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	home_label.custom_minimum_size.x = 60
	home_col.add_child(home_label)
	home_stripes = _stripes()
	home_col.add_child(home_stripes)
	score_label = _label(80, TEXT, 0)
	score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	score_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(score_label)
	var away_col := VBoxContainer.new()
	away_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	away_col.add_theme_constant_override("separation", 8)
	row.add_child(away_col)
	away_label = _label(40, TEXT, 0)
	away_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	away_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	away_label.custom_minimum_size.x = 60
	away_col.add_child(away_label)
	away_stripes = _stripes()
	away_col.add_child(away_stripes)

	# --- Oyuncu satırı ---
	player_label = _label(30, TEXT, 0)
	col.add_child(player_label)
	var info := HBoxContainer.new()
	col.add_child(info)
	rating_label = _label(30, TEXT, 0)
	rating_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_child(rating_label)
	stats_label = _label(28, MUTED, 0)
	info.add_child(stats_label)

	# --- Maç akışı ---
	var feed_panel := PanelContainer.new()
	feed_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	feed_panel.add_theme_stylebox_override("panel", _panel_style(PANEL, 24, 24, true))
	col.add_child(feed_panel)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	feed_panel.add_child(scroll)
	feed = VBoxContainer.new()
	feed.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	feed.add_theme_constant_override("separation", 14)
	scroll.add_child(feed)

	# --- Maç öncesi test ayarları (lig, taraftar barı) ---
	test_row = HBoxContainer.new()
	test_row.add_theme_constant_override("separation", 16)
	col.add_child(test_row)
	league_button = _button("", SOFT_BUTTON, 30, 84, TEXT)
	league_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	league_button.pressed.connect(_on_league_pressed)
	test_row.add_child(league_button)
	fan_button = _button("", SOFT_BUTTON, 30, 84, TEXT)
	fan_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fan_button.pressed.connect(_on_fan_pressed)
	test_row.add_child(fan_button)

	# --- Alt düğmeler ---
	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 16)
	col.add_child(bottom)
	action_button = _button("", ACCENT, 44, 116)
	action_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	action_button.pressed.connect(_on_action_pressed)
	bottom.add_child(action_button)
	speed_button = _button("", SOFT_BUTTON, 32, 116, TEXT)
	speed_button.custom_minimum_size.x = 170
	speed_button.pressed.connect(_on_speed_pressed)
	bottom.add_child(speed_button)

	# --- Maç sonu kartı ---
	card_overlay = ColorRect.new()
	card_overlay.color = Color(0, 0, 0, 0.45)
	card_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	card_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	card_overlay.visible = false
	ui.add_child(card_overlay)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	card_overlay.add_child(center)
	card_panel = PanelContainer.new()
	card_panel.custom_minimum_size = Vector2(580, 0)
	card_panel.add_theme_stylebox_override("panel", _panel_style(PANEL, 32, 44, true))
	center.add_child(card_panel)
	var card_col := VBoxContainer.new()
	card_col.add_theme_constant_override("separation", 22)
	card_panel.add_child(card_col)
	card_kicker = _label(32, MUTED, 0)
	card_kicker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	card_col.add_child(card_kicker)
	card_title = _label(58, TEXT, 0)
	card_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	card_col.add_child(card_title)
	card_text = _label(31, TEXT, 0)
	card_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	card_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	card_text.custom_minimum_size.x = 490
	card_col.add_child(card_text)
	card_button = _button("", ACCENT, 44, 108)
	card_button.pressed.connect(_on_card_pressed)
	card_col.add_child(card_button)

	_build_profile_ui()


func _build_profile_ui() -> void:
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 48)
	margin.add_theme_constant_override("margin_top", 120 + int(_safe_top_inset()))
	ui.add_child(margin)
	profile_root = margin
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 22)
	margin.add_child(col)
	var title := _label(52, TEXT, 0)
	title.text = "Oyuncunu oluştur"
	col.add_child(title)
	var sub := _label(29, MUTED, 0)
	sub.text = "Kariyerin bu isimle başlayacak. Forma adın sırtında ve maç akışında görünür (yalnızca İngilizce harf). Takıma yeni katılan bir genç olarak forma numaran kulüp tarafından verilir."
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sub.custom_minimum_size.x = 100
	col.add_child(sub)
	for pair: Array in [["Ad", "first"], ["Soyad", "last"], ["Forma adı", "shirt"]]:
		var l := _label(28, TEXT, 0)
		l.text = pair[0]
		col.add_child(l)
		var e := _line_edit(
			"Ör. Emre" if pair[1] == "first" else ("Ör. Yılmaz" if pair[1] == "last" else "Ör. YILMAZ (A–Z, boşsa soyadın)"),
			PlayerProfile.MAX_SHIRT if pair[1] == "shirt" else PlayerProfile.MAX_NAME)
		col.add_child(e)
		WebTextInput.attach(e, pair[0])
		match pair[1]:
			"first": first_edit = e
			"last": last_edit = e
			_:
				shirt_edit = e
				# Forma adı: yalnızca İngilizce büyük harf (Ş→S, Ğ→G...), yazarken çevrilir.
				e.text_changed.connect(func(t: String) -> void:
					var clean := PlayerProfile.to_kit_letters(t, false)
					if clean != t:
						var caret := e.caret_column
						e.text = clean
						e.caret_column = mini(caret, clean.length()))
	profile_error = _label(28, BAD, 0)
	col.add_child(profile_error)
	var save := _button("Kariyere başla", ACCENT, 44, 112)
	save.pressed.connect(_on_profile_save)
	col.add_child(save)
	profile_root.visible = false
