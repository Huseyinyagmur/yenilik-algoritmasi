# frozen_string_literal: true

require "net/http"
require "uri"
require "json"
require "openssl"
require_relative "decision"
require_relative "catalog"

module Yenilik
  # HTTP taşıyıcısı. Testlerde bunun yerine sahte (ağsız) bir taşıyıcı enjekte edilir.
  # Arayüz: post(uri, headers, body) -> HttpTransport::Response(code: Integer, body: String)
  class HttpTransport
    Response = Data.define(:code, :body)

    # Testler bu değişkeni "1" yapar: gerçek ağ çağrısı denenirse test hata verir.
    class NetworkDisabledError < StandardError; end

    def initialize(open_timeout: 5, read_timeout: 15)
      @open_timeout = open_timeout
      @read_timeout = read_timeout
    end

    def post(uri, headers, body)
      if ENV.fetch("YENILIK_AGSIZ", "") == "1"
        raise NetworkDisabledError, "Ağsız modda gerçek HTTP isteği yapıldı: #{uri.host}"
      end

      http = Net::HTTP.new(uri.host, uri.port)
      http.use_ssl = uri.scheme == "https"
      http.open_timeout = @open_timeout
      http.read_timeout = @read_timeout
      http.write_timeout = @read_timeout
      request = Net::HTTP::Post.new(uri)
      headers.each { |name, value| request[name] = value }
      request.body = body
      response = http.request(request)
      Response.new(code: response.code.to_i, body: response.body.to_s)
    end
  end

  # OpenRouter Decisions API (Jev) istemcisi.
  # Şema kaynağı: https://openrouter.ai/docs/api/reference/decisions (alpha; şema değişebilir)
  # API JSON'u String anahtarlarla okunur; dönüşte iç domain için Symbol'e yalnızca
  # bilinen seçenek anahtarları üzerinden eşlenir (güvenilmeyen girdiden to_sym yapılmaz).
  class DecisionClient
    ENDPOINT = URI("https://openrouter.ai/api/alpha/decisions")
    DEFAULT_MODEL = "typesafe/jev-1.14"
    QUESTION_KEY = "adim"
    PROBABILITY_SUM_TOLERANCE = 0.05

    NETWORK_ERRORS = [
      Timeout::Error, SocketError, SystemCallError, IOError, OpenSSL::SSL::SSLError,
      Net::HTTPBadResponse, Net::ProtocolError
    ].freeze

    HTTP_MESSAGES = {
      400 => "Geçersiz istek (400)",
      401 => "Kimlik doğrulama başarısız: API anahtarı geçersiz veya eksik (401)",
      402 => "Yetersiz OpenRouter kredisi (402)",
      403 => "Bu işlem için yetki yok (403)",
      404 => "Uç nokta veya model bulunamadı (404)",
      408 => "İstek zaman aşımına uğradı (408)",
      413 => "İstek çok büyük (413)",
      429 => "Hız limiti aşıldı, biraz sonra tekrar dene (429)",
      500 => "OpenRouter sunucu hatası (500)",
      502 => "Sağlayıcı hata döndürdü (502)",
      503 => "Servis geçici olarak kullanılamıyor (503)",
      524 => "Sağlayıcı zaman aşımı (524)",
      529 => "Sağlayıcı aşırı yüklü (529)"
    }.freeze

    attr_reader :model

    def initialize(api_key:, model: ENV.fetch("DECISION_MODEL", DEFAULT_MODEL),
                   transport: HttpTransport.new,
                   clock: -> { Process.clock_gettime(Process::CLOCK_MONOTONIC) })
      @api_key = api_key
      @model = model
      @transport = transport
      @clock = clock
    end

    # options: Catalog seçenek hash'leri dizisi (sıra korunur, other/none en sonda).
    # Her durumda bir Decision döner; istisna sızdırmaz, rastgele değer üretmez.
    def decide(state:, instructions:, options:)
      allowed = options.to_h { [_1.fetch(:key).to_s, _1.fetch(:key)] }
      started = @clock.call
      response = @transport.post(ENDPOINT, headers, JSON.generate(request_body(state, instructions, options)))
      latency_ms = elapsed_ms(started)
      return http_failure(response, latency_ms) unless response.code == 200

      parse(response.body, allowed, latency_ms)
    rescue *NETWORK_ERRORS => e
      Decision.failure(:unreachable, "Model ulaşılamadı: #{network_message(e)}", latency_ms: started && elapsed_ms(started))
    end

    def request_body(state, instructions, options)
      {
        "model" => @model,
        "state" => state,
        "questions" => {
          QUESTION_KEY => {
            "type" => "choice",
            "instructions" => instructions,
            "criteria" => options.to_h { [_1.fetch(:key).to_s, Catalog.criterion_text(_1)] }
          }
        }
      }
    end

    private

    def headers
      { "Authorization" => "Bearer #{@api_key}", "Content-Type" => "application/json" }
    end

    def elapsed_ms(started)
      ((@clock.call - started) * 1000.0).round(1)
    end

    def parse(body, allowed, latency_ms)
      data = JSON.parse(body)
      answer = hash_at(hash_at(data, "answers"), QUESTION_KEY)
      return invalid("yanıtta 'answers.#{QUESTION_KEY}' nesnesi yok", latency_ms) unless answer

      type = answer.fetch("type", nil)
      return Decision.failure(:refusal, "Model bu soruyu yanıtlamayı reddetti (refusal)", latency_ms: latency_ms) if type == "refusal"
      return invalid("beklenen 'choice' tipi yerine #{type.inspect} geldi", latency_ms) unless type == "choice"

      choice = allowed.fetch(answer.fetch("choice", nil).to_s, nil)
      return invalid("seçim bilinen seçeneklerden biri değil", latency_ms) unless choice

      probabilities = parse_probabilities(answer.fetch("probabilities", nil), allowed)
      return invalid("'probabilities' eksik veya geçersiz", latency_ms) unless probabilities

      Decision.success(choice: choice, probabilities: probabilities, latency_ms: latency_ms,
                       model: data.fetch("model", nil))
    rescue JSON::ParserError
      invalid("yanıt geçerli JSON değil", latency_ms)
    end

    # { "caching" => 0.8, ... } -> { caching: 0.8, ... } ; eksik seçenekler 0.0 olur.
    def parse_probabilities(raw, allowed)
      return nil unless raw.is_a?(Hash) && !raw.empty?
      return nil unless raw.all? { |key, p| allowed.key?(key) && p.is_a?(Numeric) && p.between?(0, 1) }
      return nil unless (raw.values.sum - 1.0).abs <= PROBABILITY_SUM_TOLERANCE

      allowed.each_with_object({}) { |(name, key), acc| acc[key] = raw.fetch(name, 0).to_f }
    end

    def hash_at(obj, key)
      value = obj.is_a?(Hash) ? obj.fetch(key, nil) : nil
      value.is_a?(Hash) ? value : nil
    end

    def invalid(reason, latency_ms)
      Decision.failure(:invalid, "Bozuk/beklenmeyen yanıt: #{reason}", latency_ms: latency_ms)
    end

    def http_failure(response, latency_ms)
      base = HTTP_MESSAGES.fetch(response.code) { "Beklenmeyen HTTP durumu (#{response.code})" }
      detail = api_error_message(response.body)
      Decision.failure(:unreachable, ["Model ulaşılamadı: #{base}", detail].compact.join(" - "), latency_ms: latency_ms)
    end

    def api_error_message(body)
      JSON.parse(body).then { |data| hash_at(data, "error")&.fetch("message", nil) }&.then { _1.to_s[0, 160] }
    rescue JSON::ParserError
      nil
    end

    def network_message(error)
      case error
      when Timeout::Error then "zaman aşımı (#{error.class.name})"
      when SocketError then "ağ/DNS hatası"
      else "bağlantı hatası (#{error.class.name})"
      end
    end
  end
end
