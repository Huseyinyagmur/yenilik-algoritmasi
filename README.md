# Yenilik Algoritması: TRIZ x System 1 karar modeli

Terminalde oynanan bir problem çözme oyunu. Bir niyet yazarsın. Ardından üç şey seçersin: iyileştirmek istediğin problemi, bu problemi çözerken neyin bozulacağını (TRIZ çelişkisi) ve çelişki matrisinden gelen çözümü. Her adımda aynı soruyu bir **System 1 karar modeli** de paralel olarak yanıtlar. Varsayılan model Google **Gemini Decision 1**'dir; alternatif olarak OpenRouter üzerinden **TypeSafe Jev** kullanılabilir. Oyunun sonundaki karnede iki seçim yan yana durur ve puanın, modelin senin seçimine verdiği olasılığa göre hesaplanır.

## 1. Kavramlar

**System 1 ve System 2.** Kahneman'ın ayrımı burada şöyle karşılık bulur:
- **System 2:** Klasik generative LLM. Serbest metin üretir; esnektir ama yavaştır (ders notu referansı 5–11 sn).
- **System 1:** Karar modeli. Metin üretmez. Sabit bir seçenek kümesinden birini seçer ve her seçeneğe kalibre bir olasılık döndürür. Bu projede iki karar modeli desteklenir:
  - **Gemini Decision 1** (`gemini-decision-1`): Google dokümanına göre soruları "tek bir prefill geçişinde" değerlendirir, "sıfır çıkış token'ı" üretir ve her seçenek için olasılıkla birlikte bir `confidence` değeri döndürür.
  - **TypeSafe Jev** (`typesafe/jev-1.14`): OpenRouter Decisions API üzerinden çalışır. Aynı tipte soru alır, aynı şekilde seçim ve olasılık dağılımı döndürür.

Karar modeli, sınırlı bir seçenek kümesinden seçim yapılan işler için LLM'den daha uygundur: daha hızlıdır, çıktısı her zaman geçerli bir seçenektir ve olasılık değeri sayesinde emin olmadığı durum ölçülebilir. Bu projedeki fail-closed davranışı tam olarak bu olasılığa dayanır.

**TRIZ çelişkisi.** Bir parametreyi iyileştirdiğinde başka bir parametre kötüleşir. Örnek: performansı önbellekle artırırsan karmaşıklık artar. TRIZ, bu tür çelişkiler için 40 buluş ilkesi önerir. Projedeki `contradiction_matrix.rb` dosyası bu matrisin yazılım mühendisliğine uyarlanmış küçük bir sürümüdür. Örnek ilkeler: #1 Bölme, #10 Ön eylem, #15 Dinamiklik, #24 Aracı, #35 Parametre değişimi.

## 2. Kurulum ve çalıştırma

Gereksinimler:
- **Ruby 3.4.** `.ruby-version` dosyasındaki sürüm 3.4.11'dir.
- **Gem bağımlılığı yok.** Proje yalnızca standart kütüphaneyi kullanır: `net/http`, `json`, `minitest`, `rake`.

### Birincil yol: Google Gemini Decision (ücretsiz katman)
1. https://aistudio.google.com/apikey adresinde Google hesabınla giriş yap ve bir API anahtarı oluştur. Ücretsiz katman için faturalandırma (billing) kurman gerekmez; Google dokümanına göre billing yalnızca ücretli katmana geçmek içindir. AI Studio dışında oluşturulmuş ya da içe aktarılmış projelerde ücretsiz katman için proje doğrulaması istenebilir.
   Yeni anahtarlar `AQ.` ile, eski anahtarlar `AIza` ile başlar. Program formatı kontrol etmez, yalnızca anahtarın boş olmadığına bakar. Anahtar yalnızca `x-goog-api-key` başlığında gönderilir; URL'ye ve `Authorization: Bearer` başlığına konmaz.
2. Anahtarı yalnızca terminal oturumunda tanımla ve programı çalıştır:

```bash
export GEMINI_API_KEY=...                # bash / zsh
$env:GEMINI_API_KEY = "..."              # PowerShell
ruby yenilik.rb
ruby yenilik.rb --llm-olc                # + gerçek LLM süre ölçümü (varsayılan: gemini-3.5-flash-lite)
```

PowerShell'de anahtarı yazdırmadan doğru tanımlandığını kontrol etmek için:
```powershell
$env:GEMINI_API_KEY.StartsWith("AQ.") -or $env:GEMINI_API_KEY.StartsWith("AIza")   # True olmalı
```

> **Ücretsiz katman ve veri kullanımı:** Google'ın Gemini API koşullarına göre ücretsiz (unpaid) kullanımda gönderdiğin içerik ve yanıtlar Google ürünlerini geliştirmek için kullanılabilir. İnsan değerlendiriciler bu içerikleri okuyabilir. Bu yüzden oyuna **hassas, gizli veya kişisel bilgi yazma.** Kaynak: [Gemini API Additional Terms, "Unpaid Services"](https://aistudio.google.com/docs/terms.md) ve [fiyatlandırma sayfasındaki](https://aistudio.google.com/docs/pricing.md) Gemini Decision 1 tablosunda "Used to improve our products: Yes (Free Tier)" satırı (erişim: 4 Aralık 2026).

