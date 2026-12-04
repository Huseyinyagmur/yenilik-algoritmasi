# frozen_string_literal: true

require "json"
require_relative "decision_client"

module Yenilik
  # Yalnızca `--llm-olc` bayrağıyla kullanılır: aynı soruyu OpenRouter chat completions
  # üzerinden bir LLM'e sorar ve yalnızca SÜREYİ ölçer. LLM'in metni oyunda karar olarak
  # kullanılmaz (kararlar her zaman Jev'den gelir).
  class LlmProbe
    ENDPOINT = URI("https://openrouter.ai/api/v1/chat/completions")

    Result = Data.define(:model, :latency_ms, :error_message) do
      def ok?
        error_message.nil?
      end
    end

    def initialize(api_key:, model:, transport: HttpTransport.new(read_timeout: 60),
                   clock: -> { Process.clock_gettime(Process::CLOCK_MONOTONIC) })
      @api_key = api_key
      @model = model
      @transport = transport
      @clock = clock
    end

    def measure(state:, instructions:, options:)
      keys = options.map { _1.fetch(:key).to_s }.join(", ")
      prompt = "#{instructions}\n\nDurum: #{state}\n\nSeçenekler: #{keys}\nYalnızca bir seçenek anahtarı yaz."
      body = JSON.generate({ "model" => @model, "messages" => [{ "role" => "user", "content" => prompt }] })
      started = @clock.call
      response = @transport.post(ENDPOINT, { "Authorization" => "Bearer #{@api_key}",
                                             "Content-Type" => "application/json" }, body)
      latency_ms = ((@clock.call - started) * 1000.0).round(1)
      return Result.new(model: @model, latency_ms: latency_ms, error_message: nil) if valid?(response)

      Result.new(model: @model, latency_ms: nil, error_message: "LLM ölçümü başarısız (HTTP #{response.code})")
    rescue *DecisionClient::NETWORK_ERRORS => e
      Result.new(model: @model, latency_ms: nil, error_message: "LLM'e ulaşılamadı (#{e.class.name})")
    end

    private

    def valid?(response)
      return false unless response.code == 200

      JSON.parse(response.body).then do |data|
        data.is_a?(Hash) && data.fetch("choices", nil).is_a?(Array) && !data.fetch("choices").empty?
      end
    rescue JSON::ParserError
      false
    end
  end
end
