# AGENTS.md — Yenilik Algoritması

Bu dosya projede çalışan insanlar ve kodlama ajanları için kuralları anlatır. `CLAUDE.md` bu dosyaya sembolik bağdır.

## Amaç
Terminalde oynanan bir TRIZ oyunu. Kullanıcı bir niyet yazar, sonra sırasıyla iyileştirilecek problemi, bunun neyi bozacağını (çelişki) ve TRIZ çözümünü seçer. Her adımda aynı soru, OpenRouter Decisions API üzerinden Jev'e (`typesafe/jev-1.14`) paralel olarak sorulur. Karnede iki seçim karşılaştırılır ve modelin olasılıklarına göre puan verilir.

## Klasör yapısı
```
yenilik.rb                       giriş noktası (yalnızca lib'i yükler, CLI'ı başlatır)
lib/yenilik.rb                   tüm modülleri yükler
lib/yenilik/catalog.rb           SABİT seçenek kümeleri ve senaryolar (frozen, Symbol anahtar)
lib/yenilik/contradiction_matrix.rb  problem x çelişki -> çözüm anahtarları (TRIZ ilkeleri)
lib/yenilik/decision_client.rb   Net::HTTP + JSON Jev istemcisi, HttpTransport (enjekte edilebilir)
lib/yenilik/decision.rb          Decision değer nesnesi (Data), top(n)
lib/yenilik/llm_probe.rb         --llm-olc: chat completions süre ölçümü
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
- **İç domain verisi Symbol anahtarlıdır.** Katalog, matris, `Decision#probabilities`, puanlama ve kayıtlar bu kurala uyar.
- Dönüşüm yalnızca `DecisionClient` sınırında yapılır. Bu dönüşüm bilinen seçenek anahtarlarından kurulan bir eşleme tablosuyla yapılır (`"caching" => :caching`). Güvenilmeyen girdi üzerinde `to_sym` çağrılmaz.
- Jev'e giden istek gövdesi de String anahtarlıdır (`"model"`, `"questions"` ...). İki tür birbirine karıştırılmaz.

## Gizli anahtar politikası
- Anahtar yalnızca `ENV.fetch("OPENROUTER_API_KEY", ...)` ile okunur. Koda, dosyaya, örnek çıktıya ya da commit'e asla yazılmaz.
- Anahtar yoksa program Türkçe bir mesajla çıkar (çıkış kodu 1) ve stack trace göstermez.
- `.gitignore` şu dosyaları dışarıda tutar: `.env`, `.env.*`, `*.key`, `coverage/`, `.DS_Store`.
- Her commit'ten önce şu komut çalıştırılır ve çıktısı boş olmalıdır: `git diff --cached | grep -nE "sk-or-v1-[A-Za-z0-9]+"`

## Çalıştırma
```bash
export OPENROUTER_API_KEY=...     # PowerShell: $env:OPENROUTER_API_KEY = "..."
ruby yenilik.rb                   # oyun
ruby yenilik.rb --llm-olc         # + gerçek LLM süre ölçümü (LLM_MODEL gerekir)
```
İsteğe bağlı ortam değişkenleri:
- `DECISION_MODEL`: Jev modeli. Varsayılanı `typesafe/jev-1.14`.
- `MIN_CONFIDENCE`: fail-closed eşiği. Varsayılanı `0.5`.
- `LLM_MODEL`: `--llm-olc` ile ölçülecek LLM.
- `NO_COLOR`: renkleri kapatır.

## Test
```bash
rake test
ruby -Itest -Ilib -e 'Dir["test/**/*_test.rb"].each { require_relative _1 }'
```
Testler ağsızdır. `test_helper.rb` gerçek anahtarı ortamdan siler ve `YENILIK_AGSIZ=1` ayarlar. Bu modda gerçek bir HTTP isteği denenirse `HttpTransport` `NetworkDisabledError` fırlatır ve test kırılır. HTTP katmanı her zaman `FakeTransport` ya da `ScriptedClient` ile taklit edilir.

## Yeni senaryo veya seçenek ekleme
1. **Senaryo:** `Catalog::SCENARIOS` dizisine `{ key:, label:, intent: }` ekleyin. Menüde otomatik görünür.
2. **Problem veya çelişki:** `Catalog::PROBLEMS` ya da `CONTRADICTIONS` içine, `other`/`none` satırlarından **önce**, `option(:anahtar, "Etiket", "Tanım")` ekleyin. Her kümede 5 güçlü aday bulunması hedeflenir; testler bunu denetler.
3. **Yeni problem için matris:** `ContradictionMatrix::MATRIX` tablosuna yeni bir satır açın ve her çelişki için çözüm listesi yazın. `PROBLEM_DEFAULTS` tablosuna da 5 genel çözüm ekleyin.
4. **Yeni çözüm:** `Catalog::SOLUTIONS` içine `triz: [ilke_no, "İlke adı"]` alanıyla ekleyin (ilke numarası 1–40 arasında olmalı). Ardından ilgili matris hücrelerinde kullanın.
5. `rake test` çalıştırın. Matris testleri her problem x çelişki çiftinin çözüm döndürdüğünü, anahtarların katalogda bulunduğunu ve `other`/`none` seçeneklerinin sonda olduğunu doğrular.
