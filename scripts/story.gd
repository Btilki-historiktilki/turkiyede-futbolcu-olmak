class_name Story
extends RefCounted
## Hikâye: açılış senaryosu, rakip Behlül Tilki, gol/asist krallığı, basın
## (önemli maç öncesi, şampiyonluk / küme düşme yarışı, şampiyonluk).
## Durum Career.data içinde tutulur.
##
## Behlül Tilki: çocukluk arkadaşı, araları bozuk. Zal Ligi'nde başka bir takımda
## başlar, her sezon sonu bir üst lige transfer olur. Alt liglerde oyuncudan iyi
## oynar (geçmesi zor); Hiper Lig'de normale döner. 5 maçta bir mesaj atar,
## oyuncunun son 5 maçına göre alay eder.

const RIVAL_NAME := "Behlül Tilki"
const RIVAL_SHIRT := "TILKI"
const RIVAL_EVERY := 5
## Behlül'ün lige göre ortalama maç puanı ve maç başı gol / asist beklentisi.
## Alt liglerde oyuncudan iyi; Hiper Lig'de yakalanabilir.
const RIVAL_RATING := {1: 7.5, 2: 7.4, 3: 7.3, 4: 7.2, 5: 6.9}
const RIVAL_GOALS := {1: 0.75, 2: 0.62, 3: 0.55, 4: 0.48, 5: 0.32}
const RIVAL_ASSISTS := {1: 0.40, 2: 0.35, 3: 0.32, 4: 0.28, 5: 0.22}

const FIRST := ["Emre", "Burak", "Mert", "Kerem", "Cenk", "Arda", "Oğuz", "Serkan", "Tolga", "Onur", "Kaan",
	"Barış", "Umut", "Doğan", "Yusuf", "Hakan", "Sinan", "Volkan", "Eren", "Can"]
const LAST := ["Yıldız", "Aksoy", "Kara", "Demir", "Çelik", "Şahin", "Aydın", "Koç", "Arslan", "Öztürk", "Polat",
	"Kurt", "Bulut", "Erdem", "Güneş", "Tekin", "Ateş", "Uçar", "Duman", "Sezer"]
const FOREIGN := ["Silva", "Mendes", "Kovač", "Diallo", "Okafor", "Novak", "Ferreira", "Petrović", "Mensah", "Costa"]


## Açılış senaryosu (sayfa başlığı, metin). {club}, {rival_club}, {p} doldurulur.
const INTRO := [
	["Mahalle", "Her şey Değirmenaltı'ndaki toprak sahada başladı. Taşlardan kale direkleri, delik bir top ve iki çocuk: sen ve en yakın arkadaşın Behlül Tilki.\n\nAkşam ezanı okunana kadar top koşturur, aynı rüyayı kurardınız: \"Bir gün Hiper Lig'de, dolu bir statta, aynı formayla.\""],
	["Kırılma", "On altı yaşındayken büyük bir kulübün seçmelerine birlikte gittiniz. Tek bir yer vardı. Gözlemci Behlül'ü seçti.\n\nVedalaşırken söylediği sözü hiç unutmadın: \"Sen benim gölgemde kalırsın.\" O günden sonra bir daha konuşmadınız."],
	["Dönüş", "İki yıl sonra Behlül disiplinsizlik yüzünden altyapıdan gönderildi ve mahalleye döndü. Şimdi Zal Ligi'nde {rival_club} forması giyiyor ve herkese senden iyi olduğunu anlatıyor.\n\nSen de on sekiz yaşında {club} kadrosuna yeni katıldın."],
	["Baban", "Baban kapıda bekliyordu: \"Bir sezon. Bir sezon sana izin. Olmazsa üniversite sınavına, ya da memurluk sınavına gireceksin. Top peşinde ömür geçmez.\"\n\nSırtında {p} yazan forma, önünde uzun bir yol. Hedef belli: Hiper Lig. Behlül'den önce."],
]


static func d() -> Dictionary:
	return Career.data


