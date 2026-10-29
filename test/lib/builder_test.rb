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
      features: [{ 'type' => 'rRNA', 'location' => { 'mode' => 'constant', 'value' => '<1..>6' }, 'qualifiers' => { 'product' => { 'enabled' => '1', 'mode' => 'constant', 'value' => '16S ribosomal RNA' } } }]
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

  def test_cds_is_exported_as_user_supplied_without_translation_validation
    options = opts
    options[:features] = [{ type: 'CDS', location: { mode: 'constant', value: '<1..>6' },
      qualifiers: { codon_start: { enabled: '1', mode: 'constant', value: 'unverified' } } }]
    result = DdbjMss::Builder.new(**options).build
    assert result.valid?, result.errors.join(', ')
    assert_includes result.annotation, "\tCDS\t<1..>6\tcodon_start\tunverified"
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
  def test_disabled_optional_metadata_does_not_block_but_enabled_invalid_value_does
    options = opts
    options[:mappings]['lat_lon'] = { 'mode' => 'constant', 'value' => '99 N 999 E' }
    assert DdbjMss::Builder.new(**options).build.valid?
    options[:mappings]['lat_lon']['enabled'] = '1'
    result = DdbjMss::Builder.new(**options).build
    refute result.valid?
    assert result.errors.any? { |message| message.include?('CSV 2行') && message.include?('lat_lon') }
    assert_nil result.annotation
    assert_nil result.sequences
  end

  def test_source_metadata_is_not_trimmed_or_silently_corrected
    options = opts
    options[:mappings]['geo_loc_name'] = { 'mode' => 'constant', 'value' => ' Japan: Example ' }
    result = DdbjMss::Builder.new(**options).build
    refute result.valid?
    assert result.errors.any? { |message| message.include?('前後の空白') }
    assert_equal ' Japan: Example ', options[:mappings]['geo_loc_name']['value']
  end

  def test_461_synthetic_records_preserve_reference_file_structure_without_real_data
    options = opts
    contents = CSV.generate do |out|
      out << %w[id sequence species date place sample]
      461.times { |i| out << ["S%03d" % (i + 1), 'acgtryn', 'Synthetic organism', '2024-02-29', 'Japan: Example', "SAMPLE#{i + 1}"] }
    end
    options[:csv] = DdbjMss::CsvInput.new(contents)
    result = DdbjMss::Builder.new(**options).build
    assert result.valid?, result.errors.join(', ')
    assert_equal (1..461).map { |i| 'S%03d' % i }, result.sequences.scan(/^>(.+)$/).flatten
    assert_equal 461, result.sequences.scan(/^\/\/$/).length
    assert_equal 461, result.annotation.scan(/^S\d+\tsource\t/).length
    assert result.annotation.lines.all? { |line| line.chomp.split("\t", -1).length == 5 }
    assert_includes result.sequences, ">S001\nACGTRYN\n//\n"
    refute_includes result.annotation, "\tDATE\t"
  end

end
