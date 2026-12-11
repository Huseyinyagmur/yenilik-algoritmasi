# frozen_string_literal: true

require "tmpdir"
require_relative "vaka13_helper"

class Vaka13MimarKarariTest < Minitest::Test
  V = Yenilik::Vaka13
  Response = TestSupport::Response

  def vaka = Vaka13Destek.gercek_vaka

  def verici(istemci, saat: TestSupport.clock(1000, 1184), **)
    @beklemeler = []
    V::KararVerici.new(istemci: istemci, vaka: vaka, bekle: ->(s) { @beklemeler << s }, saat: saat, **)
  end

  def olas(ayri, kalsin, birlestir, hicbiri)
    { ayri_servis: ayri, modulde_kalsin: kalsin, birlestir: birlestir, hicbiri: hicbiri }
  end

  def test_gemini_yanitinin_ayristirilmasi_normal_dagilim
    body = TestSupport.gemini_body(choice: "birlestir",
                                   probabilities: { "ayri_servis" => 0.12, "modulde_kalsin" => 0.2, "birlestir" => 0.65, "hicbiri" => 0.03 })
    transport = TestSupport::FakeTransport.new(Response.new(code: 200, body: body))
    client = Yenilik::GeminiDecisionClient.new(api_key: "test-anahtar", transport: transport)
    karar = verici(client).karar_ver(:sepet)

    assert_equal :karar, karar.durum
    assert_equal :birlestir, karar.secim
    assert_equal :birlestir, karar.eylem(vaka)
    assert_in_delta 0.65, karar.olasilik(:birlestir)
    assert_equal 1, karar.sira(:birlestir)
    assert_equal 2, karar.sira(:modulde_kalsin)
    assert_equal 184, karar.ms

    istek = transport.calls.first
    assert_equal "test-anahtar", istek.fetch(:headers).fetch("x-goog-api-key")
    assert_includes istek.fetch(:body).fetch("input"), "Modül: sepet"
    assert_includes istek.fetch(:body).fetch("input"), "stok [Lojistik ekibi] istek başına 6 çağrı"
    soru = istek.fetch(:body).dig("questions", "adim")
    assert_includes soru.fetch("instructions"), "Bu modül için en doğru dağıtım kararı nedir?"
    assert_equal %w[ayri_servis modulde_kalsin birlestir hicbiri], soru.fetch("criteria").keys
  end

  def test_openrouter_jev_ayni_arayuzle_calisir
    body = TestSupport.jev_body(choice: "ayri_servis",
                                probabilities: { "ayri_servis" => 0.71, "modulde_kalsin" => 0.18, "birlestir" => 0.08, "hicbiri" => 0.03 })
    transport = TestSupport::FakeTransport.new(Response.new(code: 200, body: body))
    client = Yenilik::OpenRouterDecisionClient.new(api_key: "test-anahtar", transport: transport)
    karar = verici(client).karar_ver(:odeme)

    assert_equal :ayri_servis, karar.secim
    assert_includes transport.calls.first.fetch(:body).fetch("state"), "Modül: odeme"
    assert_equal "typesafe/jev-1.14", transport.calls.first.fetch(:body).fetch("model")
    assert_equal "typesafe/jev-1.14-20261001", karar.surum
  end

  def test_hicbiri_karar_uydurmaz_modul_monolitte_kalir
    istemci = TestSupport::ScriptedClient.new(TestSupport.decision(olas(0.1, 0.1, 0.1, 0.7)))
    karar = verici(istemci).karar_ver(:raporlama)
    assert_equal :hicbiri, karar.durum
    assert karar.incelenmeli?
    assert_equal :insan, karar.eylem(vaka)

    topoloji = V::TopolojiKurucu.kararlardan(vaka, { raporlama: karar.eylem(vaka) })
    assert_equal :monolit, topoloji.birim(:raporlama).tur
  end

  def test_dusuk_guven_fail_closed
    istemci = TestSupport::ScriptedClient.new(TestSupport.decision(olas(0.4, 0.3, 0.2, 0.1)))
    karar = verici(istemci, min_guven: 0.5).karar_ver(:arama)
    assert_equal :dusuk_guven, karar.durum
    assert_equal :ayri_servis, karar.secim
    assert_equal :insan, karar.eylem(vaka)
  end

  def test_beklenmeyen_yanit_sekli_gurultulu_hata
    bozuk = TestSupport::FakeTransport.new(Response.new(code: 200, body: '{"answers":{"adim":{"type":"text"}}}'))
    client = Yenilik::GeminiDecisionClient.new(api_key: "k", transport: bozuk)
    hata = assert_raises(V::KararHatasi) { verici(client).karar_ver(:sepet) }
    assert_includes hata.message, "beklenmeyen yanıt"

    yabanci = TestSupport::ScriptedClient.new(TestSupport.decision({ caching: 0.9, other: 0.1 }))
    hata = assert_raises(V::KararHatasi) { verici(yabanci).karar_ver(:sepet) }
    assert_includes hata.message, "beklenen şekilde değil"
  end

  def test_ag_hatasinda_uc_deneme_sonra_anlasilir_hata
    hata_karari = Yenilik::Decision.failure(:unreachable, "Model ulaşılamadı: zaman aşımı")
    iyi = TestSupport.decision(olas(0.1, 0.8, 0.05, 0.05))
    istemci = TestSupport::ScriptedClient.new(hata_karari, hata_karari, iyi)
    assert_equal :modulde_kalsin, verici(istemci).karar_ver(:kullanici).secim
    assert_equal [1, 2], @beklemeler

    istemci = TestSupport::ScriptedClient.new(hata_karari, hata_karari, hata_karari)
    hata = assert_raises(V::KararHatasi) { verici(istemci).karar_ver(:kullanici) }
    assert_includes hata.message, "3 denemede ulaşılamadı"
    assert_includes hata.message, "zaman aşımı"
    assert_equal 3, istemci.requests.size
  end

  def test_red_karar_yok_olarak_isaretlenir
    istemci = TestSupport::ScriptedClient.new(Yenilik::Decision.failure(:refusal, "reddetti"))
    karar = verici(istemci).karar_ver(:yorum)
    assert_equal :reddetti, karar.durum
    assert_empty karar.olasiliklar
    assert_nil karar.sira(:birlestir)
  end

  def test_sahte_model_deterministik_ve_etiketli
    sahte = V::SahteModel.new(vaka)
    v = verici(sahte, saat: -> { 0 })
    assert_equal "SAHTE MODEL", v.model_adi
    assert_equal :birlestir, v.karar_ver(:sepet).secim
    assert_equal :ayri_servis, v.karar_ver(:arama).secim
    assert_equal :modulde_kalsin, v.karar_ver(:kullanici).secim
    assert_equal v.karar_ver(:odeme), v.karar_ver(:odeme)
  end

  def test_karar_deposu_gidis_donus_ve_bozuk_dosya
    kararlar = [
      V::MimarKarari.new(modul: :sepet, durum: :karar, secim: :birlestir, olasiliklar: olas(0.1, 0.2, 0.6, 0.1), ms: 184),
      V::MimarKarari.new(modul: :yorum, durum: :reddetti, secim: nil, olasiliklar: {}, ms: 90)
    ]
    Dir.mktmpdir do |dizin|
      yol = File.join(dizin, "kararlar.json")
      V::KararDeposu.kaydet(kararlar, kisa_ad: "Jev", saglayici: "Test", model: "m-1", yol: yol,
                                      tarih: "2026-12-11T10:00:00+03:00")
      okunan = V::KararDeposu.oku(vaka, yol)
      assert_equal kararlar, okunan.kararlar
      assert_equal ["Jev", "Test", "m-1", "2026-12-11T10:00:00+03:00"],
                   [okunan.kisa_ad, okunan.saglayici, okunan.model, okunan.tarih]

      File.write(yol, '{"kararlar":[{"modul":"hayalet"}]}')
      assert_raises(V::VeriHatasi) { V::KararDeposu.oku(vaka, yol) }
      File.write(yol, "bozuk")
      assert_raises(V::VeriHatasi) { V::KararDeposu.oku(vaka, yol) }
    end
  end
end
