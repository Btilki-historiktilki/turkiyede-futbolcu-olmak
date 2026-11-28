class_name Career
extends RefCounted
## Kariyerin bütün durumu (statik, user://kariyer.json'a kaydedilir).
##
## Takvim hep bir sonraki maça doğru ilerler: kariyer ekranında sıradaki maç
## görünür, iki maç arasındaki işler (market, ileride antrenman/transfer/ilişki)
## orada yapılır. Maç oynanınca haftanın diğer maçları simüle edilir, tarih bir
## sonraki maça geçer, olaylar (baba konuşması, memurluk, sezon sonu) sıraya girer.
##
## Sezon takvimi (gerçek takvime yakın):
##   1 Temmuz: sezon öncesi, yaz transfer dönemi açık (1 Tem – 8 Eyl)
##   Ağustos ortası: ilk hafta (Zal Ligi eylül ortası), maçlar haftada bir
##   Aralık sonu – Ocak ortası: devre arası; kış transfer dönemi (5 Oca – 5 Şub)
##   Mayıs: sezon biter, kulüpler küme düşer / çıkar (ilk 2 çıkar, son 2 düşer)

const SAVE_PATH := "user://kariyer.json"
const START_YEAR := 2026

## Enerji: maç başına 33 düşer, içecek almazsan 3 maçta sıfırlanır (100 → 67 → 34 → 0).
## İki maçtan sonra (1/3 kalınca) içecek alınmazsa maça yedek başlanır.
const ENERGY_PER_MATCH := 33
const BENCH_ENERGY := 34
## Enerji içeceği fiyatı lige oranla (o ligin taban maç ücretinin ~%30'u).
const DRINK_PRICE := {1: 250, 2: 3500, 3: 7500, 4: 18000, 5: 45000}
const DRINK_ENERGY := 50
## Ligin taban maç ücreti (TL). Asıl ücret sözleşmede (data.wage): teklifte
## kulübün geçen sezonki sırası ve oyuncunun performansıyla hesaplanır.
const WAGE := {1: 750, 2: 15000, 3: 30000, 4: 75000, 5: 400000}
## Kulüpte kalınca (ya da kulüple birlikte lig atlanınca) ücret artar; küme düşünce azalır.
const STAY_RAISE := 1.15
const RELEGATION_CUT := 0.70
const PROMOTED_MIN := 0.60

## Hiper Lig'in 4 büyükleri: transfer dönemlerinde özellikle güçlenir.
const BIG_FOUR := ["Galataspor", "Fenerspor", "Beşiktepe", "Trabzon Fırtına"]
const BIG_FOUR_SOFT_CAP := 90
## Her ligde takım gücünün sınırları (küme düşen/çıkan takım bu aralığa çekilir).
const TIER_RANGE := {1: [20, 45], 2: [32, 56], 3: [40, 64], 4: [46, 72], 5: [55, 95]}

## İlişki eşikleri (üst ligler)
const TEAM_GOOD := 65        # takımla aktivite daveti gelir
const TEAM_BAD := 30         # takımla kavga çıkar (enerji düşer)
const TEAM_MORE_BALL := 70   # maçta daha çok pozisyon
const TEAM_LESS_BALL := 40   # maçta daha az pas, daha az pozisyon
const COACH_GOOD := 65       # duran toplar oyuncuda
const COACH_BAD := 30        # kadroya alınmaz
const ACTIVITY_DELTA := 4    # aktiviteyi kabul / ret
const FIGHT_ENERGY := 20
const START_MONEY := 2000
## Sınavdan kaçış (ek iş): 2 maç süre, iki maçta da puan bu değerin üstünde olmalı.
const PROBATION_MATCHES := 2
const PROBATION_RATING := 6.0

## Performans: maç puanı bunun altındaysa kötü sayılır; bunun üstündeyse iyi.
const BAD_RATING := 6.0
const GOOD_RATING := 7.0
## Baba her 3 maçta bir konuşur; Zal Ligi'nde art arda 5 kötü maçta memurluk ister.
const FATHER_EVERY := 3
const BAD_STREAK_EXAM := 5
## Sezon sonu teklif şartı: sezon ortalaması ve (Zal Ligi'nde) babayla ilişki.
const OFFER_AVG := 7.0
const OFFER_FATHER := 60
const OFFER_MIN_MATCHES := 6

static var data := {}
## Maça giderken (kariyer → maç ekranı) verilen bilgiler.
static var pending := {}
## Ekstra antrenmana giderken (kariyer → antrenman sahnesi): {"attr": ...}
static var training := {}


# ================================================================== Kayıt

static func exists() -> bool:
	if not data.is_empty():
		return true
	return load_career()


static func load_career() -> bool:
	if not FileAccess.file_exists(SAVE_PATH):
		return false
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if parsed is Dictionary:
		data = parsed
		# JSON sayıları ondalıklı okur: tam sayı alanları düzelt.
		for k: String in ["season", "tier", "energy", "money", "father", "team", "fans", "coach", "wage", "rel_gap",
				"season_goals", "season_assists", "bad_streak", "since_father", "total_matches", "round", "date"]:
			if data.has(k):
				data[k] = int(data[k])
		data.round_dates = (data.round_dates as Array).map(func(v: Variant) -> int: return int(v))
		Life.ensure()
		Story.ensure()
		return true
	return false


static func save() -> void:
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify(data))


static func erase() -> void:
	data = {}
	pending = {}
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))


# ================================================================== Yeni kariyer

