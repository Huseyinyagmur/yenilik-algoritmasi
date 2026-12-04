# frozen_string_literal: true

require_relative "test_helper"

class ScoringTest < Minitest::Test
  S = Yenilik::Scoring

  def score(user, probabilities, min_confidence: 0.5)
    S.score_step(user_choice: user, decision: TestSupport.decision(probabilities), min_confidence: min_confidence)
  end

  def test_first_choice_gets_zero_penalty_and_xp
    result = score(:caching, { caching: 0.8, parallelization: 0.15, other: 0.05 })
    assert_equal [:scored, 1, 0, 10], [result.status, result.rank, result.penalty, result.xp]
    assert_in_delta 0.8, result.user_probability
  end

  def test_second_choice_gets_two_penalty
    result = score(:parallelization, { caching: 0.8, parallelization: 0.15, other: 0.05 })
    assert_equal [2, 2, 5], [result.rank, result.penalty, result.xp]
  end

  def test_low_probability_choice_penalty_formula
    # 1 + ((1 - 0.2) * 4).round = 1 + 3 = 4
    result = score(:config_tuning, { caching: 0.55, parallelization: 0.25, config_tuning: 0.2 })
    assert_nil result.rank
    assert_equal 4, result.penalty
    assert_equal 0, result.xp

    # 1 + ((1 - 0.0) * 4).round = 5
    assert_equal 5, score(:none, { caching: 0.6, parallelization: 0.4, none: 0.0 }).penalty
  end

  def test_diverging_when_model_is_confident_adds_extra_penalty
    probabilities = { caching: 0.92, parallelization: 0.05, config_tuning: 0.03 }
    assert_equal 3, score(:parallelization, probabilities).penalty # 2 + 1
    assert_equal 6, score(:config_tuning, probabilities).penalty   # 1 + round(0.97*4)=5, +1
    assert_equal 0, score(:caching, probabilities).penalty
  end

  def test_fail_closed_when_model_picks_other_or_none
    %i[other none].each do |escape|
      result = score(:caching, { escape => 0.7, caching: 0.3 })
      assert_equal :fail_closed, result.status
      assert_equal :escape, result.reason
      assert_equal [0, 0], [result.penalty, result.xp]
      refute result.scored?
    end
  end

  def test_fail_closed_when_confidence_below_threshold
    result = score(:caching, { caching: 0.45, parallelization: 0.40, other: 0.15 })
    assert_equal [:fail_closed, :low_confidence, 0], [result.status, result.reason, result.penalty]

    raised = score(:caching, { caching: 0.65, parallelization: 0.35 }, min_confidence: 0.7)
    assert_equal :fail_closed, raised.status
  end

  def test_unreachable_model_is_not_scored_and_never_randomized
    failure = Yenilik::Decision.failure(:unreachable, "Model ulaşılamadı: zaman aşımı")
    result = S.score_step(user_choice: :caching, decision: failure)
    assert_equal [:no_decision, 0, 0, nil], [result.status, result.penalty, result.xp, result.user_probability]
  end

  def test_min_confidence_from_env_with_safe_fallback
    assert_in_delta 0.5, S.min_confidence({})
    assert_in_delta 0.7, S.min_confidence({ "MIN_CONFIDENCE" => "0.7" })
    assert_in_delta 0.5, S.min_confidence({ "MIN_CONFIDENCE" => "abc" })
    assert_in_delta 0.5, S.min_confidence({ "MIN_CONFIDENCE" => "1.5" })
  end

  def test_level_thresholds
    assert_equal "Çaylak", S.level(0)
    assert_equal "Çaylak", S.level(29)
    assert_equal "Kalfa", S.level(30)
    assert_equal "Usta", S.level(70)
    assert_equal "TRIZ Ustası", S.level(120)
    assert_equal "TRIZ Ustası", S.level(999)
    assert_equal [30, "Kalfa"], S.next_level(10)
    assert_nil S.next_level(500)
  end

  def step(kind, user, probabilities)
    { kind: kind, score: score(user, probabilities) }
  end

  def test_reflex_and_contradiction_hunter_badges
    steps = [step(:problem, :a, { a: 0.9, b: 0.1 }),
             step(:contradiction, :a, { a: 0.7, b: 0.3 }),
             step(:solution, :a, { a: 0.6, b: 0.4 })]
    assert_equal %i[reflex contradiction_hunter], S.badges(steps)
    assert S.round_won?(steps.map { _1.fetch(:score) })
  end

  def test_contrarian_badge_requires_low_probability_pick_and_round_win
    steps = [step(:problem, :a, { a: 0.9, b: 0.1 }),
             step(:contradiction, :b, { a: 0.7, b: 0.3 }),
             step(:solution, :c, { a: 0.6, b: 0.35, c: 0.05 })] # +10 +5 +0, ceza 0+2+5 -> net 8
    refute S.round_won?(steps.map { _1.fetch(:score) })
    refute_includes S.badges(steps), :contrarian

    winning = [step(:problem, :a, { a: 0.9, b: 0.1 }),
               step(:contradiction, :a, { a: 0.7, b: 0.3 }),
               step(:solution, :c, { a: 0.6, b: 0.35, c: 0.05 })] # +20, ceza 5 -> net 15
    assert_includes S.badges(winning), :contrarian
    refute_includes S.badges(winning), :reflex
  end

  def test_fail_closed_steps_block_reflex_badge
    steps = [step(:problem, :a, { a: 0.9, b: 0.1 }),
             step(:contradiction, :a, { other: 0.8, a: 0.2 }),
             step(:solution, :a, { a: 0.6, b: 0.4 })]
    assert_empty S.badges(steps)
  end
end
