class_name LeagueData
extends RefCounted
## Ligler ve takımlar. Kademe 1 en alt (Zal Ligi), 5 en üst (Hiper Lig).
## Kademe aynı zamanda maç anlarının zorluğu (ShotScenarios tier) ve tribün
## büyüklüğüdür.
##
## Gerçek takımlardan esinlenen adlar lisans sorunu çıkmasın diye değiştirildi
## (şehir / semt kökü korunur, ad ve ek değişir). Renkler kulübün gerçek
## renklerine yakındır. Zal Ligi takımları kariyer başında rastgele üretilir.
## Takım kaydı: [ad, birincil renk, ikincil renk, güç (0–100)]
## Güçler gerçek lig durumuna göre (Hiper Lig: 2024–25 sıralaması, 4 büyükler en üstte;
## alt ligler yaklaşık). Transfer dönemlerinde zarla değişir (Career._transfer_window).

const NAMES := {1: "Zal Ligi", 2: "3. Lig", 3: "2. Lig", 4: "1. Lig", 5: "Hiper Lig"}
const TOP_TIER := 5
const ZAL_TEAM_COUNT := 14

const TEAMS := {
	5: [
		["Galataspor", "a90432", "fdb912", 91],
		["Fenerspor", "0b2a6f", "f5d300", 88],
		["Beşiktepe", "1a1a1a", "f2f2f2", 82],
		["Trabzon Fırtına", "7a1b33", "5ab4e5", 78],
		["Başakkent", "f26722", "0e2443", 73],
		["Samsun Gücü", "d81e05", "f2f2f2", 74],
		["Güzeltepe", "f7c600", "c8102e", 69],
		["Eyüp Sultan SK", "5a2a82", "f2c500", 70],
		["Kasımtepe", "0b2a5b", "f2f2f2", 66],
		["Antalya Akdeniz", "d71920", "f2f2f2", 62],
		["Konya Anadolu", "00843d", "f2f2f2", 65],
		["Alanya Güneş", "f58220", "00843d", 65],
		["Kayseri Erciyes Gücü", "f2c500", "d2232a", 61],
		["Gaziantep Gücü", "d2232a", "1a1a1a", 63],
		["Rize Çay SK", "0b8a3e", "1d4f91", 64],
		["Gençler Gücü", "d50032", "1a1a1a", 61],
		["Kocaeli Körfez", "007a33", "1a1a1a", 62],
		["Karagümüş", "c8102e", "1a1a1a", 60],
	],
	4: [
		["Sivas Yiğitler", "d81e05", "f2f2f2", 61],
		["Hatay Antakya SK", "8b1e3f", "f2f2f2", 53],
		["Adana Demiryolu", "00205b", "6cace4", 48],
		["Bodrum Ege SK", "00a651", "f2f2f2", 63],
		["Pendik Gücü", "c8102e", "f2f2f2", 60],
		["Amed Gücü", "008751", "d21034", 62],
		["Keçiören Yıldız", "6b2c91", "f2f2f2", 57],
		["Manisa Spil SK", "1a1a1a", "f2f2f2", 58],
		["Iğdır Ağrı SK", "0055a4", "f2c500", 60],
		["Sakarya Timsah", "00843d", "1a1a1a", 58],
		["Bandırma Marmara", "c8102e", "1d4f91", 59],
		["Esenler Erok Gücü", "d50032", "1a1a1a", 59],
		["Ümraniye Gücü", "d81e05", "f2f2f2", 57],
		["Bolu Abant SK", "c8102e", "f2f2f2", 56],
		["Çorum Hitit SK", "c8102e", "1a1a1a", 58],
		["Sarıyer Boğaz SK", "0b2a5b", "f2f2f2", 55],
		["Erzurum Dadaş SK", "1d4f91", "f2f2f2", 62],
		["Van Gölü SK", "c8102e", "1a1a1a", 55],
	],
	3: [
		["Başkent Gücü", "0b2a6f", "f5d300", 56],
		["Bursa Timsahspor", "00843d", "f2f2f2", 57],
		["Urfa Gücü", "f2c500", "00843d", 52],
		["Adana Seyhan SK", "f2f2f2", "0055a4", 50],
		["Altınordulu", "c8102e", "0b2a5b", 50],
		["Menemen Gücü", "0055a4", "f2f2f2", 48],
		["Muş Malazgirt SK", "c8102e", "f2f2f2", 47],
		["Kırklareli Trakya SK", "0055a4", "c8102e", 47],
		["İnegöl Gücü", "c8102e", "1a1a1a", 49],
		["Beyoğlu Çarşı SK", "1d4f91", "f2c500", 48],
		["Batman Petrol Gücü", "c8102e", "f2f2f2", 49],
		["Karaman Gücü", "c8102e", "1d4f91", 46],
		["Elazığ Harput SK", "c8102e", "f2f2f2", 51],
		["Mardin Mezopotamya", "f2c500", "c8102e", 46],
		["Aliağa Gücü", "0055a4", "f2c500", 46],
		["Buca 1928 SK", "0055a4", "f2c500", 47],
		["Trabzon 1461 Gücü", "7a1b33", "5ab4e5", 48],
		["Maraş İstiklal SK", "c8102e", "1a1a1a", 47],
	],
	2: [
		["Karşıkaya", "00843d", "c8102e", 46],
		["Altaylar", "1a1a1a", "f2f2f2", 44],
		["Eskişehir Kızılyıldız", "c8102e", "1a1a1a", 47],
		["Erciyes Gücü", "c8102e", "f2c500", 42],
		["Zonguldak Kömür SK", "c8102e", "1d4f91", 43],
		["Afyon Kocatepe SK", "c8102e", "1a1a1a", 41],
		["Uşak Gücü", "c8102e", "f2f2f2", 40],
		["Ordu 1967 SK", "6b2c91", "f2f2f2", 41],
		["Kırşehir Gücü", "c8102e", "f2f2f2", 39],
		["Nazilli Menderes SK", "c8102e", "1d4f91", 39],
		["Edirne Selimiye SK", "c8102e", "f2f2f2", 38],
		["Çanakkale Boğaz Gücü", "f2c500", "c8102e", 40],
		["Balıkesir Kuvayi SK", "c8102e", "f2f2f2", 41],
		["Giresun Çotanak SK", "00843d", "f2f2f2", 43],
		["Denizli Horoz SK", "1a1a1a", "f2f2f2", 44],
		["Malatya Kayısı SK", "f2c500", "c8102e", 42],
		["Tarsus İdman Gücü", "00843d", "f2c500", 39],
		["Kütahya Çini SK", "0055a4", "f2f2f2", 38],
	],
}