### Alternatif yol: OpenRouter + TypeSafe Jev (kredi gerekir)
1. https://openrouter.ai/keys adresinde bir anahtar oluştur ve hesabına kredi yükle.
2. Sağlayıcıyı seç ve anahtarı tanımla:

```bash
export DECISION_PROVIDER=openrouter
export OPENROUTER_API_KEY=...
export LLM_MODEL=<openrouter-model-kimliği>   # yalnızca --llm-olc için
ruby yenilik.rb
```

> **Anahtarlar bu repoda yoktur ve hiçbir zaman olmamalıdır.** Her sağlayıcı kendi anahtarını yalnızca kendi `ENV.fetch` çağrısıyla okur: `ENV.fetch("GEMINI_API_KEY")` ve `ENV.fetch("OPENROUTER_API_KEY")`. Anahtar tanımlı değilse program Türkçe bir hata mesajıyla çıkar. `.gitignore` dosyası `.env`, `.env.*` ve `*.key` dosyalarını dışarıda tutar.

| Ortam değişkeni | Varsayılan | Görevi |
|---|---|---|
| `DECISION_PROVIDER` | `gemini` | `gemini` ya da `openrouter` |
| `GEMINI_API_KEY` | yok | Gemini anahtarı (gemini için zorunlu) |
| `OPENROUTER_API_KEY` | yok | OpenRouter anahtarı (openrouter için zorunlu) |
| `DECISION_MODEL` | `gemini-decision-1` / `typesafe/jev-1.14` | Karar modeli |
| `MIN_CONFIDENCE` | `0.5` | Fail-closed güven eşiği |
| `LLM_MODEL` | `gemini-3.5-flash-lite` (gemini) / yok (openrouter) | `--llm-olc` ile ölçülecek LLM |
| `NO_COLOR` | yok | Tanımlıysa ANSI renkleri kapanır. Çıktı TTY değilse renkler zaten kapalıdır. |

Windows'ta Türkçe karakterler bozuk görünürse önce `chcp 65001` komutunu çalıştır.

### API notları
- **Gemini Decisions API** **Beta** aşamasındadır (`POST https://generativelanguage.googleapis.com/v1beta/decisions`, başlık `x-goog-api-key`).
  - İstek: `{model, input, questions: {adim: {type: "choice", instructions, criteria}}}`.
  - Yanıt: `answers.adim.choice`, `answers.adim.probabilities` ve `answers.adim.confidence`.
  - Yanıtta model sürümü alanı yoktur. Bu yüzden karnede istenen model kimliği gösterilir.
  - API seçenekleri değerlendirmeden önce alfabetik sıraya dizer, yani bizim gönderdiğimiz sıra Gemini için önemsizdir.
  - Güvenlik filtresi girdiyi engellerse HTTP 400 ve `error.code = safety|prohibited_content|...` döner. Program bunu "karar yok" olarak işaretler.
- **OpenRouter Decisions API** (`POST https://openrouter.ai/api/alpha/decisions`) **alpha aşamasındadır ve şema değişebilir.** Dokümanın ifadesi: "Alpha: the shape may change".
  - İstek: `{model, state, questions}`.
  - Yanıtta tarihli bir model sürümü döner.
- **Test edilen model sürümü:** _başarılı gerçek çalıştırma çıktısından eklenecek_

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
- **Karar alınamazsa:** Ağ hatası, zaman aşımı, HTTP hatası (400/401/403/429/5xx...), bozuk JSON, eksik alan (örneğin `probabilities` yoksa), model reddi (`refusal`) veya Gemini güvenlik filtresi engellemesi durumunda program çökmez. Adım durumuna göre "model ulaşılamadı — karar yok", "model yanıtı geçersiz — karar yok" ya da "model reddetti / girdi engellendi — karar yok" olarak işaretlenir ve puanlanmaz.
- **Rastgele yerine koyma yok.** Kodda `rand`, `shuffle`, `sample` ya da `Random` yoktur. Model kararı yoksa onun yerine rastgele bir seçim konmaz. Serbest metin üreten bir chatbot da kullanılmaz; kararlar her zaman gerçek API'den gelir.

## 6. Örnek terminal çıktısı

### Başarılı çalıştırma (Gemini Decision)

_Gerçek API anahtarıyla yapılan başarılı bir çalıştırmanın çıktısı buraya eklenecek (ANSI kodları temizlenmiş olarak)._

### "Model ulaşılamadı" örneği (gerçek çıktı)