static func new_career() -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var leagues := {}
	for tier in LeagueData.TEAMS:
		leagues[str(tier)] = LeagueData.TEAMS[tier].duplicate(true)
	leagues["1"] = LeagueData.make_zal_teams(rng)
	var zal: Array = leagues["1"]
	var club: String = zal[rng.randi() % zal.size()][0]
	data = {
		"season": START_YEAR,
		"tier": 1,
		"club": club,
		"leagues": leagues,
		"energy": 100,
		"money": START_MONEY,
		"father": 50,
		"team": 50,
		"fans": 50,
		"coach": 50,
		"ratings": [],            # bu sezonun maç puanları
		"season_goals": 0,
		"season_assists": 0,
		"bad_streak": 0,
		"bench_log": [],          # maçlara yedek mi başladık (baba konuşmasında)
		"since_father": 0,
		"events": [],             # kariyer ekranında sırayla gösterilecek olaylar
		"log": [],                # son haberler
		"reached_top": false,
		"total_matches": 0,
		"wage": WAGE[1],
		"social": [],             # sosyal medya gönderileri (en yeni başta)
		"rel_gap": 0,             # son ilişki olayından beri maç
	}
	Life.ensure()
	Story.new_career()
	_start_season()
	_push_event({"type": "intro"})
	save()


## Sezon başı: fikstür, puan tablosu, tarih (1 Temmuz).
static func _start_season() -> void:
	var tier: int = data.tier
	var teams := team_names(tier)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%s-%d" % [data.club, data.season])
	data["fixtures"] = _round_robin(teams, rng)
	data["round"] = 0
	var table := {}
	for t: String in teams:
		table[t] = {"p": 0, "w": 0, "d": 0, "l": 0, "gf": 0, "ga": 0, "pts": 0}
	data["table"] = table
	data["date"] = _day(data.season, 7, 1)
	data["round_dates"] = _round_dates(tier, data.season, (data.fixtures as Array).size())
	data["ratings"] = []
	data["bench_log"] = []
	data["season_goals"] = 0
	data["season_assists"] = 0
	data["season_over"] = false
	data["race_pressed"] = []
	Story.new_season_scorers()


## Çift devreli fikstür (daire yöntemi). Döner: hafta → [[ev, deplasman], ...]
static func _round_robin(teams: Array, rng: RandomNumberGenerator) -> Array:
	var list := teams.duplicate()
	for i in list.size():
		var j := rng.randi_range(i, list.size() - 1)
		var t: Variant = list[i]
		list[i] = list[j]
		list[j] = t
	if list.size() % 2 == 1:
		list.append("")
	var n := list.size()
	var first := []
	for r in n - 1:
		var games := []
		for i in n / 2:
			var a: String = list[i]
			var b: String = list[n - 1 - i]
			if a == "" or b == "":
				continue
			games.append([a, b] if (r + i) % 2 == 0 else [b, a])
		first.append(games)
		# İlki sabit, diğerleri döner.
		var last: Variant = list.pop_back()
		list.insert(1, last)
	var rounds := first.duplicate(true)
	for games: Array in first:
		var back := []
		for g: Array in games:
			back.append([g[1], g[0]])
		rounds.append(back)
	return rounds


## Haftaların tarihleri: ilk hafta ağustos ortası (Zal eylül ortası), haftada bir,
## devre arasında 4 hafta boşluk.
static func _round_dates(tier: int, year: int, count: int) -> Array:
	var first := _day(year, 9, 14) if tier == 1 else _day(year, 8, 16)
	first = _next_weekday(first, 0)   # pazar
	var out := []
	var d := first
	for r in count:
		out.append(d)
		d += 7
		if r == count / 2 - 1:
			d += 28
	return out


# ================================================================== Sorgular

static func team_names(tier: int) -> Array:
	var out := []
	for t: Array in data.leagues[str(tier)]:
		out.append(t[0])
	return out


## Takımın kaydı: [ad, birincil, ikincil, güç]; yoksa boş.
static func team_info(name: String) -> Array:
	if data.is_empty():
		return []
	for tier: String in data.leagues:
		for t: Array in data.leagues[tier]:
			if t[0] == name:
				return t
	return []


static func strength(name: String) -> float:
	var t := team_info(name)
	return float(t[3]) if not t.is_empty() else 40.0


static func next_fixture() -> Array:
	if data.season_over:
		return []
	var r: int = data.round
	if r >= (data.fixtures as Array).size():
		return []
	for g: Array in data.fixtures[r]:
		if g[0] == data.club or g[1] == data.club:
			return g
	return []


static func next_match_date() -> int:
	return int(data.round_dates[data.round]) if data.round < (data.round_dates as Array).size() else int(data.date)


static func rounds_total() -> int:
	return (data.fixtures as Array).size()


## Puan durumu: [[ad, satır], ...] sıralı.
static func standings() -> Array:
	var rows := []
	for t: String in data.table:
		rows.append([t, data.table[t]])
	rows.sort_custom(func(a: Array, b: Array) -> bool:
		var x: Dictionary = a[1]
		var y: Dictionary = b[1]
		if x.pts != y.pts:
			return x.pts > y.pts
		var gx: int = int(x.gf) - int(x.ga)
		var gy: int = int(y.gf) - int(y.ga)
		if gx != gy:
			return gx > gy
		return x.gf > y.gf)
	return rows


static func position_of(club: String) -> int:
	var rows := standings()
	for i in rows.size():
		if rows[i][0] == club:
			return i + 1
	return 0


static func season_avg() -> float:
	var r: Array = data.ratings
	if r.is_empty():
		return 0.0
	var s := 0.0
	for v: float in r:
		s += v
	return s / r.size()


## Yaz (1 Tem – 8 Eyl) ya da kış (5 Oca – 5 Şub) transfer dönemi açık mı?
static func transfer_window_open(day: int) -> bool:
	var dt := _dict(day)
	var m: int = dt.month
	var d: int = dt.day
	if m == 7 or m == 8 or (m == 9 and d <= 8):
		return true
	if (m == 1 and d >= 5) or (m == 2 and d <= 5):
		return true
	return false


# ================================================================== Market

static func drink_price() -> int:
	return Life.recovery_price()


