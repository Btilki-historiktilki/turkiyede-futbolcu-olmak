class_name Life
extends RefCounted
## Oyuncunun hayatı: özellikler ve antrenman, haftalık plan (iki maç arası 3 eylem
## hakkı), ev, araç, ek iş (yalnız Zal Ligi), arkadaşlar, sevgili, sakatlık, basın,
## menajer, sponsor (2. Lig ve üstü), yatırım (2. Lig ve üstü), rastgele hayat olayları.
## Durum Career.data içinde tutulur; Career maçtan sonra after_match'i çağırır.
##
## Fiyatlar 2026 Türkiye'sine yakın; haftalık giderler (kira, araç) her maçta düşer
## (maçlar haftada bir).

const ATTRS := ["sut", "pas", "kondisyon", "duran_top"]
const ATTR_NAMES := {"sut": "Şut", "pas": "Pas", "kondisyon": "Kondisyon", "duran_top": "Duran top"}
const START_ATTRS := {"sut": 42, "pas": 40, "kondisyon": 42, "duran_top": 35}

const ACTIONS_PER_WEEK := 3
const TRAIN_ENERGY := 8            # normal antrenman
const EXTRA_TRAIN_ENERGY := 15     # ekstra odaklı (oynanabilir) antrenman
const REST_ENERGY := 18
const FRIENDS_ENERGY := 6
const SPONSOR_FROM_TIER := 3       # 2. Lig ve üstü
const INVEST_FROM_TIER := 3        # 2. Lig ve üstü
const AGENT_FROM_TIER := 2         # 3. Lig ve üstü

## Toparlanma ürünü (enerji +50): lige göre ad ve fiyat.
const RECOVERY := {
	1: ["Enerji içeceği", 150],
	2: ["İçecek + masaj", 1500],
	3: ["Masaj seansı", 3000],
	4: ["Fizyoterapi seansı", 6000],
	5: ["Özel fizyoterapist", 12000],
}

## Ev: [ad, haftalık kira, satın alma fiyatı (0 = kiralık), maç sonrası enerji toparlama]
const HOMES := {
	"aile": ["Ailenin evi", 0, 0, 0],
	"oda": ["Paylaşımlı öğrenci evi", 1500, 0, 4],
	"1+1": ["Kiralık 1+1 daire", 5000, 0, 8],
	"3+1": ["Sitede kiralık 3+1", 11250, 0, 12],
	"daire": ["Kendi dairen", 0, 5500000, 12],
	"villa": ["Villa", 0, 30000000, 16],
	"rezidans": ["Boğaz manzaralı rezidans", 0, 60000000, 18],
}
const PARENTS_HOUSE_PRICE := 3500000

## Araç: [ad, satın alma, haftalık gider, antrenmana geç kalma olasılığı]
const VEHICLES := {
	"otobus": ["Toplu taşıma", 0, 300, 0.12],
	"bisiklet": ["Bisiklet", 12000, 0, 0.06],
	"ikinci_el": ["İkinci el araba", 850000, 1500, 0.02],
	"sifir": ["Sıfır araba", 2200000, 2500, 0.0],
	"luks": ["Lüks spor araba", 9000000, 5000, 0.0],
	"motor": ["Motosiklet", 180000, 400, 0.0],
	"suv": ["Aile SUV'u", 3200000, 3000, 0.0],
	"klasik": ["Klasik araba", 6000000, 6000, 0.03],
	"sofor": ["Özel şoförlü araç", 0, 20000, 0.0],
}