static func ensure() -> void:
	var c := d()
	if c.is_empty():
		return
	if not c.has("rival"):
		c.rival = {"club": "", "tier": 1, "goals": 0, "assists": 0, "matches": 0, "rsum": 0.0, "heat": 0, "total_goals": 0}
	for k: String in ["tier", "goals", "assists", "matches", "heat", "total_goals"]:
		c.rival[k] = int(c.rival[k])
	if not c.has("since_rival"):
		c.since_rival = 0
	c.since_rival = int(c.since_rival)
	if not c.has("scorers"):
		c.scorers = {}
	if not c.has("press_round"):
		c.press_round = -1
	c.press_round = int(c.press_round)
	if not c.has("promise"):
		c.promise = false
	if not c.has("race_pressed"):
		c.race_pressed = []


## Yeni kariyer: Behlül bizimle aynı ligde, başka bir takımda başlar.
static func new_career() -> void:
	ensure()
	var names := Career.team_names(1)
	names.erase(d().club)
	d().rival.club = names[randi() % names.size()]
	d().rival.tier = 1


static func rival_club() -> String:
	return String(d().rival.club)


static func rival_avg() -> float:
	var r: Dictionary = d().rival
	return float(r.rsum) / maxf(1.0, int(r.matches))


static func intro_pages() -> Array:
	var out := []
	for page: Array in INTRO:
		out.append([page[0], String(page[1]).format({"club": d().club, "rival_club": rival_club(), "p": PlayerProfile.shirt_name})])
	return out


# ================================================================== Krallık

## Sezon başı: kendi ligimizin golcüleri ve pasörleri (her takımdan bir forvet, bir oyun kurucu).
static func new_season_scorers() -> void:
	ensure()
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var tier := int(d().tier)
	var lo: float = Career.TIER_RANGE[tier][0]
	var hi: float = Career.TIER_RANGE[tier][1]
	var list := {}
	for club: String in Career.team_names(tier):
		if club == d().club:
			continue
		var q := clampf((Career.strength(club) - lo) / maxf(1.0, hi - lo), 0.0, 1.0)
		for role in 2:
			var last: String = FOREIGN[rng.randi() % FOREIGN.size()] if tier >= 4 and rng.randf() < 0.35 else LAST[rng.randi() % LAST.size()]
			var nm := "%s %s" % [FIRST[rng.randi() % FIRST.size()], last]
			var g := (0.15 + 0.45 * q) if role == 0 else (0.05 + 0.12 * q)
			var a := (0.06 + 0.12 * q) if role == 0 else (0.12 + 0.30 * q)
			list[nm] = {"club": club, "g": 0, "a": 0, "gr": g * rng.randf_range(0.8, 1.2), "ar": a * rng.randf_range(0.8, 1.2)}
	d().scorers = list
	var r: Dictionary = d().rival
	r.goals = 0
	r.assists = 0
	r.matches = 0
	r.rsum = 0.0


## Her hafta: diğer oyuncuların ve Behlül'ün golleri/asistleri.
static func play_round_stats() -> void:
	ensure()
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	for nm: String in d().scorers:
		var s: Dictionary = d().scorers[nm]
		s.g = int(s.g) + _poisson(float(s.gr), rng)
		s.a = int(s.a) + _poisson(float(s.ar), rng)
	var r: Dictionary = d().rival
	var t := int(r.tier)
	# "Hava at" cevabından sonra Behlül birkaç maç bozuk oynar.
	var rattled := int(r.get("rattled", 0)) > 0
	if rattled:
		r.rattled = int(r.rattled) - 1
	r.matches = int(r.matches) + 1
	r.rsum = float(r.rsum) + clampf(rng.randfn(RIVAL_RATING[t] - (0.3 if rattled else 0.0), 0.7), 4.0, 10.0)
	var g := _poisson(RIVAL_GOALS[t] * (0.8 if rattled else 1.0), rng)
	r.goals = int(r.goals) + g
	r.total_goals = int(r.total_goals) + g
	r.assists = int(r.assists) + _poisson(RIVAL_ASSISTS[t], rng)


