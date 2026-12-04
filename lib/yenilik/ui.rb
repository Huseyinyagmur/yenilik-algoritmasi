# frozen_string_literal: true

require_relative "report_card"

module Yenilik
  # Terminal girdi/çıktı. Girdi doğrulanır, geçersiz seçimde tekrar sorulur.
  # Girdi akışı biterse (EOF) Quit fırlatılır; Ctrl+C (Interrupt) CLI'da temizce ele alınır.
  class UI
    class Quit < StandardError; end

    MAX_INTENT_LENGTH = 600

    BANNER = <<~ART
      +====================================================+
      |   Y E N I L I K   A L G O R I T M A S I            |
      |   TRIZ celiskileri  x  System 1 karar modeli       |
      +====================================================+
    ART

    attr_reader :palette

    def initialize(input: $stdin, output: $stdout, palette: Palette.for(output))
      @input = input
      @output = output
      @palette = palette
    end

    def say(text = "")
      @output.puts(text)
      @output.flush
    end

    def banner(system1_name, provider_name)
      say(@palette.paint(BANNER, :cyan, :bold))
      say("Yenilik Algoritması: TRIZ çelişkileriyle problem çözme oyunu.")
      say("Her adımda sen seçerken #{system1_name} (System 1 karar modeli, #{provider_name}) aynı soruyu paralelde yanıtlar;")
      say("karnede kararların karşılaştırılır ve modelin olasılıklarına göre puanlanırsın.")
      say
    end

    def heading(text)
      say
      say(@palette.paint("── #{text} ──", :bold, :cyan))
    end

    # items: [[etiket, açıklama-or-nil], ...] — 1'den numaralanır.
    def list(items)
      items.each.with_index(1) do |(label, detail), index|
        line = "  #{index.to_s.rjust(2)}) #{@palette.paint(label, :bold)}"
        line += @palette.paint(" — #{detail}", :gray) if detail
        say(line)
      end
    end

    def choose(count, prompt = "Seçimin")
      loop do
        answer = ask("#{prompt} (1-#{count}): ")
        number = Integer(answer, 10, exception: false)
        return number - 1 if number&.between?(1, count)

        say(@palette.paint("Geçersiz seçim: 1 ile #{count} arasında bir sayı gir.", :red))
      end
    end

    def ask_text(prompt)
      loop do
        answer = ask(prompt)
        return answer if answer.length.between?(5, MAX_INTENT_LENGTH)

        say(@palette.paint("Lütfen 5-#{MAX_INTENT_LENGTH} karakter arası bir niyet/problem yaz.", :red))
      end
    end

    def yes?(prompt)
      loop do
        answer = ask("#{prompt} (e/h): ").downcase
        return true if %w[e evet y].include?(answer)
        return false if %w[h hayır hayir n].include?(answer)

        say(@palette.paint("Lütfen 'e' veya 'h' yaz.", :red))
      end
    end

    private

    def ask(prompt)
      @output.print(prompt)
      @output.flush
      line = @input.gets
      raise Quit, "Girdi sona erdi" if line.nil?

      line.encode("UTF-8", invalid: :replace, undef: :replace).strip
    end
  end
end
