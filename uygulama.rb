#!/usr/bin/env ruby
# frozen_string_literal: true

# YZM379 Vaka #13 — Monolit mi mikroservis mi? (Çarşı e-ticaret)
# Giriş noktası: yalnızca kütüphaneyi yükler ve CLI'ı başlatır.
require_relative "lib/yenilik/vaka13"

exit(Yenilik::Vaka13::Uygulama.start(ARGV))
