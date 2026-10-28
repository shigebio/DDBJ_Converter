# frozen_string_literal: true

require 'csv'

module DdbjMss
  class CsvInput
    attr_reader :columns, :rows

    def initialize(csv_content)
      text = csv_content.to_s.dup.force_encoding(Encoding::UTF_8)
      raise ArgumentError, 'CSVはUTF-8で保存してください' unless text.valid_encoding?

      text.delete_prefix!("\uFEFF")
      table = CSV.parse(text, headers: true, liberal_parsing: false)
      raise ArgumentError, 'CSVにヘッダーがありません' unless table.headers&.any?
      raise ArgumentError, 'ヘッダー名は空欄にできません' if table.headers.any? { |h| h.to_s.strip.empty? }
      raise ArgumentError, '同じヘッダー名が重複しています' if table.headers.uniq.length != table.headers.length
      raise ArgumentError, 'CSVにデータ行がありません' if table.empty?

      @columns = table.headers.freeze
      @rows = table.map { |row| row.to_h.transform_values { |value| value.to_s } }.freeze
    rescue CSV::MalformedCSVError => e
      raise ArgumentError, "CSV形式を確認してください: #{e.message}"
    end
  end
end
