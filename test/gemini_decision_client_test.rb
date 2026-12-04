# frozen_string_literal: true

require_relative "test_helper"

class GeminiDecisionClientTest < Minitest::Test
  G = Yenilik::GeminiDecisionClient
  OPTIONS = Yenilik::ContradictionMatrix.options(:tight_coupling, :delivery_speed)

  def client(*responses, clock: TestSupport.clock(5.0, 5.0874))
    @transport = TestSupport::FakeTransport.new(*responses)
    G.new(api_key: "test-gemini", transport: @transport, clock: clock)
  end

  def decide(client)
    client.decide(state: "Monoliti bölmek istiyoruz", instructions: "Hangi çözüm?", options: OPTIONS)
  end

  def json(code, body)
    TestSupport::Response.new(code: code, body: body.is_a?(String) ? body : JSON.generate(body))
  end

  def ok(probabilities = { "strangler_fig" => 0.82, "feature_flags" => 0.11, "modularization" => 0.05, "other" => 0.02 },
         choice: "strangler_fig")
    json(200, TestSupport.gemini_body(choice: choice, probabilities: probabilities))
  end

  def assert_no_decision(decision, status, pattern)
    assert_equal status, decision.status
    assert_nil decision.choice
    assert_empty decision.probabilities
    assert_in_delta 0.0, decision.max_probability
    assert_match pattern, decision.error_message
    assert_equal :no_decision, Yenilik::Scoring.score_step(user_choice: :strangler_fig, decision: decision).status
  end

  def test_defaults_and_key_from_env
    assert_equal "gemini-decision-1", G::DEFAULT_MODEL
    assert_equal "https://generativelanguage.googleapis.com/v1beta/decisions", G::ENDPOINT.to_s
    assert_equal "GEMINI_API_KEY", G::KEY_ENV
    assert_equal "abc", G.api_key({ "GEMINI_API_KEY" => "abc" })
    assert_equal "", G.api_key({})
    assert_equal "gemini", Yenilik::Providers::DEFAULT
    assert_same G, Yenilik::Providers.fetch("Gemini").client_class
    assert_raises(KeyError) { Yenilik::Providers.fetch("jevx") }
  end

  def test_sends_documented_request_shape_with_input_field_and_header
    decide(client(ok))
    call = @transport.calls.fetch(0)
    assert_equal G::ENDPOINT, call.fetch(:uri)
    assert_equal "test-gemini", call.fetch(:headers).fetch("x-goog-api-key")
    refute call.fetch(:headers).key?("Authorization")
    body = call.fetch(:body)
    assert_equal %w[model input questions], body.keys
    assert_equal "gemini-decision-1", body.fetch("model")
    assert_equal "Monoliti bölmek istiyoruz", body.fetch("input")
    refute body.key?("state")
    question = body.dig("questions", "adim")
    assert_equal "choice", question.fetch("type")
    assert_equal OPTIONS.map { _1.fetch(:key).to_s }, question.fetch("criteria").keys
    assert_match(/\A[A-Za-z0-9_-]{1,64}\z/, Yenilik::DecisionClient::QUESTION_KEY)
  end

  def test_parses_documented_choice_answer
    decision = decide(client(ok))
    assert_predicate decision, :ok?
    assert_equal :strangler_fig, decision.choice
    assert_equal [[:strangler_fig, 0.82], [:feature_flags, 0.11]], decision.top(2)
    assert_in_delta 0.0, decision.probability_for(:none)
    assert_equal "gemini-decision-1", decision.model # yanıtta sürüm alanı yok -> istenen model
    assert_in_delta 87.4, decision.latency_ms, 0.01
  end

  def test_low_confidence_or_other_answer_goes_fail_closed
    unsure = decide(client(ok({ "strangler_fig" => 0.4, "feature_flags" => 0.35, "other" => 0.25 })))
    assert_equal :fail_closed, Yenilik::Scoring.score_step(user_choice: :strangler_fig, decision: unsure).status

    other = decide(client(ok({ "other" => 0.7, "strangler_fig" => 0.3 }, choice: "other")))
    assert_equal :fail_closed, Yenilik::Scoring.score_step(user_choice: :strangler_fig, decision: other).status
  end

  def test_http_errors_are_handled_without_raising
    {
      400 => /Geçersiz istek veya geçersiz API anahtarı \(400\)/,
      403 => /Erişim reddedildi/,
      429 => /Ücretsiz katman kota\/hız limiti/,
      500 => /sunucu hatası \(500\)/
    }.each do |code, pattern|
      body = { "error" => { "code" => code, "message" => "API key not valid. Please pass a valid API key.", "status" => "X" } }
      decision = decide(client(json(code, body)))
      assert_no_decision decision, :unreachable, pattern
      assert_match(/API key not valid/, decision.error_message)
    end
  end

  def test_safety_block_returns_no_decision_as_refusal
    body = { "error" => { "code" => "safety", "message" => "Request blocked due to safety violations." } }
    assert_no_decision decide(client(json(400, body))), :refusal, /içerik filtresine takıldı \(safety\)/

    blocked = { "answers" => {}, "prompt_feedback" => { "block_reason" => "prohibited_content" } }
    assert_no_decision decide(client(json(200, blocked))), :refusal, /prohibited_content/
  end

  def test_malformed_json_and_missing_fields_are_invalid
    assert_no_decision decide(client(json(200, "<html>bozuk"))), :invalid, /geçerli JSON değil/
    assert_no_decision decide(client(json(200, { "usage" => {} }))), :invalid, /answers.adim/

    no_probs = { "answers" => { "adim" => { "type" => "choice", "choice" => "strangler_fig", "confidence" => 0.9 } } }
    assert_no_decision decide(client(json(200, no_probs))), :invalid, /probabilities/

    refusal = { "answers" => { "adim" => { "type" => "refusal" } } }
    assert_no_decision decide(client(json(200, refusal))), :refusal, /reddetti/
  end

  def test_timeout_is_unreachable
    assert_no_decision decide(client(Net::OpenTimeout.new)), :unreachable, /zaman aşımı/
  end

  # Yeni AI Studio anahtarları "AQ." ile başlar; format kontrol edilmez, yalnızca x-goog-api-key başlığında gider.
  # (Sahte anahtarlar bilerek kısa: secret tarama desenine takılmazlar.)
  def test_any_non_empty_key_format_is_sent_only_in_goog_header
    ["AQ.yeni-format", "AIza-eski", "herhangi"].each do |key|
      transport = TestSupport::FakeTransport.new(ok)
      G.new(api_key: key, transport: transport).decide(state: "s", instructions: "i", options: OPTIONS)
      headers = transport.calls.fetch(0).fetch(:headers)
      assert_equal({ "x-goog-api-key" => key, "Content-Type" => "application/json" }, headers)
      refute_includes transport.calls.fetch(0).fetch(:uri).to_s, key

      probe_transport = TestSupport::FakeTransport.new(json(200, { "candidates" => [{}] }))
      Yenilik::GeminiLlmProbe.new(api_key: key, model: "gemini-3.5-flash-lite", transport: probe_transport)
                             .measure(state: "s", instructions: "i", options: [])
      assert_equal({ "x-goog-api-key" => key, "Content-Type" => "application/json" },
                   probe_transport.calls.fetch(0).fetch(:headers))
      refute_includes probe_transport.calls.fetch(0).fetch(:uri).to_s, key
    end
  end

  def test_gemini_llm_probe_uses_generate_content
    body = { "candidates" => [{ "content" => { "parts" => [{ "text" => "tight_coupling" }] } }] }
    transport = TestSupport::FakeTransport.new(json(200, body))
    probe = Yenilik::GeminiLlmProbe.new(api_key: "g", model: Yenilik::GeminiLlmProbe::DEFAULT_MODEL,
                                        transport: transport, clock: TestSupport.clock(1.0, 2.25))
    result = probe.measure(state: "s", instructions: "i", options: Yenilik::Catalog::PROBLEMS)
    assert_predicate result, :ok?
    assert_in_delta 1250.0, result.latency_ms
    call = transport.calls.fetch(0)
    assert_equal "https://generativelanguage.googleapis.com/v1beta/models/gemini-3.5-flash-lite:generateContent",
                 call.fetch(:uri).to_s
    assert_equal "g", call.fetch(:headers).fetch("x-goog-api-key")
    assert_equal "user", call.fetch(:body).dig("contents", 0).fetch("role", "user")
    assert_match(/Seçenekler:/, call.fetch(:body).dig("contents", 0, "parts", 0, "text"))
  end

  def test_gemini_llm_probe_rejects_path_injection_and_http_errors
    no_call = TestSupport::FakeTransport.new
    bad = Yenilik::GeminiLlmProbe.new(api_key: "g", model: "../../evil:x", transport: no_call)
    refute_predicate bad.measure(state: "s", instructions: "i", options: []), :ok?
    assert_empty no_call.calls

    failing = Yenilik::GeminiLlmProbe.new(api_key: "g", model: "gemini-3.5-flash-lite",
                                          transport: TestSupport::FakeTransport.new(json(429, { "error" => {} })))
    assert_equal "LLM ölçümü başarısız (HTTP 429)", failing.measure(state: "s", instructions: "i", options: []).error_message
  end
end
