class_name ClubData
extends RefCounted
## Kulüpler ve renkleri. Her kulübün 2 rengi var (birincil: yazı/forma,
## ikincil: şort/şerit). Renkler ilk açılışta rastgele dağıtılır (iki kulüp aynı
## renk çiftini almaz) ve user://kulupler.cfg dosyasına kaydedilir; sonraki
## açılışlarda aynı renkler kullanılır.

const SAVE_PATH := "user://kulupler.cfg"

const HOME_TEAM := "Yıldızspor"
const OPPONENTS := ["Demirkent FK", "Mavi Şimşek", "Liman Gücü", "Kuzey Yıldızları", "Akdağ SK", "Çınar Belediye"]

## Renk çiftleri: birincil renk kırık beyaz zeminde okunacak kadar koyu seçildi.
const PALETTES := [
	[Color("1f3a93"), Color("f2c14e")],   # lacivert - sarı
	[Color("7b1e3a"), Color("3da5d9")],   # bordo - mavi
	[Color("c0392b"), Color("ffffff")],   # kırmızı - beyaz
	[Color("1e7b45"), Color("ffffff")],   # yeşil - beyaz
	[Color("5b2c83"), Color("f4d03f")],   # mor - sarı
	[Color("d35400"), Color("1c1c1c")],   # turuncu - siyah
	[Color("222222"), Color("ffffff")],   # siyah - beyaz
	[Color("2e86c1"), Color("1b2631")],   # gök mavisi - lacivert
	[Color("9a7d0a"), Color("1b2a49")],   # altın - lacivert
	[Color("117a65"), Color("f7dc6f")],   # turkuaz - sarı
]

static var _colors := {}
## Ligler eklenince kulübün gerçek forması buraya yazılır (register_kit).
## Kayıt yoksa forma kulübün renk çiftinden üretilir.
static var _kits := {}

## Forma desenleri
const PLAIN := "plain"
const STRIPES := "stripes"      # dikey çubuklu
const HOOPS := "hoops"          # yatay çubuklu
const SASH := "sash"            # çapraz bant (göğüste tek şerit)

## NPC oyuncuların forma sırtı adları (yalnızca İngilizce harf).
const SURNAMES := ["YILMAZ", "KAYA", "DEMIR", "CELIK", "SAHIN", "YILDIZ", "OZTURK", "AYDIN",
	"ARSLAN", "DOGAN", "KILIC", "CETIN", "KARA", "KOC", "KURT", "OZDEMIR", "SIMSEK", "POLAT",
	"AKTAS", "TEKIN", "BULUT", "GUNES", "EREN", "KESKIN", "UNAL", "TURAN", "ACAR", "UYSAL"]


static func all_clubs() -> Array:
	var out := [HOME_TEAM]
	out.append_array(OPPONENTS)
	return out


## [birincil, ikincil]
static func colors(club: String) -> Array:
	# Kariyerdeki ligler (gerçek renkler / Zal Ligi'nde rastgele çiftler)
	var info := Career.team_info(club)
	if not info.is_empty():
		return [Color(info[1]), Color(info[2])]
	if _colors.is_empty():
		_load_or_assign()
	return _colors.get(club, PALETTES[0])


## Kulübün forması (ev sahibi takımı). Lig verisi gelince register_kit ile
## gerçek forma verilir; yoksa renk çiftinden düz forma üretilir.
## Anahtarlar: shirt, shorts, socks, trim (yaka/kol ucu), pattern, pattern_color, text (numara/isim).
static func kit(club: String) -> Dictionary:
	if _kits.has(club):
		return _complete(_kits[club])
	var c := colors(club)
	return _complete({"shirt": c[0], "shorts": c[1], "socks": c[0], "trim": c[1]})


## Deplasman forması: renkleri ters çevrilir (ikincil renk forma olur).
static func away_kit(club: String) -> Dictionary:
	if _kits.has(club) and _kits[club].has("away"):
		return _complete(_kits[club].away)
	var c := colors(club)
	return _complete({"shirt": c[1], "shorts": c[0], "socks": c[1], "trim": c[0]})