static func _poisson(l: float, rng: RandomNumberGenerator) -> int:
	var L := exp(-l)
	var k := 0
	var p := 1.0
	while true:
		p *= rng.randf()
		if p <= L:
			break
		k += 1
	return k


## Krallık listesi: [[ad, kulüp, değer, kim ("me" / "rival" / "")], ...] çoktan aza.
static func leaders(kind: String) -> Array:
	var rows := []
	var key := "g" if kind == "goals" else "a"
	for nm: String in d().scorers:
		var s: Dictionary = d().scorers[nm]
		rows.append([nm, s.club, int(s[key]), ""])
	rows.append([PlayerProfile.full_name(), d().club, int(d().season_goals if kind == "goals" else d().season_assists), "me"])
	var r: Dictionary = d().rival
	if int(r.tier) == int(d().tier):
		rows.append([RIVAL_NAME, r.club, int(r.goals if kind == "goals" else r.assists), "rival"])
	rows.sort_custom(func(a: Array, b: Array) -> bool:
		if a[2] != b[2]:
			return a[2] > b[2]
		return a[3] == "me")
	return rows


# ================================================================== Behlül etkileşimi

## Maçtan sonra (oynandıysa): 5 maçta bir Behlül mesaj atar.
static func after_match() -> void:
	ensure()
	d().since_rival = int(d().since_rival) + 1
	if int(d().since_rival) >= RIVAL_EVERY:
		d().since_rival = 0
		Career._push_event({"type": "rival", "avg": Career._last_avg(RIVAL_EVERY), "his_avg": rival_avg(),
			"his_goals": int(d().rival.goals), "my_goals": int(d().season_goals)})


static func rival_message(my_avg: float, his_avg: float, his_goals: int) -> String:
	if my_avg < 6.0:
		return "Hâlâ mı buradasın? Söylemiştim, benim gölgemde kalırsın. Babana selam söyle, iş ilanlarına bakıyormuş diye duydum."
	if my_avg < 7.0:
		if his_goals <= 0:
			return "Fena değilsin... ama benim için fazla yavaşsın. Sezon uzun, farkı görürsün."
		return "Fena değilsin... ama benim için fazla yavaşsın. Bu sezon %d gol attım, sen kaç?" % his_goals
	if my_avg < his_avg:
		return "Biraz gelişmişsin, kabul. Yine de puan ortalamama bak: %.1f. Kovalamaya devam et." % his_avg
	return "Birkaç iyi maç çıkardın diye havaya girme. Şans bu. Sezon sonunda kim önde, göreceğiz."


## Alışverişlerin gösterişi: 0 yok, 1 araba / kendi evi, 2 lüks araba / villa.
static func flex_level() -> int:
	var v := String(d().get("vehicle", "otobus"))
	var h := String(d().get("home", "aile"))
	if v in ["luks", "klasik"] or h in ["villa", "rezidans"]:
		return 2
	if v in ["ikinci_el", "sifir", "suv", "motor"] or h in ["daire", "3+1"]:
		return 1
	return 0


## Behlül'ün alışverişlere dair lafı (mesajın sonuna eklenir).
static func rival_possession_line() -> String:
	if d().get("parents_house", false):
		return "Ailene ev almışsın... Bunu takdir ettim, itiraf edeyim."
	match flex_level():
		2:
			return "Lüks arabanla, villanla hava atıyorsun ama sahada o kadar parlamıyorsun."
		1:
			return "Araba almışsın, duydum. Top oynamayı da öğrenirsin umarım."
	if int(d().rival.tier) > int(d().tier):
		return "Hâlâ otobüsle mi gidiyorsun antrenmana? Ben yeni arabamı aldım bile."
	return ""


