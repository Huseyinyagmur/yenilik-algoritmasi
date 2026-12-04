# frozen_string_literal: true

require_relative "test_helper"

class ReportCardTest < Minitest::Test
  class FakeTty < StringIO
    def tty? = true
  end

  def record(user, decision, number: "3b", title: "Çözüm", kind: :solution)
    options = Yenilik::ContradictionMatrix.options(:slow_performance, :delivery_speed)
    score = Yenilik::Scoring.score_step(user_choice: user, decision: decision, min_confidence: 0.5)
    Yenilik::StepRecord.new(number: number, title: title, kind: kind, options: options,
                            user_choice: user, decision: decision, score: score)
  end

  def card(color: false)
    Yenilik::ReportCard.new(palette: Yenilik::Palette.new(enabled: color))
  end

  def example_record
    record(:parallelization, TestSupport.decision({ caching: 0.80, parallelization: 0.15, config_tuning: 0.05 }, latency_ms: 183.4))
  end

  def test_step_sentence_matches_required_format
    assert_equal "Adım 3b (Çözüm): Model %80 Önbellekleme dedi (2. güçlü: %15 Paralelleştirme). " \
                 "Sen Paralelleştirme dedin → 2 ceza puanı, +5 XP.",
                 card.step_sentence(example_record)
  end

  def test_table_contains_all_required_columns_and_values
    table = card.table([example_record])
    ["Adım", "Senin seçimin", "Modelin 1. seçimi (%)", "2. güçlü (%)", "Seçimine olasılık", "Puan/Ceza", "Jev (ms)"].each do |header|
      assert_includes table, header
    end
    assert_includes table, "Önbellekleme %80"
    assert_includes table, "Paralelleştirme %15"
    assert_includes table, "2 ceza +5XP"
    assert_includes table, "183"
  end

  def test_no_color_env_and_non_tty_disable_ansi_codes
    output = card(color: false).render([example_record])
    refute_includes output, "\e["

    refute_predicate Yenilik::Palette.for(FakeTty.new, { "NO_COLOR" => "1" }), :enabled?
    refute_predicate Yenilik::Palette.for(StringIO.new, {}), :enabled?
    assert_predicate Yenilik::Palette.for(FakeTty.new, {}), :enabled?
    assert_includes Yenilik::ReportCard.new(palette: Yenilik::Palette.for(FakeTty.new, {})).render([example_record]), "\e["
  end

  def test_fail_closed_step_is_marked_and_warned
    unsure = record(:caching, TestSupport.decision({ other: 0.7, caching: 0.3 }))
    output = card.render([unsure])
    assert_includes output, "FAIL-CLOSED"
    assert_includes output, "⚠ Karar modeli bu seçeneklerde doğru cevap olmadığını düşünüyor / emin değil — öneriyi körü körüne uygulama."
    assert_includes output, "model 'Diğer' seçti"

    low = record(:caching, TestSupport.decision({ caching: 0.42, parallelization: 0.38, other: 0.2 }))
    assert_includes card.render([low]), "en yüksek olasılık %42 < eşik %50"
  end

  def test_unreachable_step_shows_no_decision
    failed = record(:caching, Yenilik::Decision.failure(:unreachable, "Model ulaşılamadı: zaman aşımı (Net::ReadTimeout)", latency_ms: 15_000.0))
    output = card.render([failed])
    assert_includes output, "KARAR YOK"
    assert_includes output, "Model ulaşılamadı — karar yok"
    assert_includes output, "puanlanmadı"
    assert_includes output, "başarılı çağrı yok"
  end

  def test_latency_summary_and_system_box_use_reference
    fast = record(:caching, TestSupport.decision({ caching: 0.9, other: 0.1 }, latency_ms: 100.0))
    slow = record(:caching, TestSupport.decision({ caching: 0.9, other: 0.1 }, latency_ms: 300.0))
    output = card.render([fast, slow])
    assert_includes output, "ortalama 200 ms | min 100 ms | max 300 ms"
    assert_includes output, "Ders notu referansı: generative LLM 5–11 sn (REFERANS değer"
    assert_includes output, "~25–55 kat hızlı"
  end

  def test_system_box_with_real_llm_measurement
    llm = Yenilik::LlmProbe::Result.new(model: "kucuk/llm", latency_ms: 4000.0, error_message: nil)
    output = card.render([example_record], llm_result: llm)
    assert_includes output, "GERÇEK ölçüm (--llm-olc): kucuk/llm 4000 ms"
    assert_includes output, "Jev ~22 kat hızlı"
  end

  def test_reference_line_wording_depends_on_real_llm_measurement
    ok_llm = Yenilik::LlmProbe::Result.new(model: "kucuk/llm", latency_ms: 4000.0, error_message: nil)
    with_llm = card.render([example_record], llm_result: ok_llm)
    refute_includes with_llm, "bu çalıştırmada ölçülmedi"
    assert_includes with_llm, "Ders notu referansı: generative LLM 5–11 sn (REFERANS değer, ders notundan)."
    assert_includes with_llm, "GERÇEK ölçüm (--llm-olc): kucuk/llm 4000 ms"

    assert_includes card.render([example_record]), "(REFERANS değer, bu çalıştırmada ölçülmedi)."

    failed_llm = Yenilik::LlmProbe::Result.new(model: "kucuk/llm", latency_ms: nil, error_message: "LLM ölçümü başarısız (HTTP 429)")
    assert_includes card.render([example_record], llm_result: failed_llm), "(REFERANS değer, bu çalıştırmada ölçülmedi)."
  end

  def test_llm_result_is_shown_even_when_jev_failed
    failed = record(:caching, Yenilik::Decision.failure(:unreachable, "Model ulaşılamadı: (401)", latency_ms: 400.0))
    ok = Yenilik::LlmProbe::Result.new(model: "kucuk/llm", latency_ms: 4000.0, error_message: nil)
    output = card.render([failed], llm_result: ok)
    assert_includes output, "Jev ölçümü yok"
    assert_includes output, "GERÇEK ölçüm (--llm-olc): kucuk/llm 4000 ms"
    refute_includes output, "kat hızlı"

    bad = Yenilik::LlmProbe::Result.new(model: "firma/yok", latency_ms: nil, error_message: "LLM ölçümü başarısız (HTTP 401)")
    assert_includes card.render([failed], llm_result: bad), "GERÇEK LLM ölçümü (firma/yok) başarısız: LLM ölçümü başarısız (HTTP 401)"
  end

  def test_divergence_note_for_earlier_steps
    problem = record(:slow_performance, TestSupport.decision({ scalability: 0.7, slow_performance: 0.3 }),
                     number: "2", title: "Problem", kind: :problem)
    problem = problem.with(options: Yenilik::Catalog::PROBLEMS)
    assert_includes card.render([problem]), "Adım 2'de model 'Yük altında ölçeklenememe' seçti"
  end
end
