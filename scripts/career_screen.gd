extends Node
## Kariyer ekranı (ana merkez). Takvim hep sıradaki maça doğru ilerler; iki maç
## arasında market, puan durumu, fikstür burada. Maçtan dönüşte sıradaki olaylar
## (baba konuşması, memurluk sınavı, sezon sonu, teklifler) sırayla kart olarak gelir.
##
## İlk açılışta oyuncu oluşturulur ve Zal Ligi'nden rastgele bir takıma genç
## oyuncu olarak katılınır (forma numarası rastgele).

const MATCH_SCENE := "res://scenes/match.tscn"

const BG := Color("e9e7e1")
const PANEL := Color("f6f5f1")
const BORDER := Color(0, 0, 0, 0.08)
const TEXT := Color("2a2a2a")
const MUTED := Color("6e6c66")
## Ana düğme rengi: kulübün koyu rengi (_apply_theme her yenilemede ayarlar).
var ACCENT := Color("2f9e4f")
const SOFT_BUTTON := Color("d8d5cc")

const BOLD_FONT := preload("res://assets/fonts/saira_bold.tres")

## Alt sekme çubuğu ve sekmelerin alt sayfaları.
const TABS := [["mac", "Maç"], ["lig", "Lig"], ["hafta", "Hafta"], ["hayat", "Hayat"], ["sosyal", "Sosyal"]]
const SUB_TABS := {
	"lig": [["puan", "Puan"], ["fikstur", "Fikstür"], ["krallik", "Krallık"]],
	"hafta": [["hafta", "Hafta planı"]],
	"hayat": [["durum", "Durum"], ["yasam", "Yaşam"], ["mulk", "Alışveriş"], ["market", "Market"], ["yatirim", "Yatırım"]],
	"sosyal": [["sosyal", "Sosyal medya"]],
}

## Alışveriş sayfası (Hayat → Alışveriş): kategoriler ve görsel ölçüsü.
const SHOP_CATS := [["ev", "Ev"], ["arac", "Araç"], ["saglik", "Sağlık"], ["aile", "Aile"], ["keyif", "Keyif"]]
const SHOP_IMG := 128.0

## Olay kartı portreleri (assets/portraits/<ad>.png). Kart başlığından seçilir.
const PORTRAIT_DIR := "res://assets/portraits/%s.png"
const PORTRAIT_SIZE := 128.0
const KICKER_PORTRAITS := {
	"BABAN": "baba",
	"AİLE": "baba",
	"BEHLÜL TİLKİ": "behlul",
	"BASIN": "basin",
	"MAÇ ÖNCESİ BASIN": "basin",
	"ŞAMPİYONLUK": "basin",
	"TAKIM ARKADAŞLARI": "takim",
	"SOYUNMA ODASI": "takim",
	"TEKNİK DİREKTÖR": "hoca",
	"SAKATLIK": "doktor",
	"SEVGİLİN": "sevgili",
	"TANIŞMA": "sevgili",
	"SPONSORLUK": "sponsor",
	"MENAJER": "menajer",
	"TARAFTAR": "taraftar",
}
## Açılış sayfaları (başlığa göre).
const INTRO_PORTRAITS := {"Kırılma": "behlul", "Dönüş": "behlul", "Baban": "baba"}
const GOOD := Color("1e7b45")
const BAD := Color("b03a2e")
const WARN := Color("c98a12")

## Babanın sözleri (iyi / orta / kötü gidişte).
const FATHER_GOOD := [
	"Oğlum, maçlarını izliyorum. Gurur duyuyorum, böyle devam et!",
	"Mahallede herkes senden bahsediyor. Arkandayım evlat.",
	"Bu gidişle büyük takımlar kapını çalar. Çalışmayı bırakma.",
]
const FATHER_MID := [
	"Fena değil ama daha fazlasını bekliyorum. Kendini zorla.",
	"İdare eder... Ama idare etmek yetmez, futbolda sıyrılan kazanır.",
]
const FATHER_BAD := [
	"Senden futbolcu olmaz. Git kendine düzgün bir iş bul.",
	"Bu topla oynamak para etmiyor oğlum. Aklını başına topla.",
	"Komşunun oğlu bankada işe girdi. Sen hâlâ top peşindesin.",
]

var ui: CanvasLayer
var hub: Control
var profile_root: Control
var first_edit: LineEdit
var last_edit: LineEdit
var shirt_edit: LineEdit
var profile_error: Label

var date_label: Label
var window_label: Label
var league_label: Label
var club_label: Label
var club_stripes: HBoxContainer
var player_label: Label
var money_label: Label
var energy_bar: ProgressBar
var energy_label: Label
var bars_box: VBoxContainer
var next_title: Label
var next_teams: Label
var next_info: Label
var play_button: Button

var modal: ColorRect
var modal_kicker: Label
var modal_title: Label
var modal_text: Label
var modal_buttons: VBoxContainer
var modal_scroll: ScrollContainer
var modal_box: VBoxContainer
var modal_panel: PanelContainer
var modal_portrait: TextureRect
var portrait_cache := {}
var bg_rect: ColorRect
var top_panel: PanelContainer
var sheet: VBoxContainer
var sheet_title: Label
var sheet_list: VBoxContainer
var sheet_panel: PanelContainer
var sheet_scroll: ScrollContainer
var sub_row: HBoxContainer
var home_page: VBoxContainer
var home_cards: Array[PanelContainer] = []
var home_heads: Array[Label] = []
var news_box: VBoxContainer
var tab_bar: PanelContainer
var tab_bottom: ColorRect
var ad_slot: Control
var tab_buttons := {}
var current_tab := "mac"
var current_sub := {}
var shop_cat := "ev"


func _ready() -> void:
	# Geliştirme kapısı: "?sahne=3d" / "?sahne=pas" (web) ya da "-- --sahne=..." doğrudan test sahnesi.
	var args := " ".join(OS.get_cmdline_user_args())
	if OS.has_feature("web"):
		var query: Variant = JavaScriptBridge.eval("window.location.search", true)
		if query is String:
			args += " " + (query as String)
	if args.contains("sahne=calim"):
		get_tree().change_scene_to_file.call_deferred("res://scenes/dribble.tscn")
		return
	if args.contains("sahne=pas") or args.contains("sahne=3d") or args.contains("sahne=mac"):
		var target := "res://scenes/pass3d.tscn" if args.contains("sahne=pas") else ("res://scenes/shot3d.tscn" if args.contains("sahne=3d") else MATCH_SCENE)
		get_tree().change_scene_to_file.call_deferred(target)
		return
	_build_ui()
	if not PlayerProfile.exists():
		_show_profile()
		return
	if not Career.exists():
		Career.new_career()
	_show_hub()


func _show_hub() -> void:
	profile_root.visible = false
	hub.visible = true
	_refresh()
	_next_event()


# ================================================================== Olaylar

func _next_event() -> void:
	var ev := Career.pop_event()
	if ev.is_empty():
		if Career.data.get("season_over", false):
			# Sezon kartları bitti, transfer seçilmedi: aynı kulüple yeni sezon.
			Career.start_next_season()
			_refresh()
			_next_event()
		return
	match String(ev.type):
		"welcome":
			_modal("KARİYER BAŞLIYOR", Career.data.club,
				"%s altyapısından yeni çıkan bir gençsin. Forma numaran %d.\n\nLig: %s. Bu ligde en önemli şey babanın desteği: kötü oynarsan sabrı tükenir. İyi bir sezon geçirirsen üst liglerden teklif gelebilir.\n\nHedef: Hiper Lig." % [
					Career.data.club, PlayerProfile.shirt_number, LeagueData.league_name(1)],
				[["Başla", ACCENT, _next_event]], TEXT)
		"father":
			var avg: float = ev.avg
			var bench := int(ev.get("bench", 0))
			var lines: Array = FATHER_GOOD
			var delta := 12
			var col := GOOD
			if avg < Career.BAD_RATING:
				lines = FATHER_BAD
				delta = -12
				col = BAD
			elif avg < Career.GOOD_RATING:
				lines = FATHER_MID
				delta = 3
				col = WARN
			# Yedek başlanan maçlar babayı daha az memnun eder (her biri +4 eksik).
			if delta > 0:
				delta = maxi(0, delta - 4 * bench)
			Career.change_father(delta)
			var said: String = lines[randi() % lines.size()]
			if bench > 0 and delta < 12 and avg >= Career.BAD_RATING:
				said += " Ama yedek kulübesinde oturduğunu görmek hoşuma gitmiyor."
			Career.log_line("Babam: \"%s\"" % said)
			_modal("BABAN", "\"%s\"" % said,
				"Son 3 maç ortalaman: %.1f%s\nBabanla ilişki: %s%d" % [avg, ("\nYedek başladığın maç: %d" % bench) if bench > 0 else "", "+" if delta > 0 else "", delta],
				[["Tamam", ACCENT, _next_event]], col)
			_refresh()
		"exam":
			_modal("BABAN", "\"Git sınava gir, memur ol.\"",
				"Beş maçtır kötüsün. Babanın sabrı tükendi: \"Bu iş olmuyor oğlum. Sınava gir, devlet kapısında düzenli bir hayatın olsun.\"",
				[["Sınava gir", BAD, _ending_exam], ["Futbola devam et", ACCENT, func() -> void:
					Career.change_father(-15)
					Career.data.bad_streak = 0
					Career.log_line("Babana rağmen futbola devam ettin.")
					_refresh()
					_next_event()],
				["Ek işe gir, 2 maç süre iste", WARN, func() -> void:
					Career.data.probation = Career.PROBATION_MATCHES
					Career.data.side_job = true
					Career.data.bad_streak = 0
					Career.log_line("Babana söz verdin: ek işe girdin, 2 maç süre aldın (puan 6'nın üstünde olmalı).")
					Career.save()
					_modal("BABAN", "\"Peki. İki maç daha.\"",
						"\"Ama şartım var: ek işte çalışacaksın ve önümüzdeki iki maçta 6'nın altında oynarsan sınava gireceksin. Başka şans yok.\"\n\nEk iş: her hafta +900 TL, enerji -8.",
						[["Söz veriyorum", ACCENT, func() -> void:
							_refresh()
							_next_event()]], WARN)]], BAD)
		"exam_forced":
			_modal("BABAN", "\"Söz verdin.\"",
				"İki maçlık süreyi tutturamadın. Baban kararlı: \"Sınava gireceksin. Bu sefer başka seçenek yok.\"",
				[["Sınava gir", BAD, _ending_exam]], BAD)
		"probation_ok":
			Career.change_father(5)
			_modal("BABAN", "\"Tamam, haklıymışsın.\"",
				"İki maçta da sözünü tuttun. Baban biraz yumuşadı: \"Devam et bakalım. Ama gözüm üstünde.\"\n\nBabanla ilişki +5",
				[["Devam", ACCENT, _next_event]], GOOD)
			_refresh()
		"season_end":
			_season_end_card(ev)
		"offers":
			_offers_card(ev)
		"team_activity":
			_modal("TAKIM ARKADAŞLARI", "Bu akşam %s var!" % String(ev.what),
				"Takım arkadaşların seni de çağırıyor: \"Gel, takım olarak kaynaşalım.\"\nKatılırsan ilişki +%d, gelmezsen -%d." % [Career.ACTIVITY_DELTA, Career.ACTIVITY_DELTA],
				[["Katıl", ACCENT, func() -> void:
					Career.answer_activity(true)
					Career.log_line("Takımla %s etkinliğine katıldın." % String(ev.what))
					_refresh()
					_next_event()],
				["Gelemem", SOFT_BUTTON, func() -> void:
					Career.answer_activity(false)
					Career.log_line("Takımın %s davetini reddettin." % String(ev.what))
					_refresh()
					_next_event()]], GOOD)
		"team_fight":
			Career.apply_fight()
			Career.log_line("Soyunma odasında takım arkadaşlarınla kavga ettin (enerji -%d)." % Career.FIGHT_ENERGY)
			_modal("SOYUNMA ODASI", "Kavga çıktı!",
				"Takım arkadaşlarınla aran çok bozuk. Antrenman sonrası tartışma büyüdü, itiş kakış oldu.\n\nEnerji -%d · Takım ilişkisi -2" % Career.FIGHT_ENERGY,
				[["Tamam", BAD, _next_event]], BAD)
			_refresh()
		"top":
			_modal("HEDEF TAMAM", LeagueData.league_name(LeagueData.TOP_TIER),
				"Zal Ligi'nden başlayan yolculuk en üst ligde! Artık %s formasıyla Hiper Lig'desin." % Career.data.club,
				[["Devam", ACCENT, _next_event]], GOOD)
		_:
			_life_event(ev)


# ================================================================== Hayat olayları

