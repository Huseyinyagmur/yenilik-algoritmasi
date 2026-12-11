# frozen_string_literal: true

require_relative "vaka13_helper"

class Vaka13SimulasyonTest < Minitest::Test
  V = Yenilik::Vaka13
  K = V::TopolojiKurucu

  # a (T1) -> b (T1) 3 çağrı; c (T2). a ve c "urunler" tablosunu paylaşır.
  def vaka(**maliyet)
    Vaka13Destek.kucuk_vaka(
      moduller: { a: ["T1", 3, "urunler"], b: ["T1", 2], c: ["T2", 1, "urunler"] },
      cagrilar: [[:a, :b, 3]],
      uc_noktalar: [Vaka13Destek.uc(:u, :a, [[:a, :b, 3]])],
      maliyet: { istek_sayisi: 200, tohumlar: [1, 2, 3], **maliyet }
    )
  end

  def test_sinir_gecen_cagri_ag_atlamasi_ayni_birim_ici_sayilmaz
    v = vaka
    sim = V::Simulasyon.new(v)
    uc = v.uc_noktalar.first
    _, monolit_atlama = sim.istek_suresi(K.monolit(v), uc, Random.new(5))
    _, naif_atlama = sim.istek_suresi(K.naif(v), uc, Random.new(5))
    _, birlesik_atlama = sim.istek_suresi(K.kararlardan(v, { a: :birlestir, b: :ayri, c: :ayri }), uc, Random.new(5))
    assert_equal 0, monolit_atlama
    assert_equal 3, naif_atlama
    assert_equal 0, birlesik_atlama
  end

  def test_ag_atlamasi_gecikmeyi_artirir_ortak_rastgele_sayilarla
    v = vaka
    sim = V::Simulasyon.new(v)
    uc = v.uc_noktalar.first
    monolit, = sim.istek_suresi(K.monolit(v), uc, Random.new(9))
    naif, = sim.istek_suresi(K.naif(v), uc, Random.new(9))
    assert_operator naif, :>, monolit + 3 * v.maliyet.serilestirme_ms
  end

  # Şema değişikliği yokken: elle hesap.
  #   naif: her birim tek ekipli, yalnızca kendi birimi -> %100 bağımsız, patlama 1
  #   monolit: 2 ekip tek birimde -> %0 bağımsız, patlama 3 (tüm modüller)
  def test_bagimsiz_oran_ve_patlama_yaricapi_elle_hesap
    v = vaka(sema_degisikligi_orani: 0.0)
    sim = V::Simulasyon.new(v)
    naif = sim.kos(K.naif(v), 1)
    monolit = sim.kos(K.monolit(v), 1)
    assert_in_delta 1.0, naif.bagimsiz_oran
    assert_in_delta 1.0, naif.patlama_yaricapi
    assert_in_delta v.maliyet.bagimsiz_dagitim_hatti_saat, naif.bekleme_saat
    assert_in_delta 0.0, monolit.bagimsiz_oran
    assert_in_delta 3.0, monolit.patlama_yaricapi
    assert_operator monolit.bekleme_saat, :>, naif.bekleme_saat
  end

  # Ekip sınırını aşan birleşim (a:T1 + c:T2) çok ekipli birim kurar -> release trenine bağlanır.
  def test_ekip_sinirini_asan_birlesim_bagimsiz_dagitimi_dusurur
    v = Vaka13Destek.kucuk_vaka(
      moduller: { a: ["T1", 3], c: ["T2", 3] }, cagrilar: [[:a, :c, 4]],
      uc_noktalar: [Vaka13Destek.uc(:u, :a, [[:a, :c, 4]])],
      maliyet: { istek_sayisi: 50, sema_degisikligi_orani: 0.0 }
    )
    assert v.ekip_sinirini_asar?(:a)
    sim = V::Simulasyon.new(v)
    birlesik = K.kararlardan(v, { a: :birlestir, c: :ayri })
    assert_in_delta 1.0, sim.kos(K.naif(v), 1).bagimsiz_oran
    assert_in_delta 0.0, sim.kos(birlesik, 1).bagimsiz_oran
  end

  # #10 Ön eylem: a(T1) -> c(T2) 4 çağrı (toplu), a -> b(T1) 3 çağrı (aynı ekip), a -> d(T2) 2 çağrı (eşik altı)
  def on_eylem_vakasi
    Vaka13Destek.kucuk_vaka(
      moduller: { a: ["T1", 1], b: ["T1", 1], c: ["T2", 1], d: ["T2", 1] },
      cagrilar: [[:a, :c, 4], [:a, :b, 3], [:a, :d, 2]],
      uc_noktalar: [Vaka13Destek.uc(:u, :a, [[:a, :c, 4], [:a, :b, 3], [:a, :d, 2]])],
      maliyet: { istek_sayisi: 100, tohumlar: [1, 2] }
    )
  end

  def test_on_eylem_ekip_siniri_gecen_yogun_kenari_tek_atlamaya_indirir
    v = on_eylem_vakasi
    naif = K.naif(v)
    uc = v.uc_noktalar.first
    _, normal = V::Simulasyon.new(v).istek_suresi(naif, uc, Random.new(3))
    _, toplu = V::Simulasyon.new(v, on_yukleme: true).istek_suresi(naif, uc, Random.new(3))
    assert_equal 4 + 3 + 2, normal
    assert_equal 1 + 3 + 2, toplu # yalnızca a -> c toplu; aynı ekip (a -> b) ve eşik altı (a -> d) değişmez
    assert_equal [[:a, :c]], V::Simulasyon.new(v, on_yukleme: true).toplu_kenarlar(naif).map { [_1.kaynak, _1.hedef] }
    assert_empty V::Simulasyon.new(v).toplu_kenarlar(naif)
  end

  def test_on_eylem_ayni_birimdeki_kenara_dokunmaz_ve_gecikmeyi_dusurur
    v = on_eylem_vakasi
    uc = v.uc_noktalar.first
    sim = V::Simulasyon.new(v, on_yukleme: true)
    _, monolit_atlama = sim.istek_suresi(K.monolit(v), uc, Random.new(3))
    assert_equal 0, monolit_atlama
    assert_empty sim.toplu_kenarlar(K.monolit(v))

    normal, = V::Simulasyon.new(v).istek_suresi(K.naif(v), uc, Random.new(3))
    toplu, = sim.istek_suresi(K.naif(v), uc, Random.new(3))
    assert_operator toplu, :<, normal
    assert_operator V::Simulasyon.new(v, on_yukleme: true).kos(K.naif(v), 1).p95_ms, :<,
                    V::Simulasyon.new(v).kos(K.naif(v), 1).p95_ms
  end

  def test_on_eylem_dagitim_metriklerini_degistirmez
    v = on_eylem_vakasi
    normal = V::Simulasyon.new(v).kos(K.naif(v), 1)
    toplu = V::Simulasyon.new(v, on_yukleme: true).kos(K.naif(v), 1)
    assert_equal [normal.bagimsiz_oran, normal.patlama_yaricapi, normal.bekleme_saat, normal.birim_sayisi, normal.aylik_tl],
                 [toplu.bagimsiz_oran, toplu.patlama_yaricapi, toplu.bekleme_saat, toplu.birim_sayisi, toplu.aylik_tl]
  end

  def test_sema_degisikligi_paylasan_birimleri_de_dagitir
    v = vaka(sema_degisikligi_orani: 1.0)
    sim = V::Simulasyon.new(v)
    naif = K.naif(v)
    etkilenen = sim.etkilenen_birimler(naif, v.modul(:a), true)
    assert_equal %w[a c], etkilenen.map(&:ad)
    refute sim.bagimsiz?(etkilenen)
    assert sim.bagimsiz?(sim.etkilenen_birimler(naif, v.modul(:b), true)) # b kendi tablosunda
    # Her değişiklik şema değişikliği: a ve c değişiklikleri 2 modül, b değişiklikleri 1 modül dağıtır.
    sonuc = sim.kos(naif, 1)
    assert_operator sonuc.patlama_yaricapi, :>, 1.0
    assert_operator sonuc.bagimsiz_oran, :<, 1.0
  end

  def test_aylik_maliyet_ve_birim_sayisi
    v = vaka
    m = v.maliyet
    birim = m.birim_sabit_aylik_tl + m.birim_isletim_saati_ay * m.isletim_saati_ucreti_tl
    sim = V::Simulasyon.new(v)
    assert_in_delta birim + 3 * m.modul_basi_aylik_tl, sim.aylik_maliyet(K.monolit(v))
    assert_in_delta 3 * birim + 3 * m.modul_basi_aylik_tl, sim.aylik_maliyet(K.naif(v))
  end

  def test_ayni_tohum_ayni_sonuc_farkli_tohum_farkli
    v = vaka
    sim = V::Simulasyon.new(v)
    t = K.naif(v)
    assert_equal sim.kos(t, 42), V::Simulasyon.new(v).kos(t, 42)
    refute_equal sim.kos(t, 42).p95_ms, sim.kos(t, 43).p95_ms
  end

  def test_olc_tohum_basina_kosup_ortalama_std_verir
    v = vaka
    ozet = V::Simulasyon.new(v).olc(K.naif(v))
    assert_in_delta 3.0, ozet.fetch(:atlama).ortalama
    assert_in_delta 0.0, ozet.fetch(:atlama).std
    assert_in_delta 3.0, ozet.fetch(:birim_sayisi).ortalama
    refute ozet.key?(:degisiklik_sayisi)
  end

  def test_istatistik_ornek_std
    s = V::Istatistik.hesapla([1.0, 2.0, 3.0])
    assert_in_delta 2.0, s.ortalama
    assert_in_delta 1.0, s.std
    assert_in_delta 0.0, V::Istatistik.hesapla([4.0]).std
  end

  def test_gercek_veride_celiskinin_iki_ucu
    v = Vaka13Destek.gercek_vaka
    sim = V::Simulasyon.new(v)
    a = sim.kos(K.monolit(v), 1301, istek_sayisi: 2000)
    b = sim.kos(K.naif(v), 1301, istek_sayisi: 2000)
    assert_operator b.bagimsiz_oran, :>, a.bagimsiz_oran # bağımsız dağıtım: B iyi
    assert_operator b.p95_ms, :>, a.p95_ms               # gecikme: A iyi
    assert_operator b.aylik_tl, :>, a.aylik_tl           # işletim: A iyi
  end
end
