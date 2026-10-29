# frozen_string_literal: true

require 'minitest/autorun'
require_relative '../../lib/ddbj_mss/builder'

class FeatureMappingsTest < Minitest::Test
  def column(name)
    { mode: 'column', column: name, enabled: '1' }
  end

  def fixed(value)
    { mode: 'constant', value: value, enabled: '1' }
  end

  def input
    DdbjMss::CsvInput.new(CSV.generate do |out|
      out << %w[id sequence cds_location product codon_start transl_table exon1 exon2 number rrna_location]
      out << ['CDS', 'ACGTACGTACGT', '<1..>12', 'cytochrome b', '1', '2', '', '', '', '']
      out << ['TYR001', 'ACGTACGTACGT', 'complement(<2..>12)', 'tyrosinase', '2', '1', '1..4', '8..12', '2', '']
      out << ['RNA001', 'ACGTAC', '', '', '', '', '', '', '', '<1..>6']
    end)
  end

  def build(features, csv: input)
    DdbjMss::Builder.new(
      csv: csv, entry_column: 'id', sequence_column: 'sequence',
      mappings: { organism: fixed('Synthetic organism'), mol_type: fixed('genomic DNA'),
                  collection_date: fixed('2024-01-01'), geo_loc_name: fixed('Japan: Example') },
      submitter: { 'ab_names' => 'Example,T.', 'contact' => 'Example Test', 'email' => 'test@example.invalid',
                   'institute' => 'Example Institute', 'country' => 'Japan' },
      reference: { 'title' => 'Synthetic feature test', 'ab_names' => 'Example,T.', 'status' => 'Unpublished' },
      features: features
    ).build
  end

  def cds
    { type: 'CDS', location: column('cds_location'), qualifiers: {
      product: column('product'), codon_start: column('codon_start'), transl_table: column('transl_table')
    } }
  end

  def test_mixed_features_and_multiple_exons_preserve_values_order_and_sequences
    result = build([
      cds,
      { type: 'exon', location: column('exon1'), qualifiers: { gene: fixed('TYR'), number: fixed('1') } },
      { type: 'exon', location: column('exon2'), qualifiers: { gene: fixed('TYR'), number: column('number') } },
      { type: 'rRNA', location: column('rrna_location'), qualifiers: { product: fixed('16S ribosomal RNA') } }
    ])
    assert result.valid?, result.errors.join("\n")
    records = result.annotation.split(/(?=^(?:CDS|TYR001|RNA001)\tsource)/).drop(1)
    assert_equal 3, records.length
    assert_equal 1, records[0].scan("\tCDS\t").length
    assert_includes records[0], "\t\t\tcodon_start\t1\n"
    assert_includes records[0], "\t\t\ttransl_table\t2\n"
    refute_includes records[0], "\texon\t"
    assert_includes records[1], "\tCDS\tcomplement(<2..>12)\tproduct\ttyrosinase\n"
    assert_includes records[1], "\t\t\tcodon_start\t2\n"
    assert_includes records[1], "\t\t\ttransl_table\t1\n"
    assert_equal 2, records[1].scan("\texon\t").length
    assert records[1].index("\texon\t1..4") < records[1].index("\texon\t8..12")
    refute_includes records[2], "\tCDS\t"
    assert_includes records[2], "\trRNA\t<1..>6\tproduct\t16S ribosomal RNA\n"
    assert_equal ">CDS\nACGTACGTACGT\n//\n>TYR001\nACGTACGTACGT\n//\n>RNA001\nACGTAC\n//\n", result.sequences
    assert result.annotation.lines.all? { |line| line.chomp.split("\t", -1).length == 5 }
    refute_includes result.annotation, "\torganelle\t"
  end

  def test_codon_start_has_no_value_or_frame_validation_and_blank_is_omitted
    ['1', '2', '3', '4', 'unknown', ' 02 ', '未確認', ''].each do |value|
      csv = DdbjMss::CsvInput.new(CSV.generate do |out|
        out << %w[id sequence location codon]
        out << ['A', 'ACGT', '<19..>747', value]
      end)
      result = build([{ type: 'CDS', location: column('location'), qualifiers: { codon_start: column('codon') } }], csv: csv)
      assert result.valid?, result.errors.join("\n")
      if value.empty?
        assert_includes result.annotation, "\tCDS\t<19..>747\t\t\n"
        refute_includes result.annotation, "\tcodon_start\t"
      else
        assert_includes result.annotation, "\tCDS\t<19..>747\tcodon_start\t#{value}\n"
      end
    end
  end

  def test_unknown_columns_and_tsv_injection_fail_without_partial_output
    [column('nonexistent'), fixed("1\tmalicious")].each do |mapping|
      result = build([{ type: 'CDS', location: fixed('1..4'), qualifiers: { codon_start: mapping } }])
      refute result.valid?
      assert_nil result.annotation
      assert_nil result.sequences
      assert result.errors.any? { |error| error.include?('codon_start') }
    end
  end

  def test_disabled_qualifier_is_not_exported_or_validated
    result = build([{ type: 'CDS', location: fixed('join(1..2,3..4)'),
                      qualifiers: { codon_start: column('absent').merge(enabled: '0') } }])
    assert result.valid?, result.errors.join("\n")
    assert_includes result.annotation, "\tCDS\tjoin(1..2,3..4)\t\t\n"
    refute_includes result.annotation, "\tcodon_start\t"
  end

  def test_empty_location_omits_only_that_feature
    result = build([{ type: 'CDS', location: column('rrna_location'),
                      qualifiers: { codon_start: fixed('unverified') } }])
    assert result.valid?, result.errors.join("\n")
    assert_equal 1, result.annotation.scan("\tCDS\t").length
    assert_equal 3, result.sequences.scan(/^>/).length
  end

  def test_required_qualifiers_and_unsupported_features_are_structural_errors
    result = build([{ type: 'misc_binding', location: fixed('1..4'), qualifiers: {} }])
    refute result.valid?
    assert result.errors.any? { |error| error.include?('bound_moiety') }
    result = build([{ type: 'not_a_feature', location: fixed('1..4') }])
    refute result.valid?
    result = build([{ type: 'rRNA', location: fixed('1..4'), qualifiers: { codon_start: fixed('1') } }])
    refute result.valid?
    assert result.errors.any? { |error| error.include?('選択項目にありません') }
  end

  def test_no_value_flags_and_feature_without_qualifiers
    result = build([{ type: 'CDS', location: fixed('1..4'), qualifiers: { pseudo: fixed('1') } },
                    { type: 'D-loop', location: fixed('5..6'), qualifiers: {} }])
    assert result.valid?, result.errors.join("\n")
    assert_includes result.annotation, "\tCDS\t1..4\tpseudo\t\n"
    assert_includes result.annotation, "\tD-loop\t5..6\t\t\n"
  end

  def test_no_features_means_source_only
    result = build([])
    assert result.valid?
    refute_includes result.annotation, "\tCDS\t"
    refute_includes result.annotation, "\trRNA\t"
  end

  def test_csv_template_preserves_values_and_adds_selected_columns_without_overwriting
    csv = DdbjMss::CsvInput.new("id,sequence,CDS_1_codon_start\nA,acgt,2\n")
    configs = [
      { type: 'CDS', location: column(''), qualifiers: { codon_start: column(''), product: fixed('test') } },
      { type: 'CDS', location: column(''), qualifiers: { codon_start: column('') } }
    ]
    output = DdbjMss::CsvInput.new(DdbjMss::FeatureMappings.new(configs, csv.columns).csv_template(csv))
    assert_equal %w[id sequence CDS_1_codon_start CDS_1_location CDS_2_location CDS_2_codon_start], output.columns
    assert_equal '2', output.rows.first['CDS_1_codon_start']
    assert_equal 'acgt', output.rows.first['sequence']
    assert_equal '', output.rows.first['CDS_2_codon_start']
  end

  def test_reference_catalog_keeps_codon_start_optional
    field = DdbjMss::FeatureCatalog.fields('CDS').find { |item| item['key'] == 'codon_start' }
    assert_equal 'optional', field['requirement']
    assert_equal 42, DdbjMss::FeatureCatalog.features.length
  end
end
