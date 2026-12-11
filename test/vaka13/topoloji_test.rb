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

  def test_birlestir_en_yogun_komsuyu_secer
    assert_equal :b, vaka.en_yogun_komsu(:a)
    assert_equal :b, vaka.en_yogun_komsu(:c) # c: b=2, d=1
    t = K.kararlardan(vaka, { a: :monolit, b: :ayri, c: :birlestir, d: :ayri })
    assert t.ayni_birim?(:b, :c)
    refute t.ayni_birim?(:c, :d)
    assert_includes birimler(t), [:birlesik, %i[b c]]
  end

  def test_karsilikli_birlestir_kendi_birlesik_servisini_kurar
    t = K.kararlardan(vaka, { a: :birlestir, b: :birlestir, c: :monolit, d: :monolit })
    assert_equal [[:monolit, %i[c d]], [:birlesik, %i[a b]]], birimler(t)
  end

  def test_monolitte_kalan_komsuya_birlestir_monolite_girer
    t = K.kararlardan(vaka, { a: :birlestir, b: :monolit, c: :ayri, d: :ayri })
    assert t.ayni_birim?(:a, :b)
    assert_equal :monolit, t.birim(:a).tur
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