func _life_event(ev: Dictionary) -> void:
	var d: Dictionary = Career.data
	match String(ev.type):
		"intro":
			_intro_page(0)
		"rival":
			var my_avg := float(ev.avg)
			var his_avg := float(ev.his_avg)
			var msg := Story.rival_message(my_avg, his_avg, int(ev.his_goals))
			# Alışverişlerin: Behlül arabana, evine laf eder (ailene ev aldıysan takdir eder).
			var extra := Story.rival_possession_line()
			if extra != "":
				msg += " " + extra
			Career._post("@behlul_tilki", msg, "fan_bad", randi_range(2000, 25000))
			Career.save()
			var answers := [["\"Sahada konuşuruz.\" (sonraki maç moral +0,3)", ACCENT, func() -> void: _after_choice(Story.answer_rival("saha"))],
				["Laf sok (sosyal medya karışır)", BAD, func() -> void: _after_choice(Story.answer_rival("laf"))]]
			if Story.flex_level() >= 1:
				answers.append(["Arabanla / evinle hava at (Behlül 5 maç bozulur, %s +4)" % ("taraftar" if int(d.tier) >= 2 else "arkadaş"), WARN, func() -> void: _after_choice(Story.answer_rival("hava"))])
			answers.append(["Görmezden gel, antrenmana gömül", SOFT_BUTTON, func() -> void: _after_choice(Story.answer_rival("odak"))])
			_modal("BEHLÜL TİLKİ", "Yeni mesaj",
				"\"%s\"\n\nSon 5 maç ortalaman: %.1f · Golün: %d\nBehlül (%s, %s): ortalama %.1f · %d gol" % [msg, my_avg, int(ev.my_goals),
					Story.rival_club(), LeagueData.league_name(int(d.rival.tier)), his_avg, int(ev.his_goals)],
				answers, BAD,
				# Behlül önündeyse alay eder, sen öndeysen kıskanır.
				"behlul_iyi" if his_avg >= my_avg else "behlul_kotu")
		"press_race":
			var title_race := String(ev.race) == "title"
			var left := Career.rounds_total() - int(d.round)
			var pos_text := "%d. sıradasınız" % int(ev.pos)
			var question := ""
			if title_race:
				question = "Sezonun bitmesine %d hafta kaldı ve %s. Antrenman çıkışı muhabirler seni bekliyor:\n\n\"Şampiyonluk yarışında son düzlüğe girdiniz. Kupayı kaldırabilecek misiniz?\"" % [left, pos_text]
			else:
				question = "Sezonun bitmesine %d hafta kaldı ve %s, küme düşme hattındasınız. Antrenman çıkışı muhabirler seni bekliyor:\n\n\"Ligde kalabilecek misiniz? Taraftar endişeli.\"" % [left, pos_text]
			_modal("BASIN", "Şampiyonluk yarışı" if title_race else "Küme düşme hattı", question,
				[["\"Maç maç bakıyoruz.\" (takım +2)", ACCENT, func() -> void:
					d.team = clampi(int(d.team) + 2, 0, 100)
					Career._post("@spor_haber", "%s: \"Maç maç bakıyoruz, sonunu düşünmüyoruz.\"" % PlayerProfile.shirt_name, "fan", randi_range(500, 6000))
					_after_choice("Basına sakin konuştun (takım +2).")],
				["\"Kupayı kaldıracağız!\" (taraftar +4)" if title_race else "\"Bu takım düşmez!\" (taraftar +4)", WARN, func() -> void:
					d.fans = clampi(int(d.fans) + 4, 0, 100)
					Career._post("@spor_haber", "%s: \"%s\"" % [PlayerProfile.shirt_name, "Kupayı kaldıracağız, buna inanıyorum!" if title_race else "Bu takım düşmez, son maça kadar savaşacağız!"], "fan_good", randi_range(3000, 25000))
					_after_choice("Taraftara moral verdin (taraftar +4).")],
				["\"Rakiplerimiz bizden korksun.\" (taraftar +3, takım -2)" if title_race else "\"Yönetim gerekeni yapmadı.\" (hoca -4)", BAD, func() -> void:
					if title_race:
						d.fans = clampi(int(d.fans) + 3, 0, 100)
						d.team = clampi(int(d.team) - 2, 0, 100)
						Career._post("@spor_haber", "%s'dan rakiplere gözdağı: \"Bizden korksunlar!\"" % PlayerProfile.shirt_name, "fan", randi_range(5000, 30000))
						_after_choice("Rakiplere gözdağı verdin (taraftar +3, takım -2).")
					else:
						d.coach = clampi(int(d.coach) - 4, 0, 100)
						Career._post("@spor_haber", "%s yönetimi eleştirdi: \"Gerekeni yapmadılar.\"" % PlayerProfile.shirt_name, "fan_bad", randi_range(5000, 30000))
						_after_choice("Yönetimi eleştirdin (hoca -4).")]], TEXT)
		"press_title_won", "press_champion":
			var league := LeagueData.league_name(int(ev.get("tier", d.tier)))
			Career._post("@" + PlayerProfile.to_kit_letters(String(d.club)).to_lower().replace(" ", ""), "ŞAMPİYON! %s %s şampiyonu oldu! 🏆" % [d.club, league], "fan_good", randi_range(10000, 90000))
			d.fans = clampi(int(d.fans) + 8, 0, 100)
			d.father = clampi(int(d.father) + 8, 0, 100)
			Career.save()
			_modal("ŞAMPİYONLUK", "%s ŞAMPİYON!" % String(d.club).to_upper(),
				"Kupayı kaldırdınız! Soyunma odasında şampanyalar patlıyor, muhabirler etrafını sardı: \"Bu kupa kimin?\"",
				[["\"Bu kupa takımın, hocamızın.\"", ACCENT, func() -> void:
					d.team = clampi(int(d.team) + 5, 0, 100)
					d.coach = clampi(int(d.coach) + 5, 0, 100)
					Career._post("@spor_haber", "%s: \"Bu kupa takımın.\" Alçakgönüllü şampiyon!" % PlayerProfile.shirt_name, "fan_good", randi_range(5000, 40000))
					_after_choice("Şampiyonluğu takımına armağan ettin (takım +5, hoca +5).")],
				["\"Babama ve mahalleme!\"", WARN, func() -> void:
					d.father = clampi(int(d.father) + 10, 0, 100)
					Career._post("@spor_haber", "%s şampiyonluğu babasına adadı: \"Bir sezon dedi, bak ne oldu!\"" % PlayerProfile.shirt_name, "fan_good", randi_range(5000, 40000))
					_after_choice("Şampiyonluğu babana adadın (baba +10).")],
				["\"Behlül, bunu da izle!\"", BAD, func() -> void:
					d.rival.heat = int(d.rival.heat) + 2
					d.fans = clampi(int(d.fans) + 3, 0, 100)
					Career._post("@spor_haber", "%s kupayı kaldırırken eski arkadaşı %s'ye seslendi: \"Bunu da izle!\"" % [PlayerProfile.shirt_name, Story.RIVAL_SHIRT], "fan", randi_range(10000, 60000))
					_after_choice("Kupayı Behlül'e gösterdin (taraftar +3).")]], GOOD)
		"injury":
			_modal("SAKATLIK", "Sakatlandın!",
				"Maçta kötü bir hareket... Doktor: %d maç yoksun.\n\nSakatken maça çıkamazsın; fizyoterapiye para verirsen bir maç erken dönebilirsin." % int(ev.weeks),
				[["Tamam", BAD, _next_event]], BAD)
		"breakup":
			var nm := String(ev.get("name", ""))
			d.partner = -1
			d.partner_name = ""
			Career._post("@magazin_gundem", "%s ile %s yollarını ayırdı! Yakın çevresi \"ilgisizlik\" diyor." % [PlayerProfile.shirt_name, nm], "fan_bad", randi_range(3000, 30000))
			Career.save()
			_modal("SEVGİLİN", "%s seni terk etti" % nm,
				"\"Hiç vaktin yok, hep futbol...\" Ona zaman ayırmadın. Haber sosyal medyaya da düştü.",
				[["Tamam", BAD, _next_event]], BAD)
		"press":
			_modal("BASIN", "Mikrofon sende",
				"Maç sonrası muhabir soruyor: \"Bu sezon hedefin ne?\"",
				[["Mütevazı: \"Takım için çalışıyorum.\"", ACCENT, func() -> void:
					d.team = clampi(int(d.team) + 3, 0, 100)
					d.coach = clampi(int(d.coach) + 2, 0, 100)
					Career._post("@spor_haber", "%s: \"Takım için çalışıyorum, gerisi gelir.\"" % PlayerProfile.shirt_name, "fan_good", randi_range(500, 5000))
					_after_choice("Basına mütevazı konuştun (takım +3, hoca +2).")],
				["İddialı: \"Gol kralı olacağım.\"", WARN, func() -> void:
					d.fans = clampi(int(d.fans) + 4, 0, 100)
					d.coach = clampi(int(d.coach) - 1, 0, 100)
					Career._post("@spor_haber", "%s iddialı konuştu: \"Bu sezon gol kralı olacağım!\"" % PlayerProfile.shirt_name, "fan", randi_range(2000, 12000))
					_after_choice("Basına iddialı konuştun (taraftar +4, hoca -1).")],
				["Kışkırtıcı: \"Hoca beni hak ettiğim kadar oynatmıyor.\"", BAD, func() -> void:
					d.fans = clampi(int(d.fans) + 2, 0, 100)
					d.coach = clampi(int(d.coach) - 6, 0, 100)
					d.team = clampi(int(d.team) - 3, 0, 100)
					Career._post("@spor_haber", "BOMBA AÇIKLAMA! %s hocasını eleştirdi: \"Hak ettiğim kadar oynamıyorum.\"" % PlayerProfile.shirt_name, "fan_bad", randi_range(8000, 50000))
					_after_choice("Basında hocanı eleştirdin (hoca -6, takım -3, taraftar +2).")]], TEXT)
		"night_out":
			_modal("ARKADAŞLARIN", "Bu gece eğlence var!",
				"Eski arkadaşların seni çağırıyor: \"Hadi ya, bir gece bir şey olmaz!\"\nGidersen arkadaşlarınla aran iyileşir ama enerjin düşer; fotoğrafın sosyal medyaya düşebilir.",
				[["Git (arkadaş +6, enerji -20)", WARN, func() -> void:
					d.friends = clampi(int(d.friends) + 6, 0, 100)
					d.energy = maxi(0, int(d.energy) - 20)
					var line := "Arkadaşlarınla geceye çıktın."
					if randf() < 0.3:
						if int(d.tier) >= 2:
							d.coach = clampi(int(d.coach) - 6, 0, 100)
						else:
							d.father = clampi(int(d.father) - 6, 0, 100)
						if int(d.partner) >= 0:
							d.partner = clampi(int(d.partner) - 10, 0, 100)
						Career._post("@magazin_gundem", "%s maçtan önceki gece eğlencede görüntülendi!" % PlayerProfile.shirt_name, "fan_bad", randi_range(2000, 25000))
						line += " Fotoğrafın sosyal medyaya düştü! (%s -6)" % ("hoca" if int(d.tier) >= 2 else "baba")
					_after_choice(line)],
				["Gitme (arkadaş -6)", SOFT_BUTTON, func() -> void:
					d.friends = clampi(int(d.friends) - 6, 0, 100)
					_after_choice("Arkadaşlarının davetini geri çevirdin: \"Artık bizi takmıyorsun.\"")]], TEXT)
		"meet":
			var nm := String(ev.name)
			_modal("TANIŞMA", "%s ile tanıştın" % nm,
				"Bir arkadaşının doğum gününde %s ile tanıştın. Aranızda bir şey var gibi..." % nm,
				[["Çıkmaya başla", ACCENT, func() -> void:
					d.partner = 60
					d.partner_name = nm
					_after_choice("%s ile çıkmaya başladın. Ona vakit ayırmayı unutma!" % nm)],
				["Şimdi değil, futbola odaklanmalıyım", SOFT_BUTTON, func() -> void:
					_after_choice("%s ile tanıştın ama futbola odaklanmayı seçtin." % nm)]], GOOD)
		"sponsor_offer":
			var pay := int(ev.pay)
			_modal("SPONSORLUK", String(ev.brand),
				"%s seninle reklam anlaşması yapmak istiyor: maç başına %s TL. Karşılığında her 3 haftada bir çekime katılmalısın (haftalık planda \"Sponsor çekimi\"). İki çekimi kaçırırsan anlaşma biter." % [ev.brand, Career.money_text(pay)],
				[["Kabul et", ACCENT, func() -> void:
					d.sponsor = {"brand": ev.brand, "pay": pay, "weeks": 0, "owed": 0}
					Career._post("@" + PlayerProfile.shirt_name.to_lower(), "%s ailesine katıldığım için mutluyum! 🤝" % ev.brand, "fan_good", randi_range(2000, 20000))
					_after_choice("%s ile sponsorluk anlaşması imzaladın (%s TL / maç)." % [ev.brand, Career.money_text(pay)])],
				["Reddet", SOFT_BUTTON, func() -> void: _after_choice("%s teklifini reddettin." % ev.brand)]], GOOD)
		"sponsor_lost":
			_modal("SPONSORLUK", "Anlaşma bitti",
				"%s çekimlere gelmediğin için anlaşmayı feshetti." % ev.brand, [["Tamam", BAD, _next_event]], BAD)
		"agent_offer":
			_modal("MENAJER", "Menajer teklifi",
				"Tanınmış bir menajer seni temsil etmek istiyor. Maç ücretinin %%%d'ini alır; karşılığında transfer teklifleri ve sponsor anlaşmaları %%%d daha yüksek gelir, bir teklif daha bulur." % [int(Life.AGENT_COMMISSION * 100), int((Life.AGENT_WAGE_BONUS - 1.0) * 100)],
				[["Anlaş", ACCENT, func() -> void:
					d.agent = true
					_after_choice("Bir menajerle anlaştın.")],
				["Kendi işimi kendim yaparım", SOFT_BUTTON, func() -> void: _after_choice("Menajer teklifini reddettin.")]], TEXT)
		"autograph":
			if int(d.tier) >= 2:
				d.fans = clampi(int(d.fans) + 2, 0, 100)
			else:
				d.father = clampi(int(d.father) + 2, 0, 100)
			Career._post("@mahalle_haber", "Mahallenin çocukları %s'yu sokakta görünce imza kuyruğu oluştu 😄" % PlayerProfile.shirt_name, "fan_good", randi_range(100, 3000))
			Career.save()
			_modal("MAHALLE", "İmza kuyruğu!", "Sokakta çocuklar etrafını sardı, hepsine imza verdin. %s +2" % ("Taraftar" if int(d.tier) >= 2 else "Baban gururlandı:"),
				[["Güzel", ACCENT, _next_event]], GOOD)
			_refresh()
		"charity":
			var amount := Life.charity_amount()
			_modal("BAĞIŞ", "Yardım kampanyası",
				"Mahalledeki okulun spor salonu için yardım toplanıyor. %s TL bağış yapar mısın?" % Career.money_text(amount),
				[["Bağış yap", ACCENT, func() -> void:
					if Life.spend(amount):
						d.fans = clampi(int(d.fans) + 4, 0, 100)
						d.father = clampi(int(d.father) + 3, 0, 100)
						Career._post("@mahalle_haber", "%s okul spor salonu için bağış yaptı. Teşekkürler! 👏" % PlayerProfile.shirt_name, "fan_good", randi_range(500, 8000))
						_after_choice("Okul spor salonuna bağış yaptın.")
					else:
						_after_choice("Bağış yapacak paran yoktu.")],
				["Şimdi olmaz", SOFT_BUTTON, func() -> void: _after_choice("Bağış kampanyasına katılmadın.")]], GOOD)
		"wedding":
			_modal("AİLE", "Kuzeninin düğünü",
				"Kuzenin bu hafta sonu evleniyor, bütün aile orada olacak. Ama maça az kaldı...",
				[["Git (enerji -10, baba +4)", ACCENT, func() -> void:
					d.energy = maxi(0, int(d.energy) - 10)
					d.father = clampi(int(d.father) + 4, 0, 100)
					_after_choice("Kuzeninin düğününe gittin, halay başını kimseye bırakmadın.")],
				["Gitme (baba -4)", SOFT_BUTTON, func() -> void:
					d.father = clampi(int(d.father) - 4, 0, 100)
					_after_choice("Düğüne gitmedin; baban kırıldı.")]], TEXT)
		_:
			if String(ev.type).begins_with("st_"):
				_story_event(ev)
			else:
				_next_event()


