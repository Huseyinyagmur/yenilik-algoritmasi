# YZM379 Vaka #13: Monolit mi mikroservis mi?

Hüseyin Mert Yağmur · YZM379 Ruby ve Modern Web Mimarisi · Dr. Nurettin Şenyer

## Vaka: Çarşı E-ticaret — Tek monolit her değişikliği bekletiyor, her şeyi bölünce ödeme sayfası yavaşlıyor

| Alan | Değer |
|---|---|
| Kim acı çekiyor? | 4 ürün ekibi her değişiklik için haftalık ortak release trenini bekliyor. Son kullanıcı, servisler arası sohbetli çağrılar yüzünden ödeme ve sepet sayfasında gecikme yaşıyor. Operasyon ekibi her yeni servisle birlikte bir nöbet, alarm ve izleme yükü daha üstleniyor. |
| ↑ İyileşen | Bağımsız dağıtım: bağımsız çıkabilen değişiklik (%), değişiklik başına yeniden dağıtılan modül (adet), dağıtım bekleme (saat) |
| ↓ Bozulan | Ağ gecikmesi (p50/p95 ms, istek başına ağ atlaması), işletim yükü (servis adedi, ₺/ay) |
| TRIZ | Sistem seviyesinde ayırma ve #5 Birleştirme. Sistem bütün olarak tek ve hızlı bir uygulama gibi davranmalı, parçaları ise ayrı ayrı yayına çıkabilmeli (bisiklet zinciri: halka esnek, zincir sağlam). Sık değişen ve gevşek bağlı modülü ayrı servise çıkarırsın. İstek başına çok konuşan modülleri aynı dağıtım biriminde birleştirirsin, böylece aralarındaki çağrılar süreç içinde kalır. Birleştirmeyi ekip sınırı içinde yaparsın (Conway yasası). |
| Jev karar noktası | Her modül için: "Bu modül için en doğru dağıtım kararı nedir?" → [ayrı servis, modülde kalsın, birleştir, Hiçbiri] |

## Öncesi / sonrası ölçüm (5 koşu, ortalama ± std)

| Metrik                                           | Önce-A (monolit) | Önce-B (naif mikroservis) | Sonra eşik 0,50 (ana) | Sonra eşik 0,40 (duyarlılık) | Sonra eşik 0,30 (duyarlılık) | Sonra + #10 (eşik 0,40) |
|--------------------------------------------------|------------------|---------------------------|-----------------------|------------------------------|------------------------------|-------------------------|
| Bağımsız dağıtılabilen değişiklik (%)            | 0,0 ± 0,0        | 94,6 ± 1,1                | 0,0 ± 0,0             | 40,1 ± 4,3                   | 40,1 ± 4,3                   | 40,1 ± 4,3              |
| Değişiklik başına yeniden dağıtılan modül (adet) | 12,00 ± 0,00     | 1,09 ± 0,02               | 12,00 ± 0,00          | 5,43 ± 0,18                  | 5,43 ± 0,18                  | 5,43 ± 0,18             |
| Ortalama dağıtım bekleme (sa)                    | 83,0 ± 1,8       | 4,6 ± 1,1                 | 83,0 ± 1,8            | 50,3 ± 2,8                   | 50,3 ± 2,8                   | 50,3 ± 2,8              |
| p50 gecikme (ms)                                 | 7,9 ± 0,1        | 22,4 ± 0,1                | 7,9 ± 0,1             | 19,0 ± 0,1                   | 19,0 ± 0,1                   | 19,0 ± 0,1              |
| p95 gecikme (ms)                                 | 39,5 ± 0,3       | 127,2 ± 2,0               | 39,5 ± 0,3            | 94,1 ± 0,3                   | 94,1 ± 0,3                   | 62,2 ± 0,7              |
| İstek başına ağ atlaması (adet)                  | 0,00 ± 0,00      | 6,54 ± 0,03               | 0,00 ± 0,00           | 4,46 ± 0,01                  | 4,46 ± 0,01                  | 2,76 ± 0,01             |
| Dağıtım birimi (adet)                            | 1 ± 0            | 12 ± 0                    | 1 ± 0                 | 3 ± 0                        | 3 ± 0                        | 3 ± 0                   |
| İşletim maliyeti (₺/ay)                          | 46.800 ± 0       | 231.600 ± 0               | 46.800 ± 0            | 80.400 ± 0                   | 80.400 ± 0                   | 80.400 ± 0              |
| Gemini Decision karar süresi (ms, ort. / maks.)  | —                | —                         | 588 / 707             | 588 / 707                    | 588 / 707                    | 588 / 707               |

