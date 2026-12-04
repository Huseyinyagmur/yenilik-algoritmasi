# frozen_string_literal: true

require_relative "catalog"

module Yenilik
  # TRIZ çelişki matrisinin yazılım mühendisliği uyarlaması:
  #   (iyileştirilen problem x bozulan parametre) -> önerilen çözüm anahtarları
  # Her çözümün TRIZ ilke numarası Catalog::SOLUTIONS içindeki :triz alanındadır.
  # Hücredeki çözümler önce gelir; aday listesi CANDIDATE_COUNT'a kadar problemin
  # genel önerileriyle (PROBLEM_DEFAULTS) tamamlanır. Ardından other/none eklenir.
  module ContradictionMatrix
    CANDIDATE_COUNT = 5

    MATRIX = {
      review_bottleneck: {
        code_quality:   %i[automated_review small_batches test_automation],
        complexity:     %i[small_batches automated_review modularization],
        cost:           %i[automated_review small_batches parallelization],
        delivery_speed: %i[small_batches parallelization feature_flags],
        reliability:    %i[test_automation automated_review feature_flags]
      },
      slow_performance: {
        code_quality:   %i[config_tuning caching observability],
        complexity:     %i[config_tuning caching observability],
        cost:           %i[caching config_tuning autoscaling],
        delivery_speed: %i[caching config_tuning parallelization],
        reliability:    %i[caching observability message_queue]
      },
      tight_coupling: {
        code_quality:   %i[modularization strangler_fig test_automation],
        complexity:     %i[strangler_fig modularization feature_flags],
        cost:           %i[modularization strangler_fig small_batches],
        delivery_speed: %i[strangler_fig feature_flags modularization],
        reliability:    %i[strangler_fig test_automation observability]
      },
      production_bugs: {
        code_quality:   %i[test_automation automated_review small_batches],
        complexity:     %i[observability test_automation feature_flags],
        cost:           %i[automated_review observability small_batches],
        delivery_speed: %i[feature_flags test_automation automated_review],
        reliability:    %i[test_automation feature_flags observability]
      },
      scalability: {
        code_quality:   %i[config_tuning caching modularization],
        complexity:     %i[autoscaling caching config_tuning],
        cost:           %i[autoscaling caching config_tuning],
        delivery_speed: %i[autoscaling message_queue caching],
        reliability:    %i[message_queue autoscaling observability]
      }
    }.transform_values { |row| row.transform_values(&:freeze).freeze }.freeze

    PROBLEM_DEFAULTS = {
      review_bottleneck: %i[automated_review small_batches test_automation parallelization feature_flags],
      slow_performance:  %i[caching config_tuning parallelization observability message_queue],
      tight_coupling:    %i[modularization strangler_fig feature_flags test_automation message_queue],
      production_bugs:   %i[test_automation automated_review feature_flags observability small_batches],
      scalability:       %i[autoscaling caching message_queue parallelization config_tuning]
    }.transform_values(&:freeze).freeze

    # Problem veya çelişki "other"/"none" ise matrisin genel (tüm satırlarda en sık geçen) önerileri.
    GENERIC = %i[test_automation caching small_batches observability modularization].freeze

    module_function

    # Çözüm anahtarları (other/none hariç). Bilinmeyen anahtarda KeyError.
    def candidates(problem, contradiction)
      Catalog.find(:problems, problem)
      Catalog.find(:contradictions, contradiction)
      return GENERIC if Catalog.escape?(problem) || Catalog.escape?(contradiction)

      cell = MATRIX.fetch(problem).fetch(contradiction)
      (cell + PROBLEM_DEFAULTS.fetch(problem)).uniq.first(CANDIDATE_COUNT)
    end

    # Ekrana ve Jev'e gidecek seçenekler: matris adayları + other + none (en sonda).
    def options(problem, contradiction)
      candidates(problem, contradiction).map { Catalog.find(:solutions, _1) } +
        Catalog.escape_options(:solutions)
    end

    # Hücrede doğrudan geçen (matris kaynaklı) çözüm mü, yoksa genel tamamlayıcı mı?
    def direct?(problem, contradiction, solution)
      MATRIX.dig(problem, contradiction)&.include?(solution) || false
    end
  end
end