func _intro_page(i: int) -> void:
	var pages := Story.intro_pages()
	if i >= pages.size():
		_next_event()
		return
	var page: Array = pages[i]
	_modal("BÖLÜM %d / %d" % [i + 1, pages.size()], page[0], page[1],
		[["Devam" if i < pages.size() - 1 else "Başla", ACCENT, _intro_page.bind(i + 1)]], TEXT,
		String(INTRO_PORTRAITS.get(String(Story.INTRO[i][0]), "")))


func _after_choice(line: String) -> void:
	Career.log_line(line)
	_refresh()
	_next_event()


func _season_end_card(ev: Dictionary) -> void:
	var tier: int = int(ev.tier)
	var stay := int(ev.get("stay_wage", 0))
	var text := "%s %d. sırada bitirdi (%d takım).\n\nSezon ortalaman: %.1f\nGol: %d   Asist: %d" % [
		Career.data.club, int(ev.pos), int(ev.teams), float(ev.avg), int(ev.goals), int(ev.assists)]
	var moves := String(ev.get("club_moves", ""))
	if moves == "up":
		text += "\n\nKulübün %s'e yükseldi!" % LeagueData.league_name(tier + 1)
	elif moves == "down":
		text += "\n\nKulübün %s'e düştü." % LeagueData.league_name(tier - 1)
	if stay > 0:
		text += "\n\nKulübünde kalırsan yeni ücretin: %s TL / maç (%s)." % [Career.money_text(stay),
			"küme düşme: -%30" if moves == "down" else "+%15"]
	if ev.has("top_scorer"):
		var ts: Array = ev.top_scorer
		var ta: Array = ev.top_assist
		text += "\n\nGol kralı: %s (%s) %d%s\nAsist kralı: %s (%s) %d%s" % [ts[0], ts[1], int(ts[2]), "  ← SEN!" if ts[3] == "me" else "",
			ta[0], ta[1], int(ta[2]), "  ← SEN!" if ta[3] == "me" else ""]
	if ev.has("rival"):
		var rv: Array = ev.rival
		text += "\n\nBehlül Tilki (%s, %s): %d gol, %d asist, ortalama %.1f" % [rv[0], LeagueData.league_name(int(rv[1])), int(rv[2]), int(rv[3]), float(rv[4])]
	if int(ev.pos) == 1:
		text = "ŞAMPİYON!\n\n" + text
	_modal("SEZON BİTTİ", "%d–%d sezonu" % [int(Career.data.season), int(Career.data.season) + 1], text,
		[["Devam", ACCENT, _next_event]], TEXT)


func _offers_card(ev: Dictionary) -> void:
	var tier: int = int(ev.tier)
	var buttons := []
	var lines := []
	for o: Array in ev.offers:
		var c: String = o[0]
		var w := int(o[1])
		buttons.append(["%s · %s TL" % [c, Career.money_text(w)], ClubData.primary(c), _choose_offer.bind(c, tier, w)])
		lines.append("%s (geçen sezon %d.) → %s TL / maç" % [c, int(o[2]), Career.money_text(w)])
	buttons.append(["Kulübümde kalıyorum · %s TL" % Career.money_text(int(ev.get("stay_wage", 0))), SOFT_BUTTON, _next_event])
	_modal("TRANSFER TEKLİFİ", LeagueData.league_name(tier),
		"İyi sezonun gözden kaçmadı. Teklif edilen maç ücretleri kulübün geçen sezonki sırasına ve senin performansına göre:\n\n%s\n\nTransfer olursan forma numaranı sen seçersin." % "\n".join(lines),
		buttons, GOOD)


func _choose_offer(club: String, tier: int, wage := 0) -> void:
	modal.visible = false
	var picker := ShirtNumberPicker.new()
	picker.club = club
	var taken := [1]
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	taken.append_array(ClubData.random_numbers(16, [1], rng))
	picker.taken = taken
	ui.add_child(picker)
	picker.number_chosen.connect(func(_n: int) -> void:
		picker.queue_free()
		# Kalan olaylar (ör. ikinci teklif kartı) atlanır.
		Career.data.events = []
		Career.start_next_season(club, tier, wage)
		_refresh()
		_next_event())


func _ending_exam() -> void:
	modal.visible = false
	hub.visible = false
	var name := PlayerProfile.full_name()
	Career.erase()
	PlayerProfile.erase()
	_modal("KARİYER BİTTİ", "Futbol sana göre değildi.",
		"%s sınavı kazandı ve memur oldu. Sabah 8, akşam 5; maaş her ay yatıyor, düzenli bir hayatın oldu.\n\nYıllar sonra bir akşam, televizyonda Behlül Tilki'nin Hiper Lig'de şampiyonluk golünü attığını izledin. Tribünler onun adını haykırıyordu. Kumandayı sıktın; içinden \"o ben olabilirdim\" geçti. Kıskançlıkla televizyonu kapattın..." % name,
		[["Yeni kariyer", ACCENT, func() -> void:
			modal.visible = false
			_show_profile()]], MUTED)


# ================================================================== Düğmeler

const COACH_LINES := [
	"Antrenmanlarda yoksun, sahada yoksun. Bu hafta kadroda da yoksun.",
	"Benim takımımda kafası başka yerde olan oynamaz.",
	"Formayı hak etmek lazım evlat. Şu an hak etmiyorsun.",
]


func _on_play() -> void:
	if Career.next_fixture().is_empty():
		return
	if Life.is_injured():
		var price := Life.physio_price()
		_modal("SAKATLIK", "Sakatsın (%d maç)" % int(Career.data.injury),
			"Bu hafta oynayamazsın. Fizyoterapiye %s TL verirsen iyileşme bir maç kısalır." % Career.money_text(price),
			[["Fizyoterapi (%s TL)" % Career.money_text(price), ACCENT, func() -> void:
				if Life.spend(price):
					Career.data.injury = int(Career.data.injury) - 1
					Career.log_line("Fizyoterapiye gittin, iyileşme hızlandı.")
					Career.save()
				_refresh()],
			["Bu hafta dinlen", SOFT_BUTTON, func() -> void:
				var r := Career.injured_week()
				_refresh()
				_modal("MAÇ SONUCU", "%s %d - %d %s" % [Career.data.club, int(r[0]), int(r[1]), r[2]],
					"Sakat olduğun için maçı evden izledin.", [["Tamam", ACCENT, _next_event]], TEXT)]], BAD)
		return
	if Career.coach_drops():
		var said: String = COACH_LINES[randi() % COACH_LINES.size()]
		_modal("TEKNİK DİREKTÖR", "Kadroda yoksun",
			"Hocayla aran çok kötü (%d). Maç kadrosunu açıkladı, adın yok.\n\n\"%s\"\n\nNe yapacaksın?" % [int(Career.data.coach), said],
			[["Sessizce çalış (hoca +8)", ACCENT, _skip_match.bind(true)],
			["Basına konuş (hoca -5, taraftar +3)", BAD, _skip_match.bind(false)]], BAD)
		return
	var why := Story.important_match()
	if why != "":
		_pre_match_press(why)
		return
	_go_match({})


func _go_match(extra: Dictionary) -> void:
	Career.prepare_match()
	if extra.has("morale_add"):
		Career.pending.morale = float(Career.pending.morale) + float(extra.morale_add)
	if extra.has("opp_boost"):
		Career.pending.opp_boost = float(extra.opp_boost)
	get_tree().change_scene_to_file(MATCH_SCENE)


## Önemli maçtan önce basın: verilen cevap maça ve sosyal medyaya yansır.
func _pre_match_press(why: String) -> void:
	var g := Career.next_fixture()
	var opp: String = g[1] if g[0] == Career.data.club else g[0]
	var heads := {
		"rival": "Behlül derbisi",
		"top": "Zirve maçı",
		"title": "Şampiyonluk yolunda",
		"relegation": "Küme düşme hattında",
	}
	var q := {
		"rival": "\"Çocukluk arkadaşın Behlül Tilki karşında. Ona mesajın var mı?\"",
		"top": "\"%s ile zirve maçı. Ne bekliyorsun?\"" % opp,
		"title": "\"Şampiyonluk için kritik maç. Kazanabilecek misiniz?\"",
		"relegation": "\"Ligde kalmak için bu maç şart. Takım hazır mı?\"",
	}
	_modal("MAÇ ÖNCESİ BASIN", heads[why], "%s karşısında önemli maç. Muhabir soruyor: %s" % [opp, q[why]],
		[["Mütevazı: \"Saygı duyuyoruz, hedef 3 puan.\" (takım +2)", ACCENT, func() -> void:
			_go_match(Story.pre_match_answer("mutevazi", why))],
		["İddialı: \"Kazanacağız, söz!\" (moral +0,2; kaybedersen taraftar -4)", WARN, func() -> void:
			_go_match(Story.pre_match_answer("iddiali", why))],
		["Kışkırtıcı: \"Rakibi umursamıyoruz.\" (taraftar +3, rakip hırslanır)", BAD, func() -> void:
			_go_match(Story.pre_match_answer("kiskirtici", why))]], TEXT)


func _skip_match(work: bool) -> void:
	var r := Career.skip_match(work)
	Career.log_line("Hoca seni kadroya almadı. %s" % ("Sessizce çalıştın." if work else "Basına konuştun: \"Hak ettiğim süreyi almıyorum.\""))
	_refresh()
	_modal("MAÇ SONUCU", "%s %d - %d %s" % [Career.data.club, int(r[0]), int(r[1]), r[2]],
		"Maçı tribünden izledin. Dinlendin, enerjin arttı.", [["Tamam", ACCENT, _next_event]], TEXT)


func _on_social() -> void:
	_open_sheet("Sosyal medya")
	var posts := Career.social()
	if posts.is_empty():
		var l := _label(27, MUTED, 0)
		l.text = "Henüz gönderi yok. İlk maçından sonra burada sonuçları ve taraftar yorumlarını göreceksin."
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = 100
		sheet_list.add_child(l)
		return
	for post: Dictionary in posts:
		var card := PanelContainer.new()
		var kind := String(post.kind)
		var bg := Color.WHITE
		if kind == "fan_good":
			bg = Color("e8f4ec")
		elif kind == "fan_bad":
			bg = Color("f8e7e4")
		elif kind == "result" or kind == "league":
			bg = Color("eef0f4")
		card.add_theme_stylebox_override("panel", _panel_style(bg, 18, 18))
		var c := VBoxContainer.new()
		c.add_theme_constant_override("separation", 6)
		card.add_child(c)
		var head := HBoxContainer.new()
		c.add_child(head)
		var who := _label(25, TEXT, 0)
		who.text = String(post.author)
		who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_child(who)
		var when := _label(22, MUTED, 0)
		when.text = Career.date_text(int(post.get("date", Career.data.date)), false)
		head.add_child(when)
		var body := _label(27, TEXT, 0)
		body.text = String(post.text)
		body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.custom_minimum_size.x = 100
		c.add_child(body)
		var likes := _label(22, MUTED, 0)
		likes.text = "♥ %d" % int(post.likes)
		c.add_child(likes)
		sheet_list.add_child(card)


func _on_shop() -> void:
	_open_sheet("Market")
	var price := Career.drink_price()
	var row := _card_row(Life.recovery_name(), "+%d enerji · %s TL" % [Career.DRINK_ENERGY, Career.money_text(price)])
	var buy := _button("Al", ACCENT, 30, 80)
	buy.custom_minimum_size.x = 150
	buy.disabled = int(Career.data.money) < price or int(Career.data.energy) >= 100
	buy.pressed.connect(func() -> void:
		if Career.buy_drink():
			Career.log_line("%s: +%d enerji." % [Life.recovery_name(), Career.DRINK_ENERGY])
		_refresh()
		_on_shop())
	row.add_child(buy)
	sheet_list.add_child(row)
	var note := _label(26, MUTED, 0)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size.x = 100
	note.text = "Her maç enerjinin üçte birini götürür; içecek almazsan üç maçta sıfırlanır. Enerjin üçte bire inince (%d ve altı) hoca seni yedek başlatır, 60. dakikada oyuna girersin." % Career.BENCH_ENERGY
	sheet_list.add_child(note)


func _on_table() -> void:
	_open_sheet("Puan durumu · %s" % LeagueData.league_name(int(Career.data.tier)))
	var head := _table_row("#", "Takım", "O", "AV", "P", MUTED, false)
	sheet_list.add_child(head)
	var rows := Career.standings()
	for i in rows.size():
		var nm: String = rows[i][0]
		var r: Dictionary = rows[i][1]
		var col := TEXT
		if i < 2 and int(Career.data.tier) < LeagueData.TOP_TIER:
			col = GOOD
		elif i >= rows.size() - 2 and int(Career.data.tier) > 1:
			col = BAD
		var gd := int(r.gf) - int(r.ga)
		sheet_list.add_child(_table_row(str(i + 1), nm, str(int(r.p)), ("+" if gd > 0 else "") + str(gd), str(int(r.pts)), col, nm == Career.data.club))


