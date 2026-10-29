# frozen_string_literal: true

require 'csv'
require_relative 'feature_catalog'

module DdbjMss
  # 利用者が指定した対応付けを展開する。座標やcodon_startの意味は解釈しない。
  class FeatureMappings
    MAX_FEATURES = 100

    def initialize(configs, columns)
      @configs = stringify(configs || [])
      @columns = columns
    end

    def validate(errors)
      return unless valid_shape?(errors)
      @configs.each_with_index do |config, index|
        label = "Feature #{index + 1} #{config['type']}"
        definition = FeatureCatalog.find(config['type'])
        unless definition
          errors << "#{label}: 対応するFeatureを選択してください"
          next
        end
        validate_mapping(config['location'], "#{label} location", errors)
        qualifiers = config['qualifiers'] || {}
        unless qualifiers.is_a?(Hash)
          errors << "#{label}: Qualifierの対応付けが不正です"
          next
        end
        allowed = definition['fields'].map { |field| field['key'] }
        qualifiers.each do |key, mapping|
          errors << "#{label}: #{key}はこのFeatureの選択項目にありません" if selected?(mapping) && !allowed.include?(key)
        end
        FeatureCatalog.fields(config['type']).each do |field|
          mapping = qualifiers[field['key']]
          next unless field['requirement'] == 'required' || selected?(mapping)
          validate_mapping(mapping, "#{label} #{field['key']}", errors)
        end
      end
    end

    def rows(record, errors:)
      @configs.flat_map.with_index do |config, index|
        location = resolve(record, config['location'])
        # Featureの有無は利用者がLocationの空欄で明示する。
        next [] if location.empty?
        label = "Feature #{index + 1} #{config['type']}"
        safe_value(location, "#{label} location（#{origin(config['location'])}）", errors)
        values = []
        FeatureCatalog.fields(config['type']).each do |field|
          key = field['key']
          mapping = (config['qualifiers'] || {})[key]
          next unless field['requirement'] == 'required' || selected?(mapping)
          value = resolve(record, mapping)
          if value.empty?
            errors << "#{label} #{key}: 必須項目が空欄です（#{origin(mapping)}）" if field['requirement'] == 'required'
            next
          end
          safe_value(value, "#{label} #{key}（#{origin(mapping)}）", errors)
          if FeatureCatalog::FLAGS.include?(key)
            next if value == '0'
            errors << "#{label} #{key}: 値なしQualifierの指定は1、0または空欄にしてください" unless value == '1'
            values << [key, '']
          else
            values << [key, value]
          end
        end
        values = [['', '']] if values.empty?
        values.each_with_index.map do |(key, value), row_index|
          ['', row_index.zero? ? config['type'] : '', row_index.zero? ? location : '', key, value].join("\t")
        end
      end
    end

    # 元の値を保持し、選択したFeature用の不足する列を空欄で追加する。
    def csv_template(csv)
      errors = []
      raise ArgumentError, errors.join(' / ') unless valid_shape?(errors)
      raise ArgumentError, '列を準備するFeatureを追加してください' if @configs.empty?
      columns = csv.columns.dup
      counts = Hash.new(0)
      @configs.each do |config|
        type = config['type']
        raise ArgumentError, '対応するFeatureを選択してください' unless FeatureCatalog.find(type)
        counts[type] += 1
        mappings = [['location', config['location']]]
        FeatureCatalog.fields(type).each do |field|
          mapping = (config['qualifiers'] || {})[field['key']]
          mappings << [field['key'], mapping] if field['requirement'] == 'required' || selected?(mapping)
        end
        mappings.each do |key, mapping|
          next if mapping.is_a?(Hash) && mapping['mode'] == 'constant'
          next if mapping.is_a?(Hash) && @columns.include?(mapping['column'])
          column = "#{type}_#{counts[type]}_#{key}"
          columns << column unless columns.include?(column)
        end
      end
      "\uFEFF" + CSV.generate do |out|
        out << columns
        csv.rows.each { |record| out << columns.map { |column| record.fetch(column, '') } }
      end
    end

    private

    def stringify(value)
      case value
      when Hash then value.to_h { |key, item| [key.to_s, stringify(item)] }
      when Array then value.map { |item| stringify(item) }
      else value
      end
    end

    def valid_shape?(errors)
      unless @configs.is_a?(Array) && @configs.length <= MAX_FEATURES && @configs.all? { |config| config.is_a?(Hash) }
        errors << "Featureの設定は#{MAX_FEATURES}件以内にしてください"
        return false
      end
      true
    end

    def selected?(mapping)
      mapping.is_a?(Hash) && mapping['enabled'] == '1'
    end

    def validate_mapping(mapping, label, errors)
      unless mapping.is_a?(Hash) && %w[column constant].include?(mapping['mode'])
        errors << "#{label}: CSV列または固定値を選択してください"
        return
      end
      if mapping['mode'] == 'column' && !@columns.include?(mapping['column'])
        errors << "#{label}: 指定したCSV列がありません"
      end
      if mapping['mode'] == 'constant' && mapping['value'].to_s.empty?
        errors << "#{label}: 固定値が空欄です"
      end
    end

    def resolve(record, mapping)
      return '' unless mapping.is_a?(Hash)
      mapping['mode'] == 'column' ? record.fetch(mapping['column'], '').to_s : mapping['value'].to_s
    end

    def origin(mapping)
      mapping['mode'] == 'column' ? "CSV列 #{mapping['column']}" : '固定値'
    end

    def safe_value(value, label, errors)
      errors << "#{label}: タブ・改行・制御文字は使用できません" if value.match?(/[\x00-\x1f\x7f]/)
    end
  end
end
