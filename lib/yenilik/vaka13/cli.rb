# frozen_string_literal: true

require "etc"
require "fileutils"
require_relative "oyun"

module Yenilik
  module Vaka13
    class AyarHatasi < StandardError; end

    # ruby uygulama.rb [olc|grafik] [--sahte] [--canli]
    # Sağlayıcı mevcut DECISION_PROVIDER mekanizmasıyla seçilir; anahtar yalnızca sağlayıcının kendi
    # ENV.fetch çağrısıyla okunur ve hiçbir yere yazılmaz.
    class Uygulama
      KOMUTLAR = %w[olc grafik].freeze
      BAYRAKLAR = %w[--sahte --canli --yardim -h --help].freeze
      DOCS_DIZINI = File.expand_path("../../../docs", __dir__)

      KULLANIM = <<~TEXT
        Kullanım: ruby uygulama.rb [komut] [--sahte] [--canli]
          (komut yok)  Demo: vaka kartı, bağımlılık grafiği, mimar oyunu (canlı ms), karar raporu, öncesi/sonrası
          olc          5+ tohumlu ölçüm; Markdown tabloyu yazdırır ve docs/olcum.md'ye kaydeder
          grafik       Bağımlılık grafiğini Mermaid olarak docs/grafik.md'ye yazar (önce / sonra)
          --sahte      Anahtarsız sahte model (SAHTE MODEL yazar; ölçüm tablosuna girmez)
          --canli      olc: data/kararlar.json yerine karar modeline yeniden sor ve dosyayı güncelle
        Ortam değişkenleri:
          DECISION_PROVIDER  gemini (varsayılan) | openrouter
          GEMINI_API_KEY     gemini için zorunlu       OPENROUTER_API_KEY  openrouter için zorunlu
          DECISION_MODEL     gemini-decision-1 | typesafe/jev-1.14
          MIN_CONFIDENCE     fail-closed eşiği (varsayılan 0.5)      NO_COLOR  renkleri kapatır
      TEXT

      def self.start(argv, **)
        new(argv, **).run
      end

      def initialize(argv, env: ENV, input: $stdin, output: $stdout, error: $stderr,
                     veri_dizini: VERI_DIZINI, karar_yolu: KararDeposu::YOL, docs_dizini: DOCS_DIZINI,
                     istek_sayisi: nil, bekle: ->(saniye) { sleep(saniye) })
        @argv = argv
        @env = env
        @input = input
        @output = output
        @error = error
        @veri_dizini = veri_dizini
        @karar_yolu = karar_yolu
        @docs_dizini = docs_dizini
        @istek_sayisi = istek_sayisi
        @bekle = bekle
      end

      def run
        komutlar = @argv & KOMUTLAR
        bilinmeyen = @argv - KOMUTLAR - BAYRAKLAR
        return hata("Bilinmeyen seçenek: #{bilinmeyen.join(' ')}\n#{KULLANIM}", 2) unless bilinmeyen.empty? && komutlar.size <= 1
        return (@output.puts(KULLANIM) || 0) if @argv.intersect?(%w[--yardim -h --help])

        @sahte = @argv.include?("--sahte")
        @canli = @argv.include?("--canli")
        @vaka = Veri.yukle(@veri_dizini)
        @ui = UI.new(input: @input, output: @output)
        @p = @ui.palette
        case komutlar.first
        when "olc" then olc
        when "grafik" then grafik
        else demo
        end
      rescue AyarHatasi, VeriHatasi, KararHatasi => e
        hata("HATA: #{e.message}", 1)
      rescue UI::Quit
        @output.puts("\nGirdi sona erdi, çıkılıyor.")
        0
      rescue Interrupt
        @output.puts("\nCtrl+C algılandı, sonlandırıldı.")
        130
      end

      private

      # ---------- demo ----------

      def demo
        verici = verici_kur
        model = verici.model_adi
        sahte_uyarisi
        @ui.say(@p.paint(Rapor.vaka_karti(@vaka, "#{model}, #{verici.istemci.provider_name}"), :cyan))
        @ui.heading("Modül bağımlılık grafiği (hedef×istek başına çağrı)")
        @ui.say(Rapor.grafik_metni(@vaka))

        sonuc = MimarOyunu.new(ui: @ui, verici: verici, vaka: @vaka,
                               sayac_io: @output.respond_to?(:tty?) && @output.tty? ? @output : nil).oyna
        kararlar = sonuc.tahminler.map(&:karar)
        sonra = karar_topolojisi(kararlar, "Sonra: #{model} + TRIZ")
        senin = TopolojiKurucu.kararlardan(@vaka, sonuc.tahminler.to_h { [_1.modul, @vaka.secenek(_1.secim).eylem] },
                                           ad: "Senin mimarin")

        @ui.heading("Karar raporu (#{model})")
        @ui.say(Rapor.karar_raporu(@vaka, kararlar, sonra, model))
        @ui.heading("Dağıtım birimleri")
        [sonra, senin].each { @ui.say("#{_1.ad}:\n#{Rapor.birimler_metni(_1)}") }

        tohum = @vaka.maliyet.tohumlar.first
        sim = Simulasyon.new(@vaka)
        olcum = ->(t) { sim.olc(t, [tohum], **istek_ayari) }
        ozetler = { "Önce-A monolit" => olcum.call(TopolojiKurucu.monolit(@vaka)),
                    "Önce-B naif mikroservis" => olcum.call(TopolojiKurucu.naif(@vaka)),
                    "Sonra (#{model}+TRIZ)" => olcum.call(sonra), "Senin mimarin" => olcum.call(senin) }
        @ui.heading("Öncesi / sonrası — tek koşu (tohum #{tohum}, #{istek_ayari.fetch(:istek_sayisi, @vaka.maliyet.istek_sayisi)} istek)")
        @ui.say(Rapor.olcum_tablosu(ozetler, std: false))
        @ui.heading("Senin mimarin vs #{model}'in mimarisi")
        @ui.say(Rapor.karsilastirma(ozetler.fetch("Senin mimarin"), ozetler.fetch("Sonra (#{model}+TRIZ)"), model))
        @ui.say("\n5 tohumlu tam ölçüm: ruby uygulama.rb olc   |   Mermaid grafik: ruby uygulama.rb grafik")
        sahte_uyarisi
        0
      end

      # ---------- olc ----------

      # Ana eşik (MIN_CONFIDENCE, varsayılan 0,50) önceden belirlenmiş ana sonuçtur. Daha düşük eşikler
      # sonuç görüldükten sonra eklenen duyarlılık analizidir: aynı olasılıklar, modele yeniden sorulmaz.
      DUYARLILIK_ESIKLERI = [0.40, 0.30].freeze
      # İkinci TRIZ müdahalesi (#10 Ön eylem) sonuçlar görüldükten sonra eklendi; 0,40 topolojisine uygulanır.
      ON_EYLEM_ESIGI = 0.40

      def olc
        kayit = olcum_kararlari
        esikler = esik_topolojileri(kayit)
        sim = Simulasyon.new(@vaka)
        ozetler = {
          "Önce-A (monolit)" => sim.olc(TopolojiKurucu.monolit(@vaka), **istek_ayari),
          "Önce-B (naif mikroservis)" => sim.olc(TopolojiKurucu.naif(@vaka), **istek_ayari)
        }
        esikler.each { |etiket, (_kararlar, topoloji)| ozetler[etiket] = sim.olc(topoloji, **istek_ayari) }
        on_eylem = on_eylem_olcumu(esikler)
        ozetler[on_eylem.fetch(:etiket)] = on_eylem.fetch(:ozet) if on_eylem
        sureler = kayit.kararlar.map(&:ms)
        sonra_sutunlari = ozetler.keys.drop(2)
        tablo = Rapor.olcum_tablosu(ozetler, karar_sureleri: sonra_sutunlari.to_h { [_1, sureler] },
                                             model_adi: kayit.kisa_ad)
        md = olcum_markdown(kayit, esikler, tablo, on_eylem)
        @output.puts(md)
        if @sahte
          sahte_uyarisi
          return 0
        end

        FileUtils.mkdir_p(@docs_dizini)
        File.write(File.join(@docs_dizini, "olcum.md"), md)
        @output.puts("\nKaydedildi: docs/olcum.md")
        0
      end

      def ana_esik = Scoring.min_confidence(@env)

      # { "Sonra eşik 0,50 (ana)" => [kararlar, Topoloji], "Sonra eşik 0,40 (duyarlılık)" => ... }
      def esik_etiketi(esik) = "Sonra eşik #{Rapor.sayi(esik, 2)} (#{esik == ana_esik ? 'ana' : 'duyarlılık'})"

      # #10 Ön eylem: ON_EYLEM_ESIGI topolojisi, toplu ön-yükleme açık simülasyonla, aynı tohumlarla.
      def on_eylem_olcumu(esikler)
        _kararlar, topoloji = esikler.fetch(esik_etiketi(ON_EYLEM_ESIGI)) { return nil }
        sim = Simulasyon.new(@vaka, on_yukleme: true)
        { etiket: "Sonra + #10 (eşik #{Rapor.sayi(ON_EYLEM_ESIGI, 2)})", ozet: sim.olc(topoloji, **istek_ayari),
          kenarlar: sim.toplu_kenarlar(topoloji) }
      end

      def esik_topolojileri(kayit)
        [ana_esik, *DUYARLILIK_ESIKLERI.select { _1 < ana_esik }].to_h do |esik|
          etiket = esik_etiketi(esik)
          kararlar = kayit.kararlar.map { _1.esikle(esik) }
          [etiket, [kararlar, karar_topolojisi(kararlar, "#{etiket}: #{kayit.kisa_ad} + TRIZ")]]
        end
      end

      def olcum_kararlari
        if !@canli && !@sahte && KararDeposu.var_mi?(@karar_yolu)
          kayit = KararDeposu.oku(@vaka, @karar_yolu)
          @ui.say("Kararlar data/kararlar.json'dan okundu (#{kayit.kisa_ad}, #{kayit.tarih}). Yeniden sormak için: --canli")
          return kayit
        end

        verici = verici_kur
        sahte_uyarisi
        @ui.say("#{verici.model_adi} her modül için karar veriyor:")
        kararlar = @vaka.modul_adlari.map do |ad|
          karar = verici.karar_ver(ad)
          @ui.say("  #{ad.to_s.ljust(10)} #{(karar.secim ? @vaka.secenek(karar.secim).etiket : '—').ljust(15)} " \
                  "#{karar.secim ? Rapor.yuzde(karar.olasilik(karar.secim)).rjust(4) : '    '}  #{Rapor.sayi(karar.ms, 0)} ms" \
                  "#{"  #{Rapor.uyari(karar, verici.model_adi)}" if karar.incelenmeli?}")
          karar
        end
        istemci = verici.istemci
        model = kararlar.filter_map(&:surum).first || istemci.model
        unless @sahte
          KararDeposu.kaydet(kararlar, kisa_ad: istemci.short_name, saglayici: istemci.provider_name, model: model, yol: @karar_yolu)
          @ui.say("Kararlar kaydedildi: data/kararlar.json")
        end
        KayitliKararlar.new(kisa_ad: istemci.short_name, saglayici: istemci.provider_name, model: model,
                            tarih: Time.now.iso8601, kararlar: kararlar)
      end

      def olcum_markdown(kayit, esikler, tablo, on_eylem)
        m = @vaka.maliyet
        ana_etiket, (ana_kararlar, ana_topoloji) = esikler.first
        on_eylem_notu = if on_eylem
                          kenarlar = on_eylem.fetch(:kenarlar).map { "#{_1.kaynak} → #{_1.hedef} (#{_1.adet})" }
                          "- #{on_eylem.fetch(:etiket)}: sonuçlar görüldükten sonra eklenen ikinci TRIZ müdahalesi (#10 Ön eylem). " \
                            "Aynı kararlar ve tohumlar; ekip sınırını geçen, istek başına ≥ #{m.toplu_cagri_esigi} çağrılı ve birim " \
                            "sınırını aşan kenarlar tek toplu ön-yükleme çağrısına iner (1 atlama + öğe başına " \
                            "#{Rapor.sayi(m.toplu_cagri_yuk_ms, 1)} ms yük). Toplu kenarlar: #{kenarlar.empty? ? 'yok' : kenarlar.join(', ')}"
                        end
        <<~MD
          #{'> **SAHTE MODEL** — bu tablo gerçek karar modeli sonucu değildir, README’ye konmaz.' if @sahte}
          ## Ölçüm: Önce-A / Önce-B / Sonra

          #{tablo}

          - Karar modeli: #{kayit.kisa_ad} (#{kayit.saglayici}), model `#{kayit.model}`, kararların tarihi #{kayit.tarih}
          - #{ana_etiket}: önceden belirlenmiş ana sonuç. Diğer Sonra sütunları aynı kararlarla, modele yeniden sorulmadan, sonuç görüldükten sonra yapılan duyarlılık analizidir.
          #{on_eylem_notu}
          - Koşu: #{m.tohumlar.size} tohum (#{m.tohumlar.join(', ')}), koşu başına #{istek_ayari.fetch(:istek_sayisi, m.istek_sayisi)} istek + #{m.hafta_sayisi} haftalık değişiklik akışı; ortalama ± örneklem std
          - Ortam: #{RUBY_DESCRIPTION}; #{Etc.nprocessors} çekirdek
          #{esikler.map { |etiket, (_k, t)| "- #{etiket} topolojisi: #{t.birimler.map { "#{_1.ad} (#{_1.moduller.join(', ')})" }.join(' · ')}" }.join("\n")}

          ### Eşik başına dağıtım birimi

          #{Rapor.esik_tablosu(@vaka, kayit.kararlar, esikler.transform_values(&:last))}

          ### Modül bazlı karar raporu (#{ana_etiket})

          #{Rapor.karar_raporu(@vaka, ana_kararlar, ana_topoloji, kayit.kisa_ad)}
        MD
      end

      # ---------- grafik ----------

      def grafik
        kayit = if @sahte then olcum_kararlari
                elsif KararDeposu.var_mi?(@karar_yolu) then KararDeposu.oku(@vaka, @karar_yolu)
                end
        esikler = kayit ? esik_topolojileri(kayit) : {}
        topolojiler = [TopolojiKurucu.monolit(@vaka), *esikler.values.map(&:last)]
        not_metni = if @sahte then "> **SAHTE MODEL** kararlarıyla üretildi; gerçek karar değildir."
                    elsif kayit.nil? then "> Henüz data/kararlar.json yok: yalnızca önce grafiği. `ruby uygulama.rb olc` sonrası tekrar çalıştır."
                    else "> Kararlar: #{kayit.kisa_ad} (`#{kayit.model}`), #{kayit.tarih}. Ana eşik #{Rapor.sayi(ana_esik, 2)}; " \
                         "düşük eşikler duyarlılık analizidir. Sarı düğümler ana eşikte insan incelemesindedir."
                    end
        incelenecekler = esikler.empty? ? [] : esikler.values.first.first.select(&:incelenmeli?).map(&:modul)
        md = Rapor.mermaid(@vaka, topolojiler, incelenecekler: incelenecekler, baslik_notu: not_metni)
        dosya = @sahte ? "grafik-sahte.md" : "grafik.md"
        FileUtils.mkdir_p(@docs_dizini)
        File.write(File.join(@docs_dizini, dosya), md)
        @output.puts("Mermaid grafiği yazıldı: docs/#{dosya}")
        0
      end

      # ---------- ortak ----------

      def karar_topolojisi(kararlar, ad)
        TopolojiKurucu.kararlardan(@vaka, kararlar.to_h { [_1.modul, _1.eylem(@vaka)] }, ad: ad)
      end

      def istek_ayari = @istek_sayisi ? { istek_sayisi: @istek_sayisi } : {}

      def verici_kur
        @verici ||= KararVerici.new(istemci: istemci_kur, vaka: @vaka, min_guven: Scoring.min_confidence(@env), bekle: @bekle)
      end

      def istemci_kur
        return SahteModel.new(@vaka) if @sahte

        saglayici = Providers.fetch(@env.fetch("DECISION_PROVIDER", Providers::DEFAULT)) do
          raise AyarHatasi, "Bilinmeyen DECISION_PROVIDER. Geçerli değerler: #{Providers.names.join(', ')}"
        end
        sinif = saglayici.client_class
        anahtar = sinif.api_key(@env).to_s.strip
        raise AyarHatasi, eksik_anahtar(sinif) if anahtar.empty?

        sinif.new(api_key: anahtar, model: @env.fetch("DECISION_MODEL", sinif::DEFAULT_MODEL))
      end

      def eksik_anahtar(sinif)
        <<~TEXT.chomp
          #{sinif::KEY_ENV} ortam değişkeni tanımlı değil (sağlayıcı: #{sinif::PROVIDER_NAME}).
          #{sinif::KEY_HELP}
          Terminalde tanımla:
            export #{sinif::KEY_ENV}=...        (bash/zsh)
            $env:#{sinif::KEY_ENV} = "..."      (PowerShell)
          Anahtarsız demo için: ruby uygulama.rb --sahte
        TEXT
      end

      def sahte_uyarisi
        return nil unless @sahte

        @ui.say(@p.paint("*** SAHTE MODEL — anahtarsız demo yedeği; kararlar gerçek karar modelinden gelmiyor ***", :yellow, :bold))
        nil
      end

      def hata(mesaj, kod)
        @error.puts(mesaj)
        kod
      end
    end
  end
end