## Ev ve araç kartlarındaki kısa açıklama (etkisi).
const HOME_NOTES := {
	"aile": "Ücretsiz. Zal Ligi'nde babanla her hafta +1.",
	"oda": "Ucuz kira, az dinlenme.",
	"1+1": "Kendi alanın, iyi dinlenme.",
	"3+1": "Sitede rahat bir hayat.",
	"daire": "Senin malın, kira yok. Behlül'e hava atabilirsin.",
	"villa": "Havuzlu villa. Behlül çatlar.",
	"rezidans": "En iyi dinlenme. Taraftar +5, en büyük hava.",
}
const VEHICLE_NOTES := {
	"otobus": "Ucuz ama antrenmana geç kalabilirsin.",
	"bisiklet": "Bazen geç kalırsın, gideri yok.",
	"ikinci_el": "Nadiren geç kalırsın.",
	"sifir": "Hiç geç kalmazsın.",
	"luks": "Hiç geç kalmazsın. Magazinin ilgisi.",
	"motor": "Ucuz ve hızlı; küçük bir sakatlık riski.",
	"suv": "Aile ziyareti babayı daha çok sevindirir.",
	"klasik": "Gideri yüksek, taraftar +5 ve sosyal medya ilgisi.",
	"sofor": "Maç başına enerji kaybı -3. Haftalık ücret.",
}

## Diğer alışverişler: [ad, fiyat, haftalık gider, kategori, açıklama]
## Kategoriler: ev, saglik, aile, keyif.
const EXTRAS := {
	"yazlik": ["Memlekette yazlık", 2500000, 0, "ev", "Her sezon başı enerjin dolu başlar, baba +5."],
	"ciftlik": ["Çiftlik evi", 8000000, 0, "ev", "Hafta planına \"Doğada dinlen\" eklenir."],
	"salon": ["Evde spor salonu", 1500000, 0, "saglik", "Antrenmandan %15 daha çok gelişirsin."],
	"diyet": ["Diyetisyen ve aşçı", 0, 8000, "saglik", "Maç başına enerji kaybı -3. Haftalık ücret, iptal edilebilir."],
	"masaj": ["Masaj koltuğu", 250000, 0, "saglik", "Her hafta enerji +4."],
	"baba_araba": ["Babana araba", 1200000, 0, "aile", "Baban +20. Mahallede herkes konuşur."],
	"kardes_okul": ["Kardeşinin okul masrafı", 400000, 0, "aile", "Baba +10. Birkaç hafta sonra mezuniyet günü."],
	"konsol": ["Oyun konsolu", 40000, 0, "keyif", "Arkadaşlar +6, arkadaşlık her hafta azalmaz."],
	"kopek": ["Köpek sahiplen", 30000, 1500, "keyif", "Moral +0,1; sevgiliyle ilişki daha yavaş azalır."],
	"marka": ["Marka giyim ve saat", 500000, 0, "keyif", "Taraftar +6, ama hoca -3: \"Kafası başka yerde.\""],
}
## Haftalık ücretli seçimlerde (şoför, diyetisyen) en az bu kadar haftalık para olmalı.
const WEEKLY_RESERVE := 4
const SIBLING_WEEKS := 8

## Ek iş (yalnız Zal Ligi): [ad, kazanç, enerji]
const SIDE_JOBS := {
	"garson": ["Garsonluk vardiyası", 900, 12],
	"kurye": ["Kuryelik", 1300, 18],
}

const PHYSIO_PRICE := {1: 1500, 2: 8000, 3: 15000, 4: 30000, 5: 60000}
const SPONSOR_PAY := {3: 3000, 4: 10000, 5: 50000}
const SPONSOR_BRANDS := ["Kaplan Spor Ayakkabı", "Yıldız Enerji İçeceği", "Doruk Saat", "Mavi Dalga Telekom", "Aslan Gıda", "Kuzey Giyim"]
const AGENT_COMMISSION := 0.10
const AGENT_WAGE_BONUS := 1.20