Bu çıktı, sağlayıcı soyutlaması eklenmeden önceki OpenRouter/Jev sürümüyle ve geçersiz bir anahtarla alınmış gerçek bir çalıştırmadan kısaltılmıştır. OpenRouter her istekte HTTP 401 döndürdü. Program çökmedi, rastgele seçim yapmadı ve hiçbir adımı puanlamadı. Ölçülen süreler, karar alınamayan çağrıların gidiş-dönüş süreleridir; bu yüzden ortalamaya dahil edilmedi.

```
── Adım 2 — İyileştirilecek problem ──
   ...
(Jev şu anda arka planda karar veriyor; cevabını karnede göreceksin.)
Seçimin (1-7): 2
✖ Model ulaşılamadı: Kimlik doğrulama başarısız: API anahtarı geçersiz veya eksik (401) - User not found. — bu adım için karar yok, puanlanmayacak.
   ...
=== KARNE ===
+------+------------------+-----------------------+--------------+-------------------+-------------+----------+
| Adım | Senin seçimin    | Modelin 1. seçimi (%) | 2. güçlü (%) | Seçimine olasılık | Puan/Ceza   | Jev (ms) |
+------+------------------+-----------------------+--------------+-------------------+-------------+----------+
| 2    | Yavaş yanıt sür… | KARAR YOK             | —            | —                 | puanlanmadı | 411      |
| 3a   | Sistem karmaşık… | KARAR YOK             | —            | —                 | puanlanmadı | 398      |
| 3b   | Önbellekleme     | KARAR YOK             | —            | —                 | puanlanmadı | 391      |
+------+------------------+-----------------------+--------------+-------------------+-------------+----------+
Seçimine olasılık = senin seçimine modelin verdiği olasılık. Fail-closed ve karar yok adımları puanlanmaz.

  Adım 2 (Problem): Model ulaşılamadı — karar yok (Model ulaşılamadı: Kimlik doğrulama başarısız: API anahtarı geçersiz veya eksik (401) - User not found.). Sen Yavaş yanıt süresi dedin → puanlanmadı.
    ✖ Model ulaşılamadı — karar yok. Rastgele seçim yapılmadı; adım puanlanmadı.
   ...
Jev süreleri: başarılı çağrı yok, ölçüm yapılamadı.
+---------------------------------------------+
| System 1 (Jev) vs System 2 (generative LLM) |
| Jev ölçümü yok; karşılaştırma yapılamadı.   |
+---------------------------------------------+

Tur 1: +0 XP, 0 ceza, net 0 → Tur kazanılamadı
```

## 7. Hız ölçümü ve testler

**Hız ölçümü.**
- Her karar çağrısının süresi `Process.clock_gettime(Process::CLOCK_MONOTONIC)` ile ms cinsinden ölçülür.
- Süre adımdan hemen sonra ve karnede gösterilir. Karnenin altında ortalama, min ve max değerleri yer alır. Ortalamaya yalnızca başarılı çağrılar girer.
- Karnenin başında hangi sağlayıcının ve hangi modelin istendiği yazar. Yanıt bir model sürümü döndürürse o da yazılır.
- Karnenin altındaki "System 1 vs System 2" kutusu varsayılan olarak **ders notu referansını** kullanır: generative LLM için 5–11 sn. Bu bir **referans** değerdir, o çalıştırmada ölçülmemiştir.
- `--llm-olc` bayrağıyla aynı soru gerçek bir LLM'e sorulur ve karşılaştırma bu gerçek ölçümle yapılır. LLM'in yanıt metni oyunda kullanılmaz.
  - Gemini'de istek, aynı `GEMINI_API_KEY` ile `POST /v1beta/models/{LLM_MODEL}:generateContent` adresine gider. Varsayılan model, ücretsiz katmanda bulunan kararlı `gemini-3.5-flash-lite`'tır.
  - OpenRouter'da istek chat completions'a gider ve `LLM_MODEL` zorunludur.

**Testler.**
```bash
rake test
ruby -Itest -Ilib -e 'Dir["test/**/*_test.rb"].each { require_relative _1 }'
```
Testler ağsızdır:
- HTTP katmanı sahte bir taşıyıcıyla değiştirilir.
- Gerçek bir istek denenirse `NetworkDisabledError` fırlatılır ve test kırılır.
- Ortamdaki gerçek anahtarlar testlerde kullanılmaz.

**Secret taraması** (her commit'ten önce ve tüm geçmiş için; çıktı boş olmalı):
```bash
git log -p --all | grep -nE "sk-or-v1-[A-Za-z0-9]+|AIza[0-9A-Za-z_-]{35}|AQ\.[A-Za-z0-9_-]{20,}"
```

Kapsanan konular:
- Puanlama ve rozetler.
- Matrisin bütünlüğü.
- İki sağlayıcı için de dokümandaki şemaya uygun ayrıştırma.
- 400/401/403/429/500, zaman aşımı, bozuk JSON, eksik alanlar, refusal ve Gemini güvenlik engellemesi.
- Karne formatı ve `NO_COLOR`.
- Uçtan uca oyun akışı: paralel thread, fail-closed, çoklu tur.
- CLI: sağlayıcı seçimi, anahtar yokken çıkış, Ctrl+C.