func _on_fixtures() -> void:
	_open_sheet("Fikstür · %d–%d" % [int(Career.data.season), int(Career.data.season) + 1])
	var fx: Array = Career.data.fixtures
	var dates: Array = Career.data.round_dates
	for r in fx.size():
		for g: Array in fx[r]:
			if g[0] != Career.data.club and g[1] != Career.data.club:
				continue
			var home: bool = g[0] == Career.data.club
			var opp: String = g[1] if home else g[0]
			var l := _label(27, TEXT if r >= int(Career.data.round) else MUTED, 0)
			l.text = "%d. hafta · %s\n%s %s" % [r + 1, Career.date_text(int(dates[r]), false), "İç saha:" if home else "Deplasman:", opp]
			if r == int(Career.data.round):
				l.label_settings.font_color = ACCENT
			sheet_list.add_child(l)


## Geliştirme kısayolları: sezon oynamadan yeni bölümleri görmek için.
func _on_week() -> void:
	_open_sheet("Hafta planı · eylem hakkı %d/%d" % [Life.actions_left(), Life.ACTIONS_PER_WEEK])
	var d: Dictionary = Career.data
	var none := Life.actions_left() <= 0
	if none:
		_sheet_note("Bu haftaki eylem hakların bitti. Maça çıkınca yenilenir.")
	# Antrenman yalnız oynanarak yapılır (sahada 5 deneme, başarıya göre gelişme).
	_sheet_head("Antrenman · oyna (enerji -%d, başarıya göre +4'e kadar)" % Life.EXTRA_TRAIN_ENERGY)
	for a: String in Life.ATTRS:
		_sheet_button("%s antrenmanı (%d)" % [Life.ATTR_NAMES[a], roundi(Life.attr(a))], none, func() -> void:
			if Life.start_extra(a):
				Career.training = {"attr": a}
				get_tree().change_scene_to_file("res://scenes/training.tscn"))
	_sheet_head("Hayat")
	_sheet_button("Dinlen (enerji +%d)" % Life.REST_ENERGY, none, func() -> void:
		Life.rest()
		Career.log_line("Dinlendin.")
		_refresh()
		_on_week())
	if Life.has_extra("ciftlik"):
		_sheet_button("Çiftlikte doğada dinlen (enerji +%d, moral +0,1)" % Life.NATURE_ENERGY, none, func() -> void:
			Life.nature_rest()
			Career.log_line("Çiftlikte doğada dinlendin.")
			_refresh()
			_on_week())
	_sheet_button("Ailenle vakit geçir (baba +%d)" % (7 if String(Career.data.vehicle) == "suv" else 5), none, func() -> void:
		Life.family_time()
		Career.log_line("Ailenle vakit geçirdin.")
		_refresh()
		_on_week())
	_sheet_button("Arkadaşlarınla buluş (arkadaş +8, enerji -%d)" % Life.FRIENDS_ENERGY, none, func() -> void:
		Life.friends_time()
		Career.log_line("Arkadaşlarınla buluştun.")
		_refresh()
		_on_week())
	if int(d.partner) >= 0:
		_sheet_button("%s ile vakit geçir (sevgili +12)" % d.partner_name, none, func() -> void:
			Life.partner_time()
			Career.log_line("%s ile vakit geçirdin." % d.partner_name)
			_refresh()
			_on_week())
	if not (d.sponsor as Dictionary).is_empty():
		_sheet_button("Sponsor çekimi: %s (borç %d)" % [d.sponsor.brand, int(d.sponsor.owed)], none, func() -> void:
			Life.sponsor_shoot()
			Career.log_line("%s reklam çekimine katıldın." % d.sponsor.brand)
			_refresh()
			_on_week())
	_sheet_head("Ek iş (yalnız Zal Ligi)")
	for job: String in Life.SIDE_JOBS:
		var j: Array = Life.SIDE_JOBS[job]
		_sheet_button("%s (+%s TL, enerji -%d)" % [j[0], Career.money_text(int(j[1])), int(j[2])], none and Life.side_job_allowed(), func() -> void:
			if not Life.side_job_allowed():
				_show_tab("mac")
				_modal("EK İŞ", "Artık profesyonel bir futbolcusun",
					"Garsonluk, kuryelik geride kaldı. Kulübünle profesyonel sözleşmen var; ek işte çalışman yasak ve gerek de yok.",
					[["Tamam", ACCENT, func() -> void: pass]], GOOD)
				return
			var got := Life.side_job(job)
			Career.log_line("%s: +%s TL." % [j[0], Career.money_text(got)])
			_refresh()
			_on_week())


func _on_life() -> void:
	_open_sheet("Yaşam")
	var d: Dictionary = Career.data
	_sheet_head("Özellikler")
	for a: String in Life.ATTRS:
		sheet_list.add_child(_value_row(Life.ATTR_NAMES[a], roundi(Life.attr(a))))
	_sheet_head("İlişkiler")
	sheet_list.add_child(_value_row("Baban", int(d.father)))
	sheet_list.add_child(_value_row("Arkadaşların", int(d.friends)))
	if int(d.partner) >= 0:
		sheet_list.add_child(_value_row("Sevgilin (%s)" % d.partner_name, int(d.partner)))
	else:
		_sheet_note("Sevgilin yok.")
	_sheet_note("Haftalık sabit gider: %s TL (kira, ulaşım%s)" % [Career.money_text(Life.weekly_costs()), ", menajer" if d.agent else ""])
	if Life.is_injured():
		_sheet_note("Sakatsın: %d maç yoksun." % int(d.injury))
	_sheet_note("Menajer: %s" % ("var (maç ücretinin %%%d'i)" % int(Life.AGENT_COMMISSION * 100) if d.agent else "yok"))
	if not (d.sponsor as Dictionary).is_empty():
		_sheet_note("Sponsor: %s · %s TL / maç · çekim borcu %d" % [d.sponsor.brand, Career.money_text(int(d.sponsor.pay)), int(d.sponsor.owed)])


## Hayat → Alışveriş: üstte kategoriler (Ev, Araç, Sağlık, Aile, Keyif), altında
## solda küçük görselli liste. Görsel assets/shop/<anahtar>.png; yoksa yer tutucu.
func _on_property() -> void:
	_open_sheet("Alışveriş")
	var d: Dictionary = Career.data
	Life.ensure()
	_sheet_note("Paran: %s TL · Haftalık sabit gider: %s TL" % [Career.money_text(int(d.money)), Career.money_text(Life.weekly_costs())])
	var chips := HBoxContainer.new()
	chips.add_theme_constant_override("separation", 8)
	sheet_list.add_child(chips)
	for cat: Array in SHOP_CATS:
		var on := String(cat[0]) == shop_cat
		var b := _button(String(cat[1]), ACCENT if on else SOFT_BUTTON.lerp(ACCENT, 0.12), 22, 56, Color.WHITE if on else TEXT)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var cid := String(cat[0])
		b.pressed.connect(func() -> void:
			shop_cat = cid
			_on_property())
		chips.add_child(b)
	for item: Dictionary in _shop_items(shop_cat):
		sheet_list.add_child(_shop_row(item))


## Kategorideki ürünler: {key, img, title, note, price, state, action}
## state: "current" (kullanıyorsun), "owned" (sahipsin, seçilebilir), "buy", "done" (bir kez alınır, alındı)
func _shop_items(cat: String) -> Array:
	var d: Dictionary = Career.data
	var out := []
	match cat:
		"ev":
			for key: String in Life.HOMES:
				var h: Array = Life.HOMES[key]
				var owned: bool = (d.owned_homes as Array).has(key) or (int(h[1]) == 0 and int(h[2]) == 0)
				var price := ""
				if int(h[1]) > 0:
					price = "Kira %s TL/hafta" % Career.money_text(int(h[1]))
				elif not owned:
					price = "%s TL" % Career.money_text(int(h[2]))
				out.append({"img": "ev_" + key.replace("+", "_"), "title": String(h[0]),
					"note": "%s Dinlenme +%d." % [Life.HOME_NOTES.get(key, ""), int(h[3])], "price": price,
					"state": "current" if String(d.home) == key else ("owned" if owned or int(h[1]) > 0 else "buy"),
					"action": func() -> void: Career.log_line(Life.set_home(key))})
			out.append({"img": "ev_aile_evi", "title": "Ailene ev al", "note": "Baban 100'e çıkar, Behlül bile takdir eder.",
				"price": "%s TL" % Career.money_text(Life.PARENTS_HOUSE_PRICE), "state": "done" if d.parents_house else "buy",
				"action": func() -> void: Career.log_line(Life.buy_parents_house())})
			for key: String in ["yazlik", "ciftlik"]:
				out.append(_extra_item(key))
		"arac":
			for key: String in Life.VEHICLES:
				var v: Array = Life.VEHICLES[key]
				var owned: bool = (d.owned_vehicles as Array).has(key) or int(v[1]) == 0
				var price := "%s TL" % Career.money_text(int(v[1])) if not owned else ""
				if int(v[2]) > 0:
					price += ("%sGider %s TL/hafta" % [" · " if price != "" else "", Career.money_text(int(v[2]))])
				out.append({"img": "arac_" + key, "title": String(v[0]), "note": String(Life.VEHICLE_NOTES.get(key, "")), "price": price,
					"state": "current" if String(d.vehicle) == key else ("owned" if owned else "buy"),
					"action": func() -> void: Career.log_line(Life.set_vehicle(key))})
		_:
			for key: String in Life.EXTRAS:
				if String(Life.EXTRAS[key][3]) == cat:
					out.append(_extra_item(key))
	return out


func _extra_item(key: String) -> Dictionary:
	var e: Array = Life.EXTRAS[key]
	var owned := Life.has_extra(key)
	var price := ""
	if int(e[1]) > 0:
		price = "%s TL" % Career.money_text(int(e[1]))
	if int(e[2]) > 0:
		price += ("%s%s TL/hafta" % [" · " if price != "" else "", Career.money_text(int(e[2]))])
	var cancel := owned and int(e[1]) == 0 and int(e[2]) > 0
	return {"img": "ex_" + key, "title": String(e[0]), "note": String(e[4]), "price": price,
		"state": "cancel" if cancel else ("done" if owned else "buy"),
		"action": func() -> void: Career.log_line(Life.buy_extra(key))}


## Liste satırı: solda küçük görsel, ortada ad/etki/fiyat, sağda düğme.
func _shop_row(item: Dictionary) -> PanelContainer:
	var state := String(item.state)
	var card := PanelContainer.new()
	var sb := _panel_style(Color.WHITE, 18, 12, true)
	if state == "current":
		sb.border_color = ACCENT
		sb.set_border_width_all(4)
	card.add_theme_stylebox_override("panel", sb)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	card.add_child(row)
	row.add_child(_shop_image(String(item.img), String(item.title)))
	var mid := VBoxContainer.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.add_theme_constant_override("separation", 2)
	mid.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(mid)
	var t := _label(25, TEXT, 0)
	t.label_settings.font = BOLD_FONT
	t.text = String(item.title)
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t.custom_minimum_size.x = 100
	mid.add_child(t)
	var n := _label(20, MUTED, 0)
	n.text = String(item.note)
	n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	n.custom_minimum_size.x = 100
	mid.add_child(n)
	if String(item.price) != "":
		var pl := _label(21, ACCENT, 0)
		pl.text = String(item.price)
		pl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		pl.custom_minimum_size.x = 100
		mid.add_child(pl)
	var text := "Al"
	var col_b := ACCENT
	var fc := Color.WHITE
	var disabled := false
	match state:
		"current":
			text = "Kullanılıyor"
			disabled = true
		"owned":
			text = "Seç"
			col_b = SOFT_BUTTON
			fc = TEXT
		"done":
			text = "Sende"
			disabled = true
		"cancel":
			text = "İptal"
			col_b = SOFT_BUTTON
			fc = TEXT
	var b := _button(text, col_b, 21, 56, fc)
	b.custom_minimum_size.x = 128
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.disabled = disabled
	var cb: Callable = item.action
	b.pressed.connect(func() -> void:
		cb.call()
		_refresh()
		_on_property())
	row.add_child(b)
	return card


func _shop_image(key: String, title: String) -> Control:
	var path := "res://assets/shop/%s.png" % key
	if ResourceLoader.exists(path):
		var tr := TextureRect.new()
		tr.texture = load(path)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tr.custom_minimum_size = Vector2(SHOP_IMG, SHOP_IMG)
		tr.clip_contents = true
		return tr
	# Yer tutucu: kategori renginde düz alan ve ürünün adı.
	var ph := PanelContainer.new()
	ph.custom_minimum_size = Vector2(SHOP_IMG, SHOP_IMG)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("efebe3").lerp(ACCENT, 0.18)
	sb.set_corner_radius_all(14)
	ph.add_theme_stylebox_override("panel", sb)
	var l := _label(18, ACCENT.darkened(0.2), 0)
	l.label_settings.font = BOLD_FONT
	l.text = title
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	ph.add_child(l)
	return ph