## Zal Ligi takım adları için yer adları ve ekler (uydurma, gerçek kulüp değil).
const ZAL_PLACES := ["Çamlıdere", "Yeşilvadi", "Kuyuluk", "Değirmenaltı", "Taşlıbayır", "Sarıgöl Köprü",
	"Karaçam", "Ilıcabaşı", "Gökçeyurt", "Kumluca Sahil", "Sütlüce Tepe", "Bağlarbaşı Mahalle", "Akpınar Köyü",
	"Çınaraltı", "Kavaklıdere Sitesi", "Esentepe Mahalle", "Değirmenönü", "Göllüce", "Pınarbaşı Yokuşu", "Tepecik Çarşı"]
const ZAL_SUFFIX := ["Gençlik SK", "Gençlerbirliği", "İdman Yurdu", "Spor Kulübü", "Gücü", "Yıldızları", "Amatör SK", "FK"]
## Zal Ligi renkleri: ClubData'daki çiftlerden.


## Kariyer başında Zal Ligi takımlarını üretir: [ad, birincil, ikincil, güç].
static func make_zal_teams(rng: RandomNumberGenerator) -> Array:
	var places := ZAL_PLACES.duplicate()
	for i in places.size():
		var j := rng.randi_range(i, places.size() - 1)
		var t: String = places[i]
		places[i] = places[j]
		places[j] = t
	var out := []
	for i in ZAL_TEAM_COUNT:
		var pal: Array = ClubData.PALETTES[rng.randi() % ClubData.PALETTES.size()]
		var name := "%s %s" % [places[i], ZAL_SUFFIX[rng.randi() % ZAL_SUFFIX.size()]]
		out.append([name, pal[0].to_html(false), pal[1].to_html(false), rng.randi_range(25, 40)])
	return out


static func league_name(tier: int) -> String:
	return NAMES.get(tier, "Lig %d" % tier)
