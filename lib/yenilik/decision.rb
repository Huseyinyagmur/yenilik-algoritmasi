# frozen_string_literal: true

module Yenilik
  # Jev çağrısının değişmez sonucu (iç domain: Symbol anahtarlar).
  #   status        :ok | :unreachable (ağ/timeout/HTTP hatası) | :invalid (bozuk JSON/şema) | :refusal
  #   choice        Symbol (yalnızca :ok iken), aksi halde nil
  #   probabilities { Symbol => Float } (yalnızca :ok iken dolu, aksi halde boş ve donmuş)
  #   latency_ms    Float, ölçülemediyse nil
  #   error_message Türkçe açıklama (yalnızca hata durumlarında)
  Decision = Data.define(:status, :choice, :probabilities, :latency_ms, :error_message, :model) do
    def self.success(choice:, probabilities:, latency_ms:, model: nil)
      new(status: :ok, choice: choice, probabilities: probabilities.dup.freeze,
          latency_ms: latency_ms, error_message: nil, model: model)
    end

    def self.failure(status, message, latency_ms: nil)
      new(status: status, choice: nil, probabilities: {}.freeze,
          latency_ms: latency_ms, error_message: message, model: nil)
    end

    def ok?
      status == :ok
    end

    # En olası n seçenek: [[anahtar, olasılık], ...] azalan sırada.
    # Eşit olasılıkta anahtar adına göre sıralanır (deterministik).
    def top(n)
      probabilities.sort_by { |key, p| [-p, key.to_s] }.first(n)
    end

    def probability_for(key)
      probabilities.fetch(key, 0.0)
    end

    def max_probability
      probabilities.values.max || 0.0
    end
  end
end
