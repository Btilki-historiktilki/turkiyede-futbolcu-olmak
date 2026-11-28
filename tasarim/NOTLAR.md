# Tasarım notları

Maç simülasyonu ve ana hatlara geçince uygulanacak kararlar.

## Maç anları akışı (2026-11-24)

- **Pas → şut zinciri:** Bazı pas anlarında oyuncu sadece pası atar, simülasyon ilerler ve oyuncuyu ikinci bir pozisyona götürür; orada şut çektirir (ör. orta sahadan pas → birkaç saniye sonra ceza sahası önünde şut anı).
- **Sadece pas:** Bazı orta saha pas anlarında top oyuncuya geri gelmez; pası atar, simülasyon devam eder.
- **Asist:** Ceza sahasına yakın yapılan pas/orta/kornerden sonra top arkadaşa ulaşırsa yapay zekâ şut/kafa vuruşu yapar. Gol olursa oyuncuya asist yazılır.
- **Uzaklaştırma:** Rakip topu alırsa ya da topa çok yakınsa topu uzaklaştırır, atak biter.
- **Baskı:** Rakipler yalnızca oyuncu karar verirken baskı yapar; oyuncu oku çekmeye başlayınca durur.

## Ertelenenler

- **Baskı altında pas sahnesi:** kamera açısı kötüydü, kaldırıldı. İlerideki bir güncellemede yeniden düşünülecek.
- **Oyuncu özelleştirme** (görünüm): ileride.
- **Mağaza sürümü görüntü motoru** (Compatibility → Mobile): proje sonunda karar verilecek.