## Yatırım: [ad, haftalık ortalama getiri, haftalık oynaklık]
## Mevduat yıllık ~%40, altın ~%25, borsa fonu ~%35 (oynak).
const INVESTMENTS := {
	"mevduat": ["Vadeli mevduat", 0.0065, 0.0],
	"altin": ["Altın", 0.0045, 0.022],
	"borsa": ["Borsa endeks fonu", 0.0060, 0.035],
}
const RENTAL_FLAT_PRICE := 4000000
const RENTAL_FLAT_RENT := 5000           # haftalık kira geliri
const RENTAL_FLAT_GROWTH := 0.004        # haftalık değer artışı

const PARTNER_NAMES := ["Elif", "Zeynep", "Defne", "Ece", "Selin", "Duru", "İrem", "Melis"]


static func d() -> Dictionary:
	return Career.data


## Yeni kariyer ya da eski kayıt: eksik alanları tamamla.
static func ensure() -> void:
	var c := d()
	if c.is_empty():
		return
	var defaults := {
		"attrs": START_ATTRS.duplicate(),
		"actions_left": ACTIONS_PER_WEEK,
		"home": "aile",
		"owned_homes": [],
		"vehicle": "otobus",
		"owned_vehicles": [],
		"friends": 60,
		"partner": -1,
		"partner_name": "",
		"injury": 0,
		"side_job": false,
		"probation": 0,
		"agent": false,
		"sponsor": {},
		"invest": {"mevduat": 0.0, "altin": 0.0, "borsa": 0.0},
		"rental_flats": [],
		"parents_house": false,
		"life_gap": 0,
		"owned_extras": [],
		"sibling_timer": 0,
	}
	for k: String in defaults:
		if not c.has(k):
			c[k] = defaults[k]
	for k: String in ["actions_left", "friends", "partner", "injury", "probation", "life_gap"]:
		c[k] = int(c[k])


static func attr(name: String) -> float:
	return float(d().attrs.get(name, 40))


static func attrs_text() -> String:
	var parts := []
	for a: String in ATTRS:
		parts.append("%s %d" % [ATTR_NAMES[a], roundi(attr(a))])
	return " · ".join(parts)


static func tier() -> int:
	return int(d().tier)


static func money() -> int:
	return int(d().money)


static func spend(amount: int) -> bool:
	if money() < amount:
		return false
	d().money = money() - amount
	return true


# ================================================================== Haftalık plan

static func actions_left() -> int:
	return int(d().actions_left)


static func use_action() -> bool:
	if actions_left() <= 0:
		return false
	d().actions_left = actions_left() - 1
	return true


## Özellik artışı: yüksek özellikte gelişme yavaşlar.
static func gain_for(a: String, base: float) -> float:
	var g := base * clampf(1.15 - attr(a) / 110.0, 0.15, 1.0)
	if has_extra("salon"):
		g *= 1.15
	return snappedf(g, 0.1)


static func add_attr(a: String, amount: float) -> void:
	d().attrs[a] = clampf(attr(a) + amount, 1.0, 99.0)


## Normal antrenman: 1 hak, -8 enerji, özellik ~+1.
static func train(a: String) -> float:
	if not use_action():
		return 0.0
	d().energy = maxi(0, int(d().energy) - TRAIN_ENERGY)
	var g := gain_for(a, 1.2)
	add_attr(a, g)
	Career.save()
	return g


## Ekstra antrenman başlarken: 1 hak, -15 enerji. Sonuç finish_extra ile.
static func start_extra(_a: String) -> bool:
	if not use_action():
		return false
	d().energy = maxi(0, int(d().energy) - EXTRA_TRAIN_ENERGY)
	Career.save()
	return true


## success: 0..1 (antrenmandaki isabet). En fazla ~+4.
static func finish_extra(a: String, success: float) -> float:
	var g := gain_for(a, 0.6 + 3.6 * success)
	add_attr(a, g)
	Career.save()
	return g


static func rest() -> void:
	if use_action():
		d().energy = mini(100, int(d().energy) + REST_ENERGY)
		Career.save()


static func family_time() -> void:
	if use_action():
		d().father = clampi(int(d().father) + (7 if String(d().vehicle) == "suv" else 5), 0, 100)
		Career.save()


