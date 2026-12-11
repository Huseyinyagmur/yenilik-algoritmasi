# frozen_string_literal: true

require_relative "../decision"

module Yenilik
  module Vaka13
    # --sahte: anahtar olmadan demo yedeği. GERÇEK KARAR DEĞİLDİR.
    # Karar istemcileriyle aynı arayüz (ördek tipleme): decide(state:, instructions:, options:) -> Decision.
    # Olasılıklar modül kartındaki veriden basit bir kuralla, deterministik hesaplanır; ekranda ve
    # raporda "SAHTE MODEL" yazar, ölçüm tablosuna (README) girmez.
    class SahteModel
      def short_name = "SAHTE MODEL"
      def provider_name = "Sahte model (ağsız, gerçek karar değil)"
      def model = "sahte-kural-1"

      def initialize(vaka)
        @vaka = vaka
      end

      def decide(state:, instructions:, options:)
        _ = instructions
        modul = @vaka.modul_adlari.detect { state.start_with?("Modül: #{_1}\n") }
        return Decision.failure(:invalid, "Sahte model: kartta modül adı yok") unless modul

        agirlik = agirliklar(modul)
        anahtarlar = options.map { _1.fetch(:key) }
        toplam = anahtarlar.sum { agirlik.fetch(@vaka.secenek(_1).eylem) }
        olasiliklar = anahtarlar.to_h { [_1, (agirlik.fetch(@vaka.secenek(_1).eylem) / toplam).round(3)] }
        secim = olasiliklar.max_by { |anahtar, p| [p, -anahtarlar.index(anahtar)] }.first
        Decision.success(choice: secim, probabilities: olasiliklar, latency_ms: 0.0, model: model)
      end

      private

      # Kural: en yoğun komşuyla istek başına >= 5 çağrı -> birleştir;
      # ortalamadan sık değişen ve toplam bağı zayıf -> ayrı servis; aksi halde modülde kalsın.
      def agirliklar(modul)
        komsular = @vaka.komsular(modul)
        en_yogun = komsular.first&.last || 0
        toplam_bag = komsular.sum(&:last)
        sik = @vaka.modul(modul).haftalik_degisiklik >= @vaka.ortalama_degisiklik
        baskin = if en_yogun >= 5 then :birlestir
                 elsif sik && toplam_bag <= 4 then :ayri
                 else :monolit
                 end
        { ayri: 1.0, monolit: 1.0, birlestir: 1.0, insan: 0.3 }.merge(baskin => 6.0)
      end
    end
  end
end
