# frozen_string_literal: true

require "tmpdir"
require_relative "vaka13_helper"

class Vaka13RaporTest < Minitest::Test
  V = Yenilik::Vaka13
  R = V::Rapor

  def vaka = Vaka13Destek.gercek_vaka

  def test_turkce_sayi_bicimi
    assert_equal "231.600", R.sayi(231_600, 0)
    assert_equal "12,35", R.sayi(12.346, 2)
    assert_equal "1.234,5", R.sayi(1234.5, 1)
    assert_equal "0,0", R.sayi(0.0, 1)
    assert_equal "%71", R.yuzde(0.71)
  end

  def test_karar_raporu_hicbiri_modulunu_isaretler_ve_monolitte_gosterir
    kararlar = [
      V::MimarKarari.new(modul: :sepet, durum: :karar, secim: :birlestir, olasiliklar: { birlestir: 0.8, hicbiri: 0.2 }, ms: 180),
      V::MimarKarari.new(modul: :raporlama, durum: :hicbiri, secim: :hicbiri, olasiliklar: { hicbiri: 0.7, ayri_servis: 0.3 }, ms: 95)
    ]
    topoloji = V::TopolojiKurucu.kararlardan(vaka, kararlar.to_h { [_1.modul, _1.eylem(vaka)] })
    metin = R.karar_raporu(vaka, kararlar, topoloji, "Jev")
    satir = metin.lines.detect { _1.start_with?("| raporlama") }
    assert_includes satir, "monolit"
    assert_includes satir, "⚠ Jev karar vermedi (Hiçbiri), insan mimar incelemeli"
    refute_includes metin.lines.detect { _1.start_with?("| sepet") }, "⚠"
  end

  def test_karar_raporu_ekip_sinirini_asan_birlesimi_gosterir
    kararlar = [
      V::MimarKarari.new(modul: :kullanici, durum: :karar, secim: :birlestir, olasiliklar: { birlestir: 0.8, hicbiri: 0.2 }, ms: 120),
      V::MimarKarari.new(modul: :sepet, durum: :karar, secim: :birlestir, olasiliklar: { birlestir: 0.8, hicbiri: 0.2 }, ms: 130)
    ]
    topoloji = V::TopolojiKurucu.kararlardan(vaka, kararlar.to_h { [_1.modul, _1.eylem(vaka)] })
    metin = R.karar_raporu(vaka, kararlar, topoloji, "Jev")
    komsu = vaka.birlestirme_komsusu(:kullanici)
    assert_includes metin.lines.detect { _1.start_with?("| kullanici") },
                    "⚠ birleşim ekip sınırını aşıyor (#{komsu}: #{vaka.modul(komsu).ekip} ekibi), bağımsız dağıtımı düşürür"
    refute_includes metin.lines.detect { _1.start_with?("| sepet") }, "ekip sınırını"
  end

  def test_kart_birlesecegi_komsuyu_ve_ekip_durumunu_yazar
    verici = V::KararVerici.new(istemci: V::SahteModel.new(vaka), vaka: vaka)
    assert_includes verici.modul_karti(:sepet), "Birleştir seçilirse birleşeceği komşu: kampanya [aynı ekip]"
    assert_includes verici.modul_karti(:kullanici), "ekip sınırını aşar"
  end

  def test_mermaid_sinir_gecen_cagri_kesikli
    sonra = V::TopolojiKurucu.kararlardan(vaka, { sepet: :birlestir, stok: :birlestir, arama: :ayri })
    md = R.mermaid(vaka, [V::TopolojiKurucu.monolit(vaka), sonra], incelenecekler: [:raporlama])
    assert_equal 2, md.scan("```mermaid").size
    once, sonra_md = md.split("### ").last(2)
    assert_includes once, "sepet -->|6| stok"         # monolitte her şey aynı birim
    assert_includes sonra_md, "sepet -->|5| kampanya" # sepet+kampanya birleşik birim
    assert_includes sonra_md, "sepet -.->|6| stok"    # stok, siparis ile ayrı birimde: ağ atlaması
    assert_includes sonra_md, "arama -.->|1| katalog"
    assert_includes md, ":::inceleme"
  end
end