## Behlül'e cevap: "saha" (bir sonraki maç moral +0,3), "laf" (taraftar/hoca ya da baba),
## "odak" (en düşük özellik +0,6), "hava" (alışverişle hava at: Behlül kıskanır, 5 maç bozulur).
static func answer_rival(kind: String) -> String:
	var c := d()
	match kind:
		"hava":
			c.rival.heat = int(c.rival.heat) + 2
			c.rival.rattled = RIVAL_EVERY
			if int(c.tier) >= 2:
				c.fans = clampi(int(c.fans) + 4, 0, 100)
			else:
				c.friends = clampi(int(c.friends) + 4, 0, 100)
			var what := "villasının" if String(c.home) == "villa" else ("lüks arabasının" if String(c.vehicle) == "luks" else ("arabasının" if String(c.vehicle) in ["ikinci_el", "sifir"] else "yeni evinin"))
			Career._post("@" + PlayerProfile.shirt_name.to_lower(), "Emeğin karşılığı. 🔑", "fan_good", randi_range(3000, 30000))
			Career._post("@magazin_gundem", "%s, %s fotoğrafını paylaştı; eski arkadaşı %s'nin yorumu: \"Gösteriş...\" Kıskançlık mı?" % [PlayerProfile.shirt_name, what, RIVAL_SHIRT], "fan", randi_range(5000, 40000))
			return "%s fotoğrafını paylaşıp Behlül'e hava attın. Kıskandı, sonraki 5 maçında bozuk oynayacak (%s +4)." % [what.capitalize(), "taraftar" if int(c.tier) >= 2 else "arkadaşların"]
		"saha":
			c.rival_boost = 0.3
			c.rival.heat = int(c.rival.heat) + 1
			Career._post("@" + PlayerProfile.shirt_name.to_lower(), "Sahada konuşuruz.", "fan_good", randi_range(500, 6000))
			return "Behlül'e \"Sahada konuşuruz\" dedin. Bir sonraki maça hırslı çıkacaksın (moral +0,3)."
		"laf":
			c.rival.heat = int(c.rival.heat) + 2
			if int(c.tier) >= 2:
				c.fans = clampi(int(c.fans) + 3, 0, 100)
				c.coach = clampi(int(c.coach) - 2, 0, 100)
			else:
				c.father = clampi(int(c.father) - 2, 0, 100)
			Career._post("@magazin_gundem", "%s ile %s sosyal medyada birbirine girdi! Çocukluk arkadaşlarının kavgası büyüyor." % [PlayerProfile.shirt_name, RIVAL_SHIRT], "fan", randi_range(5000, 40000))
			return "Behlül'e laf soktun, sosyal medya karıştı." + (" (taraftar +3, hoca -2)" if int(c.tier) >= 2 else " Baban: \"Uğraşma onunla.\" (baba -2)")
		_:
			c.rival.heat = maxi(0, int(c.rival.heat) - 1)
			var low := "sut"
			for a: String in Life.ATTRS:
				if Life.attr(a) < Life.attr(low):
					low = a
			Life.add_attr(low, 0.6)
			return "Behlül'ü görmezden gelip antrenmana gömüldün (%s +0,6)." % Life.ATTR_NAMES[low]


## Sezon sonu: Behlül bir üst lige transfer olur.
static func rival_transfer() -> String:
	var r: Dictionary = d().rival
	var t := mini(int(r.tier) + 1, LeagueData.TOP_TIER)
	var names := Career.team_names(t)
	names.erase(d().club)
	if t == int(r.tier) and names.has(r.club):
		return ""   # Hiper Lig'de kalır
	r.club = names[randi() % names.size()]
	r.tier = t
	Career._post("@transfer_masasi", "%s, %s ile anlaştı! Yeni adresi %s." % [RIVAL_NAME, r.club, LeagueData.league_name(t)], "transfer", randi_range(3000, 30000))
	return "%s %s'e transfer oldu (%s)." % [RIVAL_NAME, r.club, LeagueData.league_name(t)]


# ================================================================== Basın

