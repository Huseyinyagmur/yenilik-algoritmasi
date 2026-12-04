# frozen_string_literal: true

module Yenilik
  # Bir oyun adımının değişmez kaydı (karne bunun üzerinden çizilir).
  #   number  "2", "3a", "3b"   title "Problem" / "Çelişki" / "Çözüm"
  #   kind    :problem | :contradiction | :solution
  StepRecord = Data.define(:number, :title, :kind, :options, :user_choice, :decision, :score) do
    def label(key)
      options.find { _1.fetch(:key) == key }&.fetch(:label) || key.to_s
    end

    def model_diverged?
      decision.ok? && decision.choice != user_choice
    end
  end
end
