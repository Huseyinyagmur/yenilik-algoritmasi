# frozen_string_literal: true

require_relative "../test_helper"
require_relative "../../lib/yenilik/vaka13"

module Vaka13Destek
  V = Yenilik::Vaka13

  module_function

  def gercek_vaka = (@gercek_vaka ||= V::Veri.yukle)

  # Elle hesaplanabilir küçük vaka.
  # moduller: { ad => [ekip, haftalik, paylasilan_tablo] }, cagrilar: [[kaynak, hedef, adet]]
  def kucuk_vaka(moduller:, cagrilar: [], uc_noktalar: [], maliyet: {})
    V::Vaka.new(
      platform: "Test",
      moduller: moduller.to_h do |ad, (ekip, haftalik, tablo)|
        [ad, V::Modul.new(ad: ad, ekip: ekip, haftalik_degisiklik: haftalik.to_f,
                          veri_sahipligi: tablo ? "paylasilan" : "kendi", paylasilan_tablo: tablo, durumsuz_mu: true)]
      end,
      cagrilar: cagrilar.map { |k, h, a| V::Cagri.new(kaynak: k, hedef: h, adet: a) },
      uc_noktalar: uc_noktalar,
      soru: "Bu modül için en doğru dağıtım kararı nedir?", yonerge: "",
      secenekler: gercek_vaka.secenekler,
      maliyet: V::Veri.maliyet_kur({}).with(**maliyet)
    )
  end

  def uc(ad, giris, iz, pay: 1.0)
    V::UcNokta.new(ad: ad, etiket: ad.to_s, pay: pay, giris: giris,
                   iz: iz.map { |k, h, a| V::Cagri.new(kaynak: k, hedef: h, adet: a) })
  end
end
