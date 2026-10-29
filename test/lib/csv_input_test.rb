# frozen_string_literal: true

require 'minitest/autorun'
require_relative '../../lib/ddbj_mss/csv_input'

class DdbjMssCsvInputTest < Minitest::Test
  def test_extra_columns_missing_columns_and_blank_rows_are_rejected_with_row
    ["a,b\n1,2,3\n", "a,b\n1\n", "a,b\n1,2\n\n3,4\n"].each do |csv|
      error = assert_raises(ArgumentError) { DdbjMss::CsvInput.new(csv) }
      assert_match(/CSV [23]行.*列数/, error.message)
    end
  end

  def test_explicit_empty_field_and_quoted_commas_are_preserved
    csv = DdbjMss::CsvInput.new("\uFEFFid,place,note\nA,\"Japan: Region, Area\",\n")
    assert_equal ['id', 'place', 'note'], csv.columns
    assert_equal 'Japan: Region, Area', csv.rows.first['place']
    assert_equal '', csv.rows.first['note']
  end
end
