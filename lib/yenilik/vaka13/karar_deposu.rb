# frozen_string_literal: true

require "json"
require "time"

module Yenilik
  module Vaka13
    KayitliKararlar = Data.define(:kisa_ad, :saglayici, :model, :tarih, :kararlar)

    # Ölçüm koşularında aynı kararlar kullanılsın diye karar modelinin cevapları data/kararlar.json'a yazılır.
    # Dosya JSON'dur: String anahtarlarla okunur ve bilinen modül/seçenek tablolarıyla Symbol'e eşlenir.
    module KararDeposu
      YOL = File.join(VERI_DIZINI, "kararlar.json")
      DURUMLAR = { "karar" => :karar, "hicbiri" => :hicbiri, "dusuk_guven" => :dusuk_guven, "reddetti" => :reddetti }.freeze

      module_function

      def var_mi?(yol = YOL) = File.file?(yol)

      def kaydet(kararlar, kisa_ad:, saglayici:, model:, yol: YOL, tarih: Time.now.iso8601)
        veri = {
          "kisa_ad" => kisa_ad, "saglayici" => saglayici, "model" => model, "tarih" => tarih,
          "kararlar" => kararlar.map do |k|
            { "modul" => k.modul.to_s, "durum" => k.durum.to_s, "secim" => k.secim&.to_s,
              "olasiliklar" => k.olasiliklar.to_h { [_1.to_s, _2] }, "ms" => k.ms, "surum" => k.surum }
          end
        }
        File.write(yol, "#{JSON.pretty_generate(veri)}\n")
      end

      def oku(vaka, yol = YOL)
        veri = JSON.parse(File.read(yol))
        moduller = vaka.modul_adlari.to_h { [_1.to_s, _1] }
        secenekler = vaka.secenekler.to_h { [_1.anahtar.to_s, _1.anahtar] }
        kararlar = veri.fetch("kararlar").map do |k|
          MimarKarari.new(
            modul: tablo(moduller, k.fetch("modul"), "modül"),
            durum: tablo(DURUMLAR, k.fetch("durum"), "durum"),
            secim: k.fetch("secim")&.then { tablo(secenekler, _1, "seçenek") },
            olasiliklar: k.fetch("olasiliklar").to_h { [tablo(secenekler, _1, "seçenek"), Float(_2)] }.freeze,
            ms: k.fetch("ms"),
            surum: k.fetch("surum", nil)
          )
        end
        KayitliKararlar.new(kisa_ad: veri.fetch("kisa_ad", "Karar modeli"), saglayici: veri.fetch("saglayici"), model: veri.fetch("model"),
                            tarih: veri.fetch("tarih"), kararlar: kararlar.freeze)
      rescue JSON::ParserError, KeyError, TypeError, ArgumentError => e
        raise VeriHatasi, "#{File.basename(yol)} okunamadı (#{e.message}). 'ruby uygulama.rb olc --canli' ile yeniden oluştur."
      end

      def tablo(eslesme, deger, tur)
        eslesme.fetch(deger.to_s) { raise VeriHatasi, "kararlar.json: bilinmeyen #{tur} '#{deger}'" }
      end
    end
  end
end