class Vaka13CliTest < Minitest::Test
  V = Yenilik::Vaka13

  def calistir(argv, girdi: "", env: {}, karar_yolu: nil)
    @cikti = StringIO.new
    @hata = StringIO.new
    Dir.mktmpdir do |dizin|
      @docs = File.join(dizin, "docs")
      yol = karar_yolu || File.join(dizin, "kararlar.json")
      yield(yol) if block_given?
      kod = V::Uygulama.start(argv, env: env, input: StringIO.new(girdi), output: @cikti, error: @hata,
                                    karar_yolu: yol, docs_dizini: @docs, istek_sayisi: 300, bekle: ->(_s) {})
      @dosyalar = Dir.children(@docs).sort if Dir.exist?(@docs)
      @olcum = File.read(File.join(@docs, "olcum.md")) if File.exist?(File.join(@docs, "olcum.md"))
      @kararlar_var = File.exist?(yol)
      return kod
    end
  end

  def test_sahte_demo_uctan_uca
    kod = calistir(["--sahte"], girdi: "#{(['2'] * 12).join("\n")}\n")
    out = @cikti.string
    assert_equal 0, kod
    assert_operator out.scan("SAHTE MODEL — anahtarsız demo").size, :>=, 2
    assert_includes out, "Vaka #13"
    assert_includes out, "sepet     [Sepet-Odeme"
    assert_includes out, "MİMAR KARNESİ"
    assert_includes out, "Önce-A monolit"
    assert_includes out, "Senin mimarin vs SAHTE MODEL'in mimarisi"
    refute @kararlar_var, "demo kararlar.json yazmamalı"
  end

  def test_anahtar_yoksa_turkce_mesaj_ve_cikis_1
    kod = calistir([])
    assert_equal 1, kod
    assert_includes @hata.string, "GEMINI_API_KEY ortam değişkeni tanımlı değil"
    assert_includes @hata.string, "--sahte"
    kod = calistir(["olc"], env: { "DECISION_PROVIDER" => "openrouter" })
    assert_equal 1, kod
    assert_includes @hata.string, "OPENROUTER_API_KEY"
  end

  def test_bilinmeyen_arguman
    assert_equal 2, calistir(["--uc"])
    assert_includes @hata.string, "Kullanım"
  end

  def test_olc_kayitli_kararlarla_anahtarsiz_calisir_ve_tablo_yazar
    kod = calistir(["olc"]) do |yol|
      sahte = V::KararVerici.new(istemci: V::SahteModel.new(Vaka13Destek.gercek_vaka), vaka: Vaka13Destek.gercek_vaka)
      kararlar = Vaka13Destek.gercek_vaka.modul_adlari.map { sahte.karar_ver(_1) }
      V::KararDeposu.kaydet(kararlar, kisa_ad: "Jev", saglayici: "Test sağlayıcı", model: "typesafe/jev-test", yol: yol)
    end
    assert_equal 0, kod
    assert_includes @dosyalar, "olcum.md"
    ["Önce-A", "Önce-B", "Sonra eşik 0,50 (ana)", "Sonra eşik 0,40 (duyarlılık)", "Sonra eşik 0,30 (duyarlılık)",
     "±", "p95", "₺/ay", "typesafe/jev-test", "1301", "Eşik başına dağıtım birimi",
     "Jev karar süresi (ms, ort. / maks.)", "modele yeniden sorulmadan"].each { assert_includes @olcum, _1 }
  end

  # Kayıtlı kararlar: hepsi %45 birleştir (ana eşik 0,50 altında). Modele yeniden sorulmaz.
  def test_esik_duyarliligi_ayni_kararlarla_olcer
    vaka = Vaka13Destek.gercek_vaka
    calistir(["olc"]) do |yol|
      kararlar = vaka.modul_adlari.map do |ad|
        V::MimarKarari.new(modul: ad, durum: :dusuk_guven, secim: :birlestir, ms: 500,
                           olasiliklar: { ayri_servis: 0.05, modulde_kalsin: 0.4, birlestir: 0.45, hicbiri: 0.1 })
      end
      V::KararDeposu.kaydet(kararlar, kisa_ad: "Jev", saglayici: "Test", model: "m", yol: yol)
    end
    birim_satiri = @olcum.lines.detect { _1.start_with?("| Dağıtım birimi (adet)") }
    hucreler = birim_satiri.split("|").map(&:strip).reject(&:empty?)
    assert_equal "1 ± 0", hucreler[1]   # Önce-A
    assert_equal "1 ± 0", hucreler[3]   # Sonra 0,50: hiçbir karar uygulanmaz
    refute_equal "1 ± 0", hucreler[4]   # Sonra 0,40: birleştir kararları uygulanır
    assert_includes @olcum, "Sonra + #10 (eşik 0,40)"
    assert_includes @olcum, "ikinci TRIZ müdahalesi (#10 Ön eylem)"
    atlama = @olcum.lines.detect { _1.start_with?("| İstek başına ağ atlaması") }.split("|").map(&:strip).reject(&:empty?)
    assert_operator Float(atlama[6].split(" ± ").first.tr(",", ".")), :<, Float(atlama[4].split(" ± ").first.tr(",", "."))
  end

  def test_esikle_olasiliklari_yeniden_yorumlar
    k = V::MimarKarari.new(modul: :sepet, durum: :dusuk_guven, secim: :birlestir, ms: 1,
                           olasiliklar: { birlestir: 0.47, modulde_kalsin: 0.4, hicbiri: 0.13 })
    assert_equal :karar, k.esikle(0.40).durum
    assert_equal :dusuk_guven, k.esikle(0.50).durum
    h = k.with(durum: :hicbiri, secim: :hicbiri)
    assert_equal :hicbiri, h.esikle(0.30).durum
  end

  def test_olc_sahte_dosyaya_yazmaz_ve_etiketlidir
    assert_equal 0, calistir(%w[olc --sahte])
    assert_includes @cikti.string, "**SAHTE MODEL**"
    assert_nil @dosyalar
    refute @kararlar_var
  end

  def test_grafik_mermaid_yazar
    assert_equal 0, calistir(["grafik"])
    assert_equal ["grafik.md"], @dosyalar
    assert_equal 0, calistir(%w[grafik --sahte])
    assert_equal ["grafik-sahte.md"], @dosyalar
  end
end
