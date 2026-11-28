class_name PlayerProfile
extends RefCounted
## Oyuncunun karakteri: ad, soyad, forma adı, forma numarası. user://profil.cfg
## dosyasında saklanır.
##
## Forma numarası: kariyer başında takıma yeni katılan genç olduğumuz için
## rastgele verilir (YOUTH_NUMBERS aralığından). Transferde oyuncu numarasını
## kendisi seçer (set_shirt_number, ShirtNumberPicker).
## Forma adı yalnızca İngilizce harflerle yazılır (to_kit_letters).

const SAVE_PATH := "user://profil.cfg"
const MAX_NAME := 20
const MAX_SHIRT := 12
## Yeni katılan gence verilen numara aralığı (ilk 11'in numaraları dolu sayılır).
const YOUTH_NUMBERS := [30, 99]

static var first_name := ""
static var last_name := ""
static var shirt_name := ""
static var shirt_number := 0


static func exists() -> bool:
	return load_profile()


static func load_profile() -> bool:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return false
	first_name = cfg.get_value("oyuncu", "ad", "")
	last_name = cfg.get_value("oyuncu", "soyad", "")
	shirt_name = to_kit_letters(cfg.get_value("oyuncu", "forma", ""))
	shirt_number = int(cfg.get_value("oyuncu", "numara", 0))
	var ok := first_name != "" and last_name != "" and shirt_name != ""
	if ok and shirt_number <= 0:
		# Eski kayıt: numarası yok, gence rastgele numara verilir.
		shirt_number = random_youth_number()
		_save()
	return ok


## Karakter oluşturma: yeni kariyer, numara rastgele.
static func save_profile(first: String, last: String, shirt: String) -> void:
	first_name = first.strip_edges()
	last_name = last.strip_edges()
	shirt_name = to_kit_letters(shirt)
	if shirt_number <= 0:
		shirt_number = random_youth_number()
	_save()


## Transferde seçilen numara.
static func set_shirt_number(n: int) -> void:
	shirt_number = clampi(n, 1, 99)
	_save()


static func random_youth_number(taken: Array = []) -> int:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	for i in 200:
		var n := rng.randi_range(YOUTH_NUMBERS[0], YOUTH_NUMBERS[1])
		if not taken.has(n):
			return n
	return YOUTH_NUMBERS[1]


static func _save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("oyuncu", "ad", first_name)
	cfg.set_value("oyuncu", "soyad", last_name)
	cfg.set_value("oyuncu", "forma", shirt_name)
	cfg.set_value("oyuncu", "numara", shirt_number)
	cfg.save(SAVE_PATH)


## Kariyer bitti: profil silinir (yeni oyuncu oluşturulur).
static func erase() -> void:
	first_name = ""
	last_name = ""
	shirt_name = ""
	shirt_number = 0
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))


static func full_name() -> String:
	return "%s %s" % [first_name, last_name]


## Forma yazısı: Türkçe harfler İngilizce karşılığına çevrilir (Ş→S, Ğ→G...),
## büyük harfe geçer; A–Z, boşluk, tire, nokta ve kesme dışındaki her şey atılır.
## trim=false: yazarken kullanılır (sondaki boşluk silinmesin).
static func to_kit_letters(s: String, trim := true) -> String:
	const MAP := {
		"ç": "C", "Ç": "C", "ş": "S", "Ş": "S", "ğ": "G", "Ğ": "G", "ı": "I", "İ": "I",
		"ö": "O", "Ö": "O", "ü": "U", "Ü": "U", "â": "A", "Â": "A", "î": "I", "Î": "I",
		"û": "U", "Û": "U", "é": "E", "É": "E", "è": "E", "á": "A", "à": "A", "ñ": "N",
		"ä": "A", "ë": "E", "ï": "I", "ó": "O", "ò": "O", "ú": "U", "ß": "SS",
	}
	var out := ""
	for ch in s:
		if MAP.has(ch):
			out += MAP[ch]
			continue
		var c := ch.to_upper()
		var code := c.unicode_at(0)
		if (code >= 65 and code <= 90) or c in [" ", "-", ".", "'"]:
			out += c
	# Çift boşlukları teke indir, baştaki/sondaki boşlukları at.
	while out.contains("  "):
		out = out.replace("  ", " ")
	if trim:
		out = out.strip_edges()
	return out.substr(0, MAX_SHIRT)