func _on_invest() -> void:
	_open_sheet("Yatırım")
	if int(Career.data.tier) < Life.INVEST_FROM_TIER:
		_sheet_note("Yatırım 2. Lig'den itibaren açılır. Önce kariyerine odaklan!")
		return
	var d: Dictionary = Career.data
	_sheet_note("Nakit: %s TL · Yatırımların: %s TL\nGetiriler her hafta (maçtan sonra) işlenir. Mevduat güvenli (yıllık ~%%40), altın ve borsa inip çıkar." % [Career.money_text(int(d.money)), Career.money_text(Life.invest_total())])
	for k: String in Life.INVESTMENTS:
		var spec: Array = Life.INVESTMENTS[k]
		_sheet_head("%s · %s TL" % [spec[0], Career.money_text(int(float(d.invest[k])))])
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		for amt: int in [10000, 100000, 1000000]:
			var b := _button("+%s" % Career.money_text(amt), SOFT_BUTTON, 24, 70, TEXT)
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.disabled = int(d.money) < amt
			b.pressed.connect(func() -> void:
				Life.deposit(k, amt)
				_refresh()
				_on_invest())
			row.add_child(b)
		var w := _button("Çek", ACCENT, 24, 70)
		w.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		w.disabled = float(d.invest[k]) <= 0.0
		w.pressed.connect(func() -> void:
			var got := Life.withdraw(k)
			Career.log_line("%s: %s TL çektin." % [spec[0], Career.money_text(got)])
			_refresh()
			_on_invest())
		row.add_child(w)
		sheet_list.add_child(row)
	var flats: Array = d.rental_flats
	_sheet_head("Kiralık daire yatırımı · %d daire" % flats.size())
	_sheet_note("Daire %s TL; haftalık %s TL kira getirir, değeri yavaşça artar (satışta %%3 masraf)." % [Career.money_text(Life.RENTAL_FLAT_PRICE), Career.money_text(Life.RENTAL_FLAT_RENT)])
	_sheet_button("Daire al (%s TL)" % Career.money_text(Life.RENTAL_FLAT_PRICE), int(d.money) < Life.RENTAL_FLAT_PRICE, func() -> void:
		if Life.buy_rental_flat():
			Career.log_line("Kiraya vermek için daire aldın.")
		_refresh()
		_on_invest())
	if not flats.is_empty():
		_sheet_button("Bir daire sat (~%s TL)" % Career.money_text(int(float(flats[-1].value) * 0.97)), false, func() -> void:
			var got := Life.sell_rental_flat()
			Career.log_line("Daireni %s TL'ye sattın." % Career.money_text(got))
			_refresh()
			_on_invest())


func _on_kings() -> void:
	_open_sheet("Krallık · %s" % LeagueData.league_name(int(Career.data.tier)))
	for kind: String in ["goals", "assists"]:
		_sheet_head("Gol krallığı" if kind == "goals" else "Asist krallığı")
		var rows := Story.leaders(kind)
		# İlk 10; sen ve Behlül listede gerisindeyseniz yine görünürsünüz.
		for i in rows.size():
			var r: Array = rows[i]
			if i >= 10 and r[3] == "":
				continue
			var col := ACCENT if r[3] == "me" else (BAD if r[3] == "rival" else TEXT)
			sheet_list.add_child(_table_row(str(i + 1), "%s · %s" % [r[0], r[1]], "", "", str(int(r[2])), col, r[3] == "me"))
	if int(Career.data.rival.tier) != int(Career.data.tier):
		_sheet_note("Behlül Tilki başka ligde (%s, %s): %d gol, %d asist." % [Story.rival_club(), LeagueData.league_name(int(Career.data.rival.tier)), int(Career.data.rival.goals), int(Career.data.rival.assists)])


## Yayın sürümünde Test menüsü: web adresine "?test" eklenirse açılır (telefonda test için).
func _test_flag() -> bool:
	var args := " ".join(OS.get_cmdline_user_args())
	if OS.has_feature("web"):
		var query: Variant = JavaScriptBridge.eval("window.location.search", true)
		if query is String:
			args += " " + (query as String)
	return args.contains("test")


func _sheet_head(text: String) -> void:
	var l := _label(28, ACCENT, 0)
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 100
	sheet_list.add_child(l)


func _sheet_note(text: String) -> void:
	var l := _label(24, MUTED, 0)
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 100
	sheet_list.add_child(l)


func _sheet_button(text: String, disabled: bool, cb: Callable) -> void:
	var b := _button(text, SOFT_BUTTON, 24, 72, TEXT)
	b.disabled = disabled
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.pressed.connect(cb)
	sheet_list.add_child(b)


func _value_row(title: String, value: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var l := _label(25, TEXT, 0)
	l.text = title
	l.custom_minimum_size.x = 250
	row.add_child(l)
	var bar := _progress()
	bar.value = value
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tint_bar(bar, value)
	row.add_child(bar)
	var v := _label(25, MUTED, 0)
	v.text = str(value)
	v.custom_minimum_size.x = 50
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(v)
	return row


func _on_test() -> void:
	_open_sheet("Test (yalnız geliştirme)")
	var actions := [
		["Sezonu iyi bitir → teklif / transfer", func() -> void: Career.debug_finish_season(7.9)],
		["Sezonu kötü bitir", func() -> void: Career.debug_finish_season(5.4)],
		["3. Lig'e geç (takım / taraftar / hoca barları)", func() -> void: Career.debug_jump(2)],
		["Hiper Lig'e geç", func() -> void: Career.debug_jump(5)],
		["Zal Ligi'ne dön (baba barı)", func() -> void: Career.debug_jump(1)],
		["3 maç oyna, iyi (puan ~7,8)", func() -> void: Career.debug_sim_matches(3, 7.8)],
		["3 maç oyna, orta (puan ~7,0)", func() -> void: Career.debug_sim_matches(3, 7.0)],
		["3 maç oyna, kötü (puan ~5,2)", func() -> void: Career.debug_sim_matches(3, 5.2)],
		["Enerjiyi 34 yap (yedek başlama)", func() -> void:
			Career.data.energy = Career.BENCH_ENERGY
			Career.save()],
		["Enerjiyi 100 yap", func() -> void:
			Career.data.energy = 100
			Career.save()],
		["Takım ilişkisi 75 (aktivite, çok pozisyon)", func() -> void:
			Career.data.team = 75
			Career.save()],
		["Takım ilişkisi 25 (kavga, az pozisyon)", func() -> void:
			Career.data.team = 25
			Career.save()],
		["Hoca ilişkisi 75 (duran toplar)", func() -> void:
			Career.data.coach = 75
			Career.save()],
		["Hoca ilişkisi 20 (kadroya almaz)", func() -> void:
			Career.data.coach = 20
			Career.save()],
		["Taraftar 80 (övgü) / 20 (eleştiri)", func() -> void:
			Career.data.fans = 20 if int(Career.data.fans) >= 50 else 80
			Career.save()],
		["Takım aktivitesi daveti", func() -> void: Career.debug_event("team_activity")],
		["Çalım / koşu denemesi (yeni)", func() -> void: get_tree().change_scene_to_file("res://scenes/dribble.tscn")],
		["Hikâye: babanın kaseti", func() -> void: StoryEvents.debug("st_father_video")],
		["Hikâye: Behlül sakatlandı", func() -> void: StoryEvents.debug("st_rival_injury")],
		["Hikâye: hocanın testi", func() -> void: StoryEvents.debug("st_coach_test")],
		["Hikâye: kaptanlık", func() -> void: StoryEvents.debug("st_captain")],
		["Hikâye: şike teklifi", func() -> void: StoryEvents.debug("st_fixing")],
		["Hikâye: şike yakalandı (kariyer biter)", func() -> void: StoryEvents.debug("st_fixing_caught")],
		["Hikâye: taraftar pankartı", func() -> void: StoryEvents.debug("st_banner")],
		["Hikâye: babanın borcu", func() -> void: StoryEvents.debug("st_father_debt")],
		["Hikâye: sevgilinin ailesi", func() -> void: StoryEvents.debug("st_partner_family")],
		["Hikâye: Avrupa söylentisi", func() -> void: StoryEvents.debug("st_europe_rumor")],
		["Hikâye: mahalle sahası", func() -> void: StoryEvents.debug("st_pitch")],
		["Hikâye: doktorun uyarısı", func() -> void: StoryEvents.debug("st_doctor")],
		["Hikâye: Behlül'le canlı yayın", func() -> void: StoryEvents.debug("st_live_show")],
		["3 maç oyna, 6,5 (form yedekliği)", func() -> void: Career.debug_sim_matches(3, 6.5)],
		["Takımla kavga", func() -> void: Career.debug_event("team_fight")],
		["Açılış senaryosu", func() -> void: Career.debug_event("intro")],
		["Behlül mesajı", func() -> void:
			Career._push_event({"type": "rival", "avg": Career._last_avg(5), "his_avg": Story.rival_avg(),
				"his_goals": int(Career.data.rival.goals), "my_goals": int(Career.data.season_goals)})],
		["Maç öncesi basın (sonraki maç)", func() -> void:
			# Kartı hemen açar; cevap verince maça gidilir.
			if not Career.next_fixture().is_empty():
				Career.data.press_round = -1
				_pre_match_press("top")],
		["Şampiyonluk yarışı basını", func() -> void:
			Career._push_event({"type": "press_race", "race": "title", "pos": 2})],
		["Şampiyonluk kutlaması", func() -> void:
			Career._push_event({"type": "press_champion", "tier": int(Career.data.tier)})],
		["Sakatlan (2 maç)", func() -> void:
			Career.data.injury = 2
			Career.debug_event("injury")],
		["Sınav ekranı (ek iş seçeneğiyle)", func() -> void: Career.debug_event("exam")],
		["Basın", func() -> void: Career.debug_event("press")],
		["Gece daveti", func() -> void: Career.debug_event("night_out")],
		["Biriyle tanış", func() -> void: Career.debug_event("meet")],
		["Sponsor teklifi", func() -> void: Career.debug_event("sponsor_offer")],
		["Menajer teklifi", func() -> void: Career.debug_event("agent_offer")],
		["Düğün / bağış / imza", func() -> void:
			Career.debug_event(["wedding", "charity", "autograph"][randi() % 3])],
		["Para +1.000.000 TL", func() -> void:
			Career.data.money = int(Career.data.money) + 1000000
			Career.save()],
		["Para +10.000 TL", func() -> void:
			Career.data.money = int(Career.data.money) + 10000
			Career.save()],
		["Baba konuşması: iyi", func() -> void: Career.debug_event("father_good")],
		["Baba konuşması: kötü", func() -> void: Career.debug_event("father_bad")],
		["Baba konuşması: 2 maç yedek", func() -> void: Career.debug_event("father_bench")],
		["Memurluk sınavı ekranı", func() -> void: Career.debug_event("exam")],
		["Kariyeri sıfırla (oyuncu kalır)", func() -> void:
			Career.erase()
			Career.new_career()],
	]
	for a: Array in actions:
		var b := _button(a[0], SOFT_BUTTON, 27, 80, TEXT)
		var cb: Callable = a[1]
		b.pressed.connect(func() -> void:
			_show_tab("mac")
			cb.call()
			_refresh()
			_next_event())
		sheet_list.add_child(b)


# ================================================================== Ekranı yenile

func _refresh() -> void:
	if Career.data.is_empty():
		return
	var d: Dictionary = Career.data
	var tier: int = int(d.tier)
	date_label.text = Career.date_text(int(d.date))
	window_label.visible = Career.transfer_window_open(int(d.date))
	league_label.text = "%s · %d–%d" % [LeagueData.league_name(tier), int(d.season), int(d.season) + 1]
	club_label.text = d.club
	_apply_theme(String(d.club))
	# Ana sayfada son gelişmeler (son 3 satır).
	for c in news_box.get_children():
		c.queue_free()
	var log_lines: Array = d.get("log", [])
	for i in mini(3, log_lines.size()):
		var nl := _label(23, TEXT, 0)
		nl.text = "• " + str(log_lines[i])
		nl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		nl.custom_minimum_size.x = 100
		news_box.add_child(nl)
	if log_lines.is_empty():
		var el := _label(23, MUTED, 0)
		el.text = "Henüz bir gelişme yok."
		news_box.add_child(el)
	player_label.text = "%d %s · %s" % [PlayerProfile.shirt_number, PlayerProfile.shirt_name, PlayerProfile.full_name()]
	money_label.text = "%s TL" % _money(int(d.money))
	energy_bar.value = int(d.energy)
	energy_label.text = "Enerji %d" % int(d.energy)
	_tint_bar(energy_bar, int(d.energy))
	# İlişki barları: Zal Ligi'nde yalnız baba; üst liglerde takım, taraftar, hoca.
	for c in bars_box.get_children():
		c.queue_free()
	if tier == 1:
		_add_bar("Baban", int(d.father))
	else:
		_add_bar("Takım arkadaşları", int(d.team))
		_add_bar("Taraftar", int(d.fans))
		_add_bar("Teknik direktör", int(d.coach))
	# Sıradaki maç
	var g := Career.next_fixture()
	if g.is_empty():
		next_title.text = "Sezon bitti"
		next_teams.text = ""
		next_info.text = ""
		play_button.disabled = true
	else:
		var home: bool = g[0] == d.club
		var opp: String = g[1] if home else g[0]
		next_title.text = "SIRADAKİ MAÇ · %d. HAFTA / %d" % [int(d.round) + 1, Career.rounds_total()]
		next_teams.text = "%s · %s" % [opp, "İç saha" if home else "Deplasman"]
		next_teams.label_settings.font_color = ClubData.primary(opp)
		var played := not (d.ratings as Array).is_empty() or int(d.round) > 0
		var pos := ("%d." % Career.position_of(d.club)) if played else "-"
		next_info.text = "%s · Sıran: %s · Ortalaman: %s" % [Career.date_text(Career.next_match_date(), false), pos,
			"%.1f" % Career.season_avg() if not (d.ratings as Array).is_empty() else "-"]
		play_button.disabled = false
		if Life.is_injured():
			next_info.text += "\nSakatsın: %d maç yoksun." % int(d.injury)
		match Career.bench_reason():
			"energy":
				next_info.text += "\nEnerjin düşük: içecek almazsan yedek başlarsın."
			"form":
				next_info.text += "\nSon 3 maç ortalaman %.1f (7,0 altı): hoca seni yedek başlatacak. Girersen 7 ve üstü oyna, yerini geri al." % Career.form_avg()
		if int(d.get("xi_guarantee", 0)) > 0:
			next_info.text += "\nHoca sana güveniyor: %d maç ilk on birdesin." % int(d.xi_guarantee)


## Arayüz kulübün renklerini alır: üst kart kulüp renginde, ana düğmeler kulübün
## koyu renginde, zemin ve menü düğmeleri kulüp rengine hafif çalar.
func _apply_theme(club: String) -> void:
	var cols := ClubData.colors(club)
	var p: Color = cols[0]
	var s: Color = cols[1]
	# Vurgu rengi: kulübün ana rengi (çok açıksa, ör. beyaz, ikinci renk);
	# beyaz yazı okunsun diye gerekirse koyulaştırılır.
	var acc := p if p.get_luminance() < 0.75 else s
	if acc.get_luminance() >= 0.75:
		acc = p.darkened(0.5)
	for i in 8:
		if acc.get_luminance() <= 0.45:
			break
		acc = acc.darkened(0.15)
	ACCENT = acc
	bg_rect.color = BG.lerp(p, 0.14)
	# Üst kart: kulübün ana rengi, yazılar ona göre açık/koyu.
	var head := _panel_style(p, 26, 22, true)
	head.border_color = s
	head.set_border_width_all(3)
	top_panel.add_theme_stylebox_override("panel", head)
	var ink := ClubData.text_color(p)
	var soft := Color(ink, 0.75)
	for l: Label in [league_label, club_label, player_label, money_label, window_label]:
		l.label_settings.font_color = ink
	date_label.label_settings.font_color = soft
	energy_label.label_settings.font_color = soft
	(club_stripes.get_child(0) as ColorRect).color = s
	(club_stripes.get_child(1) as ColorRect).color = ink
	_restyle_button(play_button, ACCENT, Color.WHITE)
	# Alt alanlar: kartlar açık zeminde, üst kenarı kulüp renginde; başlıklar kulüp renginde.
	var card_bg := PANEL.lerp(p, 0.05)
	for c: PanelContainer in home_cards + [sheet_panel]:
		var sb := _panel_style(card_bg, 22, 20, true)
		sb.border_color = ACCENT
		sb.border_width_top = 7
		c.add_theme_stylebox_override("panel", sb)
	for l: Label in home_heads:
		l.label_settings.font_color = ACCENT
	next_title.label_settings.font_color = ACCENT
	sheet_title.label_settings.font_color = ACCENT.darkened(0.1)
	_style_tabs()
	if current_tab != "mac" and SUB_TABS.has(current_tab):
		var sid: String = current_sub.get(current_tab, "")
		var i := 0
		for st: Array in SUB_TABS[current_tab]:
			if i < sub_row.get_child_count():
				var b := sub_row.get_child(i) as Button
				if b != null and not b.is_queued_for_deletion():
					var on := String(st[0]) == sid
					_restyle_button(b, ACCENT if on else SOFT_BUTTON.lerp(ACCENT, 0.12), Color.WHITE if on else TEXT)
			i += 1


## İlişki barlarının oyuna etkisi (Durum sayfasında gösterilir).
func _relation_notes() -> Array:
	var d: Dictionary = Career.data
	var notes := []
	if int(d.tier) == 1:
		return notes
	if int(d.team) >= Career.TEAM_MORE_BALL:
		notes.append("Takım topu sana arıyor: maçta daha çok pozisyon.")
	elif int(d.team) <= Career.TEAM_LESS_BALL:
		notes.append("Takım sana pas vermekte isteksiz: daha az pozisyon.")
	if int(d.coach) >= Career.COACH_GOOD:
		notes.append("Duran toplar sende.")
	elif int(d.coach) < Career.COACH_BAD:
		notes.append("Hoca seni kadroya almıyor!")
	return notes


## Durum: ana ekrandan taşınan ayrıntılar. Kaydırma gerektirmesin diye
## haberlerden yalnız son birkaçı gösterilir.
const STATUS_NEWS := 4

func _on_status() -> void:
	var d: Dictionary = Career.data
	var tier: int = int(d.tier)
	_open_sheet("Durum")
	_sheet_head("Özellikler")
	for a: String in Life.ATTRS:
		sheet_list.add_child(_value_row(Life.ATTR_NAMES[a], roundi(Life.attr(a))))
	_sheet_note("Maç ücreti: %s TL · Eylem hakkı: %d/%d" % [Career.money_text(int(d.get("wage", Career.WAGE[tier]))), Life.actions_left(), Life.ACTIONS_PER_WEEK])
	var notes := _relation_notes()
	if not notes.is_empty():
		_sheet_head("Takımdaki yerin")
		_sheet_note("\n".join(notes))
	if d.has("rival"):
		_sheet_head("Rakibin")
		_sheet_note("Behlül Tilki · %s (%s) · %d gol · ort. %.1f" % [Story.rival_club(), LeagueData.league_name(int(d.rival.tier)), int(d.rival.goals), Story.rival_avg()])
	var news: Array = d.log
	if not news.is_empty():
		_sheet_head("Son gelişmeler")
		for i in mini(STATUS_NEWS, news.size()):
			_sheet_note("• " + str(news[i]))
	# Test menüsü yalnız geliştirme sürümünde (mağaza sürümünde görünmez).
	if OS.is_debug_build() or _test_flag():
		_sheet_button("Test menüsü (yalnız geliştirme)", false, _on_test)


func _spacer() -> Control:
	var s := Control.new()
	s.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return s


func _add_bar(title: String, value: int) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	var l := _label(26, TEXT, 0)
	l.text = title
	l.custom_minimum_size.x = 250
	row.add_child(l)
	var bar := _progress()
	bar.value = value
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tint_bar(bar, value)
	row.add_child(bar)
	var v := _label(26, MUTED, 0)
	v.text = str(value)
	v.custom_minimum_size.x = 50
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(v)
	bars_box.add_child(row)


func _tint_bar(bar: ProgressBar, value: int) -> void:
	var fill := _panel_style(GOOD if value >= 60 else (WARN if value >= 30 else BAD), 10, 0)
	bar.add_theme_stylebox_override("fill", fill)


func _money(v: int) -> String:
	var s := str(absi(v))
	var out := ""
	while s.length() > 3:
		out = "." + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if v < 0 else "") + s + out