static func buy_drink() -> bool:
	if int(data.money) < drink_price() or int(data.energy) >= 100:
		return false
	data.money = int(data.money) - drink_price()
	data.energy = mini(100, int(data.energy) + DRINK_ENERGY)
	save()
	return true


# ================================================================== Maç

## Kariyer ekranından maça giderken.
static func prepare_match() -> Dictionary:
	var g := next_fixture()
	var home: bool = g[0] == data.club
	pending = {
		"club": data.club,
		"opponent": g[1] if home else g[0],
		"home": home,
		"tier": int(data.tier),
		"energy": int(data.energy),
		"bench": is_bench(),
		"bench_reason": bench_reason(),
		"form_avg": form_avg(),
		"week": int(data.round) + 1,
		"league": LeagueData.league_name(data.tier),
		"fan_support": clampf(0.35 + float(data.fans) / 100.0 * 0.6, 0.2, 0.95) if home else 0.25,
		# Üst liglerde ilişkilerin maça etkisi
		"team_level": team_level(),
		"attrs": (data.attrs as Dictionary).duplicate(),
		"morale": Life.morale_mod() + float(data.get("rival_boost", 0.0)),
		"set_pieces": int(data.tier) >= 2 and int(data.coach) >= COACH_GOOD,
	}
	data.rival_boost = 0.0
	return pending


## Takım arkadaşlarıyla ilişkinin maça etkisi: "high" daha çok pozisyon, "low" daha az pas.
static func team_level() -> String:
	if int(data.tier) < 2:
		return ""
	if int(data.team) >= TEAM_MORE_BALL:
		return "high"
	if int(data.team) <= TEAM_LESS_BALL:
		return "low"
	return ""


## Enerji 1/3'e indiyse (içecek alınmadı) ya da form düşükse maça yedek başlanır.
static func is_bench() -> bool:
	return low_energy() or form_bench()


static func low_energy() -> bool:
	return int(data.energy) <= BENCH_ENERGY


## Form: son 3 maçın ortalaması 7,0'ın altındaysa hoca yedek başlatır.
## Sezonun ilk 3 maçında ve hocanın garanti verdiği maçlarda form bakılmaz.
## Yedekten girip 7,0 ve üstü oynadıysan bir sonraki maç yeniden ilk on birdesin.
const FORM_GAMES := 3
const FORM_START := 7.0


static func form_avg() -> float:
	var r: Array = data.get("ratings", [])
	if r.size() < FORM_GAMES:
		return -1.0
	return _last_avg(FORM_GAMES)


static func form_bench() -> bool:
	if int(data.get("xi_guarantee", 0)) > 0:
		return false
	var r: Array = data.get("ratings", [])
	if r.size() < FORM_GAMES:
		return false
	var bl: Array = data.get("bench_log", [])
	if not bl.is_empty() and bool(bl[bl.size() - 1]) and float(r[r.size() - 1]) >= FORM_START:
		return false
	return _last_avg(FORM_GAMES) < FORM_START


## "energy" / "form" / "" (ilk on birde).
static func bench_reason() -> String:
	if low_energy():
		return "energy"
	if form_bench():
		return "form"
	return ""


## Maç bitti. ours/theirs: bizim ve rakibin golü; passes: [isabetli, toplam].
static func finish_match(ours: int, theirs: int, rating: float, goals: int, assists: int,
		passes := [0, 0], bench := false) -> void:
	var g := next_fixture()
	var home: bool = g[0] == data.club
	var opp: String = g[1] if home else g[0]
	_play_round(ours, theirs)
	(data.ratings as Array).append(snappedf(rating, 0.1))
	data.season_goals = int(data.season_goals) + goals
	data.season_assists = int(data.season_assists) + assists
	data.total_matches = int(data.total_matches) + 1
	var start_energy := int(data.energy)
	var e := int(data.energy) - Life.energy_per_match()
	data.energy = e if e >= 5 else 0
	if not data.has("bench_log"):
		data.bench_log = []
	(data.bench_log as Array).append(bench)
	if int(data.get("xi_guarantee", 0)) > 0:
		data.xi_guarantee = int(data.xi_guarantee) - 1
	data.money = int(data.money) + int(data.get("wage", WAGE[int(data.tier)]))
	var res := "G" if ours > theirs else ("B" if ours == theirs else "M")
	_log("%d. hafta: %s %d - %d %s · puanın %.1f" % [int(data.round) + 1, data.club, ours, theirs, opp, rating])
	_social_after_match(ours, theirs, opp, rating, goals, assists, false)
	# İlişkiler
	if int(data.tier) == 1:
		data.bad_streak = int(data.bad_streak) + 1 if rating < BAD_RATING else 0
		data.since_father = int(data.since_father) + 1
		if int(data.probation) > 0:
			# Sınavdan kaçış süresi: iki maçta da 6'nın üstü şart.
			if rating < PROBATION_RATING:
				data.probation = 0
				data.bad_streak = 0
				_push_event({"type": "exam_forced"})
			else:
				data.probation = int(data.probation) - 1
				if int(data.probation) == 0:
					data.bad_streak = 0
					_push_event({"type": "probation_ok"})
		elif int(data.bad_streak) >= BAD_STREAK_EXAM:
			_push_event({"type": "exam"})
		elif int(data.since_father) >= FATHER_EVERY:
			data.since_father = 0
			_push_event({"type": "father", "avg": _last_avg(FATHER_EVERY), "bench": _last_bench(FATHER_EVERY)})
	else:
		data.team = clampi(int(data.team) + team_delta(assists, int(passes[0]), int(passes[1])), 0, 100)
		data.coach = clampi(int(data.coach) + coach_delta(rating), 0, 100)
		data.fans = clampi(int(data.fans) + fans_delta(res, rating), 0, 100)
		_relationship_events()
	Life.after_match(true, start_energy)
	Story.check_promise(ours > theirs)
	Story.after_match()
	StoryEvents.after_match(rating)
	_advance_calendar()


