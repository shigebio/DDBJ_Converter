# frozen_string_literal: true

require 'minitest/autorun'
require_relative '../../lib/ddbj_mss/validation_rules'

class DdbjMssValidationRulesTest < Minitest::Test
  def setup
    @rules = DdbjMss::ValidationRules.new(today: Date.new(2026, 10, 28))
  end

  def validate(key, value, new_species: 'unspecified')
    errors, warnings = [], []
    @rules.source(key, value, errors: errors, warnings: warnings, new_species: new_species)
    [errors, warnings]
  end

  def test_iso_dates_preserve_allowed_precision_and_utc
    %w[2024 2024-02 2024-02-29 2024-02-29T23Z 2024-02-29T23:59Z
       2024-02-29T23:59:59Z 2024/2025 2024-01/2024-02
       2024-01-01/2024-02-01 2024-02-29T01:00Z/2024-02-29T23:00Z 2026-10-28].each do |value|
      assert_empty validate('collection_date', value).first, value
    end
  end

  def test_invalid_dates_excel_serial_old_format_and_timezones_are_rejected
    %w[45553 0000 2023-02-29 2024-02-30 2024-13 2024-00 2024-01-00
       01-May-2024 2024/05/01 2024-2-01 2024-02-29T24Z
       2024-02-29T12:60Z 2024-02-29T12:30:60Z 2024-02-29T12:00
       2024-02-29T12:00+09:00 2024-02T12Z 2024-01/].each do |value|
      refute_empty validate('collection_date', value).first, value
    end
  end

  def test_future_and_reversed_ranges_are_rejected
    %w[2027 2026-11 2026-10-29 2024/2027 2025/2024 2024-03/2024-02
       2024-02-29T23:00Z/2024-02-29T01:00Z].each do |value|
      refute_empty validate('collection_date', value).first, value
    end
  end

  def test_missing_reason_is_required_for_date_and_geography
    %w[collection_date geo_loc_name].each do |key|
      assert_empty validate(key, 'missing: control sample').first
      ['missing', 'not collected', 'not applicable', 'missing: invented reason'].each do |value|
        assert validate(key, value).first.any? { |e| e.include?('欠測時') }, "#{key}: #{value}"
      end
      assert validate(key, 'missing: data agreement established pre-2023').last.any? { |w| w.include?('新規登録') }
    end
  end

  def test_country_and_ocean_vocabulary
    ['Japan', 'Japan: Nagano', 'Japan:Nagano', 'Pacific Ocean', 'USA', "Cote d'Ivoire"].each do |value|
      assert_empty validate('geo_loc_name', value).first, value
    end
    ['JPN', 'Japan:', 'Japan: ', 'Japan: Nagano: Area', 'Japan; USA', 'japan'].each do |value|
      refute_empty validate('geo_loc_name', value).first, value
    end
    errors, warnings = validate('geo_loc_name', 'Burma')
    assert_empty errors
    assert warnings.any? { |warning| warning.include?('旧国名') }
  end

  def test_latitude_longitude_boundaries_and_precision
    ['0 N 0 E', '90 S 180 W', '35.12345678 N 138.12345678 E'].each do |value|
      assert_empty validate('lat_lon', value).first, value
    end
    ['91 N 0 E', '0 N 181 E', '-35 N 138 E', '35,138', '35 n 138 e',
     '35.123456789 N 138 E', '35 N 138', 'NaN N 0 E'].each do |value|
      refute_empty validate('lat_lon', value).first, value
    end
  end

  def test_non_ascii_control_html_quotes_and_unrequested_trimming_are_rejected
    ['日本', 'abc"def', '<b>value</b>', "alpha\nbeta", "alpha\tbeta", "\u0000", ' alpha', 'alpha '].each do |value|
      refute_empty validate('note', value).first, value.inspect
    end
  end

  def test_mol_type_and_organelle_controlled_terms
    DdbjMss::ValidationRules::MOL_TYPES.each { |v| assert_empty validate('mol_type', v).first }
    DdbjMss::ValidationRules::ORGANELLES.each { |v| assert_empty validate('organelle', v).first }
    refute_empty validate('mol_type', 'DNA').first
    refute_empty validate('organelle', 'nuclear').first
    refute_empty validate('organelle', 'Mitochondria').first
  end

  def test_altitude_in_metres
    ['0 m', '-256 m', '330.12 m'].each { |v| assert_empty validate('altitude', v).first }
    ['330', '330m', '3 km', 'NaN m'].each { |v| refute_empty validate('altitude', v).first }
  end

  def test_voucher_parts_are_not_silently_dropped
    %w[specimen_voucher bio_material].each do |key|
      ['S001', 'TEST:S001', 'TEST:COLL:S001', 'personal:Example:S001'].each { |v| assert_empty validate(key, v).first }
      [':S001', 'TEST:', 'TEST::S001', 'A:B:C:D'].each { |v| refute_empty validate(key, v).first }
    end
  end

  def test_sex_is_not_limited_to_biosample_terms_for_mss
    errors, warnings = validate('sex', 'monoecious')
    assert_empty errors
    assert warnings.any? { |warning| warning.include?('BioSample') }
    assert_empty validate('sex', 'female').last
    assert validate('tissue_type', 'missing').last.any? { |warning| warning.include?('任意項目') }
  end

  def test_unidentified_name_requires_identifier_only_when_new_species_is_declared
    errors, warnings = validate('organism', 'Examplegenus sp.', new_species: 'no')
    assert_empty errors
    refute_empty warnings
    refute_empty validate('organism', 'Examplegenus sp.', new_species: 'yes').first
    assert_empty validate('organism', 'Examplegenus sp. OTU001', new_species: 'yes').first
    assert_empty validate('organism', 'Examplegenus species').first
  end

  def common(**options)
    errors, warnings = [], []
    @rules.common(**{
      submitter: { 'ab_names' => 'Example,T.; Sample,A.B.' },
      reference: { 'ab_names' => 'Example,T.' },
      hold_date: '', new_species: 'unspecified'
    }.merge(options), errors: errors, warnings: warnings)
    [errors, warnings]
  end

  def test_author_abbreviation_for_both_common_sections
    assert_empty common.first
    %i[submitter reference].each do |section|
      ['Example, T.', 'Example T.', 'Example,T.;', 'Example,T.; ;Sample,A.'].each do |value|
        assert common(**{ section => { 'ab_names' => value } }).first.any? { |e| e.include?('ab_name') }, value
      end
    end
    assert_empty common(submitter: { 'ab_names' => "O'Example,T.; Example-Sample,J.-P." }).first
  end

  def test_hold_date_format_calendar_and_past_dates
    assert_empty common(hold_date: '').first
    assert_empty common(hold_date: '20261028').first
    assert_empty common(hold_date: '20271115').first
    %w[2027-11-15 2027111 202711150 20270229 20261027].each do |value|
      refute_empty common(hold_date: value).first, value
    end
  end

  def test_new_year_closure_including_boundaries
    %w[20261229 20261231 20270101 20270103].each do |value|
      assert common(hold_date: value).first.any? { |e| e.include?('休業期間') }, value
    end
    %w[20261228 20270104].each { |value| assert_empty common(hold_date: value).first }
  end

  def test_reference_year
    refute_empty common(reference: { 'year' => '26' }).first
    assert_empty common(reference: { 'year' => '2026' }).first

  end
end