- **Karar modeli:** Google Gemini Decision 1 (`gemini-decision-1`, Gemini Decisions API, `DECISION_PROVIDER=gemini`). Kararları 11 Aralık 2026 09:24'te aldım, hepsi `data/kararlar.json` dosyasında. Gemini yanıtı sürüm alanı döndürmüyor, o yüzden tabloya istenen model kimliğini yazdım. Tablo `ruby uygulama.rb olc` çıktısından geliyor, `docs/olcum.md` dosyasında tam hali var.
- **Ana sonuç eşik 0,50 sütunu.** `MIN_CONFIDENCE` eşiğini ölçümden önce 0,50 olarak belirledim. En yüksek olasılığı bu eşiğin altında kalan kararı program uygulamıyor (fail-closed), modülü monolitte bırakıyor.
- **0,40 ve 0,30 sütunları duyarlılık analizi.** Bu iki sütunu ana sonucu gördükten sonra ekledim. Aynı kararları ve aynı olasılıkları kullanıyorlar, modele yeniden sormadım. Ana sonucun yerine geçmiyorlar.
- **Sonra + #10 sütunu ikinci bir TRIZ müdahalesi.** Bunu da sonuçlar görüldükten sonra ekledim: 0,40 topolojisinde sohbetli, ekip sınırını geçen kenarlara toplu ön-yükleme (#10 Ön eylem). Açıklaması "Sonuç ne diyor" bölümünde.
- Koşu tohumları: 1301, 1302, 1303, 1304, 1305 (`data/maliyet.yml`). Her koşu 10 000 istek ve 4 haftalık değişiklik akışı simüle ediyor. Her sütun aynı tohumları kullanıyor.
- Ortam: ruby 3.4.11 (2026-09-23 revision 592f1ffdb3) +PRISM [x64-mingw-ucrt], Windows 11, 20 çekirdek. Ölçüm 1 saniyenin altında bitiyor.

## Çalıştırma

Anahtarı yalnızca kendi kabuğunda tanımla, hiçbir dosyaya yazma. Varsayılan sağlayıcı Gemini Decision 1:

```bash
export GEMINI_API_KEY=...                  # bash / zsh
```

```powershell
$env:GEMINI_API_KEY = "..."                # PowerShell
```

Jev (OpenRouter, `typesafe/jev-1.14`) için:

```bash
export DECISION_PROVIDER=openrouter OPENROUTER_API_KEY=...          # bash / zsh
```

```powershell
$env:DECISION_PROVIDER = "openrouter"; $env:OPENROUTER_API_KEY = "..."   # PowerShell
```

Sonra:

```bash
ruby uygulama.rb                 # demo: vaka kartı, bağımlılık grafiği, mimar oyunu (canlı ms), karar raporu, özet tablo
ruby uygulama.rb olc             # data/kararlar.json ile 5 koşulu ölçüm (ana eşik, duyarlılık, #10) -> docs/olcum.md
ruby uygulama.rb olc --canli     # kararları modele yeniden sor (data/kararlar.json güncellenir)
ruby uygulama.rb grafik          # Mermaid bağımlılık grafiği -> docs/grafik.md
ruby uygulama.rb --sahte         # anahtarsız demo yedeği, ekranda "SAHTE MODEL" yazar

rake test                        # ya da: ruby -Itest -e 'Dir["test/**/*_test.rb"].each { require_relative it }'
```

