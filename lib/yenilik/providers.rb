# frozen_string_literal: true

require_relative "gemini_decision_client"
require_relative "openrouter_decision_client"
require_relative "llm_probe"

module Yenilik
  # DECISION_PROVIDER=gemini|openrouter (varsayılan: gemini).
  # Her sağlayıcı kendi anahtarını kendi ENV.fetch çağrısıyla okur (GEMINI_API_KEY / OPENROUTER_API_KEY).
  module Providers
    Provider = Data.define(:name, :client_class, :probe_class)

    DEFAULT = "gemini"
    ALL = {
      "gemini" => Provider.new(name: "gemini", client_class: GeminiDecisionClient, probe_class: GeminiLlmProbe),
      "openrouter" => Provider.new(name: "openrouter", client_class: OpenRouterDecisionClient, probe_class: OpenRouterLlmProbe)
    }.freeze

    module_function

    # Bilinmeyen sağlayıcıda KeyError.
    def fetch(name, &)
      ALL.fetch(name.to_s.strip.downcase, &)
    end

    def names
      ALL.keys
    end
  end
end
