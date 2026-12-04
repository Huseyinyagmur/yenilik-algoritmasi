# frozen_string_literal: true

require_relative "scoring"

module Yenilik
  # ANSI renkleri elle üretilir. NO_COLOR tanımlıysa veya çıkış TTY değilse renk yok.
  class Palette
    CODES = { bold: 1, red: 31, green: 32, yellow: 33, blue: 34, magenta: 35, cyan: 36, gray: 90 }.freeze

    def self.for(io, env = ENV)
      new(enabled: io.respond_to?(:tty?) && io.tty? && env.fetch("NO_COLOR", "").empty?)
    end

    def initialize(enabled:)
      @enabled = enabled
    end

    def enabled?
      @enabled
    end

    def paint(text, *styles)
      return text unless @enabled

      "\e[#{styles.map { CODES.fetch(_1) }.join(';')}m#{text}\e[0m"
    end
  end

  class ReportCard
    LLM_REFERENCE_MS = (5_000..11_000) # Ders notu referansı: generative LLM 5–11 sn
    LABEL_WIDTH = 16
    WARNING = "⚠ Karar modeli bu seçeneklerde doğru cevap olmadığını düşünüyor / emin değil — " \
              "öneriyi körü körüne uygulama."
    HEADERS = ["Adım", "Senin seçimin", "Modelin 1. seçimi (%)", "2. güçlü (%)",
               "Seçimine olasılık", "Puan/Ceza", "Jev (ms)"].freeze

    def initialize(palette:, min_confidence: Scoring::DEFAULT_MIN_CONFIDENCE)
      @palette = palette
      @min_confidence = min_confidence
    end

    def self.percent(probability)
      "%#{(probability * 100).round}"
    end

    # "Adım 3b (Çözüm): Model %80 Önbellekleme dedi (2. güçlü: %15 Paralelleştirme). Sen Paralelleştirme dedin → 2 ceza puanı."
    def step_sentence(record)
      head = "Adım #{record.number} (#{record.title}):"
      user = "Sen #{record.label(record.user_choice)} dedin"
      decision = record.decision
      return "#{head} Model ulaşılamadı — karar yok (#{decision.error_message}). #{user} → puanlanmadı." unless decision.ok?

      (first_key, first_p), (second_key, second_p) = decision.top(2)
      model = "Model #{self.class.percent(first_p)} #{record.label(first_key)} dedi"
      model += " (2. güçlü: #{self.class.percent(second_p)} #{record.label(second_key)})" if second_key
      "#{head} #{model}. #{user} → #{outcome_text(record.score)}."
    end

    def fail_closed_detail(record)
      decision = record.decision
      if Catalog.escape?(decision.choice)
        "model '#{record.label(decision.choice)}' seçti"
      else
        "en yüksek olasılık #{self.class.percent(decision.max_probability)} < eşik #{self.class.percent(@min_confidence)}"
      end
    end

    def warning_line(record)
      @palette.paint("#{WARNING} [fail-closed: #{fail_closed_detail(record)}]", :yellow, :bold)
    end

    def render(records, llm_result: nil)
      lines = [@palette.paint("=== KARNE ===", :bold, :cyan), table(records),
               @palette.paint("Seçimine olasılık = senin seçimine modelin verdiği olasılık. " \
                              "Fail-closed ve karar yok adımları puanlanmaz.", :gray), ""]
      records.each do |record|
        lines << "  #{step_sentence(record)}"
        lines << "    #{warning_line(record)}" if record.score.status == :fail_closed
        if record.score.status == :no_decision
          lines << "    #{@palette.paint('✖ Model ulaşılamadı — karar yok. Rastgele seçim yapılmadı; adım puanlanmadı.', :red)}"
        end
      end
      lines.concat(divergence_notes(records))
      lines << "" << latency_summary(records) << system_box(records, llm_result)
      lines.join("\n")
    end

    def table(records)
      rows = records.map { row_cells(_1) }
      widths = HEADERS.each_index.map { |i| ([HEADERS[i]] + rows.map { _1[i].first }).map(&:length).max }
      border = "+#{widths.map { '-' * (_1 + 2) }.join('+')}+"
      header = "| #{HEADERS.each_with_index.map { |h, i| @palette.paint(h.ljust(widths[i]), :bold) }.join(' | ')} |"
      body = rows.map do |cells|
        "| #{cells.each_with_index.map { |(text, styles), i| @palette.paint(text.ljust(widths[i]), *styles) }.join(' | ')} |"
      end
      [border, header, border, *body, border].join("\n")
    end

    def latency_summary(records)
      values = latencies(records)
      return @palette.paint("Jev süreleri: başarılı çağrı yok, ölçüm yapılamadı.", :red) if values.empty?

      avg = values.sum / values.size
      models = records.map(&:decision).select(&:ok?).filter_map(&:model).uniq
      "Jev süreleri (#{values.size} başarılı çağrı): ortalama #{fmt_ms(avg)} ms | " \
        "min #{fmt_ms(values.min)} ms | max #{fmt_ms(values.max)} ms" +
        (models.empty? ? "" : "\nYanıt veren model sürümü: #{models.join(', ')}")
    end

    def system_box(records, llm_result)
      values = latencies(records)
      content = ["System 1 (Jev) vs System 2 (generative LLM)"]
      if values.empty?
        content << "Jev ölçümü yok; karşılaştırma yapılamadı."
        content.concat(llm_lines(llm_result, nil)) if llm_result
      else
        avg = values.sum / values.size
        content << "Jev bu turda ortalama #{fmt_ms(avg)} ms."
        content << "Ders notu referansı: generative LLM #{LLM_REFERENCE_MS.min / 1000}–#{LLM_REFERENCE_MS.max / 1000} sn " \
                   "(REFERANS değer, bu çalıştırmada ölçülmedi)."
        content << "→ Jev referans LLM'den ~#{ratio(LLM_REFERENCE_MS.min, avg)}–#{ratio(LLM_REFERENCE_MS.max, avg)} kat hızlı."
        content.concat(llm_lines(llm_result, avg)) if llm_result
      end
      width = content.map(&:length).max
      ["+#{'-' * (width + 2)}+", *content.map { "| #{_1.ljust(width)} |" }, "+#{'-' * (width + 2)}+"]
        .map { @palette.paint(_1, :blue) }.join("\n")
    end

    private

    def llm_lines(result, jev_avg)
      return ["GERÇEK LLM ölçümü (#{result.model}) başarısız: #{result.error_message}"] unless result.ok?

      measured = "GERÇEK ölçüm (--llm-olc): #{result.model} #{fmt_ms(result.latency_ms)} ms"
      return [measured] unless jev_avg

      [measured, "→ Bu ölçüme göre Jev ~#{ratio(result.latency_ms, jev_avg)} kat hızlı."]
    end

    def row_cells(record)
      decision = record.decision
      score = record.score
      user = [truncate(record.label(record.user_choice)), []]
      ms = [decision.latency_ms ? fmt_ms(decision.latency_ms) : "—", [:cyan]]
      return [[record.number, []], user, ["KARAR YOK", [:red]], ["—", []], ["—", []], ["puanlanmadı", [:red]], ms] unless decision.ok?

      (k1, p1), (k2, p2) = decision.top(2)
      first = ["#{truncate(record.label(k1))} #{self.class.percent(p1)}", []]
      second = k2 ? ["#{truncate(record.label(k2))} #{self.class.percent(p2)}", []] : ["—", []]
      user_p = [self.class.percent(score.user_probability), []]
      [[record.number, []], user, first, second, user_p, score_cell(score), ms]
    end

    def score_cell(score)
      case score.status
      when :fail_closed then ["FAIL-CLOSED", %i[yellow bold]]
      when :scored
        text = "#{score.penalty} ceza" + (score.xp.positive? ? " +#{score.xp}XP" : "")
        [text, [score.penalty.zero? ? :green : :red]]
      else ["puanlanmadı", [:red]]
      end
    end

    def outcome_text(score)
      case score.status
      when :fail_closed then "FAIL-CLOSED: bu adım puanlanmadı (ceza yok)"
      else
        text = "#{score.penalty} ceza puanı"
        score.xp.positive? ? "#{text}, +#{score.xp} XP" : text
      end
    end

    def divergence_notes(records)
      records.select { _1.kind != :solution && _1.model_diverged? }.map do |record|
        @palette.paint("  Not: Adım #{record.number}'de model '#{record.label(record.decision.choice)}' seçti, " \
                       "sen '#{record.label(record.user_choice)}' seçtin; sonraki adımlar SENİN seçimin üzerinden soruldu.",
                       :magenta)
      end
    end

    def latencies(records)
      records.map(&:decision).select(&:ok?).filter_map(&:latency_ms)
    end

    def truncate(text)
      text.length > LABEL_WIDTH ? "#{text[0, LABEL_WIDTH - 1]}…" : text
    end

    def fmt_ms(value)
      value.round.to_s
    end

    def ratio(slow_ms, fast_ms)
      return "?" unless fast_ms.positive?

      (slow_ms / fast_ms).round
    end
  end
end
