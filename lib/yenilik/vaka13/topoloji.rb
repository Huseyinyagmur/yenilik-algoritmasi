# frozen_string_literal: true

module Yenilik
  module Vaka13
    # Bir dağıtım birimi: birlikte derlenip birlikte yayına çıkan modüller.
    # tur: :monolit (modüler monolit çekirdeği) | :servis (tek modül) | :birlesik (#5 Birleştirme ile toplanmış servis)
    DagitimBirimi = Data.define(:ad, :moduller, :tur)

    Topoloji = Data.define(:ad, :birimler, :birim_index) do
      def self.kur(ad, birimler)
        index = birimler.each_with_object({}) { |birim, acc| birim.moduller.each { acc[_1] = birim } }
        new(ad: ad, birimler: birimler.freeze, birim_index: index.freeze)
      end

      def birim(modul) = birim_index.fetch(modul)
      def ayni_birim?(a, b) = birim(a).equal?(birim(b))
      def birim_sayisi = birimler.size
    end

    # Kararlardan dağıtım topolojisi kurar (Sistem seviyesinde ayırma + TRIZ #5 Birleştirme).
    module TopolojiKurucu
      module_function

      # Önce-A: saf monolit, tek dağıtım birimi.
      def monolit(vaka)
        Topoloji.kur("Önce-A: monolit", [DagitimBirimi.new(ad: "monolit", moduller: vaka.modul_adlari.freeze, tur: :monolit)])
      end

      # Önce-B: naif mikroservis, her modül ayrı servis.
      def naif(vaka)
        Topoloji.kur("Önce-B: naif mikroservis",
                     vaka.modul_adlari.map { DagitimBirimi.new(ad: _1.to_s, moduller: [_1].freeze, tur: :servis) })
      end

      # eylemler: { modul => :ayri | :monolit | :birlestir | :insan } (eksik modül :monolit sayılır)
      # - :monolit ve :insan (Hiçbiri / insan incelemeli) modüller monolit çekirdeğinde kalır.
      # - :ayri modül kendi servisine çıkar.
      # - :birlestir modül, birleştirme komşusuyla (önce aynı ekipten en yoğun komşu, yoksa en yoğun
      #   komşu; bkz. Vaka#birlestirme_komsusu) birlikte monolitten TEK bir dağıtım birimi olarak çıkar.
      #   Komşu "modülde kalsın" demiş olsa da birlikte çıkarlar; aynı komşuyu seçen ya da birbirini
      #   seçen birleştir modülleri aynı birimde buluşur.
      #   Her birleştir modülünün tek bir komşu kenarı olduğu için bir grupta en fazla bir
      #   birleştir-dışı modül (kök) bulunur. Kök :insan ise (Hiçbiri / düşük güven / red) fail-closed:
      #   o modül taşınmaz, grup monolitte kalır.
      def kararlardan(vaka, eylemler, ad: "Sonra: Jev + TRIZ")
        eylem = ->(m) { eylemler.fetch(m, :monolit) }
        ebeveyn = vaka.modul_adlari.to_h { [_1, _1] }
        bul = ->(m) { ebeveyn.fetch(m) == m ? m : bul.call(ebeveyn.fetch(m)) }
        vaka.modul_adlari.each do |m|
          komsu = eylem.call(m) == :birlestir ? vaka.birlestirme_komsusu(m) : nil
          ebeveyn[bul.call(m)] = bul.call(komsu) if komsu && bul.call(m) != bul.call(komsu)
        end

        gruplar = vaka.modul_adlari.group_by { bul.call(_1) }.values
        monolit_modulleri = []
        servisler = gruplar.filter_map do |grup|
          kok = grup.detect { eylem.call(_1) != :birlestir }
          kader = if grup.size == 1 then kok ? eylem.call(kok) : :monolit # komşusuz birleştir: yerinde kalır
                  elsif kok && eylem.call(kok) == :insan then :monolit
                  else :ayri
                  end
          if kader == :ayri
            DagitimBirimi.new(ad: grup.join("+"), moduller: grup.freeze, tur: grup.size > 1 ? :birlesik : :servis)
          else
            monolit_modulleri.concat(grup)
            nil
          end
        end
        sirali = monolit_modulleri.sort_by { vaka.modul_adlari.index(_1) }
        birimler = sirali.empty? ? servisler : [DagitimBirimi.new(ad: "monolit", moduller: sirali.freeze, tur: :monolit), *servisler]
        Topoloji.kur(ad, birimler)
      end
    end
  end
end