## Haftanın bütün maçları: bizimki verilen skorla (ours/theirs < 0 ise simüle), diğerleri zarla.
static func _play_round(ours: int, theirs: int) -> Array:
	var g := next_fixture()
	var home: bool = g[0] == data.club
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var our_result := [ours, theirs]
	for game: Array in data.fixtures[data.round]:
		var hg := 0
		var ag := 0
		if game == g and ours >= 0:
			hg = ours if home else theirs
			ag = theirs if home else ours
		else:
			var r := _simulate(game[0], game[1], rng)
			hg = r[0]
			ag = r[1]
			if game == g:
				our_result = [hg, ag] if home else [ag, hg]
		_record(game[0], game[1], hg, ag)
	return our_result


## Tarih bir sonraki maça; devre arasından sonra kış transferi, son haftadan sonra sezon sonu.
static func _advance_calendar() -> void:
	Story.play_round_stats()
	data.date = int(data.round_dates[data.round]) + 1
	data.round = int(data.round) + 1
	if int(data.round) < rounds_total():
		Story.race_press()
	if int(data.round) == rounds_total() / 2:
		_transfer_window(false)
	if int(data.round) >= rounds_total():
		_end_season()
	save()


# ================================================================== Kadroda yok (hoca)

## Üst liglerde hocayla ilişki 30'un altındaysa oyuncu kadroya alınmaz.
static func coach_drops() -> bool:
	return int(data.tier) >= 2 and int(data.coach) < COACH_BAD and not next_fixture().is_empty()


## Sakatken haftayı geçir: maç sensiz oynanır, hoca/taraftar değişmez.
static func injured_week() -> Array:
	var g := next_fixture()
	var home: bool = g[0] == data.club
	var opp: String = g[1] if home else g[0]
	var r := _play_round(-1, -1)
	data.money = int(data.money) + int(data.get("wage", WAGE[int(data.tier)]))
	data.energy = mini(100, int(data.energy) + ENERGY_PER_MATCH)
	_log("%d. hafta: sakattın. %s %d - %d %s" % [int(data.round) + 1, data.club, int(r[0]), int(r[1]), opp])
	_social_after_match(int(r[0]), int(r[1]), opp, 0.0, 0, 0, true)
	Life.after_match(false, int(data.energy))
	_advance_calendar()
	return [int(r[0]), int(r[1]), opp]


## Kadroya alınmadığın hafta: maç sensiz simüle edilir. work: sessizce çalışırsan
## hoca biraz yumuşar; basına konuşursan hoca kızar ama taraftar arkanda durur.
static func skip_match(work: bool) -> Array:
	var g := next_fixture()
	var home: bool = g[0] == data.club
	var opp: String = g[1] if home else g[0]
	var r := _play_round(-1, -1)
	var ours: int = r[0]
	var theirs: int = r[1]
	data.money = int(data.money) + int(data.get("wage", WAGE[int(data.tier)]))
	data.energy = mini(100, int(data.energy) + ENERGY_PER_MATCH)   # oynamadı, dinlendi
	Life.after_match(false, int(data.energy))
	if work:
		data.coach = clampi(int(data.coach) + 8, 0, 100)
	else:
		data.coach = clampi(int(data.coach) - 5, 0, 100)
		data.fans = clampi(int(data.fans) + 3, 0, 100)
	_log("%d. hafta: kadroda yoktun. %s %d - %d %s" % [int(data.round) + 1, data.club, ours, theirs, opp])
	_social_after_match(ours, theirs, opp, 0.0, 0, 0, true)
	_advance_calendar()
	return [ours, theirs, opp]


# ================================================================== İlişki olayları

const ACTIVITIES := ["akşam yemeği", "halı saha maçı", "bowling gecesi", "kahvaltı", "PlayStation turnuvası", "doğum günü partisi"]


static func _relationship_events() -> void:
	data.rel_gap = int(data.get("rel_gap", 0)) + 1
	if int(data.rel_gap) < 2:
		return
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	if int(data.team) >= TEAM_GOOD and rng.randf() < 0.45:
		data.rel_gap = 0
		_push_event({"type": "team_activity", "what": ACTIVITIES[rng.randi() % ACTIVITIES.size()]})
	elif int(data.team) < TEAM_BAD and rng.randf() < 0.6:
		data.rel_gap = 0
		_push_event({"type": "team_fight"})


## Takım aktivitesine katıl / reddet: ilişki aynı oranda artar ya da düşer.
static func answer_activity(accept: bool) -> void:
	data.team = clampi(int(data.team) + (ACTIVITY_DELTA if accept else -ACTIVITY_DELTA), 0, 100)
	save()


## Takımla kavga: enerji düşer.
static func apply_fight() -> void:
	data.energy = maxi(0, int(data.energy) - FIGHT_ENERGY)
	data.team = clampi(int(data.team) - 2, 0, 100)
	save()


# ================================================================== Sosyal medya

