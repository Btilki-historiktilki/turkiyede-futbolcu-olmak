# Proje durumu: Türkiye'de Futbolcu Olmak (2026-11-25)

Yeni sohbette buradan devam edilecek.

## Çalışanlar

- **Kariyer (ilk sürüm, 2026-11-25)**: ana sahne `scenes/career.tscn` (`scripts/career_screen.gd`), durum `scripts/career.gd` (user://kariyer.json), ligler `scripts/league_data.gd`.
  - Ligler (alttan üste): Zal Ligi (14 takım, rastgele adlar) → 3. Lig → 2. Lig → 1. Lig → Hiper Lig (18'er takım, gerçek kulüplerden esinlenen değiştirilmiş adlar, gerçek renkler). Kademe = maç zorluğu.
  - Takvim: 1 Temmuz sezon öncesi; ilk hafta ağustos ortası (Zal eylül ortası), haftada bir maç, devre arası 4 hafta; yaz transferi 1 Tem–8 Eyl, kış 5 Oca–5 Şub. Ekran hep sıradaki maçı gösterir.
  - Enerji: maç başına -33 (100 → 67 → 34 → 0, 3 maçta sıfır). 34 ve altında içecek alınmazsa maça yedek başlanır (60. dakikada girilir, 2–3 an). Market'te enerji içeceği (+50). Maç başı ücret lige göre.
  - Maç puanı: asist dışı başarılı pas en fazla +0,1 (ileri/istenen pas +0,1, diğerleri +0,05), kaçan pas -0,3. Gol +1, asist +0,8. Büyük fırsat (xG ≥ 0,30; penaltı 0,76) gol olmazsa -1 (kurtarış, aut, top kapılması). xG: `ShotScenarios.xg`.
  - Üst liglerde maç simülasyonu: takım güçleri + sahadayken anlık maç puanı takım ve rakip gol olasılığını değiştirir.
  - Zal Ligi: yalnız baba barı. Baba her 3 maçta konuşur (son 3 maç ort. ≥7 destek +12, 6–7 +3, <6 "senden futbolcu olmaz" -12; yedek başlanan her maç olumlu artıştan 4 düşer). Art arda 5 kötü maç (<6,0): "sınava gir, memur ol" → kabul: kariyer biter (memur ekranı) → yeni oyuncu; ret: baba -15.
  - Üst liglerde: takım arkadaşları (asist +4, isabetli pas +1, kaçan pas -2; maç başı -10..+12), teknik direktör (puan ≥7,5 artar, 6,5–7,5 sabit, <6,5 düşer), taraftar (galibiyet +4, puan ≥7,5 +6, ≥8,5 +8; beraberlik 0; mağlubiyet -3).
  - Takım güçleri gerçeğe yakın (Hiper Lig 2024–25 sırası). Yaz ve kış transfer dönemlerinde zarla değişir (yaz ±3, kış ±2); Hiper Lig'in 4 büyükleri (Galataspor, Fenerspor, Beşiktepe, Trabzon Fırtına) 90'a kadar hep güçlenir, sonra ±zar. Güçler lig aralığında kalır.
  - Maç ücreti sözleşmede: teklif = ligin taban ücreti × kulübün geçen sezonki sırası × sezon ortalaman. Kulüpte kalınca +%15 (kulüple lig atlanırsa en az yeni ligin tabanının %60'ı), küme düşünce -%30. Enerji içeceği fiyatı lige oranla.
  - Üst lig ilişki olayları: takım ≥65 → maç aralarında aktivite daveti (katıl +4 / reddet -4); takım <30 → kavga (enerji -20); takım ≥70 maçta daha çok an, ≤40 daha az an ve daha az pas anı; hoca ≥65 duran toplar (serbest vuruş, penaltı, korner ×2,5); hoca <30 kadroya almaz (sessizce çalış hoca +8 / basına konuş hoca -5 taraftar +3; maç sensiz simüle).
  - Sosyal medya: maç sonucu, lig gönderisi, taraftar yorumları (taraftar ≥60 övgü, ≤35 eleştiri; Zal'da maç puanına göre), transfer haberleri.
  - **Hayat** (`scripts/life.gd`, veriler Career.data içinde):
    - Özellikler: şut, pas, kondisyon, duran top (başta ~40). Şut/pas/duran top vuruşun sapmasını ve gücünü, duran top falsoyu, kondisyon maç başı enerji kaybını (40 → 33, 100 → 25) belirler.
    - Haftalık plan: iki maç arası 3 eylem hakkı. Antrenman (+~1, enerji -8), ekstra odaklı antrenman = oynanabilir sahne (`scenes/training.tscn`: 5 şut / 5 pas / duran toplar / kondisyon için tempo oyunu; başarıya göre +4'e kadar, enerji -15), dinlen, aile, arkadaşlar, sevgili, sponsor çekimi, ek iş (garson +900, kurye +1.300; yalnız Zal Ligi, üstünde "artık profesyonelsin" kartı).
    - Sınav kartında 3. seçenek: ek işe gir, 2 maç süre (iki maçta da puan ≥6,0; tutmazsa tek seçenek sınav).
    - Ev (aile evi, öğrenci evi 1.500/hafta, 1+1 5.000, 3+1 11.250, daire 5,5 M, villa 30 M; maç sonrası enerji toparlama), ailene ev al (3,5 M), araç (toplu taşıma antrenmana geç kalma riski, bisiklet, ikinci el 850 bin, sıfır 2,2 M, lüks 9 M).
    - Toparlanma ürünü lige göre: enerji içeceği 150 TL … özel fizyoterapist 12.000 TL. Maç ücreti tabanı: 750 / 15.000 / 30.000 / 75.000 / 400.000 TL.
    - Olaylar (iki maçta bir ~%60): basın (3 cevap), gece daveti (skandal riski), tanışma → sevgili (bakılmazsa ayrılık), sponsor (2. Lig+, taraftar ≥60, 3 haftada bir çekim), menajer (3. Lig+, %10 pay, teklifler %20 yüksek ve +1 teklif), imza, bağış, düğün. Sakatlık (maç başı ~%2, yorgunken ~%6; 1–3 maç, nadiren 4–6; fizyoterapi bir maç kısaltır).
    - Yatırım (2. Lig+): mevduat (yıllık ~%40), altın, borsa fonu (oynak), kiralık daire (4 M, haftalık 5.000 kira).
  - **Hikâye** (`scripts/story.gd`): açılış senaryosu 4 sayfa (metin `Story.INTRO`, kullanıcı kontrol edecek). Rakip Behlül Tilki: çocukluk arkadaşı, araları bozuk; Zal Ligi'nde başka takımda başlar, her sezon sonu bir üst lige transfer olur; alt liglerde güçlü (ort. 7,5 → 6,9 Hiper'de), 5 maçta bir son 5 maça göre alay eden mesaj → cevap: "sahada konuşuruz" (sonraki maç moral +0,3) / laf sok / görmezden gel (en düşük özellik +0,6). Gol/asist krallığı (Krallık sekmesi; kazanırsan taraftar/baba +6). Maç öncesi basın: Behlül'ün takımına karşı, zirve maçı, son 6 haftada şampiyonluk/küme hattı (mütevazı / iddialı = söz, kaybedersen taraftar -4 / kışkırtıcı = rakip gol olasılığı ×1,15). Son 5 haftada yarış basını, şampiyonlukta kutlama basını. Memur sonunda Behlül'ün şampiyonluk golü. Alışverişler Behlül'le etkileşime girer: mesajında arabana/evine laf eder (ailene ev aldıysan takdir eder, gerilim azalır); araban/evin varsa "hava at" cevabı (Behlül 5 maç bozulur: puan -0,3, gol beklentisi %20 düşük; taraftar/arkadaş +4). Açılıştan sonra ayrı karşılama kartı yok.
  - Test menüsü (yalnız geliştirme sürümü): sezonu bitir, lig atla, ilişki/enerji değerleri, olayları tetikle.
  - Sezon sonu: ilk 2 çıkar, son 2 düşer (bizim kulüp de). Teklif: sezon ort. ≥7,0, en az 6 maç, Zal'da baba ≥60 → bir üst ligden 1–3 kulüp; transferde forma numarası seçilir. Hiper Lig'e ulaşınca "Hedef tamam".

- **Maç ekranı** (`scenes/match.tscn`, `scripts/match.gd`): F5 ile açılır. İlk açılışta karakter oluşturma (ad, soyad, forma adı). Kırık beyaz tema, kulüp renkli anlatım. Pozisyonlar forma adıyla akışa yazılır, 1 sn sonra otomatik başlar.
- **3D şut sahnesi** (`scenes/shot3d.tscn`): 6 sahne (merkez, dar açı, uzaktan, serbest vuruş, kontra, penaltı). Falso, kaleci, savunma, baskı, lig zorluğu.
- **3D pas sahnesi** (`scenes/pass3d.tscn`): 6 sahne (ileri pas, kanattan orta, kanatta ileri pas, kanat değiştirme, ceza sahası önü, korner). Asist, kafa vuruşu, ikili mücadele, xG zarıyla yapay zekâ bitirişi.
- **Kulüp renkleri** (`scripts/club_data.gd`), **oyuncu profili** (`scripts/player_profile.gd`).
- **Oyuncu görünümü** (`scripts/shot3d/pawn_3d.gd`): yüz, saç biçimleri, yaka, kol ucu, tozluk, krampon; rastgele ten/saç/krampon. Formada sırtta isim + numara, göğüste küçük numara.
- **Formalar** (`ClubData.kit`): forma/şort/tozluk/yaka rengi, desen (düz, dikey çubuk, yatay çubuk), yazı rengi. Lig verisi gelince `ClubData.register_kit(kulüp, {...})` ile gerçek forma yazılacak. Rakip forması ev sahibine benzerse deplasman formasını giyer.
- **Forma numarası**: kariyer başında 30–99 arası rastgele (genç oyuncu). Transferde `ShirtNumberPicker` (`scripts/shirt_number_picker.gd`) ile seçilir; transfer ekranı gelince bağlanacak.
- **Forma adı**: yalnızca İngilizce harf (Ş→S, Ğ→G...), yazarken çevrilir.
- Topu isteyen oyuncunun sarı işareti kaldırıldı.
- **Gerçek 3D model (deneme)**: Mixamo "Bryce" + Soccer Game Pack (54 animasyon). Tam paket `models/soccer_pack/` (Godot görmez, .gdignore), kullanılanlar `models/player/`. `scripts/shot3d/pawn_model.gd`: forma/şort/tozluk/krampon boyama, sırtta isim+numara, eldiven. Şutçu Mixamo koşu+şut klibini oynar (ayak topa tam değer); kaleci, savunmacı, koşucular eski eklem pozlarıyla modeli oynatır. `Pawn3D.use_model = false` eski figüre döner. Forma numarası/ismi formanın dokusuna basılır (`shaders/player_shirt.gdshader`, dinlenme pozu konumundan; desenli formada isim düz bant üstünde). Görsel klipler (`Pawn3D.play_visual`): kaleci bekleme/yan adım/öne çıkış koşusu, savunmacı baskı koşusu ve kayarak müdahale, pas sahnesinde bütün koşular. Plonjon, blok, baraj, kafa: fizikle birebir eşleşsin diye eklem pozu (Mixamo plonjon klibi öne 1–1,5 m atıyor, kurtarış yeriyle tutmuyor). Pas sahnesinde arkadaşın vuruşu yerinde (`Pawn3D.kick_in_place`). Kayarak müdahale: Mixamo "Soccer Slide Tackle" (`anim_tackle.fbx` = paketteki `soccer tackle (2)`); savunmacı topa 1,8 m kala kayar, ayak topa değince top kapılır (`Defender3D._slide_step`).
- **Tribünler**: lige ve taraftar barına göre (3. lige kadar 4 sıra, sonra her lig +1 sıra).

## 2026-11-27 eklemeleri

- **Arayüz kulüp renginde**: `CareerScreen._apply_theme` üst kartı kulübün ana rengine boyar, ana düğmeler (`ACCENT`, artık değişken) kulübün koyu rengi, zemin ve menü düğmeleri kulüp rengine hafif çalar. Olay kartının üst kenarı ve başlık rengi de `ACCENT`.
- **Olay portreleri**: `assets/portraits/` (Gemini ile üretildi, karikatür stil, 512 px): behlul, baba, hoca, taraftar, takim (antrenman yelekli), basin, menajer, sevgili, sponsor, doktor. Kartın sağ üst köşesinde 128 px yuvarlak (`shaders/portrait_circle.gdshader`). Kart başlığından seçilir (`KICKER_PORTRAITS`, açılışta `INTRO_PORTRAITS`); `_modal(..., portrait)` ile elle de verilir.
- **Zorluk**: kaleci/savunmacı tepkisi ve uzanması daha iyi ve ligle daha dik artar; baskı her ligde top kapar ve daha hızlı; xG lig cezası 0,12. Özellik etkisi büyüdü (`Shot3D.SKILL_ERR_MULT`, güç %82–108). Pas sahnesinde rakip daha hızlı, ikili mücadele %50 + %4/lig.
- **Zaman baskısı**: `ShotScenarios.decision_time` (1. lig 5 sn, lig başına -0,4; kontra ×0,75; duran topta yok). Ekranın üstünde yeşil→kırmızı çubuk. Süre biterse en yakın rakip topu kapar; falso seçilirken biterse ortadan vurulur.
- **Kontra** artık ceza sahası içinde başlar (karşı karşıya), kovalayan daha yakın, kaleci en fazla 2,5 m çıkar.
- **Yeni şut sahnesi 7: Kafa vuruşu**. Kanattan orta gelir (top yay çizer), top kafaya varmadan çek-bırak (yön + güç). Yanındaki adam hava topunu %22 + %5/lig kazanır.
- **Yeni pas sahnesi 7: Çizgiden geri pas**. Çizgiye inilmiş, penaltı noktasına / yakın direğe / yaya geri pas; yapay zekâ bitirir.
- **Yeni pas sahnesi 8: Duvar pası**. Arkadaşa ver, tek dokunuşla savunmanın arkasına döner (kesilme %15 + %4/lig), oyuncu koşar ve ceza sahasında şutu kendisi çeker (arkadan kovalayan + kısa karar süresi).
- Maçta yeni anlar (`Match.MOMENTS`), kafa için ayrı anlatım (`_apply_header`); antrenmanda şut ve pas listelerine eklendi.
- Sırada: topla koşu ve çalım mekaniği (ayrıca detaylı tasarlanacak).

## 2026-11-28 eklemeleri

- **Yazı tipi Saira** (`assets/fonts/`, OFL lisansı yanında): proje varsayılanı `saira_regular.tres` (ağırlık 500), başlıklar ve düğmeler `saira_bold.tres` (750).
- **Ana ekran (düzen B)**: kulüp renkli üst kart, ortada sayfa alanı, altta 5 sekmeli çubuk: Maç (sıradaki maç, ilişkiler, son gelişmeler), Lig (Puan / Fikstür / Krallık), Hafta, Hayat (Durum / Yaşam / Market / Yatırım), Sosyal. Eski 3×3 menü ve tam ekran sayfa kaldırıldı; sayfalar sekme çubuğunun üstünde açılır. **Banner reklam ileride sekme çubuğunun altına** (`ad_slot`).
- **İfadeli portreler**: `<ad>_iyi.png` / `<ad>_kotu.png`; kartın başlık rengi yeşilse iyi, kırmızıysa kötü yüz, yoksa nötr. Behlül: o öndeyse alaycı, sen öndeysen kıskanç.
- **Kafa vuruşu**: ortayı takım arkadaşı yapar (koşup vurur), %35 kornerden. **Kaleci** `Keeper3D.set_level(lig)`: uzanma, falso okuma, plonjon, tutuş.
- **Form yedekliği**: son 3 maç ortalaması 7,0 altıysa yedek (60. dk). Sezonun ilk 3 maçında bakılmaz; yedekten girip ≥7,0 oynarsan sonraki maç ilk on bir; hoca garantisi (`xi_guarantee`) varken yedek yok. **Puan düşüşleri sertleşti**: kaçan pas -0,4, top kaptırma -0,5, auta şut -0,5, büyük fırsat -1,2, mağlubiyet -0,5.
- **Hikâye olayları** (`scripts/story_events.gd`, kartlar `CareerScreen._story_event`): babanın kaseti, Behlül sakatlığı, hocanın testi (geçersen 5 maç garanti), kaptanlık, şike teklifi (reddet → ödül; kabul → %60 yakalanma = kariyer biter), taraftar pankartı, babanın borcu haberi, sevgilinin ailesi, Avrupa söylentisi (şimdilik yalnız haber), mahalle sahası, doktorun uyarısı, Behlül'le canlı yayın. Her biri kariyerde bir kez, en az 3 maç arayla %55. Test menüsünde hepsi var.
- Ertelenenler: Avrupa kariyeri (oyun çıktıktan sonra), milli takım, Behlül'le barışma (kariyerin ilerleyen kısmı), topla koşu/çalım.

## 2026-11-28 (akşam): Ev/Araç mağazası

- Hayat → **Ev/Araç** sekmesi (düzen 2, kullanıcı düzen 1'i beğenmedi): kategori düğmeleri (Ev, Araç, Sağlık, Aile, Keyif) ve alt alta satırlar; solda 128 px görsel, ortada ad/etki/fiyat, sağda düğme (`CareerScreen._on_property`, `_shop_row`).
- Yeni ürünler (`Life.HOMES`, `Life.VEHICLES`, `Life.EXTRAS`): rezidans, yazlık (sezon başı enerji dolu, baba +5), çiftlik (hafta planında "doğada dinlen"), motosiklet (+%1 sakatlık), aile SUV'u (aile vakti baba +7), klasik araba (taraftar +5), özel şoför (haftalık, maç enerjisi -3), spor salonu (gelişme ×1,15), diyetisyen (haftalık, iptal edilebilir, enerji -3), masaj koltuğu (haftada enerji +4), babana araba (baba +20), kardeşin okulu (baba +10, 8 maç sonra mezuniyet olayı), konsol (arkadaş +6, arkadaşlık azalmaz), köpek (moral +0,1, sevgili yavaş azalır), marka giyim (taraftar +6, hoca -3). Haftalık ücretlilerde en az 4 haftalık para şartı.
- **Görseller hazır** (Gemini, 2×2 paftalar, Godot ile bölündü, 384 px): `assets/shop/<anahtar>.png`. Not: arac_klasik ızgarasında marka amblemine benzer küçük logo var, mağaza sürümü öncesi yeniden üretilmeli. Yedek: yatirim_kira (Yatırım için). Anahtarlar: ev_aile, ev_oda, ev_1_1, ev_3_1, ev_daire, ev_villa, ev_rezidans, ev_aile_evi, ex_yazlik, ex_ciftlik, arac_otobus, arac_bisiklet, arac_ikinci_el, arac_sifir, arac_luks, arac_motor, arac_suv, arac_klasik, arac_sofor, ex_salon, ex_diyet, ex_masaj, ex_baba_araba, ex_kardes_okul, ex_konsol, ex_kopek, ex_marka. Dosya yoksa kart renkli yer tutucu gösterir.

- **Korner düzeltmeleri**: kamera (pitch 45, back 8, ahead 9, fov 50) topu ekranın alt dörtte birine alır (eskiden ekran dışındaydı). Güç çekişi ekran kenarına kalan boşluğa göre ölçeklenir (`Shot3D._pull_power`, `_room_to_edge`): parmak ekrandan taşmadan tam güç. İkili mücadeleyi kazanan savunmacı topu geldiği noktada keser (top arkadaşın içinden geçmez, `Pass3D._clear_ball`); kornerde savunmanın mücadele şansı %42 + %4/lig.

- Sekme adı **"Alışveriş"** (Hayat → Alışveriş). arac_klasik logosuz yeniden üretildi.
- **Hafta planında normal antrenman kaldırıldı**: antrenman yalnız oynanarak (training sahnesi) yapılır.
- **Çalım / koşu DENEMESİ** (`scenes/dribble.tscn`, `scripts/dribble/dribble_3d.gd`), maça bağlı değil. Test menüsünden ya da web'de `?sahne=calim`. Basılı tut + sürükle = koş (uzun sürükleme sprint, top ayaktan açılır); hızlı kaydırma = çalım (yakındaki savunmacıyı dengesiz bırakır). Savunmacılar önünü keser, yakınken topa atılır. Hedef: 12 sn'de topla ceza sahasına girmek, 5 deneme. Bot ölçümü: düz sprint 1. lig %58 / 5. lig %8; doğru anda çalım çok daha başarılı. Kullanıcı deneyip onaylayınca maça/antrenmana bağlanacak.

- **Çalım v2** (2026-11-28 gece): senaryolu ve daha zor. Senaryolar (`Dribble3D.SCENARIOS`): orta saha "baskıyı kır, sarı çizgiyi geç", kanat "beki geç, çizgiye in", "adamını geç" (önündeki adamın 2,5 m önüne çık), kontra "ceza sahasına gir". Süre 10 sn. Kondisyon barı: sprint ve çalım tüketir, kondisyon özelliği dayanıklılığı ve dolumu belirler; biterse en fazla 4 m/sn. Her senaryoda `next`: maça bağlanınca çalımdan sonra gelebilecek anlar (kafa vuruşu yok).
- **Kondisyon antrenmanı = çalım** (training.gd): eski tempo oyunu kaldırıldı; 5 senaryo, yelekli takım arkadaşlarına karşı, başarıya göre kondisyon artar.
- **Çalım maça bağlandı** (kullanıcı kararı 1C 2C 3B 4A + kısa kararma): ayrı an türü (`Match.MOMENTS` kind "dribble": orta_saha, kanat, adam, kontra) ve uzaktan şut / kontra / ara pası anlarının %35'i önce çalımla başlar. Geçince +0,15 ve bitilen yere göre sonraki an (`Match._dribble_follow`, kafa yok): ceza sahası (kontradan karşı karşıya, kenarda dar açı, değilse merkez), kanatta çizgiye yakınsa geri pas / gerideyse orta, ceza sahası önü uzaktan şut ya da ara pası, geride ileri pas / kanat değiştirme. Sonraki an topun bırakıldığı noktadan başlar (`spot_override`). Kaptırma / süre -0,6, taç -0,4. Kondisyon barı maça girilen enerjiyle başlar. Geçişte 0,15+0,15 sn kararma.
- **Çıktılar 2026-11-28**: web build/web (pck 19,2 MB; görseller kayıpsız, gerekirse kayıplı sıkıştırmayla küçültülebilir), APK build/android 0.2 (code 2), imzalı. Web 2026-11-28 Netlify.a yüklendi.

## Sıradaki olası adımlar

- Kariyer ekranına antrenman, gerçek hayat olayları, transfer pazarlığı, kış transferi; üst lig barlarının etkileri.
- Taraftar barının oyuna gerçek bir değer olarak eklenmesi (şimdilik maç öncesi test düğmesi).
- Eski 2D şut sahnesinin (`scenes/main.tscn`) silinmesi.

## Kararlar ve notlar

`tasarim/NOTLAR.md` dosyasına bak. Netlify'a yükleme yalnızca her şey bitince.
