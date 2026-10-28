# frozen_string_literal: true

require 'minitest/autorun'
require_relative '../../lib/ddbj_mss/builder'

class DdbjMssBuilderTest < Minitest::Test
  def csv
    DdbjMss::CsvInput.new("id,sequence,species,date,place,sample\nA001,acgtNN,Hynobius kimurae,2026-05-01,Japan: Nagano,H01\nA002,acgtNN,Hynobius kimurae,2026-05-02,Japan: Nagano,H02\n")
  end

  def mappings
    {
      'organism' => { 'mode' => 'column', 'column' => 'species' },
      'mol_type' => { 'mode' => 'constant', 'value' => 'genomic DNA' },
      'collection_date' => { 'mode' => 'column', 'column' => 'date' },
      'geo_loc_name' => { 'mode' => 'column', 'column' => 'place' },
      'isolate' => { 'mode' => 'column', 'column' => 'sample', 'enabled' => '1' }
    }
  end

  def opts
    {
      csv: csv, entry_column: 'id', sequence_column: 'sequence', mappings: mappings,
      submitter: {
        'ab_names' => 'Example,T.; Example,S.', 'contact' => 'Test Example', 'email' => 'sample@example.org',
        'institute' => 'Example Institution', 'country' => 'Japan'
      },
      reference: { 'title' => 'DNA sequences from amphibians', 'ab_names' => 'Example,T.', 'status' => 'Unpublished' },
      feature: { 'type' => 'rRNA', 'product' => '16S ribosomal RNA', 'extent' => 'both' }
    }
  end

  def test_valid_mss_format_and_preserved_duplicate_sequences
    result = DdbjMss::Builder.new(**opts).build
    assert result.valid?, result.errors.join(', ')
    assert_equal 2, result.sequences.scan(/^\/\/$/).length
    assert_includes result.annotation, "COMMON\tSUBMITTER\t\tab_name\tExample,T."
    assert_includes result.annotation, "\tREFERENCE\t\ttitle\tDNA sequences from amphibians"
    assert_includes result.annotation, "A001\tsource\t1..6\torganism\tHynobius kimurae"
    assert_includes result.annotation, "\trRNA\t<1..>6\tproduct\t16S ribosomal RNA"
    assert_equal 2, result.warnings.count { |v| v.include?('末端にN') }
    assert result.warnings.any? { |v| v.include?('自動統合はしません') }
  end

  def test_missing_required_value_is_not_silently_substituted
    options = opts
    options[:csv] = DdbjMss::CsvInput.new("id,sequence,species,date,place,sample\nA001,ACGT,Hynobius kimurae,,Japan: Nagano,H01\n")
    result = DdbjMss::Builder.new(**options).build
    refute result.valid?
    assert result.errors.any? { |message| message.include?('collection_date') }
  end

  def test_duplicate_entry_id_is_error
    options = opts
    options[:csv] = DdbjMss::CsvInput.new("id,sequence,species,date,place,sample\nA001,ACGT,Hynobius kimurae,2026-05-01,Japan: Nagano,H01\nA001,ACGA,Hynobius kimurae,2026-05-01,Japan: Nagano,H02\n")
    result = DdbjMss::Builder.new(**options).build
    refute result.valid?
    assert result.errors.any? { |message| message.include?('重複') }
  end

  def test_cds_is_rejected_until_translation_validation_is_implemented
    options = opts
    options[:feature] = { 'type' => 'CDS', 'product' => 'cytochrome b' }
    result = DdbjMss::Builder.new(**options).build
    refute result.valid?
    assert result.errors.any? { |message| message.include?('CDSは未実装') }
  end

  def test_more_than_100_entries_exported_without_dropping_or_reordering
    lines = ["id,sequence,species,date,place,sample"]
    101.times do |i|
      lines << "SEQ%03d,ACGT,Hynobius kimurae,2026-05-01,Japan: Nagano,S%03d" % [i + 1, i + 1]
    end
    options = opts
    options[:csv] = DdbjMss::CsvInput.new(lines.join("\n") + "\n")
    result = DdbjMss::Builder.new(**options).build
    assert result.valid?, result.errors.join(', ')
    assert_equal 101, result.sequences.scan(/^\/\/$/).length
    assert_equal 101, result.annotation.scan(/^SEQ[0-9]{3}\tsource/).length
    assert result.sequences.index('>SEQ001') < result.sequences.index('>SEQ101')
  end

  def test_duplicate_header_is_rejected
    assert_raises(ArgumentError) { DdbjMss::CsvInput.new("a,a\nA,B\n") }
  end
end
