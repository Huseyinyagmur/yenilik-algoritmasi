# frozen_string_literal: true

module Yenilik
  module Vaka13
    # Saf metin üreticileri (terminal ve Markdown). Yan etki yok; çıktıyı çağıran yazar.
    module Rapor
      # [metrik, etiket, ölçek, ondalık]
      METRIKLER = [
        [:bagimsiz_oran, "Bağımsız dağıtılabilen değişiklik (%)", 100.0, 1],
        [:patlama_yaricapi, "Değişiklik başına yeniden dağıtılan modül (adet)", 1.0, 2],
        [:bekleme_saat, "Ortalama dağıtım bekleme (sa)", 1.0, 1],
        [:p50_ms, "p50 gecikme (ms)", 1.0, 1],
        [:p95_ms, "p95 gecikme (ms)", 1.0, 1],
        [:atlama, "İstek başına ağ atlaması (adet)", 1.0, 2],
        [:birim_sayisi, "Dağıtım birimi / servis (adet)", 1.0, 0],
        [:aylik_tl, "İşletim maliyeti (₺/ay)", 1.0, 0]
      ].freeze

      UYARI = { hicbiri: "karar vermedi (Hiçbiri)", dusuk_guven: "emin değil (düşük güven)", reddetti: "reddetti" }.freeze

      module_function

      # Türkçe sayı biçimi: binlik nokta, ondalık virgül.
      def sayi(deger, ondalik = 1)
        tam, kesir = format("%.#{ondalik}f", deger.abs).split(".")
        tam = tam.reverse.scan(/\d{1,3}/).join(".").reverse
        "#{'-' if deger.negative? && deger.round(ondalik).nonzero?}#{tam}#{",#{kesir}" if kesir}"
      end

      def yuzde(oran) = "%#{(oran * 100).round}"

      def istatistik(ist, olcek, ondalik)
        "#{sayi(ist.ortalama * olcek, ondalik)} ± #{sayi(ist.std * olcek, ondalik)}"
      end

      # Hizalı Markdown tablosu (terminalde de okunur).
      def tablo(basliklar, satirlar)
        genislik = basliklar.each_index.map { |i| [basliklar, *satirlar].map { _1.fetch(i).to_s.length }.max }
        satir = ->(hucreler) { "| #{hucreler.each_with_index.map { |h, i| h.to_s.ljust(genislik.fetch(i)) }.join(' | ')} |" }
        [satir.call(basliklar), "|#{genislik.map { '-' * (_1 + 2) }.join('|')}|", *satirlar.map(&satir)].join("\n")
      end

      def vaka_karti(vaka, model_adi)
        <<~KART
          Vaka #13 — #{vaka.platform} E-ticaret: tek monolit her değişikliği bekletiyor, her şeyi bölünce ödeme sayfası yavaşlıyor
            Kim acı çekiyor?  Ürün ekipleri (release treni beklemesi), son kullanıcı (yavaş ödeme), operasyon (servis başına nöbet)
            ↑ İyileşen        Bağımsız dağıtım (%, değişiklik başına modül, bekleme saati)
            ↓ Bozulan         Ağ gecikmesi (p95 ms), işletim yükü (servis adedi, ₺/ay)
            TRIZ              Sistem seviyesinde ayırma + #5 Birleştirme
            Karar noktası     "#{vaka.soru}" → [#{vaka.secenekler.map(&:etiket).join(', ')}]  (#{model_adi})
        KART
      end

      # Terminalde okunur bağımlılık grafiği: modül -> hedefler (istek başına çağrı).
      def grafik_metni(vaka)
        ad_genislik = vaka.modul_adlari.map { _1.to_s.length }.max
        vaka.moduller.values.map do |m|
          hedefler = vaka.cagrilar.select { _1.kaynak == m.ad }.sort_by { [-_1.adet, _1.hedef.to_s] }
                         .map { "#{_1.hedef}×#{_1.adet}#{' (sohbetli)' if _1.adet >= 5}" }
          bilgi = "[#{m.ekip}, #{sayi(m.haftalik_degisiklik, 0)}/hf#{', paylaşılan: ' + m.paylasilan_tablo if m.paylasilan?}]"
          "  #{m.ad.to_s.ljust(ad_genislik)} #{bilgi.ljust(44)} → #{hedefler.empty? ? '·' : hedefler.join(', ')}"
        end.join("\n")
      end

      # "%71 ayrı servis | %18 modülde kalsın | ..."
      def olasilik_satiri(vaka, karar)
        return "karar yok (model reddetti)" if karar.olasiliklar.empty?

        karar.sirali.map { |anahtar, p| "#{yuzde(p)} #{vaka.secenek(anahtar).etiket}" }.join(" | ")
      end

      def uyari(karar, model_adi)
        return nil unless karar.incelenmeli?

        "⚠ #{model_adi} #{UYARI.fetch(karar.durum)}, insan mimar incelemeli"
      end

      # Birleştir kararının uygulanışıyla ilgili not:
      # - komşu insan incelemesinde olduğu için birleşim uygulanmadıysa (fail-closed)
      # - birleşim ekip sınırını aşıyorsa (aynı ekipten çağrıştığı komşu yok)
      def birlestirme_notu(vaka, karar, topoloji)
        return nil unless karar.eylem(vaka) == :birlestir

        komsu = vaka.birlestirme_komsusu(karar.modul)
        return "⚠ birleştirilecek komşu yok, monolitte kaldı" unless komsu
        return "⚠ komşu #{komsu} insan incelemesinde, birleşim uygulanmadı (fail-closed)" if topoloji.birim(karar.modul).tur == :monolit
        return nil unless vaka.ekip_sinirini_asar?(karar.modul)

        "⚠ birleşim ekip sınırını aşıyor (#{komsu}: #{vaka.modul(komsu).ekip} ekibi), bağımsız dağıtımı düşürür"
      end

      # Eşik başına uygulanan dağıtım birimi: { "eşik etiketi" => Topoloji }
      def esik_tablosu(vaka, kararlar, topolojiler)
        satirlar = kararlar.map do |k|
          secim = k.secim ? "#{vaka.secenek(k.secim).etiket} (#{yuzde(k.olasilik(k.secim))})" : "—"
          [k.modul, secim, *topolojiler.values.map { _1.birim(k.modul).ad }]
        end
        tablo(["Modül", "Model kararı", *topolojiler.keys], satirlar)
      end

      def karar_raporu(vaka, kararlar, topoloji, model_adi)
        satirlar = kararlar.map do |k|
          m = vaka.modul(k.modul)
          secim = k.secim ? "#{vaka.secenek(k.secim).etiket} (#{yuzde(k.olasilik(k.secim))})" : "—"
          [k.modul, m.ekip, sayi(m.haftalik_degisiklik, 0), secim, topoloji.birim(k.modul).ad, sayi(k.ms, 0),
           uyari(k, model_adi) || birlestirme_notu(vaka, k, topoloji) || ""]
        end
        tablo(["Modül", "Ekip", "Değ./hf", "#{model_adi} kararı", "Dağıtım birimi", "ms", "Not"], satirlar)
      end

      def birimler_metni(topoloji)
        topoloji.birimler.map { "  [#{_1.tur}] #{_1.ad}: #{_1.moduller.join(', ')}" }.join("\n")
      end

      # ozetler: { "Sütun" => { metrik => Istatistik } }, karar_sureleri: { "Sütun" => [ms, ...] }
      # std: false -> tek koşu, yalnızca değer.
      def olcum_tablosu(ozetler, karar_sureleri: {}, model_adi: "Jev", std: true)
        satirlar = METRIKLER.map do |metrik, etiket, olcek, ondalik|
          [etiket, *ozetler.values.map do |ozet|
            ist = ozet.fetch(metrik)
            std ? istatistik(ist, olcek, ondalik) : sayi(ist.ortalama * olcek, ondalik)
          end]
        end
        unless karar_sureleri.empty?
          satirlar << ["#{model_adi} karar süresi (ms, ort. / maks.)", *ozetler.keys.map do |sutun|
            sureler = karar_sureleri.fetch(sutun, [])
            sureler.empty? ? "—" : "#{sayi(sureler.sum / sureler.size.to_f, 0)} / #{sayi(sureler.max, 0)}"
          end]
        end
        tablo(["Metrik", *ozetler.keys], satirlar)
      end

      KARSILASTIRMA = [
        [:p95_ms, "p95 gecikme (ms)", 1.0, 1, :dusuk],
        [:bagimsiz_oran, "Bağımsız dağıtım (%)", 100.0, 1, :yuksek],
        [:aylik_tl, "İşletim (₺/ay)", 1.0, 0, :dusuk],
        [:birim_sayisi, "Dağıtım birimi (adet)", 1.0, 0, :dusuk]
      ].freeze

      # Senin mimarin vs modelin mimarisi: her metrikte daha iyi olan işaretlenir.
      def karsilastirma(senin, modelin, model_adi)
        satirlar = KARSILASTIRMA.map do |metrik, etiket, olcek, ondalik, yon|
          s = senin.fetch(metrik).ortalama
          m = modelin.fetch(metrik).ortalama
          kazanan = if s == m then "berabere"
                    elsif (s < m) == (yon == :dusuk) then "sen"
                    else model_adi
                    end
          [etiket, sayi(s * olcek, ondalik), sayi(m * olcek, ondalik), kazanan]
        end
        tablo(["Metrik", "Senin mimarin", "#{model_adi}'in mimarisi", "Daha iyi"], satirlar)
      end

      SINIF = { monolit: "monolit", servis: "servis", birlesik: "birlesik" }.freeze

      # İki Mermaid diyagramı: önce (tek monolit) ve sonra (karar topolojisi).
      # Birim içi çağrı düz ok, birim sınırını geçen çağrı (ağ atlaması) kesikli ok.
      def mermaid(vaka, topolojiler, incelenecekler: [], baslik_notu: nil)
        bloklar = topolojiler.map do |topoloji|
          govde = topoloji.birimler.map do |birim|
            dugumler = birim.moduller.map do |ad|
              m = vaka.modul(ad)
              sinif = incelenecekler.include?(ad) ? "inceleme" : SINIF.fetch(birim.tur)
              "    #{ad}[\"#{ad}<br/>#{m.ekip} · #{sayi(m.haftalik_degisiklik, 0)}/hf\"]:::#{sinif}"
            end
            ["  subgraph #{birim.ad.tr('+', '_')}_birim[\"#{birim.ad} (#{birim.tur})\"]", *dugumler, "  end"]
          end
          kenarlar = vaka.cagrilar.map do |c|
            ok = topoloji.ayni_birim?(c.kaynak, c.hedef) ? "-->" : "-.->"
            "  #{c.kaynak} #{ok}|#{c.adet}| #{c.hedef}"
          end
          <<~MD
            ### #{topoloji.ad} (#{topoloji.birim_sayisi} dağıtım birimi)

            ```mermaid
            flowchart LR
            #{(govde.flatten + kenarlar).join("\n")}
              classDef monolit fill:#eceff1,stroke:#546e7a
              classDef servis fill:#dbeafe,stroke:#1d4ed8
              classDef birlesik fill:#dcfce7,stroke:#15803d
              classDef inceleme fill:#fef3c7,stroke:#b45309,stroke-width:2px
            ```
          MD
        end
        <<~MD
          # Çarşı — modül bağımlılık grafiği

          Bu dosya `ruby uygulama.rb grafik` ile üretilir. Kesikli ok (`-.->`) dağıtım birimi sınırını geçen,
          yani ağ atlamasına dönüşen çağrıdır; etiket istek başına çağrı sayısıdır. Sarı düğüm: karar modeli
          karar vermedi, insan mimar incelemeli.#{"\n\n#{baslik_notu}" if baslik_notu}

          #{bloklar.join("\n")}
        MD
      end
    end
  end
end