Ruby 3.4.11 (`.ruby-version`) yeterli, gem bağımlılığı yok. Program anahtarı yalnızca ortam değişkeninden okuyor. Anahtar yoksa Türkçe bir mesajla 1 koduyla çıkıyor. `olc` ve `grafik` önce `data/kararlar.json` dosyasına bakıyor. Dosya varsa anahtar istemeden aynı kararlarla çalışıyorlar.

İsteğe bağlı değişkenler: `DECISION_MODEL`, `MIN_CONFIDENCE` (ana eşik, varsayılan 0.5), `NO_COLOR`.

## Yapamadıklarım

- **Ana eşikte (0,50) TRIZ çözümü topolojiyi değiştirmedi.** Sonra, Önce-A ile aynı: tek monolit, %0 bağımsız dağıtım. Karar modeli birleştir kararlarını eşiğin üstünde verecek kadar emin değildi.
- **Model hiçbir modülde "ayrı servis" önermedi.** Koşulda ayırmanın "sık değişen ve gevşek bağlı modülü ayrı servise çıkar" yarısını bu veride hiç uygulayamadım. En yüksek ayrı servis olasılığı %14 (raporlama, haftada 8 değişiklik).
- **Duyarlılık noktası (0,40) hedefe ulaşmıyor.** Bağımsız dağıtımın %40'ını alıyor ama p95 gecikmeyi 94 ms'ye çıkarıyor. 0,40 ve 0,30 eşiklerini sonucu gördükten sonra seçtim, ana sonuç olarak sunmuyorum.
- **Gerçek bir kod tabanını taramadım.** Modüller, ekipler, çağrı grafiği ve çağrı izleri kurgusal (`data/`). Çağrıları sıralı kabul ettim. Paralel çağrı, önbellek, ağ geçidi atlaması ve veritabanı süresi modelde yok.
- **Simülasyon sabitleri varsayım.** Ağ atlaması (log-normal, ortanca 3 ms), modül içi iş (ortanca 1,5 ms), ₺ maliyetleri, nöbet saatleri ve release treni aralığı `data/maliyet.yml` dosyasında duruyor, her birinin yanında gerekçesi yazıyor. Bunları hiçbir sistemden ölçmedim.
- **"Bağımsız" tanımı bir model varsayımı.** Tanım aşağıdaki "Ekip sınırı ve birleştirme kuralı" bölümünde. Gerçek bir şirkette ekipler ortak bir servisi tren olmadan da koordine edebilir. Model bu durumu en kötü haliyle (ortak release treni) sayıyor.
- **Kararları tek bir modelle, tek seferde aldım.** Jev (OpenRouter) ile ölçmedim. Aynı kartı tekrar sorup kararların kararlılığını da ölçmedim.
- **#10 Ön eylemi sonradan ekledim ve hedefe yine ulaşmadım.** Toplu ön-yükleme 0,40 topolojisinde p95'i 62 ms'ye indiriyor, Önce-A'nın 39,5 ms'sine yaklaşmıyor. Toplu API'nin geliştirme ve bakım maliyetini modellemedim.

---

## Sonuç ne diyor

**Ana eşikte (0,50) TRIZ çözümü topolojiyi değiştirmedi. Sonra, Önce-A ile birebir aynı çıktı.** Model 12 modülün hiçbirinde "ayrı servis" önermedi. Bu seçeneğe verdiği en yüksek olasılık %14 (raporlama). Dört modülde (sepet %47, odeme %45, kampanya %43, siparis %49) "birleştir" dedi, ama dördü de 0,50'nin altında kaldı. Arama (%42) ve kargo (%47) için "modülde kalsın" kararı da eşiğin altında. Program bu altı modülü "⚠ insan mimar incelemeli" diye işaretledi.

**Eşik, koşulda ayırmanın ayar düğmesi.** 4 seçenekte rastgele taban %25. Birleştir kararları bu tabanın üstünde, ama ikinci seçenekle aralarındaki fark küçük. Sepette birleştir %47, modülde kalsın %40. Eşiği düşürürsen daha az emin kararları da uygulamış olursun. 0,40'ta sepet + odeme + kampanya (Sepet-Odeme ekibi) ve siparis + stok (Lojistik ekibi) monolitten iki birim olarak çıkıyor. Bağımsız dağıtım %0'dan %40'a çıkıyor, ortalama bekleme 83 saatten 50 saate iniyor. Bedeli de var: p95 gecikme 39,5 ms'den 94 ms'ye, işletim maliyeti 46.800 ₺'den 80.400 ₺'ye çıkıyor. 0,30 eşiği 0,40 ile aynı sonucu veriyor, çünkü en düşük karar olasılığı %42.

