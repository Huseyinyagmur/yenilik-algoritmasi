# frozen_string_literal: true

require_relative "test_helper"

class GameTest < Minitest::Test
  def ui(input)
    @output = StringIO.new
    Yenilik::UI.new(input: StringIO.new(input), output: @output, palette: Yenilik::Palette.new(enabled: false))
  end

  def test_full_round_runs_steps_in_parallel_threads_and_renders_report
    client = TestSupport::ScriptedClient.new(
      TestSupport.decision({ slow_performance: 0.9, scalability: 0.1 }, latency_ms: 120.0),
      TestSupport.decision({ cost: 0.6, complexity: 0.4 }, latency_ms: 140.0),
      TestSupport.decision({ caching: 0.8, config_tuning: 0.2 }, latency_ms: 160.0)
    )
    # Senaryo 2, geçersiz giriş "x" ve "9" sonra 2 (Yavaş yanıt), 3 (Maliyet), 1 (Önbellekleme), yeni tur: h
    game = Yenilik::Game.new(ui: ui("2\nx\n9\n2\n3\n1\nh\n"), client: client, min_confidence: 0.5)
    history = game.play
    out = @output.string

    assert_equal 1, history.size
    assert_equal %i[slow_performance cost caching], history.first.records.map(&:user_choice)
    assert(client.requests.none? { _1.fetch(:main_thread) }, "Jev isteği arka plan thread'inde yapılmalı")
    assert_includes client.requests[1].fetch(:state), "Yavaş yanıt süresi"
    assert_includes client.requests[2].fetch(:state), "Maliyet"
    assert_equal %i[other none], client.requests[2].fetch(:options).last(2)
    assert_includes out, "Geçersiz seçim"
    assert_includes out, "=== KARNE ==="
    assert_includes out, "Refleks Ustası"
    assert_includes out, "+30 XP"
    assert_includes out, "Seviye: Kalfa"
    assert_includes out, "Test Decision süreleri (3 başarılı çağrı): ortalama 140 ms"
    assert_includes out, "Karar sağlayıcısı: Sahte Sağlayıcı | istenen model: test-model-1"
    assert_includes out, "Test Decision (ms)"
    refute_includes out, "\e["
  end

  def test_unreachable_and_fail_closed_steps_are_marked_and_not_scored
    client = TestSupport::ScriptedClient.new(
      Yenilik::Decision.failure(:unreachable, "Model ulaşılamadı: zaman aşımı (Net::ReadTimeout)"),
      TestSupport.decision({ none: 0.8, cost: 0.2 }),
      TestSupport.decision({ caching: 0.4, config_tuning: 0.35, other: 0.25 })
    )
    game = Yenilik::Game.new(ui: ui("1\n1\n1\n1\nh\n"), client: client, min_confidence: 0.5)
    round = game.play.first
    out = @output.string

    assert_equal %i[no_decision fail_closed fail_closed], round.records.map { _1.score.status }
    assert_equal [0, 0], [round.xp, round.penalty]
    refute round.won
    assert_includes out, "KARAR YOK"
    assert_equal 2 * 2, out.scan("⚠ Karar modeli bu seçeneklerde doğru cevap olmadığını düşünüyor").size # adımda + karnede
  end

  def test_multiple_rounds_keep_history_and_custom_intent
    decisions = Array.new(6) { TestSupport.decision({ review_bottleneck: 0.6, code_quality: 0.0, automated_review: 0.0, other: 0.4 }) }
    client = TestSupport::ScriptedClient.new(*decisions)
    input = "1\n1\n1\n1\ne\n4\nkısa\nBir niyet metni yazıyorum\n1\n1\n1\nh\n"
    history = Yenilik::Game.new(ui: ui(input), client: client).play
    assert_equal [1, 2], history.map(&:number)
    assert_equal "Bir niyet metni yazıyorum", history.last.intent
    assert_includes @output.string, "Tur geçmişi"
    assert_includes @output.string, "Lütfen 5-"
  end
end

class CliTest < Minitest::Test
  def run_cli(argv, env: {}, input: "")
    out = StringIO.new
    err = StringIO.new
    code = Yenilik::CLI.start(argv, env: env, input: StringIO.new(input), output: out, error: err)
    [code, out.string, err.string]
  end

  def test_missing_key_exits_with_turkish_message_without_stack_trace
    code, _out, err = run_cli([])
    assert_equal 1, code
    assert_includes err, "GEMINI_API_KEY ortam değişkeni tanımlı değil (sağlayıcı: Google Gemini Decisions API)"
    assert_includes err, "aistudio.google.com/apikey"
    refute_match(/\.rb:\d+/, err)

    code, _out, err = run_cli([], env: { "DECISION_PROVIDER" => "openrouter", "GEMINI_API_KEY" => "g" })
    assert_equal 1, code
    assert_includes err, "OPENROUTER_API_KEY ortam değişkeni tanımlı değil"
  end

  def test_key_format_is_not_validated_only_emptiness
    ["AQ.yeni", "AIza-eski", "x"].each do |key|
      code, _out, err = run_cli([], env: { "GEMINI_API_KEY" => key })
      assert_equal 0, code, err # girdi yok -> oyun başlar ve temiz çıkar
    end
    assert_equal 1, run_cli([], env: { "GEMINI_API_KEY" => "   " }).first
  end

  def test_unknown_provider_is_rejected
    code, _out, err = run_cli([], env: { "DECISION_PROVIDER" => "bilinmeyen", "GEMINI_API_KEY" => "g" })
    assert_equal 2, code
    assert_includes err, "Geçerli değerler: gemini, openrouter"
  end

  def test_banner_names_selected_provider
    _code, out, = run_cli([], env: { "GEMINI_API_KEY" => "g" })
    assert_includes out, "Gemini Decision (System 1 karar modeli, Google Gemini Decisions API)"
    _code, out, = run_cli([], env: { "DECISION_PROVIDER" => "openrouter", "OPENROUTER_API_KEY" => "o" })
    assert_includes out, "Jev (System 1 karar modeli, OpenRouter Decisions API (TypeSafe Jev))"
  end

  def test_unknown_flag_and_help
    assert_equal 2, run_cli(["--bilinmeyen"]).first
    code, out, = run_cli(["--yardim"])
    assert_equal 0, code
    assert_includes out, "--llm-olc"
  end

  def test_ctrl_c_exits_cleanly
    interrupting = Object.new
    def interrupting.gets = raise(Interrupt)
    out = StringIO.new
    code = Yenilik::CLI.start([], env: { "GEMINI_API_KEY" => "k" }, input: interrupting, output: out, error: StringIO.new)
    assert_equal 130, code
    assert_includes out.string, "Ctrl+C algılandı"
  end

  def test_eof_exits_cleanly
    code, out, = run_cli([], env: { "GEMINI_API_KEY" => "k" }, input: "")
    assert_equal 0, code
    assert_includes out, "Girdi sona erdi"
  end
end
