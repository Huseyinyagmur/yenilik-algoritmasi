# frozen_string_literal: true

require "tmpdir"
require_relative "vaka13_helper"

class Vaka13VeriTest < Minitest::Test
  V = Yenilik::Vaka13

  def vaka = Vaka13Destek.gercek_vaka

  def test_gercek_veri_symbol_anahtarli_ve_en_az_10_modul
    assert_operator vaka.moduller.size, :>=, 10
    assert(vaka.moduller.keys.all?(Symbol))
    assert_equal 4, vaka.moduller.values.map(&:ekip).uniq.size
    assert_equal "Sepet-Odeme", vaka.modul(:sepet).ekip
    assert_raises(KeyError) { vaka.modul(:yok) }
  end

  def test_secenekler_datadan_gelir_sirasi_sabit_hicbiri_sonda
    assert_equal %i[ayri_servis modulde_kalsin birlestir hicbiri], vaka.secenekler.map(&:anahtar)
    assert_equal %i[ayri monolit birlestir insan], vaka.secenekler.map(&:eylem)
    assert_equal "Hiçbiri", vaka.secenekler.last.etiket
    assert_equal({ key: :ayri_servis, label: "ayrı servis", definition: vaka.secenekler.first.tanim },
                 vaka.secenekler.first.to_option)
  end

  def test_uc_nokta_izlerindeki_her_kenar_cagri_grafiginde_var
    kenarlar = vaka.cagrilar.map { [_1.kaynak, _1.hedef] }
    vaka.uc_noktalar.flat_map(&:iz).each do |cagri|
      assert_includes kenarlar, [cagri.kaynak, cagri.hedef]
    end
    assert_in_delta 1.0, vaka.uc_noktalar.sum(&:pay), 1e-9
  end

  def test_sohbetli_cekirdek_en_yogun_komsular
    assert_equal :stok, vaka.en_yogun_komsu(:sepet)
    assert_equal :sepet, vaka.en_yogun_komsu(:stok)
    assert_equal :sepet, vaka.en_yogun_komsu(:kampanya)
    assert_equal [[:stok, 6], [:kampanya, 5], [:katalog, 3]], vaka.komsular(:sepet).first(3)
  end

  def test_bos_ve_eksik_alanlar_varsayilanla_doldurulur
    Dir.mktmpdir do |dizin|
      File.write(File.join(dizin, "moduller.yml"), "moduller:\n  a: {}\n  b:\n    ekip: X\n")
      File.write(File.join(dizin, "cagrilar.yml"), "")
      File.write(File.join(dizin, "uc_noktalar.yml"), "uc_noktalar:\n  u:\n    iz:\n      - [a, b]\n")
      File.write(File.join(dizin, "maliyet.yml"), "")
      FileUtils.cp(File.join(V::VERI_DIZINI, "secenekler.yml"), dizin)

      v = V::Veri.yukle(dizin)
      assert_equal "Bilinmeyen", v.modul(:a).ekip
      assert_in_delta 0.0, v.modul(:a).haftalik_degisiklik
      assert_empty v.cagrilar
      assert_equal :a, v.uc_noktalar.first.giris
      assert_equal 1, v.uc_noktalar.first.iz.first.adet
      assert_equal 10_000, v.maliyet.istek_sayisi
      assert_equal 5, v.maliyet.tohumlar.size
    end
  end

  def test_eksik_dosya_ve_bilinmeyen_modul_anlasilir_hata_verir
    Dir.mktmpdir do |dizin|
      hata = assert_raises(V::VeriHatasi) { V::Veri.yukle(dizin) }
      assert_includes hata.message, "data/moduller.yml"

      FileUtils.cp(Dir[File.join(V::VERI_DIZINI, "*.yml")], dizin)
      File.write(File.join(dizin, "cagrilar.yml"), "cagrilar:\n  - { kaynak: sepet, hedef: hayalet }\n")
      hata = assert_raises(V::VeriHatasi) { V::Veri.yukle(dizin) }
      assert_includes hata.message, "hayalet"
    end
  end
end

class Vaka13KuralTest < Minitest::Test
  KOK = File.expand_path("../..", __dir__)

  def kaynaklar = Dir[File.join(KOK, "lib/**/*.rb")] + [File.join(KOK, "uygulama.rb"), File.join(KOK, "yenilik.rb")]

  # Rastgelelik yalnızca tohumlu simülasyonda; kararlar asla rastgele değil.
  def test_rastgelelik_yalnizca_simulasyonda
    ihlaller = kaynaklar.reject { _1.end_with?("vaka13/simulasyon.rb") }
                        .select { File.read(_1).match?(/\bRandom\b|\brand\b|\.shuffle\b|\.sample\b/) }
    assert_empty ihlaller
  end

  def test_yasakli_kaliplar_yok
    desen = /method_missing|OpenStruct|YAML\.load\b|YAML\.load_file|\.to_i\b|refine\s/
    ihlaller = Dir[File.join(KOK, "lib/yenilik/vaka13/**/*.rb")].select { File.read(_1).match?(desen) }
    assert_empty ihlaller
    assert(kaynaklar.all? { File.read(_1).include?("# frozen_string_literal: true") })
  end
end