## Çiftlik evi: hafta planında doğada dinlen (enerji +25, sonraki maç moral +0,1).
const NATURE_ENERGY := 25


static func nature_rest() -> void:
	if has_extra("ciftlik") and use_action():
		d().energy = mini(100, int(d().energy) + NATURE_ENERGY)
		d().rival_boost = float(d().get("rival_boost", 0.0)) + 0.1
		Career.save()


static func friends_time() -> void:
	if use_action():
		d().friends = clampi(int(d().friends) + 8, 0, 100)
		d().energy = maxi(0, int(d().energy) - FRIENDS_ENERGY)
		Career.save()


static func partner_time() -> void:
	if int(d().partner) >= 0 and use_action():
		d().partner = clampi(int(d().partner) + 12, 0, 100)
		Career.save()


static func side_job_allowed() -> bool:
	return tier() == 1


static func side_job(job: String) -> int:
	if not side_job_allowed() or not use_action():
		return 0
	var j: Array = SIDE_JOBS[job]
	d().money = money() + int(j[1])
	d().energy = maxi(0, int(d().energy) - int(j[2]))
	d().father = clampi(int(d().father) + 2, 0, 100)
	Career.save()
	return int(j[1])


static func sponsor_shoot() -> bool:
	var s: Dictionary = d().sponsor
	if s.is_empty() or not use_action():
		return false
	s.owed = maxi(0, int(s.owed) - 1)
	d().energy = maxi(0, int(d().energy) - 5)
	Career.save()
	return true


# ================================================================== Market, ev, araç

static func recovery_name() -> String:
	return RECOVERY[tier()][0]


static func recovery_price() -> int:
	return RECOVERY[tier()][1]


static func home_rest() -> int:
	return int(HOMES[String(d().home)][3])


static func set_home(key: String) -> String:
	var h: Array = HOMES[key]
	var owned: Array = d().owned_homes
	if int(h[2]) > 0 and not owned.has(key):
		if not spend(int(h[2])):
			return "Paran yetmiyor (%s TL)." % Career.money_text(int(h[2]))
		owned.append(key)
		if key == "rezidans":
			d().fans = clampi(int(d().get("fans", 50)) + 5, 0, 100)
			Career._post("@magazin_gundem", "%s Boğaz manzaralı rezidanstan daire aldı!" % PlayerProfile.shirt_name, "fan", randi_range(5000, 40000))
	d().home = key
	Career.save()
	return "Yeni evin: %s." % h[0]


static func buy_parents_house() -> String:
	if d().parents_house:
		return "Ailene zaten ev aldın."
	if not spend(PARENTS_HOUSE_PRICE):
		return "Paran yetmiyor (%s TL)." % Career.money_text(PARENTS_HOUSE_PRICE)
	d().parents_house = true
	d().father = 100
	# Behlül bile takdir eder: aradaki gerilim azalır.
	if d().has("rival"):
		d().rival.heat = maxi(0, int(d().rival.heat) - 2)
	Career._post("@" + PlayerProfile.shirt_name.to_lower(), "Hayatımın en güzel günü: anneme ve babama ev aldım. Her şey sizin için ❤️", "fan_good", randi_range(5000, 40000))
	Career.save()
	return "Ailene ev aldın! Baban gözyaşlarını tutamadı."


