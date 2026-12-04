# frozen_string_literal: true

require_relative "test_helper"

class DecisionClientTest < Minitest::Test
  OPTIONS = Yenilik::ContradictionMatrix.options(:slow_performance, :cost)

  def client(*responses, clock: TestSupport.clock(10.0, 10.183))
    @transport = TestSupport::FakeTransport.new(*responses)
    Yenilik::OpenRouterDecisionClient.new(api_key: "test-anahtar", model: "typesafe/jev-1.14",
                                transport: @transport, clock: clock)
  end

  def decide(client)
    client.decide(state: "Uygulamam çok yavaş", instructions: "Hangi çözüm?", options: OPTIONS)
  end

  def ok_response(choice: "caching", probabilities: { "caching" => 0.8, "config_tuning" => 0.15, "other" => 0.05 })
    TestSupport::Response.new(code: 200, body: TestSupport.jev_body(choice: choice, probabilities: probabilities))
  end

  def test_parses_documented_response_schema_into_symbol_keyed_decision
    decision = decide(client(ok_response))
    assert_predicate decision, :ok?
    assert_equal :caching, decision.choice
    assert_in_delta 0.8, decision.probabilities.fetch(:caching)
    assert_in_delta 0.0, decision.probabilities.fetch(:none) # eksik seçenek 0.0, nil değil
    assert_equal OPTIONS.map { _1.fetch(:key) }.sort, decision.probabilities.keys.sort
    assert_equal [[:caching, 0.8], [:config_tuning, 0.15]], decision.top(2)
    assert_equal "typesafe/jev-1.14-20261001", decision.model
    assert_predicate decision.probabilities, :frozen?

    step = Yenilik::StepRecord.new(number: "3b", title: "Çözüm", kind: :solution, options: OPTIONS, user_choice: :caching,
                                   decision: decision, score: Yenilik::Scoring.score_step(user_choice: :caching, decision: decision))
    assert_includes Yenilik::ReportCard.new(palette: Yenilik::Palette.new(enabled: false)).latency_summary([step]),
                    "Yanıt veren model sürümü: typesafe/jev-1.14-20261001"
  end

  def test_measures_latency_in_milliseconds_with_monotonic_clock
    assert_in_delta 183.0, decide(client(ok_response)).latency_ms, 0.01
  end

  def test_sends_documented_request_shape
    decide(client(ok_response))
    call = @transport.calls.fetch(0)
    assert_equal "https://openrouter.ai/api/alpha/decisions", call.fetch(:uri).to_s
    assert_equal "Bearer test-anahtar", call.fetch(:headers).fetch("Authorization")
    assert_equal "application/json", call.fetch(:headers).fetch("Content-Type")
    body = call.fetch(:body)
    assert_equal "typesafe/jev-1.14", body.fetch("model")
    assert_equal "Uygulamam çok yavaş", body.fetch("state")
    question = body.dig("questions", "adim")
    assert_equal "choice", question.fetch("type")
    assert_equal "Hangi çözüm?", question.fetch("instructions")
    assert_equal OPTIONS.map { _1.fetch(:key).to_s }, question.fetch("criteria").keys
    assert_equal %w[other none], question.fetch("criteria").keys.last(2)
    assert_match(/TRIZ #10 Ön eylem/, question.dig("criteria", "caching"))
  end

  def test_default_model_and_env_override
    assert_equal "typesafe/jev-1.14", Yenilik::OpenRouterDecisionClient::DEFAULT_MODEL
    assert_equal "typesafe/jev-1.14", Yenilik::OpenRouterDecisionClient.new(api_key: "x", transport: Object.new).model
    assert_equal "OPENROUTER_API_KEY", Yenilik::OpenRouterDecisionClient::KEY_ENV
    assert_equal "anahtar", Yenilik::OpenRouterDecisionClient.api_key({ "OPENROUTER_API_KEY" => "anahtar" })
    assert_equal "", Yenilik::OpenRouterDecisionClient.api_key({})
  end

  def assert_safe_failure(decision, status, pattern)
    assert_equal status, decision.status
    refute_predicate decision, :ok?
    assert_nil decision.choice
    assert_empty decision.probabilities
    assert_equal [], decision.top(2)
    assert_in_delta 0.0, decision.max_probability
    assert_match pattern, decision.error_message
  end

  def test_http_error_codes_become_unreachable_without_raising
    {
      401 => /API anahtarı geçersiz/, 429 => /kota limiti/, 500 => /sunucu hatası/, 418 => /Beklenmeyen HTTP durumu \(418\)/
    }.each do |code, pattern|
      body = JSON.generate({ "error" => { "code" => code, "message" => "upstream says no" } })
      decision = decide(client(TestSupport::Response.new(code: code, body: body)))
      assert_safe_failure decision, :unreachable, pattern
      assert_match(/upstream says no/, decision.error_message)
      assert decision.latency_ms
    end
  end

  def test_timeouts_and_network_errors_become_unreachable
    [Net::ReadTimeout.new, Net::OpenTimeout.new("bağlantı"), SocketError.new("dns"), Errno::ECONNREFUSED.new].each do |error|
      assert_safe_failure decide(client(error)), :unreachable, /Model ulaşılamadı/
    end
    assert_match(/zaman aşımı/, decide(client(Net::ReadTimeout.new)).error_message)
  end

  def test_malformed_json_is_invalid
    assert_safe_failure decide(client(TestSupport::Response.new(code: 200, body: "{bozuk"))), :invalid, /geçerli JSON değil/
    assert_safe_failure decide(client(TestSupport::Response.new(code: 200, body: "[]"))), :invalid, /answers/
  end

  def test_missing_or_wrong_fields_are_invalid_and_never_leak_nil
    no_answers = JSON.generate({ "model" => "m", "usage" => {} })
    assert_safe_failure decide(client(TestSupport::Response.new(code: 200, body: no_answers))), :invalid, /answers.adim/

    no_probs = JSON.generate({ "answers" => { "adim" => { "type" => "choice", "choice" => "caching" } } })
    assert_safe_failure decide(client(TestSupport::Response.new(code: 200, body: no_probs))), :invalid, /probabilities/

    unknown_choice = ok_response(choice: "teleport", probabilities: { "caching" => 1.0 })
    assert_safe_failure decide(client(unknown_choice)), :invalid, /bilinen seçenek/

    unknown_prob_key = ok_response(probabilities: { "caching" => 0.5, "teleport" => 0.5 })
    assert_safe_failure decide(client(unknown_prob_key)), :invalid, /probabilities/

    bad_sum = ok_response(probabilities: { "caching" => 0.5, "other" => 0.1 })
    assert_safe_failure decide(client(bad_sum)), :invalid, /probabilities/

    wrong_type = JSON.generate({ "answers" => { "adim" => { "type" => "score", "score" => 1.2 } } })
    assert_safe_failure decide(client(TestSupport::Response.new(code: 200, body: wrong_type))), :invalid, /choice/

    answers_array = JSON.generate({ "answers" => [] })
    assert_safe_failure decide(client(TestSupport::Response.new(code: 200, body: answers_array))), :invalid, /answers/
  end

  def test_refusal_is_reported_as_no_decision
    refusal = JSON.generate({ "answers" => { "adim" => { "type" => "refusal" } } })
    assert_safe_failure decide(client(TestSupport::Response.new(code: 200, body: refusal))), :refusal, /reddetti/
  end

  def test_real_transport_is_blocked_in_tests
    transport = Yenilik::HttpTransport.new
    assert_raises(Yenilik::HttpTransport::NetworkDisabledError) do
      transport.post(Yenilik::OpenRouterDecisionClient::ENDPOINT, {}, "{}")
    end
  end

  def test_llm_probe_measures_latency_only
    body = JSON.generate({ "choices" => [{ "message" => { "content" => "slow_performance" } }] })
    transport = TestSupport::FakeTransport.new(TestSupport::Response.new(code: 200, body: body))
    probe = Yenilik::OpenRouterLlmProbe.new(api_key: "k", model: "kucuk/llm", transport: transport,
                                  clock: TestSupport.clock(1.0, 4.5))
    result = probe.measure(state: "s", instructions: "i", options: Yenilik::Catalog::PROBLEMS)
    assert_predicate result, :ok?
    assert_in_delta 3500.0, result.latency_ms
    assert_equal "https://openrouter.ai/api/v1/chat/completions", transport.calls.fetch(0).fetch(:uri).to_s

    failing = Yenilik::OpenRouterLlmProbe.new(api_key: "k", model: "m", transport: TestSupport::FakeTransport.new(Net::ReadTimeout.new))
    refute_predicate failing.measure(state: "s", instructions: "i", options: []), :ok?
  end
end
