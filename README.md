# Yenilik Algoritması: TRIZ x Jev

Terminalde oynanan bir problem çözme oyunu. Bir niyet yazarsın. Ardından üç şey seçersin: iyileştirmek istediğin problemi, bu problemi çözerken neyin bozulacağını (TRIZ çelişkisi) ve çelişki matrisinden gelen çözümü. Her adımda aynı soruyu Jev adlı karar modeli de paralel olarak yanıtlar. Oyunun sonundaki karnede iki seçim yan yana durur ve puanın, modelin senin seçimine verdiği olasılığa göre hesaplanır.

## 1. Kavramlar

**System 1 ve System 2.** Kahneman'ın ayrımı burada şöyle karşılık bulur:
- **System 2:** Klasik generative LLM. Serbest metin üretir; esnektir ama yavaştır (ders notu referansı 5–11 sn).
- **System 1:** Jev gibi bir karar modeli. Metin üretmez. Sabit bir seçenek kümesinden birini seçer ve her seçeneğe bir olasılık döndürür. OpenRouter dokümanı bu modelleri "System One" olarak sınıflandırır.

**TRIZ çelişkisi.** Bir parametreyi iyileştirdiğinde başka bir parametre kötüleşir. Örnek: performansı önbellekle artırırsan karmaşıklık artar. TRIZ, bu tür çelişkiler için 40 buluş ilkesi önerir. Projedeki `contradiction_matrix.rb` dosyası bu matrisin yazılım mühendisliğine uyarlanmış küçük bir sürümüdür. Örnek ilkeler: #1 Bölme, #10 Ön eylem, #15 Dinamiklik, #24 Aracı, #35 Parametre değişimi.

## 2. Kurulum ve çalıştırma

Gereksinimler:
- **Ruby 3.4.** `.ruby-version` dosyasındaki sürüm 3.4.11'dir.
- **Gem bağımlılığı yok.** Proje yalnızca standart kütüphaneyi kullanır: `net/http`, `json`, `minitest`, `rake`.

**OpenRouter anahtarı:**
1. https://openrouter.ai adresinde hesap aç.
2. https://openrouter.ai/keys sayfasında bir anahtar oluştur ve hesabına kredi yükle.
3. Anahtarı yalnızca terminal oturumunda tanımla:

```bash
export OPENROUTER_API_KEY=...            # bash / zsh
$env:OPENROUTER_API_KEY = "..."          # PowerShell
ruby yenilik.rb
ruby yenilik.rb --llm-olc                # gerçek LLM süre ölçümüyle (LLM_MODEL gerekir)
```

> **Anahtar bu repoda yoktur ve hiçbir zaman olmamalıdır.** Program anahtarı yalnızca `ENV.fetch("OPENROUTER_API_KEY")` ile okur. Anahtar tanımlı değilse Türkçe bir hata mesajıyla çıkar. `.gitignore` dosyası `.env`, `.env.*` ve `*.key` dosyalarını dışarıda tutar.

| Ortam değişkeni | Varsayılan | Görevi |
|---|---|---|
| `OPENROUTER_API_KEY` | yok (zorunlu) | OpenRouter anahtarı |
| `DECISION_MODEL` | `typesafe/jev-1.14` | Karar modeli |
| `MIN_CONFIDENCE` | `0.5` | Fail-closed güven eşiği |
| `LLM_MODEL` | yok | `--llm-olc` ile ölçülecek LLM (OpenRouter model kimliği) |
| `NO_COLOR` | yok | Tanımlıysa ANSI renkleri kapanır. Çıktı TTY değilse renkler zaten kapalıdır. |

Windows'ta Türkçe karakterler bozuk görünürse önce `chcp 65001` komutunu çalıştır.

**API notu:** OpenRouter Decisions API (`POST https://openrouter.ai/api/alpha/decisions`) **alpha aşamasındadır ve şema değişebilir.** Dokümanın ifadesi: "Alpha: the shape may change". İstemci, resmi dokümandaki şemaya göre yazıldı. Şemanın özeti:
- İstekte `model`, `state` ve `questions` alanları bulunur. Her soru `{type: "choice", instructions, criteria}` biçimindedir.
- Yanıtta `answers.<anahtar>.choice` ve `answers.<anahtar>.probabilities` alanları okunur.

Test edilen model sürümü: _gerçek çalıştırma çıktısından eklenecek_

## 3. Fortune 500 + Jev kullanım senaryosu: Workday

