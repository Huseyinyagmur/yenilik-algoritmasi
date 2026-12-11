# frozen_string_literal: true

require_relative "../scoring"

module Yenilik
  module Vaka13
    class KararHatasi < StandardError; end

    # Karar modelinin bir modül için verdiği karar (iç domain: Symbol).
    #   durum: :karar       -> eylem uygulanır
    #          :hicbiri     -> model "Hiçbiri" dedi; modül monolitte kalır, insan mimar incelemeli
    #          :dusuk_guven -> en yüksek olasılık MIN_CONFIDENCE altında (fail-closed); monolitte kalır
    #          :reddetti    -> model/girdi reddedildi; olasılık yok, monolitte kalır
    #   surum: yanıttaki model sürümü (Jev tarihli sürüm döndürür; Gemini döndürmez -> istenen model)
    MimarKarari = Data.define(:modul, :durum, :secim, :olasiliklar, :ms, :surum) do
      def initialize(surum: nil, **) = super

      def incelenmeli? = durum != :karar

      # Topolojiye uygulanacak eylem: yalnızca :karar durumunda seçeneğin eylemi, aksi halde :insan.
      def eylem(vaka) = durum == :karar ? vaka.secenek(secim).eylem : :insan

      # [[anahtar, olasılık], ...] azalan; eşitlikte ada göre.
      def sirali = olasiliklar.sort_by { |anahtar, p| [-p, anahtar.to_s] }
      def birinci = sirali.first
      def olasilik(anahtar) = olasiliklar.fetch(anahtar, 0.0)
      def sira(anahtar) = sirali.index { |a, _p| a == anahtar }&.succ

      # Aynı olasılıkları farklı MIN_CONFIDENCE eşiğiyle yeniden yorumlar (modele yeniden sormadan).
      # Hiçbiri ve red durumları eşikten bağımsızdır.
      def esikle(esik)
        return self unless %i[karar dusuk_guven].include?(durum)

        with(durum: olasiliklar.values.max < esik ? :dusuk_guven : :karar)
      end
    end

    # Mevcut karar istemcisini (GeminiDecisionClient / OpenRouterDecisionClient / sahte) yalnızca
    # ortak arayüzü üzerinden kullanır: decide(state:, instructions:, options:) -> Decision.
    # Sağlayıcıya özel hiçbir şey burada yoktur (TRIZ #24 Aracı).
    class KararVerici
      DENEME = 3

      attr_reader :istemci

      def initialize(istemci:, vaka:, min_guven: Scoring::DEFAULT_MIN_CONFIDENCE, deneme: DENEME,
                     bekle: ->(saniye) { sleep(saniye) },
                     saat: -> { Process.clock_gettime(Process::CLOCK_MONOTONIC, :millisecond) })
        @istemci = istemci
        @vaka = vaka
        @min_guven = min_guven
        @deneme = deneme
        @bekle = bekle
        @saat = saat
        @anahtarlar = vaka.secenekler.map(&:anahtar).freeze
      end

      def model_adi = @istemci.short_name

      # Ağ hatasında en fazla @deneme kez dener; olmazsa anlaşılır KararHatasi.
      # Beklenmeyen yanıt şekli -> KararHatasi (fail-closed, karar uydurulmaz).
      def karar_ver(modul_adi)
        baslangic = @saat.call
        decision = sor(modul_adi)
        yorumla(modul_adi, decision, @saat.call - baslangic)
      end

      def modul_karti(modul_adi)
        m = @vaka.modul(modul_adi)
        komsular = @vaka.komsular(modul_adi).first(3).map do |komsu, adet|
          "#{komsu} [#{@vaka.modul(komsu).ekip} ekibi] istek başına #{adet} çağrı"
        end
        akislar = @vaka.uc_noktalar.select { |uc| uc.giris == modul_adi || uc.iz.any? { [_1.kaynak, _1.hedef].include?(modul_adi) } }
        ekip_arkadaslari = @vaka.moduller.values.select { _1.ekip == m.ekip && _1.ad != modul_adi }.map(&:ad)
        <<~KART
          Modül: #{modul_adi}
          Platform: #{@vaka.platform} e-ticaret, tek Rails monoliti, #{@vaka.moduller.values.map(&:ekip).uniq.size} ekip, ortak haftalık release treni.
          Sahibi: #{m.ekip} ekibi (ekibin diğer modülleri: #{ekip_arkadaslari.empty? ? 'yok' : ekip_arkadaslari.join(', ')}).
          Haftalık değişiklik: ortalama #{format('%.0f', m.haftalik_degisiklik)} (platform ortalaması #{format('%.1f', @vaka.ortalama_degisiklik)}).
          Veri sahipliği: #{m.paylasilan? ? "paylaşılan tablo (#{m.paylasilan_tablo})" : 'kendi tabloları'}.
          Durumsuz (stateless): #{m.durumsuz_mu ? 'evet' : 'hayır'}.
          En yoğun 3 komşu: #{komsular.empty? ? 'yok' : komsular.join('; ')}.
          Birleştir seçilirse birleşeceği komşu: #{birlestirme_metni(modul_adi)}.
          Geçtiği kullanıcı akışları: #{akislar.empty? ? 'yok (arka plan işi)' : akislar.map { "#{_1.etiket} (trafiğin %#{(_1.pay * 100).round})" }.join(', ')}.
        KART
      end

      private

      def birlestirme_metni(modul_adi)
        komsu = @vaka.birlestirme_komsusu(modul_adi)
        return "yok" unless komsu

        sinir = @vaka.ekip_sinirini_asar?(modul_adi) ? "başka ekip (#{@vaka.modul(komsu).ekip}), ekip sınırını aşar" : "aynı ekip"
        "#{komsu} [#{sinir}]"
      end

      def sor(modul_adi)
        son = nil
        1.upto(@deneme) do |n|
          son = @istemci.decide(state: modul_karti(modul_adi), instructions: "#{@vaka.soru} #{@vaka.yonerge}".strip,
                                options: @vaka.secenekler.map(&:to_option))
          return son unless son in { status: :unreachable }

          @bekle.call(n) if n < @deneme
        end
        raise KararHatasi, "#{model_adi} #{@deneme} denemede ulaşılamadı (modül: #{modul_adi}). " \
                           "Son hata: #{son.error_message}"
      end

      def yorumla(modul_adi, decision, ms)
        case decision
        in { status: :ok, choice: Symbol => secim, probabilities: Hash => olasiliklar } if gecerli?(secim, olasiliklar)
          MimarKarari.new(modul: modul_adi, durum: durum(secim, olasiliklar), secim: secim,
                          olasiliklar: olasiliklar.dup.freeze, ms: ms, surum: decision.model)
        in { status: :refusal }
          MimarKarari.new(modul: modul_adi, durum: :reddetti, secim: nil, olasiliklar: {}.freeze, ms: ms)
        in { status: :invalid, error_message: String => mesaj }
          raise KararHatasi, "#{model_adi} beklenmeyen yanıt verdi (modül: #{modul_adi}): #{mesaj}"
        else
          raise KararHatasi, "#{model_adi} yanıtı beklenen şekilde değil (modül: #{modul_adi}): #{decision.inspect[0, 200]}"
        end
      end

      def gecerli?(secim, olasiliklar)
        @anahtarlar.include?(secim) && !olasiliklar.empty? &&
          olasiliklar.all? { |anahtar, p| @anahtarlar.include?(anahtar) && p.is_a?(Numeric) }
      end

      def durum(secim, olasiliklar)
        return :hicbiri if @vaka.secenek(secim).eylem == :insan
        return :dusuk_guven if olasiliklar.values.max < @min_guven

        :karar
      end
    end
  end
end
