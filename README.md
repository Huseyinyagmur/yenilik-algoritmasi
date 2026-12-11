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

> **Yer tutucu.** Bu tabloyu gerçek karar modeliyle henüz ölçmedim. Geliştirme ortamında API anahtarı yoktu, ben de sahte modelin sayılarını buraya koymadım. Doldurmak için anahtarı kabuğunda tanımla, `ruby uygulama.rb olc` çalıştır ve `docs/olcum.md` içindeki tabloyu buraya yapıştır.

| Metrik | Önce-A (monolit) | Önce-B (naif mikroservis) | Sonra (Jev + TRIZ) |
|---|---|---|---|
| Bağımsız dağıtılabilen değişiklik (%) | … | … | … |
| Değişiklik başına yeniden dağıtılan modül (adet) | … | … | … |
| Ortalama dağıtım bekleme (sa) | … | … | … |
| p50 gecikme (ms) | … | … | … |
| p95 gecikme (ms) | … | … | … |
| İstek başına ağ atlaması (adet) | … | … | … |
| Dağıtım birimi / servis (adet) | … | … | … |
| İşletim maliyeti (₺/ay) | … | … | … |
| Jev karar süresi (ms, ort. / maks.) | — | — | … |

- Karar modeli ve sürümü: … (`olc` çıktısı sağlayıcıyı ve model sürümünü yazar; Jev tarihli sürüm döndürür, Gemini yanıtında sürüm alanı yok)
- Koşu tohumları: 1301, 1302, 1303, 1304, 1305 (`data/maliyet.yml`). Her koşu 10 000 istek ve 4 haftalık değişiklik akışı simüle eder.
- Ortam: ruby 3.4.11 (2026-09-23 revision 592f1ffdb3) +PRISM [x64-mingw-ucrt], Windows 11, 20 çekirdek. Ölçüm bu makinede 1 saniyenin altında bitiyor.

## Çalıştırma

```bash
export GEMINI_API_KEY=...            # PowerShell: $env:GEMINI_API_KEY = "..."   (varsayılan: Gemini Decision 1)
# ya da Jev:
export DECISION_PROVIDER=openrouter OPENROUTER_API_KEY=...   # model: typesafe/jev-1.14

ruby uygulama.rb                 # demo: vaka kartı, bağımlılık grafiği, mimar oyunu (canlı ms), karar raporu, özet tablo
ruby uygulama.rb olc             # 5 koşulu ölçüm, Markdown tablo -> docs/olcum.md
ruby uygulama.rb olc --canli     # kararları modele yeniden sor (data/kararlar.json güncellenir)
ruby uygulama.rb grafik          # Mermaid bağımlılık grafiği -> docs/grafik.md
ruby uygulama.rb --sahte         # anahtarsız demo yedeği, ekranda "SAHTE MODEL" yazar

rake test                        # ya da: ruby -Itest -e 'Dir["test/**/*_test.rb"].each { require_relative it }'
```

Ruby 3.4.11 (`.ruby-version`) yeterli. Gem bağımlılığı yok. Anahtar yalnızca ortam değişkeninden okunur, koda ve dosyaya girmez. Anahtar yoksa program Türkçe bir mesajla 1 koduyla çıkar. `olc` önce `data/kararlar.json` dosyasına bakar. Dosya varsa anahtar istemeden aynı kararlarla ölçer.

İsteğe bağlı değişkenler: `DECISION_MODEL`, `MIN_CONFIDENCE` (varsayılan 0.5, altında kalan karar uygulanmaz), `NO_COLOR`.

## Yapamadıklarım

- **Gerçek ölçüm tablosu yok.** Geliştirme ortamında anahtar bulunmadığı için Jev/Gemini kararlarını alamadım. Tablo ve karar raporu yer tutucu olarak duruyor.
- **Simülasyon sabitleri varsayım.** Ağ atlaması (log-normal, ortanca 3 ms), modül içi iş (ortanca 1,5 ms), ₺ maliyetleri, nöbet saatleri ve release treni aralığı `data/maliyet.yml` dosyasında duruyor, her birinin yanında gerekçesi yazıyor. Bunları hiçbir sistemden ölçmedim.
- **Gerçek bir Rails kod tabanını taramadım.** Modüller, çağrı grafiği ve çağrı izleri kurgusal. Çağrıları sıralı kabul ettim. Paralel çağrı, önbellek, ağ geçidi atlaması ve veritabanı süresi modelde yok.
- **"Bağımsız" tanımı bir model varsayımı.** Ekip sınırı tanımı ve birleştirme kuralı aşağıda, "Ekip sınırı ve birleştirme kuralı" bölümünde. Gerçek bir şirkette ekipler ortak servisi tren olmadan da koordine edebilir. Model bu durumu en kötü haliyle (ortak release treni) sayıyor.
- **İkincil ilke (#10 Ön eylem, toplu çağrı API'si) eklemedim.**
- Jev'in Hiçbiri dediği ya da emin olmadığı modüller gerçek ölçümden sonra karar raporunda ⚠ ile görünecek. Program bu modülleri monolitte bırakıyor.

---

## Bağımlılık grafiği

Dağıtım birimi sınırını geçen her çağrıyı kesikli okla çizdim, çünkü o çağrı bir ağ atlamasına dönüşüyor. Okların üzerindeki sayı istek başına çağrı adedini gösteriyor. Sonra grafiğini `ruby uygulama.rb grafik` komutu, `data/kararlar.json` oluştuktan sonra `docs/grafik.md` dosyasına yazıyor.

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

### Sonra: Jev + TRIZ

> Yer tutucu: `ruby uygulama.rb olc` ve ardından `ruby uygulama.rb grafik` çalıştırınca `docs/grafik.md` dosyasında oluşuyor.

## Jev'in modül bazlı karar raporu

> Yer tutucu: `docs/olcum.md` içindeki "Modül bazlı karar raporu" tablosunu buraya yapıştır.

## Nasıl çalışıyor

1. **Veri (`data/`).** 12 modül, 4 ekip, 22 çağrı kenarı ve 6 kullanıcı akışı var. Sohbetli çekirdek sepet ↔ stok ↔ kampanya üçlüsü (istek başına 6 ve 5 çağrı). Raporlama, bildirim ve kargo gevşek bağlı. Seçenekleri de `data/secenekler.yml` dosyasından okuyorum, kodda sabit seçenek yok.
2. **Karar.** `KararVerici` her modül için bir kart hazırlıyor: ekip, haftalık değişiklik, veri sahipliği, durumsuzluk, en yoğun 3 komşu ve geçtiği akışlar. Kartı mevcut `GeminiDecisionClient` ya da `OpenRouterDecisionClient` üzerinden gönderiyor. Yanıtı `case/in` ile ayrıştırıyor. Beklenmeyen şekil gelirse hata veriyor (fail-closed). Ağ hatasında 3 kez deniyor. Her kararın süresini `CLOCK_MONOTONIC` ile ms cinsinden ölçüyor.
3. **TRIZ uygulaması (`topoloji.rb`).**
   - *ayrı servis*: modül kendi servisine çıkar (koşulda ayırma).
   - *modülde kalsın*: modül, modüler monolit çekirdeğinde kalır.
   - *birleştir* (#5): modül, birleştirme komşusuyla aynı birime girer. Komşuyu aşağıdaki kurala göre kod seçiyor. Komşu nereye gidiyorsa birleşen modül de oraya gidiyor. Karşılıklı birleştir diyen modüller kendi birleşik servisini kuruyor.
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