const FAN_HANDLES := ["tribun", "ezeli", "efsane", "kalbim", "sadik", "ultras", "gecekusu", "kaptan", "deplasmanci", "kral", "maraton", "kale_arkasi"]
const FANS_GOOD := [
	"{p} bugün sahada şov yaptı! Bu çocuk büyük oyuncu olacak 🔥",
	"{p} gibi bir oyuncu her takıma lazım. Formasını aldım bile.",
	"Bu sezonun yıldızı belli: {p}! {club} seninle gurur duyuyor.",
	"{p} topu alınca stat ayağa kalkıyor. Helal olsun!",
	"Kim ne derse desin, {p} bu takımın kalbi.",
]
const FANS_MID := [
	"{p} fena değil ama daha fazlasını görmek istiyoruz.",
	"Bugün {club} adına idare eder bir maç. {p} biraz kayboldu.",
	"{p} potansiyel var, istikrar lazım.",
	"Maç sonucu tamam ama oyun beni sarmadı. {p} toparlanmalı.",
]
const FANS_BAD := [
	"{p} bu formayı hak etmiyor. Kulübeye!",
	"{p} topu her aldığında kalbim sıkışıyor... yeter artık.",
	"Yönetim {p} için para mı verdi? İnanamıyorum.",
	"{club} böyle oyuncuyla bir yere varamaz. {p} kendine gel!",
	"{p} sahada yürüyor resmen. Bu ne isteksizlik?",
]
const FANS_BENCH := [
	"Hoca neden {p}'yu kadroya almıyor? Açıklama istiyoruz!",
	"{p} yine yok... Soyunma odasında neler oluyor?",
]


static func social() -> Array:
	return data.get("social", [])


static func _post(author: String, text: String, kind: String, likes: int) -> void:
	if not data.has("social"):
		data.social = []
	var arr: Array = data.social
	arr.push_front({"author": author, "text": text, "kind": kind, "likes": likes, "date": int(data.date)})
	if arr.size() > 40:
		arr.resize(40)


static func _fan_handle(rng: RandomNumberGenerator) -> String:
	var root: String = String(data.club).split(" ")[0].to_lower()
	root = PlayerProfile.to_kit_letters(root).to_lower().replace(" ", "")
	return "@%s_%s%d" % [root, FAN_HANDLES[rng.randi() % FAN_HANDLES.size()], rng.randi_range(1, 99)]


## Maçtan sonra: resmi sonuç gönderisi, haftanın diğer sonuçları ve taraftar yorumları.
## Taraftar yorumu taraftarla ilişkiye göre (üst lig) ya da maç puanına göre (Zal Ligi).
static func _social_after_match(ours: int, theirs: int, opp: String, rating: float, goals: int, assists: int, absent: bool) -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var league := LeagueData.league_name(int(data.tier))
	var slug: String = {1: "@zalligi", 2: "@3lig_resmi", 3: "@2lig_resmi", 4: "@1lig_resmi", 5: "@hiperlig"}.get(int(data.tier), "@lig")
	var week := int(data.round) + 1
	var res_text := "MAÇ SONUCU · %s %d - %d %s" % [data.club, ours, theirs, opp]
	if not absent:
		var parts := []
		if goals > 0:
			parts.append("%d gol" % goals)
		if assists > 0:
			parts.append("%d asist" % assists)
		parts.append("puan %.1f" % rating)
		res_text += "\nOyuncumuz %s: %s" % [PlayerProfile.shirt_name, ", ".join(parts)]
	_post("@" + PlayerProfile.to_kit_letters(String(data.club)).to_lower().replace(" ", ""), res_text, "result", rng.randi_range(200, 4000))
	if (data.fixtures[data.round] as Array).size() > 1:
		var txt := "%s %d. hafta sonuçları tamamlandı. Puan durumunda %s %d. sırada." % [league, week, data.club, position_of(data.club)]
		_post(slug, txt, "league", rng.randi_range(500, 9000))
	# Taraftar
	var mood := 0   # 1 iyi, 0 orta, -1 kötü
	if int(data.tier) >= 2:
		mood = 1 if int(data.fans) >= 60 else (-1 if int(data.fans) <= 35 else 0)
	else:
		mood = 1 if rating >= GOOD_RATING else (-1 if rating < BAD_RATING else 0)
	var pool: Array = FANS_BENCH if absent else (FANS_GOOD if mood > 0 else (FANS_BAD if mood < 0 else FANS_MID))
	var n := rng.randi_range(2, 3)
	var used := []
	for i in n:
		var t: String = pool[rng.randi() % pool.size()]
		if used.has(t) and pool.size() > used.size():
			continue
		used.append(t)
		var kind := "fan_good" if mood > 0 and not absent else ("fan_bad" if mood < 0 and not absent else "fan")
		_post(_fan_handle(rng), t.format({"p": PlayerProfile.shirt_name, "club": data.club}), kind, rng.randi_range(3, 900))


# ================================================================== Transfer dönemi

## Yaz ya da kış transfer dönemi: takımların gücü zarla değişir. Hiper Lig'in
## 4 büyükleri özellikle güçlenir. Güçler ligin aralığında kalır.
static func _transfer_window(summer: bool) -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var news := []
	for t: String in data.leagues:
		var tier := int(t)
		var lo: int = TIER_RANGE[tier][0]
		var hi: int = TIER_RANGE[tier][1]
		for rec: Array in data.leagues[t]:
			var d := rng.randi_range(-3, 3) if summer else rng.randi_range(-2, 2)
			if tier == LeagueData.TOP_TIER and BIG_FOUR.has(rec[0]):
				# 4 büyükler hep güçlenmeye yatkın; zirvedeyken (90+) yine de zar atar.
				if int(rec[3]) < BIG_FOUR_SOFT_CAP:
					d = rng.randi_range(0, 3) if summer else rng.randi_range(0, 1)
				else:
					d = rng.randi_range(-2, 2) if summer else rng.randi_range(-1, 1)
			var before := int(rec[3])
			rec[3] = clampi(before + d, lo, hi)
			if tier == LeagueData.TOP_TIER and BIG_FOUR.has(rec[0]) and d >= 2:
				news.append("%s transferde yıldız bir isimle anlaştı! Kadro güçlendi." % rec[0])
			elif tier == int(data.tier) and absi(d) >= 3:
				news.append("%s %s." % [rec[0], "transferde iddialı takviyeler yaptı" if d > 0 else "önemli oyuncularını kaybetti"])
	news.shuffle()
	for line: String in news.slice(0, 4):
		_post("@transfer_masasi", line, "transfer", rng.randi_range(1000, 20000))
	_log("%s transfer dönemi kapandı." % ("Yaz" if summer else "Kış"))


