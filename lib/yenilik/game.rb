# frozen_string_literal: true

require_relative "catalog"
require_relative "contradiction_matrix"
require_relative "decision"
require_relative "decision_client"
require_relative "scoring"
require_relative "step_record"
require_relative "report_card"
require_relative "ui"

module Yenilik
  # Akış yönetimi: Niyet -> Problem -> Çelişki -> TRIZ Çözüm -> Karne, çoklu tur, seviye/rozet.
  class Game
    RoundSummary = Data.define(:number, :intent, :records, :xp, :penalty, :won, :badges)

    INSTRUCTIONS = {
      problem: "Kullanıcının niyetinde iyileştirilmesi gereken ana yazılım mühendisliği problemi hangisi? " \
               "Listedekilerin hiçbiri uymuyorsa 'other', ortada iyileştirilecek bir yazılım problemi yoksa 'none' seç.",
      contradiction: "Kullanıcı bu problemi çözmeye çalışırken en çok hangi parametre bozulur veya negatif etkilenir " \
                     "(TRIZ teknik çelişkisi)? Uygun parametre yoksa 'other', çelişki yoksa 'none' seç.",
      solution: "Bu teknik çelişkiyi (iyileşen problem ile bozulan parametre) en iyi hangi TRIZ esinli çözüm giderir? " \
                "Hiçbiri uygun değilse 'other', önerilecek çözüm yoksa 'none' seç."
    }.freeze

    attr_reader :history

    def initialize(ui:, client:, min_confidence: Scoring.min_confidence, llm_probe: nil)
      @ui = ui
      @client = client
      @min_confidence = min_confidence
      @llm_probe = llm_probe
      @system1_name = client.short_name
      @report_card = ReportCard.new(palette: ui.palette, min_confidence: min_confidence, system1_name: @system1_name,
                                    provider_label: client.provider_name, requested_model: client.model)
      @history = []
      @earned_badges = []
    end

    def play
      @ui.banner(@system1_name, @client.provider_name)
      loop do
        @history << play_round(@history.size + 1)
        break unless @ui.yes?("Yeni tur?")
      end
      session_summary
      @history
    end

    def play_round(number)
      @ui.heading("TUR #{number}")
      intent = choose_intent

      problem = run_step("2", "Problem", :problem, Catalog::PROBLEMS, "Kullanıcının niyeti/problemi: #{intent}")
      problem_option = Catalog.find(:problems, problem.user_choice)
      state = "Kullanıcının niyeti/problemi: #{intent}\n" \
              "İyileştirilmek istenen problem: #{Catalog.criterion_text(problem_option)}"
      contradiction = run_step("3a", "Çelişki", :contradiction, Catalog::CONTRADICTIONS, state)

      contradiction_option = Catalog.find(:contradictions, contradiction.user_choice)
      state += "\nBu problemi çözerken bozulan parametre (çelişki): #{Catalog.criterion_text(contradiction_option)}"
      solutions = ContradictionMatrix.options(problem.user_choice, contradiction.user_choice)
      solution = run_step("3b", "Çözüm", :solution, solutions, state)

      records = [problem, contradiction, solution]
      llm_result = measure_llm(intent)
      @ui.say
      @ui.say(@report_card.render(records, llm_result: llm_result))
      finish_round(number, intent, records)
    end

    private

    def choose_intent
      @ui.heading("Adım 1 — Niyet")
      @ui.list(Catalog::SCENARIOS.map { [_1.fetch(:label), nil] } + [["Kendi niyetimi yazacağım", nil]])
      index = @ui.choose(Catalog::SCENARIOS.size + 1, "Senaryo")
      return @ui.ask_text("Niyetini/problemini yaz: ") if index == Catalog::SCENARIOS.size

      scenario = Catalog::SCENARIOS.fetch(index)
      @ui.say(@ui.palette.paint("Niyet: #{scenario.fetch(:intent)}", :gray))
      scenario.fetch(:intent)
    end

    def run_step(number, title, kind, options, state)
      @ui.heading("Adım #{number} — #{step_heading(kind)}")
      @ui.list(options.map { [display_label(_1), _1.fetch(:definition)] })
      # Gerçek paralellik: seçenekler ekrana basıldığı anda Jev isteği arka planda başlar.
      worker = start_decision(state, INSTRUCTIONS.fetch(kind), options)
      @ui.say(@ui.palette.paint("(#{@system1_name} şu anda arka planda karar veriyor; cevabını karnede göreceksin.)", :gray))
      user_choice = options.fetch(@ui.choose(options.size)).fetch(:key)
      decision = worker.value
      announce_latency(decision)

      score = Scoring.score_step(user_choice: user_choice, decision: decision, min_confidence: @min_confidence)
      record = StepRecord.new(number: number, title: title, kind: kind, options: options,
                              user_choice: user_choice, decision: decision, score: score)
      @ui.say(@report_card.warning_line(record)) if score.status == :fail_closed
      record
    end

    def start_decision(state, instructions, options)
      Thread.new do
        Thread.current.report_on_exception = false
        @client.decide(state: state, instructions: instructions, options: options)
      rescue StandardError => e
        raise if e.is_a?(HttpTransport::NetworkDisabledError)

        Decision.failure(:unreachable, "Model ulaşılamadı: beklenmeyen hata (#{e.class.name})")
      end
    end

    def announce_latency(decision)
      if decision.ok?
        @ui.say(@ui.palette.paint("⏱ #{@system1_name} #{decision.latency_ms.round} ms'de karar verdi.", :cyan))
      else
        @ui.say(@ui.palette.paint("✖ #{decision.error_message} — bu adım için karar yok, puanlanmayacak.", :red))
      end
    end

    def step_heading(kind)
      { problem: "İyileştirilecek problem",
        contradiction: "Bu problemi çözerken ne bozulur / negatif etkilenir?",
        solution: "TRIZ çözümü (çelişki matrisinden)" }.fetch(kind)
    end

    def display_label(option)
      triz = option.fetch(:triz, nil)
      triz ? "#{option.fetch(:label)} [TRIZ ##{triz.first} #{triz.last}]" : option.fetch(:label)
    end

    def measure_llm(intent)
      return nil unless @llm_probe

      @ui.say(@ui.palette.paint("--llm-olc: aynı soru gerçek bir LLM'e soruluyor (yalnızca süre ölçümü)...", :gray))
      @llm_probe.measure(state: "Kullanıcının niyeti/problemi: #{intent}",
                         instructions: INSTRUCTIONS.fetch(:problem), options: Catalog::PROBLEMS)
    end

    def finish_round(number, intent, records)
      steps = records.map { { kind: _1.kind, score: _1.score } }
      scores = steps.map { _1.fetch(:score) }
      badges = Scoring.badges(steps)
      summary = RoundSummary.new(number: number, intent: intent, records: records, xp: scores.sum(&:xp),
                                 penalty: scores.sum(&:penalty), won: Scoring.round_won?(scores), badges: badges)
      announce_round(summary)
      summary
    end

    def announce_round(summary)
      total_xp = (@history.map(&:xp) + [summary.xp]).sum
      @ui.say
      result = summary.won ? @ui.palette.paint("TUR KAZANILDI", :green, :bold) : @ui.palette.paint("Tur kazanılamadı", :yellow)
      @ui.say("Tur #{summary.number}: +#{summary.xp} XP, #{summary.penalty} ceza, net #{summary.xp - summary.penalty} → #{result}")
      summary.badges.each do |badge|
        info = Scoring::BADGES.fetch(badge)
        new_tag = @earned_badges.include?(badge) ? "" : " (YENİ)"
        @ui.say(@ui.palette.paint("🏅 Rozet: #{info.fetch(:name)}#{new_tag} — #{info.fetch(:description)}", :magenta))
      end
      @earned_badges |= summary.badges
      level_line(total_xp)
    end

    def level_line(total_xp)
      upcoming = Scoring.next_level(total_xp)
      progress = upcoming ? " (sonraki: #{upcoming.last}, #{upcoming.first - total_xp} XP kaldı)" : " (en üst seviye!)"
      @ui.say("Toplam XP: #{total_xp} → Seviye: #{@ui.palette.paint(Scoring.level(total_xp), :bold)}#{progress}")
    end

    def session_summary
      @ui.heading("Tur geçmişi")
      @history.each do |round|
        intent = round.intent.length > 50 ? "#{round.intent[0, 49]}…" : round.intent
        @ui.say(format("  Tur %d | %-50s | +%2d XP | %2d ceza | %s", round.number, intent, round.xp,
                       round.penalty, round.won ? "kazandı" : "kaybetti"))
      end
      total_xp = @history.sum(&:xp)
      @ui.say("Toplam: #{total_xp} XP, #{@history.sum(&:penalty)} ceza, seviye #{Scoring.level(total_xp)}")
      names = @earned_badges.map { Scoring::BADGES.fetch(_1).fetch(:name) }
      @ui.say("Rozetler: #{names.empty? ? 'henüz yok' : names.join(', ')}")
      @ui.say("Görüşmek üzere!")
    end
  end
end