static func set_vehicle(key: String) -> String:
	var v: Array = VEHICLES[key]
	var owned: Array = d().owned_vehicles
	if int(v[1]) == 0 and int(v[2]) > 0 and money() < int(v[2]) * WEEKLY_RESERVE:
		return "Bunun için en az %s TL paran olmalı (%d haftalık ücret)." % [Career.money_text(int(v[2]) * WEEKLY_RESERVE), WEEKLY_RESERVE]
	if int(v[1]) > 0 and not owned.has(key):
		if not spend(int(v[1])):
			return "Paran yetmiyor (%s TL)." % Career.money_text(int(v[1]))
		owned.append(key)
		if key == "klasik":
			d().fans = clampi(int(d().get("fans", 50)) + 5, 0, 100)
			Career._post("@magazin_gundem", "%s klasik arabasıyla şehri turladı, fotoğraflar viral!" % PlayerProfile.shirt_name, "fan_good", randi_range(5000, 30000))
	d().vehicle = key
	if key == "luks":
		Career._post("@magazin_gundem", "%s yeni lüks spor arabasıyla antrenmana geldi! Taraftar ikiye bölündü." % PlayerProfile.shirt_name, "fan", randi_range(2000, 15000))
	Career.save()
	return "Artık %s kullanıyorsun." % v[0]


## Haftalık sabit giderler (kira, araç, menajer payı) ve gelirler (sponsor, yatırım).
static func weekly_costs() -> int:
	var c := int(HOMES[String(d().home)][1]) + int(VEHICLES[String(d().vehicle)][2])
	for k: String in d().get("owned_extras", []):
		c += int(EXTRAS[k][2])
	if d().agent:
		c += int(int(d().get("wage", 0)) * AGENT_COMMISSION)
	return c


# ================================================================== Yatırım

static func invest_total() -> int:
	var t := 0.0
	for k: String in d().invest:
		t += float(d().invest[k])
	for f: Dictionary in d().rental_flats:
		t += float(f.value)
	return int(t)


static func deposit(kind: String, amount: int) -> bool:
	if amount <= 0 or not spend(amount):
		return false
	d().invest[kind] = float(d().invest[kind]) + amount
	Career.save()
	return true


static func withdraw(kind: String) -> int:
	var v := int(float(d().invest[kind]))
	d().invest[kind] = 0.0
	d().money = money() + v
	Career.save()
	return v


static func buy_rental_flat() -> bool:
	if not spend(RENTAL_FLAT_PRICE):
		return false
	(d().rental_flats as Array).append({"value": float(RENTAL_FLAT_PRICE)})
	Career.save()
	return true


static func sell_rental_flat() -> int:
	var arr: Array = d().rental_flats
	if arr.is_empty():
		return 0
	var f: Dictionary = arr.pop_back()
	var v := int(float(f.value) * 0.97)   # satış masrafı %3
	d().money = money() + v
	Career.save()
	return v


static func _invest_week(rng: RandomNumberGenerator) -> int:
	var income := 0
	for k: String in d().invest:
		var v := float(d().invest[k])
		if v <= 0.0:
			continue
		var spec: Array = INVESTMENTS[k]
		var r := float(spec[1]) + rng.randfn(0.0, float(spec[2]))
		d().invest[k] = maxf(0.0, v * (1.0 + r))
	for f: Dictionary in d().rental_flats:
		f.value = float(f.value) * (1.0 + RENTAL_FLAT_GROWTH)
		income += RENTAL_FLAT_RENT
	return income


# ================================================================== Maç etkileri

## Moral: sevgiliyle iyi ilişki maç puanına küçük artı, kötü ilişki eksi.
static func morale_mod() -> float:
	var m := 0.0
	var p := int(d().partner)
	if p >= 70:
		m += 0.2
	elif p >= 0 and p < 30:
		m -= 0.2
	if int(d().friends) < 25:
		m -= 0.1
	if has_extra("kopek"):
		m += 0.1
	return m


## Kondisyon maç başına enerji kaybını belirler (40 → 33, 100 → 25).
static func energy_per_match() -> int:
	var e := roundi(38.0 - attr("kondisyon") * 0.13)
	if has_extra("diyet"):
		e -= 3
	if String(d().get("vehicle", "")) == "sofor":
		e -= 3
	return e


static func is_injured() -> bool:
	return int(d().injury) > 0


static func physio_price() -> int:
	return PHYSIO_PRICE[tier()]


