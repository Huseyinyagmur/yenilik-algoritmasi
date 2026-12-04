# frozen_string_literal: true

require "json"
require_relative "decision_client"

module Yenilik
  # Yalnızca `--llm-olc` bayrağıyla kullanılır: aynı soruyu generative bir LLM'e sorar ve
  # yalnızca SÜREYİ ölçer. LLM'in metni oyunda karar olarak kullanılmaz.
  class LlmProbe
    Result = Data.define(:model, :latency_ms, :error_message) do
      def ok?
        error_message.nil?
      end
    end

    MODEL_ID = /\A[A-Za-z0-9][A-Za-z0-9._\/:-]{0,127}\z/

    def initialize(api_key:, model:, transport: HttpTransport.new(read_timeout: 60),
                   clock: -> { Process.clock_gettime(Process::CLOCK_MONOTONIC) })
      @api_key = api_key
      @model = model
      @transport = transport
      @clock = clock
    end

    def measure(state:, instructions:, options:)
      return failure("geçersiz model kimliği") unless @model.to_s.match?(self.class::MODEL_ID)

      keys = options.map { _1.fetch(:key).to_s }.join(", ")
      prompt = "#{instructions}\n\nDurum: #{state}\n\nSeçenekler: #{keys}\nYalnızca bir seçenek anahtarı yaz."
      started = @clock.call
      response = @transport.post(endpoint, headers, JSON.generate(body(prompt)))
      latency_ms = ((@clock.call - started) * 1000.0).round(1)
      return Result.new(model: @model, latency_ms: latency_ms, error_message: nil) if valid?(response)

      failure("LLM ölçümü başarısız (HTTP #{response.code})")
    rescue *DecisionClient::NETWORK_ERRORS => e
      failure("LLM'e ulaşılamadı (#{e.class.name})")
    end

    private

    def failure(message)
      Result.new(model: @model, latency_ms: nil, error_message: message)
    end

    def valid?(response)
      return false unless response.code == 200

      data = JSON.parse(response.body)
      list = data.is_a?(Hash) ? data.fetch(self.class::RESULT_FIELD, nil) : nil
      list.is_a?(Array) && !list.empty?
    rescue JSON::ParserError
      false
    end
  end

  # OpenRouter chat completions (LLM_MODEL zorunlu).
  class OpenRouterLlmProbe < LlmProbe
    ENDPOINT = URI("https://openrouter.ai/api/v1/chat/completions")
    RESULT_FIELD = "choices"
    DEFAULT_MODEL = nil

    private

    def endpoint = ENDPOINT
    def headers = { "Authorization" => "Bearer #{@api_key}", "Content-Type" => "application/json" }
    def body(prompt) = { "model" => @model, "messages" => [{ "role" => "user", "content" => prompt }] }
  end

  # Gemini generateContent: POST /v1beta/models/{model}:generateContent (aynı GEMINI_API_KEY).
  # Varsayılan model ücretsiz katmanda bulunan kararlı (Stable) gemini-3.5-flash-lite.
  class GeminiLlmProbe < LlmProbe
    BASE_URL = "https://generativelanguage.googleapis.com/v1beta/models/"
    RESULT_FIELD = "candidates"
    DEFAULT_MODEL = "gemini-3.5-flash-lite"
    MODEL_ID = /\A[A-Za-z0-9][A-Za-z0-9._-]{0,127}\z/ # URL yoluna girer: '/' ve ':' yasak

    private

    def endpoint = URI("#{BASE_URL}#{@model}:generateContent")
    def headers = { "x-goog-api-key" => @api_key, "Content-Type" => "application/json" }
    def body(prompt) = { "contents" => [{ "parts" => [{ "text" => prompt }] }] }
  end
end