# ================================================================== Oyuncu oluşturma

func _show_profile() -> void:
	hub.visible = false
	profile_root.visible = true
	first_edit.text = ""
	last_edit.text = ""
	shirt_edit.text = ""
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
	PlayerProfile.shirt_number = 0          # yeni kariyer: numara rastgele verilir
	PlayerProfile.save_profile(first, last, shirt_name)
	Career.new_career()
	_show_hub()


# ================================================================== Arayüz

func _build_ui() -> void:
	ui = CanvasLayer.new()
	add_child(ui)
	var bg := ColorRect.new()
	bg.color = BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.add_child(bg)
	bg_rect = bg

	# Kök: üst kart, sayfa alanı, alt sekme çubuğu, (ileride) reklam alanı.
	var root := VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 0)
	ui.add_child(root)
	hub = root

	var top_margin := MarginContainer.new()
	for side: String in ["left", "right"]:
		top_margin.add_theme_constant_override("margin_" + side, 24)
	top_margin.add_theme_constant_override("margin_top", 24 + int(_safe_top_inset()))
	top_margin.add_theme_constant_override("margin_bottom", 14)
	root.add_child(top_margin)

	# --- Üst: tarih, lig, kulüp (kulüp renginde) ---
	var top := PanelContainer.new()
	top.add_theme_stylebox_override("panel", _panel_style(PANEL, 26, 22, true))
	top_margin.add_child(top)
	top_panel = top
	var tc := VBoxContainer.new()
	tc.add_theme_constant_override("separation", 4)
	top.add_child(tc)
	var date_row := HBoxContainer.new()
	tc.add_child(date_row)
	date_label = _label(25, MUTED, 0)
	date_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	date_row.add_child(date_label)
	window_label = _label(22, ACCENT, 0)
	window_label.text = "Transfer dönemi açık"
	date_row.add_child(window_label)
	league_label = _label(26, TEXT, 0)
	tc.add_child(league_label)
	club_label = _label(44, TEXT, 0)
	club_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	club_label.custom_minimum_size.x = 100
	tc.add_child(club_label)
	club_stripes = _stripes()
	tc.add_child(club_stripes)
	player_label = _label(26, TEXT, 0)
	tc.add_child(player_label)
	var money_row := HBoxContainer.new()
	money_row.add_theme_constant_override("separation", 14)
	tc.add_child(money_row)
	money_label = _label(27, GOOD, 0)
	money_label.custom_minimum_size.x = 230
	money_row.add_child(money_label)
	energy_bar = _progress()
	energy_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	money_row.add_child(energy_bar)
	energy_label = _label(24, MUTED, 0)
	energy_label.custom_minimum_size.x = 130
	energy_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	money_row.add_child(energy_label)

	# --- Sayfa alanı: ana sayfa (maç) ya da sekme sayfası ---
	var content := MarginContainer.new()
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for side: String in ["left", "right"]:
		content.add_theme_constant_override("margin_" + side, 24)
	content.add_theme_constant_override("margin_bottom", 16)
	root.add_child(content)

	home_page = VBoxContainer.new()
	home_page.add_theme_constant_override("separation", 16)
	content.add_child(home_page)

	# Sıradaki maç
	var nm := PanelContainer.new()
	home_cards.append(nm)
	home_page.add_child(nm)
	var nc := VBoxContainer.new()
	nc.add_theme_constant_override("separation", 8)
	nm.add_child(nc)
	next_title = _label(23, ACCENT, 0)
	nc.add_child(next_title)
	next_teams = _label(36, TEXT, 0)
	next_teams.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	next_teams.custom_minimum_size.x = 100
	nc.add_child(next_teams)
	next_info = _label(24, MUTED, 0)
	next_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	next_info.custom_minimum_size.x = 100
	nc.add_child(next_info)
	play_button = _button("MAÇA ÇIK", ACCENT, 40, 100)
	play_button.pressed.connect(_on_play)
	nc.add_child(play_button)

	# İlişkiler
	var rel := PanelContainer.new()
	home_cards.append(rel)
	home_page.add_child(rel)
	var rc := VBoxContainer.new()
	rc.add_theme_constant_override("separation", 8)
	rel.add_child(rc)
	var rt := _label(23, ACCENT, 0)
	rt.text = "İLİŞKİLER"
	rc.add_child(rt)
	home_heads.append(rt)
	bars_box = VBoxContainer.new()
	bars_box.add_theme_constant_override("separation", 8)
	rc.add_child(bars_box)

	# Son gelişmeler (son 3 satır)
	var news := PanelContainer.new()
	news.size_flags_vertical = Control.SIZE_EXPAND_FILL
	home_cards.append(news)
	home_page.add_child(news)
	var nwc := VBoxContainer.new()
	nwc.add_theme_constant_override("separation", 6)
	news.add_child(nwc)
	var nt := _label(23, ACCENT, 0)
	nt.text = "SON GELİŞMELER"
	nwc.add_child(nt)
	home_heads.append(nt)
	news_box = VBoxContainer.new()
	news_box.add_theme_constant_override("separation", 6)
	nwc.add_child(news_box)

	_build_sheet(content)

	# --- Alt sekme çubuğu ---
	tab_bar = PanelContainer.new()
	root.add_child(tab_bar)
	var tabs_row := HBoxContainer.new()
	tabs_row.add_theme_constant_override("separation", 0)
	tab_bar.add_child(tabs_row)
	for t: Array in TABS:
		var b := Button.new()
		b.text = String(t[1])
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 104)
		b.add_theme_font_override("font", BOLD_FONT)
		b.add_theme_font_size_override("font_size", 27)
		var id := String(t[0])
		b.pressed.connect(func() -> void: _show_tab(id))
		tabs_row.add_child(b)
		tab_buttons[id] = b
	# İleride banner reklam bu alana gelecek (sekme çubuğunun altı). Şimdilik boş.
	ad_slot = Control.new()
	ad_slot.custom_minimum_size = Vector2(0, 0)
	root.add_child(ad_slot)
	# Telefonun alt güvenli alanı (hareket çubuğu) için pay.
	var bottom_pad := ColorRect.new()
	bottom_pad.custom_minimum_size = Vector2(0, _safe_bottom_inset())
	root.add_child(bottom_pad)
	tab_bottom = bottom_pad

	_build_modal()
	_build_profile_ui()
	_show_tab("mac")


## Sekme sayfası: üstte alt sekmeler (varsa), başlık, kaydırılabilir liste.
func _build_sheet(parent: Control) -> void:
	sheet = VBoxContainer.new()
	sheet.add_theme_constant_override("separation", 12)
	sheet.visible = false
	parent.add_child(sheet)
	sub_row = HBoxContainer.new()
	sub_row.add_theme_constant_override("separation", 8)
	sheet.add_child(sub_row)
	sheet_title = _label(34, TEXT, 0)
	sheet_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sheet_title.custom_minimum_size.x = 100
	sheet.add_child(sheet_title)
	var p := PanelContainer.new()
	p.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sheet.add_child(p)
	sheet_panel = p
	var s := ScrollContainer.new()
	s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	p.add_child(s)
	sheet_scroll = s
	sheet_list = VBoxContainer.new()
	sheet_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sheet_list.add_theme_constant_override("separation", 12)
	s.add_child(sheet_list)


func _open_sheet(title: String) -> void:
	sheet_title.text = title
	for ch in sheet_list.get_children():
		ch.queue_free()
	sheet_scroll.scroll_vertical = 0
	home_page.visible = false
	sheet.visible = true


## Alt sekme çubuğu: Maç (ana sayfa), Lig, Hafta, Hayat, Sosyal.
func _show_tab(id: String) -> void:
	current_tab = id
	for ch in sub_row.get_children():
		sub_row.remove_child(ch)
		ch.queue_free()
	_style_tabs()
	if id == "mac":
		sheet.visible = false
		home_page.visible = true
		return
	var subs: Array = SUB_TABS.get(id, [])
	sub_row.visible = subs.size() > 1
	if subs.is_empty():
		return
	var first: String = current_sub.get(id, String(subs[0][0]))
	for st: Array in subs:
		var sid := String(st[0])
		var b := _button(String(st[1]), SOFT_BUTTON, 22 if subs.size() > 4 else 24, 62, TEXT)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func() -> void: _open_sub(id, sid))
		sub_row.add_child(b)
	_open_sub(id, first)


func _open_sub(tab: String, sid: String) -> void:
	current_sub[tab] = sid
	var i := 0
	for st: Array in SUB_TABS[tab]:
		if i < sub_row.get_child_count():
			var b := sub_row.get_child(i) as Button
			if b != null and not b.is_queued_for_deletion():
				var on := String(st[0]) == sid
				_restyle_button(b, ACCENT if on else SOFT_BUTTON.lerp(ACCENT, 0.12), Color.WHITE if on else TEXT)
		i += 1
	match sid:
		"puan": _on_table()
		"fikstur": _on_fixtures()
		"krallik": _on_kings()
		"hafta": _on_week()
		"durum": _on_status()
		"yasam": _on_life()
		"mulk": _on_property()
		"market": _on_shop()
		"yatirim": _on_invest()
		"sosyal": _on_social()