## Maçtan sonra: giderler/gelirler, sakatlık zarı, ilişkilerin aşınması, olaylar.
## Döner: kayda geçecek kısa satırlar.
static func after_match(played: bool, start_energy: int) -> void:
	ensure()
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var c := d()
	c.actions_left = ACTIONS_PER_WEEK
	# Ev: dinlenme
	c.energy = mini(100, int(c.energy) + home_rest())
	if String(c.home) == "aile" and tier() == 1:
		c.father = clampi(int(c.father) + 1, 0, 100)
	# Giderler / gelirler
	var cost := weekly_costs()
	c.money = int(c.money) - cost
	var income := _invest_week(rng)
	c.money = int(c.money) + income
	if c.side_job and tier() == 1:
		c.money = int(c.money) + 900
		c.energy = maxi(0, int(c.energy) - 8)
	elif tier() > 1:
		c.side_job = false
	# Sponsor
	var sp: Dictionary = c.sponsor
	if not sp.is_empty():
		c.money = int(c.money) + int(sp.pay)
		sp.weeks = int(sp.weeks) + 1
		if int(sp.weeks) % 3 == 0:
			sp.owed = int(sp.owed) + 1
		if int(sp.owed) >= 2:
			Career._push_event({"type": "sponsor_lost", "brand": sp.brand})
			c.sponsor = {}
	# Araç: antrenmana geç kalma
	var late: float = VEHICLES[String(c.vehicle)][3]
	if tier() >= 2 and rng.randf() < late:
		c.coach = clampi(int(c.coach) - 3, 0, 100)
		Career._log("Toplu taşıma yüzünden antrenmana geç kaldın (hoca -3).")
	# İlişkiler aşınır (konsol arkadaşlığı, köpek sevgiliyi korur)
	if not has_extra("konsol"):
		c.friends = clampi(int(c.friends) - 1, 0, 100)
	if int(c.partner) >= 0:
		c.partner = clampi(int(c.partner) - (2 if has_extra("kopek") else 3), 0, 100)
	if has_extra("masaj"):
		c.energy = mini(100, int(c.energy) + 4)
	# Kardeşin mezuniyeti (okul masrafını ödediysen)
	if int(c.get("sibling_timer", 0)) > 0:
		c.sibling_timer = int(c.sibling_timer) - 1
		if int(c.sibling_timer) == 0:
			Career._push_event({"type": "st_sibling_grad"})
	# Sakatlık (yalnız oynanan maçta)
	if played:
		var p := 0.02 + (0.04 if start_energy <= Career.BENCH_ENERGY else 0.0) + (0.01 if attr("kondisyon") < 40 else 0.0)
		if String(c.vehicle) == "motor":
			p += 0.01
		# Doktoru dinlemediysen (hikâye olayı) birkaç maç risk yüksek.
		if int(c.get("fatigue_risk", 0)) > 0:
			p += 0.08
			c.fatigue_risk = int(c.fatigue_risk) - 1
		if rng.randf() < p:
			var weeks := rng.randi_range(1, 3) if rng.randf() < 0.85 else rng.randi_range(4, 6)
			c.injury = weeks
			Career._push_event({"type": "injury", "weeks": weeks})
	elif int(c.injury) > 0:
		c.injury = int(c.injury) - 1
	_life_events(rng, played)