## Teklif ücreti: ligin taban ücreti × kulübün geçen sezonki sırası × oyuncunun performansı.
static func offer_wage(tier: int, pos: int, teams: int, avg: float) -> int:
	var pos_f := 1.3 - 0.5 * float(pos - 1) / maxf(1.0, teams - 1)
	var perf_f := clampf(1.0 + (avg - 7.0) * 0.3, 0.8, 1.5)
	var w := float(WAGE[tier]) * pos_f * perf_f * randf_range(0.95, 1.05)
	return _round_money(w)


static func _round_money(w: float) -> int:
	var step := 50 if w < 5000 else (500 if w < 50000 else 1000)
	return int(round(w / step) * step)


## Takım arkadaşları: asist ve paslara göre (isabetli pas +1, kaçan pas -2, asist +4).
static func team_delta(assists: int, passes_ok: int, passes_total: int) -> int:
	return clampi(assists * 4 + passes_ok - (passes_total - passes_ok) * 2, -10, 12)


## Teknik direktör: maç puanı 7,5 üstü artar, 6,5–7,5 arası değişmez, 6,5 altı düşer.
static func coach_delta(rating: float) -> int:
	if rating >= 7.5:
		return roundi(3.0 + (rating - 7.5) * 4.0)
	if rating < 6.5:
		return -roundi(3.0 + (6.5 - rating) * 4.0)
	return 0


## Taraftar: maç sonucuna bakar. Galibiyet artırır (yüksek performansla biraz
## daha), beraberlik değiştirmez, mağlubiyet düşürür.
static func fans_delta(res: String, rating: float) -> int:
	match res:
		"G":
			return 4 + (4 if rating >= 8.5 else (2 if rating >= 7.5 else 0))
		"M":
			return -3
	return 0


static func _last_bench(n: int) -> int:
	var b: Array = data.get("bench_log", [])
	var c := 0
	for i in range(maxi(0, b.size() - n), b.size()):
		if b[i]:
			c += 1
	return c


static func _last_avg(n: int) -> float:
	var r: Array = data.ratings
	var s := 0.0
	var c := 0
	for i in range(maxi(0, r.size() - n), r.size()):
		s += float(r[i])
		c += 1
	return s / maxf(1.0, c)


static func _simulate(home: String, away: String, rng: RandomNumberGenerator) -> Array:
	var sh := strength(home)
	var sa := strength(away)
	var lh := 1.35 * exp((sh - sa) / 35.0)
	var la := 1.05 * exp((sa - sh) / 35.0)
	return [_poisson(lh, rng), _poisson(la, rng)]


static func _poisson(l: float, rng: RandomNumberGenerator) -> int:
	var L := exp(-l)
	var k := 0
	var p := 1.0
	while true:
		p *= rng.randf()
		if p <= L:
			break
		k += 1
	return mini(k, 7)


static func _record(home: String, away: String, hg: int, ag: int) -> void:
	var t: Dictionary = data.table
	for pair: Array in [[home, hg, ag], [away, ag, hg]]:
		var row: Dictionary = t[pair[0]]
		row.p = int(row.p) + 1
		row.gf = int(row.gf) + int(pair[1])
		row.ga = int(row.ga) + int(pair[2])
		if pair[1] > pair[2]:
			row.w = int(row.w) + 1
			row.pts = int(row.pts) + 3
		elif pair[1] == pair[2]:
			row.d = int(row.d) + 1
			row.pts = int(row.pts) + 1
		else:
			row.l = int(row.l) + 1


# ================================================================== Sezon sonu

static func _end_season() -> void:
	data.season_over = true
	data.date = _day(int(data.season) + 1, 6, 1)
	var tier: int = data.tier
	var pos := position_of(data.club)
	var n := (data.table as Dictionary).size()
	var avg := season_avg()
	var ev := {"type": "season_end", "pos": pos, "teams": n, "avg": avg,
		"goals": int(data.season_goals), "assists": int(data.season_assists), "tier": tier}
	# Krallık ve Behlül'ün sezonu
	var gl := Story.leaders("goals")
	var al := Story.leaders("assists")
	ev["top_scorer"] = [gl[0][0], gl[0][1], gl[0][2], gl[0][3]]
	ev["top_assist"] = [al[0][0], al[0][1], al[0][2], al[0][3]]
	ev["rival"] = [Story.rival_club(), int(data.rival.tier), int(data.rival.goals), int(data.rival.assists), Story.rival_avg()]
	for award: Array in [[gl, "Gol kralı"], [al, "Asist kralı"]]:
		var top: Array = award[0][0]
		if top[3] == "me":
			data.fans = clampi(int(data.fans) + 6, 0, 100)
			data.father = clampi(int(data.father) + 6, 0, 100)
			_post("@" + PlayerProfile.to_kit_letters(LeagueData.league_name(tier)).to_lower().replace(" ", "").replace(".", "") + "_odul", "%s %s sezonunun %s: %s (%d)!" % [LeagueData.league_name(tier), data.season, String(award[1]).to_lower(), PlayerProfile.full_name(), int(top[2])], "fan_good", randi_range(5000, 50000))
	var champion := pos == 1
	# Kulüp küme düşer / çıkar
	if pos <= 2 and tier < LeagueData.TOP_TIER:
		ev["club_moves"] = "up"
	elif pos > n - 2 and tier > 1:
		ev["club_moves"] = "down"
	# Bütün liglerin son sırası (bizim lig gerçek tablo, diğerleri güç + zar):
	# teklif ücreti ve küme düşme/çıkma buna göre.
	_final_orders()
	var cur := int(data.get("wage", WAGE[tier]))
	var stay_w := cur * (RELEGATION_CUT if ev.get("club_moves", "") == "down" else STAY_RAISE)
	if ev.get("club_moves", "") == "up":
		stay_w = maxf(stay_w, WAGE[tier + 1] * PROMOTED_MIN)
	var stay := _round_money(stay_w)
	ev["stay_wage"] = stay
	_push_event(ev)
	if champion:
		_push_event({"type": "press_champion", "tier": tier})
	# Teklifler: bir üst ligden
	var played := (data.ratings as Array).size()
	var ok := avg >= OFFER_AVG and played >= OFFER_MIN_MATCHES and tier < LeagueData.TOP_TIER
	if tier == 1:
		ok = ok and int(data.father) >= OFFER_FATHER
	if ok:
		var up := tier + 1
		if ev.get("club_moves", "") == "up":
			up = mini(tier + 2, LeagueData.TOP_TIER)
		var cands := team_names(up)
		cands.shuffle()
		var count := 1 + (1 if avg >= 7.5 else 0) + (1 if avg >= 8.0 else 0) + (1 if data.get("agent", false) else 0)
		var order: Array = data.final_orders[str(up)]
		var offers := []
		var bonus := Life.AGENT_WAGE_BONUS if data.get("agent", false) else 1.0
		for c: String in cands.slice(0, mini(count, 4)):
			offers.append([c, _round_money(offer_wage(up, order.find(c) + 1, order.size(), avg) * bonus), order.find(c) + 1])
		_push_event({"type": "offers", "tier": up, "offers": offers, "stay_wage": stay})


