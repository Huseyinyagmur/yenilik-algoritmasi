# AGENTS.md — Yenilik Algoritması

Bu dosya projede çalışan insanlar ve kodlama ajanları için kuralları anlatır. `CLAUDE.md` bu dosyaya sembolik bağdır.

## Amaç
Terminalde oynanan bir TRIZ oyunu. Kullanıcı bir niyet yazar, sonra sırasıyla iyileştirilecek problemi, bunun neyi bozacağını (çelişki) ve TRIZ çözümünü seçer. Her adımda aynı soru bir System 1 karar modeline paralel olarak sorulur. Karnede iki seçim karşılaştırılır ve modelin olasılıklarına göre puan verilir.

Desteklenen karar sağlayıcıları (`DECISION_PROVIDER`):
- `gemini` (varsayılan): Google Gemini Decisions API, model `gemini-decision-1`.
- `openrouter`: OpenRouter Decisions API, TypeSafe Jev `typesafe/jev-1.14`.

## Klasör yapısı
```
yenilik.rb                       giriş noktası (yalnızca lib'i yükler, CLI'ı başlatır)
lib/yenilik.rb                   tüm modülleri yükler
lib/yenilik/catalog.rb           SABİT seçenek kümeleri ve senaryolar (frozen, Symbol anahtar)
lib/yenilik/contradiction_matrix.rb  problem x çelişki -> çözüm anahtarları (TRIZ ilkeleri)
lib/yenilik/decision_client.rb   HttpTransport (enjekte edilebilir) + sağlayıcıların ortak tabanı (şema doğrulama)
lib/yenilik/gemini_decision_client.rb      Gemini Decisions API (input, x-goog-api-key)
lib/yenilik/openrouter_decision_client.rb  OpenRouter/Jev (state, Bearer)
lib/yenilik/providers.rb         DECISION_PROVIDER kaydı (gemini | openrouter)
lib/yenilik/decision.rb          Decision değer nesnesi (Data), top(n)
lib/yenilik/llm_probe.rb         --llm-olc: Gemini generateContent / OpenRouter chat completions süre ölçümü
lib/yenilik/scoring.rb           saf puanlama, seviye, rozet
lib/yenilik/step_record.rb       adım kaydı (Data)
lib/yenilik/report_card.rb       renkli tablo karne, Palette (NO_COLOR / TTY)
lib/yenilik/ui.rb                terminal girdi/çıktı, doğrulama
lib/yenilik/game.rb              akış, paralel Thread, çoklu tur
lib/yenilik/cli.rb               argümanlar, anahtar kontrolü, Ctrl+C
test/                            Minitest (ağsız)
```

## Ruby kuralları (ihlal etmeyin)
- Ruby 3.4 (`.ruby-version`). Yalnızca standart kütüphane kullanılır: `net/http`, `uri`, `json`, `minitest`, `rake`. Gem bağımlılığı eklenmez.
- **Monkey patch, `method_missing` ve refinements YASAKTIR.** Çekirdek sınıflar açılıp değiştirilmez.
- **Rastgelelik YASAKTIR:** `rand`, `shuffle`, `sample` ve `Random` kullanılmaz. Seçenek sırası sabittir; `other` ve `none` her zaman en sondadır.
- Hash erişiminde sessiz `nil` tuzağına düşülmez. Bunun için `fetch`, `dig` ve `&.` kullanılır. Bilinmeyen katalog anahtarı `KeyError` fırlatır.
- Enumerable ve blok yöntemleri tercih edilir: `sort_by`, `max_by`, `select`, `each_with_object`, `sum`.
- Değer nesneleri `Data.define` ile tanımlanır. Sabitler `freeze` edilir.
- Arayüz metinleri Türkçedir. Sınıf ve değişken adları İngilizcedir.

## Symbol / String kuralı
- **API'den gelen JSON String anahtarla okunur.** `JSON.parse` varsayılanı kullanılır, `symbolize_names` kullanılmaz. Örnek: `data.fetch("answers")`.
- İki sağlayıcının "choice" cevabı aynı şekildedir (`answers.adim.{type, choice, probabilities}`). Bu yüzden doğrulama ortak tabanda yapılır. Sağlayıcılar yalnızca uç noktayı, başlıkları, istek gövdesini (`input` ya da `state`) ve engelleme kurallarını tanımlar.
- **İç domain verisi Symbol anahtarlıdır.** Katalog, matris, `Decision#probabilities`, puanlama ve kayıtlar bu kurala uyar.
- Dönüşüm yalnızca `DecisionClient` sınırında yapılır. Bu dönüşüm bilinen seçenek anahtarlarından kurulan bir eşleme tablosuyla yapılır (`"caching" => :caching`). Güvenilmeyen girdi üzerinde `to_sym` çağrılmaz.
- Jev'e giden istek gövdesi de String anahtarlıdır (`"model"`, `"questions"` ...). İki tür birbirine karıştırılmaz.

