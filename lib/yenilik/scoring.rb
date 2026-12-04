# frozen_string_literal: true

require_relative "catalog"

module Yenilik
  # Saf puanlama fonksiyonları: ağ yok, durum yok, rastgelelik yok.
  module Scoring
    FIRST_CHOICE_XP = 10
    SECOND_CHOICE_XP = 5
    FIRST_CHOICE_PENALTY = 0
    SECOND_CHOICE_PENALTY = 2
    OTHER_BASE_PENALTY = 1          # ceza = 1 + ((1 - p_kullanıcı) * 4).round
    OTHER_PROBABILITY_SCALE = 4
    CONFIDENT_THRESHOLD = 0.9       # p_max >= 0.9 iken modelden ayrışmak...
    CONFIDENT_DIVERGENCE_EXTRA = 1  # ...ek +1 ceza
    DEFAULT_MIN_CONFIDENCE = 0.5    # altında fail-closed (ENV: MIN_CONFIDENCE)
    ROUND_WIN_MIN_NET = 10          # tur kazanma: XP - ceza >= 10
    CONTRARIAN_PROBABILITY = 0.10   # "Ters Köşe" için modelin verdiği olasılık sınırı

    LEVELS = [
      [0, "Çaylak"],
      [30, "Kalfa"],
      [70, "Usta"],
      [120, "TRIZ Ustası"]
    ].freeze

    BADGES = {
      reflex: { name: "Refleks Ustası", description: "Tüm adımlarda modelin 1. seçimiyle uyum" },
      contrarian: { name: "Ters Köşe", description: "Modelin %10'un altında olasılık verdiği seçeneği seçip turu kazanmak" },
      contradiction_hunter: { name: "Çelişki Avcısı", description: "Çelişki adımında modelin 1. seçimini yakalamak" }
    }.freeze

    # status: :scored | :fail_closed | :no_decision
    # rank:   1 | 2 | nil (diğer veya puanlanmadı)
    StepScore = Data.define(:status, :rank, :penalty, :xp, :user_probability, :reason) do
      def scored?
        status == :scored
      end
    end

    module_function

    def min_confidence(env = ENV)
      value = Float(env.fetch("MIN_CONFIDENCE", DEFAULT_MIN_CONFIDENCE), exception: false)
      value&.between?(0, 1) ? value : DEFAULT_MIN_CONFIDENCE
    end

    # Modelin kararı fail-closed mı? (other/none seçti veya en yüksek olasılık eşik altında)
    def fail_closed_reason(decision, min_confidence)
      return :escape if Catalog.escape?(decision.choice)
      return :low_confidence if decision.max_probability < min_confidence

      nil
    end

    def score_step(user_choice:, decision:, min_confidence: DEFAULT_MIN_CONFIDENCE)
      unless decision.ok?
        return StepScore.new(status: :no_decision, rank: nil, penalty: 0, xp: 0,
                             user_probability: nil, reason: decision.status)
      end

      user_p = decision.probability_for(user_choice)
      reason = fail_closed_reason(decision, min_confidence)
      if reason
        return StepScore.new(status: :fail_closed, rank: nil, penalty: 0, xp: 0,
                             user_probability: user_p, reason: reason)
      end

      rank = decision.top(2).index { |key, _p| key == user_choice }&.succ
      penalty = base_penalty(rank, user_p)
      penalty += CONFIDENT_DIVERGENCE_EXTRA if rank != 1 && decision.max_probability >= CONFIDENT_THRESHOLD
      xp = { 1 => FIRST_CHOICE_XP, 2 => SECOND_CHOICE_XP }.fetch(rank, 0)
      StepScore.new(status: :scored, rank: rank, penalty: penalty, xp: xp, user_probability: user_p, reason: nil)
    end

    def base_penalty(rank, user_probability)
      case rank
      when 1 then FIRST_CHOICE_PENALTY
      when 2 then SECOND_CHOICE_PENALTY
      else OTHER_BASE_PENALTY + ((1.0 - user_probability) * OTHER_PROBABILITY_SCALE).round
      end
    end

    def net(scores)
      scores.sum(&:xp) - scores.sum(&:penalty)
    end

    def round_won?(scores)
      scores.any?(&:scored?) && net(scores) >= ROUND_WIN_MIN_NET
    end

    # steps: [{ kind: :problem|:contradiction|:solution, score: StepScore }, ...]
    def badges(steps)
      scores = steps.map { _1.fetch(:score) }
      earned = []
      earned << :reflex if scores.all? { _1.scored? && _1.rank == 1 } && !scores.empty?
      if round_won?(scores) && scores.any? { _1.scored? && _1.user_probability < CONTRARIAN_PROBABILITY }
        earned << :contrarian
      end
      contradiction = steps.find { _1.fetch(:kind) == :contradiction }&.fetch(:score)
      earned << :contradiction_hunter if contradiction&.scored? && contradiction.rank == 1
      earned
    end

    def level(total_xp)
      LEVELS.select { |threshold, _name| total_xp >= threshold }.max_by(&:first).last
    end

    def next_level(total_xp)
      LEVELS.find { |threshold, _name| threshold > total_xp }
    end
  end
end