static func _final_orders() -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var final := {}
	for tier in range(1, LeagueData.TOP_TIER + 1):
		if tier == int(data.tier):
			final[str(tier)] = standings().map(func(row: Array) -> String: return row[0])
		else:
			var scored := []
			for nm: String in team_names(tier):
				scored.append([nm, strength(nm) + rng.randf_range(-12.0, 12.0)])
			scored.sort_custom(func(a: Array, b: Array) -> bool: return a[1] > b[1])
			final[str(tier)] = scored.map(func(x: Array) -> String: return x[0])
	data.final_orders = final


## Küme düşme / çıkma: her lig sınırında ilk 2 çıkar, son 2 düşer. Kendi ligimiz
## gerçek puan tablosundan, diğer ligler güce göre zarla belirlenir.
static func _apply_promotions() -> void:
	if not data.has("final_orders"):
		_final_orders()
	var final: Dictionary = data.final_orders
	var moves := []   # [ad, eski kademe, yeni kademe]
	for tier in range(1, LeagueData.TOP_TIER):
		var low: Array = final[str(tier)]
		var high: Array = final[str(tier + 1)]
		for nm: String in low.slice(0, 2):
			moves.append([nm, tier, tier + 1])
		for nm: String in high.slice(high.size() - 2, high.size()):
			moves.append([nm, tier + 1, tier])
	for mv: Array in moves:
		var from: Array = data.leagues[str(mv[1])]
		for i in from.size():
			if from[i][0] == mv[0]:
				var rec: Array = from[i]
				from.remove_at(i)
				(data.leagues[str(mv[2])] as Array).append(rec)
				# Güç yeni ligin aralığına çekilir.
				var rng_t: Array = TIER_RANGE[int(mv[2])]
				rec[3] = clampi(int(rec[3]), int(rng_t[0]) + 2, int(rng_t[1]) - 2)
				if mv[0] == data.club:
					data.tier = mv[2]
				break
	data.erase("final_orders")


## Sezon sonu ekranlarından sonra: yeni sezona geç (transfer yapıldıysa yeni kulüple).
static func start_next_season(new_club := "", new_tier := 0, new_wage := 0) -> void:
	var old_tier := int(data.tier)
	_apply_promotions()
	_transfer_window(true)
	var rv := Story.rival_transfer()
	if rv != "":
		_log(rv)
	if new_club == "":
		# Kulüpte kalındı: +%15 (kulüp lig atladıysa da), küme düşüldüyse -%30.
		var cur := int(data.get("wage", WAGE[old_tier]))
		var w := cur * (RELEGATION_CUT if int(data.tier) < old_tier else STAY_RAISE)
		if int(data.tier) > old_tier:
			# Kulüple lig atlandı: yeni ligin taban ücretinin en az %60'ı.
			w = maxf(w, WAGE[int(data.tier)] * PROMOTED_MIN)
		data.wage = _round_money(w)
		_log("Yeni sezon ücretin: %s TL / maç." % money_text(int(data.wage)))
	if new_club != "":
		data.wage = new_wage if new_wage > 0 else WAGE[new_tier]
		data.club = new_club
		data.tier = new_tier
		# Teklif yapan kulüp de o ligde olmalı (küme düşüp çıkmış olabilir).
		_move_team(new_club, new_tier)
		data.coach = 50
		data.fans = 40
		data.team = 50
		_log("%s ile anlaştın. Yeni lig: %s." % [new_club, LeagueData.league_name(new_tier)])
	data.season = int(data.season) + 1
	data.energy = 100          # yaz arası: dinlenmiş başlanır
	data.actions_left = Life.ACTIONS_PER_WEEK
	Life.season_start()
	data.probation = 0
	if int(data.tier) > 1:
		data.side_job = false
	data.bad_streak = 0
	data.since_father = 0
	_start_season()
	if int(data.tier) == LeagueData.TOP_TIER and not data.reached_top:
		data.reached_top = true
		_push_event({"type": "top"})
	save()


static func money_text(v: int) -> String:
	var s := str(absi(v))
	var out := ""
	while s.length() > 3:
		out = "." + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if v < 0 else "") + s + out


