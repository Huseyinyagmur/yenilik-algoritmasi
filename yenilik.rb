#!/usr/bin/env ruby
# frozen_string_literal: true

# Giriş noktası: yalnızca kütüphaneyi yükler ve CLI'ı başlatır.
require_relative "lib/yenilik"

exit(Yenilik::CLI.start(ARGV))
