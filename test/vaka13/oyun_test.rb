# frozen_string_literal: true

require_relative "vaka13_helper"

class Vaka13OyunTest < Minitest::Test
  V = Yenilik::Vaka13

  def vaka = Vaka13Destek.gercek_vaka

  def karar(olasiliklar, ms: 100, modul: :sepet, durum: :karar)
    V::MimarKarari.new(modul: modul, durum: durum, secim: olasiliklar.max_by { _2 }&.first,
                       olasiliklar: olasiliklar, ms: ms)
  end

  def test_ceza_kurali_range_sinirlari
    assert_equal 0, V::Ceza.puan(0.0)
    assert_equal 1, V::Ceza.puan(0.05)
    assert_equal 2, V::Ceza.puan(0.10)
    assert_equal 2, V::Ceza.puan(0.49)
    assert_equal 5, V::Ceza.puan(0.50)
    assert_equal 5, V::Ceza.puan(0.9)
  end

  def test_ceza_modelin_olasiliklarindan_hesaplanir
    k = karar({ ayri_servis: 0.71, modulde_kalsin: 0.18, birlestir: 0.08, hicbiri: 0.03 })
    assert_equal 0, V::Ceza.hesapla(k, :ayri_servis)
    assert_equal 5, V::Ceza.hesapla(k, :modulde_kalsin) # 0.71 - 0.18 = 0.53
    k2 = karar({ ayri_servis: 0.45, modulde_kalsin: 0.40, birlestir: 0.1, hicbiri: 0.05 })
    assert_equal 1, V::Ceza.hesapla(k2, :modulde_kalsin) # 0.05
    assert_equal 2, V::Ceza.hesapla(k2, :birlestir)      # 0.35
    assert_nil V::Ceza.hesapla(karar({}, durum: :reddetti), :birlestir)
  end

  def test_rozetler
    isabet = V::Tahmin.new(modul: :a, secim: :birlestir, karar: karar({ birlestir: 0.9, hicbiri: 0.1 }), ceza: 0)
    iska = V::Tahmin.new(modul: :b, secim: :hicbiri, karar: karar({ birlestir: 0.9, hicbiri: 0.1 }), ceza: 5)
    assert_equal "Jev'in İkizi", V::Ceza.rozet([isabet] * 3 + [iska])[1]
    assert_equal "Kaşif", V::Ceza.rozet([isabet, iska])[1]
    assert_equal "Asi Mimar", V::Ceza.rozet([isabet] + [iska] * 3)[1]
  end

  def test_oyun_girdi_dongusu_paralel_karar_minmax_ve_hicbiri_isareti
    adlar = vaka.modul_adlari
    kararlar = adlar.map do |ad|
      olas = ad == :raporlama ? { hicbiri: 0.6, ayri_servis: 0.4 } : { birlestir: 0.7, modulde_kalsin: 0.3 }
      TestSupport.decision(olas, latency_ms: 0.0)
    end
    istemci = TestSupport::ScriptedClient.new(*kararlar)
    sure = 100
    saat = -> { sure += 7 }
    verici = V::KararVerici.new(istemci: istemci, vaka: vaka, saat: saat)
    # İlk modülde geçersiz girdiler: "x", "0", "9" -> tekrar sorulur; sonra hep 3 (birleştir)
    girdi = "x\n0\n9\n#{(['3'] * adlar.size).join("\n")}\n"
    cikti = StringIO.new
    ui = Yenilik::UI.new(input: StringIO.new(girdi), output: cikti, palette: Yenilik::Palette.new(enabled: false))
    sonuc = V::MimarOyunu.new(ui: ui, verici: verici, vaka: vaka).oyna
    metin = cikti.string

    assert_equal 3, metin.scan("Geçersiz seçim").size
    assert(istemci.requests.none? { _1.fetch(:main_thread) }, "karar arka plan thread'inde istenmeli")
    assert_equal adlar.size, sonuc.tahminler.size
    assert(sonuc.tahminler.all? { _1.secim == :birlestir })
    raporlama = sonuc.tahminler.detect { _1.modul == :raporlama }
    assert_equal :hicbiri, raporlama.karar.durum
    assert_equal 5, raporlama.ceza # 0.6 - 0.0
    assert_equal 5, sonuc.toplam_ceza
    assert_includes metin, "⚠ Test Decision karar vermedi (Hiçbiri), insan mimar incelemeli"
    assert_includes metin, "sepet (Test Decision 7 ms)"
    assert_includes metin, "Model : %70 birleştir | %30 modülde kalsın"
    assert_includes metin, "Sen   : birleştir (modelin 1. tercihi) → 0 ceza"
    assert_includes metin, "Rozet: Jev'in İkizi"
    assert_includes metin, "En hızlı karar:"
  end
end