**Şirket.** Workday, Fortune 500 2026 listesinde 430. sıradadır ([Fortune şirket profili](https://fortune.com/company/workday/)).

**Çözülen problem.** Workday, yapay zekâ asistanı Sana'yı İK, finans ve BT yazılımının yeni ana ekranı yaptı. Sana, kullanıcı yazarken arayüzü anlık olarak kurar. Arayüzü bir LLM çizmez; Jev, Workday'in önceden tasarladığı bileşenler arasından seçim yapar. The New Stack'in anlattığı demoda iki örnek var:
- Maaş sorusu, tutarı tıklamayla açılan bir kart getirdi.
- İzin isteği bir tarih seçici açtı.

Workday, Jev'e tasarım sistemindeki tüm atomik bileşenleri verdi ve seçim mantığını koda gömmedi ([The New Stack, 13 Eki 2026](https://thenewstack.io/workday-is-using-typesafes-jev-to-build-user-interfaces-on-the-fly/)).

**Bağımsız doğrulama.** Workday'in resmi alt işlemci (subprocessor) listesinde "TypeSafe AI, Inc." yer alır:
- Konum: Amerika Birleşik Devletleri.
- İşlevler: doğal dil işleme, niyet sınıflandırma, güven puanlama.
- Kapsam: tüm ürün hatları.
- Listenin değişiklik geçmişinde bu kaydın 9 Ekim 2026'da eklendiği yazar ([Workday Subprocessors PDF, "Last Updated: December 1, 2026"](https://www.workday.com/content/dam/web/en-us/documents/legal/workday-subprocessors.pdf)).

**Neden LLM değil de Jev?**
- **Hız.** Workday'in Chief AI Officer'ı ve Sana'nın kurucusu Joel Hellermark, modelin tüm arayüzü ürettiği klasik generative UI yaklaşımını "quite slow" olarak niteledi. Ona göre bir sınıflandırma modeline bileşenleri seçtirmek işi "literally ... instantly" yapıyor. TypeSafe, Jev'in 70–500 ms içinde yanıt verdiğini söylüyor (TypeSafe'in iddiası, The New Stack aracılığıyla).
- **Sabit seçenek kümesi.** Jev metin üretmez. Uygulama verisini ve tipli soruları alır; en fazla 255 seçenekten birini, bir skoru ya da evet/hayır yanıtını döndürür. Ekrana yalnızca önceden tasarlanmış parçalar gelebilir.
- **Kalibre olasılık.** Her yanıtla birlikte bir olasılık döner. OpenRouter dokümanı bu modelleri "calibrated probability distributions" döndüren modeller olarak tanımlar. Bu projede düşük güvenli kararları reddetmek (fail-closed) bu olasılık sayesinde mümkündür.
- **Maliyet.** OpenRouter'ın Jev eğitiminde Jev'in yalnızca giriş token'larından ücretlendirildiği ve çıkış token'larının ücretsiz olduğu yazar. The New Stack'in aktardığı OpenRouter testinde (Banking77) iki sonuç var:
  - Jev: medyan 175 ms, %81 doğruluk.
  - Claude Opus 5: %84,4 doğruluk, 2,3 sn, yaklaşık 22 kat maliyet.

**Çekinceler.**
- TypeSafe, "Fortune 500'ün üçte biri Jev kullanıyor" diyor ama bu şirketlerin adını vermiyor. Andreessen Horowitz'in duyurusu bu oranı %25 olarak veriyor. Bu README yalnızca adı açıkça geçen ve bağımsız olarak doğrulanan Workday örneğini kullanır.
- Workday, uygun bileşen bulunmadığında Sana'nın ne yaptığını açıklamadı.
- TypeSafe'in kendi dokümanına göre Jev ilk listelenen seçeneğe eğilimlidir. Bu projede `other`/`none` seçeneklerinin hep sonda olmasının nedeni budur.
- Buradaki "TypeSafe", Scala/Akka şirketi Typesafe (bugünkü Lightbend) ile ilgisi olmayan bir yapay zekâ şirketidir.

**Kaynakça** (erişim tarihi: 4 Aralık 2026)
1. F. Lardinois, "Workday is using TypeSafe's Jev to build user interfaces on the fly", The New Stack, 13 Eki 2026. https://thenewstack.io/workday-is-using-typesafes-jev-to-build-user-interfaces-on-the-fly/
2. Workday, "Subprocessors" (PDF, son güncelleme 1 Ara 2026). https://www.workday.com/content/dam/web/en-us/documents/legal/workday-subprocessors.pdf
3. Fortune, "Workday: Company Profile, Rankings" (Fortune 500 2026: #430). https://fortune.com/company/workday/
4. OpenRouter, "Decisions" (kılavuz ve API referansı). https://openrouter.ai/docs/guides/features/decisions , https://openrouter.ai/docs/api/reference/decisions
5. OpenRouter, "Jev tutorial". https://openrouter.ai/docs/guides/community/jev-tutorial

## 4. Puanlama, ceza, seviye ve rozetler

Puanlama, modelin **senin seçimine verdiği olasılığa** dayanır. Bütün kurallar `lib/yenilik/scoring.rb` dosyasında sabit olarak tanımlıdır.

| Durum | Ceza | XP |
|---|---|---|
| Modelin 1. seçimini yaptın | 0 | +10 |
| Modelin 2. seçimini yaptın | 2 | +5 |
| Diğer seçenekler | `1 + round((1 − p_senin) × 4)`, yani 1–5 | 0 |
| Model eminken (p_max ≥ 0,9) farklı seçim yaptın | yukarıdakine ek **+1** | – |
| Fail-closed ya da karar yok | puanlanmaz (0) | 0 |

**Tur kazanma:** turdaki toplam XP'den toplam ceza çıkarılır. Sonuç en az 10 ise tur kazanılır.

| Seviye | Toplam XP |
|---|---|
| Çaylak | 0 |
| Kalfa | 30 |
| Usta | 70 |
| TRIZ Ustası | 120 |

| Rozet | Koşul |
|---|---|
| Refleks Ustası | Üç adımın üçünde de modelin 1. seçimini yapmak (adımların hepsi puanlanmış olmalı) |
| Ters Köşe | Modelin %10'un altında olasılık verdiği bir seçeneği seçip yine de turu kazanmak |
| Çelişki Avcısı | Çelişki adımında (3a) modelin 1. seçimini yapmak |

Birden fazla tur oynanabilir. Karneden sonra "Yeni tur? (e/h)" sorusu gelir. Toplam XP, seviye, rozetler ve tur geçmişi turlar boyunca korunur.

## 5. Fail-closed davranışı

- **Model belirsizse:** Model `other` ya da `none` seçerse, veya en yüksek olasılık `MIN_CONFIDENCE` eşiğinin (varsayılan 0,5) altında kalırsa iki şey olur. Hem o adımda hem karnede sarı bir uyarı görünür: **"⚠ Karar modeli bu seçeneklerde doğru cevap olmadığını düşünüyor / emin değil — öneriyi körü körüne uygulama."** Adım `FAIL-CLOSED` olarak işaretlenir ve puanlanmaz; ceza da verilmez.
- **Model ulaşılamazsa:** Ağ hatası, zaman aşımı, HTTP hatası (401/429/5xx...), bozuk JSON, eksik alan ya da model reddi (`refusal`) durumunda program çökmez. Adım "model ulaşılamadı — karar yok" olarak işaretlenir ve puanlanmaz.
- **Rastgele yerine koyma yok.** Kodda `rand`, `shuffle`, `sample` ya da `Random` yoktur. Model kararı yoksa onun yerine rastgele bir seçim konmaz. Serbest metin üreten bir chatbot da kullanılmaz; kararlar her zaman gerçek API'den gelir.

## 6. Örnek terminal çıktısı

_Gerçek API anahtarıyla yapılan bir çalıştırmanın çıktısı buraya eklenecek (ANSI kodları temizlenmiş olarak)._

## 7. Hız ölçümü ve testler

**Hız ölçümü.**
- Her Jev çağrısının süresi `Process.clock_gettime(Process::CLOCK_MONOTONIC)` ile ms cinsinden ölçülür.
- Süre adımdan hemen sonra ve karnede gösterilir. Karnenin altında ortalama, min ve max değerleri yer alır.
- Karnenin altındaki "System 1 vs System 2" kutusu varsayılan olarak **ders notu referansını** kullanır: generative LLM için 5–11 sn. Bu bir **referans** değerdir, o çalıştırmada ölçülmemiştir.
- `--llm-olc` bayrağıyla aynı soru `LLM_MODEL` ile OpenRouter chat completions üzerinden gerçekten sorulur ve karşılaştırma bu gerçek ölçümle yapılır. LLM'in yanıt metni oyunda kullanılmaz.

**Testler.**
```bash
rake test
ruby -Itest -Ilib -e 'Dir["test/**/*_test.rb"].each { require_relative _1 }'
```
Testler ağsızdır:
- HTTP katmanı sahte bir taşıyıcıyla değiştirilir.
- Gerçek bir istek denenirse `NetworkDisabledError` fırlatılır ve test kırılır.
- Ortamdaki gerçek anahtar testlerde kullanılmaz.

Kapsanan konular:
- Puanlama ve rozetler.
- Matrisin bütünlüğü.
- Dokümandaki şemaya uygun ayrıştırma.
- 401/429/500, zaman aşımı, bozuk JSON ve eksik alanlar.
- Karne formatı ve `NO_COLOR`.
- Uçtan uca oyun akışı: paralel thread, fail-closed, çoklu tur.
- CLI: anahtar yokken çıkış, Ctrl+C.
