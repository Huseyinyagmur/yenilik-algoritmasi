# frozen_string_literal: true

require_relative "decision_client"

module Yenilik
  # Google Gemini Decisions API (Gemini Decision 1). Beta: uç nokta /v1beta altında.
  # Şema: https://ai.google.dev/api/decisions , https://aistudio.google.com/docs/decisions-api.md
  #   istek: { "model", "input", "questions" => { key => { "type" => "choice", "instructions", "criteria" } } }
  #   yanıt: { "answers" => { key => { "type", "choice", "probabilities", "confidence" } }, "usage", "prompt_feedback"? }
  # Notlar (dokümandan):
  #   - Yanıtta model/sürüm alanı YOK; karnede istenen model kimliği gösterilir.
  #   - API seçenek anahtarlarını değerlendirmeden önce alfabetik (UTF-8 bayt) sıraya dizer.
  #   - Güvenlik filtresi engellerse HTTP 400 + error.code (safety, prohibited_content, ...) döner;
  #     prompt_feedback.block_reason doluysa answers boştur.
  class GeminiDecisionClient < DecisionClient
    ENDPOINT = URI("https://generativelanguage.googleapis.com/v1beta/decisions")
    DEFAULT_MODEL = "gemini-decision-1"
    PROVIDER_NAME = "Google Gemini Decisions API"
    SHORT_NAME = "Gemini Decision"
    KEY_ENV = "GEMINI_API_KEY"
    KEY_HELP = "Ücretsiz anahtarı https://aistudio.google.com/apikey adresinden al (kart gerekmez)."
    BLOCK_CODES = %w[safety prohibited_content blocklist image_safety content_blocked].freeze

    HTTP_MESSAGES = COMMON_HTTP_MESSAGES.merge(
      400 => "Geçersiz istek veya geçersiz API anahtarı (400)",
      403 => "Erişim reddedildi: anahtar yetkisiz veya Decisions API bu proje için kapalı (403)",
      429 => "Ücretsiz katman kota/hız limiti aşıldı, biraz bekleyip tekrar dene (429)"
    ).freeze

    def self.api_key(env = ENV) = env.fetch("GEMINI_API_KEY", "")

    def request_body(state, instructions, options)
      {
        "model" => @model,
        "input" => state,
        "questions" => {
          QUESTION_KEY => { "type" => "choice", "instructions" => instructions, "criteria" => criteria(options) }
        }
      }
    end

    private

    def headers
      { "x-goog-api-key" => @api_key, "Content-Type" => "application/json" }
    end

    def http_messages = HTTP_MESSAGES

    def blocked_reason(data)
      reason = hash_at(data, "prompt_feedback")&.fetch("block_reason", nil)
      reason && "Girdi Gemini içerik filtresine takıldı (#{reason}); karar yok"
    end

    def blocked_http_reason(code, error)
      error_code = error&.fetch("code", nil)
      return nil unless code == 400 && BLOCK_CODES.include?(error_code)

      "Girdi Gemini içerik filtresine takıldı (#{error_code}); karar yok"
    end
  end
end
