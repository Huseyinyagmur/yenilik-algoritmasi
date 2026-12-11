# frozen_string_literal: true

require_relative "rapor"

module Yenilik
  module Vaka13
    Tahmin = Data.define(:modul, :secim, :karar, :ceza) do
      def puanlandi? = !ceza.nil?
      def isabet? = karar.sira(secim) == 1
    end

    OyunSonucu = Data.define(:tahminler, :toplam_ceza, :rozet, :en_hizli, :en_yavas)

    module Ceza
      ROZETLER = [
        [0.75, "Jev'in İkizi", "tahminlerinin en az %75'i modelin 1. tercihi"],
        [0.40, "Kaşif", "modelle kısmen aynı düşünüyorsun"],
        [0.0, "Asi Mimar", "çoğu modülde modelden ayrıldın"]
      ].freeze

      module_function

      # fark = modelin 1. tercihinin olasılığı - senin seçiminin olasılığı
      def puan(fark)
        case fark
        when ..0.0 then 0
        when ...0.10 then 1
        when ...0.50 then 2
        else 5
        end
      end

      # Olasılık yoksa (model reddetti) puanlanmaz: nil.
      def hesapla(karar, secim)
        return nil if karar.olasiliklar.empty?

        puan(karar.birinci.last - karar.olasilik(secim))
      end

      def rozet(tahminler)
        puanli = tahminler.select(&:puanlandi?)
        oran = puanli.empty? ? 0.0 : puanli.count(&:isabet?) / puanli.size.to_f
        ROZETLER.detect { |esik, _ad, _aciklama| oran >= esik }
      end
    end

    # Mimar oyunu: her modül için kullanıcı 1-4 tahmin eder, karar modeli aynı anda arka planda düşünür.
    class MimarOyunu
      SAYAC_ARALIGI = 0.05

      def initialize(ui:, verici:, vaka:, sayac_io: nil)
        @ui = ui
        @verici = verici
        @vaka = vaka
        @sayac_io = sayac_io # TTY ise bekleme sırasında canlı ms sayacı yazılır
        @p = ui.palette
      end

      def oyna
        model = @verici.model_adi
        @ui.heading("Mimar oyunu — her modül için tahmin et, #{model} da aynı anda karar veriyor")
        @vaka.secenekler.each.with_index(1) { |s, i| @ui.say("  #{i}) #{@p.paint(s.etiket, :bold)} — #{s.tanim}") }
        tahminler = @vaka.modul_adlari.each_with_index.map { |ad, i| tur(ad, i + 1) }
        en_hizli, en_yavas = tahminler.map(&:karar).minmax_by(&:ms)
        sonuc = OyunSonucu.new(tahminler: tahminler.freeze, toplam_ceza: tahminler.sum { _1.ceza || 0 },
                               rozet: Ceza.rozet(tahminler), en_hizli: en_hizli, en_yavas: en_yavas)
        karne(sonuc, model)
        sonuc
      end

      private

      def tur(ad, sira)
        is = Thread.new { @verici.karar_ver(ad) }
        is.report_on_exception = false
        baslangic = Process.clock_gettime(Process::CLOCK_MONOTONIC, :millisecond)

        @ui.heading("#{sira}/#{@vaka.modul_adlari.size} · #{ad}")
        @ui.say(ozet_kart(ad))
        @ui.say(@vaka.secenekler.each.with_index(1).map { |s, i| "#{i}) #{s.etiket}" }.join("   "))
        secim = @vaka.secenekler.fetch(@ui.choose(@vaka.secenekler.size, "Tahminin")).anahtar
        karar = bekle(is, baslangic)
        ceza = Ceza.hesapla(karar, secim)
        goster(ad, secim, karar, ceza)
        Tahmin.new(modul: ad, secim: secim, karar: karar, ceza: ceza)
      end

      def ozet_kart(ad)
        m = @vaka.modul(ad)
        komsular = @vaka.komsular(ad).first(3).map { "#{_1}×#{_2}" }.join(", ")
        @p.paint("  #{m.ekip} ekibi · haftada ~#{Rapor.sayi(m.haftalik_degisiklik, 0)} değişiklik · " \
                 "#{m.paylasilan? ? "paylaşılan tablo: #{m.paylasilan_tablo}" : 'kendi tabloları'} · " \
                 "#{m.durumsuz_mu ? 'durumsuz' : 'durum tutar'}\n  En yoğun komşular: #{komsular.empty? ? 'yok' : komsular}", :gray)
      end

      # Thread#value ile sonucu alır; TTY'de beklerken geçen süreyi canlı gösterir.
      def bekle(is, baslangic)
        if @sayac_io
          until is.join(SAYAC_ARALIGI)
            gecen = Process.clock_gettime(Process::CLOCK_MONOTONIC, :millisecond) - baslangic
            @sayac_io.print("\r  #{@verici.model_adi} düşünüyor… #{gecen} ms ")
            @sayac_io.flush
          end
          @sayac_io.print("\r#{' ' * 50}\r")
        end
        is.value
      end

      def goster(ad, secim, karar, ceza)
        model = @verici.model_adi
        @ui.say(@p.paint("#{ad} (#{model} #{Rapor.sayi(karar.ms, 0)} ms)", :bold))
        @ui.say("  Model : #{Rapor.olasilik_satiri(@vaka, karar)}")
        etiket = @vaka.secenek(secim).etiket
        if ceza.nil?
          @ui.say("  Sen   : #{etiket} → puanlanmadı")
        else
          sira = karar.sira(secim)
          renk = { 0 => :green, 1 => :yellow, 2 => :yellow }.fetch(ceza, :red)
          @ui.say("  Sen   : #{etiket} (modelin #{sira}. tercihi) → #{@p.paint("#{ceza} ceza", renk)}")
        end
        uyari = Rapor.uyari(karar, model)
        @ui.say(@p.paint("  #{uyari}", :yellow)) if uyari
      end

      def karne(sonuc, model)
        _esik, ad, aciklama = sonuc.rozet
        puanli = sonuc.tahminler.select(&:puanlandi?)
        @ui.heading("MİMAR KARNESİ")
        @ui.say("Toplam ceza: #{@p.paint(sonuc.toplam_ceza.to_s, :bold)} | " \
                "Modelin 1. tercihini bulduğun modül: #{puanli.count(&:isabet?)}/#{puanli.size}")
        @ui.say("Rozet: #{@p.paint(ad, :magenta, :bold)} — #{aciklama}")
        @ui.say("En hızlı karar: #{sonuc.en_hizli.modul} #{Rapor.sayi(sonuc.en_hizli.ms, 0)} ms | " \
                "En yavaş karar: #{sonuc.en_yavas.modul} #{Rapor.sayi(sonuc.en_yavas.ms, 0)} ms (#{model})")
      end
    end
  end
end
