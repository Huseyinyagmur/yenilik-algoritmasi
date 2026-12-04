# frozen_string_literal: true

# Testler AĞSIZ çalışır: gerçek anahtar kullanılmaz, gerçek HTTP denenirse test hata verir.
%w[OPENROUTER_API_KEY GEMINI_API_KEY DECISION_PROVIDER DECISION_MODEL LLM_MODEL MIN_CONFIDENCE].each { ENV.delete(_1) }
ENV["YENILIK_AGSIZ"] = "1"

require "minitest/autorun"
require "json"
require "stringio"
require_relative "../lib/yenilik"

module TestSupport
  Response = Yenilik::HttpTransport::Response

  # Sırayla hazır yanıt döndüren (veya istisna fırlatan) sahte taşıyıcı.
  class FakeTransport
    attr_reader :calls

    def initialize(*responses)
      @responses = responses
      @calls = []
    end

    def post(uri, headers, body)
      @calls << { uri: uri, headers: headers, body: JSON.parse(body) }
      response = @responses.shift
      raise "FakeTransport: beklenmeyen ek istek" if response.nil?
      raise response if response.is_a?(Exception) || (response.is_a?(Class) && response <= Exception)

      response
    end
  end

  # Her çağrıda sıradaki zamanı (saniye) döndüren sahte monoton saat.
  def self.clock(*times)
    queue = times.dup
    -> { queue.shift || times.last }
  end

  # OpenRouter Decisions API dokümanındaki yanıt şemasına uygun gövde
  # (id, model, provider, answers{key => {type, choice, probabilities, confidence}}, usage).
  def self.jev_body(choice:, probabilities:, key: Yenilik::DecisionClient::QUESTION_KEY)
    JSON.generate({
      "id" => "gen-dec-1789738314-test",
      "model" => "typesafe/jev-1.14-20261001",
      "provider" => "TypeSafe",
      "answers" => {
        key => { "type" => "choice", "choice" => choice, "probabilities" => probabilities,
                 "confidence" => probabilities.values.max }
      },
      "usage" => { "input_tokens" => 312, "output_tokens" => 0, "cost" => 0.00001 }
    })
  end

  # Gemini Decisions API dokümanındaki yanıt şeması: answers{key => {type, choice, probabilities, confidence}}, usage
  # (yanıtta model alanı yoktur).
  def self.gemini_body(choice:, probabilities:, key: Yenilik::DecisionClient::QUESTION_KEY)
    JSON.generate({
      "answers" => {
        key => { "type" => "choice", "choice" => choice, "confidence" => probabilities.values.max,
                 "probabilities" => probabilities }
      },
      "usage" => { "total_input_tokens" => 287 }
    })
  end

  def self.decision(probabilities, latency_ms: 150.0)
    choice = probabilities.max_by { |_key, p| p }.first
    Yenilik::Decision.success(choice: choice, probabilities: probabilities, latency_ms: latency_ms)
  end

  # Game testleri için: sırayla hazır Decision döndüren sahte istemci (ağ yok).
  class ScriptedClient
    attr_reader :requests

    def short_name = "Test Decision"
    def provider_name = "Sahte Sağlayıcı"
    def model = "test-model-1"

    def initialize(*decisions)
      @decisions = decisions
      @requests = []
      @mutex = Mutex.new
    end

    def decide(state:, instructions:, options:)
      @mutex.synchronize do
        @requests << { state: state, instructions: instructions, options: options.map { _1.fetch(:key) },
                       main_thread: Thread.current == Thread.main }
        @decisions.shift || raise("ScriptedClient: beklenmeyen ek istek")
      end
    end
  end
end
