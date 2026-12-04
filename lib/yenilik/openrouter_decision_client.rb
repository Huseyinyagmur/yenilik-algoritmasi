# frozen_string_literal: true

require_relative "decision_client"

module Yenilik
  # OpenRouter Decisions API (TypeSafe Jev).
  # Şema: https://openrouter.ai/docs/api/reference/decisions (alpha; şema değişebilir)
  #   istek: { "model", "state", "questions" => { key => { "type" => "choice", "instructions", "criteria" } } }
  #   yanıt: { "id", "model" (tarihli sürüm), "provider", "answers" => { key => {...} }, "usage" }
  class OpenRouterDecisionClient < DecisionClient
    ENDPOINT = URI("https://openrouter.ai/api/alpha/decisions")
    DEFAULT_MODEL = "typesafe/jev-1.14"
    PROVIDER_NAME = "OpenRouter Decisions API (TypeSafe Jev)"
    SHORT_NAME = "Jev"
    KEY_ENV = "OPENROUTER_API_KEY"
    KEY_HELP = "Anahtarı https://openrouter.ai/keys adresinden al (kredi gerekir)."

    HTTP_MESSAGES = COMMON_HTTP_MESSAGES.merge(
      402 => "Yetersiz OpenRouter kredisi (402)",
      524 => "Sağlayıcı zaman aşımı (524)",
      529 => "Sağlayıcı aşırı yüklü (529)"
    ).freeze

    def self.api_key(env = ENV) = env.fetch("OPENROUTER_API_KEY", "")

    def request_body(state, instructions, options)
      {
        "model" => @model,
        "state" => state,
        "questions" => {
          QUESTION_KEY => { "type" => "choice", "instructions" => instructions, "criteria" => criteria(options) }
        }
      }
    end

    private

    def headers
      { "Authorization" => "Bearer #{@api_key}", "Content-Type" => "application/json" }
    end

    def http_messages = HTTP_MESSAGES

    def response_model(data)
      model = data.fetch("model", nil)
      model.is_a?(String) && !model.empty? ? model : @model
    end
  end
end