static func _life_events(rng: RandomNumberGenerator, played: bool) -> void:
	var c := d()
	c.life_gap = int(c.life_gap) + 1
	# Sevgili ayrılığı / kıskançlık
	if int(c.partner) >= 0 and int(c.partner) < 20:
		Career._push_event({"type": "breakup", "name": c.partner_name})
		return
	if int(c.life_gap) < 2:
		return
	var r := rng.randf()
	# Olasılıklar birikimli: iki maçta bir en fazla bir hayat olayı (~%60).
	if played and tier() >= 2 and r < 0.20:
		c.life_gap = 0
		Career._push_event({"type": "press"})
	elif r < 0.32:
		c.life_gap = 0
		Career._push_event({"type": "night_out"})
	elif int(c.partner) < 0 and int(c.friends) >= 40 and r < 0.40:
		c.life_gap = 0
		Career._push_event({"type": "meet", "name": PARTNER_NAMES[rng.randi() % PARTNER_NAMES.size()]})
	elif tier() >= SPONSOR_FROM_TIER and (c.sponsor as Dictionary).is_empty() and int(c.fans) >= 60 and r < 0.48:
		c.life_gap = 0
		Career._push_event({"type": "sponsor_offer", "brand": SPONSOR_BRANDS[rng.randi() % SPONSOR_BRANDS.size()],
			"pay": int(SPONSOR_PAY[tier()] * (AGENT_WAGE_BONUS if c.agent else 1.0))})
	elif tier() >= AGENT_FROM_TIER and not c.agent and r < 0.52:
		c.life_gap = 0
		Career._push_event({"type": "agent_offer"})
	elif r < 0.60:
		c.life_gap = 0
		var kinds := ["autograph", "charity", "wedding"]
		Career._push_event({"type": kinds[rng.randi() % kinds.size()]})


static func charity_amount() -> int:
	return {1: 500, 2: 5000, 3: 10000, 4: 25000, 5: 100000}[tier()]


# ================================================================== Ekstra alışverişler

static func has_extra(key: String) -> bool:
	return (d().get("owned_extras", []) as Array).has(key)


## Satın al (ya da haftalık ücretliyse başlat / iptal et). Döner: günlük satırı.
static func buy_extra(key: String) -> String:
	ensure()
	var e: Array = EXTRAS[key]
	var owned: Array = d().owned_extras
	var price := int(e[1])
	var weekly := int(e[2])
	if owned.has(key):
		if price == 0 and weekly > 0:
			owned.erase(key)
			Career.save()
			return "%s iptal edildi." % e[0]
		return "%s zaten sende." % e[0]
	if price == 0 and weekly > 0 and money() < weekly * WEEKLY_RESERVE:
		return "Bunun için en az %s TL paran olmalı (%d haftalık ücret)." % [Career.money_text(weekly * WEEKLY_RESERVE), WEEKLY_RESERVE]
	if price > 0 and not spend(price):
		return "Paran yetmiyor (%s TL)." % Career.money_text(price)
	owned.append(key)
	var c := d()
	match key:
		"baba_araba":
			c.father = clampi(int(c.father) + 20, 0, 100)
			Career._post("@mahalle_haber", "%s babasına araba aldı! Mahalle kahvesinde konu başka değil 🚗" % PlayerProfile.shirt_name, "fan_good", randi_range(500, 8000))
		"kardes_okul":
			c.father = clampi(int(c.father) + 10, 0, 100)
			c.sibling_timer = SIBLING_WEEKS
		"konsol":
			c.friends = clampi(int(c.friends) + 6, 0, 100)
		"marka":
			c.fans = clampi(int(c.get("fans", 50)) + 6, 0, 100)
			c.coach = clampi(int(c.get("coach", 50)) - 3, 0, 100)
			Career._post("@magazin_gundem", "%s yeni saatiyle antrenmana geldi. Hoca pek hoşnut değil gibi..." % PlayerProfile.shirt_name, "fan", randi_range(2000, 20000))
		"yazlik":
			c.father = clampi(int(c.father) + 3, 0, 100)
	Career.save()
	return "%s: hayırlı olsun!" % e[0]


## Sezon başı: yazlığın varsa dinlenmiş başlarsın.
static func season_start() -> void:
	ensure()
	if has_extra("yazlik"):
		d().energy = 100
		d().father = clampi(int(d().father) + 5, 0, 100)
		Career._log("Yazı memleketteki yazlıkta geçirdin: dinlenmiş başlıyorsun (baba +5).")
