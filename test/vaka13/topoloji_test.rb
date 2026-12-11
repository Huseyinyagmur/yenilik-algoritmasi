# frozen_string_literal: true

require_relative "vaka13_helper"

class Vaka13TopolojiTest < Minitest::Test
  K = Yenilik::Vaka13::TopolojiKurucu

  # a <-> b yoğun (5), b <-> c orta (2), c <-> d zayıf (1)
  def vaka
    Vaka13Destek.kucuk_vaka(
      moduller: { a: ["T1", 1], b: ["T1", 1], c: ["T2", 1], d: ["T2", 1] },
      cagrilar: [[:a, :b, 5], [:b, :c, 2], [:c, :d, 1]]
    )
  end

  def birimler(topoloji) = topoloji.birimler.map { [_1.tur, _1.moduller] }

  def test_monolit_ve_naif
    assert_equal [[:monolit, %i[a b c d]]], birimler(K.monolit(vaka))
    assert_equal 4, K.naif(vaka).birim_sayisi
    assert(K.naif(vaka).birimler.all? { _1.tur == :servis })
  end

  def test_birlestir_once_ayni_ekipten_en_yogun_komsuyu_secer
    assert_equal :b, vaka.en_yogun_komsu(:c)        # c: b=2 (T1), d=1 (T2)
    assert_equal :d, vaka.birlestirme_komsusu(:c)   # c T2 -> aynı ekipten d
    refute vaka.ekip_sinirini_asar?(:c)
    t = K.kararlardan(vaka, { a: :monolit, b: :ayri, c: :birlestir, d: :ayri })
    assert t.ayni_birim?(:c, :d)
    refute t.ayni_birim?(:b, :c)
    assert_includes birimler(t), [:birlesik, %i[c d]]
  end

  # e (T3) yalnızca T1 modülleriyle konuşur: aynı ekipten komşu yok -> en yoğun komşu a'ya düşer.
  def test_ayni_ekipten_komsu_yoksa_en_yogun_komsuya_duser_ve_siniri_asar
    v = Vaka13Destek.kucuk_vaka(
      moduller: { a: ["T1", 1], b: ["T1", 1], e: ["T3", 1] },
      cagrilar: [[:e, :a, 4], [:e, :b, 1], [:a, :b, 1]]
    )
    assert_equal :a, v.birlestirme_komsusu(:e)
    assert v.ekip_sinirini_asar?(:e)
    assert_equal :b, v.birlestirme_komsusu(:a) # a: e=4 (T3) > b=1 (T1), ama aynı ekip önce
    refute v.ekip_sinirini_asar?(:a)

    t = K.kararlardan(v, { a: :ayri, b: :monolit, e: :birlestir })
    assert t.ayni_birim?(:e, :a)
    assert_equal :birlesik, t.birim(:e).tur
  end

  def test_gercek_veride_birlestirme_ekip_icinde_kalir
    v = Vaka13Destek.gercek_vaka
    assert_equal :stok, v.en_yogun_komsu(:sepet)
    assert_equal :kampanya, v.birlestirme_komsusu(:sepet)  # Sepet-Odeme
    assert_equal :siparis, v.birlestirme_komsusu(:stok)    # Lojistik
    assert_equal :sepet, v.birlestirme_komsusu(:kampanya)
    assert v.ekip_sinirini_asar?(:kullanici) # Platform ekibinden çağrıştığı komşu yok
    t = K.kararlardan(v, { sepet: :birlestir, stok: :birlestir, kampanya: :birlestir, siparis: :ayri })
    assert_includes birimler(t), [:birlesik, %i[sepet kampanya]] # karşılıklı birleştir, tek ekip
    assert_includes birimler(t), [:birlesik, %i[siparis stok]]   # stok -> siparis (Lojistik)
    refute t.ayni_birim?(:sepet, :stok)                          # ekip sınırı aşılmaz
  end

  def test_karsilikli_birlestir_kendi_birlesik_servisini_kurar
    t = K.kararlardan(vaka, { a: :birlestir, b: :birlestir, c: :monolit, d: :monolit })
    assert_equal [[:monolit, %i[c d]], [:birlesik, %i[a b]]], birimler(t)
  end

  # Başlangıç monolit: birleştir, komşu "modülde kalsın" dese de ikisini birlikte monolitten çıkarır.
  def test_birlestir_komsusuyla_birlikte_monolitten_tek_birim_olarak_cikar
    t = K.kararlardan(vaka, { a: :birlestir, b: :monolit, c: :monolit, d: :monolit })
    assert_equal [[:monolit, %i[c d]], [:birlesik, %i[a b]]], birimler(t)
  end

  def test_ayni_komsuyu_secen_iki_birlestir_tek_birimde_bulusur
    v = Vaka13Destek.kucuk_vaka(
      moduller: { a: ["T1", 1], b: ["T1", 1], c: ["T1", 1], d: ["T2", 1] },
      cagrilar: [[:a, :b, 5], [:c, :b, 4], [:b, :d, 1]]
    )
    assert_equal [:b, :b], [v.birlestirme_komsusu(:a), v.birlestirme_komsusu(:c)]
    t = K.kararlardan(v, { a: :birlestir, b: :monolit, c: :birlestir, d: :monolit })
    assert_equal [[:monolit, %i[d]], [:birlesik, %i[a b c]]], birimler(t)
  end

  def test_komsusu_insan_incelemesinde_olan_birlestir_monolitte_kalir
    t = K.kararlardan(vaka, { a: :birlestir, b: :insan, c: :monolit, d: :monolit })
    assert_equal [[:monolit, %i[a b c d]]], birimler(t)
  end

  def test_komsusu_ayri_servis_olan_birlestir_o_servise_katilir
    t = K.kararlardan(vaka, { a: :birlestir, b: :ayri, c: :monolit, d: :monolit })
    assert_equal [[:monolit, %i[c d]], [:birlesik, %i[a b]]], birimler(t)
  end

  def test_hicbiri_insan_incelemesi_modulu_monolitte_birakir
    t = K.kararlardan(vaka, { a: :insan, b: :ayri, c: :ayri, d: :ayri })
    assert_equal :monolit, t.birim(:a).tur
    assert_equal [:a], t.birim(:a).moduller
  end

  def test_eksik_karar_monolit_sayilir_ve_her_modul_tek_birimde
    t = K.kararlardan(vaka, { b: :ayri })
    assert_equal %i[a c d], t.birim(:a).moduller
    assert_equal %i[a b c d], t.birimler.flat_map(&:moduller).sort
  end
end