## Ev sahibinin formasıyla karışırsa rakip deplasman formasını giyer.
static func kit_against(club: String, home: Dictionary) -> Dictionary:
	var k := kit(club)
	if _dist(k.shirt, home.shirt) < 0.45:
		var a := away_kit(club)
		if _dist(a.shirt, home.shirt) > _dist(k.shirt, home.shirt):
			return a
	return k


## Lig verisinden gelen formayı kaydeder. Eksik alanlar tamamlanır.
static func register_kit(club: String, k: Dictionary) -> void:
	_kits[club] = k


static func _complete(k: Dictionary) -> Dictionary:
	var out := k.duplicate()
	var shirt: Color = out.get("shirt", Color.WHITE)
	if not out.has("shorts"):
		out.shorts = shirt
	if not out.has("socks"):
		out.socks = shirt
	if not out.has("trim"):
		out.trim = out.shorts
	if not out.has("pattern"):
		out.pattern = PLAIN
	if not out.has("pattern_color"):
		out.pattern_color = out.trim
	if not out.has("text"):
		out.text = text_color(shirt)
	return out


## Formadaki numara/isim rengi: koyu formada beyaz, açık formada koyu.
static func text_color(shirt: Color) -> Color:
	return Color("f5f5f5") if shirt.get_luminance() < 0.55 else Color("15181d")


## Diziden ([birincil, ikincil]) forma: eski çağrılar için.
static func kit_from_pair(pair: Array) -> Dictionary:
	return _complete({"shirt": pair[0], "shorts": pair[1], "socks": pair[0], "trim": pair[1]})


## Takıma 1–99 arası farklı numaralar (taken: kullanılmış numaralar).
static func random_numbers(count: int, taken: Array, rng: RandomNumberGenerator) -> Array:
	var pool := []
	for n in range(2, 40):
		if not taken.has(n):
			pool.append(n)
	var out := []
	for i in count:
		if pool.is_empty():
			out.append(0)
			continue
		var j := rng.randi() % pool.size()
		out.append(pool[j])
		pool.remove_at(j)
	return out


static func primary(club: String) -> Color:
	return colors(club)[0]


static func secondary(club: String) -> Color:
	return colors(club)[1]


## Ayak altı halkası: koyu renk zeminde görünmez, açılır.
static func ring_color(primary_color: Color) -> Color:
	return primary_color.lightened(0.35) if primary_color.get_luminance() < 0.25 else primary_color


## Kaleci forması: iki takımın birincil renginden en uzak aday.
static func keeper_color(home_primary: Color, away_primary: Color) -> Color:
	var best := Color("ff8a1f")
	var best_d := -1.0
	for c: Color in [Color("ff8a1f"), Color("9be22e"), Color("ff4fa3"), Color("19d3c5")]:
		var d := minf(_dist(c, home_primary), _dist(c, away_primary))
		if d > best_d:
			best_d = d
			best = c
	return best


static func _dist(a: Color, b: Color) -> float:
	return Vector3(a.r - b.r, a.g - b.g, a.b - b.b).length()


static func _load_or_assign() -> void:
	var cfg := ConfigFile.new()
	var clubs := all_clubs()
	if cfg.load(SAVE_PATH) == OK:
		for c: String in clubs:
			if cfg.has_section_key("renk", c):
				var pair: Array = cfg.get_value("renk", c)
				_colors[c] = [Color(pair[0]), Color(pair[1])]
		if _colors.size() == clubs.size():
			return
	_colors.clear()
	var idx := range(PALETTES.size())
	idx.shuffle()
	for i in clubs.size():
		_colors[clubs[i]] = PALETTES[idx[i % idx.size()]]
		cfg.set_value("renk", clubs[i], [PALETTES[idx[i]][0].to_html(), PALETTES[idx[i]][1].to_html()])
	cfg.save(SAVE_PATH)