func _style_tabs() -> void:
	if tab_bar == null:
		return
	var bar_col := ClubData.primary(String(Career.data.club)) if not Career.data.is_empty() else ACCENT
	var dark := bar_col.darkened(0.25) if bar_col.get_luminance() > 0.2 else bar_col.lightened(0.12)
	var sb := StyleBoxFlat.new()
	sb.bg_color = dark
	sb.set_content_margin_all(0)
	tab_bar.add_theme_stylebox_override("panel", sb)
	(tab_bottom as ColorRect).color = dark
	var ink := ClubData.text_color(dark)
	for id: String in tab_buttons:
		var b: Button = tab_buttons[id]
		var on := id == current_tab
		var st := StyleBoxFlat.new()
		st.bg_color = bar_col if on else dark
		st.border_color = ClubData.secondary(String(Career.data.club)) if not Career.data.is_empty() else Color.WHITE
		st.border_width_top = 8 if on else 0
		for key: String in ["normal", "hover", "pressed"]:
			b.add_theme_stylebox_override(key, st)
		b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		var fc := ClubData.text_color(bar_col) if on else Color(ink, 0.7)
		for c: String in ["font_color", "font_hover_color", "font_pressed_color"]:
			b.add_theme_color_override(c, fc)


func _table_row(pos: String, team: String, p: String, gd: String, pts: String, col: Color, bold: bool) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var size := 27 if bold else 25
	for item: Array in [[pos, 50, false], [team, 0, true], [p, 50, false], [gd, 70, false], [pts, 60, false]]:
		var l := _label(size, col, 0)
		l.text = item[0]
		if item[2]:
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			l.clip_text = true
			l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		else:
			l.custom_minimum_size.x = item[1]
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		if bold:
			l.label_settings.font_color = ACCENT
		row.add_child(l)
	# Sağdaki sayı kaydırma çubuğunun altında kalmasın.
	var pad := Control.new()
	pad.custom_minimum_size.x = 18
	row.add_child(pad)
	return row


func _card_row(title: String, sub: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	var c := VBoxContainer.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(c)
	var t := _label(32, TEXT, 0)
	t.text = title
	c.add_child(t)
	var s := _label(25, MUTED, 0)
	s.text = sub
	c.add_child(s)
	return row


func _build_modal() -> void:
	modal = ColorRect.new()
	modal.color = Color(0, 0, 0, 0.5)
	modal.set_anchors_preset(Control.PRESET_FULL_RECT)
	modal.mouse_filter = Control.MOUSE_FILTER_STOP
	modal.visible = false
	ui.add_child(modal)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	modal.add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(640, 0)
	panel.add_theme_stylebox_override("panel", _panel_style(PANEL, 32, 36, true))
	center.add_child(panel)
	modal_panel = panel
	# Kişi portresi: kartın sağ üst köşesine taşar, içerikte yer kaplamaz.
	modal_portrait = TextureRect.new()
	modal_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	modal_portrait.stretch_mode = TextureRect.STRETCH_SCALE
	modal_portrait.size = Vector2(PORTRAIT_SIZE, PORTRAIT_SIZE)
	modal_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/portrait_circle.gdshader")
	modal_portrait.material = mat
	modal_portrait.visible = false
	modal.add_child(modal_portrait)
	panel.resized.connect(_place_portrait)
	# Uzun kartlar (basın, teklifler) ekrana sığmazsa kart içi kaydırılır.
	modal_scroll = ScrollContainer.new()
	modal_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(modal_scroll)
	var c := VBoxContainer.new()
	c.custom_minimum_size.x = 560
	c.add_theme_constant_override("separation", 18)
	modal_scroll.add_child(c)
	modal_box = c
	modal_kicker = _label(28, MUTED, 0)
	modal_kicker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	c.add_child(modal_kicker)
	modal_title = _label(44, TEXT, 0)
	modal_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	modal_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	modal_title.custom_minimum_size.x = 540
	c.add_child(modal_title)
	modal_text = _label(29, TEXT, 0)
	modal_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	modal_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	modal_text.custom_minimum_size.x = 540
	c.add_child(modal_text)
	modal_buttons = VBoxContainer.new()
	modal_buttons.add_theme_constant_override("separation", 12)
	c.add_child(modal_buttons)


## buttons: [[yazı, renk, Callable], ...]
## portrait: assets/portraits içindeki ad; boşsa kart başlığından (KICKER_PORTRAITS) seçilir.
func _modal(kicker: String, title: String, text: String, buttons: Array, title_color: Color, portrait := "") -> void:
	modal_kicker.text = kicker
	modal_kicker.label_settings.font_color = ACCENT
	var panel_style := _panel_style(PANEL, 32, 36, true)
	panel_style.border_color = ACCENT
	panel_style.border_width_top = 10
	modal_panel.add_theme_stylebox_override("panel", panel_style)
	if portrait == "":
		portrait = String(KICKER_PORTRAITS.get(kicker, ""))
		if kicker == "MAHALLE":
			portrait = "taraftar" if int(Career.data.get("tier", 1)) >= 2 else "baba"
		# Yüz ifadesi kartın tonundan: iyi haber gülen, kötü haber kızgın/üzgün yüz.
		if portrait != "":
			if title_color == GOOD:
				portrait += "_iyi"
			elif title_color == BAD:
				portrait += "_kotu"
	_set_portrait(portrait)
	modal_title.text = title
	modal_title.label_settings.font_color = title_color
	modal_text.text = text
	for ch in modal_buttons.get_children():
		ch.queue_free()
	for b: Array in buttons:
		var col: Color = b[1]
		var long := String(b[0]).length() > 28
		var btn := _button(b[0], col, 28 if long else 34, 88, ClubData.text_color(col))
		# Uzun cevaplar alt satıra geçer (basın kartı ekrandan taşmasın).
		btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		btn.custom_minimum_size.x = 540
		var cb: Callable = b[2]
		btn.pressed.connect(func() -> void:
			modal.visible = false
			cb.call())
		modal_buttons.add_child(btn)
	# Kartın yüksekliği: içerik kadar, en fazla ekranın 160 px eksiği.
	var max_h := get_viewport().get_visible_rect().size.y - 160.0
	modal_scroll.custom_minimum_size.y = minf(modal_box.get_combined_minimum_size().y, max_h)
	modal_scroll.scroll_vertical = 0
	_fit_modal.call_deferred(max_h)
	modal.visible = true
	modal.modulate.a = 0.0
	create_tween().tween_property(modal, "modulate:a", 1.0, 0.18)


## Düğmeler çizildikten sonra gerçek yüksekliğe göre kart boyunu düzelt.
func _fit_modal(max_h: float) -> void:
	await get_tree().process_frame
	modal_scroll.custom_minimum_size.y = minf(modal_box.get_combined_minimum_size().y, max_h)
	await get_tree().process_frame
	_place_portrait()


## pname: "baba", "baba_iyi", "baba_kotu"... İfadeli hali yoksa nötr portre kullanılır.
func _set_portrait(pname: String) -> void:
	var tex: Texture2D = _portrait_tex(pname)
	if tex == null and (pname.ends_with("_iyi") or pname.ends_with("_kotu")):
		tex = _portrait_tex(pname.get_slice("_", 0))
	_show_portrait_tex(tex)


func _portrait_tex(pname: String) -> Texture2D:
	if pname == "":
		return null
	if not portrait_cache.has(pname):
		var path := PORTRAIT_DIR % pname
		portrait_cache[pname] = load(path) if ResourceLoader.exists(path) else null
	return portrait_cache[pname]


func _show_portrait_tex(tex: Texture2D) -> void:
	modal_portrait.texture = tex
	modal_portrait.visible = tex != null
	# Portre varken başlık bir miktar aşağıdan başlar (portreyle çakışmasın).
	modal_kicker.custom_minimum_size.y = 70.0 if tex != null else 0.0
	if tex != null:
		(modal_portrait.material as ShaderMaterial).set_shader_parameter("ring_color", ACCENT)
		_place_portrait()


## Portre kartın sağ üst köşesinde: dörtte biri kartın üstüne taşar.
func _place_portrait() -> void:
	if modal_portrait == null or not modal_portrait.visible:
		return
	var r := modal_panel.get_global_rect()
	var view := get_viewport().get_visible_rect().size
	var pos := Vector2(r.end.x - PORTRAIT_SIZE + 22.0, r.position.y - PORTRAIT_SIZE * 0.3)
	pos.x = minf(pos.x, view.x - PORTRAIT_SIZE - 6.0)
	pos.y = maxf(pos.y, _safe_top_inset() + 6.0)
	modal_portrait.global_position = pos


func _build_profile_ui() -> void:
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 48)
	margin.add_theme_constant_override("margin_top", 120 + int(_safe_top_inset()))
	margin.visible = false
	ui.add_child(margin)
	profile_root = margin
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 22)
	margin.add_child(col)
	var title := _label(52, TEXT, 0)
	title.text = "Oyuncunu oluştur"
	col.add_child(title)
	var sub := _label(29, MUTED, 0)
	sub.text = "Zal Ligi'nde bir kulübe yeni katılan bir gençsin; forma numaran kulüp tarafından verilir. Forma adın sırtında ve maç akışında görünür (yalnızca İngilizce harf)."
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


func _label(size: int, color: Color, outline: int) -> Label:
	var label := Label.new()
	var settings := LabelSettings.new()
	settings.font_size = size
	settings.font_color = color
	if size >= 32:
		settings.font = BOLD_FONT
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
	b.add_theme_font_override("font", BOLD_FONT)
	_restyle_button(b, color, font_color)
	return b


func _restyle_button(b: Button, color: Color, font_color: Color) -> void:
	b.add_theme_stylebox_override("normal", _panel_style(color, 22, 12))
	b.add_theme_stylebox_override("hover", _panel_style(color.lightened(0.08), 22, 12))
	b.add_theme_stylebox_override("pressed", _panel_style(color.darkened(0.12), 22, 12))
	b.add_theme_stylebox_override("disabled", _panel_style(color.lerp(BG, 0.6), 22, 12))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	for c: String in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(c, font_color)
	b.add_theme_color_override("font_disabled_color", font_color.lerp(BG, 0.5))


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


func _progress() -> ProgressBar:
	var bar := ProgressBar.new()
	bar.min_value = 0
	bar.max_value = 100
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 22)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.add_theme_stylebox_override("background", _panel_style(SOFT_BUTTON, 10, 0))
	bar.add_theme_stylebox_override("fill", _panel_style(GOOD, 10, 0))
	return bar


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


## Telefonun alt hareket çubuğu payı (sekme çubuğunun altında kalır).
func _safe_bottom_inset() -> float:
	if not OS.has_feature("mobile"):
		return 0.0
	var win := DisplayServer.window_get_size()
	if win.y <= 0:
		return 0.0
	var safe := DisplayServer.get_display_safe_area()
	var bottom := float(win.y) - float(safe.position.y + safe.size.y)
	return maxf(0.0, bottom) * get_viewport().get_visible_rect().size.y / float(win.y)


func _safe_top_inset() -> float:
	if not OS.has_feature("mobile"):
		return 0.0
	var win := DisplayServer.window_get_size()
	if win.y <= 0:
		return 0.0
	var safe := DisplayServer.get_display_safe_area()
	return maxf(0.0, float(safe.position.y)) * get_viewport().get_visible_rect().size.y / float(win.y)


# ================================================================== Hikâye olayları

