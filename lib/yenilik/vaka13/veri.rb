# frozen_string_literal: true

require "yaml"

module Yenilik
  # Vaka #13: Monolit mi mikroservis mi? (Çarşı e-ticaret)
  module Vaka13
    VERI_DIZINI = File.expand_path("../../../data", __dir__)

    class VeriHatasi < StandardError; end

    Modul = Data.define(:ad, :ekip, :haftalik_degisiklik, :veri_sahipligi, :paylasilan_tablo, :durumsuz_mu) do
      def paylasilan? = veri_sahipligi == "paylasilan" && !paylasilan_tablo.nil?
    end

    Cagri = Data.define(:kaynak, :hedef, :adet)
    UcNokta = Data.define(:ad, :etiket, :pay, :giris, :iz)

    # Karar modeline giden seçenek. eylem: :ayri | :monolit | :birlestir | :insan
    Secenek = Data.define(:anahtar, :etiket, :tanim, :eylem) do
      # Mevcut DecisionClient'ın beklediği seçenek şekli (Catalog ile aynı).
      def to_option = { key: anahtar, label: etiket, definition: tanim }.freeze
    end

    # Simülasyon sabitleri. YAML'de eksik alan varsa bu varsayılanlar kullanılır.
    Maliyet = Data.define(:istek_sayisi, :hafta_sayisi, :tohumlar, :modul_ici_cagri_us,
                          :modul_islem_ortanca_ms, :modul_islem_sigma, :ag_ortanca_ms, :ag_sigma,
                          :serilestirme_ms, :release_treni_araligi_saat, :bagimsiz_dagitim_hatti_saat,
                          :sema_degisikligi_orani, :birim_sabit_aylik_tl, :modul_basi_aylik_tl,
                          :birim_isletim_saati_ay, :isletim_saati_ucreti_tl,
                          :toplu_cagri_esigi, :toplu_cagri_yuk_ms)

    Vaka = Data.define(:platform, :moduller, :cagrilar, :uc_noktalar, :soru, :yonerge, :secenekler, :maliyet) do
      def modul(ad) = moduller.fetch(ad)
      def modul_adlari = moduller.keys
      def secenek(anahtar) = secenekler.detect { _1.anahtar == anahtar } || raise(KeyError, "bilinmeyen seçenek: #{anahtar}")
      def secenek_eylemi(eylem) = secenekler.detect { _1.eylem == eylem }

      # İki yönlü istek başına çağrı yoğunluğu: { komsu => toplam } (azalan; eşitlikte ada göre).
      def komsular(ad)
        cagrilar.each_with_object(Hash.new(0)) do |cagri, acc|
          acc[cagri.hedef] += cagri.adet if cagri.kaynak == ad
          acc[cagri.kaynak] += cagri.adet if cagri.hedef == ad
        end.sort_by { |komsu, adet| [-adet, komsu.to_s] }
      end

      # Modülün istek başına en çok çağrıştığı komşu (yoksa nil).
      def en_yogun_komsu(ad) = komsular(ad).first&.first

      # TRIZ #5 Birleştirme + Conway yasası: önce aynı ekipten en yoğun komşu; aynı ekipten
      # çağrıştığı komşu yoksa en yoğun komşu (bu durumda birleşim ekip sınırını aşar).
      def birlestirme_komsusu(ad)
        ekip = modul(ad).ekip
        komsular(ad).detect { |komsu, _adet| modul(komsu).ekip == ekip }&.first || en_yogun_komsu(ad)
      end

      # Birleştir kararı bu modülü başka bir ekibin modülüyle aynı birime koyuyor mu?
      def ekip_sinirini_asar?(ad)
        komsu = birlestirme_komsusu(ad)
        !komsu.nil? && modul(komsu).ekip != modul(ad).ekip
      end

      def ortalama_degisiklik
        return 0.0 if moduller.empty?

        moduller.values.sum(&:haftalik_degisiklik) / moduller.size.to_f
      end
    end

    # data/*.yml dosyalarını YAML.safe_load_file ile okur; dosyadaki metin değerleri
    # yalnızca bilinen modül/eylem tablolarıyla Symbol'e eşlenir (to_sym yok).
    module Veri
      EYLEMLER = { "ayri" => :ayri, "monolit" => :monolit, "birlestir" => :birlestir, "insan" => :insan }.freeze

      MALIYET_VARSAYILAN = {
        istek_sayisi: 10_000, hafta_sayisi: 4, tohumlar: [1301, 1302, 1303, 1304, 1305],
        modul_ici_cagri_us: 5.0, modul_islem_ortanca_ms: 1.5, modul_islem_sigma: 0.5,
        ag_ortanca_ms: 3.0, ag_sigma: 0.6, serilestirme_ms: 0.4,
        release_treni_araligi_saat: 168.0, bagimsiz_dagitim_hatti_saat: 1.0, sema_degisikligi_orani: 0.10,
        birim_sabit_aylik_tl: 6000.0, modul_basi_aylik_tl: 2500.0,
        birim_isletim_saati_ay: 12.0, isletim_saati_ucreti_tl: 900.0,
        toplu_cagri_esigi: 3, toplu_cagri_yuk_ms: 0.2
      }.freeze

      module_function

      def yukle(dizin = VERI_DIZINI)
        modul_yaml = oku(dizin, "moduller.yml")
        moduller = moduller_kur(modul_yaml.fetch(:moduller) { {} })
        raise VeriHatasi, "data/moduller.yml içinde hiç modül yok" if moduller.empty?

        adlar = moduller.keys.to_h { [_1.to_s, _1] }.freeze
        secenek_yaml = oku(dizin, "secenekler.yml")
        Vaka.new(
          platform: modul_yaml.fetch(:platform) { "Çarşı" },
          moduller: moduller,
          cagrilar: cagrilar_kur(oku(dizin, "cagrilar.yml").fetch(:cagrilar) { [] }, adlar),
          uc_noktalar: uc_noktalar_kur(oku(dizin, "uc_noktalar.yml").fetch(:uc_noktalar) { {} }, adlar),
          soru: secenek_yaml.fetch(:soru) { "Bu modül için en doğru dağıtım kararı nedir?" },
          yonerge: secenek_yaml.fetch(:yonerge) { "" },
          secenekler: secenekler_kur(secenek_yaml.fetch(:secenekler) { {} }),
          maliyet: maliyet_kur(oku(dizin, "maliyet.yml"))
        )
      end

      def oku(dizin, ad)
        yol = File.join(dizin, ad)
        raise VeriHatasi, "Veri dosyası bulunamadı: data/#{ad}" unless File.file?(yol)

        icerik = YAML.safe_load_file(yol, symbolize_names: true)
        icerik.is_a?(Hash) ? icerik : {}
      end

      def moduller_kur(ham)
        return {}.freeze unless ham.is_a?(Hash)

        ham.to_h do |ad, alanlar|
          alanlar = {} unless alanlar.is_a?(Hash)
          [ad, Modul.new(
            ad: ad,
            ekip: alanlar.fetch(:ekip) { "Bilinmeyen" }.to_s,
            haftalik_degisiklik: sayi(alanlar.fetch(:haftalik_degisiklik) { 0 }, 0.0),
            veri_sahipligi: alanlar.fetch(:veri_sahipligi) { "kendi" }.to_s,
            paylasilan_tablo: alanlar.fetch(:paylasilan_tablo) { nil }&.to_s,
            durumsuz_mu: alanlar.fetch(:durumsuz_mu) { false } == true
          )]
        end.freeze
      end

      def cagrilar_kur(ham, adlar)
        Array(ham).filter_map do |satir|
          next unless satir.is_a?(Hash)

          Cagri.new(kaynak: modul_adi(adlar, satir.fetch(:kaynak) { nil }, "cagrilar.yml"),
                    hedef: modul_adi(adlar, satir.fetch(:hedef) { nil }, "cagrilar.yml"),
                    adet: Integer(satir.fetch(:istek_basina_cagri) { 1 }, exception: false) || 1)
        end.freeze
      end

      def uc_noktalar_kur(ham, adlar)
        return [].freeze unless ham.is_a?(Hash)

        ham.map do |ad, alanlar|
          alanlar = {} unless alanlar.is_a?(Hash)
          iz = Array(alanlar.fetch(:iz) { [] }).filter_map do |kaynak, hedef, adet|
            next if kaynak.nil? || hedef.nil?

            Cagri.new(kaynak: modul_adi(adlar, kaynak, "uc_noktalar.yml"), hedef: modul_adi(adlar, hedef, "uc_noktalar.yml"),
                      adet: Integer(adet || 1, exception: false) || 1)
          end
          UcNokta.new(ad: ad, etiket: alanlar.fetch(:etiket) { ad.to_s }.to_s,
                      pay: sayi(alanlar.fetch(:pay) { 0 }, 0.0),
                      giris: modul_adi(adlar, alanlar.fetch(:giris) { iz.first&.kaynak&.to_s }, "uc_noktalar.yml"),
                      iz: iz.freeze)
        end.freeze
      end

      def secenekler_kur(ham)
        raise VeriHatasi, "data/secenekler.yml içinde seçenek yok" unless ham.is_a?(Hash) && !ham.empty?

        ham.map do |anahtar, alanlar|
          alanlar = {} unless alanlar.is_a?(Hash)
          eylem_adi = alanlar.fetch(:eylem) { nil }.to_s
          eylem = EYLEMLER.fetch(eylem_adi) do
            raise VeriHatasi, "data/secenekler.yml: '#{anahtar}' için bilinmeyen eylem '#{eylem_adi}' " \
                              "(geçerli: #{EYLEMLER.keys.join(', ')})"
          end
          Secenek.new(anahtar: anahtar, etiket: alanlar.fetch(:etiket) { anahtar.to_s }.to_s,
                      tanim: alanlar.fetch(:tanim) { "" }.to_s, eylem: eylem)
        end.freeze
      end

      def maliyet_kur(ham)
        islem = ham.fetch(:modul_islem_ms) { {} }
        islem = {} unless islem.is_a?(Hash)
        ag = ham.fetch(:ag_atlamasi_ms) { {} }
        ag = {} unless ag.is_a?(Hash)
        v = MALIYET_VARSAYILAN
        tohumlar = Array(ham.fetch(:tohumlar) { v.fetch(:tohumlar) }).filter_map { Integer(_1, exception: false) }
        Maliyet.new(
          istek_sayisi: Integer(ham.fetch(:istek_sayisi) { v.fetch(:istek_sayisi) }, exception: false) || v.fetch(:istek_sayisi),
          hafta_sayisi: Integer(ham.fetch(:hafta_sayisi) { v.fetch(:hafta_sayisi) }, exception: false) || v.fetch(:hafta_sayisi),
          tohumlar: (tohumlar.empty? ? v.fetch(:tohumlar) : tohumlar).freeze,
          modul_ici_cagri_us: sayi(ham.fetch(:modul_ici_cagri_us) { nil }, v.fetch(:modul_ici_cagri_us)),
          modul_islem_ortanca_ms: sayi(islem.fetch(:ortanca) { nil }, v.fetch(:modul_islem_ortanca_ms)),
          modul_islem_sigma: sayi(islem.fetch(:sigma) { nil }, v.fetch(:modul_islem_sigma)),
          ag_ortanca_ms: sayi(ag.fetch(:ortanca) { nil }, v.fetch(:ag_ortanca_ms)),
          ag_sigma: sayi(ag.fetch(:sigma) { nil }, v.fetch(:ag_sigma)),
          toplu_cagri_esigi: Integer(ham.fetch(:toplu_cagri_esigi) { v.fetch(:toplu_cagri_esigi) }, exception: false) ||
                             v.fetch(:toplu_cagri_esigi),
          **%i[serilestirme_ms release_treni_araligi_saat bagimsiz_dagitim_hatti_saat sema_degisikligi_orani
               birim_sabit_aylik_tl modul_basi_aylik_tl birim_isletim_saati_ay isletim_saati_ucreti_tl
               toplu_cagri_yuk_ms]
            .to_h { [_1, sayi(ham.fetch(_1) { nil }, v.fetch(_1))] }
        )
      end

      def modul_adi(adlar, ham, dosya)
        adlar.fetch(ham.to_s) { raise VeriHatasi, "data/#{dosya}: bilinmeyen modül '#{ham}'" }
      end

      def sayi(deger, varsayilan)
        deger.is_a?(Numeric) ? deger.to_f : varsayilan.to_f
      end
    end
  end
end