## Gizli anahtar politikası
- Her sağlayıcı kendi anahtarını kendi `ENV.fetch` çağrısıyla okur: `ENV.fetch("GEMINI_API_KEY", "")` ve `ENV.fetch("OPENROUTER_API_KEY", "")`. Anahtar koda, dosyaya, örnek çıktıya ya da commit'e asla yazılmaz.
- Gemini anahtarı URL'ye (`?key=`) konmaz ve `Authorization: Bearer` olarak gönderilmez; yalnızca `x-goog-api-key` başlığında gider. Yeni `AQ.` formatındaki anahtarlar Bearer ile 401 verir.
- Anahtar formatı (`AQ.` veya `AIza`) kontrol edilmez; yalnızca boş olmadığına bakılır. Format Google'a göre değişebilir.
- Anahtar yoksa program Türkçe bir mesajla çıkar (çıkış kodu 1) ve stack trace göstermez.
- `.gitignore` şu dosyaları dışarıda tutar: `.env`, `.env.*`, `*.key`, `coverage/`, `.DS_Store`.
- Her commit'ten önce şu komut çalıştırılır ve çıktısı boş olmalıdır: `git diff --cached | grep -nE "sk-or-v1-[A-Za-z0-9]+|AIza[0-9A-Za-z_-]{35}|AQ\.[A-Za-z0-9_-]{20,}"`

## Çalıştırma
```bash
export GEMINI_API_KEY=...         # PowerShell: $env:GEMINI_API_KEY = "..."  (varsayılan sağlayıcı: gemini)
ruby yenilik.rb                   # oyun
ruby yenilik.rb --llm-olc         # + gerçek LLM süre ölçümü (gemini: varsayılan gemini-3.5-flash-lite)

export DECISION_PROVIDER=openrouter OPENROUTER_API_KEY=...   # alternatif: Jev
```
İsteğe bağlı ortam değişkenleri:
- `DECISION_PROVIDER`: `gemini` (varsayılan) ya da `openrouter`.
- `DECISION_MODEL`: karar modeli. Varsayılanı `gemini-decision-1` ya da `typesafe/jev-1.14`.
- `MIN_CONFIDENCE`: fail-closed eşiği. Varsayılanı `0.5`.
- `LLM_MODEL`: `--llm-olc` ile ölçülecek LLM. Gemini'de varsayılanı `gemini-3.5-flash-lite`; OpenRouter'da zorunludur.
- `NO_COLOR`: renkleri kapatır.

## Test
```bash
rake test
ruby -Itest -Ilib -e 'Dir["test/**/*_test.rb"].each { require_relative _1 }'
```
Testler ağsızdır. `test_helper.rb` gerçek anahtarı ortamdan siler ve `YENILIK_AGSIZ=1` ayarlar. Bu modda gerçek bir HTTP isteği denenirse `HttpTransport` `NetworkDisabledError` fırlatır ve test kırılır. HTTP katmanı her zaman `FakeTransport` ya da `ScriptedClient` ile taklit edilir.

## Yeni karar sağlayıcısı ekleme
1. `DecisionClient` sınıfından türeyen bir sınıf yazın ve şu sabitleri tanımlayın: `ENDPOINT`, `DEFAULT_MODEL`, `PROVIDER_NAME`, `SHORT_NAME`, `KEY_ENV`, `KEY_HELP`.
2. `self.api_key(env = ENV)` metodunu kendi `env.fetch("..._API_KEY", "")` çağrısıyla yazın. Ayrıca `request_body` ve `headers` metodlarını tanımlayın. Gerekirse `blocked_reason`, `blocked_http_reason` ve `response_model` metodlarını ezin.
3. Bir `LlmProbe` alt sınıfı yazın ve `Providers::ALL` tablosuna kaydedin.
4. Bu sağlayıcı için ağsız testler ekleyin: doğru yanıt, HTTP hataları, bozuk JSON, eksik alanlar.

Not: Gemini, seçenekleri değerlendirmeden önce alfabetik sıraya dizer. Bu nedenle `other`/`none` seçeneklerinin sonda olması yalnızca ekran ve Jev için anlamlıdır. Kaçış seçeneklerinin açıklaması her zaman açık ve net yazılmalıdır.

## Yeni senaryo veya seçenek ekleme
1. **Senaryo:** `Catalog::SCENARIOS` dizisine `{ key:, label:, intent: }` ekleyin. Menüde otomatik görünür.
2. **Problem veya çelişki:** `Catalog::PROBLEMS` ya da `CONTRADICTIONS` içine, `other`/`none` satırlarından **önce**, `option(:anahtar, "Etiket", "Tanım")` ekleyin. Her kümede 5 güçlü aday bulunması hedeflenir; testler bunu denetler.
3. **Yeni problem için matris:** `ContradictionMatrix::MATRIX` tablosuna yeni bir satır açın ve her çelişki için çözüm listesi yazın. `PROBLEM_DEFAULTS` tablosuna da 5 genel çözüm ekleyin.
4. **Yeni çözüm:** `Catalog::SOLUTIONS` içine `triz: [ilke_no, "İlke adı"]` alanıyla ekleyin (ilke numarası 1–40 arasında olmalı). Ardından ilgili matris hücrelerinde kullanın.
5. `rake test` çalıştırın. Matris testleri her problem x çelişki çiftinin çözüm döndürdüğünü, anahtarların katalogda bulunduğunu ve `other`/`none` seçeneklerinin sonda olduğunu doğrular.