func _story_event(ev: Dictionary) -> void:
	var d: Dictionary = Career.data
	StoryEvents.ensure()
	match String(ev.type):
		"st_father_video":
			_modal("BABAN", "Eski bir kaset",
				"Baban akşam yemeğinden sonra tozlu bir video kaset çıkardı: kendi gençliğinde oynadığı amatör lig maçı. \"Ben buraya kadar gelebildim oğlum. Sen daha ileri git.\"",
				[["Birlikte izle (sonraki maç moral +0,2, baba +4)", ACCENT, func() -> void:
					StoryEvents.add_morale(0.2)
					StoryEvents.rel("father", 4)
					_after_choice("Babanla eski maçını izledin. Gözleri doldu: \"Sen yaparsın.\"")],
				["Şimdi vaktim yok (baba -5)", SOFT_BUTTON, func() -> void:
					StoryEvents.rel("father", -5)
					_after_choice("Babanın kasetini izlemedin. Sessizce kaldırdı.")]], GOOD)
		"st_rival_injury":
			_modal("BEHLÜL TİLKİ", "Behlül sakatlandı",
				"Haberlerde gördün: Behlül antrenmanda kötü düştü, birkaç hafta yok. Sosyal medyada herkes sana bakıyor; ne yazacaksın?",
				[["\"Geçmiş olsun kardeşim.\" (gerilim azalır, baba +2)", ACCENT, func() -> void:
					d.rival.heat = maxi(0, int(d.rival.heat) - 1)
					StoryEvents.rel("father", 2)
					Career._post("@" + PlayerProfile.shirt_name.to_lower(), "Geçmiş olsun @behlul_tilki, sahalara çabuk dön.", "fan_good", randi_range(1000, 15000))
					_after_choice("Behlül'e geçmiş olsun dedin. Cevap yazmadı ama mesajı beğendi.")],
				["Alay et (taraftar +3, Behlül unutmaz)", BAD, func() -> void:
					d.rival.heat = int(d.rival.heat) + 2
					StoryEvents.rel("fans", 3)
					d.mocked_rival = true
					Career._post("@" + PlayerProfile.shirt_name.to_lower(), "Sahada da sakat sakat geziyordu zaten 😄", "fan", randi_range(5000, 40000))
					_after_choice("Sakat Behlül'le dalga geçtin. Bunu unutmayacak.")]], BAD, "behlul_kotu")
		"st_coach_test":
			_modal("TEKNİK DİREKTÖR", "Antrenmandan sonra kal",
				"Hoca herkes gittikten sonra seni çağırdı: \"Sende bir şey görüyorum ama emin değilim. Bir sonraki maçta 7'nin üstünde oyna, formayı %d maç kimse elinden alamaz.\"" % StoryEvents.XI_GUARANTEE_GAMES,
				[["Testi kabul et", ACCENT, func() -> void:
					d.coach_test = true
					_after_choice("Hocanın testini kabul ettin: sonraki maç 7 ve üstü olmalı.")],
				["\"Hocam, baskı istemiyorum.\" (hoca -2)", SOFT_BUTTON, func() -> void:
					StoryEvents.rel("coach", -2)
					_after_choice("Hocanın teklifini geri çevirdin.")]], TEXT)
		"st_coach_test_result":
			if bool(ev.ok):
				d.xi_guarantee = StoryEvents.XI_GUARANTEE_GAMES
				StoryEvents.rel("coach", 8)
				_modal("TEKNİK DİREKTÖR", "Testi geçtin",
					"Maç puanın %.1f. Hoca omzuna vurdu: \"Söz söz. Önümüzdeki %d maç forma senin.\"\n\nHoca +8 · %d maç ilk on bir garantisi" % [float(ev.rating), StoryEvents.XI_GUARANTEE_GAMES, StoryEvents.XI_GUARANTEE_GAMES],
					[["Teşekkürler hocam", ACCENT, _after_choice.bind("Hocanın testini geçtin: %d maç forma garantisi." % StoryEvents.XI_GUARANTEE_GAMES)]], GOOD)
			else:
				StoryEvents.rel("coach", -4)
				_modal("TEKNİK DİREKTÖR", "Testi geçemedin",
					"Maç puanın %.1f. Hoca başını salladı: \"Daha çok çalışman lazım.\"\n\nHoca -4" % float(ev.rating),
					[["Tamam", BAD, _after_choice.bind("Hocanın testini geçemedin.")]], BAD)
		"st_captain":
			_modal("TAKIM ARKADAŞLARI", "Kaptanlık",
				"Soyunma odasında takım toplandı: \"Bu sezon pazubandı sen tak.\" Kaptan olursan sorumluluk da senin: kötü maçlarda takım daha çok bozulur, iyi maçlarda daha çok sevinir.",
				[["Pazubandı tak (takım +5, taraftar +3)", ACCENT, func() -> void:
					d.captain = true
					StoryEvents.rel("team", 5)
					StoryEvents.rel("fans", 3)
					Career._post("@spor_haber", "%s takımının yeni kaptanı oldu!" % PlayerProfile.shirt_name, "fan_good", randi_range(2000, 20000))
					_after_choice("Takımın kaptanı oldun.")],
				["\"Daha erken.\" (değişiklik yok)", SOFT_BUTTON, _after_choice.bind("Kaptanlık teklifini nazikçe geri çevirdin.")]], GOOD)
		"st_fixing":
			var amount := int(Career.WAGE[int(d.tier)]) * 20
			_modal("MENAJER", "Karanlık bir teklif",
				"Tanımadığın bir adam otoparkta yanına yaklaştı: \"Bu hafta biraz yavaş oyna, kimse anlamaz. %s TL senin.\" Gözlerin telefonundaki fotoğrafa takıldı: başka oyuncular da varmış." % Career.money_text(amount),
				[["Reddet ve uzaklaş", ACCENT, func() -> void:
					d.fixing_refused = true
					d.fixing_timer = StoryEvents.FIXING_DELAY
					_after_choice("Şike teklifini reddettin.")],
				["Parayı al (büyük risk)", BAD, func() -> void:
					d.fixing = true
					d.fixing_timer = StoryEvents.FIXING_DELAY
					d.money = int(d.money) + amount
					StoryEvents.add_morale(-0.3)
					_after_choice("Şike parasını aldın. İçin rahat değil.")]], BAD, "menajer_kotu")
		"st_fixing_reward":
			StoryEvents.rel("fans", 6)
			StoryEvents.rel("coach", 4)
			StoryEvents.rel("father", 4)
			Career._post("@spor_haber", "Şike soruşturması: teklifi reddeden %s savcılığa ifade verdi. Dürüst futbolcu!" % PlayerProfile.shirt_name, "fan_good", randi_range(10000, 80000))
			_modal("BASIN", "Dürüstlüğün ortaya çıktı",
				"Şike çetesi çökertildi. Teklifi reddettiğin ortaya çıkınca bütün gazeteler seni yazdı.\n\nTaraftar +6 · Hoca +4 · Baba +4",
				[["Güzel", ACCENT, _after_choice.bind("Şikeyi reddettiğin ortaya çıktı, herkes seni konuşuyor.")]], GOOD)
		"st_fixing_quiet":
			StoryEvents.add_morale(-0.2)
			_modal("MENAJER", "Soruşturma başka yöne döndü",
				"Şike soruşturmasında senin adın geçmedi. Bu sefer kurtuldun... Ama her maç öncesi o otoparkı düşünüyorsun.\n\nSonraki maç moral -0,2",
				[["Bir daha asla", BAD, _after_choice.bind("Şike soruşturmasından adın çıkmadan kurtuldun.")]], BAD, "menajer_kotu")
		"st_fixing_caught":
			_modal("BASIN", "Şike skandalı!",
				"Savcılık telefon kayıtlarını açıkladı: adın listede. Federasyon ömür boyu men cezası verdi. Kariyerin burada bitti.",
				[["Devam", BAD, _ending_scandal]], BAD)
		"st_banner":
			_modal("TARAFTAR", "Tribünde senin pankartın",
				"Kale arkası tribün dev bir pankart açtı: forma numaran ve adın. Maçtan sonra taraftar grubu seni bekliyor.",
				[["Teşekkür videosu çek (taraftar +6, Behlül kıskanır)", ACCENT, func() -> void:
					StoryEvents.rel("fans", 6)
					d.rival.heat = int(d.rival.heat) + 1
					Career._post("@" + PlayerProfile.shirt_name.to_lower(), "Bu pankart için teşekkürler! Sizin için oynuyorum ❤️", "fan_good", randi_range(10000, 60000))
					_after_choice("Taraftara teşekkür videosu çektin. Behlül'ün hesabı videoyu \"abartı\" diye paylaştı.")],
				["Görmezden gel (taraftar -3)", SOFT_BUTTON, func() -> void:
					StoryEvents.rel("fans", -3)
					_after_choice("Pankarta tepki vermedin; taraftar kırıldı.")]], GOOD, "taraftar")
		"st_father_debt":
			_modal("BASIN", "\"Babasının borçları\"",
				"Bir magazin sitesi babanın yıllar önceki borçlarını manşete taşıdı. Muhabir mikrofonu uzatıyor: \"Babanızın borçlarını siz mi ödeyeceksiniz?\"",
				[["Açıklama yap: \"Ailem gururumdur.\" (taraftar +3, baba +3)", ACCENT, func() -> void:
					StoryEvents.rel("fans", 3)
					StoryEvents.rel("father", 3)
					_after_choice("Babanı savundun; haber kısa sürede söndü.")],
				["Sus (dedikodu büyür: taraftar -5, moral -0,2)", BAD, func() -> void:
					StoryEvents.rel("fans", -5)
					StoryEvents.add_morale(-0.2)
					_after_choice("Sessiz kaldın; dedikodular büyüdü.")]], BAD, "basin_kotu")
		"st_partner_family":
			var nm := String(d.get("partner_name", ""))
			_modal("SEVGİLİN", "Ailesiyle tanışma",
				"%s ailesiyle tanışmanı istiyor. Tek sorun: yemek maç haftasına denk geliyor ve şehir dışında." % nm,
				[["Git (ilişki +15, enerji -15)", ACCENT, func() -> void:
					d.partner = clampi(int(d.partner) + 15, 0, 100)
					d.energy = maxi(0, int(d.energy) - 15)
					_after_choice("Sevgilinin ailesiyle tanıştın, annesi seni çok sevdi. %s çok mutlu." % nm)],
				["Gidemem (ilişki -15)", SOFT_BUTTON, func() -> void:
					d.partner = clampi(int(d.partner) - 15, 0, 100)
					_after_choice("Aile yemeğine gitmedin; %s çok kırıldı." % nm)]], GOOD)
		"st_europe_rumor":
			_modal("MENAJER", "Avrupa'dan gözler üstünde",
				"Bir spor sitesi yazdı: Avrupa'dan bir kulübün gözlemcisi son maçlarında tribündeymiş. Telefonun susmuyor.",
				[["Odaklan, konuşma (hoca +3)", ACCENT, func() -> void:
					StoryEvents.rel("coach", 3)
					_after_choice("Avrupa söylentilerine kulak asmadın, işine odaklandın.")],
				["Hayal kur (moral +0,2, taraftar +3)", WARN, func() -> void:
					StoryEvents.add_morale(0.2)
					StoryEvents.rel("fans", 3)
					_after_choice("Avrupa'yı hayal etmeye başladın. Bir gün...")]], GOOD, "menajer_iyi")
		"st_pitch":
			var cost := Life.charity_amount() * 2
			_modal("BABAN", "Mahalle sahası yıkılıyor",
				"Değirmenaltı'ndaki toprak saha, Behlül'le ilk golleri attığınız yer, otopark olacakmış. Baban üzgün: \"Senin büyüdüğün saha oğlum...\"",
				[["Bağış kampanyası başlat (%s TL, baba +6, taraftar +4)" % Career.money_text(cost), ACCENT, func() -> void:
					if not Life.spend(cost):
						_after_choice("Kampanya için yeterli paran yoktu.")
						return
					StoryEvents.rel("father", 6)
					StoryEvents.rel("fans", 4)
					d.rival.heat = maxi(0, int(d.rival.heat) - 1)
					d.pitch_saved = true
					Career._post("@mahalle_haber", "%s'nun başlattığı kampanyaya sürpriz destek: Behlül Tilki de bağış yaptı!" % PlayerProfile.shirt_name, "fan_good", randi_range(2000, 30000))
					_after_choice("Mahalle sahası kurtuldu. Bağışçılar listesinde Behlül'ün adını gördün...")],
				["Yapacak bir şey yok (baba -4)", SOFT_BUTTON, func() -> void:
					StoryEvents.rel("father", -4)
					_after_choice("Mahalle sahası yıkıldı.")]], TEXT, "baba_kotu")
		"st_doctor":
			_modal("SAKATLIK", "Doktorun uyarısı",
				"Kulüp doktoru tahlil sonuçlarına bakıp kaşlarını çattı: \"Vücudun yorgun. Bu hafta dinlenmezsen önümüzdeki maçlarda sakatlanma riskin artar.\"",
				[["Dinlen (bu maçı kaçır, enerji dolar)", ACCENT, func() -> void:
					d.energy = 100
					var r := Career.injured_week()
					if not (d.log as Array).is_empty():
						d.log[0] = "Doktorun tavsiyesiyle dinlendin. %s %d - %d %s" % [d.club, int(r[0]), int(r[1]), r[2]]
					Career.save()
					_refresh()
					_modal("MAÇ SONUCU", "%s %d - %d %s" % [d.club, int(r[0]), int(r[1]), r[2]],
						"Dinlendin, maçı tribünden izledin. Enerjin doldu.", [["Tamam", ACCENT, _next_event]], TEXT)],
				["Oynamaya devam (3 maç sakatlık riski yüksek)", BAD, func() -> void:
					d.fatigue_risk = 3
					_after_choice("Doktoru dinlemedin. Dikkat: sakatlık riskin arttı.")]], BAD)
		"st_sibling_grad":
			StoryEvents.rel("father", 5)
			StoryEvents.add_morale(0.2)
			_modal("BABAN", "Kardeşin mezun oldu!",
				"Okul masrafını sen karşılamıştın. Bugün kardeşin diplomasını aldı; baban seni arayıp ağladı: \"Bu ailenin yükünü sen taşıdın oğlum.\"

Baba +5 · Sonraki maç moral +0,2",
				[["Gururluyum", ACCENT, _after_choice.bind("Kardeşin mezun oldu; ailen seninle gurur duyuyor.")]], GOOD)
		"st_live_show":
			_modal("BASIN", "Canlı yayında Behlül'le",
				"Haftanın programına ikiniz birlikte çağrıldınız. Sunucu kışkırtıyor: \"Çocukluk arkadaşı mısınız, düşman mı?\" Behlül kameraya sırıtıyor.",
				[["Sakin kal (taraftar +2, gerilim azalır)", ACCENT, func() -> void:
					StoryEvents.rel("fans", 2)
					d.rival.heat = maxi(0, int(d.rival.heat) - 1)
					_after_choice("Canlı yayında sakin kaldın.")],
				["Esprili ol (taraftar +3, takım +2)", WARN, func() -> void:
					StoryEvents.rel("fans", 3)
					StoryEvents.rel("team", 2)
					_after_choice("Canlı yayında esprilerinle stüdyoyu güldürdün.")],
				["Laf yetiştir (taraftar +4, Behlül kızar)", BAD, func() -> void:
					StoryEvents.rel("fans", 4)
					d.rival.heat = int(d.rival.heat) + 2
					Career._post("@spor_haber", "Canlı yayında gerginlik! %s ile Behlül Tilki birbirine girdi." % PlayerProfile.shirt_name, "fan", randi_range(10000, 90000))
					_after_choice("Canlı yayında Behlül'le atıştın; video viral oldu.")]], TEXT, "basin")
		_:
			_next_event()


## Şike skandalı: kariyer biter, yeni oyuncu.
func _ending_scandal() -> void:
	modal.visible = false
	hub.visible = false
	Career.erase()
	PlayerProfile.erase()
	_modal("KARİYER BİTTİ", "Ömür boyu men",
		"Şike soruşturmasının ardından futboldan men edildin. Yıllar sonra bile adın geçtiğinde insanlar susuyor.\n\nBir akşam televizyonda Behlül Tilki'nin röportajını izledin: \"En büyük rakibim bir hata yüzünden futbolu bıraktı. Yazık oldu.\"",
		[["Yeni kariyer", ACCENT, func() -> void:
			modal.visible = false
			_show_profile()]], MUTED)
