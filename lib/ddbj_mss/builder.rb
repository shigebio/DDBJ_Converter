# frozen_string_literal: true

require 'set'
require 'digest'
require 'csv'
require_relative 'catalog'
require_relative 'csv_input'
require_relative 'validation_rules'
require_relative 'output_validator'
require_relative 'feature_mappings'

module DdbjMss
  class Builder
    Result = Struct.new(:annotation, :sequences, :manifest, :errors, :warnings, keyword_init: true) do
      def valid? = errors.empty?
    end

    IUPAC_DNA = /\A[ACGTRYSWKMBDHVN]+\z/i
    ENTRY_ID = /\A[A-Za-z0-9_.-]{1,32}\z/
    def initialize(csv:, entry_column:, sequence_column:, mappings:, submitter:, reference:, features: [], hold_date: '', new_species: 'unspecified', today: Time.now.getlocal('+09:00').to_date)
      @csv = csv
      @entry_column = entry_column.to_s
      @sequence_column = sequence_column.to_s
      @mappings = mappings || {}
      @submitter = submitter || {}
      @reference = reference || {}
      @features = FeatureMappings.new(features, csv.columns)
      @hold_date = hold_date.to_s
      @new_species = new_species.to_s
      @rules = ValidationRules.new(today: today)
    end

    def build
      errors = []
      warnings = []
      validate_configuration(errors, warnings)
      return Result.new(errors: errors, warnings: warnings) if errors.any?

      annotation_lines = common_rows
      sequence_lines = []
      manifest_rows = [['csv_row', 'entry_id', 'length', 'sha256']]
      seen_ids = Set.new
      seen_sequences = {}

      @csv.rows.each_with_index do |record, index|
        row_no = index + 2
        entry = record.fetch(@entry_column, '').to_s
        seq = record.fetch(@sequence_column, '').to_s.upcase
        row_errors = []

        row_errors << 'entry_idは英数字・_.-のみで32文字以内にしてください' unless ENTRY_ID.match?(entry) && entry != 'COMMON'
        row_errors << 'entry_idが重複しています' unless seen_ids.add?(entry)
        row_errors << '配列が空欄かIUPAC DNA塩基以外を含んでいます（空白や改行も不可）' unless IUPAC_DNA.match?(seq)
        warnings << "CSV #{row_no}行（#{entry}）: 配列の末端にNがあります。品質を確認してください" if seq.start_with?('N') || seq.end_with?('N')

        qualifiers = {}
        Catalog.source_fields.each do |field|
          conf = mapping_for(field.key)
          next unless field.required || conf['enabled'] == '1'
          val = resolve(record, conf)
          if field.key == 'collection_date'
            normalized = @rules.normalize_collection_date(val)
            if normalized != val
              warnings << "CSV #{row_no}行（#{entry}）: collection_date: #{val} を #{normalized} に整形して出力します"
              val = normalized
            end
          end
          if val.empty?
            row_errors << "#{field.key} が空欄です" if field.required
          elsif val.include?("\t") || val.match?(/[\r\n]/)
            row_errors << "#{field.key} にタブまたは改行が含まれています"
          else
            field_errors, field_warnings = [], []
            @rules.source(field.key, val, errors: field_errors, warnings: field_warnings, new_species: @new_species)
            origin = conf['mode'] == 'column' ? "（CSV列 #{conf['column']}）" : '（固定値）'
            row_errors.concat(field_errors.map { |message| "#{message} #{origin}" })
            warnings.concat(field_warnings.map { |message| "CSV #{row_no}行（#{entry}）: #{message} #{origin}" })
            qualifiers[field.key] = val
          end
        end
        feature_lines = @features.rows(record, errors: row_errors)
        if row_errors.any?
          errors.concat(row_errors.map { |message| "CSV #{row_no}行（#{entry}）: #{message}" })
          next
        end

        digest = Digest::SHA256.hexdigest(seq)
        if seen_sequences.key?(digest)
          warnings << "CSV #{row_no}行（#{entry}）: #{seen_sequences[digest]} と塩基配列が同一です。自動統合はしません"
        else
          seen_sequences[digest] = entry
        end

        annotation_lines.concat(source_rows(entry, seq.length, qualifiers))
        annotation_lines.concat(feature_lines)
        sequence_lines << ">#{entry}"
        seq.scan(/.{1,70}/).each { |segment| sequence_lines << segment }
        sequence_lines << '//'
        manifest_rows << [row_no, entry, seq.length, digest]
      end

      return Result.new(errors: errors, warnings: warnings) if errors.any?

      annotation = annotation_lines.join("\n") + "\n"
      sequences = sequence_lines.join("\n") + "\n"
      errors.concat(OutputValidator.errors(annotation: annotation, sequences: sequences, entries: seen_ids.to_a))
      return Result.new(errors: errors, warnings: warnings) if errors.any?

      Result.new(
        annotation: annotation,
        sequences: sequences,
        manifest: CSV.generate(col_sep: "\t", row_sep: "\n") { |out| manifest_rows.each { |r| out << r } },
        errors: errors, warnings: warnings
      )
    end

    private

    def mapping_for(key)
      h = @mappings.fetch(key, @mappings.fetch(key.to_sym, {}))
      h.transform_keys(&:to_s)
    end

    def resolve(record, mapping)
      case mapping['mode']
      when 'constant' then mapping['value'].to_s
      when 'column' then record.fetch(mapping['column'].to_s, '').to_s
      else ''
      end
    end

    def validate_configuration(errors, warnings)
      @rules.common(submitter: @submitter, reference: @reference,
                    hold_date: @hold_date, new_species: @new_species, errors: errors, warnings: warnings)
      if @csv.columns.include?('country')
        warnings << 'CSVにcountry列があります。採集地として使う場合はgeo_loc_nameへ明示的に対応付けてください。SUBMITTERのcountryは連絡先の国なので変更しません'
      end
      if @mappings.key?('country') || @mappings.key?(:country)
        errors << 'source countryは廃止済みです。geo_loc_nameへ対応付けてください'
      end
      errors << 'entry_idのCSV列が選択されていません' unless @csv.columns.include?(@entry_column)
      errors << '塩基配列のCSV列が選択されていません' unless @csv.columns.include?(@sequence_column)
      Catalog.source_fields.each do |field|
        config = mapping_for(field.key)
        next unless field.required || config['enabled'] == '1'
        unless %w[column constant].include?(config['mode'])
          errors << "#{field.key}: CSV列または固定値を選択してください"
          next
        end
        if config['mode'] == 'column' && !@csv.columns.include?(config['column'])
          errors << "#{field.key}: 指定したCSV列がありません"
        end
        if config['mode'] == 'constant' && config['value'].to_s.strip.empty?
          errors << "#{field.key}: 固定値が空欄です"
        end
      end
      if split_names(@submitter['ab_names']).empty? || @submitter['contact'].to_s.strip.empty? ||
         @submitter['email'].to_s.strip.empty? || @submitter['institute'].to_s.strip.empty? ||
         @submitter['country'].to_s.strip.empty?
        errors << 'SUBMITTER: 登録者略記・連絡先氏名・メール・所属機関・国は必須です'
      end
      if @submitter['email'].to_s.strip !~ /\A[^\s@]+@[^\s@]+\.[^\s@]+\z/
        errors << 'SUBMITTER: メールアドレス形式を確認してください'
      end
      if @reference['title'].to_s.strip.empty? || split_names(@reference['ab_names']).empty?
        errors << 'REFERENCE: 論文タイトル・著者略記が必須です'
      end
      status = @reference['status'].to_s
      errors << 'REFERENCE: statusはUnpublished / In press / Publishedのいずれかです' unless %w[Unpublished Published].include?(status) || status == 'In press'
      if status == 'In press' && @reference['journal'].to_s.strip.empty?
        errors << 'REFERENCE: In pressの場合、雑誌名が必要です'
      end
      if status == 'Published'
        %w[journal volume start_page end_page].each do |field|
          errors << "REFERENCE: Publishedの場合、#{field}が必要です" if @reference[field].to_s.strip.empty?
        end
      end
      @features.validate(errors)
      check_safe(@submitter, errors, 'SUBMITTER')
      check_safe(@reference, errors, 'REFERENCE')
    end

    def check_safe(hash, errors, label)
      hash.each do |key, value|
        if value.to_s.include?("\t") || value.to_s.match?(/[\r\n]/)
          errors << "#{label} #{key} にタブまたは改行が含まれています"
        end
      end
    end

    def split_names(value)
      value.to_s.split(';').map(&:strip).reject(&:empty?)
    end

    def common_rows
      rows = []
      submitter_fields = [['ab_name', split_names(@submitter['ab_names'])]]
      %w[contact email phone institute department country state city street zip].each do |k|
        submitter_fields << [k, [@submitter[k].to_s.strip]] unless @submitter[k].to_s.strip.empty?
      end
      first = true
      submitter_fields.each do |key, values|
        values.each do |value|
          rows << row(first ? 'COMMON' : '', first ? 'SUBMITTER' : '', '', key, value)
          first = false
        end
      end

      first = true
      reference_fields = [['title', [@reference['title'].strip]], ['ab_name', split_names(@reference['ab_names'])], ['status', [@reference['status'].strip]]]
      %w[year journal volume start_page end_page].each do |key|
        val = @reference[key].to_s.strip
        reference_fields << [key, [val]] unless val.empty?
      end
      reference_fields.each do |key, values|
        values.each do |value|
          rows << row('', first ? 'REFERENCE' : '', '', key, value)
          first = false
        end
      end
      rows << row('', 'DATE', '', 'hold_date', @hold_date) unless @hold_date.empty?
      rows
    end

    def source_rows(entry, length, qualifiers)
      first = true
      qualifiers.map do |key, value|
        r = row(first ? entry : '', first ? 'source' : '', first ? "1..#{length}" : '', key, value)
        first = false
        r
      end
    end

    def row(*items)
      items.join("\t")
    end
  end
end
