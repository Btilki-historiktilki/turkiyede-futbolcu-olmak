# Ses kaynakları

Bu klasördeki kayıtların hepsi Freesound'dan alındı ve **CC0 (kamu malı)** lisanslı:
ücretsizdir, ticari kullanıma açıktır, isim belirtmek zorunlu değildir.
Freesound'un herkese açık yüksek kaliteli önizlemeleri (MP3) kullanıldı; ffmpeg ile kırpılıp
tepe düzeyi -1,5 dBFS'e getirildi ve WAV olarak kaydedildi (Godot içe aktarırken QOA ile sıkıştırır; gol sesleri sıkıştırmasız). Web sürümünde OGG çözmek ses takılmasına (cızırtı) yol açtığı için WAV kullanılıyor.

| Dosya | Kaynak kayıt | Kullanılan bölüm |
|---|---|---|
| goal_shout.wav | [Samaris goal against Belenenses — PARROT_](https://freesound.org/people/PARROT_/sounds/463492/) | 5,00–9,94 sn ("GOLO!" patlaması) |
| goal_shout_2.wav | [19 Football Crowd - Reaction To Goal — D.jones](https://freesound.org/people/D.jones/sounds/528799/) | 3,7–10,5 sn |
| miss_reaction.wav | [Norwegian football match/soccer game ambience — habbis92](https://freesound.org/people/habbis92/sounds/206003/) | 162,9–168,8 sn (tribünün pozisyona "ooooh" tepkisi) |
| miss_reaction_2.wav | aynı kayıt | 156,0–160,6 sn |
| miss_reaction_3.wav | aynı kayıt | 116,3–121,2 sn |
| whistle_start.wav | [Referee whistle blow, gymnasium — SpliceSound](https://freesound.org/people/SpliceSound/sounds/218318/) | 0,06–1,6 sn |
| whistle_end.wav | [Referee whistle sound — Rosa-Orenes256](https://freesound.org/people/Rosa-Orenes256/sounds/538422/) ×2 + SpliceSound düdüğü (perdesi korunarak uzatıldı) | iki kısa + bir uzun |
| ambience.wav | [Norwegian football match/soccer game ambience — habbis92](https://freesound.org/people/habbis92/sounds/206003/) | 42–67 sn, 24 sn'lik kesintisiz döngü |
| post.wav | [Soccer ball hitting the goal frame — YannSauvin](https://freesound.org/people/YannSauvin/sounds/781717/) | 4,22–5,7 sn |
| net.wav | [Soccer net — Luisa_Sanchez](https://freesound.org/people/Luisa_Sanchez/sounds/813410/) | 1,1–1,96 sn |
| kick.wav | [Soccer ball kick — Luisa_Sanchez](https://freesound.org/people/Luisa_Sanchez/sounds/813402/) | 0,46–0,95 sn |
| catch.wav | [Glove Catch 12 FF003 — martinimeniscus](https://freesound.org/people/martinimeniscus/sounds/164536/) | 0,13–0,7 sn |

Eldivenle çelme (`glove`) ve kalecinin yere düşmesi (`thud`) için uygun kayıt bulunamadı;
bunlar `scripts/sfx.gd` içinde kodla üretilir. Bir kayıt dosyası silinir ya da yüklenemezse
oyun o ses için de kodla üretilmiş yedeği kullanır.
