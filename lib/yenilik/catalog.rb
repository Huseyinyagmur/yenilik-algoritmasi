# frozen_string_literal: true

module Yenilik
  # Sabit seçenek kümeleri. Tüm iç domain verisi Symbol anahtarlıdır ve dondurulmuştur.
  # Sıra deterministiktir; "other" ve "none" her kümede DAİMA en sondadır
  # (Jev'in ilk sıradaki seçeneğe eğilimi dokümante edildiği için kaçış seçenekleri öne alınmaz).
  module Catalog
    ESCAPE_KEYS = %i[other none].freeze

    def self.option(key, label, definition, **extra)
      { key: key, label: label, definition: definition, **extra }.freeze
    end
    private_class_method :option

    SCENARIOS = [
      { key: :ai_review, label: "AI ile günde 10.000 satır kod -> code review darboğazı",
        intent: "Ekibimiz AI kodlama asistanlarıyla günde yaklaşık 10.000 satır kod üretiyor. " \
                "Pull request'ler code review kuyruğunda günlerce bekliyor, sürümler gecikiyor." },
      { key: :slow_app, label: "Uygulamam çok yavaş",
        intent: "Web uygulamamız çok yavaş: ana sayfa 6 saniyede açılıyor, yoğun saatlerde " \
                "veritabanı sorguları zaman aşımına uğruyor ve kullanıcılar şikayet ediyor." },
      { key: :microservices, label: "Monolitten mikroservise geçiş",
        intent: "Tek parça (monolit) uygulamamızı mikroservislere bölmek istiyoruz. Her sürüm " \
                "tüm sistemi riske atıyor ve ekipler birbirini bekliyor." }
    ].map(&:freeze).freeze

    PROBLEMS = [
      option(:review_bottleneck, "Code review darboğazı",
             "Kod incelemesi üretim hızına yetişemiyor; değişiklikler inceleme kuyruğunda bekliyor."),
      option(:slow_performance, "Yavaş yanıt süresi",
             "Uygulama, sayfa veya sorgular kullanıcı için kabul edilemez derecede yavaş."),
      option(:tight_coupling, "Sıkı bağımlılık (monolit)",
             "Bileşenler birbirine sıkı bağlı; bir değişiklik tüm sistemi etkiliyor, bağımsız sürüm yapılamıyor."),
      option(:production_bugs, "Sık üretim hatası",
             "Canlı ortamda sık hata çıkıyor; kalite ve güven düşük."),
      option(:scalability, "Yük altında ölçeklenememe",
             "Trafik veya veri arttığında sistem kapasitesi yetmiyor."),
      option(:other, "Diğer", "Listedeki problemlerin hiçbiri niyete uymuyor; başka bir problem var."),
      option(:none, "Hiçbiri", "Ortada yazılım mühendisliğiyle iyileştirilecek bir problem yok.")
    ].freeze

    CONTRADICTIONS = [
      option(:code_quality, "Kod kalitesi / bakım kolaylığı",
             "Çözüm kodun okunabilirliğini, tutarlılığını veya bakım kolaylığını düşürür."),
      option(:complexity, "Sistem karmaşıklığı",
             "Çözüm yeni parçalar, katmanlar veya dağıtık yapı ekleyerek karmaşıklığı artırır."),
      option(:cost, "Maliyet",
             "Çözüm altyapı, lisans veya insan gücü maliyetini artırır."),
      option(:delivery_speed, "Teslim hızı",
             "Çözüm yeni özelliklerin teslim hızını yavaşlatır."),
      option(:reliability, "Güvenilirlik / tutarlılık",
             "Çözüm veri tutarlılığını, doğruluğu veya sistemin kararlılığını riske atar."),
      option(:other, "Diğer", "Bozulan şey listedeki parametrelerden biri değil."),
      option(:none, "Hiçbiri", "Bu problemi çözmek kayda değer bir şeyi bozmaz; çelişki yok.")
    ].freeze

    # Her çözüm bir TRIZ ilkesine bağlıdır (Altshuller'in 40 ilkesinden numara + Türkçe ad).
    SOLUTIONS = [
      option(:caching, "Önbellekleme",
             "Sık kullanılan sonuçları önceden hesaplayıp saklamak.", triz: [10, "Ön eylem"]),
      option(:parallelization, "Paralelleştirme",
             "Bağımsız işleri eşzamanlı yürütmek.", triz: [5, "Birleştirme"]),
      option(:small_batches, "Küçük parti / küçük PR",
             "İşi küçük, bağımsız incelenebilir parçalara bölmek.", triz: [1, "Bölme"]),
      option(:modularization, "Modülerleştirme",
             "Sorunlu parçayı net sınırlarla ayırmak.", triz: [2, "Ayırma"]),
      option(:automated_review, "Otomatik ön inceleme",
             "Lint, statik analiz ve otomatik kontrollerle insanı yalnızca kritik noktalara yönlendirmek.",
             triz: [25, "Kendi kendine hizmet"]),
      option(:test_automation, "Test otomasyonu",
             "Hataları canlıya çıkmadan yakalayan otomatik testler.", triz: [11, "Önceden koruma"]),
      option(:feature_flags, "Feature flag ile kademeli yayın",
             "Davranışı çalışma anında açıp kapatarak riski azaltmak.", triz: [15, "Dinamiklik"]),
      option(:autoscaling, "Otomatik ölçekleme",
             "Kapasiteyi yüke göre dinamik olarak artırıp azaltmak.", triz: [15, "Dinamiklik"]),
      option(:strangler_fig, "Strangler Fig geçişi",
             "Eski sistemin önüne bir aracı/cephe koyup parçaları kademeli taşımak.", triz: [24, "Aracı"]),
      option(:message_queue, "Mesaj kuyruğu / asenkron işleme",
             "İşleri kuyruğa alıp arka planda sürekli işlemek.", triz: [20, "Faydalı eylemin sürekliliği"]),
      option(:observability, "Gözlemlenebilirlik ve geri besleme",
             "Metrik, log ve izlerle sorunları ölçüp hızlı geri besleme almak.", triz: [23, "Geri besleme"]),
      option(:config_tuning, "Parametre ayarı (indeks, havuz, limit)",
             "Kodu değiştirmeden sistem parametrelerini değiştirmek.", triz: [35, "Parametre değişimi"]),
      option(:other, "Diğer", "Doğru çözüm bu listede değil."),
      option(:none, "Hiçbiri", "Bu çelişki için önerilecek bir çözüm yok.")
    ].freeze

    INDEX = {
      problems: PROBLEMS.to_h { [_1.fetch(:key), _1] }.freeze,
      contradictions: CONTRADICTIONS.to_h { [_1.fetch(:key), _1] }.freeze,
      solutions: SOLUTIONS.to_h { [_1.fetch(:key), _1] }.freeze
    }.freeze

    # Bilinmeyen anahtarda KeyError fırlatır (sessiz nil yok).
    def self.find(set, key)
      INDEX.fetch(set).fetch(key)
    end

    def self.escape?(key)
      ESCAPE_KEYS.include?(key)
    end

    def self.escape_options(set)
      ESCAPE_KEYS.map { find(set, _1) }
    end

    def self.label(set, key)
      find(set, key).fetch(:label)
    end

    # Jev'e gidecek kriter metni: etiket + tanım (+ TRIZ ilkesi varsa).
    def self.criterion_text(option)
      triz = option.fetch(:triz, nil)&.then { |number, name| " (TRIZ ##{number} #{name})" }
      "#{option.fetch(:label)}: #{option.fetch(:definition)}#{triz}"
    end
  end
end
