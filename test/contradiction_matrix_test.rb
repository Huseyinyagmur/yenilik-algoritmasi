# frozen_string_literal: true

require_relative "test_helper"

class ContradictionMatrixTest < Minitest::Test
  M = Yenilik::ContradictionMatrix
  C = Yenilik::Catalog

  def all_pairs
    C::PROBLEMS.map { _1.fetch(:key) }.product(C::CONTRADICTIONS.map { _1.fetch(:key) })
  end

  def test_every_problem_contradiction_pair_returns_solutions
    all_pairs.each do |problem, contradiction|
      candidates = M.candidates(problem, contradiction)
      refute_empty candidates, "#{problem} x #{contradiction} çözüm döndürmedi"
      assert_equal candidates.uniq, candidates
    end
  end

  def test_every_strong_cell_is_defined_in_the_matrix
    strong = ->(set) { set.map { _1.fetch(:key) }.reject { C.escape?(_1) } }
    strong.(C::PROBLEMS).product(strong.(C::CONTRADICTIONS)).each do |problem, contradiction|
      cell = M::MATRIX.fetch(problem).fetch(contradiction)
      refute_empty cell
      assert(cell.all? { M.direct?(problem, contradiction, _1) })
    end
  end

  def test_all_returned_keys_exist_in_catalog
    all_pairs.each do |problem, contradiction|
      M.options(problem, contradiction).each do |option|
        assert_same option, C.find(:solutions, option.fetch(:key))
      end
    end
  end

  def test_other_and_none_are_always_offered_last
    all_pairs.each do |problem, contradiction|
      keys = M.options(problem, contradiction).map { _1.fetch(:key) }
      assert_equal %i[other none], keys.last(2)
      assert_equal M::CANDIDATE_COUNT + 2, keys.size
    end
  end

  def test_unknown_keys_raise_key_error
    assert_raises(KeyError) { M.candidates(:unknown_problem, :cost) }
    assert_raises(KeyError) { M.candidates(:slow_performance, :unknown_contradiction) }
    assert_raises(KeyError) { C.find(:solutions, :teleportation) }
  end

  def test_catalog_sets_have_five_strong_options_plus_escapes_and_are_frozen
    [C::PROBLEMS, C::CONTRADICTIONS].each do |set|
      assert_equal 5, set.count { !C.escape?(_1.fetch(:key)) }
      assert_equal %i[other none], set.last(2).map { _1.fetch(:key) }
    end
    [C::PROBLEMS, C::CONTRADICTIONS, C::SOLUTIONS, M::MATRIX, C::SCENARIOS].each { assert_predicate _1, :frozen? }
    C::SOLUTIONS.each do |option|
      assert(%i[key label definition].all? { option.key?(_1) })
      assert option.key?(:triz) unless C.escape?(option.fetch(:key))
    end
  end

  def test_triz_principle_numbers_are_valid
    C::SOLUTIONS.filter_map { _1.fetch(:triz, nil) }.each do |number, name|
      assert_includes 1..40, number
      refute_empty name
    end
  end
end
