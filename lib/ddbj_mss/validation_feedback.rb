# frozen_string_literal: true

module DdbjMss
  # 既存の検査結果を画面用に整理する。判定規則や入力値は変更しない。
  class ValidationFeedback
    def initialize(csv:, state:, feature_keys: nil)
      @csv, @state, @feature_keys = csv, state, feature_keys
    end

    def call(messages)
      messages.flat_map do |message|
        group, fields = if message.start_with?('SUBMITTER: 登録者略記')
          ['submitter', %w[ab_names contact email institute country]]
        elsif message.start_with?('REFERENCE: 論文タイトル')
          ['reference', %w[title ab_names]]
        end
        if group
          missing = fields.select { |field| @state.fetch(group, {})[field].to_s.strip.empty? }
          missing.empty? ? [issue(message)] : missing.map { |field| issue("#{group.upcase} #{field}: 必須項目が空欄です") }
        else
          [issue(message)]
        end
      end.first(150)
    end

    private

    def issue(message)
      match = /\ACSV (\d+)行（(.*?)）: (.*)\z/m.match(message)
      row, entry, text = match ? [match[1].to_i, match[2], match[3]] : [nil, nil, message]
      record = row ? @csv.rows[row - 2] : nil
      target, field, mapping, value = nil
      if (feature = /\AFeature (\d+) \S+ ([A-Za-z_][\w]*)/.match(text))
        index = feature[1].to_i - 1
        key = @feature_keys ? @feature_keys[index] : index.to_s
        config = (@state['features'] || [])[index] || {}
        field = feature[2]
        mapping = field == 'location' ? config['location'] : config.fetch('qualifiers', {})[field]
        base = field == 'location' ? "features[#{key}][location]" : "features[#{key}][qualifiers][#{field}]"
        target = mapping_target(base, mapping)
      elsif (common = /\A(SUBMITTER|REFERENCE)\s+([a-z_]+)/.match(text))
        group = common[1].downcase
        field = common[2] == 'ab_name' ? 'ab_names' : common[2]
        target = "#{group}[#{field}]"
        value = @state.fetch(group, {})[field]
      elsif text.start_with?('SUBMITTER:', 'REFERENCE:')
        group = text.start_with?('SUBMITTER:') ? 'submitter' : 'reference'
        field = if text.include?('メール') then 'email'
                elsif text.include?('status') then 'status'
                elsif text.include?('雑誌') then 'journal'
                elsif text.include?('の場合、') then text[/の場合、(\w+)/, 1]
                else group == 'submitter' ? 'ab_names' : 'title'
                end
        target = "#{group}[#{field}]"
        value = @state.fetch(group, {})[field]
      elsif text.start_with?('entry_id', 'entry_column')
        field, target = 'entry_id', 'entry_column'
        mapping = { 'mode' => 'column', 'column' => @state[target] }
      elsif text.start_with?('配列が', '塩基配列')
        field, target = 'sequence', 'sequence_column'
        mapping = { 'mode' => 'column', 'column' => @state[target] }
      elsif text.include?('hold_date')
        field = target = 'hold_date'
        value = @state[field]
      elsif text.include?('新種提唱予定の選択')
        field = target = 'new_species'
        value = @state[field]
      else
        field = Catalog.source_fields.map(&:key).find { |key| text.start_with?("#{key}:", "#{key} が", "#{key} に") }
        if field
          mapping = @state.fetch('mapping', {})[field]
          target = mapping_target("mapping[#{field}]", mapping)
        elsif text.start_with?('Feature', '列を準備するFeature')
          target = 'feature_kind'
        end
      end
      column = mapping && mapping['mode'] == 'column' ? mapping['column'] : nil
      value = if mapping
        column ? (record ? record[column] : column) : mapping['value']
      else
        value
      end
      { message: message, target: target, csv_row: row, entry_id: entry,
        field: field, column: column, value: value.to_s }
    end

    def mapping_target(base, mapping)
      suffix = case mapping&.[]('mode')
               when 'column' then 'column'
               when 'constant' then 'value'
               else 'mode'
               end
      "#{base}[#{suffix}]"
    end
  end
end
