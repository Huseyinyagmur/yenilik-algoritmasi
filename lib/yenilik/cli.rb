# frozen_string_literal: true

require_relative "game"
require_relative "llm_probe"

module Yenilik
  # Komut satırı girişi. API anahtarı YALNIZCA ENV.fetch("OPENROUTER_API_KEY") ile okunur.
  class CLI
    USAGE = <<~TEXT
      Kullanım: ruby yenilik.rb [--llm-olc] [--yardim]
        --llm-olc   Aynı niyet için LLM_MODEL ile gerçek bir chat completions isteği atıp süresini ölçer
        --yardim    Bu yardımı gösterir
      Ortam değişkenleri: OPENROUTER_API_KEY (zorunlu), DECISION_MODEL, MIN_CONFIDENCE, LLM_MODEL, NO_COLOR
    TEXT

    def self.start(argv, api_key: ENV.fetch("OPENROUTER_API_KEY", ""), env: ENV,
                   input: $stdin, output: $stdout, error: $stderr)
      new(argv, api_key:, env:, input:, output:, error:).run
    end

    def initialize(argv, api_key:, env:, input:, output:, error:)
      @argv = argv
      @api_key = api_key.to_s.strip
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

      return missing_key if @api_key.empty?

      ui = UI.new(input: @input, output: @output)
      llm_probe = build_llm_probe(@api_key, ui)
      Game.new(ui: ui, client: DecisionClient.new(api_key: @api_key, model: @env.fetch("DECISION_MODEL", DecisionClient::DEFAULT_MODEL)),
               min_confidence: Scoring.min_confidence(@env), llm_probe: llm_probe).play
      0
    rescue UI::Quit
      @output.puts("\nGirdi sona erdi, çıkılıyor. Görüşmek üzere!")
      0
    rescue Interrupt
      @output.puts("\nCtrl+C algılandı, oyun sonlandırıldı. Görüşmek üzere!")
      130
    end

    private

    def build_llm_probe(api_key, ui)
      return nil unless @argv.include?("--llm-olc")

      model = @env.fetch("LLM_MODEL", "").strip
      if model.empty?
        ui.say(ui.palette.paint("--llm-olc için LLM_MODEL ortam değişkeni gerekli (örn. bir OpenRouter model kimliği). " \
                                "Ölçüm yapılmayacak; ders notu referansı kullanılacak.", :yellow))
        return nil
      end
      LlmProbe.new(api_key: api_key, model: model)
    end

    def missing_key
      fail_with(<<~TEXT, 1)
        HATA: OPENROUTER_API_KEY ortam değişkeni tanımlı değil.
        Anahtarı https://openrouter.ai/keys adresinden al ve terminalde tanımla:
          export OPENROUTER_API_KEY=...        (bash/zsh)
          $env:OPENROUTER_API_KEY = "..."      (PowerShell)
        Anahtarı asla koda veya dosyaya yazma.
      TEXT
    end

    def fail_with(message, code)
      @error.puts(message)
      code
    end
  end
end
