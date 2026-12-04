# frozen_string_literal: true

require_relative "game"
require_relative "providers"

module Yenilik
  # Komut satırı girişi. Sağlayıcı DECISION_PROVIDER ile seçilir (varsayılan gemini);
  # API anahtarı YALNIZCA sağlayıcının kendi ENV.fetch çağrısıyla okunur ve hiçbir yere yazılmaz.
  class CLI
    USAGE = <<~TEXT
      Kullanım: ruby yenilik.rb [--llm-olc] [--yardim]
        --llm-olc   Aynı niyet için gerçek bir generative LLM isteği atıp süresini ölçer
        --yardim    Bu yardımı gösterir
      Ortam değişkenleri:
        DECISION_PROVIDER  gemini (varsayılan) | openrouter
        GEMINI_API_KEY     gemini için zorunlu       OPENROUTER_API_KEY  openrouter için zorunlu
        DECISION_MODEL     karar modeli (gemini: gemini-decision-1, openrouter: typesafe/jev-1.14)
        LLM_MODEL          --llm-olc modeli (gemini varsayılanı: gemini-3.5-flash-lite; openrouter'da zorunlu)
        MIN_CONFIDENCE     fail-closed eşiği (varsayılan 0.5)      NO_COLOR  renkleri kapatır
    TEXT

    def self.start(argv, env: ENV, input: $stdin, output: $stdout, error: $stderr)
      new(argv, env:, input:, output:, error:).run
    end

    def initialize(argv, env:, input:, output:, error:)
      @argv = argv
      @env = env
      @input = input
      @output = output
      @error = error
    end

    # Çıkış kodunu döner; istisnalar kullanıcıya stack trace olarak gösterilmez.
    def run
      unknown = @argv - %w[--llm-olc --yardim -h --help]
      return fail_with("Bilinmeyen seçenek: #{unknown.join(' ')}\n#{USAGE}", 2) unless unknown.empty?
      return (@output.puts(USAGE) || 0) if (@argv & %w[--yardim -h --help]).any?

      provider = Providers.fetch(@env.fetch("DECISION_PROVIDER", Providers::DEFAULT)) do
        return fail_with("HATA: Bilinmeyen DECISION_PROVIDER. Geçerli değerler: #{Providers.names.join(', ')}", 2)
      end
      client_class = provider.client_class
      api_key = client_class.api_key(@env).to_s.strip
      return missing_key(client_class) if api_key.empty?

      ui = UI.new(input: @input, output: @output)
      client = client_class.new(api_key: api_key, model: @env.fetch("DECISION_MODEL", client_class::DEFAULT_MODEL))
      Game.new(ui: ui, client: client, min_confidence: Scoring.min_confidence(@env),
               llm_probe: build_llm_probe(provider, api_key, ui)).play
      0
    rescue UI::Quit
      @output.puts("\nGirdi sona erdi, çıkılıyor. Görüşmek üzere!")
      0
    rescue Interrupt
      @output.puts("\nCtrl+C algılandı, oyun sonlandırıldı. Görüşmek üzere!")
      130
    end

    private

    def build_llm_probe(provider, api_key, ui)
      return nil unless @argv.include?("--llm-olc")

      probe_class = provider.probe_class
      model = @env.fetch("LLM_MODEL", probe_class::DEFAULT_MODEL).to_s.strip
      if model.empty?
        ui.say(ui.palette.paint("--llm-olc için LLM_MODEL ortam değişkeni gerekli (OpenRouter model kimliği). " \
                                "Ölçüm yapılmayacak; ders notu referansı kullanılacak.", :yellow))
        return nil
      end
      probe_class.new(api_key: api_key, model: model)
    end

    def missing_key(client_class)
      fail_with(<<~TEXT, 1)
        HATA: #{client_class::KEY_ENV} ortam değişkeni tanımlı değil (sağlayıcı: #{client_class::PROVIDER_NAME}).
        #{client_class::KEY_HELP}
        Terminalde tanımla:
          export #{client_class::KEY_ENV}=...        (bash/zsh)
          $env:#{client_class::KEY_ENV} = "..."      (PowerShell)
        Anahtarı asla koda veya dosyaya yazma.
      TEXT
    end

    def fail_with(message, code)
      @error.puts(message)
      code
    end
  end
end