## Önemli maç: Behlül'ün takımına karşı, zirve maçı, ya da son 6 haftada şampiyonluk/küme düşme yarışı.
static func important_match() -> String:
	ensure()
	var g := Career.next_fixture()
	if g.is_empty() or int(d().press_round) == int(d().round):
		return ""
	var opp: String = g[1] if g[0] == d().club else g[0]
	if opp == rival_club() and int(d().rival.tier) == int(d().tier):
		return "rival"
	var played := int(d().round)
	if played < 5:
		return ""
	var pos := Career.position_of(d().club)
	var opp_pos := Career.position_of(opp)
	var n := (d().table as Dictionary).size()
	var left := Career.rounds_total() - played
	if pos <= 3 and opp_pos <= 3:
		return "top"
	if left <= 6 and pos <= 3:
		return "title"
	if left <= 6 and pos >= n - 2 and int(d().tier) > 1:
		return "relegation"
	return ""


## Maç öncesi basın cevabı: maça giden etkiler (Career.pending'e eklenir).
static func pre_match_answer(kind: String, why: String) -> Dictionary:
	d().press_round = int(d().round)
	var p := PlayerProfile.shirt_name
	var g := Career.next_fixture()
	var opp: String = g[1] if g[0] == d().club else g[0]
	match kind:
		"mutevazi":
			d().team = clampi(int(d().team) + 2, 0, 100)
			Career._post("@spor_haber", "%s maç öncesi: \"%s zor rakip, saygı duyuyoruz. Hedefimiz 3 puan.\"" % [p, opp], "fan", randi_range(500, 5000))
			return {}
		"iddiali":
			d().promise = true
			Career._post("@spor_haber", "%s'dan iddialı sözler: \"Bu maçı kazanacağız, söz veriyorum!\"" % p, "fan_good", randi_range(2000, 15000))
			return {"morale_add": 0.2}
		_:
			var extra := " Behlül de sahada, görürüz!" if why == "rival" else ""
			Career._post("@spor_haber", "%s rakibini küçümsedi: \"%s'ı hiç umursamıyoruz.\"%s" % [p, opp, extra], "fan_bad", randi_range(5000, 30000))
			d().fans = clampi(int(d().fans) + 3, 0, 100)
			return {"opp_boost": 1.15}


## Maçtan sonra: verilen söz tutuldu mu?
static func check_promise(won: bool) -> void:
	if not d().get("promise", false):
		return
	d().promise = false
	var p := PlayerProfile.shirt_name
	if won:
		d().fans = clampi(int(d().fans) + 3, 0, 100)
		Career._post("@spor_haber", "%s sözünü tuttu! Maç öncesi \"kazanacağız\" demişti." % p, "fan_good", randi_range(3000, 20000))
	else:
		d().fans = clampi(int(d().fans) - 4, 0, 100)
		Career._post("@spor_haber", "%s'nun sözü havada kaldı. \"Kazanacağız\" demişti..." % p, "fan_bad", randi_range(3000, 20000))


## Son haftalarda şampiyonluk / küme düşme yarışı: maçtan sonra basın kartı (bir kez her biri).
static func race_press() -> void:
	var left := Career.rounds_total() - int(d().round)
	if left > 5 or left <= 0:
		return
	var pos := Career.position_of(d().club)
	var n := (d().table as Dictionary).size()
	var done: Array = d().race_pressed
	var rows := Career.standings()
	if pos == 1 and left > 0:
		var lead := int(rows[0][1].pts) - int(rows[1][1].pts)
		if lead > left * 3 and not done.has("champion_early"):
			done.append("champion_early")
			Career._push_event({"type": "press_title_won"})
			return
	if pos <= 2 and not done.has("title"):
		done.append("title")
		Career._push_event({"type": "press_race", "race": "title", "pos": pos})
	elif pos >= n - 2 and int(d().tier) > 1 and not done.has("relegation"):
		done.append("relegation")
		Career._push_event({"type": "press_race", "race": "relegation", "pos": pos})
