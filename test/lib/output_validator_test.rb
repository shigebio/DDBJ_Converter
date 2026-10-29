# frozen_string_literal: true

require 'minitest/autorun'
require_relative '../../lib/ddbj_mss/output_validator'

class DdbjMssOutputValidatorTest < Minitest::Test
  def validate(annotation: "COMMON\tSUBMITTER\t\tab_name\tExample,T.\nS001\tsource\t1..4\torganism\tSynthetic organism\n",
               sequences: ">S001\nACGT\n//\n", entries: ['S001'])
    DdbjMss::OutputValidator.errors(annotation: annotation, sequences: sequences, entries: entries)
  end

  def test_valid_first_column_and_record_termination
    assert_empty validate
  end

  def test_entry_shift_to_second_column_is_rejected
    errors = validate(annotation: "\tS001\tsource\t1..4\torganism\tSynthetic organism\n")
    refute_empty errors
    assert errors.any? { |e| e.include?('5列') }
    refute_empty validate(annotation: "\tS001\tsource\torganism\tSynthetic organism\n")
  end

  def test_missing_terminator_wrong_ids_and_order_are_rejected
    refute_empty validate(sequences: ">S001\nACGT\n")
    refute_empty validate(sequences: ">WRONG\nACGT\n//\n")
    refute_empty validate(entries: %w[S002 S001], sequences: ">S001\nACGT\n//\n>S002\nACGT\n//\n")
  end

  def test_source_country_is_not_allowed_but_submitter_country_is
    refute_empty validate(annotation: "S001\tsource\t1..4\tcountry\tJapan\n")
    refute_empty validate(annotation: "S001\tsource\t1..4\torganism\tSynthetic organism\n\t\t\tcountry\tJapan\n")
    assert_empty validate(annotation: "COMMON\tSUBMITTER\t\tcountry\tJapan\nS001\tsource\t1..4\torganism\tSynthetic organism\n")
  end
end