Duyarlılık noktası da şartnamenin hedefini tutturmuyor. Önce-B'nin bağımsız dağıtımının (%95) yarısından azını alıyor (%40). p95 gecikmeyi de Önce-A'ya (39,5 ms) değil Önce-B'ye (127 ms) yaklaştırıyor (94 ms). Ölçümden önce belirlediğimiz ekip içi birleştirme kuralı bunun bir parçası. Sepet istek başına 6 kez stok'u çağırıyor, ama stok Lojistik ekibinde. Kural sepeti kendi ekibiyle (odeme, kampanya), stok'u siparis ile birleştiriyor. Böylece en sohbetli kenar (sepet → stok) ve katalog → stok, kampanya → katalog çağrıları birim sınırını geçiyor. İstek başına ağ atlaması 4,46'ya çıkıyor (Önce-B'de 6,54). Conway yasasına uymanın bedeli bu tabloda görünüyor.

**İkinci TRIZ müdahalesi: #10 Ön eylem (sonuçlar görüldükten sonra eklendi).** Bu müdahaleyi 0,40 duyarlılık sonucunu gördükten sonra ekledim. Ana sonucun parçası değil. 0,40 topolojisini, aynı kararları ve aynı tohumları kullanıyor. Kural şu: ekip sınırını geçen, istek başına en az 3 çağrı yapan ve birim sınırını aşan bir kenarın çağrıları tek bir toplu (batch) ön-yükleme isteğine iniyor. Bu istek 1 ağ atlaması, 1 serileştirme ve öğe başına 0,2 ms yük payı ödüyor (`data/maliyet.yml`: `toplu_cagri_esigi`, `toplu_cagri_yuk_ms`). Hedef modül her öğe için işini yine yapıyor. Bu topolojide üç kenar toplu ön-yüklemeye iniyor: sepet → stok (6), sepet → katalog (3), kampanya → katalog (3). Sonuç: p95 94,1 ms'den 62,2 ms'ye, istek başına ağ atlaması 4,46'dan 2,76'ya iniyor. Dağıtım metrikleri ve ₺/ay değişmiyor, çünkü birimler aynı kalıyor. p95 yine Önce-A'nın (39,5 ms) üstünde. Toplu API'yi yazmanın ve bakımının maliyeti modelde yok.

## Bağımlılık grafiği

Dağıtım birimi sınırını geçen her çağrıyı kesikli okla çizdim, çünkü o çağrı bir ağ atlamasına dönüşüyor. Okların üzerindeki sayı istek başına çağrı adedini gösteriyor. `ruby uygulama.rb grafik` komutu önce grafiğini ve her eşik için sonra grafiğini `docs/grafik.md` dosyasına yazıyor.

### Önce-A: monolit (1 dağıtım birimi)

```mermaid
flowchart LR
  subgraph monolit_birim["monolit (monolit)"]
    katalog["katalog<br/>Vitrin · 6/hf"]:::monolit
    arama["arama<br/>Vitrin · 9/hf"]:::monolit
    yorum["yorum<br/>Vitrin · 3/hf"]:::monolit
    sepet["sepet<br/>Sepet-Odeme · 7/hf"]:::monolit
    odeme["odeme<br/>Sepet-Odeme · 4/hf"]:::monolit
    kampanya["kampanya<br/>Sepet-Odeme · 12/hf"]:::monolit
    siparis["siparis<br/>Lojistik · 5/hf"]:::monolit
    stok["stok<br/>Lojistik · 4/hf"]:::monolit
    kargo["kargo<br/>Lojistik · 3/hf"]:::monolit
    kullanici["kullanici<br/>Platform · 2/hf"]:::monolit
    bildirim["bildirim<br/>Platform · 6/hf"]:::monolit
    raporlama["raporlama<br/>Platform · 8/hf"]:::monolit
  end
  sepet -->|6| stok
  sepet -->|5| kampanya
  sepet -->|3| katalog
  sepet -->|1| kullanici
  kampanya -->|3| katalog
  katalog -->|2| stok
  katalog -->|1| kampanya
  katalog -->|1| yorum
  arama -->|1| katalog
  odeme -->|2| sepet
  odeme -->|2| kampanya
  odeme -->|1| kullanici
  odeme -->|1| siparis
  siparis -->|3| stok
  siparis -->|2| kargo
  siparis -->|1| bildirim
  siparis -->|1| kullanici
  kargo -->|1| bildirim
  yorum -->|1| kullanici
  yorum -->|1| siparis
  raporlama -->|1| siparis
  raporlama -->|1| odeme
  classDef monolit fill:#eceff1,stroke:#546e7a
  classDef servis fill:#dbeafe,stroke:#1d4ed8
  classDef birlesik fill:#dcfce7,stroke:#15803d
  classDef inceleme fill:#fef3c7,stroke:#b45309,stroke-width:2px
```

### Sonra, eşik 0,50 (ana sonuç)

Ana eşikte hiçbir karar uygulanmadığı için Sonra grafiği Önce-A ile aynı: tek monolit. Grafiğin tamamı `docs/grafik.md` dosyasında.

### Sonra, eşik 0,40 (duyarlılık analizi, 3 dağıtım birimi)

0,30 eşiği aynı topolojiyi veriyor. Yeşil birimler #5 Birleştirme ile monolitten çıkan birimler. Sarı düğümler ana eşikte insan incelemesine düşen modüller.

```mermaid
flowchart LR
  subgraph monolit_birim["monolit (monolit)"]
    katalog["katalog<br/>Vitrin · 6/hf"]:::monolit
    arama["arama<br/>Vitrin · 9/hf"]:::inceleme
    yorum["yorum<br/>Vitrin · 3/hf"]:::monolit
    kargo["kargo<br/>Lojistik · 3/hf"]:::inceleme
    kullanici["kullanici<br/>Platform · 2/hf"]:::monolit
    bildirim["bildirim<br/>Platform · 6/hf"]:::monolit
    raporlama["raporlama<br/>Platform · 8/hf"]:::monolit
  end
  subgraph sepet_odeme_kampanya_birim["sepet+odeme+kampanya (birlesik)"]
    sepet["sepet<br/>Sepet-Odeme · 7/hf"]:::inceleme
    odeme["odeme<br/>Sepet-Odeme · 4/hf"]:::inceleme
    kampanya["kampanya<br/>Sepet-Odeme · 12/hf"]:::inceleme
  end
  subgraph siparis_stok_birim["siparis+stok (birlesik)"]
    siparis["siparis<br/>Lojistik · 5/hf"]:::inceleme
    stok["stok<br/>Lojistik · 4/hf"]:::birlesik
  end
  sepet -.->|6| stok
  sepet -->|5| kampanya
  sepet -.->|3| katalog
  sepet -.->|1| kullanici
  kampanya -.->|3| katalog
  katalog -.->|2| stok
  katalog -.->|1| kampanya
  katalog -->|1| yorum
  arama -->|1| katalog
  odeme -->|2| sepet
  odeme -->|2| kampanya
  odeme -.->|1| kullanici
  odeme -.->|1| siparis
  siparis -->|3| stok
  siparis -.->|2| kargo
  siparis -.->|1| bildirim
  siparis -.->|1| kullanici
  kargo -->|1| bildirim
  yorum -->|1| kullanici
  yorum -.->|1| siparis
  raporlama -.->|1| siparis
  raporlama -.->|1| odeme
  classDef monolit fill:#eceff1,stroke:#546e7a
  classDef servis fill:#dbeafe,stroke:#1d4ed8
  classDef birlesik fill:#dcfce7,stroke:#15803d
  classDef inceleme fill:#fef3c7,stroke:#b45309,stroke-width:2px
```

## Gemini Decision'ın modül bazlı karar raporu

Ana eşik (0,50) ile uygulanan kararlar. ms sütunu her kararın `CLOCK_MONOTONIC` ile ölçülen süresi (ortalama 588 ms, en yavaş 707 ms, katalog).

| Modül     | Ekip        | Değ./hf | Gemini Decision kararı | Dağıtım birimi | ms  | Not                                                                |
|-----------|-------------|---------|------------------------|----------------|-----|--------------------------------------------------------------------|
| katalog   | Vitrin      | 6       | modülde kalsın (%57)   | monolit        | 707 |                                                                    |
| arama     | Vitrin      | 9       | modülde kalsın (%42)   | monolit        | 668 | ⚠ Gemini Decision emin değil (düşük güven), insan mimar incelemeli |
| yorum     | Vitrin      | 3       | modülde kalsın (%56)   | monolit        | 489 |                                                                    |
| sepet     | Sepet-Odeme | 7       | birleştir (%47)        | monolit        | 556 | ⚠ Gemini Decision emin değil (düşük güven), insan mimar incelemeli |
| odeme     | Sepet-Odeme | 4       | birleştir (%45)        | monolit        | 633 | ⚠ Gemini Decision emin değil (düşük güven), insan mimar incelemeli |
| kampanya  | Sepet-Odeme | 12      | birleştir (%43)        | monolit        | 598 | ⚠ Gemini Decision emin değil (düşük güven), insan mimar incelemeli |
| siparis   | Lojistik    | 5       | birleştir (%49)        | monolit        | 557 | ⚠ Gemini Decision emin değil (düşük güven), insan mimar incelemeli |
| stok      | Lojistik    | 4       | modülde kalsın (%55)   | monolit        | 569 |                                                                    |
| kargo     | Lojistik    | 3       | modülde kalsın (%47)   | monolit        | 568 | ⚠ Gemini Decision emin değil (düşük güven), insan mimar incelemeli |
| kullanici | Platform    | 2       | modülde kalsın (%77)   | monolit        | 602 |                                                                    |
| bildirim  | Platform    | 6       | modülde kalsın (%82)   | monolit        | 570 |                                                                    |
| raporlama | Platform    | 8       | modülde kalsın (%72)   | monolit        | 540 |                                                                    |

Eşik başına dağıtım birimi (0,40 ve 0,30 duyarlılık analizi):

| Modül     | Model kararı         | Sonra eşik 0,50 (ana) | Sonra eşik 0,40 (duyarlılık) | Sonra eşik 0,30 (duyarlılık) |
|-----------|----------------------|-----------------------|------------------------------|------------------------------|
| katalog   | modülde kalsın (%57) | monolit               | monolit                      | monolit                      |
| arama     | modülde kalsın (%42) | monolit               | monolit                      | monolit                      |
| yorum     | modülde kalsın (%56) | monolit               | monolit                      | monolit                      |
| sepet     | birleştir (%47)      | monolit               | sepet+odeme+kampanya         | sepet+odeme+kampanya         |
| odeme     | birleştir (%45)      | monolit               | sepet+odeme+kampanya         | sepet+odeme+kampanya         |
| kampanya  | birleştir (%43)      | monolit               | sepet+odeme+kampanya         | sepet+odeme+kampanya         |
| siparis   | birleştir (%49)      | monolit               | siparis+stok                 | siparis+stok                 |
| stok      | modülde kalsın (%55) | monolit               | siparis+stok                 | siparis+stok                 |
| kargo     | modülde kalsın (%47) | monolit               | monolit                      | monolit                      |
| kullanici | modülde kalsın (%77) | monolit               | monolit                      | monolit                      |
| bildirim  | modülde kalsın (%82) | monolit               | monolit                      | monolit                      |
| raporlama | modülde kalsın (%72) | monolit               | monolit                      | monolit                      |

## Nasıl çalışıyor

1. **Veri (`data/`).** 12 modül, 4 ekip, 22 çağrı kenarı ve 6 kullanıcı akışı var. Sohbetli çekirdek sepet ↔ stok ↔ kampanya üçlüsü (istek başına 6 ve 5 çağrı). Raporlama, bildirim ve kargo gevşek bağlı. Seçenekleri de `data/secenekler.yml` dosyasından okuyorum, kodda sabit seçenek yok.
2. **Karar.** `KararVerici` her modül için bir kart hazırlıyor: ekip, haftalık değişiklik, veri sahipliği, durumsuzluk, en yoğun 3 komşu ve geçtiği akışlar. Kartı mevcut `GeminiDecisionClient` ya da `OpenRouterDecisionClient` üzerinden gönderiyor. Yanıtı `case/in` ile ayrıştırıyor. Beklenmeyen şekil gelirse hata veriyor (fail-closed). Ağ hatasında 3 kez deniyor. Her kararın süresini `CLOCK_MONOTONIC` ile ms cinsinden ölçüyor.
3. **TRIZ uygulaması (`topoloji.rb`).**
   - *ayrı servis*: modül kendi servisine çıkar (koşulda ayırma).
   - *modülde kalsın*: modül, modüler monolit çekirdeğinde kalır.
   - *birleştir* (#5): başlangıç monolit. Modül, birleştirme komşusuyla birlikte monolitten tek bir dağıtım birimi olarak çıkıyor, komşu "modülde kalsın" demiş olsa bile. Komşuyu aşağıdaki kurala göre kod seçiyor. Aynı komşuyu seçen ya da birbirini seçen modüller aynı birimde buluşuyor (0,40'ta sepet, odeme ve kampanya). Komşu "ayrı servis" demişse modül o servise katılıyor. Komşunun kararı insan incelemesine düşmüşse (Hiçbiri, düşük güven ya da red) program o modülü taşımıyor, birleşim de uygulanmıyor ve raporda işaretleniyor.
   - *Hiçbiri*, güven `MIN_CONFIDENCE` altında ya da red: program karar uydurmuyor, modülü monolitte bırakıyor ve "⚠ insan mimar incelemeli" diye işaretliyor.
4. **Simülasyon (`simulasyon.rb`).** Her istek için uç noktanın çağrı izini yürütüyorum. Aynı birim içindeki çağrı 5 µs sürüyor. Birim sınırını geçen çağrı log-normal bir ağ atlaması artı serileştirme süresi ekliyor. Değişiklikleri modül başına Poisson(λ = haftalık değişiklik) ile üretiyorum. Değişikliklerin %10'u paylaşılan tablonun şemasına dokunuyor ve o tabloyu kullanan birimleri de yeniden dağıtıyor. Bağımsız olmayan değişiklik bir sonraki release trenini bekliyor. Üç yapılandırma her tohumda aynı rastgele sayı dizisini tüketiyor, böylece karşılaştırma eşleştirilmiş oluyor. Rastgeleliği yalnızca burada ve yalnızca `Random.new(tohum)` ile kullanıyorum. Kararlar her zaman modelden geliyor.
5. **Oyun.** Her modülde sen 1–4 arasında tahmin ediyorsun, model de aynı anda arka plandaki bir `Thread` içinde karar veriyor. Karnede modelin olasılıkları, senin seçimin ve cezan görünüyor. Ceza farka göre `case/when` ve Range ile hesaplanıyor. Fark, modelin 1. tercihinin olasılığından senin seçiminin olasılığını çıkarınca bulunuyor: 0 → 0 ceza, 0,10'un altı → 1, 0,50'nin altı → 2, daha fazlası → 5. Örnek:

   ```
   odeme (Jev 184 ms)
     Model : %71 ayrı servis | %18 modülde kalsın | %8 birleştir | %3 Hiçbiri
     Sen   : modülde kalsın (modelin 2. tercihi) → 5 ceza        # fark 0,71 − 0,18 = 0,53
   ```

   Turun sonunda toplam ceza, en hızlı ve en yavaş karar (`minmax_by`) ve rozet (Jev'in İkizi / Kaşif / Asi Mimar) çıkıyor. Son olarak senin tahminlerinden kurulan topolojiyi aynı simülasyonla ölçüp modelin mimarisiyle yan yana koyuyorum.

## Ekip sınırı ve birleştirme kuralı

**Ekip sınırı.** Her modülün tek bir sahibi var (`data/moduller.yml` içindeki `ekip` alanı). Bir dağıtım birimi tek ekibin modüllerini taşıyorsa ekip sınırı içinde kalır. İki ya da daha fazla ekibin modülünü taşıyorsa sınırı aşar. Simülasyon sınırı aşan birimi ortak release trenine bağlı sayıyor. Bu birimdeki bir değişiklik bağımsız sayılmıyor ve bir sonraki treni bekliyor. Bir değişikliği bağımsız saymak için iki koşul arıyorum: yalnızca kendi dağıtım birimi yeniden dağıtılmalı ve o birim ekip sınırı içinde kalmalı.

**Birleştirme kuralı.** Model bir modül için "birleştir" derse, kod birleşeceği komşuyu şöyle seçiyor:

1. Modülün aynı ekipten çağrıştığı komşuları arasından istek başına en çok çağrılanı seçiyor (iki yönlü toplam; eşitlikte ada göre).
2. Aynı ekipten çağrıştığı komşu yoksa istek başına en çok çağrılan komşuya düşüyor. Bu birleşim ekip sınırını aşıyor. Karar raporu o satıra "⚠ birleşim ekip sınırını aşıyor (komşu: ekip), bağımsız dağıtımı düşürür" yazıyor.

Gerekçe: Conway yasasına göre dağıtım birimleri ekip yapısını izlemeli. #5 Birleştirme sohbetli modülleri bir araya getirip ağ atlamasını kaldırıyor, ama ekip sınırını aşan bir birleşim ekipleri yine ortak bir yayın takvimine bağlıyor. Yani bu birleşim bir çelişkiyi çözerken diğerini geri getiriyor. Bu veride kural şunları seçiyor: sepet → kampanya (Sepet-Odeme), kampanya → sepet, stok → siparis (Lojistik). En yoğun komşuya baksaydım sepet → stok olurdu ve ekip sınırını aşardı. Platform ekibinin kullanici, bildirim ve raporlama modüllerinin aynı ekipten çağrıştığı komşusu yok. Bu modüllerde "birleştir" kararı sınırı aşıyor ve raporda işaretleniyor. Model de bu bilgiyi görüyor, çünkü modül kartı "Birleştir seçilirse birleşeceği komşu: kampanya [aynı ekip]" satırını içeriyor.

## Testler

`test/vaka13/` ağa çıkmıyor. Sahte taşıyıcı (`FakeTransport`) ve sahte istemci (`ScriptedClient`, `SahteModel`) kullanıyor. Testlerin kapsadıkları: Gemini ve Jev yanıtının ayrıştırılması, Hiçbiri / düşük güven / red, beklenmeyen yanıt şekli, 3 deneme, kararlardan topoloji kurma, birleştirin doğru komşuyu seçmesi, birim sınırı geçen çağrının ağ atlaması sayılması, bağımsız dağıtım oranı ve patlama yarıçapının elle hesaplanan örnekte doğrulanması, ceza Range sınırları, StringIO ile geçersiz girdinin tekrar sorulması, aynı tohumun aynı sonucu vermesi, CLI uçtan uca (`--sahte`, `olc`, `grafik`, anahtar yok). Ayrıca bir kural testi rastgeleliğin simülasyon dışına sızmadığını denetliyor. Önceki ödevin testleri de aynı paketin içinde çalışıyor.

## Kaynaklar

- K. Rea, "TRIZ and Software — 40 Principle Analogies", *The TRIZ Journal*, 2001.
- D. Mann, "TRIZ For Software?", *The TRIZ Journal*, 2004.
- Jev + TRIZ fikri: YZM379, Dr. Nurettin ŞENYER.

## Önceki ödev: genel TRIZ oyunu

`ruby yenilik.rb` hâlâ çalışıyor ve testleri yeşil. Eski README'yi [docs/onceki-odev.md](docs/onceki-odev.md) dosyasına taşıdım.