static func _move_team(name: String, tier: int) -> void:
	for t: String in data.leagues:
		var arr: Array = data.leagues[t]
		for i in arr.size():
			if arr[i][0] == name:
				if int(t) == tier:
					return
				var rec: Array = arr[i]
				arr.remove_at(i)
				(data.leagues[str(tier)] as Array).append(rec)
				# Lig 18 kalsın: o ligin en zayıfı yer değiştirir.
				var dest: Array = data.leagues[str(tier)]
				var weakest := 0
				for k in dest.size():
					if dest[k][0] != name and float(dest[k][3]) < float(dest[weakest][3]):
						weakest = k
				var w: Array = dest[weakest]
				dest.remove_at(weakest)
				(data.leagues[t] as Array).append(w)
				return


# ================================================================== Olaylar

static func _push_event(ev: Dictionary) -> void:
	(data.events as Array).append(ev)


static func pop_event() -> Dictionary:
	var e: Array = data.events
	if e.is_empty():
		return {}
	var ev: Dictionary = e.pop_front()
	save()
	return ev


static func _log(text: String) -> void:
	var l: Array = data.log
	l.push_front(text)
	if l.size() > 12:
		l.resize(12)


static func log_line(text: String) -> void:
	_log(text)
	save()


static func change_father(delta: int) -> void:
	data.father = clampi(int(data.father) + delta, 0, 100)
	save()


# ================================================================== Test kısayolları
# Yalnız geliştirme sürümünde (kariyer ekranındaki Test menüsü): sezon oynamadan
# transfer ekranını, üst lig barlarını, baba/memurluk olaylarını görmek için.

## Sıradaki n maçı oynanmış say (puan, sonuç rastgele; olaylar normal sıraya girer).
static func debug_sim_matches(n: int, rating: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	for i in n:
		if next_fixture().is_empty():
			return
		var good := rating >= GOOD_RATING
		var ours := rng.randi_range(1, 3) if good else rng.randi_range(0, 1)
		var theirs := rng.randi_range(0, 1) if good else rng.randi_range(1, 3)
		var r := clampf(rating + rng.randf_range(-0.3, 0.3), 1.0, 10.0)
		finish_match(ours, theirs, r, 1 if good and rng.randf() < 0.5 else 0, 1 if good and rng.randf() < 0.4 else 0,
			[rng.randi_range(3, 6), 6] if good else [rng.randi_range(1, 3), 6], is_bench())


## Kalan bütün maçları verilen puanla oyna (sezon sonu ve teklifler gelir).
static func debug_finish_season(rating: float) -> void:
	# Teklif sezon sonunda babayla ilişkiye de bakar (Zal Ligi): iyi sezonda şart sağlanmış sayılır.
	if rating >= GOOD_RATING:
		data.father = maxi(int(data.father), OFFER_FATHER)
	debug_sim_matches(rounds_total(), rating)
	# Aradaki baba konuşmaları atlanır (etkisi işlenir), doğrudan sezon sonu gelir.
	var keep := []
	for ev: Dictionary in data.events:
		if ev.type == "father":
			var avg: float = ev.avg
			change_father(12 if avg >= GOOD_RATING else (3 if avg >= BAD_RATING else -12))
		elif ev.type in ["season_end", "offers", "top"]:
			keep.append(ev)
	data.events = keep
	save()


## Hemen verilen ligdeki bir kulübe geç (sezon baştan başlar, yıl aynı kalır).
static func debug_jump(tier: int) -> void:
	var names := team_names(tier)
	names.shuffle()
	data.club = names[0]
	data.tier = tier
	data.wage = WAGE[tier]
	data.coach = 50
	data.fans = 40
	data.team = 50
	data.events = []
	_start_season()
	_log("TEST: %s kulübüne geçildi (%s)." % [data.club, LeagueData.league_name(tier)])
	save()


static func debug_event(type: String) -> void:
	match type:
		"father_good":
			_push_event({"type": "father", "avg": 7.8, "bench": 0})
		"father_bad":
			_push_event({"type": "father", "avg": 5.2, "bench": 0})
		"father_bench":
			_push_event({"type": "father", "avg": 7.4, "bench": 2})
		"team_activity":
			_push_event({"type": "team_activity", "what": ACTIVITIES[randi() % ACTIVITIES.size()]})
		"injury":
			_push_event({"type": "injury", "weeks": maxi(1, int(data.injury))})
		"meet":
			_push_event({"type": "meet", "name": Life.PARTNER_NAMES[randi() % Life.PARTNER_NAMES.size()]})
		"sponsor_offer":
			_push_event({"type": "sponsor_offer", "brand": Life.SPONSOR_BRANDS[randi() % Life.SPONSOR_BRANDS.size()],
				"pay": int(Life.SPONSOR_PAY.get(int(data.tier), 3000))})
		_:
			_push_event({"type": type})
	save()


# ================================================================== Tarih

static func _day(y: int, m: int, d: int) -> int:
	return int(Time.get_unix_time_from_datetime_dict({"year": y, "month": m, "day": d, "hour": 12, "minute": 0, "second": 0}) / 86400)


static func _dict(day: int) -> Dictionary:
	return Time.get_datetime_dict_from_unix_time(day * 86400 + 43200)


## weekday: 0 pazar ... 6 cumartesi
static func _next_weekday(day: int, weekday: int) -> int:
	while int(_dict(day).weekday) != weekday:
		day += 1
	return day


const MONTHS := ["Ocak", "Şubat", "Mart", "Nisan", "Mayıs", "Haziran", "Temmuz", "Ağustos", "Eylül", "Ekim", "Kasım", "Aralık"]
const DAYS := ["Pazar", "Pazartesi", "Salı", "Çarşamba", "Perşembe", "Cuma", "Cumartesi"]


static func date_text(day: int, with_weekday := true) -> String:
	var d := _dict(day)
	var s := "%d %s %d" % [d.day, MONTHS[int(d.month) - 1], d.year]
	if with_weekday:
		s += ", " + DAYS[int(d.weekday)]
	return s
