# frozen_string_literal: true

module Yenilik
  module Vaka13
    # Bir koşunun ölçümleri.
    #   bagimsiz_oran    : yalnızca kendi (tek ekipli) birimi yeniden dağıtılarak çıkabilen değişiklik oranı (0-1)
    #   patlama_yaricapi : değişiklik başına yeniden dağıtılan modül sayısı (ortalama)
    #   bekleme_saat     : değişiklik başına ortalama dağıtım beklemesi (saat)
    #   p50_ms / p95_ms  : istek gecikmesi
    #   atlama           : istek başına ağ atlaması (ortalama)
    #   birim_sayisi     : dağıtım birimi adedi
    #   aylik_tl         : aylık işletim maliyeti (₺)
    KosuSonucu = Data.define(:bagimsiz_oran, :patlama_yaricapi, :bekleme_saat, :p50_ms, :p95_ms, :atlama,
                             :birim_sayisi, :aylik_tl, :degisiklik_sayisi)

    Istatistik = Data.define(:ortalama, :std) do
      # Örneklem standart sapması (n-1).
      def self.hesapla(degerler)
        n = degerler.size
        return new(ortalama: 0.0, std: 0.0) if n.zero?

        ort = degerler.sum / n.to_f
        varyans = n > 1 ? degerler.sum { (_1 - ort)**2 } / (n - 1) : 0.0
        new(ortalama: ort, std: Math.sqrt(varyans))
      end
    end

    # Trafik ve değişiklik akışı simülasyonu.
    # Rastgelelik YALNIZCA burada ve YALNIZCA tohumlu Random.new(tohum) ile kullanılır
    # (aynı tohum -> aynı sonuç). Mimari kararlar asla buradan gelmez.
    # Ortak rastgele sayılar: her yapılandırma aynı tohumda aynı çekiliş dizisini tüketir
    # (birim sınırı geçilmese de atlama süresi çekilir), böylece karşılaştırma eşleştirilmiş olur.
    class Simulasyon
      HAFTA_SAAT = 168.0

      # on_yukleme: TRIZ #10 Ön eylem açık mı (bkz. toplu?).
      def initialize(vaka, on_yukleme: false)
        @vaka = vaka
        @m = vaka.maliyet
        @on_yukleme = on_yukleme
        toplam = vaka.uc_noktalar.sum(&:pay)
        birikimli = 0.0
        @dagilim = vaka.uc_noktalar.map { |uc| [birikimli += (toplam.positive? ? uc.pay / toplam : 0.0), uc] }
      end

      def kos(topoloji, tohum, istek_sayisi: @m.istek_sayisi, hafta_sayisi: @m.hafta_sayisi)
        gecikmeler, atlamalar = istekler(topoloji, Random.new(tohum), istek_sayisi)
        degisiklikler = degisiklik_akisi(topoloji, Random.new(tohum + 7919), hafta_sayisi)
        sirali = gecikmeler.sort
        n = [degisiklikler.size, 1].max.to_f
        KosuSonucu.new(
          bagimsiz_oran: degisiklikler.count { _1.fetch(:bagimsiz) } / n,
          patlama_yaricapi: degisiklikler.sum { _1.fetch(:patlama) } / n,
          bekleme_saat: degisiklikler.sum { _1.fetch(:bekleme) } / n,
          p50_ms: yuzdelik(sirali, 0.50), p95_ms: yuzdelik(sirali, 0.95),
          atlama: atlamalar.sum / [atlamalar.size, 1].max.to_f,
          birim_sayisi: topoloji.birim_sayisi, aylik_tl: aylik_maliyet(topoloji),
          degisiklik_sayisi: degisiklikler.size
        )
      end

      # { metrik => Istatistik } (tohum başına bir koşu).
      def olc(topoloji, tohumlar = @m.tohumlar, **secenekler)
        sonuclar = tohumlar.map { kos(topoloji, _1, **secenekler) }
        KosuSonucu.members.reject { _1 == :degisiklik_sayisi }
                  .to_h { |metrik| [metrik, Istatistik.hesapla(sonuclar.map { _1.public_send(metrik) })] }
      end

      # Tek bir isteğin çağrı izi: aynı birimde µs, birim sınırı geçen her çağrı bir ağ atlaması.
      # #10 Ön eylem açıkken toplu kenarda (bkz. toplu?) ağ yalnızca ilk çağrıda ödenir; her öğe için
      # küçük bir yük payı eklenir. Hedefteki iş her öğe için yapılmaya devam eder.
      # Çekiliş sayısı ön-yüklemeden bağımsızdır (ortak rastgele sayılar korunur).
      def istek_suresi(topoloji, uc_nokta, rng)
        sure = islem(rng)
        atlama = 0
        uc_nokta.iz.each do |cagri|
          sinir = !topoloji.ayni_birim?(cagri.kaynak, cagri.hedef)
          toplu = sinir && toplu?(cagri)
          cagri.adet.times do |i|
            sure += islem(rng)
            ag = log_normal(rng, @m.ag_ortanca_ms, @m.ag_sigma)
            if !sinir
              sure += @m.modul_ici_cagri_us / 1000.0
            elsif toplu
              sure += @m.toplu_cagri_yuk_ms
              if i.zero?
                sure += ag + @m.serilestirme_ms
                atlama += 1
              end
            else
              sure += ag + @m.serilestirme_ms
              atlama += 1
            end
          end
        end
        [sure, atlama]
      end

      # Bu topolojide toplu ön-yüklemeye inen kenarlar (birim sınırını aşan toplu? kenarlar).
      def toplu_kenarlar(topoloji)
        @vaka.cagrilar.select { |c| !topoloji.ayni_birim?(c.kaynak, c.hedef) && toplu?(c) }
      end

      # Toplu ön-yüklemeye uygun kenar: ön-yükleme açık, kaynak ve hedef farklı ekiplerde ve
      # istek başına en az toplu_cagri_esigi çağrı. (Birim sınırını aşıp aşmadığına çağıran bakar.)
      def toplu?(cagri)
        @on_yukleme && cagri.adet >= @m.toplu_cagri_esigi &&
          @vaka.modul(cagri.kaynak).ekip != @vaka.modul(cagri.hedef).ekip
      end

      # Bir değişiklik için yeniden dağıtılacak birimler: kendi birimi + (şema değişikliğinde)
      # aynı paylaşılan tabloyu kullanan modüllerin birimleri.
      def etkilenen_birimler(topoloji, modul, sema_degisikligi)
        kendi = topoloji.birim(modul.ad)
        return [kendi] unless sema_degisikligi && modul.paylasilan?

        ortaklar = @vaka.moduller.values.select { _1.paylasilan_tablo == modul.paylasilan_tablo }
        [kendi, *ortaklar.map { topoloji.birim(_1.ad) }].uniq
      end

      # Bağımsız: yalnızca kendi birimi yeniden dağıtılıyor VE o birim tek ekibe ait
      # (birden çok ekibin kodunu taşıyan birim ortak release trenine bağlıdır).
      def bagimsiz?(birimler)
        birimler.size == 1 && ekipler(birimler.first).size == 1
      end

      def ekipler(birim) = birim.moduller.map { @vaka.modul(_1).ekip }.uniq

      def aylik_maliyet(topoloji)
        topoloji.birimler.sum do |birim|
          @m.birim_sabit_aylik_tl + @m.modul_basi_aylik_tl * birim.moduller.size +
            @m.birim_isletim_saati_ay * @m.isletim_saati_ucreti_tl
        end
      end

      private

      def istekler(topoloji, rng, adet)
        gecikmeler = Array.new(adet)
        atlamalar = Array.new(adet)
        adet.times do |i|
          gecikmeler[i], atlamalar[i] = istek_suresi(topoloji, uc_nokta_sec(rng), rng)
        end
        [gecikmeler, atlamalar]
      end

      def uc_nokta_sec(rng)
        u = rng.rand
        (@dagilim.detect { |sinir, _uc| u < sinir } || @dagilim.last).last
      end

      def degisiklik_akisi(topoloji, rng, hafta_sayisi)
        @vaka.moduller.values.flat_map do |modul|
          Array.new(hafta_sayisi) { poisson(rng, modul.haftalik_degisiklik) }.sum.times.map do
            sema = rng.rand < @m.sema_degisikligi_orani
            tren_bekleme = @m.release_treni_araligi_saat * (1.0 - rng.rand) # bir sonraki trene kalan süre
            birimler = etkilenen_birimler(topoloji, modul, sema)
            bagimsiz = bagimsiz?(birimler)
            { bagimsiz: bagimsiz, patlama: birimler.sum { _1.moduller.size },
              bekleme: @m.bagimsiz_dagitim_hatti_saat + (bagimsiz ? 0.0 : tren_bekleme) }
          end
        end
      end

      def islem(rng) = log_normal(rng, @m.modul_islem_ortanca_ms, @m.modul_islem_sigma)

      # Box-Muller ile standart normal, ardından log-normal (ortanca * e^(sigma*z)).
      def log_normal(rng, ortanca, sigma)
        z = Math.sqrt(-2.0 * Math.log(1.0 - rng.rand)) * Math.cos(2.0 * Math::PI * rng.rand)
        ortanca * Math.exp(sigma * z)
      end

      # Knuth: küçük λ için yeterli.
      def poisson(rng, lamda)
        return 0 unless lamda.positive?

        sinir = Math.exp(-lamda)
        k = 0
        p = rng.rand
        while p > sinir
          k += 1
          p *= rng.rand
        end
        k
      end

      def yuzdelik(sirali, oran)
        return 0.0 if sirali.empty?

        sirali.fetch([(oran * sirali.size).ceil - 1, 0].max)
      end
    end
  end
end
